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

## Step 3: charts

### 3.1 Choosing a chart library

Drawing charts by hand with Flutter's `CustomPainter` is possible but long
(axes, labels, scaling, spacing). A library is worth it here, so it had to
pass our dependency rule (docs/SECURITY.md): widely used, maintained, and
minimal power.

| Option | Verdict |
|---|---|
| **fl_chart (chosen)** | The most used Flutter chart package (millions of downloads a month, full pub.dev score), updated in November 2026. **Pure Dart**: no Android or iOS code, so it cannot ask for permissions or touch the phone outside our app's drawing area. Only two small dependencies (`equatable`, `vector_math`). |
| syncfusion_flutter_charts | Very complete, but a commercial licence: free only under conditions, not a fit for an open-source app shared with others. |
| graphic / community_charts_flutter | Fine libraries, but much smaller communities, so fewer eyes on the code and slower fixes. |
| Hand-made `CustomPainter` | No dependency at all; a good learning exercise for later, but weeks of work for polish fl_chart already has. |

The CI permission check still passes, which confirms the library added
nothing to the Android manifest.

### 3.2 Which charts, and why

1. **Donut chart: spending by category for one month.** Answers "where did
   my money go?". A donut (a pie with a hole) is easier to read than a pie
   because you compare arc lengths, and the hole holds the month's total.
   - Only the 6 biggest categories get their own slice; the rest merge into
     a grey "Other categories" slice. More than about 7 slices on a phone
     become thin slivers no one can tell apart. But if only one category
     would be merged, it is shown on its own (merging one item only hides
     its name).
   - The full list with amounts and percentages sits under the chart, since
     exact numbers are easier to read in a list than in a picture.
   - *Alternative:* a horizontal bar per category. Better for comparing
     exact sizes; we may add it if the donut feels too vague.
2. **Grouped bars: income vs expenses per month (6 or 12 months).** Answers
   "am I saving, and is it getting better?". Two bars side by side per month
   (green income, red expenses) make the gap visible.
   - *Alternative:* a line chart. Lines suit many points (daily data); with
     6-12 monthly values, bars are clearer and show empty months honestly.
3. **Monthly averages and savings rate** under the bars: average income,
   expenses, money saved, and saved as a % of income. Empty months count in
   the average, so a month without income lowers it, as it should.

### 3.3 The queries

- **Spending by category:** `GROUP BY category` with `SUM(amount_cents)`,
  filtered to the month's expenses, ordered by the sum. Archived categories
  are included, because money spent there was still spent.
- **Totals per month:** we read the rows in the date range and add them up
  per month **in Dart**, not with SQL's `strftime('%Y-%m', ...)`. Reason:
  drift stores dates as Unix timestamps (seconds since 1970, in UTC), while
  the rest of the app thinks in local months. SQL would need `'localtime'`
  modifiers and could disagree with Dart around midnight on the first of the
  month; doing it in Dart guarantees the same month borders everywhere. The
  cost is reading a few thousand small rows, which is instant on a phone.
  Months with no data are filled with zeros, so the chart has no gaps.
- Both queries are watched streams like the others, so charts update the
  moment you add an entry.

### 3.4 Code structure

- Data shaping lives in `lib/util/chart_data.dart` (pure functions:
  `buildSlices`, `summarize`, `compactEuros`), separate from widgets, so it
  can be unit-tested without drawing anything.
- `lib/ui/charts_screen.dart` only turns that data into fl_chart objects:
  `PieChartData` with `PieChartSectionData` per slice, and `BarChartData`
  with one `BarChartGroupData` (two `BarChartRodData`) per month.
- Axis scale: the y axis maximum is the largest value + 10 % headroom, with
  4 gridlines, so the chart adapts to any income level. Labels are compact
  ("1,2k €").

### 3.5 Tests added

- `chart_data_test.dart`: slice merging rules, fractions summing to 1,
  averages with empty months, compact labels.
- `database_test.dart`: category totals per month (expenses only, archived
  included, ordering), month totals across a year boundary with empty months.
- `app_flow_test.dart`: the Charts tab shows the donut, the bars and the
  correct average saved.

---

## Step 4: receipt scanning

### 4.1 The decision: how to get the photo and read it

Roger picked option A from three:

| Option | Photo | Reading | Permissions |
|---|---|---|---|
| **A (chosen): phone's camera app + ML Kit** | Our app asks Android to open the normal camera app, or Android's photo picker | Google ML Kit, on the phone | **None** |
| B: built-in camera + ML Kit | Live camera preview inside our app | ML Kit | CAMERA |
| C: camera app + Tesseract | Like A | Tesseract (open source) | None, but less accurate |

**Why A.** Android has a standard "take a picture for me" request
(`ACTION_IMAGE_CAPTURE`). The camera app takes the photo and hands back only
that one file. Our app never controls the camera, so it needs no CAMERA
permission. The same idea works for choosing an existing photo: Android's
**photo picker** shows the gallery in a system screen and gives the app only
the photo the user taps, so no storage permission is needed either. This is
the "least privilege" principle: get exactly what you need for the task,
nothing more. The cost is a slightly less smooth flow (no frame guide).

### 4.2 OCR theory in short

**OCR** (optical character recognition) turns a picture of text into text.
Modern OCR uses neural networks in two stages: *detection* (find where text
is, as boxes) and *recognition* (read the characters in each box). ML Kit
returns text organised as **blocks → lines → elements (words)**, each with a
bounding box (its rectangle on the photo).

**ML Kit "bundled" vs "unbundled".** The bundled version ships the Latin-script
model inside our APK (a few MB bigger) and works offline from the first
launch. The unbundled version downloads the model through Google Play
services, which would need the network. We use the bundled one
(`com.google.mlkit:text-recognition`), Latin script only (Spanish, Catalan,
English...).

### 4.3 Keeping "no internet" true

ML Kit includes Google's *datatransport* library, which sends anonymous usage
statistics and adds `INTERNET` and `ACCESS_NETWORK_STATE` to the app's
**merged manifest** (Android merges the manifests of every library into the
final one). We delete them with `tools:node="remove"` in our own manifest.
Recognition still works, because the model is local; the statistics upload
just fails. The CI check that inspects the final APK for permissions proves
the removal worked on every build.

We also added a `<queries>` entry for `IMAGE_CAPTURE`. Since Android 11 apps
cannot see which other apps are installed unless they declare what they look
for. This lets the photo library find the camera app. It is *not* a
permission and grants no access to anything.

### 4.4 What happens to the photo

- The photo lands in our app-private cache folder (camera result, or a copy
  of the gallery photo), unreadable by other apps.
- We read it and **delete it immediately**, in a `finally` block so it is
  deleted even if reading fails. We do not keep receipt images: less stored
  data means less that can leak. (Keeping images, encrypted, could be a later
  feature.)
- We ask for no photo metadata (`requestFullMetadata: false`), so location
  data in the photo is never read.
- We do not resize the photo, because resizing writes a second copy.

### 4.5 Reading a receipt: the parser

The parser (`lib/util/receipt_parser.dart`) is pure Dart, so it is tested
with plain strings. It works in steps:

1. **Rebuild rows.** On receipts the label and the amount are in different
   columns ("TOTAL ............ 11,78"), and OCR often returns them as
   separate lines. Lines whose vertical centres are closer than half a line
   height are on the same row; we join them left to right.
2. **Total.** An amount is a number with exactly two decimals ("11,78",
   "1.234,56"). Requiring two decimals skips quantities, phone numbers and
   VAT rates. Then, in order of reliability:
   - rows with a strong keyword (TOTAL, IMPORTE TOTAL, A PAGAR...) that are
     *not* subtotal, VAT (IVA), discount, cash given (ENTREGADO) or change
     (CAMBIO) rows; if the row has no amount, look at the next row;
   - then weaker keywords (IMPORTE, TARJETA);
   - otherwise the largest amount on the receipt, because the total is
     never smaller than any single item.
   When several rows match, the last one wins: totals come after the items.
3. **Date.** Day-first formats used in Spain (16/12/2026, 16-12-26,
   16.12.2026) and ISO (2026-12-16). A candidate must be a real calendar date
   (31/02 is rejected: Dart would silently turn it into 3 March), not in the
   future and not older than 5 years. That filters out reference numbers
   that look like dates.
4. **Shop name.** The first of the top 5 rows that is mostly letters and is
   not a tax id (NIF/CIF), phone, web address, greeting or street address.
   Street words only count as an address when the row also has a number, so
   "Bar La Plaza" stays a name. Capitals are softened ("SUPERMERCADO SOL"
   → "Supermercado Sol").

**This is heuristics, not magic.** Receipts differ a lot, and OCR misreads
characters (a "5" read as "S"). That is why the app only *fills in* the form:
you check, pick a category and save. Anything not found is left as it was.

