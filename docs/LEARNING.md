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

## Step 2: budgets, alerts and recurring bills

### 2.1 Budgets: one limit per category, same every month

**Decision:** a `budgets` table whose primary key is the category id, with a
`limit_cents` column. A category has at most one budget, and it applies to
every month.

- *Why:* that is how most people think ("300 € a month on groceries") and it
  needs no monthly set-up.
- *Alternatives:* a budget per category *per month* (more flexible, e.g. a
  bigger December budget, but you have to fill it in every month; easy to add
  later with a `month` column); one overall budget only (too coarse to tell
  you *where* money goes); "envelope budgeting" with money carried over
  between months (powerful but more to learn and to build).
- `ON DELETE CASCADE`: if a category were ever deleted, its budget goes too.

**The status query.** For each expense category we need its limit and what
was spent this month. That is a `LEFT JOIN` (keep categories that have no
budget) plus a sub-query that sums the month's expenses. We wrote it as SQL
with `customSelect`, because it reads more clearly than the Dart query
builder here. It is still safe: values are passed as bound `Variable`s, never
pasted into the SQL text. `readsFrom` tells drift which tables to watch, so
the result updates live like the other queries.

### 2.2 Alerts: inside the app, no notification permission

**Thresholds:** warning from **80 %** of the limit, "over" above **100 %**
(green, orange and red bars). 80 % is a common choice in budgeting apps: early
enough to react, late enough not to nag.

**Where alerts show:**

1. Right after saving an expense, a message such as "Groceries: 85 % of the
   monthly budget used" (red if over).
2. A banner on the Entries screen listing every category at 80 % or more.
3. Coloured progress bars on the Budgets screen.

**Decision: no phone notifications for now.** Notifications would need the
`POST_NOTIFICATIONS` permission (Android 13+) and a plugin, and alerts that
arrive when the app is closed would need background work or exact alarms
(more permissions). Our rule is "no permission without a strong reason"
(docs/SECURITY.md). Since a budget can only change when *you* add an expense
in the app, the moment you need the alert is exactly when you are in the app.
Notifications can be reconsidered later (e.g. "rent is due tomorrow").

### 2.3 Recurring bills

**Data:** a `recurring_rules` table: amount, kind, category, note, frequency
(weekly, monthly, yearly), start date and `generated_count` (how many entries
were already created). Transactions got a new nullable `recurring_id` column
so we know which entries came from a rule.

**Key idea: compute dates from the start, never from the last date.** If rent
is due on the 31st and we stored "next date" and added one month each time,
we would go 31 Jan → 28 Feb → 28 Mar → 28 Apr... and lose the 31st forever.
Instead occurrence *n* is "start date + n months", clamped to the last day of
short months: 31 Jan, 28 Feb, **31 Mar**, 30 Apr. Same for 29 February in
yearly rules. Weekly rules add calendar days, not 7 × 24 hours, so a
daylight-saving change does not shift the time. This lives in
`lib/data/recurrence.dart`, a small pure function with its own tests.

**When entries are created:** when the app starts and every time it comes
back to the foreground (`AppLifecycleListener`), `generateDueRecurring`
creates every occurrence up to today, so after two weeks without opening the
app all missed bills appear at once.

- *Alternative:* a background job (Android WorkManager) that runs daily even
  when the app is closed. Rejected for now: more code, battery use and
  permissions, for no visible benefit, because you only see entries when the
  app is open anyway.
- **Database transaction:** all inserts and the counter update happen inside
  `transaction(...)`. If the app crashed halfway, SQLite rolls everything
  back, so a bill can never be added twice or half-counted. Running it twice
  in a row adds nothing the second time (it is *idempotent*), which a test
  checks.
- **Editing:** amount, category and name can change at any time and affect
  future entries only. Start date and frequency are locked once entries
  exist, because they define which dates were already created.
- **Deleting a rule keeps past entries** (`ON DELETE SET NULL` on
  `recurring_id`): stopping Netflix should not erase what you already paid.

### 2.4 Database migration (v1 → v2)

Phones that installed step 1 have a version 1 database with real data. The
new version must upgrade it in place without losing anything.

- `schemaVersion` went from 1 to 2. When drift opens a v1 file it runs
  `onUpgrade`, which creates the two new tables and adds the new column.
- We used drift's **make-migrations** tool (`dart run drift_dev
  make-migrations`, configured in `build.yaml`). It saves a JSON snapshot of
  each schema version in `drift_schemas/`, generates `database.steps.dart`
  (the `stepByStep` helper, which gives each step the *old* schema, so a
  migration never accidentally relies on a column added later), and
  generates tests.
- `test/drift/app/migration_test.dart` creates a real v1 database with a
  category and an entry, upgrades it, checks the final schema matches what a
  fresh install would create, and checks the data is unchanged.
- Only adding tables and columns is the easy kind of migration. Changing a
  column type would need copying data into a new table; drift has helpers.

### 2.5 Screens

- A **bottom navigation bar** with three tabs: Entries, Budgets, Recurring.
  `IndexedStack` keeps each tab alive, so switching tabs keeps scroll position
  and state.
- Shared form pieces (amount field, expense/income switch, category chips,
  delete confirmation) moved to `lib/ui/form_fields.dart`, so the entry form
  and the recurring form behave the same and validation lives in one place.
- A bug the tests caught: each tab has a floating "+" button, and Flutter
  animates such buttons between screens using a "hero tag". Two buttons with
  the same default tag in one screen crash the transition, so each now has
  its own tag.

### 2.6 Tests added

- `recurrence_test.dart`: 31st of the month, year end, 29 February, daylight
  saving.
- `database_test.dart`: budget levels exactly at 80 %, 100 % and 100,01 %;
  updating and removing a budget; missed recurring entries created once and
  only once; deleting a rule keeps its entries.
- `migration_test.dart`: v1 → v2 schema and data.
- `app_flow_test.dart`: the budget banner appears at 90 %; creating a monthly
  bill through the screens adds today's entry.

**Testing lesson:** widget tests run on a fake clock so animations finish
instantly. Database work started directly by the test (not by a button)
uses real timers and never finishes on that fake clock, which made a test
hang. The fix is `tester.runAsync(...)` around such calls.

---

## Glossary

- **APK:** the Android app package file.
- **CI (continuous integration):** automatic checks on every push.
- **Foreign key:** a column that must match an id in another table.
- **Idempotent:** doing it twice has the same effect as doing it once.
- **Database transaction:** a group of changes that are saved all together
  or not at all.
- **Keystore (Android):** system service that keeps cryptographic keys out of
  apps' reach.
- **Migration:** code that upgrades an existing database to a new structure.
- **Stream:** a sequence of values over time; the UI listens and rebuilds.
- **Supply chain attack:** attacking an app through one of its dependencies or
  build tools.
