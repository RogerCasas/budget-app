# Roadmap

Each step ends with something usable on the phone.

| Step | What | Status |
|---|---|---|
| 1 | Encrypted local database, quick expense/income entry, monthly list and totals | Done |
| 2 | Monthly budget per category with alerts, recurring bills | Done |
| 3 | Charts: spending by category, trends over months | Done |
| 4 | Receipt scanning on the phone (camera app + Google ML Kit text recognition, offline) | Done |
| 5 | App lock (fingerprint / PIN), hide content in the recent-apps screen, encrypted export and import file | Done |
| 5b | Catalan, Spanish and English, switchable instantly in Settings | Done |
| 6 | End-to-end encrypted sync between phone and laptop over home Wi-Fi (design reviewed) | In progress |
| 6a | Change tracking: sync ids, clock stamps, tombstones, merge rules (no network) | Done |
| 6b | Windows build of the app | Done |
| 6b+ | Linux desktop build | Done |
| 6c | Pairing (QR, typed code as backup) and the mutual-TLS connection, as tested code; home addresses only | Done |
| 6d | Sync screen: QR code on the computer, photo/typed pairing on the phone, "Sync now"; INTERNET permission | Done |
| 6e | Security review and learning write-up | |
| 6f | Automatic sync while the app is open (on/off): the phone syncs on opening, a few seconds after each change and every 15 min; the computer listens while its app is open. Plus a one-tap "Sync now" in Settings | Done |
| 7 | Shared expenses with one partner: only shared items travel, as an encrypted file through any chat app (A) or directly when together (B). Design: SHARED_EXPENSES.md | Done (A in 0.8.0, B in 0.9.0) |
| F1 | Feedback: date fields look like the other fields (outlined box, calendar icon) in the entry and recurring forms | Done |
| F2 | Feedback: recurring dates by rule, not only a fixed day: start, middle or end of the month, last day, first Monday, last Friday, last working day, Nth weekday | Done |
| F3 | Feedback: a budget can be a percentage of the month's total income (e.g. invest 10%) instead of a fixed amount | Done |
| F4 | Feedback: the Save button is cut off at the bottom of the form on the phone and sometimes hard to tap; move it up | Done |
| F5 | Feedback: order recurring items by hand (drag) or by a chosen sort: amount high to low or low to high, date in the month first to last or last to first | Done (sort menu, and drag "My order" kept per device) |
| F6 | Feedback: an "Investment" category (icon: a stack of coins); decide whether "Sport" gets its own category or stays under Leisure | Done |
| F6+ | Feedback: a "Sport" category, and a switch per category in Settings › Categories to hide the ones you don't use | Done |
| F7 | Feedback: inside each day of the list, income first, then expenses, each from the largest amount to the smallest | Done |
| F8 | Feedback: with the phone keyboard open, the budget form's "Add" button covers the "X € this month, of Y €" line | Done |
| F9 | Feedback: choosing "% of income" in the budget form makes the % jump up | Done |
| F10 | Feedback: release files carry the version in their name (budget-0.4.1.apk), while keeping a fixed-name link for the README | Done |
| F11 | Feedback: a fixed-amount budget also shows what % of the month's income it is (the % tab already shows the amount) | Done |
| F12 | Feedback: a small "back to top" button in Movements; find the place where it is least in the way | Done |
| F13 | Feedback: the top bar turns green when the list scrolls under it. This is Material 3's "scrolled under" effect, by design; decide to keep, soften or turn off | Kept as is (by design, your call) |
| F14 | Feedback: Settings only reachable from Movements; consider a settings button on every tab | Done |
| F15 | Feedback: swipe left/right to change tab; check for conflicts (charts touch, forms) | Done |
| F16 | Feedback: receipt photo did not work with two real receipts (Lidl, Espucarn). Found: Lidl's "Desc. total en compra 2,04" was taken as the total (fixed). The phone showed "Couldn't read the photo": an error while reading, not the parser. The message now adds a short error code to find the cause | Done in 0.4.3 (R8 was removing ML Kit classes; confirmed on the phone: Lidl read as 17,92 € on 19/12) |
| F17 | Receipt shop name: a logo read by OCR gives nonsense ("Lgdl" for Lidl). Prefer the company line below it ("LIDL SUPERMERCADOS S.A.U." → "Lidl") | Done |
| F18 | Feedback: pairing by QR photo showed no 6-digit code on the phone, while the laptop asked to compare it. The phone now shows the same code while waiting | Done |
| F19 | Manage categories: create your own (expense or income), rename any category, pick an icon and colour. A renamed starter category shows your name in every language | Done |
| F20 | Feedback on 0.6.0: in "My order" a dragged row flickered back for a moment before landing; the category form's Save button sat under the navigation bar. Also: forgetting a device on the phone leaves it listed on the laptop (harmless: phones never listen, and the phone refuses the laptop until paired again) | Done |
| L | Your logo as the app icon (Android, Windows, Linux) and the app's colours taken from its green | Done |
| R | Releases: a Release workflow (APK, Windows, Linux, checksums) and updates on the phone with Obtainium | Done (v0.2.0 released) |
| U | Search for updates in Settings (button and optional daily check); opens the release page, never installs by itself | Done |
| U2 | One-tap updates on Android, like Grayjay: the app downloads the new APK, checks its size and SHA-256, and hands it to Android's installer (REQUEST_INSTALL_PACKAGES, T16). Desktop keeps the browser download | Done |
| TH | Themes: Device / Light / Dark switch and six accent colours in Settings › Appearance (per device, not synced); income, expense and category colours adjusted for dark mode | Done |
| E | Android emulator check in GitHub Actions: build the release APK, start an emulator, and run on-device tests (first: read a sample receipt with ML Kit). Catches release-only bugs (like F16) before a release, so no test releases are needed. Runs on PRs that touch Android or scanning code | In progress |
| K | flutter_file_dialog (Android backup save/open) still applies the Kotlin Gradle Plugin; Flutter warns that future versions will refuse to build with it. Upgrade it if fixed, or move Android backups to file_selector (one dependency fewer), or write our own small bridge. Must be done before updating Flutter | Done: flutter_file_dialog 3.3.7+ no longer applies the plugin; upgraded to 3.3.8 (no new permission) |
| T | Learn and apply established testing and engineering practices before v1.0.0, each with a learning write-up: **mutation testing** (do the tests notice a planted bug?), **fuzzing** (random and malformed input for the receipt parser, backup import and sync messages), **performance engineering** (measure start-up, list scrolling, sync and big databases; profile, set budgets, catch regressions), and the techniques of "Software Engineering at Google", testing chapters 11 to 14 (test sizes and scope, unit-test best practices, test doubles, larger tests: performance/load, probers, A/B diff, exploratory testing, flaky tests), and **code review** (chapters 9 and 19: reviewing this project's PRs yourself, streamlined by a PR checklist, stricter lints and a coverage summary; AI review bots studied, not added). Plus property-based tests, coverage, golden (screenshot) tests, and on-device tests on more Android versions. See the notes below | When the app is ready for v1.0.0, alongside the audit (A) |
| A | Full security and privacy audit at every level, before v1.0.0 (extends step 6e) | First pass done in Dec 2026 (see SECURITY.md); a second pass before v1.0.0 |
| – | Share the app with friends and family as v1.0.0 (the repository itself became public on 22 Dec 2026, when the free Actions minutes ran out) | After the audit (A) and testing (T); planned around June 2027 |
| I | Investment tracking: record which assets you buy each month, fetch their prices, show the month's and overall gains or losses. Start with a feasibility study | After v1.0.0, once the app is in daily use |
| Q | Pair by pointing the camera at the QR code (live detection) instead of taking a photo. Option found: Google's code scanner in Play services, which needs no camera permission. On hold: Roger prefers not to depend on Google Play services for now. Study the options properly first (Play services scanner, a camera permission only while pairing, the camera app opening a pairing link) | Future, to study |
| S2 | Shared expenses with more than one person. Step 1: several one-to-one links (you + partner, you + a friend), each expense shared with one of them. Step 2: groups of three or more splitting one expense (a flat, a trip), with a group key and "who owes whom" simplified | After v1.0.0 |

Out of scope: multiple currencies (EUR only), bank connections.

## Notes on the feedback steps (from using the desktop app)

- **F2, dates by rule.** Needs a rule type in the recurring rules table
  (schema change and migration), the date maths in lib/data/recurrence.dart,
  and tests for short months, leap years and months where the 1st is the
  weekday being looked for. Generated entries keep their fixed
  `rec:<rule>:<date>` sync ids because the id uses the computed date.
- **F3, percentage budgets.** Budgets get a type (fixed or percent) and a
  percentage. "Income" means all income entries of that month together, not
  only the salary. The budget screen and the alerts compute the euro limit
  each month. Sync and backups must carry the new fields.

## Notes on testing practices (T)

Roger's goal is to learn these well, not only to tick them off, so each
gets: the theory in simple words, why and when it is worth it, a real
use on this app, and what it found. In "Software Engineering at Google"
(Winters, Manshreck, Wright), testing is chapters 11 to 14. Code review
is chapter 9 (the practice: why review, what to look for, small changes)
and chapter 19 (Critique, the tool Google built for it). Suggested order:

1. Coverage first (where tests are missing), then mutation testing
   (are the existing tests strong enough?).
2. Property-based tests and fuzzing for the parts that read untrusted
   input: receipt text, backup files, sync messages.
3. Performance engineering: measure before changing anything (start-up
   time, scrolling a year of entries, a sync of thousands of rows),
   then set limits that CI can check.
4. Larger tests from the book: golden screenshots, more Android
   versions on the emulator, exploratory testing sessions, flaky-test
   handling.
5. Code review (chapters 9 and 19): Roger reviews the PRs of this
   project himself, with a short checklist (correctness, tests, security
   rules, readability, docs), leaves comments on GitHub, and the fixes
   answer them. Practice on real changes, then compare with the book.
6. Streamline reviews, so the human part is only judgement (book
   chapter 20, "Static Analysis", goes with 9 and 19):
   - a PR template with a short checklist (tests, security rules, docs,
     translations, schema steps);
   - stricter lint rules, so more style and bug patterns are flagged by
     the analyzer instead of a reviewer;
   - a coverage summary on each PR (which new lines no test runs).
   AI code review bots: learn how they work, what they catch and miss,
   and what they cost, but don't add one to this project (Roger's
   decision, December 2026).