- *Alternatives:* a machine-learning model trained on receipts (much better,
  but needs training data or a cloud service, which breaks "nothing leaves
  the phone"); asking an AI API (same problem, plus cost).

### 4.6 Code structure

- `lib/services/receipt_scanner.dart`: gets the photo, runs ML Kit, deletes
  the file, calls the parser.
- `lib/util/receipt_parser.dart`: the pure logic.
- `TransactionForm` takes an optional `scanner`, so tests pass a fake one
  and no camera or ML Kit is needed to test the screen ("dependency
  injection": give an object its helpers instead of letting it create
  them).
- Errors show a plain message, never the raw error (which could include file
  paths).

### 4.7 Tests added

- `receipt_parser_test.dart`: a supermarket receipt and a restaurant bill
  (subtotal, VAT, cash and change present), amount on the next line, no
  keyword, impossible/future/old dates, merchant filtering, row grouping.
- `scan_flow_test.dart`: with a fake scanner, the Scan button fills amount,
  date and note; an unreadable receipt leaves the form empty with a message.

**A build failure we hit.** Release builds run **R8**, a tool that shrinks
the app by deleting unused code. The ML Kit plugin refers to Chinese,
Devanagari, Japanese and Korean recognisers that we deliberately do not
include, so R8 stopped with "missing class". `android/app/proguard-rules.pro`
tells R8 (`-dontwarn`) that those classes are intentionally absent; the app
only ever asks for the Latin recogniser. This only showed up in the release
APK build on GitHub, which is why CI builds a real APK and not just tests.
A second failure followed: Android **lint** (a tool that looks for common
Android mistakes during release builds) crashed inside the image_picker
plugin with an error in lint's own code. That is a tool bug, not a problem
in the app, so we turned off lint's release-build check
(`checkReleaseBuilds = false`, with a comment to re-enable it later). Our
Dart code is still checked by `flutter analyze`.

Lesson: wait for every check before merging.

What is *not* tested automatically: the real camera hand-off and ML Kit on a
phone. Those need a device, so they are checked by hand with the APK.

---

## Step 5: app lock, private recent-apps card, encrypted backups

### 5.1 App lock

**Decision (Roger's choice):** fingerprint, with the phone's PIN, pattern or
password as fallback. Alternatives were a separate app PIN (no permission,
but one more secret to remember and to lose) or both.

**How Android biometrics work.** The fingerprint sensor and the matching
run in a protected part of the phone (the Trusted Execution Environment).
Apps never receive fingerprint data. We call `local_auth`, Android shows its
own system dialog (`BiometricPrompt`), and we get back only *true* or
*false*.

**Permission.** This needs `USE_BIOMETRIC`, our first permission. It is a
*normal* permission (granted at install, no pop-up) because it gives no
access to data: it only lets us show that dialog. The CI check now allows
exactly this one (plus its old name `USE_FINGERPRINT`) and still fails on
anything else.

**Behaviour.**
- Off by default; you turn it on in Settings. Turning it on requires one
  successful unlock first, so nobody locks themselves out on a phone with
  no working screen lock.
- When locked, the app's screens are **not built at all** (not just covered),
  so nothing can leak through accessibility tools.
- It locks again after **1 minute** in the background. Shorter would lock you
  out every time you go to the camera app for a receipt; longer leaves more
  time for someone else.
- The setting lives in secure storage (Keystore-protected), not a plain file.

**Two Android changes it needed.**
- `MainActivity` now extends `FlutterFragmentActivity`, because Android's
  biometric dialog is built on "fragments".
- `minSdk` went from 24 to **28 (Android 9)**. The biometric library can crash
  on Android 8 and older with Flutter's default theme, and those versions
  have had no security updates for years. A security-focused app should not
  promise safety on a phone that cannot be patched.

**Possible later upgrade:** bind the database key itself to the fingerprint
(Keystore keys that need user authentication to be used). Then even a
rooted phone could not decrypt the data without your finger. More complex
(re-enrolling a fingerprint invalidates the key), so not now.

### 5.2 Hiding content in recent apps (FLAG_SECURE)

Android takes a screenshot of each app for the recent-apps screen. Setting
`FLAG_SECURE` on our window makes that card blank, and also blocks
screenshots and screen recording of the app, including by other apps (screen
recorders, malicious accessibility tools).

- *Trade-off:* you cannot screenshot your charts. Most banking apps make the
  same choice.
- *Alternative:* `setRecentsScreenshotEnabled(false)` hides only the
  recent-apps card, but exists only on Android 13+, so older phones would
  stay exposed.

### 5.3 Encrypted backups

**Why.** The database key lives in the phone's Keystore and is never backed
up, so if the phone is lost or reset the data is gone. A backup file solves
that, but a file outside the app needs its own protection.

**Theory: deriving a key from a password.** A password is short and
guessable; an encryption key must be 256 random-looking bits. A **key
derivation function** (KDF) turns one into the other. A good password KDF
is deliberately *slow and memory-hungry*, so an attacker with a stolen file
can only try a few guesses per second instead of billions.
- **Argon2id** (chosen) won the Password Hashing Competition and is OWASP's
  first recommendation. We use OWASP's minimum: 19 MiB of memory, 2 passes.
  The memory cost is what defeats graphics cards, which have lots of cores
  but little memory per core.
- *Alternatives:* PBKDF2 (older, only time-hard, so graphics cards do well
  against it), scrypt (good, but Argon2id is the newer standard).
- A random 16-byte **salt** per file means the same password gives a
  different key each time, so precomputed tables are useless.

**Theory: authenticated encryption.** **AES-256-GCM** encrypts *and*
produces a 16-byte tag (MAC). On decryption, if a single bit of the file
changed, the tag check fails and nothing is returned. The file header
(format version, Argon2 settings, salt, nonce) is passed as "additional
authenticated data", so it cannot be tampered with either. A random 12-byte
**nonce** per file guarantees the same key is never used twice with the same
nonce, which GCM requires.
- A wrong password and a damaged file both just fail the tag check, and the
  app shows one message for both. An attacker learns nothing.
- We use the well-known `cryptography` package and standard algorithms.
  Rule: never invent your own cryptography.

**File format.** `BUDGETBK` magic, version, Argon2 settings, salt, nonce,
ciphertext, tag (see `lib/services/backup_crypto.dart`). Storing the Argon2
settings in the file lets future versions raise the cost while still opening
old backups. On reading, absurd settings are refused, so a malicious file
cannot make the phone allocate gigabytes of memory.

**Where it is saved.** Android's system file dialog (Storage Access
Framework): you choose phone storage, Google Drive, etc. No storage
permission is needed, because Android gives the app only the chosen file.

**Restoring safely.** A backup is input from outside, so it is untrusted
even after decrypting (you might pick someone else's file):
1. File size limit (50 MB).
2. drift's `fromJson` checks every field's type; unknown enum values fail.
3. Backups from a newer app version are refused.
4. Inside one database **transaction**: delete current data, insert the
   backup (parents before children). The database rules (amount > 0,
   existing category, lengths) apply. Any failure rolls everything back, so
   your current data is untouched.
5. You confirm "Replace all data?" before it happens.

The key derivation runs on a background **isolate** (Dart's separate
thread) so the screen does not freeze for the second or two it takes.

### 5.4 Tests added

- `backup_test.dart`: round trip; no plain text in the file; different files
  for the same input; wrong password; any changed byte (header, body or tag)
  detected; absurd header settings refused; full export → encrypted file →
  restore gives identical tables; invalid contents (negative amount, missing
  category, wrong type, unknown enum, newer version, broken JSON) change
  nothing.
- `lock_test.dart`: starts locked only when enabled; failed fingerprint
  stays locked; relock after 1 minute, not after 30 seconds; cannot enable
  without a screen lock or without one successful unlock; the locked app
  builds no data screens; turning the lock on from Settings.
- `test/helpers.dart`: fake authenticator and settings, because widget tests
  cannot show a real fingerprint dialog.

Not tested automatically: the real fingerprint dialog, `FLAG_SECURE`, and
the system file dialogs. Those need a phone: check them with the APK.

## Step 5b: Catalan, Spanish and English

**Your request:** switch "seamlessly" between Catalan, Spanish and English.
Done before sync on purpose: sync adds screens, and it is cheaper to make
every new screen translatable from day one than to go back later.

### Theory: internationalisation (i18n) and localisation (l10n)

- **Internationalisation** (*i18n*: "i", 18 letters, "n") means preparing the
  code so no visible text is written inside it. Each text gets a *key*
  (`noEntriesThisMonth`) and the code asks for it: `l.noEntriesThisMonth`.
- **Localisation** (*l10n*) means providing the texts for each language
  (the *translations*), plus local formats for dates and numbers.
- A **locale** is a language, optionally with a region: `ca`, `es`,
  `en_US`. Flutter picks texts, date names and built-in button texts
  ("OK", "Cancel", the date picker) from the current locale.

### How Flutter does it: gen-l10n and ARB files

- Texts live in **ARB files** (Application Resource Bundle, JSON with a few
  rules): `lib/l10n/app_en.arb`, `app_es.arb`, `app_ca.arb`. English is the
  *template*: every key is defined there, with a description of its
  placeholders under `"@key"`.
- Flutter's **gen-l10n** tool (switched on by `generate: true` in
  `pubspec.yaml`, configured in `l10n.yaml`) turns them into Dart code:
  `AppLocalizations` with one method per text. A typo in a key is then a
  *compile error*, not a blank label at runtime.
- **Placeholders:** `"{category}: {percent} % of budget used"`. Each language
  can put them in a different order, which joining strings in code could
  never do.
- **Plurals** use the ICU message format:
  `{count, plural, =1{Added 1 recurring entry} other{Added {count} ...}}`.
  Catalan and Spanish have their own forms ("S'ha afegit 1 moviment
  periòdic" / "S'han afegit 3 moviments periòdics").
- `nullable-getter: false` makes `AppLocalizations.of(context)` return a
  value, not a "maybe null", so every screen writes `l.someText` without
  `!`.
- Every screen starts its `build` with
  `final l = AppLocalizations.of(context);`. The texts are read during
  build, so a language change simply rebuilds with new texts.

*Alternatives considered:* the `easy_localization` or `slang` packages.
They work well, but they are extra dependencies (security rule: as few as
possible), and gen-l10n is Flutter's own, documented tool. No new package
was needed at all: `material_ui` already includes the built-in translations
for Catalan and Spanish.

### Switching instantly, without a restart

1. Settings shows four choices: **Device language** (the default), English,
   Español, Català. Language names are written in their own language, so
   someone who cannot read the current language can still find theirs.
2. The choice goes to a small `LanguageController` (a `ChangeNotifier`,
   in `lib/services/language.dart`).
3. The app's top widget listens to it and rebuilds `MaterialApp` with the
   new `locale`. Every screen, date ("desembre", "diciembre") and system
   dialog changes at once. That is the "seamless" part.
4. The choice is saved (secure storage key `language_v1`) and loaded on the
   next start. An unknown stored value is ignored instead of crashing.

It was first called "Phone language"; with the laptop version it became
"Device language" (Roger's catch). "Device language" passes `locale: null`, so Flutter follows the device's
setting and falls back to English for any other language.

*Why secure storage for something not secret?* It was already there for the
database key and the lock setting. Adding `shared_preferences` just for this
would be one more dependency for no gain.

### Money stays "12,50 €" in every language

Amounts are formatted with the Spanish number format (`es_ES`) in all three
languages: comma for decimals, euro sign after. The app is EUR-only, and
showing "€12.50" when switching to English would make the same number look
different, which is confusing when you switch back and forth. English-
speaking users in Spain see euros written this way every day anyway.

### Translating the starter categories (database schema v3)

The categories created on first start ("Groceries", "Eating out", ...) are
stored in the database, so they cannot simply be looked up as keys.

- **Decision:** a new nullable column `builtinKey` on `Categories`
  (`groceries`, `eatingOut`, ...). The screen shows `l.catGroceries` when a
  category has a key, and the stored name when it does not
  (`displayName` in `lib/l10n/category_names.dart`).
- Categories you create yourself later will have no key and keep exactly
  what you typed: free text cannot be translated automatically.
- *Alternative:* store one name per language in the database. More columns,
  and every new language would need a migration. Rejected.
- *Alternative:* translate by matching the English name at display time.
  Breaks as soon as you rename a category. Rejected.

**Migration v2 → v3** (the third one, same recipe as step 2): add the column,
then run `fillBuiltinKeys()`, which tags every untagged category whose name
is exactly a starter name. It uses raw SQL with *bound parameters* (`?`)
because inside a migration the generated Dart classes describe the newest
schema, not the one being upgraded. The migration test checks that
"Groceries" gets `groceries` and a user-made "Pets" stays untagged.

**Old backups:** a backup made before this version has no `builtinKey`. After
restoring a backup from schema 1 or 2, `fillBuiltinKeys()` runs inside the
same transaction, so restored starter categories are translated too.

### Backup errors became codes, not sentences

Before, the backup code threw errors with English messages. Now it throws a
`BackupProblem` code (`wrongPassword`, `tooBig`, ...) and only the Settings
screen turns it into text, in the current language. Rule of thumb: logic
code produces *facts*, the screen decides the *words*. The fingerprint
dialog's "reason" text is likewise passed in from the screen.

### Tests added

- `language_test.dart`: picking Català in Settings switches the Settings
  screen and then the home screen at once, and saves `ca`; a saved Spanish
  choice is used on start; unknown or unsupported codes are ignored;
  starter categories translate while your own do not; **every key in the
  English file exists in the Spanish and Catalan files** (so a forgotten
  translation fails CI).
- `backup_test.dart`: a schema-2 backup without `builtinKey` gets its keys on
  restore.
- `migration_test.dart`: v2 → v3.
- Widget tests use `MemoryLanguageSettings` (in `test/helpers.dart`), because
  real secure storage needs a phone.

### How to add or change a text (for you, later)

1. Add the key to `app_en.arb`, then the same key to `app_es.arb` and
   `app_ca.arb`.
2. Run `flutter pub get` (or `flutter gen-l10n`): `l.yourKey` now exists.
3. Use it in the screen. Commit the ARB files and the regenerated
   `lib/l10n/app_localizations*.dart`.

## Step 5c: choosing a license

**Why a license at all.** By law, whoever writes code owns its copyright
automatically. A public repository *without* a license is "all rights
reserved": people may look at the code, but have no right to copy, change or
share it, not even friends installing the APK. A license is the owner's
written permission, given once to everyone.

**Options considered** (your choice: Apache 2.0):

| License | In one line | Why / why not |
|---|---|---|
| MIT | Do anything, keep my name, no warranty | Shortest and most common; no patent clause |
| **Apache 2.0** | Like MIT, plus a patent grant and "say what you changed" | Chosen: same freedom for friends and family, and contributors cannot later sue users over patents in code they gave |
| GPL 3.0 | Copies and changed versions must stay open source | Stops closed forks, but the app uses Google's ML Kit, which is free but closed source; mixing GPL with it is a grey area |

**What Apache 2.0 asks of anyone who redistributes the app:** include the
license text, keep copyright notices, mark files they changed. It gives no
warranty ("AS IS"), which protects you if a bug loses someone's data.

**Our side of the deal.** The app ships other people's libraries (MIT, BSD,
Apache), and their licenses also say "keep the notice". Flutter collects
every package's LICENSE file at build time; Settings → *Open-source
licenses* shows them all (Flutter's `showLicensePage`), with ours on top.

**Files:** `LICENSE` (the standard, unmodified Apache 2.0 text, so GitHub
recognises it and shows "Apache-2.0" on the repository page) and a License
section in the README. Changing the license later is possible for future
versions, but copies already shared keep the license they came with.

## Step 6a: change tracking, the first part of sync

The full sync plan (pairing, encryption, Windows app) is in the sync design
doc. Step 6a builds the part that needs no network at all: every row learns
*who it is* on every device and *when it last changed*, and two databases
can merge. Everything here is tested with two in-memory databases playing
"phone" and "laptop".

### Theory: why integer ids are not enough

Until now each row had an `id` that SQLite counts up: 1, 2, 3... The phone's
entry 7 and the laptop's entry 7 are different entries. So each row now also
gets a **syncId**: 128 random bits written as 32 hex characters. Random, not
counted, so two devices never invent the same one (the chance is about
1 in 10^38). The integer `id` stays for local links, because it is small and
fast; when rows travel, links are rewritten as syncIds
(`categorySyncId`), and the receiver turns them back into its own ids.

Some ids are chosen on purpose instead of randomly:

| Row | syncId | Why |
|---|---|---|
| Starter category | `builtin:groceries` | Both devices create "Groceries" on first start; the same id makes sync merge them instead of showing two |
| Budget | `budget:<category syncId>` | One budget per category, on every device |
| Entry made by a recurring bill | `rec:<bill syncId>:2027-01-01` | If phone and laptop both create January's rent before syncing, it is the same row, not two |

### Theory: which edit is newer? Hybrid logical clocks

"Newest wins" needs a time stamp, but phone clocks are not exact and can
even jump back (manual change, time zone bugs). A **hybrid logical clock**
(HLC) mixes the wall clock with a counter:

- A stamp is `milliseconds-counter-deviceId`, e.g.
  `001767614400000-0000-3f9a1c2b4d5e6f70`.
- Each new stamp is bigger than every stamp this device has **made or seen**:
  if the wall clock is behind, the counter goes up instead.
- When a change arrives from another device, the clock *observes* its stamp,
  so the next local edit is newer than it. This preserves cause and effect:
  if you edit on the laptop *after* seeing the phone's edit, the laptop's
  edit wins.
- Numbers are zero-padded, so comparing two stamps **as text** compares them
  in time order. An exact tie (same millisecond and counter) is broken by
  the device id, so both devices pick the same winner.

*Alternatives:* plain wall-clock time (breaks when a clock is wrong), a
simple counter per device ("vector clocks", exact but the stamps grow with
every device and are harder to explain). HLC is what databases like
CockroachDB use, and it is about 80 lines here (`lib/data/sync_clock.dart`).

### Theory: deletes are tombstones

If the phone simply erased a row, the next sync would look like "the laptop
has a row the phone lacks", and the laptop would send it back. So deleting
now sets `deleted = true` with a new stamp. That marked row is a
**tombstone**: it travels like any other change and tells the other device
to hide the row too. Every query (lists, totals, charts, budgets, recurring
bills) now ignores deleted rows. Clearing old tombstones (for example after
90 days, once every paired device has seen them) comes with step 6d.

### The merge rule: last writer wins, per row

`applyChanges` (in `lib/data/sync_changes.dart`):

1. Rows are applied parents first: categories, recurring bills, entries,
   budgets, so a link always points at something that exists.
2. For each incoming row, find ours with the same syncId. If ours has the
   same or a newer stamp, keep ours. Otherwise replace it, or insert it.
3. Everything runs in **one database transaction**. One bad row (negative
   amount, link to an unknown category, wrong type, bad stamp, unknown
   table) and nothing at all changes. Data from another device is treated
   as untrusted input, exactly like a backup file.
4. Applying the same list twice changes nothing (it is **idempotent**), so
   a sync cut halfway can simply run again.

The recurring bill's `generatedCount` is not synced and not stamped: each
device counts for itself, and the fixed `rec:` ids stop duplicates.

*Alternatives considered:* merging field by field (keep the phone's new
amount *and* the laptop's new note: fairer, much more code for something
rare for one person), and CRDTs (data types that always merge, used by
collaborative editors: heavy for four small tables).

### The migration (schema v4)

SQLite cannot add a `UNIQUE` column to a table that already has rows,
because every row would need a different value at once. drift's
`alterTable` rebuilds each table instead: create the new table, copy every
row while filling the new columns, drop the old one, rename. The copy fills
a random syncId with SQLite's own `randomblob(16)`, the special ids above,
and the oldest possible stamp (`000000000000000-0000-<device>`), so any edit
made after the update wins. A new small table, `sync_meta`, stores this
device's random id. The migration test builds a real v3 database with a
category, bill, entries and a budget, upgrades it and checks every id,
stamp and link.

Old backups (schema 1-3) get the same treatment when restored, so they are
ready to sync too.

### Tests added

- `sync_test.dart` (18 tests): stamp order and ties; the clock never goes
  backwards and jumps past stamps it has seen; starter categories merge; an
  entry travels with its category link; the newest edit wins on both
  devices; deletes travel and do not come back; syncing twice changes
  nothing; one budget per category across devices; a recurring bill created
  on both devices is not doubled; a new category and its entries arrive
  together; six kinds of bad input are rejected with nothing changed; an
  old backup restores ready to sync.
- `migration_test.dart`: v3 to v4.
- Tests use a fake clock that is moved by hand, so "which edit is newer" is
  certain and the tests never depend on timing.

## Step 6b: the Windows (laptop) version

One Flutter code base, two platforms. Most of the app already worked on
Windows; only the parts that talk to Android directly needed a Windows
twin. CI now builds a Windows zip next to the APK.

| Part | Android | Windows | What changed |
|---|---|---|---|
| Encrypted database | sqlite3mc | sqlite3mc, compiled for Windows by the `sqlite3` package's build hook | Nothing |
| Database key | Android Keystore (flutter_secure_storage) | The same package: the value is encrypted with AES-GCM, and that key sits in Windows Credential Manager, which Windows protects with your account login (DPAPI) | Nothing |
| App lock | Fingerprint / phone PIN | Windows Hello (fingerprint, face or PIN), same `local_auth` package | Nothing |
| Receipt scanning | Camera app + ML Kit | Hidden | `ReceiptScanner.isAvailable`: ML Kit has no Windows version |
| Backup dialogs | `flutter_file_dialog` (Storage Access Framework) | `file_selector`, the Flutter team's own package (normal Save / Open dialogs) | `BackupService` picks by platform |
| Screenshots blocked | `FLAG_SECURE` | `SetWindowDisplayAffinity(WDA_EXCLUDEFROMCAPTURE)` in `windows/runner/flutter_window.cpp` | 1 line of C++ |

**Theory: plugins and platforms.** A Flutter plugin is Dart code plus one
native implementation per platform ("federated plugins":
`local_auth_android`, `local_auth_windows`...). When you build for Windows,
Flutter only includes the Windows parts. A plugin with no Windows part
(ML Kit, flutter_file_dialog) still compiles, but calling it fails, so the
app must not call it there. That is why the Scan button checks
`Platform.isAndroid || Platform.isIOS`, and backups check for a desktop.

**Why `file_selector` and not a bigger package like `file_picker`:** it is
maintained by the Flutter team, it covers exactly Save and Open, and it
needs no permissions. On a desktop the dialog returns the real file, so,
unlike on Android, the app must never delete it after reading.

**Why `WDA_EXCLUDEFROMCAPTURE`:** it is Windows' equivalent of
`FLAG_SECURE`. Screenshot tools, screen recorders and screen sharing see
nothing where the window is. It needs Windows 10 version 2004 (2020) or
newer; older versions show the window black in captures instead, which is
also safe.

**Things you will notice on Windows:**

- The app is unsigned, so the first start shows a SmartScreen warning
  ("Windows protected your PC"): click *More info*, then *Run anyway*. A
  code-signing certificate costs money every year; not worth it for a
  family app (decided in the sync design).
- Its data lives in your user's AppData folder, encrypted like on the phone.
  The laptop starts empty; step 6c/6d brings sync.

**A build problem and its fix.** The first Windows build in CI failed
inside `local_auth_windows` (the Windows Hello plugin): it uses an old,
experimental form of C++ coroutines that the newest Visual Studio refuses
by default. Microsoft's own error message names a switch,
`_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS`, which
`windows/CMakeLists.txt` now sets for the plugins. It is a temporary bridge:
when the plugin is updated, the line can go.

**Not tested here:** this repository's tests run on Linux, so the Windows
build is only compiled by CI. Check it on your laptop with the zip.

## Step 6c: pairing and the encrypted connection (the engine)

This step builds and tests everything that happens *on the wire*: device
identities, pairing, the encrypted connection and the sync conversation. The
screens (QR code, "Sync now") and the INTERNET permission come in step 6d,
so the app on your phone does not change yet. All of it is tested with real
TLS connections between two databases on the same machine.

### Theory: TLS, certificates and pinning

**TLS** is the protocol behind the padlock in a browser. It does two jobs:
it *encrypts* everything (nobody on the Wi-Fi can read it) and it
*authenticates* the other side (you know who you are talking to). The
second job uses **certificates**: a public key plus a name, signed.

On the web, a certificate is trusted because a certificate authority
(Let's Encrypt, DigiCert...) signed it. At home there is no authority, and
we do not want one. Instead each device makes a **self-signed** certificate
and we use **pinning**: each device remembers the exact certificate of the
other, by its **fingerprint** (a SHA-256 hash of the certificate, 64 hex
characters). A connection to anything else fails during the TLS handshake,
before a single byte of data is read.

We use **mutual TLS**: both sides show a certificate. The phone checks the
laptop's fingerprint (`onBadCertificate` returns true only for the saved
one), and the laptop's TLS server trusts exactly the certificates of paired
devices (its trust list is built from them). A stranger's certificate is
rejected by TLS itself, which the tests prove.

*Why P-256 keys:* elliptic-curve keys are small and fast, and every TLS
library supports P-256. *Why `basic_utils`:* Dart can *use* certificates but
cannot *create* them; this pure-Dart package (built on PointyCastle) does
that once per device. It is a new dependency, reviewed in SECURITY.md.

### Pairing: how two devices come to trust each other

The laptop opens a **pairing window** (2 minutes, one device) and shows a
QR code: `budgetsync://pair?h=<address>&p=<port>&f=<fingerprint>&s=<secret>`.

1. **QR (main way):** the phone connects *without* its own certificate (it
   is not trusted yet) and accepts the laptop only if the certificate matches
   `f`. Inside the encrypted connection it sends its certificate and the
   one-time secret `s`. The laptop checks the secret (in constant time, so
   timing reveals nothing), shows "Pair with Phone? Code 123456" and waits for
   your OK.
2. **Typed address (backup):** the phone connects to the address you typed
   and accepts whatever certificate it gets, *for now*. Both devices compute
   a 6-digit code from both fingerprints. If a stranger sat in the middle,
   the two devices would see different certificates and different codes. You
   compare the codes and confirm on both screens. Bluetooth pairing works
   the same way ("numeric comparison").

Afterwards each device stores the other's certificate in secure storage
(`PeerStore`), not in the synced database: which devices *this* device trusts
is its own decision. "Forget device" removes it, and the next connection
fails.

### The sync conversation

Messages are JSON, each preceded by 4 bytes giving its length ("framing").
Messages over 32 MB are refused, and every wait has a timeout, so a broken
or hostile peer cannot exhaust memory or hang the app.

1. Phone → laptop: "the newest stamp I have received from you is X".
2. Laptop → phone: its changes newer than X, plus "the newest I have from
   you is Y".
3. The phone applies them (step 6a's merge rules) and sends its changes
   newer than Y.
4. The laptop applies them and answers "done". Both save the newest stamp
   they received (the **cursor**), so the next sync sends only new changes.

This works with any number of devices: each device keeps one cursor per
partner, so your phone can sync with the laptop and with the Linux desktop.

### Defences, and the tests that prove them

| Defence | Test |
|---|---|
| A fake laptop (other fingerprint in the QR) fails the handshake | `a QR code with another fingerprint is refused` |
| A wrong pairing secret is refused before you are asked anything | `a wrong secret is refused and nothing is asked` |
| Pairing only works while the window is open | `pairing needs an open window` |
| Saying "no" on the laptop pairs nothing on either side | `saying no on the laptop pairs nothing` |
| An unpaired device cannot sync | `an unpaired device cannot sync` |
| A forgotten device is refused | `a forgotten phone is no longer accepted` |
| Only home addresses (10.x, 172.16-31.x, 192.168.x, local IPv6) | `only home addresses are allowed` |
| A QR code is untrusted input and checked field by field | `QR text is checked before use` |

---

## Step 6c (side quest): the Linux desktop version

You also use a Linux desktop, so CI now builds a Linux version too (a
`.tar.gz`; unpack it and run `bundle/budget_app`). It is the same code as
Windows, with three differences:

| Part | Linux |
|---|---|
| Database key | Your desktop's keyring (GNOME Keyring or KWallet, through libsecret). Without a keyring the app does not start: it never stores the key unprotected |
| App lock | Not available: `local_auth` has no Linux version. The switch explains it. A separate app password could cover this later |
| Blocking screenshots | Not possible: Linux desktops (X11, Wayland) offer apps no such switch |

"Phone language" also became "Device language", and the lock texts no
longer mention a phone, since the app now runs on three kinds of device.

## Feedback 1: a date field that looks like a field

**What you saw.** In the recurring form, the start date was a `ListTile`: a
line of text with an icon. Between two outlined text boxes it looked like a
label, so nothing told you it could be tapped.

**What changed.** A small shared widget, `DateField` in
`lib/ui/form_fields.dart`, draws the date inside the same outlined box as the
text fields (`InputDecorator` with `OutlineInputBorder`), with the label on
the border ("Date", "First date") and a calendar icon on the right. Tapping
anywhere in the box opens the date picker. When the date can't change (an
existing recurring bill keeps its schedule) the box is greyed out and says
why underneath. Both the entry form and the recurring form use it, so they
look the same.

**Why this way.**

- *Reuse the look of the text fields* rather than invent a new control: you
  already know an outlined box means "you can change this".
- *`InputDecorator` instead of a read-only `TextFormField`*: a read-only text
  field would still take keyboard focus and show a text cursor on desktop,
  which feels wrong for something you pick from a calendar.
- *Alternatives considered*: a button with the date as its text (looks like
  an action, not a value), or an inline calendar (takes half the screen).

**A test lesson.** The taller forms pushed the Save button below the edge of
the 800×600 test screen. A `ListView` only builds the rows near the screen,
so the tests now close the keyboard first (a focused text field keeps
scrolling itself back into view), scroll the list until the button exists,
then scroll it fully into view. See `tapInForm` in `test/app_flow_test.dart`.

## Feedback 2: salary dates by rule

**What you asked.** Besides a fixed date, a recurring entry should follow
the usual salary patterns: beginning, middle or end of the month, last
Friday, first Monday...

**What you get.** Monthly and yearly entries have a new *Which day* choice:

- same day number as the first date (the old behaviour, the default);
- 1st, 15th, or last day of the month;
- first or last working day (Monday to Friday);
- first, second, third, fourth or last *weekday* of the month, with a
  second choice for the weekday ("Last Friday of the month").

With a rule, the date field becomes *Starting from*, and under it the app
shows the date of the first real entry, so you can check the rule does what
you expect. Weekly entries don't show the choice: "last Friday of the
week" makes no sense.

**How the dates are computed** (`lib/data/recurrence.dart`):

- `ruleDate(year, month, rule, weekday)` gives the rule's date in one month.
  Two Dart tricks do most of the work: `DateTime(year, month + 1, 0)` is the
  last day of `month` (day 0 of the next month), and months above 12 roll
  into the next year, so the code can simply add months.
- Weekdays use arithmetic instead of loops: from the 1st, move forward
  `(wanted weekday − weekday of the 1st + 7) mod 7` days to reach the first
  one, then add 7 days per extra week. For "last", go back from the last
  day the same way.
- `occurrence(start, frequency, n, rule: ...)` finds the rule's date in the
  start month. If that day has already passed (start on the 20th, rule
  "1st"), the series starts one period later. Then entry *n* is simply *n*
  months (or *n* × 12 for yearly) after that. As before, every date is
  computed from the start, never from the previous entry, so short months
  can't make the dates drift.

**Database (schema v5).** Two new columns on recurring entries: `dayRule`
and `ruleWeekday`. Both are *nullable*, and null means "no rule", which is
what every existing entry gets after the upgrade. This also keeps old
backups and rows synced from a not-yet-updated device readable, because a
missing value is simply null. The `fromXToY` migration adds the columns, and
a migration test checks that a v4 entry survives unchanged.

**Why not something else.** A free-text rule ("last fri") would need a
parser and could be mistyped. A full calendar rule system (like the
repeating events in calendar apps) is far bigger than salary dates need.
Bank holidays are not handled: they differ by country and region, and the
list changes every year. If your salary moves because of a holiday, edit
that one entry.

**Tests.** `recurrence_test.dart` covers February in normal and leap years,
months starting or ending on a weekend, a weekday that falls on the 1st or
on the last day, the "already passed" case, and yearly rules.
`database_test.dart` checks the generated entries, `app_flow_test.dart` the
form, and `migration_test.dart` the v4 → v5 upgrade.

## Feedback 3: budgets as a percentage of income

**What you asked.** A budget like "Invest 10 % of everything I earn this
month", instead of working out the euros yourself.

**What you get.** In the budget dialog, a switch between *Amount* and *% of
income*. You type the percentage (up to 2 decimals, at most 100 %), and a
line underneath shows what it is worth this month, for example "200,00 €
this month, from 2.000,00 € of income". In the list, the category shows its
percentage: "Leisure · 10 %".

**Which income counts.** All income entries of the month, from every income
category (not only the salary), **plus recurring income still due later
this month**. Without that second part, a budget would be 0 € until payday,
and every expense before it would look "over budget". If a month has no
income at all, a percentage budget shows "No income this month yet" and
gives no alerts.

Alternative considered: last month's income. It is known from day 1, but
it's wrong whenever income changes (a bonus, a new job), and "10 % of what
I earn this month" is what you described.

**How it is stored (schema v6).** Budgets get one new nullable column,
`percentBp`, in *basis points*: hundredths of a percent, so 10 % = 1000 and
12,5 % = 1250. Whole numbers again, for the same reason money is stored in
cents: no rounding surprises from decimals. Typing a percentage reuses the
amount parser (`12,5` → 1250), which already accepts at most 2 decimals.

`limitCents` stays required. For a percentage budget it keeps what the
budget was worth on the day you saved it, so a device still running an
older version of the app shows a sensible fixed amount instead of
breaking. The current amount is always computed on the fly:
`percentOf(income, bp) = (income × bp + 5000) ÷ 10000`, where the +5000
rounds to the nearest cent.

**Tests.** Rounding in `percentOf`; a percentage budget with no income, then
with two income sources and income from another month that must not count;
a recurring salary on the last Friday that is not booked yet but counts;
the dialog end to end; and the v5 → v6 migration.

## Step 6d: the Sync screen

Step 6c built the engine (certificates, pairing, the sync conversation) as
tested code with no buttons. Step 6d puts it on screen: **Settings › Sync
with your devices**.

### Two roles: one waits, one connects

A connection always has a side that waits (the *server*) and a side that
calls (the *client*). We made **computers wait and phones connect**:

- A phone changes Wi-Fi, sleeps, and Android stops apps in the background.
  A computer sits on the same desk, on the same network, with the app open.
- Only one side needs a fixed "door" (a port, here **47800**). The phone
  remembers the computer's address and port from pairing.
- Alternatives considered: the phone waits (Android kills background
  servers, and every computer would have to find the phone); both wait and
  discover each other with mDNS/Bonjour (automatic, but more code, more
  network noise, and Android needs extra setup for it). Typing or
  photographing the address once is simpler and easier to secure.

The computer listens **only while the Sync screen is open**: leaving the
screen closes the door. Less time listening means less time anyone on the
Wi-Fi could even try.

A computer can also connect to another computer by typing its address, so
your Windows laptop and Linux desktop can sync with each other too.

### Pairing, as you see it

On the computer, *Pair a phone* opens a 2-minute window and shows a QR
code. The QR code holds `budgetsync://pair?h=<address>&p=<port>&f=<the
computer's certificate fingerprint>&s=<one-time secret>`.

On the phone, *Pair with a computer › Take a photo of the QR code* opens
the phone's camera app (no camera permission, same as receipts). ML Kit's
barcode reader finds the QR code in the photo, then the photo is deleted.
The phone connects, accepts the computer **only** if its certificate matches
the fingerprint from the QR code, and sends its own certificate and the
secret. The computer then asks you: *Pair with Android? Only accept if
Android shows this same code: 123 456*. You press *Pair*, and each device
saves the other's certificate.

If the photo fails, *Type the address* does the same with the address shown
under the QR code. Then there is no fingerprint to check against, so both
screens show a 6-digit code computed from both certificates. If someone
sat in the middle, each device would see a different certificate, and the
codes would differ. That is why the phone asks "Does the other computer show
this code?" before going on.

Why a photo instead of a live camera scanner? A live scanner needs the
CAMERA permission. Taking a photo with the camera app needs none, reuses
the receipt code path, and the QR code stays on screen long enough.

### Syncing and forgetting

Each paired device appears under *Paired devices*. On the phone, the sync
button next to the computer runs one sync and shows "Synced with Laptop:
3 sent, 5 received". If the computer is not reachable, the message says to
open its Sync screen and check that both are on the same Wi-Fi.

*Forget* removes the device's certificate. On a computer it also restarts
the listener, because the list of trusted certificates is fixed when
listening starts. A forgotten device fails the TLS handshake from then on.
Data already copied stays on both devices: forgetting stops future syncs,
it does not delete anything.

### The internet permission, and keeping ML Kit quiet

Until now the Android app had **no INTERNET permission at all**: the
strongest possible promise, since Android itself blocked every connection.
Sync needs a network connection, and Android has no "home network only"
permission. So, as you chose, the app now has INTERNET, and the fence moved
into our code:

1. every address is checked against the home ranges (192.168.x, 10.x,
   172.16–31.x, local IPv6) on both sides (`isHomeAddress`);
2. the phone connects only when you pair or press sync;
3. TLS accepts only the certificate pinned at pairing.

The catch: libraries could now use INTERNET too. ML Kit includes Google's
*datatransport* library, which sends usage statistics through a component
called the CCT backend. Our manifest removes that component (and the
ACCESS_NETWORK_STATE permission it wants), so the statistics have nowhere
to go. CI reads the built APK and fails if any permission besides INTERNET
and USE_BIOMETRIC appears, or if the CCT backend comes back.

Alternatives considered: Bluetooth (needs location or nearby-devices
permissions and is slow); a separate "sync" app with the permission (two
apps to install and trust); no sync (you asked to learn it).

### On computers: firewalls

Windows asks, the first time the app listens, whether to allow it on
private and public networks: allow **private** only. Linux desktops often
have no firewall on; with `ufw`, allow port 47800 from the home network.

### Tests

`test/sync_screen_test.dart` checks the phone's screen with nothing paired
(and that an internet address like 8.8.8.8 is refused before connecting),
the computer's QR code and its 2-minute expiry, and forgetting a device.
The countdown reads the time through `SyncSetup.now`, so the test can
fast-forward 2 minutes. The pairing conversation itself runs over real TLS
in `sync_network_test.dart` (step 6c). A widget test can't easily drive a
real client against the screen's own server: the server runs on the
test's fake clock, which only moves when the test says so.

## Your logo and the green colours

You designed the logo: an orange sun, a rising green stroke and a navy arc.
This step makes it the app's icon everywhere and takes the app's colours
from its green.

### One script makes every icon

`tool/make_icons.py` turns `docs/logo/logo-source.png` into all the icon
files, which are committed. To change the logo later, replace the source
and run `python3 tool/make_icons.py docs/logo/logo-source.png`. Python is
needed only for that, not to build the app.

1. **Cut out the background.** Your image is the logo on white. Each pixel
   is a mix of white and one of the three logo colours (smooth edges are
   in-between pixels). The script finds the nearest logo colour and how
   far the pixel is from white towards it; that becomes its opacity. So
   the edges stay smooth on any background, with no white halo.
2. **Android adaptive icon.** Since Android 8, an icon is two layers of
   108 dp: a background (white for us) and a foreground (the logo). Each
   phone maker cuts them into its own shape (circle, rounded square...)
   and shows only the middle 72 dp. Google's "safe zone" is a circle of
   66 dp, so the logo must fit inside it. The logo is lopsided (the green
   tip sticks out at the top right), so instead of centring its box, the
   script finds the smallest circle around it and centres that.
3. **Themed icon.** Android 13 can tint all icons in one colour to match
   the wallpaper. The *monochrome* layer is the logo's shape in one colour.
4. **Windows** gets an `.ico` file holding 16 to 256 px versions, and
   **Linux** a 256 px PNG that the window loads at start-up. Both show the
   logo on a white rounded square, because the navy arc would disappear
   on a dark taskbar.

Alternative considered: the `flutter_launcher_icons` package does the same
from a config file. It adds a dependency and doesn't cut out the
background or fit lopsided logos, so a short script we can read was
simpler.

### Colours from one seed

Material 3 builds the whole palette (buttons, switches, cards, dark mode)
from one *seed* colour. We changed the seed from Flutter's teal to the
logo's green, `#06976C` (`brandGreen` in `lib/main.dart`). By default
Material softens the seed into a calmer tone; the *fidelity* variant keeps
the main colour close to the seed itself, so buttons match the logo.

The orange stays only in the logo, as you preferred. Gold or orange next
to green tends to look busy. If you ever want a warning colour for budget
alerts, the orange would work well there. The navy could become the text
colour, but Material's own dark grey text already looks almost the same.

The logo also appears on the lock screen and on the Licenses page, on its
white tile so it reads in dark mode too.

## Releases and automatic updates

**The problem.** Every new APK meant uninstalling the old one, which
deletes your data. Two things cause it:

1. *Signing.* Android installs an update only if it is signed with the same
   key as the installed app. CI builds were signed with a throwaway key
   until you create the permanent one (RELEASING.md).
2. *Version code.* Android also refuses an update whose internal number
   (`versionCode`) is lower than the installed one. Ours was always 1.

**Version codes from the clock.** `scripts/build_args.sh` sets the build
number to the minutes since 1 January 2026. Time only goes forward, so any
build is "newer" than everything built before it, whether it came from a
pull request, main, or a release. Alternatives considered: the CI run
number (each workflow counts separately, so a release could get a lower
number than a CI build you installed), and the number of commits (can go
down after a squash merge). Windows limits each part of a version to
65,535, so Windows builds skip the number: there, unpacking the new folder
over the old one is the update.

**A Release workflow.** `.github/workflows/release.yml` runs when you press
*Run workflow* and type a version. It:

1. checks the version is like `1.2.0` and that it runs from main;
2. runs the whole of `ci.yml` (tests, builds, permission checks) as a
   *reusable workflow*, so a release can never skip a check that normal CI
   does. It also refuses to build an APK without the permanent key;
3. renames the files with the version, writes their SHA-256 checksums, and
   creates the `vX.Y.Z` tag and the GitHub Release on the exact commit
   that was built.

Only that last job has permission to write to the repository, and only for
the time it runs. The version typed into the form is checked before use and
passed as an environment variable, never pasted into a script: text pasted
into a script could be run as a command ("script injection").

**Obtainium instead of an in-app updater** (later the app got its own *check*, see "Search for updates, inside the app"). An updater inside the app would
need to contact github.com, breaking our rule that the app only talks to
your home network. Obtainium is a separate, open-source app made for
exactly this: it watches GitHub Releases and installs new APKs. Android
still checks the signature, so even a fake release could not replace the
app without your key. Google Play was the other option: a $25 fee, a review
of every update, and a privacy policy, which is more than an app for
friends and family needs.

**Download links that never go stale.** GitHub serves the newest release's
files at `/releases/latest/download/<file name>`. So every release uses the
same file names (`budget.apk`, `budget-windows.zip`...) and the version
lives in the release's tag and title instead. The README links then always
give the newest version, with no edit after each release. (Obtainium reads
the version from the tag, so it doesn't need versioned file names.)

## Search for updates, inside the app

**What you asked.** A "Search for updates" button, and a switch in
Settings that looks for updates on its own, instead of relying on
Obtainium.

**What it does.** Settings › Updates shows the installed version, a
*Search for updates* button and a *Check automatically* switch (off by
default). The check asks GitHub for the repository's latest release,
compares versions, and if there is a newer one, offers *Download*, which
opens the release page in your browser. With the switch on, the app checks
when it opens or comes back to the front, at most once a day, and shows a
small bar at the bottom only when there is something new.

**Why "check, then open the download" (you chose it).** Three options:

1. *Check and open the page* (built). No new permission. Downloading and
   installing stay with the browser and Android, which already do it
   safely.
2. *Download and install inside the app.* Needs
   `REQUEST_INSTALL_PACKAGES`, a powerful permission (the app could
   install other apps), plus a download manager and its own file checks.
   More code that can go wrong, for a small saving in taps.
3. *Keep Obtainium only.* Zero code, but another app to install and, while
   the repository is private, a token to set up.

**Why this does not break the "home network only" rule.** The app already
has INTERNET for sync (step 6d). The rule was that *our code* only talks to
home addresses. The update check is the one, deliberate exception, and it is
narrow: one fixed address (`api.github.com`), only when you ask or switched
it on, and nothing about you is sent. It is written down as T13 in
SECURITY.md.

**Treating the reply as untrusted.** Even GitHub's reply is checked like
user input (`readRelease` in `lib/services/update_checker.dart`): it must be
JSON, the tag must look like `v1.2.3`, the link must be a page under this
repository's releases. A sneaky detail: Dart *tidies* links while reading
them, so `.../releases/../../evil` becomes `.../RogerCasas/evil`. We compare
the tidied link with the original text and refuse it if they differ. The
reply is also cut at 256 KB and the request times out after 10 seconds.

**How the app knows its own version.** The release build passes the
version as `--dart-define=APP_VERSION=1.2.3` (in `scripts/build_args.sh`),
which Dart reads with `String.fromEnvironment`. Test builds have no
version, show "development build", and treat any release as newer.
Alternative: a plugin that reads the installed package's version; one more
dependency for something the build already knows.

**While the repository is private.** GitHub answers 404 to anyone without
a token, so the app says "No release found (the repository may still be
private)". We do not put a token in the app: anyone could pull it out of
the APK. Once the repository is public, it just works.

**A direct download link (after testing it, v0.4.1).** Opening the
release page meant finding `budget.apk` among the files. GitHub's reply
also lists each file (`assets`) with its download link, so on Android
"Download" now opens `.../releases/download/vX.Y.Z/budget.apk` directly.
That link passes the same checks as the page link, plus: it must be under
this repository's `/releases/download/` and end in `/budget.apk`;
otherwise the app falls back to the page. Still no install permission: the
browser downloads, Android installs. Considered: the app downloading and
installing by itself (needs `REQUEST_INSTALL_PACKAGES`, see the decision
in the thread). Play Protect's warning for apps not from the Play Store
stays whatever we do.

**Tests.** `test/update_checker_test.dart` fakes the network: newer, same
and older releases, a development build, broken or hostile replies, errors
(404, 500, no connection), and the once-a-day rule with a fake clock.

## Feedback from the phone (F4 to F7)

**F4, the Save button.** Since Android 15, apps draw *under* the
navigation bar (edge to edge), and the system tells the app how tall that
bar is (`MediaQuery.viewPadding.bottom`). Our forms used a fixed 16 px
padding, so the button could end up under the bar. `formPadding()` in
`lib/ui/form_fields.dart` adds that height plus extra room. Alternative: a
button pinned to the bottom of the screen; it would always be visible but
takes space from the form on small phones, and the keyboard covers it.

**F7, order within a day.** One change in the database query
(`watchMonth`): after the date, sort by kind (income is stored as 1,
expense as 0, so descending puts income first), then by amount, largest
first. Dates are stored without a time, so "same day" is exact.

**F6, the Investment category.** New starter categories normally need a
schema migration. Instead, `ensureStarterCategories()` runs when the app
opens and inserts any missing starter category with SQLite's
`INSERT OR IGNORE`, keyed by its fixed sync id (`builtin:investment`). Why
it is safe: if the row exists (even as a deleted tombstone), nothing
happens, so a deletion is respected; two devices adding it create the same
id, so sync merges them; it carries the oldest possible stamp, so any real
edit wins. It counts as an expense for now, like every other category
(open question: show it apart, since it is money you keep). Icon: `toll`,
Material's stack-of-coins icon. A "Sport" starter category came in the
same way (you decided it deserves its own, apart from Leisure).

**Turning categories on and off.** Settings › Categories has a switch per
category, so the pickers only show what you use. It reuses the `archived`
flag the database already had (the pickers already hide archived
categories), so no schema change. Off is not delete: old entries keep
their category, the charts still show them, and you can turn it back on.
The switch writes a fresh `changedAt`, so it syncs. The last category of a
kind cannot be turned off, or there would be nothing to pick. Alternative:
deleting categories; that needs a rule for the entries that use them
(move them? delete them?), which a switch avoids.

**F5, sorting recurring items.** A sort menu (the icon in the top bar):
next date soonest or latest first, amount highest or lowest first, name.
The sorting is a pure function (`sortRecurring`), so it is tested without
any screen. The choice is kept while the app is open. Not done yet:
dragging items into your own order, which needs a stored position per item
(a schema change and a synced field); and remembering the choice after the
app closes.

## Feedback round 3 (F8 to F16)

**F8, the budget dialog and the keyboard.** A dialog is sized to fit the
screen; when the keyboard opens there is less room and the buttons ended
up on top of the preview line. `AlertDialog(scrollable: true)` lets the
content scroll instead.

**F9, the jumping %.** The number is drawn large (`headlineMedium`) but
the `%` and `€` signs used the small default size, so they looked out of
place. `suffixStyle` now uses the same size.

**F10, versions in file names.** Release files are now
`budget-0.4.2.apk`, `budget-0.4.2-windows.zip`... The price: GitHub's
"latest/download/<file>" links need a fixed name, so the README now links
to the latest release page instead. Keeping both would mean uploading
every file twice (the APK is over 100 MB). The update check looks for
`budget-<version>.apk` (and the old `budget.apk`).

**F11, the % for a fixed amount.** The amount tab now shows the same
live line as the % tab, the other way round: "8 % of this month's
income". It is computed in hundredths of a percent, like stored
percentages, so it rounds the same way.

**F12, back to top.** A small button above "Add" appears once you have
scrolled down. Alternatives: in the top bar (far from the thumb) or
tapping the tab again (hidden, nobody finds it). The scroll listener only
rebuilds the screen when the button should appear or disappear, not on
every pixel.

**F14, Settings on every tab.** One shared `SettingsButton` widget, passed
to each tab's top bar, so the four buttons can never drift apart.

**F15, swiping between tabs.** The tabs used to sit in an `IndexedStack`
(all built, one shown). Now they are pages of a `PageView`, which adds the
sideways swipe and slide animation. A PageView normally forgets pages that
leave the screen, so each is wrapped in a small `_KeepAlive` widget
(`AutomaticKeepAliveClientMixin`): the chosen month and scroll position
survive. Checked first that nothing inside the tabs uses sideways drags
(the charts ignore touch, the lists scroll vertically), so the gestures
don't fight. Tapping the bottom bar jumps to the page; swiping updates the
bar.

**F16, receipts.** A real Lidl receipt prints "Desc. total en compra"
with the discount (2,04) on the next row; the word "total" made the app
propose 2,04 € instead of 17,92 €. Discount words (`desc`, `dto`,
`descompte`) now mark a row as "not the total". The test uses the rows of
the real receipt.

## Faster checks

A pull request runs tests (about 3 minutes), then builds for Linux,
Windows and Android in parallel (2, 5 and about 10 minutes). Two changes
make that cheaper without weakening it:

- **Docs-only changes skip CI** (`paths-ignore` for Markdown, `docs/` and
  the licence). A typo fix in the roadmap can't break the app. Workflow
  files are not ignored: changing how CI works must still run CI.
- **Gradle cache** (`setup-java`'s `cache: gradle`): the Android build
  reuses downloaded libraries instead of fetching them every time. Why it
  is safe: GitHub only lets a branch read caches from itself or from main,
  so a pull request can't slip files into a release build.

Considered and rejected: building Android only on main (a broken build
would only be found after merging).

## Receipt reading failed on the phone (F16, continued)

With the error code added, the phone showed `PlatformException: error`,
for the camera and for a saved image alike. So the photo was fine and the
text recognition itself failed. "error" is not a code ML Kit's plugin
uses: it is what Flutter reports when the Android side crashes with an
unexpected exception. The most likely cause is **R8**, the tool that
shrinks release builds: ML Kit finds some of its own parts by name at run
time, and R8 can remove or rename them because nothing in the code seems
to use them. Tests can't catch this (they run on the computer, without
ML Kit), and only release builds are shrunk.

The fix keeps ML Kit's classes as they are (`-keep` rules in
`android/app/proguard-rules.pro`). In case that is not the whole story,
the message now also shows the start of the Java error text for this
generic code, with file paths cut out and odd characters removed.

## An Android emulator in CI (roadmap item E)

**The gap.** Our tests run on a computer: fast, but without ML Kit and
without R8 (release shrinking). The receipt failure (F16) lived exactly
there, so only a release on your phone could show it.

**What runs now** (`.github/workflows/device.yml`):

1. Build a **release** APK whose entry point is
   `device_checks/ocr_selfcheck.dart` instead of the app. Same Gradle
   settings, same R8 rules, same plugins; only the first Dart file differs.
2. Start an Android 14 emulator on GitHub's Linux runner (KVM makes it
   fast) with `reactivecircus/android-emulator-runner`, pinned to a commit
   like every action we use.
3. `scripts/device_selfcheck.sh` installs the APK, starts it, and waits
   for one line in Android's log: `BUDGET_SELFCHECK OK total=1250`.

The self-check draws a made-up receipt with Flutter's own drawing code
(no real receipt, no image file in the repository), saves it as a PNG,
and reads it with `ReceiptScanner.readPhoto`, the same function the app
uses after you pick a photo.

**Why not `flutter drive` / `integration_test`?** They need a connection
into the running app (the "VM service"), which release builds don't have.
They work in debug or profile mode, but those don't run R8, so they would
have missed F16. A small release app that writes its result to the log
tests the real thing.

**When it runs.** Only on changes that can affect it (Android settings,
the scanner and parser, dependencies, the check itself), because an
emulator adds several minutes.

## F17: the shop name behind a logo

On the Lidl receipt, OCR read the printed logo as "Lgdl", and the app took
the first name-like row. Now, when that first row is one short word and
a company line with a legal form follows ("LIDL SUPERMERCADOS S.A.U."),
the app uses the company line instead, minus the legal form and words
that describe the business ("supermercados"): "Lidl". A long first row
("Bar La Plaza") still wins, because a shop's own name is usually what
you want, not its company.

---

## Automatic sync (6f)

**The goal.** Phone and computer should stay in step without pressing
"Sync now", even if you only open the app for ten minutes a day.

**Decision 1: only while the app is open, never in the background.**
A background sync would need Android's WorkManager (a scheduled job)
and, worse, the encrypted database opened while the phone is locked,
without your fingerprint. That breaks the rule that your data is only
opened after you unlock the app. You chose "while the app is open".

**Decision 2: sync after each change, not on a timer you choose.** The
first plan was an interval (every 15 min, 1 h, 6 h, a day). You pointed
out that someone who opens the app for ten minutes may never reach the
next interval. So the phone now syncs:

- when the app opens or comes back to the front,
- about 5 seconds after you save something (each new save restarts
  the wait, so typing five entries sends one sync, not five). This is
  called **debouncing**,
- and every 15 minutes while it stays open, to fetch changes made on
  the computer (those don't wake the phone).

The setting became a simple on/off switch. Traffic is tiny: each sync
sends only the rows changed since the last one (the "cursor" from step
6a), usually a few kilobytes, over the home Wi-Fi only.

**How a change is noticed.** drift (the database library) offers
`tableUpdates()`, a stream that fires whenever any table changes. The
catch: the rows a sync *receives* are also changes, so they fire the
stream too. A first version ignored changes for one second after each
sync; the test "a change on the phone reaches the laptop" caught that
a save made right after opening the app was then lost until the next
15-minute tick. The final version always reacts: a received change
causes exactly one extra sync, which finds nothing new, writes
nothing, and the chain stops. A test checks that it settles.

**The computer side.** A computer never starts a sync; it waits. Before,
it only waited while the Sync screen was open. Now, with the switch on
and at least one paired device, the app starts the same encrypted
server when it opens, even minimised. Two rules keep it safe:

- that server refuses every pairing request (`confirmPairing` always
  says no), so only devices already paired get in; pairing still
  needs the Sync screen and your OK;
- only one program can listen on a port, so the Sync screen asks the
  automatic server to step aside while it is open (`pauseHost`) and
  hands the port back when it closes (`resumeHost`).

**Failures are quiet.** A laptop that is off or on another Wi-Fi is
normal, so automatic syncs don't show errors. Nothing is lost: changes
are tracked, so the next successful sync sends them all. The new
one-tap "Sync now" row in Settings syncs with every paired computer
even when the switch is off, and does say who couldn't be reached.

**Alternatives considered.** A background job (rejected, see above);
syncing on every single save with no wait (more connections for the
same result); a push from the computer to the phone (the phone would
have to listen on the network, which means more exposure on the device
you carry around).

### F18: the code the phone forgot to show

When you pair by photographing the QR code, the laptop asks "Only accept
if Android shows this same code", but the phone only said "Accept the
pairing on the computer". The QR path didn't need a code on the phone:
the photo already carries the laptop's fingerprint and a one-time
secret, which is stronger than comparing digits. But a dialog that asks
you to compare with something that isn't there is confusing, and it
trains people to press "Pair" without checking. Now the phone works out
the same code (from both certificates) and shows it while it waits. A
test checks that the phone's code equals the one the laptop asks about.

---

## Small leftovers for 0.6.0

### "My order" for recurring bills (F5, second part)

The sort menu gained a sixth choice, **My order**. In it, each row has a
handle (≡); drag it to move the bill. The new place of every bill is
saved at once in a new column, `sortPosition` (schema v7). Bills that
were never placed (all of them at first, and new ones) go after the
placed ones, by next date.

**Decision: the order is not synced.** The first plan said "a synced
field". But sync decides per row, "newest change wins" (step 6a).
Dragging one bill renumbers many rows; if those rows were stamped, a
reorder on the phone could win over an amount you just changed on the
laptop, and your change would be lost. The order is a way of *looking*
at your bills, like the sort menu, so each device keeps its own,
exactly like `generatedCount`: not stamped, never sent, and kept when a
sync updates the row. A test checks that reordering changes no stamp and
sends nothing. Alternative considered: sync it with its own stamp per
row (a second clock just for the order), which costs a lot of
complexity for little gain.

**Flutter detail.** `ReorderableListView` with `buildDefaultDragHandles:
false` and our own `ReorderableDragStartListener` on the ≡ icon, so a
tap on the row still opens it and the amount stays visible. The newer
`onReorderItem` callback already gives the final index (the older
`onReorder` needed a "minus one when moving down" fix).

### Manage categories (F19)

Settings › Categories now has a **New category** button, and tapping
any category opens it to change its name, icon (36 to pick from) and
colour (12). The switch stays at the right to turn it on or off.

- The database already had everything: `builtinKey` is null for your
  own categories, so no schema change was needed.
- **Starter categories** show a translated name through their
  `builtinKey` ("Supermercat" in Catalan). If you only change the icon
  or colour, the translation stays. If you change the name, the key is
  removed, so your name shows in every language. Their `syncId` stays
  `builtin:groceries`, so the "add missing starters" step never brings a
  second copy back.
- Every change is stamped, so it reaches your other devices.

**Testing note.** A widget test that saved twice in a row hung: the
second database write started on the test's fake clock and held the
database while the test waited for it in real time. The rename is now
checked with a plain database test, and the widget test covers the
form (empty name refused, icon and colour saved).

### The file dialog warning (K)

The Android build warned that `flutter_file_dialog` applied the Kotlin
Gradle Plugin, which future Flutter versions will refuse. Its author
fixed that in 3.3.7, so the answer was the simplest one: upgrade (to
3.3.8). Its Android manifest still asks for no permission. The
alternatives (moving to `file_selector`, which can't save files on
Android, or writing our own bridge) are no longer needed.

### The emulator check now covers the database

The on-device check (item E) used to read a receipt only. It now also
opens the real encrypted database exactly like the app (key in the
Android Keystore, encrypted SQLite, every migration up to v7), creates a
category and two recurring bills, reorders them, and reads the order
back. The check also runs when anything in `lib/data/` changes. The
screens themselves are covered by widget tests: a release build can't
be driven by a test from outside (see item E).

## When the free Actions minutes ran out

Release 0.6.0 never started: GitHub refused the job because the
private repository had used its 2,000 free Actions minutes for the
month (Windows minutes count double, and the emulator check takes about
10 minutes). The code was fine.

What changed, to spend far fewer minutes:

- **Desktop builds only for releases.** Windows and Linux builds were
  the most expensive jobs, and ran on every PR. Now they run when you
  release (or start CI by hand). If a change breaks only the Windows
  build, the release fails at the build step, before anything is
  published.
- **No second run after merging.** Every check used to run again on
  main after a merge, on the same code the PR had just checked.
- Tests, the Android build with its permission check, and the emulator
  check (when relevant files change) still run on every PR.

Once the repository is public (v1.0.0), standard runners are free and
this matters much less.

### Feedback on 0.6.0 (F20)

- **Flicker after a drag.** Letting go of a row saves the new order, but
  the save is asynchronous: for one frame the list was rebuilt from the
  old data, so the row jumped back, then forward when the database
  answered. Now the screen keeps the dragged order itself until the
  database sends the same order back ("optimistic update", a common UI
  pattern: show the result you expect, then confirm it).
- **Save under the navigation bar.** The new category form forgot the
  shared `formPadding` that every other form uses since F4. A reminder
  to reuse the helper in every new form.
- **Forgetting a device on one side only.** "Forget" removes the other
  device from *this* device's trust list. The laptop still lists the
  phone, but that's harmless: phones never listen, so the laptop can't
  start a connection, and the phone refuses the laptop until you pair
  again. Pairing again replaces the old entry (same device id), so
  there are no duplicates. If a phone is lost, forget it on the laptop
  too, so its certificate is no longer accepted there. The Forget
  dialog and the message after it now say this, so nobody has to
  remember it.

## Themes (0.7.0)

**What you get.** Settings › Appearance: a three-way switch (Device,
Light, Dark) and six accent colours (green, the default, plus teal,
blue, indigo, purple and orange). The whole app recolours at once.

**How Material 3 colours work.** A Material 3 theme is not a list of
colours picked by hand: `ColorScheme.fromSeed` takes one "seed" colour
and computes a whole palette from it (primary, containers, surfaces,
text on each), for light and for dark, with contrast rules built in. So
an accent choice is just a different seed. We keep the "fidelity"
variant, which keeps buttons close to the seed itself.

**Decisions and their reasons.**
- **Per device, not synced**, like the language: how a screen looks is
  a personal preference of that device (a laptop in dark mode, a phone
  in light). Stored in secure storage with the other settings.
- **No red accent:** red already means "expense" and "over budget"; a
  red app would make every screen look like a warning.
- **A preset list, not a colour picker:** any colour works as a seed,
  but a free picker lets you pick colours that make text hard to read;
  six tested presets keep contrast safe. Alternative considered: also a
  "true black" mode for OLED screens; left out until someone asks.
- **How the choice reaches Settings:** an `InheritedNotifier` placed
  above the app (`AppearanceController.maybeOf(context)`), instead of
  passing the controller through every screen's constructor. Widgets
  that read it rebuild when it changes.

**Dark mode fixes found on the way.** Some colours were fixed shades
that read well on white only:
- income and expense amounts (green 700 / red 700) were dim on the
  dark background; now `incomeColor` / `expenseColor` give lighter
  shades in dark mode (a test checks their brightness);
- category icons and chart bars use `categoryTint`, which mixes dark
  category colours (indigo, brown) a third towards white in dark mode.
- The pairing QR code stays black on white on purpose: cameras read it
  better that way.

## Shared expenses, part 1: the data (step 7)

The full design is in SHARED_EXPENSES.md. This part adds the tables and
the rules, with no screens yet.

**Two new tables (schema v8).** `People` (you and your partner) and
`SharedExpenses`. "Who paid" is stored as a person's id, not as "me" or
"her", because the same row means opposite things on the two phones: on
Roger's phone "paid by Roger" is "paid by me", on his partner's it is
"paid by my partner". An id is the same everywhere.

**Shares in hundredths of a percent.** 50 % is stored as 5000, like the
percentage budgets. Money is split in whole cents: the payer's part is
rounded, and the other part is "the rest", so the two always add up to
the total (10,01 € split 50/50 is 5,01 € + 5,00 €, never 10,00 € or
10,02 €).

**A settlement is just a payment for the other person.** Settling up
20 € is stored like "I paid 20 € for her" (payer's share 0 %), so the
balance needs no special case: it cancels the debt by itself. It is
marked as a settlement only so it isn't counted as spending.

**The balance is never stored.** It is computed from the list each time.
A stored total could drift from the list after a bug or a merge;
computing it costs nothing at this size.

**Your share is a normal entry.** Each shared expense links to one
ordinary transaction for your part, so budgets, charts and the monthly
list keep working without knowing about sharing. The link never leaves
your devices: your partner files the same dinner under her own category.
The payer's category travels only as a label ("Eating out"), so both
phones can show it.

**"Keeping beats deleting."** Normal sync uses "the newest change wins".
For two people that can lose work: if one of you deletes an expense at
10:01 while the other corrected its amount at 10:00 without knowing,
newest-wins throws the correction away. So a deleted row also records
which version it deleted (`deletedVersion`). A delete only wins over that
version or an older one; an edit the deleter never saw is newer than
that version, so it wins and the expense comes back on both phones.
Between your own devices newest-wins stays, because only one person
edits. Alternative considered: never delete for real, only hide
(rejected: a mistake typed by one of you would stay forever on the
other phone).

**Strict checks on what arrives.** A partner's update is untrusted input
from outside the app (a file from a chat app). Only the known fields are
accepted, "paid by" must be one of the two of you, amounts are between
0,01 € and 1,000,000 €, and one bad row rejects the whole update without
changing anything (one database transaction).

## Shared expenses, part 2: the screens (step 7)

**One form for both.** The normal entry form gets a "Shared with Anna"
switch (only for new expenses, once a partner is paired). Switched on,
it asks who paid and how to split: half each, all for the other person,
or a custom payer's share in %. Alternative considered: a separate
"New shared expense" form; rejected, because you'd have to decide before
typing the amount, and two forms drift apart over time.

**Editing your share edits the shared expense.** Tapping your share in
the Entries list opens the whole shared expense, not the small entry.
Otherwise you could change your 30 € share to 25 € while the shared
expense still says 60 € half each, and the phones would disagree.

**Who changes the label.** The category label travels to the other
phone. If you paid, choosing a different category also changes the
label; if your partner paid, it only moves your share (to "Shared", say)
and her "Eating out" label stays.

**The Shared tab.** A fifth tab: the balance at the top ("Anna owes you
18,00 €" or "All square") with "Settle up", and the list below with who
paid, the payer's category and your part.

**"Shared" can only be recoloured** (Roger's call): it can't be hidden,
renamed or given another icon, so it stays recognisable. The rule lives
in the database too, not only in the screen, so a bug elsewhere can't
break it.

**Testing tip learned on the way.** Widget tests run on a fake clock. A
save started by a tap runs a database transaction on that fake clock;
reading the database "for real" (`runAsync`) before it finishes waits
forever, because the transaction holds the database. The fix is to let
the fake clock run a few more rounds before reading.

## Shared expenses, part 3: pairing and the update file (step 7)

**Pairing without a network.** Each phone shows a QR code with a fresh
public key and takes a photo of the other's (the same photo reading as
laptop pairing: no camera permission). Then both show a 6-digit code made
from both keys, and you compare them. If someone had swapped a QR code,
the keys would differ and so would the codes.

**How two phones agree on a secret without sending it (Diffie-Hellman).**
Each phone has a private key (secret) and a public key (in the QR code).
X25519 has a special property: *my private + your public* gives the same
number as *your private + my public*. So both phones compute the same
secret, and someone who saw both QR codes still can't, because they have
neither private key. HKDF then turns that secret into an AES key with a
label ("budget-shared-update-v1"), so the same secret can never be
mixed up with a key for something else. Alternative considered: reuse the
laptop sync's P-256 keys; rejected, because a partner and your own
devices are different trust levels and should never share a key.

**The update file.** JSON with who it is from and for, gzip-compressed,
then AES-256-GCM: the encryption also adds a 16-byte tag, so any change
to the file, or a file made with another key, is rejected before
anything is read. The header ("BUDGETSH" and a version number) is
authenticated too. It holds all shared expenses every time, not only
the changes: simpler and safe (see SHARED_EXPENSES.md for why), at the
cost of a slightly bigger file.

**Sending through the share sheet.** `share_plus` opens Android's
standard "Share with…" sheet, so you pick WhatsApp, Telegram or email.
It lends the file through a private file provider, so no storage
permission is needed. Alternative considered: save the file with the
file dialog and attach it in WhatsApp by hand (no new dependency, but
three extra steps every time). Importing uses the system file dialog,
like backups.

**Where the keys live.** In secure storage (Android Keystore), not in
the database: the partner key is not synced to your laptop and not put
in backups. Your laptop still shows the shared expenses (they sync),
but only the paired phone can send and import updates.

**Testing tip.** In a widget test the screen keeps using its database on
the fake clock. A write started "for real" (`runAsync`) on that same
database can wait forever for the screen's pending query, so writes to
the screen's database run on the fake clock and the test moves the clock
until they finish.

## Tab names that fit in every language (0.8.0 feedback)

With a fifth tab (Shared), "Presupuestos" / "Pressupostos" and
"Movimientos" broke in two on a 360-point-wide phone. I had only looked
at the English names, which are shorter. Lesson: Spanish and Catalan
words are often 20-40 % longer than English, so every new piece of
screen text needs a look in all three languages.

**Fix:** tab names at 11 points instead of Material's 12, with no extra
letter spacing; and the bottom bar ignores the phone's "larger text"
setting (the rest of the app still follows it), because five names can't
grow and still fit. Alternatives considered: shorter words ("Presup.",
ugly and unclear), or showing only the selected tab's name (the selected
"Presupuestos" still didn't fit).

**A test that measures real text.** Widget tests normally draw every
letter as a square box of the same width, so they can't tell whether a
word fits. `test/tab_labels_test.dart` loads the real Roboto font from
the Flutter SDK, draws the bar 360 points wide in each language and
checks each name is on one line. It failed with the old size, so it
would have caught this.

---

## Glossary

- **APK:** the Android app package file.
- **CI (continuous integration):** automatic checks on every push.
- **Foreign key:** a column that must match an id in another table.
- **KDF (key derivation function):** turns a password into an encryption
  key, slowly on purpose.
- **Salt / nonce:** random values stored next to the ciphertext so the same
  password or key never produces the same output twice.
- **MAC / authentication tag:** a short code that proves the data was not
  changed.
- **Isolate:** a Dart thread with its own memory, for heavy work.
- **Least privilege:** give a program only the access its task needs.
- **Merged manifest:** the final AndroidManifest.xml built from the app's
  own manifest plus every library's.
- **OCR:** optical character recognition, reading text from images.
- **Idempotent:** doing it twice has the same effect as doing it once.
- **Database transaction:** a group of changes that are saved all together
  or not at all.
- **Keystore (Android):** system service that keeps cryptographic keys out of
  apps' reach.
- **Migration:** code that upgrades an existing database to a new structure.
- **Stream:** a sequence of values over time; the UI listens and rebuilds.
- **Supply chain attack:** attacking an app through one of its dependencies or
  build tools.
- **i18n / l10n:** internationalisation (no texts in code) and localisation
  (texts and formats per language).
- **Locale:** a language, optionally with a region (`ca`, `es_ES`).
- **ARB file:** JSON file holding one language's texts for Flutter.
- **syncId:** a row's id shared by all devices (random, 128 bits).
- **HLC (hybrid logical clock):** a time stamp that mixes the wall clock with
  a counter so it never goes backwards and orders edits across devices.
- **Tombstone:** a row marked deleted instead of erased, so the delete can
  be synced.
- **Last writer wins:** when two versions conflict, keep the one with the
  newest stamp.
- **Federated plugin:** a Flutter plugin split into one package per
  platform (android, windows...), all behind one Dart API.
- **TLS:** the encryption protocol behind HTTPS; it encrypts and checks
  who is on the other end.
- **Certificate pinning:** trusting one exact certificate (by fingerprint)
  instead of a certificate authority.
- **Mutual TLS:** both sides of the connection show a certificate.
- **Framing:** cutting a byte stream into messages (here: length + JSON).
