# kx7 для iOS 6.1.6 (armv7): анализ и план

Цель: kx7, который ставится и работает на iPhone 3GS и iPod touch 4G с iOS 6.1.6, и `.ipa` для него, собираемый в GitHub Actions.
Документ описывает текущее состояние `ios/` (декабрь 2026, kx7 1.3.2 → 1.4) и предлагает план. Код клиента для iOS 6 пока не менялся.

## 1. Что сейчас в репозитории

- `ios/` — актуальный Telegram-iOS (форк официальных исходников). Сборка только через **Bazel** (`build-system/Make/Make.py`), без `.xcodeproj`/`.xcworkspace`: проект Xcode при желании генерируется из Bazel.
- Xcode **27.1**, iOS SDK 27, `minimum_os_version = "15.0"` во всех целях, архитектура только **arm64**.
- 280 модулей в `ios/submodules/`, плюс `ios/third-party/` (boringssl, webrtc, dav1d, libvpx, opus, td, lean-runtime, wamr, quickjs-ng и др.).
- Объём собственного кода (без third-party):

| Язык | Файлов | Строк |
|---|---|---|
| Swift | 8 340 | ~2 720 000 |
| Objective-C (.m/.mm) | 1 080 | ~381 000 |
| C/C++ | 4 088 | ~2 080 000 (в основном вендорные библиотеки внутри submodules) |

- `.github/workflows/build_ipa.yml` — сборка `kx7.ipa` на раннере `xcode-27` (macOS 27), Bazel 9.2, `release_arm64`, фейковая подпись, 2–3 часа.
- `.github/workflows/release.yml` — публикует GitHub Release из `releases/VERSION` с `kx7.apk` (из репозитория) и `kx7.ipa` (из сборки).

## 2. Модули и совместимость с iOS 6

| Модуль | Язык | Строк | iOS 6 |
|---|---|---|---|
| TelegramCore (API, синхронизация, аккаунт) | Swift | 307 k | нет: Swift, async/await, Lean-ядро синхронизации |
| Postbox (база данных поверх SQLCipher) | Swift | 78 k | нет: Swift |
| Display, AsyncDisplayKit-обвязка (UI-движок) | Swift (+ObjC ASDK 19 k) | 55 k | нет: Swift, iOS 13+ API |
| TelegramUI и ~200 UI-модулей (чаты, настройки, медиа, звонки, Premium, Stories…) | Swift | 1 333 k | нет |
| MTProtoRustEngine | Swift + Rust | 9 k | нет: Swift, Rust std не собирается под armv7-ios 6 |
| SwiftSignalKit | Swift | 18 k | нет |
| **SSignalKit** (ObjC-часть) | ObjC | 2.9 k | **да**, с мелкими правками |
| **MtProtoKit** | ObjC | 34.6 k | **да**, после правок (см. ниже) |
| LegacyComponents (старые ObjC-контроллеры камеры, пикера, редактора) | ObjC | 133 k | частично: 37 файлов из 379 уже используют iOS 7+ API, много кода зависит от iOS 8–11 |
| EncryptionProvider / OpenSSLEncryptionProvider | ObjC++ + BoringSSL | <1 k | заменить: см. раздел 4 |
| MusicPro (поиск музыки kx7), KxUpdateCheck | Swift | 5.7 k | переписать на ObjC |
| Звонки (TelegramVoip, webrtc), Lottie, видео-кодеки, Metal-эффекты | Swift/C++17 | — | не переносить |

API iOS 7+ по всему коду (файлов): `UIVisualEffectView` 74, `@available` 688, `async/await` 844, `import Photos` 89, `import Metal` 91, `WKWebView` 25, `safeAreaInsets` 34, `LocalAuthentication` 10, `UserNotifications` 7, `Intents` 13, `NSURLSession` 5, `UIAlertController` 5. `JavaScriptCore`, `MultipeerConnectivity`, `GameController`, `NSLayoutAnchor` не используются.

### Главный вывод

Около 88% кода клиента на Swift и Objective-C приходится на Swift. Swift не запускается на iOS 6 (минимум iOS 7, а современный Swift требует iOS 12+), поэтому «перевести Swift на Objective-C» означает переписать ~2.7 млн строк, причём сам код опирается на API iOS 13–27 (async/await, Metal, Photos, UNUserNotificationCenter, compositional layout). Это не порт, а написание нового клиента, и пытаться делать его «внутри» текущего дерева бессмысленно: из TelegramCore/Postbox/Display нечего сохранить.

**Предложение:** собрать отдельный лёгкий клиент **kx7 Legacy** в новой папке `ios-legacy/` на чистом Objective-C (+C, C++11 не выше), с фреймовой вёрсткой в стиле Telegram 2013 года, и переиспользовать из текущего `ios/` то, что уже на ObjC:

- **MtProtoKit** (сетевой стек MTProto 2.0: TCP, obfuscated2/intermediate, MTProxy, ключи авторизации, переходы между DC);
- **SSignalKit** (ObjC-сигналы);
- **TL-схему** `ios/submodules/TelegramApi/swift_scheme.tl` (3 390 строк, актуальный слой) как источник для генератора ObjC-кода.

