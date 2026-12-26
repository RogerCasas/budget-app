# Security

This app holds personal financial data, and the code will be public so
friends and family can use it. This file says what we protect, from whom, how,
and what we deliberately do not cover. Every new feature must be checked
against it.

## What we protect

1. **Your financial data** (amounts, categories, notes, later receipt photos):
   nobody but you should be able to read or change it.
2. **Your phone:** the app must not open doors into the rest of the phone
   (other apps' data, contacts, location, files) or be usable as a stepping
   stone by an attacker.
3. **The app itself:** nobody should be able to ship a modified, malicious
   version that looks like ours.

## Who might attack, and how (threat model)

| # | Threat | Example | Defence | Status |
|---|---|---|---|---|
| T1 | Another app on the phone reads our data | A malicious app tries to open our database file | Android app sandbox: our files live in app-private storage no other app can read. No content providers, no exported components besides the main screen and, since 0.9.6, a windowless one that only passes a partner's update file opened from another app to it (T17). | Done |
| T2 | Someone copies the database file | Phone connected to a PC with debugging on, a backup, a forensic tool, a rooted phone | Database encrypted at rest (SQLite3MultipleCiphers, ChaCha20-Poly1305, 256-bit random key). The key is stored with Android Keystore protection, never in the file system in plain text. On Windows (step 6b) the key is encrypted with AES-GCM under a key kept in Windows Credential Manager, protected by your Windows login. | Done |
| T3 | Data leaks through cloud backup or phone transfer | Google backup uploads the app data | Backup and device-to-device transfer disabled (`allowBackup=false`, `data_extraction_rules.xml`). | Done |
| T4 | The app sends data somewhere | A bug, or a compromised library, uploads data | Until step 6d the app had **no INTERNET permission**. Sync needs it, and Android has no "home network only" permission, so the limit is ours: our sync code refuses any address outside the home ranges (on both sides), connects only when you pair or press "Sync now", and only to a device whose certificate it pinned. Libraries: ML Kit's statistics upload route (datatransport's CCT backend) and ACCESS_NETWORK_STATE are removed from the manifest; CI fails if they come back, or if any permission other than INTERNET and USE_BIOMETRIC appears. | Done (reviewed again in 6e) |
| T5 | A compromised dependency (supply chain attack) | A popular package publishes a malicious version | Few dependencies, all well-known; exact versions locked in `pubspec.lock` and enforced in CI; GitHub Actions pinned to commit SHAs; Dependabot for updates (each one reviewed). The encrypted SQLite binary is checked against SHA-256 hashes by the sqlite3 package. Since step 6d the app has INTERNET, so a bad package could try to phone home: this is why every new dependency is reviewed and the list below stays short. | Done |
| T6 | Bad input corrupts data or crashes the app | Typing "-5" or huge numbers, very long notes | Strict amount parser (positive, max 2 decimals, max 1,000,000 €), length limits, and the database itself enforces `amount > 0`, valid category (foreign keys) and length limits. All SQL is built by drift with bound parameters, so there is no SQL injection. | Done |
| T7 | Someone picks up your unlocked phone | A friend opens the app, or glances at the recent-apps screen | Optional app lock: fingerprint, or the phone's PIN/pattern/password, on opening and after 1 minute in the background. While locked, the app's screens are not even built. `FLAG_SECURE` shows a blank card in recent apps and blocks screenshots and screen recording. On Windows: Windows Hello, and `WDA_EXCLUDEFROMCAPTURE` keeps the window out of screenshots, recordings and screen sharing. | Done |
| T12 | A backup file is stolen | A backup on Google Drive or a laptop is copied | Backups are encrypted with AES-256-GCM using a key derived from your password with Argon2id (19 MiB, 2 passes: slow to guess on purpose). Any change to the file is detected. A restored file is treated as untrusted: every field is type-checked and the database rules apply, inside one transaction, so a bad file changes nothing. | Done |
| T8 | A fake app update | Someone builds a modified APK | Release APKs are signed with a private key that only exists in your password manager and as an encrypted GitHub secret. Android refuses updates signed with another key. Releases are built only by the Release workflow from main, after all CI checks, refuse to build without the permanent key, and publish SHA-256 checksums. On Android the app can download and install the new version itself (T16), and otherwise opens its GitHub page (T13); either way Android checks the signature. | Needs the key (docs/RELEASING.md) |
| T13 | The update check is abused | A fake or tampered reply points you to a malicious download; the check leaks data | Off unless you press "Search for updates" or switch on the daily check. It contacts only `api.github.com`, for this repository's latest release, and sends nothing about you or your data (a plain request with the app's name). The reply is untrusted: it must be JSON, the version must look like `1.2.3`, and the link must be an `https://github.com/RogerCasas/budget-app/releases/...` page (no `..`, encoded slashes, ports or user names), or the check fails. On Android, Download may point straight at the release's APK (`budget-<version>.apk`, or `budget.apk` in older releases), which must be under this repository's `/releases/download/` path, or the app uses the release page. On Android the app may download that APK itself when GitHub's reply also gives its size and SHA-256 (T16); otherwise it opens the link in your browser. Android installs only an APK signed with our key (T8). No GitHub token is built into the app. | Done |
| T9 | Secrets leak through the public repo | A password or key is committed | `.gitignore` blocks keystores and `key.properties`; turn on GitHub secret scanning and push protection when the repo goes public. | Partly |
| T10 | Sync is intercepted, faked, or sends bad data | Someone on the Wi-Fi listens in or pretends to be your laptop; a stranger tries to pair; a buggy or modified app sends rubbish | Mutual TLS with both certificates pinned at pairing (a stranger fails the handshake); pairing needs an open 2-minute window, a one-time secret (QR) or matching 6-digit codes (typed), and your OK; home addresses only; 32 MB message limit and timeouts; synced rows are untrusted input (type-checked, database rules, all-or-nothing). Tested over real TLS in `sync_network_test.dart`. Automatic sync (6f) reuses the same server and client: with it switched on, the computer listens whenever its app is open (not only on the Sync screen), but that listener refuses every pairing request, so only already-paired devices get in; it never runs while the app is closed or locked, so there is no background service and no new permission (`auto_sync_test.dart`). | Done (6c engine, 6d screens, 6f automatic) |
| T11 | Camera / photo access abused | A permission lets the app use the camera or read all photos | No camera or storage permission: the phone's camera app or Android's photo picker hands over only the one photo chosen. Read on the phone with ML Kit's bundled model, no upload. ML Kit's network permissions are removed from the manifest. The photo is deleted right after reading; no photo metadata (location) is requested. The same path reads the pairing QR code (step 6d). | Done |
| T14 | A shared-expenses update is read, forged or replayed | The file sits in a chat app or its cloud backup; someone sends a fake file; an old file is imported again | Partner pairing in person (QR photos, 6-digit code compared, no network). X25519 key agreement + HKDF give a key only the two phones have; files are AES-256-GCM encrypted and authenticated (header included). On import: size limit, sender and recipient checked, every row checked strictly (only known fields, payer one of you two, amounts within limits), one transaction. Replaying an old file changes nothing (merge is idempotent; "keeping beats deleting"). Only shared expenses travel, never your other data. No forward secrecy: a stolen partner key could read old files kept by an attacker; unpair and pair again for a new key | Done (step 7) |
| T15 | The direct exchange is abused | Someone on the same Wi-Fi or hotspot connects to the waiting phone, listens in, or shows a fake code | The waiting phone listens only while its "Exchange in person" screen is open, on a port the system picks at random, accepts only private addresses and one visitor at a time, and stops after the first exchange that succeeds. Both directions carry the same encrypted and authenticated update file as T14, so the connection needs no TLS of its own: a listener learns only sizes, and nobody without the partner key can make a file that is accepted. The visitor sends its file first; the waiting phone answers with its own only after that file decrypted and merged, so a stranger who connects gets nothing. A code from a phone you aren't paired with is refused before connecting. A recorded file replayed later changes nothing (T14). **Without a QR code (0.9.6):** while the screen is open, one phone (chosen by comparing the two public keys) listens on a fixed port, 47823 (a random one if taken), and announces itself on the Wi-Fi with Android's own service discovery (mDNS, `NsdManager`: no permission, no library) as `Budget-` plus 10 hex characters of an HMAC with the pairing key, so the name says nothing about you and only your partner can know it. The other phone looks for that name and also tries the address where it last met the partner, kept in secure storage (a home address, deleted on unpairing). A found or remembered address is only a place to try: it must be a home address and never this phone's own, and the exchange itself proves who is there, exactly as above. Remaining: someone on the same Wi-Fi can see that a Budget phone is waiting while the screen is open, and the fixed port makes it easier to knock (it learns nothing without the key) | Done (step 7, 0.9.0; no QR 0.9.6) |
| T16 | One-tap updates are abused | A fake download, a swapped file, or a bug used to install some other app | Only when you tap Update. Downloads only from this repository's `/releases/download/` link on github.com, following at most 5 redirects by hand and only to `objects.githubusercontent.com` or `release-assets.githubusercontent.com`, HTTPS only, no ports or user names. The file must have exactly the size and SHA-256 that GitHub's reply gives for it, or it is deleted. It is written to the app's private cache, and the Android side accepts only a file inside that cache. The install session is created for our own package name (`setAppPackageName`), so Android refuses any other app; Android then checks our signature (T8) and shows its own confirmation. The file is deleted once Android has copied it. Remaining risk: code running inside the app through some other bug could ask Android to install something else; Android would still show its install screen. Covered by the audit (A). Since 0.9.6 the update's progress also shows in one notification, with no data in it (see the permission notes below) | Done (0.9.x) |
| T17 | A file opened from another app is abused | Any app on the phone asks Budget to open a file ("Open with" or "Share"), sends a huge or endless file, a fake update, or a file path to one of our own files | A windowless screen (`OpenFileActivity`) accepts it and hands it to the Budget window already running, so there is never a second copy of the app inside the other app's task; it reads nothing itself. Only `content://` addresses (no `file://` paths, no web links), of the generic file type messaging apps use for `.bshare`. Android reads it through the sending app's permission, on a background thread, and stops past 5 MiB, the same limit as an update file. Nothing is imported until the app is unlocked. Then the bytes go through exactly the same checks as a picked file (T14): only a file encrypted with your partner key, from your partner, to you, is accepted; anything else is refused with a plain message and changes nothing. The intent is handled once, so turning the phone does not import twice. No new permission | Done (0.9.6) |