Roger also wants to study these topics on their own, outside this
project, to grow as an engineer; that lives in his upskilling workspace.

## Notes on investment tracking (idea, to study first)

What you asked for: each month you tell the app which assets you invested
in (and how much), the app keeps their prices up to date, and shows the
gain or loss for that month and overall.

Questions the feasibility study must answer before any code:

- **Where prices come from.** The app would need a price source on the
  internet (for funds, ETFs, shares, crypto). Options to compare: free
  public APIs (limits, terms of use, which assets they cover, especially
  European funds by ISIN), or typing the price by hand once a month (no
  network at all). This is a second exception to the "home network only"
  rule, like the update check, so it needs its own threat (T14) in
  SECURITY.md: one fixed host, nothing about your holdings sent beyond the
  asset codes, the reply treated as untrusted.
- **What to store.** Assets (name, ISIN or ticker), purchases (date,
  units, price, fees), and a price history. New synced tables, so schema
  change, migration, sync and backup support.
- **The maths.** Gain/loss per month and overall, average purchase price,
  how fees and sales count, and whether to show a simple return or a
  time-weighted one. EUR only, so assets priced in other currencies need a
  decision (convert, or leave them out).
- **What it is not.** Only tracking and showing your own numbers: no
  advice, no trading, no connection to a broker or bank.

