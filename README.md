# kx7

kx7 — неофициальный клиент Telegram для Android и iPhone на основе открытого кода Telegram
([Telegram for Android](https://github.com/DrKLO/Telegram), [Telegram-iOS](https://github.com/TelegramMessenger/Telegram-iOS)).
Код распространяется под лицензией GNU GPL, как и исходный Telegram.

| Папка | Что внутри |
|---|---|
| `android/` | Приложение для Android (Telegram for Android 13.4.6 + изменения kx7) |
| `ios/` | Приложение для iPhone (Telegram-iOS + изменения kx7) |
| `.github/workflows/` | Сборка в облаке: `build_ipa.yml` (только iPhone; Android собирается на компьютере) |

## Что добавляет kx7

- статистика музыки и времени в приложении, хранится в аккаунте (файл `#kx7sync` в «Избранном»), общая для Android и iPhone;
- музыка из открытых библиотек (Audius, Internet Archive), таймер сна;
- градиентный ник, который видят другие пользователи kx7;
- kx7 Settings и Кастомизация; на Android — уведомления без Google push.

## Скачать

Готовые файлы — на странице [Releases](../../releases/latest): `kx7.apk` (Android) и `kx7.ipa` (iPhone).
Релиз публикуется сам после облачной сборки iPhone (`.github/workflows/release.yml`); APK для него лежит в
`releases/kx7.apk`, номер версии — в `releases/VERSION`.

## Сборка в облаке (GitHub Actions)

В облаке собирается только iPhone: при каждой загрузке в ветку `main`, и вручную на вкладке **Actions** →
**Build kx7.ipa** → **Run workflow**. Готовый `kx7.ipa` — внизу страницы запуска, в разделе **Artifacts**.
Android в облаке не собирается: APK собирается на компьютере.

Секреты репозитория (**Settings → Secrets and variables → Actions → New repository secret**):

| Секрет | Нужен для | Что вписать |
|---|---|---|
| `TG_API_ID` (или `API_ID`) | iPhone | API ID с my.telegram.org |
| `TG_API_HASH` (или `API_HASH`) | iPhone | API hash оттуда же |

Файл `.ipa` подписан фиктивной подписью (как публичные сборки Telegram). На iPhone его ставят через
Sideloadly или AltStore со своим Apple ID; с бесплатным Apple ID подпись действует 7 дней.
