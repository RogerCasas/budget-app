# Learning notes

This file explains the theory behind the app and the reasons for every
decision, including the alternatives we did not choose. It grows with each
roadmap step.

---

## Step 0: choosing the technology

### Options considered

| Option | Pros | Cons |
|---|---|---|
| Installable web app (PWA, React + TypeScript) | One code base for phone and laptop, install from a link, free hosting | Receipt text recognition in the browser (Tesseract) is weaker; feels less native |
| **Flutter (chosen)** | Real Android app; Google ML Kit reads receipts on the phone, offline and accurately; can also build Windows/Linux desktop apps from the same code | Dart is mostly used only with Flutter; Play Store costs 25 USD, so we install APK files directly |
| Native Kotlin (Jetpack Compose) | The official Android toolkit, most native | A laptop version would be a second app |

**Decision:** Flutter, chosen by Roger, because Android is the main target and
receipt scanning quality matters.

### What Flutter is, in short

Flutter draws the whole user interface itself (it does not use Android's
buttons). You describe the screen as a tree of **widgets**; when data changes,
Flutter calls `build()` again and redraws what changed. Code is written in
**Dart**, which compiles to native machine code for release builds.

Two kinds of widgets:

- `StatelessWidget`: just turns inputs into UI.
- `StatefulWidget`: keeps changing state (e.g. the selected month) in a
  `State` object; calling `setState` triggers a rebuild.

---

## Step 1: database, quick entry, monthly list

### 1.1 Where the data lives: local SQLite database

**Decision:** SQLite on the phone, through the **drift** package.

