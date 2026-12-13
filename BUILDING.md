# Building kx7

**English** · [Русский](#русский)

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

---

## Русский

[English](#building-kx7) · **Русский**

| Папка | Что внутри |
|---|---|
| `android/` | Приложение для Android (Telegram for Android 13.4.6 с изменениями kx7) |
| `ios/` | Приложение для iPhone (Telegram-iOS с изменениями kx7) |
| `releases/` | Файлы текущего релиза: `kx7.apk`, `VERSION`, `NOTES.md` |
| `.github/workflows/` | `build_ipa.yml` собирает iPhone; `release.yml` публикует релиз |

## iPhone (в облаке)

`build_ipa.yml` запускается при каждой загрузке в `main`, которая меняет код iPhone, и вручную: **Actions → Build
kx7.ipa → Run workflow**. Готовый `kx7.ipa` — в разделе **Artifacts** на странице запуска. После удачной сборки
`release.yml` публикует релиз `v<VERSION>` с `kx7.ipa` и `releases/kx7.apk`.

Сборке нужны два секрета репозитория (**Settings → Secrets and variables → Actions → New repository secret**):
`TG_API_ID` и `TG_API_HASH` (или `API_ID` и `API_HASH`) — ваши API ID и hash с [my.telegram.org](https://my.telegram.org).
Значения секретов зашифрованы: их никто не может прочитать, а в журналах сборки они показаны как `***`. В коде
репозитория ключей нет.

Файл `.ipa` подписан тестовой подписью (как публичные сборки Telegram), поэтому его ставят через Sideloadly или AltStore.

## Android (на компьютере)

Android в облаке не собирается. Впишите свои API ID и hash в
`android/TMessagesProj/src/main/java/org/telegram/messenger/BuildVars.java` (`APP_ID`, `APP_HASH`), затем:

```
cd android
./gradlew :TMessagesProj_App:assembleAfatRelease
```

Чтобы опубликовать новый APK, положите его в `releases/kx7.apk` и загрузите: `release.yml` заменит файл в релизе.
