# kx7

kx7 — неофициальный клиент Telegram для Android и iPhone на основе открытого кода Telegram
([Telegram for Android](https://github.com/DrKLO/Telegram), [Telegram-iOS](https://github.com/TelegramMessenger/Telegram-iOS)).
Код распространяется под лицензией GNU GPL, как и исходный Telegram.

| Папка | Что внутри |
|---|---|
| `android/` | Приложение для Android (Telegram for Android 13.4.6 + изменения kx7) |
| `ios/` | Приложение для iPhone (Telegram-iOS + изменения kx7) |
| `.github/workflows/` | Сборка в облаке: `build_apk.yml` (Android) и `build_ipa.yml` (iPhone) |

## Что добавляет kx7

- статистика музыки и времени в приложении, хранится в аккаунте (файл `#kx7sync` в «Избранном»), общая для Android и iPhone;
- музыка из открытых библиотек (Audius, Internet Archive), таймер сна;
- градиентный ник, который видят другие пользователи kx7;
- kx7 Settings и Кастомизация; на Android — уведомления без Google push.

## Сборка в облаке (GitHub Actions)

Обе сборки запускаются при каждой загрузке в ветку `main`, и вручную на вкладке **Actions** → нужная сборка → **Run workflow**.
Готовые файлы — внизу страницы запуска, в разделе **Artifacts**: `kx7.apk` и `kx7.ipa`.

Секреты репозитория (**Settings → Secrets and variables → Actions → New repository secret**):

| Секрет | Нужен для | Что вписать |
|---|---|---|
| `TG_API_ID` (или `API_ID`) | Android и iPhone | API ID с my.telegram.org |
| `TG_API_HASH` (или `API_HASH`) | Android и iPhone | API hash оттуда же |
| `ANDROID_KEYSTORE_BASE64` | Android, по желанию | ключ подписи в base64 — чтобы APK ставился поверх уже установленного kx7 |
| `ANDROID_KEYSTORE_PASSWORD` | Android, по желанию | пароль хранилища ключа |
| `ANDROID_KEY_ALIAS` | Android, по желанию | имя ключа |
| `ANDROID_KEY_PASSWORD` | Android, по желанию | пароль ключа |

Без секретов ключа подписи Android-сборка подписывается открытым тестовым ключом Telegram:
такой APK не встанет поверх kx7, подписанного вашим ключом.

Файл `.ipa` подписан фиктивной подписью (как публичные сборки Telegram). На iPhone его ставят через
Sideloadly или AltStore со своим Apple ID; с бесплатным Apple ID подпись действует 7 дней.