## Notes on the next iteration (feedback from using the phone, 17 Dec)

Planned together for the next round: F4, F5, F6, F7. Not started yet.

- **F4, Save button cut off.** On the phone the button at the bottom of the
  entry form sits partly under the system navigation bar, so it is hard to
  tap. Likely fix: keep it inside the safe area (`SafeArea` / bottom
  padding from `MediaQuery.viewPadding`) and above the keyboard, and give it
  the full 48 dp tap height. Check every form that has a Save button
  (entry, recurring, budget, category), and test on a small screen and with
  gesture and 3-button navigation.
- **F5, sorting recurring items.** Two parts: a sort menu (amount high to
  low / low to high, day in the month first to last / last to first,
  name), remembered between visits; and a "manual" order you set by
  dragging. Manual order needs a stored position per rule, which is a
  schema change and a synced field, so it follows the schema steps in
  CLAUDE.md. Decide whether a sort applies per kind (income / expense) or
  to the whole list.
- **F6, Investment and Sport categories.** Add "Investment" as a starter
  category with a coins icon, translated in all three languages, for new
  databases; existing databases get it through a migration that adds it
  only if no category with that name exists (and it must sync without
  creating duplicates on two devices: give it a fixed sync id). For Sport:
  options are its own category, or leave it in Leisure. The app has no
  screen yet to create or rename categories, so for now a "Sport"
  category could only come as a starter one; to decide together (a
  "manage categories" screen would be the more general answer). Also check
  whether investments should count as spending in the charts and the
  "left this month" totals, or be shown apart (it is money you keep).
- **F7, order within a day.** The list is ordered by date, newest first.
  Within the same day: income before expenses, then the largest amount
  first. Only the query's ordering changes (`OrderingTerm` in
  `lib/data/database.dart`), no schema change.
- **A, full audit before v1.0.0 (not in this round).** Before making the
  repository public: a complete review of vulnerabilities, privacy and
  security at every level (app code, storage, sync network, dependencies,
  build and release pipeline, GitHub settings, Android and desktop
  platform settings), with findings and fixes written down. Include item
  K: check whether flutter_file_dialog (latest 3.3.6, Nov 2026) has
  migrated to Built-in Kotlin, and otherwise replace it.

