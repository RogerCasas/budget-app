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

In the repository: Settings > Secrets and variables > Actions > New
repository secret. Add four secrets:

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