## Audit A, first pass (December 2026)

A review of the whole app on main after 0.9.0 (storage, network, updates,
Android and desktop, input from outside, supply chain). No high-severity
problem was found. Fixed:

- **The database key can no longer be replaced.** A new key is made only
  when there is no database file yet. If the file exists but its key can't
  be read, the app stops with a clear message instead of saving a new key
  over the old one, which would have made the data unreadable for good
  (`database_key_test.dart`).
- **Stamps from the future are refused.** A synced row or partner file
  whose time stamp is more than a day ahead of this device's clock is
  refused as a whole, so a phone with a wrong date can't win every conflict.
- **Partner files unzip with a running limit** (50 MiB), instead of checking
  the size only after unzipping everything.
- **The sync server** closes connections beyond 4 at once, wants the first
  message within 10 seconds, and no longer sends internal error details back.

Still to do: keep the release signing secrets in a protected GitHub
environment that only `main` can use.

## Decisions that kept the permission count low

- **Budget alerts** are shown inside the app instead of as phone
  notifications: a budget only changes
  when you add an expense in the app, so that is when the alert is useful.
- **Recurring bills** are created when the app opens or resumes instead of by
  a background job or alarm: you only see entries with the app open anyway.
- **Receipt scanning** uses the phone's camera app and photo picker instead
  of the CAMERA and storage permissions, and removes the INTERNET and
  ACCESS_NETWORK_STATE permissions that ML Kit's libraries try to add.

