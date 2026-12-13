# Сборка kx7

[English](https://github.com/Owhed/kx7/blob/main/BUILDING.md) · **Русский**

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