Текущий клиент для iOS 15+ остаётся как есть и дальше выходит как `kx7.ipa`; клиент для iOS 6 выходит отдельным файлом `kx7-ios6.ipa` в тех же релизах.

## 3. MTProto: слой и 64-битные ID

- Текущий слой: **236** (`TelegramCore/Sources/State/Serialization.swift`, `currentLayer()`).
- В схеме все ID пользователей, чатов и каналов уже `long`: `user#b1b8cc83 … id:long`, `channel#7ad15240 … id:long`. То есть 64-битные ID поддержаны, а схема свежая. Сервер Telegram требует их с 2021 года; старые клиенты (слой < 133) войти не смогут.
- Для Legacy-клиента: генератор пишет все `long` как `int64_t` / `NSNumber longLongValue`, ничего не хранит в `NSInteger` (на armv7 он 32-битный), в SQLite — `INTEGER` (64 бит). Генерировать будем не всю схему, а нужные ~60 методов и их типы (auth, help, updates, messages, users, contacts, upload, photos, account), обновляя слой простым обновлением `.tl` из основного клиента.
- Транспорт: MTProto по TCP **не использует TLS** (своё шифрование AES-IGE + DH), поэтому устаревшие корни и шифры iOS 6 его не затрагивают. MtProtoKit уже ходит через `GCDAsyncSocket` (BSD-сокеты + GCD, есть в iOS 6) и умеет intermediate/padded и obfuscated2.

### Правки в MtProtoKit для iOS 6