- **App lock** needs `USE_BIOMETRIC` (and possibly its old name
  `USE_FINGERPRINT`). Both are "normal" permissions: granted at install with
  no prompt, they only allow showing Android's biometric dialog. The app gets
  a yes/no answer, never the fingerprint.
- **Backups** use Android's system file dialog (Storage Access Framework),
  so no storage permission is needed: Android gives the app only the one
  file you pick or create.
- **Sync** (step 6d) is the one feature that needs `INTERNET`. Alternatives
  considered: Bluetooth (needs location or nearby-devices permissions, and
  is slow), or a USB cable (awkward every time). INTERNET is a "normal"
  permission (no prompt) but it is powerful, so it is fenced in code: home
  addresses only, pinned certificates, only on your action.
- **One-tap updates** need `REQUEST_INSTALL_PACKAGES` (asked for by Roger,
  23 Dec 2026, after seeing Grayjay do it). It is a "special" permission:
  Android grants it only after you switch on "Install unknown apps" for
  Budget once, and still shows its own install screen every time. Our
  code limits it further (T16). Alternative kept as a fallback: open the
  download in the browser, which needs no permission.
- **Update progress notification** needs `POST_NOTIFICATIONS` (asked for
  by Roger, 26 Dec 2026, again after Grayjay: follow the update in the
  notifications and know it's done when the notification goes away). On
  Android 13+ it is a runtime permission: Budget asks only when you tap
  Update, and if you say no the update works the same, with the dialog in
  the app only. Fenced in code: one quiet notification (no sound, no
  pop-up), only for an update you started, holding only "Updating Budget
  to 1.2.3", a step and a bar: never amounts, notes or names, so it is
  safe on the lock screen. It can't open anything when tapped. The new
  version removes it (`UpdatedReceiver`, not exported, only Android's
  `MY_PACKAGE_REPLACED`). Alternative considered: the dialog only (kept as
  the fallback). Budget alerts still stay inside the app (above).

## Dependencies and why we trust them

| Package | Why | Native code / permissions |
|---|---|---|
| drift, sqlite3 (sqlite3mc build) | Database and encryption | Bundled SQLite library, hash-checked; no permissions |
| flutter_secure_storage | Keeps the database key in the Android Keystore | Android plugin; no permissions |
| path_provider, path | Finds the app-private folder | Android plugin; no permissions |
| intl | Date and euro formatting, translated texts (with gen-l10n, Flutter's own tool; no extra package) | Pure Dart |
| fl_chart | Charts (step 3) | Pure Dart, no platform code |
| image_picker | Camera app / photo picker hand-off (step 4) | Android plugin with a private (non-exported) file provider; no permissions |
| local_auth | App lock (step 5), official Flutter team plugin | Android plugin; USE_BIOMETRIC only |
| cryptography | Argon2id and AES-GCM for backups (step 5) | Pure Dart; widely used, implements standard algorithms (no home-made crypto) |
| flutter_file_dialog | System save/open file dialogs (step 5) | Android plugin; no permissions |
| file_selector | Save/open dialogs on Windows (step 6b), Flutter team package | Desktop plugin; no permissions |
| basic_utils (+ pointycastle) | Creates each device's key pair and self-signed certificate once (step 6c). Dart can use certificates but not create them | Pure Dart; widely used; standard algorithms (P-256, SHA-256), no home-made crypto |
| google_mlkit_text_recognition | Reads receipts on the phone (step 4) | Google ML Kit, bundled Latin model; its ACCESS_NETWORK_STATE and statistics upload backend are removed in our manifest |
| google_mlkit_barcode_scanning | Reads the pairing QR code from a photo (step 6d), same family and maintainers as the text one | Google ML Kit, bundled barcode model (`com.google.mlkit:barcode-scanning`, works offline); same removals |
| url_launcher | Opens the release page in your browser (update check), Flutter team package | Android plugin; no permissions. Android 11+ needs a `<queries>` entry to see that a browser exists (https links only); this lists no other apps |
| qr_flutter (+ qr) | Draws the pairing QR code on the computer (step 6d) and the partner code on the phone (step 7) | Pure Dart, no platform code, no permissions |
| share_plus | Opens Android's share sheet to send a shared-expenses update file (step 7), Flutter Community Plus package, very widely used | Android plugin; no permissions. Adds a private file provider (`exported=false`) that lends only the file being shared, and a private receiver to learn which app was picked |

## Out of scope (we say it openly)

- **A phone that is already fully compromised** (rooted by an attacker, or
  with malware that has system rights). It can read the screen and memory
  while you use the app. No app can fully defend against that.
- **Forgetting your phone's screen lock.** Android Keystore protection is
  strongest when the phone has a PIN, pattern or password. Use one.
- **Losing the phone without a backup.** Data that exists only on one phone
  is lost with it. Make encrypted backups regularly and keep one off the
  phone. This is the price of "no cloud" (until sync, step 6).
- **Forgetting the backup password.** Nobody can recover it. That is the
  point of strong encryption.
- **Someone who knows your phone PIN** can open the app (the lock accepts
  the phone PIN as a fallback, by your choice).

## Rules for every change

1. **New permission?** Must be justified in this file first, and the CI
   permission check updated on purpose. Ask for runtime permissions only at
   the moment they are needed.
2. **New dependency?** Prefer none. Otherwise: widely used, maintained,
   minimal permissions; write down why in the table above.
3. **Never** log amounts, notes or keys (`print`/`debugPrint`), and never put
   secrets in the code or the repo.
4. **Never** build SQL by gluing strings with user input. Use drift queries.
5. **Never** fall back to an unencrypted database (the app refuses to start
   instead, see `ensureEncryptionAvailable`).
6. Data leaves the app only through an action you start (export, sync), and
   always encrypted.
7. **When to review security again.** A change that touches any of these
   gets a focused security review of that part before it merges, written
   down in its pull request:
   - a permission;
   - the network: a new address the app contacts, a new way data leaves
     the phone, or changes to sync, pairing or the in-person exchange;
   - keys, encryption or storage: the database key, backups, partner keys,
     or a new kind of stored data;
   - input from outside: a new file format, QR code, import, or anything
     else someone else produced;
   - updates and releases: the update check, the installer, the release
     workflow or its secrets;
   - dependencies: a new library, a major version of a security-relevant
     one (encryption, secure storage, SQLite, certificates), or a
     Dependabot security alert;
   - a new platform, or a big Android or Flutter upgrade (target SDK).

   A **full audit** of the whole app (like audit A above): before v1.0.0,
   before the app's users or data change in kind (more than two people
   sharing, investments), and otherwise about once a year. Screens, texts,
   colours, sorting and budget logic need no review while they use the
   database the normal way.

## Reporting a problem

When the repository is public: please report security problems privately
through GitHub's "Report a vulnerability" button (Security tab) rather than in
a public issue.
