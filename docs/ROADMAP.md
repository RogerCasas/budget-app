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
| 6d | Sync screen: QR code on the computer, photo/typed pairing on the phone, "Sync now"; INTERNET permission | In review |
| 6e | Security review and learning write-up | |
| 6f | Automatic sync every 15 min / 1 h / 6 h / day (selectable) | |
| 7 | Shared expenses with another person | |
| F1 | Feedback: date fields look like the other fields (outlined box, calendar icon) in the entry and recurring forms | Done |
| F2 | Feedback: recurring dates by rule, not only a fixed day: start, middle or end of the month, last day, first Monday, last Friday, last working day, Nth weekday | Done |
| F3 | Feedback: a budget can be a percentage of the month's total income (e.g. invest 10%) instead of a fixed amount | In review |
| L | Your logo as the app icon (Android, Windows, Linux) and the app's colours taken from its green | Done |
| R | Releases: a Release workflow (APK, Windows, Linux, checksums) and updates on the phone with Obtainium | Done (first release: your turn) |
| U | Search for updates in Settings (button and optional daily check); opens the release page, never installs by itself | In review |
| – | Themes: a Phone / Light / Dark switch in Settings and a few colour themes to pick from (today: the logo's green, following the device's dark mode) | After the app is in daily use |
| – | Make the repository public for friends and family | After the release signing key |
| I | Investment tracking: record which assets you buy each month, fetch their prices, show the month's and overall gains or losses. Start with a feasibility study | After the repo is public and the app in daily use |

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

