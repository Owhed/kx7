# Building kx7

**English** · [Русский](https://github.com/Owhed/kx7/blob/main/BUILDING.ru.md)

| Folder | Contents |
|---|---|
| `android/` | The Android app (Telegram for Android 13.5.0 with kx7's changes) |
| `ios/` | The iPhone app (Telegram-iOS with kx7's changes) |
| `releases/` | The current release's `VERSION` and `NOTES.md` |
| `.github/workflows/` | `build_apk.yml` builds the Android app; `build_ipa.yml` builds the iPhone app; `release.yml` publishes the release |

## iPhone (in the cloud)

`build_ipa.yml` runs on every push to `main` that changes the iPhone code, and by hand: **Actions → Build kx7.ipa →
Run workflow**. The `kx7.ipa` is under **Artifacts** on the run's page. When the build succeeds, `release.yml`
publishes the release `v<VERSION>` (see Android below).

The build needs two repository secrets (**Settings → Secrets and variables → Actions → New repository secret**):
`TG_API_ID` and `TG_API_HASH` (or `API_ID` and `API_HASH`), your API ID and hash from
[my.telegram.org](https://my.telegram.org). Secret values are encrypted: nobody can read them, and build logs show
them as `***`. The code in this repository contains no keys.

The `.ipa` carries a test signature (like Telegram's public builds), so it is installed with Sideloadly or AltStore.

## Android (in the cloud)

`build_apk.yml` runs on every push to `main` that changes `android/`, and by hand: **Actions → Build kx7.apk → Run
workflow**. The `kx7.apk` is under **Artifacts** on the run's page. `release.yml` publishes a new version when both
`kx7.apk` and `kx7.ipa` of that version are built.

Besides `TG_API_ID` and `TG_API_HASH`, the build needs the signing key in four secrets: `ANDROID_KEYSTORE_BASE64` (the
`.jks` file in base64), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`. The build checks
that the APK carries kx7's certificate: one signed with another key does not install over kx7 already on a phone. For
your own fork, make your own key and change `CERT_SHA256` in `build_apk.yml`.

To build on a computer instead, put your API ID and hash into `BuildVars.java` (`APP_ID`, `APP_HASH`) and run
`./gradlew :TMessagesProj_App:assembleAfatRelease` in `android/`.
