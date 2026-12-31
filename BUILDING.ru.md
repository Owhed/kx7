# Сборка kx7

[English](https://github.com/Owhed/kx7/blob/main/BUILDING.md) · **Русский**

| Папка | Что внутри |
|---|---|
| `android/` | Приложение для Android (Telegram for Android 13.5.0 с изменениями kx7) |
| `ios/` | Приложение для iPhone (Telegram-iOS с изменениями kx7) |
| `releases/` | `VERSION` и `NOTES.md` текущего релиза |
| `.github/workflows/` | `build_apk.yml` собирает Android; `build_ipa.yml` собирает iPhone; `release.yml` публикует релиз |

## iPhone (в облаке)

`build_ipa.yml` запускается при каждой загрузке в `main`, которая меняет код iPhone, и вручную: **Actions → Build
kx7.ipa → Run workflow**. Готовый `kx7.ipa` — в разделе **Artifacts** на странице запуска. После удачной сборки
`release.yml` публикует релиз `v<VERSION>` (см. раздел Android).

Сборке нужны два секрета репозитория (**Settings → Secrets and variables → Actions → New repository secret**):
`TG_API_ID` и `TG_API_HASH` (или `API_ID` и `API_HASH`) — ваши API ID и hash с [my.telegram.org](https://my.telegram.org).
Значения секретов зашифрованы: их никто не может прочитать, а в журналах сборки они показаны как `***`. В коде
репозитория ключей нет.

Файл `.ipa` подписан тестовой подписью (как публичные сборки Telegram), поэтому его ставят через Sideloadly или AltStore.

## Android (в облаке)

`build_apk.yml` запускается при каждой загрузке в `main`, которая меняет `android/`, и вручную: **Actions → Build
kx7.apk → Run workflow**. Готовый `kx7.apk` — в разделе **Artifacts** на странице запуска. `release.yml` публикует новую
версию, когда собраны и `kx7.apk`, и `kx7.ipa` этой версии.

Кроме `TG_API_ID` и `TG_API_HASH` сборке нужен ключ подписи в четырёх секретах: `ANDROID_KEYSTORE_BASE64` (файл `.jks`
в base64), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` и `ANDROID_KEY_PASSWORD`. Сборка проверяет, что APK подписан
сертификатом kx7: подписанный другим ключом не встанет поверх kx7, который уже стоит на телефоне. Для своего форка
создайте свой ключ и поменяйте `CERT_SHA256` в `build_apk.yml`.

Собрать на компьютере тоже можно: впишите свои API ID и hash в `BuildVars.java` (`APP_ID`, `APP_HASH`) и выполните
`./gradlew :TMessagesProj_App:assembleAfatRelease` в папке `android/`.