| Что | Где | Замена |
|---|---|---|
| `os_unfair_lock` (iOS 10+), 45 мест | MTTimer, MTContext, MTSignal, MTSubscriber, MTDatacenterAuthAction, MTAtomic | `pthread_mutex_t` (или `OSSpinLock`) |
| `<stdatomic.h>` | MTAtomic.m | `OSAtomic*` из `<libkern/OSAtomic.h>` |
| `NSURLSession` | MTHttpRequestOperation.m (HTTP-транспорт и загрузка конфигурации) | `NSURLConnection` (только для http://, HTTPS — через свой TLS, см. ниже) |
| `EncryptionProvider` на BoringSSL (RSA, DH, bignum, SHA, AES) | EncryptionProvider, OpenSSLEncryptionProvider | AES/SHA — CommonCrypto (есть в iOS 6); bignum/RSA/DH/SRP-2FA — статически `mbedTLS` (C99, хорошо собирается под armv7) |
| `-Werror` и новые предупреждения clang | BUILD | убрать `-Werror` в Legacy-сборке |

## 4. HTTPS на iOS 6

Системный TLS iOS 6 не знает корней, которыми сейчас подписаны GitHub и большинство сайтов (ISRG Root X1, USERTrust ECC и т. п.), и не поддерживает AES-GCM/ChaCha20. Поэтому всё, что идёт по HTTPS (проверка обновлений через api.github.com, открытие ссылок, внешние превью), делаем через статически слинкованный **mbedTLS** (TLS 1.2, ECDHE + AES-GCM) со своим `cacert.pem` в бандле. Медиа Telegram качается по MTProto (`upload.getFile`), HTTPS ему не нужен. Ссылки открываются в `UIWebView` только на старых сайтах; остальные лучше открывать во «внешнем» Safari или вообще показывать как текст.

## 5. Что получится на 3GS / iPod 4G (256 МБ ОЗУ, Cortex-A8)

Реально: вход (код по SMS или в другом приложении Telegram, облачный пароль через SRP), список чатов, личные чаты, группы и каналы на чтение и запись, текст, фото (просмотр и отправка из галереи через `AssetsLibrary`), файлы, аватарки, статичные стикеры (WebP → PNG через libwebp), голосовые (Opus через opusfile), уведомления только пока приложение открыто (APNs для неофициального клиента недоступен, как и сейчас на iPhone).

Не будет: звонки, видео-кружки и видео в высоком качестве, анимированные стикеры и эмодзи (Lottie/WebM), Stories, Premium, Mini Apps, секретные чаты на первом этапе.

Риск: Telegram иногда требует при входе проверку reCAPTCHA / Firebase. Если она будет запрошена, на iOS 6 её не пройти; тогда вход нужно делать кодом из уже открытого Telegram на другом устройстве.

## 6. Сборка в GitHub Actions

Xcode 14+ не умеет armv7 и deployment target ниже iOS 11, старые Xcode (4.6/5.x с iPhoneOS6.1.sdk) не запускаются на macOS-раннерах GitHub. Поэтому сборка Legacy-клиента идёт **на Linux через Theos**, не трогая текущий `build_ipa.yml`:

- раннер `ubuntu-latest` (минуты вместо 2–3 часов на macOS);
- **Theos** + iOS-тулчейн clang/ld64 для Linux (L1ghtmann/llvm-project или cctools-port): современный clang всё ещё генерирует armv7 для `-miphoneos-version-min=6.0`;
- **iPhoneOS6.1.sdk** (заголовки и `.tbd`/стабы библиотек) — берётся из публичного архива SDK и кешируется в `actions/cache`; ссылку и SHA-256 закрепляем в `ios-legacy/sdk.json`;
- флаги: `ARCHS = armv7`, `TARGET = iphone:clang:6.1:6.0`, `-fobjc-arc`, `-std=gnu99`, `-std=c++11 -stdlib=libc++`, без bitcode, без Asset Catalogs (картинки — `name.png` + `name@2x.png`), `Info.plist` с `MinimumOSVersion = 6.0`, `UIRequiredDeviceCapabilities = armv7`;
- подпись `ldid -S` (фейковая), упаковка в `Payload/kx7.app` → `kx7-ios6.ipa`;
- шаг проверки: `otool -l` / `llvm-objdump` подтверждает `LC_VERSION_MIN_IPHONEOS 6.0` и архитектуру armv7;
- новый workflow `build_ipa_ios6.yml` (по путям `ios-legacy/**`), а `release.yml` добавляет `kx7-ios6.ipa` в релиз, если он есть.

Установка: на iOS 6.1.6 без джейлбрейка неподписанный `.ipa` не поставить (Sideloadly/AltStore не поддерживают iOS 6). Нужен джейлбрейк p0sixspwn + AppSync Unified, после чего `.ipa` ставится через Filza/iFile/ipainstaller, или подпись платным Apple Developer-сертификатом.

## 7. Пошаговый план

| Этап | Что делаем | Как проверить |
|---|---|---|
| 0 | `ios-legacy/` со скелетом (AppDelegate, пустой `UINavigationController`, иконки PNG), Theos-Makefile, `build_ipa_ios6.yml`. | В Actions собирается `kx7-ios6.ipa`; приложение открывается на 3GS/iPod 4G. |
| 1 | Копия MtProtoKit в `ios-legacy/MtProtoKit` с правками из раздела 3, крипто на CommonCrypto + mbedTLS. | Подключение к DC2, создание auth key, `help.getConfig` в логе. |
| 2 | Генератор TL → ObjC (Python, в CI) из `swift_scheme.tl`, только нужные методы и типы, 64-битные ID. | Юнит-тест сериализации на образцах (сравнение байтов с основным клиентом). |
| 3 | Вход: `auth.sendCode`, `auth.signIn`, облачный пароль (SRP), сохранение ключа в Keychain. | Вход на устройстве реальным аккаунтом. |
| 4 | Хранилище SQLite (libsqlite3 из iOS 6): пользователи, чаты, диалоги, сообщения; `updates.getState`/`getDifference`, обработка `updates` по сокету. | Список чатов совпадает с телефоном, приходят новые сообщения. |
| 5 | UI: список чатов, экран чата (пузыри на фреймах, `UITableView`), отправка текста, контакты, профиль, настройки со строками «Создатель: @owhed» и «Создатель идеи @y0kx7». | Переписка на устройстве. |
| 6 | Медиа: фото (просмотр, отправка из `AssetsLibrary`), файлы, аватарки, статичные стикеры, голосовые. | Отправка и получение фото и голосовых. |
| 7 | Поиск музыки kx7 через @owhedsavebot (inline), проверка обновлений через mbedTLS. | Работают как в основном клиенте. |
| 8 | Релиз: `kx7-ios6.ipa` в GitHub Release, отдельная строка в заметках. | Файл в релизе, проверка обновлений ищет `kx7-ios6.ipa`. |

Этапы 0–1 — основа, после них станет видно, держит ли iOS 6 соединение и шифрование; дальше идём по одному этапу за PR.

## 8. Что сделано (декабрь 2026)

Клиент в `ios-legacy/` собирается целиком (armv7, iOS 6.0+, без Swift, `-Werror=unguarded-availability`):

- `MtProtoKit/` — MtProtoKit из основного приложения с заменами для iOS 6 (`KXLegacyCompat.h`: OSSpinLock вместо os_unfair_lock, NSURLConnection вместо NSURLSession) и криптографией на libtommath (`MtProtoKit/Crypto`).
- `Sources/TL` — схема TL (слой 236, `Resources/scheme.tl`) разбирается при запуске; объект = имя конструктора + поля.
- `Sources/Core` — сеть (`KXNetwork`: главный DC, миграции, файловые DC), облачный пароль SRP-2048 (`KXSRP`).
- `Sources/Data` — SQLite (`KXStore`), синхронизация по pts и getDifference, отправка и очередь (`KXAccount`), файлы, аватарки и кэш (`KXFiles`).
- `Sources/UI` — вход (телефон, код, пароль, регистрация), вкладки Контакты / Чаты / Настройки, переписка с ответами, фото, видео и файлами, профиль, просмотр фото. Настройки: «Создатель @owhed», «Создатель идеи @y0kx7».

Проверки: `tools/local_build.sh` (сборка и `check_macho.py`), `tools/run_host_tests.sh` (TL и SRP на Linux с GNUstep; SRP сверяется с сервером на Python, `tools/srp_check.py`). Ключи API CI берёт из секретов `TG_API_ID`/`TG_API_HASH` в `Resources/Config.plist`.

Нет: звонков, историй, анимированных стикеров (показываются эмодзи), голосовых (только как файл), секретных чатов, пушей.