- *Why local:* you asked to start local; it is private, works offline, free.
- *Why SQLite:* a real relational database in a single file, used by
  practically every phone app. It gives us queries ("sum of expenses in
  December by category"), constraints and transactions. Charts and budgets
  later are just queries.
- *Why drift:* we describe tables in Dart, it generates type-safe code, so a
  typo in a column name is a compile error, not a crash. Queries can be
  **watched**: the UI gets a stream that emits new results whenever the data
  changes, so screens update themselves.
- *Alternatives:* `sqflite` (raw SQL strings, no type safety, no built-in
  encryption path); Hive/Isar (key-value or object stores: simpler but weaker
  for reports, and Isar's future was uncertain); `shared_preferences` (only
  for tiny settings, not data).

**Code generation:** `dart run build_runner build` reads `database.dart` and
writes `database.g.dart` (row classes like `Transaction`, "companion" classes
for inserts, and the SQL). We commit the generated file so the project builds
without that step, and CI checks it is up to date.

### 1.2 Data model

Two tables:

- `categories`: id, name, kind (expense or income), icon name, colour,
  archived flag.
- `transactions`: id, amount in cents, kind, category id (foreign key), date,
  note, created-at timestamp.

Decisions:

- **Money as integer cents** (`1250` = 12,50 €), never `double`. Floating
  point numbers are binary fractions; 0.1 cannot be stored exactly, so sums
  drift (`0.1 + 0.2 = 0.30000000000000004`). Integers are exact. This is what
  banks do.
- **Amount always positive, kind says in or out.** Simpler validation (the
  database rejects `<= 0`) and simpler totals than signed amounts.
- **Enum stored as integer** (`intEnum`): small and fast. Rule: never reorder
  enum values, or old rows change meaning.
- **Icon stored as a name, not a code.** Flutter release builds remove unused
  icons from the icon font ("tree shaking"); that only works if icons are
  constants in the code. So we store `'groceries'` and map it to
  `Icons.shopping_basket`.
- **Archive instead of delete for categories**, so old transactions keep
  their category.
- **Default categories** are inserted in `onCreate`, which runs only when the
  database file is new.
- **Constraints in the database, not only in the UI:** `CHECK (amount_cents >
  0)`, length limits, and foreign keys (`PRAGMA foreign_keys = ON`, which
  SQLite leaves off by default). Defence in depth: if a UI bug slips through,
  the database still refuses bad data.
- **Schema version + migrations:** `schemaVersion = 1`. When a table changes
  we bump it and write a migration, so existing users keep their data.

### 1.3 Encryption at rest

**Theory.** "Encryption at rest" means data is encrypted while stored on
disk. Without it, anyone who gets a copy of the file (a backup, a PC with USB
debugging, a forensic tool) can open it with any SQLite viewer.

**How we do it:**

1. The `sqlite3` package can bundle **SQLite3MultipleCiphers** instead of
   plain SQLite (`hooks: user_defines: sqlite3: source: sqlite3mc` in
   `pubspec.yaml`). It encrypts every database page with ChaCha20-Poly1305:
   *ChaCha20* scrambles the data, *Poly1305* adds a tag that detects
   tampering.
2. On first launch we generate a **256-bit random key** with
   `Random.secure()` (the operating system's cryptographic random generator;
   the normal `Random()` is predictable and must never be used for keys).
3. The key is stored with **flutter_secure_storage**. On Android it encrypts
   the value with a key held in the **Android Keystore**, a system service
   (hardware-backed on most phones) whose keys cannot be extracted, not even
   by our app.
4. Each time the database opens, the first statement is `PRAGMA key = '...'`.

**Safety net:** Dart can silently fall back to the phone's own SQLite if the
bundled one fails to load; that one ignores `PRAGMA key` and would store
plain text. `ensureEncryptionAvailable` checks `PRAGMA cipher` and refuses to
open the database otherwise. A test proves the file contains no readable text
and cannot be opened without, or with a wrong, key.

**Alternatives:** SQLCipher (also available; links OpenSSL, slightly older
SQLite); encrypting single fields (leaks structure, more code); no encryption
(relies only on Android's sandbox and full-disk encryption, which do not help
against backups or a rooted phone).

**Trade-off we accept:** if the Keystore key is lost (e.g. app data cleared,
phone reset), the database cannot be decrypted. That is why backups are
disabled and step 5 adds our own encrypted export.

### 1.4 Android hardening

- **No permissions at all in the release app**, not even INTERNET. Android
  then blocks every network connection, which is the strongest guarantee
  that data cannot leave. CI inspects the built APK and fails if any
  permission appears.
- **Backups off** (`allowBackup=false` plus `data_extraction_rules.xml` for
  Android 12+ device transfers).
- **App-private storage** (`getApplicationSupportDirectory`), unreadable by
  other apps.

### 1.5 Input validation

`parseAmountToCents` accepts what people type ("12", "12,5", "1.234,56",
"1,234.56") and rejects everything else, using strict regular expressions:
thousands groups must have exactly three digits, at most two decimals, max
1,000,000 €. Rejecting unclear input is safer than guessing. The text field
also blocks any character other than digits, `.` and `,`.

### 1.6 Screens and state

- `main.dart` opens the database once (kept in a `State` so rebuilds do not
  reopen it) and shows an error screen instead of ever continuing unsafely.
- `HomeScreen` keeps only the selected month as state. The totals card and
  the list each use a `StreamBuilder` on a watched query, so after saving an
  entry they update automatically, with no manual refresh code.
- `TransactionForm` serves both "new" and "edit". Speed features: amount
  focused with the number keyboard open, category chips one tap away.
- **No state-management library yet** (Provider, Riverpod, Bloc). The app is
  small and drift streams already push updates. We will add one only when
  passing the database around becomes painful.

### 1.7 Tests

- `money_test.dart`: parser and formatting edge cases.
- `database_test.dart`: default categories, month boundaries (31 Dec in,
  1 Jan out), totals, database constraints, and the encryption proof.
- `app_flow_test.dart`: widget test that taps through "add 12,50 € groceries"
  and checks it appears; and that "0" is rejected.

Tests use an in-memory database, so they are fast and leave nothing behind.

### 1.8 Supply chain and CI

- `pubspec.lock` is committed and CI uses `--enforce-lockfile`, so builds use
  exactly the reviewed versions.
- GitHub Actions are pinned to commit SHAs (a tag can be moved by whoever
  controls the action; a SHA cannot).
- The workflow token is read-only; checkout does not keep credentials.
- Dependabot proposes updates weekly; each is a pull request we review.
- CI runs format check, analyzer, tests, builds the release APK, checks
  permissions and uploads the APK so you can install it.

### 1.9 Signing (theory)

Every APK is signed. Android installs an update only if its signature matches
the installed app, which stops fake updates. The private key must stay
secret and must never be lost. See docs/RELEASING.md.

---

## Glossary

- **APK:** the Android app package file.
- **CI (continuous integration):** automatic checks on every push.
- **Foreign key:** a column that must match an id in another table.
- **Keystore (Android):** system service that keeps cryptographic keys out of
  apps' reach.
- **Migration:** code that upgrades an existing database to a new structure.
- **Stream:** a sequence of values over time; the UI listens and rebuilds.
- **Supply chain attack:** attacking an app through one of its dependencies or
  build tools.
