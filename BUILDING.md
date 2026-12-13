# Building kx7

**English** · [Русский](https://github.com/Owhed/kx7/blob/main/BUILDING.ru.md)

| Folder | Contents |
|---|---|
| `android/` | The Android app (Telegram for Android 13.4.6 with kx7's changes) |
| `ios/` | The iPhone app (Telegram-iOS with kx7's changes) |
| `releases/` | The files of the current release: `kx7.apk`, `VERSION`, `NOTES.md` |
| `.github/workflows/` | `build_ipa.yml` builds the iPhone app; `release.yml` publishes the release |

## iPhone (in the cloud)

`build_ipa.yml` runs on every push to `main` that changes the iPhone code, and by hand: **Actions → Build kx7.ipa →
Run workflow**. The `kx7.ipa` is under **Artifacts** on the run's page. When the build succeeds, `release.yml`
publishes the release `v<VERSION>` with `kx7.ipa` and `releases/kx7.apk`.

The build needs two repository secrets (**Settings → Secrets and variables → Actions → New repository secret**):
`TG_API_ID` and `TG_API_HASH` (or `API_ID` and `API_HASH`), your API ID and hash from
[my.telegram.org](https://my.telegram.org). Secret values are encrypted: nobody can read them, and build logs show
them as `***`. The code in this repository contains no keys.

The `.ipa` carries a test signature (like Telegram's public builds), so it is installed with Sideloadly or AltStore.

## Android (on a computer)

Android is not built in the cloud. Put your API ID and hash into
`android/TMessagesProj/src/main/java/org/telegram/messenger/BuildVars.java` (`APP_ID`, `APP_HASH`), then:

```
cd android
./gradlew :TMessagesProj_App:assembleAfatRelease
```

To publish a new APK, put it into `releases/kx7.apk` and push: `release.yml` replaces the file in the release.
