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
| – | Themes: a Phone / Light / Dark switch in Settings and a few colour themes to pick from (today: the logo's green, following the device's dark mode) | After the app is in daily use |
| – | Make the repository public for friends and family | After the release signing key |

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
