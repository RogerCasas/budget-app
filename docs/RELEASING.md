# Releasing and signing

Android only installs an update if it is signed with the **same key** as the
installed app. So we need one permanent release key, kept secret.

## One-time: create the release key (on your own computer)

You need a JDK (Android Studio includes one; `keytool` is in its `jbr/bin`).

```bash
keytool -genkeypair -v -keystore budget-release.jks -keyalg RSA -keysize 4096 \
  -validity 10000 -alias budget
```

Choose a strong password. **Back up `budget-release.jks` and the password in
your password manager.** If you lose them you can never update the app again
(users would have to uninstall and lose their data). If someone else gets
them, they could publish a fake update.

## Give the key to GitHub Actions

In the repository: Settings > Environments > New environment, named
`release`. Under "Deployment branches and tags" choose "Selected branches
and tags" and add `main`. Then, in that environment, "Add environment
secret" four times (not repository secrets: only release builds from
`main` can use environment secrets):

| Secret | Value |
|---|---|
| `BUDGET_KEYSTORE_BASE64` | the keystore as base64 (`base64 -w0 budget-release.jks`, or on Windows PowerShell `[Convert]::ToBase64String([IO.File]::ReadAllBytes("budget-release.jks"))`) |
| `BUDGET_KEYSTORE_PASSWORD` | the keystore password |
| `BUDGET_KEY_ALIAS` | `budget` |
| `BUDGET_KEY_PASSWORD` | the key password (same as the keystore one if you pressed Enter) |

GitHub stores secrets encrypted, never shows them in logs, and does not give
them to pull requests from forks, so strangers cannot steal the key by opening
a pull request.

## Local release builds (optional)

Create `android/key.properties` (git-ignored, never commit it):

```
storeFile=C:/path/to/budget-release.jks
storePassword=...
keyAlias=budget
keyPassword=...
```

## Publish a version

1. Make sure the four secrets above exist. The release fails on purpose
   without them: an APK signed with a throwaway key could never be updated.
2. On GitHub: **Actions › Release › Run workflow**, branch `main`, and type
   the version, for example `0.2.0` (major.minor.patch, digits only).
3. About 20 minutes later the version appears under **Releases**, with:
   - `budget-<version>.apk` for Android,
   - `budget-<version>-windows.zip` and `budget-<version>-linux.tar.gz`,
   - `SHA256SUMS.txt`, to check a download wasn't changed
     (`sha256sum -c SHA256SUMS.txt`).

   The file names are the same in every release, so the README's download
   links (`.../releases/latest/download/budget.apk`) always give the newest
   version without editing the README.

Every build (CI, pull request or release) gets a build number from the
clock (`scripts/build_args.sh`), so a newer APK always installs over an
older one. The version name is only what people see.

## Updates from inside the app

Settings › Updates › *Search for updates* asks GitHub for the latest
release and, if it is newer, opens its page in your browser. *Check
automatically* does the same once a day when the app opens. The app never
downloads or installs anything itself. (This needs the repository to be
public, as it is since December 2026: GitHub hides a private repository's
releases, and the app then reports "No release found".)

## Automatic updates on the phone: Obtainium (optional)

[Obtainium](https://github.com/ImranR98/Obtainium) is a free, open-source
Android app that watches a project's GitHub Releases and installs new APKs.
Use it if you prefer updates to be installed for you.

1. Install Obtainium from its GitHub Releases page (or F-Droid / IzzyOnDroid).
2. **Add app**, paste `https://github.com/RogerCasas/budget-app`.
3. No GitHub token is needed: the repository is public.
4. Obtainium checks in the background and asks before installing (Android
   always shows its own "Update this app?" prompt the first time).

The first install after the permanent key exists must replace the
test builds, which were signed with throwaway keys: export a backup
(Settings › Create a backup), uninstall, install the release, restore the
backup. From then on every update keeps your data.

## On Windows and Linux

Your data is stored outside the app folder (Windows: `%APPDATA%`, Linux:
`~/.local/share`), so updating is: download the new zip or tar.gz and unpack
it over the old folder.
