# Budget

A free, private budget and expense tracker for Android, Windows and Linux, built with Flutter.

- **Private by design:** your data stays on your phone, in an encrypted
  database. No ads, no tracking, no account, no cloud. Your devices sync
  directly with each other over your home Wi-Fi, encrypted, and only when
  you ask.
- **Fast entry:** amount, category, save. Income and expenses, month by month.
- **Catalan, Spanish and English:** follows your phone, or pick one in
  Settings; it switches instantly.
- **Open source:** anyone can read the code and check what it does.

Status: early development (step 6 of the [roadmap](docs/ROADMAP.md)).

## Download

These links always point to the newest release
([all releases](https://github.com/RogerCasas/budget-app/releases)):

| Device | Download |
|---|---|
| Android phone (Android 9 or newer) | [budget.apk](https://github.com/RogerCasas/budget-app/releases/latest/download/budget.apk) |
| Windows laptop | [budget-windows.zip](https://github.com/RogerCasas/budget-app/releases/latest/download/budget-windows.zip) |
| Linux desktop | [budget-linux.tar.gz](https://github.com/RogerCasas/budget-app/releases/latest/download/budget-linux.tar.gz) |
| Checksums | [SHA256SUMS.txt](https://github.com/RogerCasas/budget-app/releases/latest/download/SHA256SUMS.txt) |

While the repository is private, the links only work when you are signed in
to GitHub with access to it.

## Install on your Android phone (Android 9 or newer)

1. Download `budget.apk` (above) on the phone.
2. Open it. Android will ask you to allow installing apps from that source
   (your browser or file manager). Allow it once, install, and then you can
   turn that permission off again.
3. To update later: Settings › Updates › *Search for updates* (or switch on
   *Check automatically*). It opens the new version's page; download and
   install it the same way. Or let Obtainium do it for you (see
   [docs/RELEASING.md](docs/RELEASING.md)).

Every release is signed with the same key, so a new version installs over
the old one and keeps your data. (Test builds from before the first
release used throwaway keys: back up, uninstall, install, restore once.)

## Install on Windows (laptop)

1. Download `budget-windows.zip` (above).
2. Unzip it into a folder you keep (for example `Documents\Budget`) and run
   `budget_app.exe`. To update, unzip the new version over the same folder:
   your data is stored elsewhere and stays.
3. Windows SmartScreen warns about an unknown publisher the first time,
   because the app is not signed with a paid certificate: click
   *More info*, then *Run anyway*.

Receipt scanning is phone-only. The first time the Sync screen opens,
Windows asks whether the app may use the network: allow **Private
networks** only (your home Wi-Fi), not public ones.

## Install on Linux (desktop)

1. Download `budget-linux.tar.gz` (above) and unpack it:
   `tar -xzf budget-linux.tar.gz`.
2. Run `bundle/budget_app`. It needs GTK 3 and a keyring (GNOME Keyring or
   KWallet), which most desktops already have.

On Linux there is no app lock and no screenshot blocking (the system offers
neither); everything else works as on Windows. If a firewall is on
(for example `ufw`), allow port 47800 from your home network so your phone
can sync: `sudo ufw allow from 192.168.0.0/16 to any port 47800 proto tcp`.

## Sync your devices

1. On the computer: **Settings › Sync with your devices › Pair a phone**.
   A QR code appears for 2 minutes. Keep this screen open whenever you sync.
2. On the phone: **Settings › Sync with your devices › Pair with a
   computer › Take a photo of the QR code**. (Or type the address shown
   under the QR code and check that both screens show the same 6-digit
   code.)
3. Accept on the computer. From then on, press the sync button next to the
   computer's name on the phone. Both must be on the same Wi-Fi.

Two computers pair the same way, by typing the address.

## Develop

```bash
flutter pub get
dart run build_runner build   # regenerate lib/data/database.g.dart after changing tables
flutter analyze
flutter test
flutter run                   # with a phone connected by USB, or an emulator
```

## Documentation

- [docs/ROADMAP.md](docs/ROADMAP.md): the plan, step by step.
- [docs/SECURITY.md](docs/SECURITY.md): threat model and security rules.
- [docs/LEARNING.md](docs/LEARNING.md): theory and the reasoning behind every decision.
- [docs/RELEASING.md](docs/RELEASING.md): signing key and releases.

## License

Copyright 2026 Roger Casas. Licensed under the [Apache License 2.0](LICENSE):
you may use, change and share this app freely, including in your own
projects, as long as you keep the copyright and license notice and say what
you changed. It comes with no warranty. The licenses of the libraries it
uses are listed in the app under Settings → Open-source licenses.
