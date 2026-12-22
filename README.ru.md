# kx7

[English](https://github.com/Owhed/kx7/blob/main/README.md) · **Русский**

**Telegram в стиле Discord для Android и iPhone.** Бесплатные украшения профиля, статистика музыки с целями и
достижениями, 20 цветовых образов. Открытый код, без рекламы, без своего сервера.

[![release](https://img.shields.io/github/v/release/Owhed/kx7?label=release&color=5865F2)](https://github.com/Owhed/kx7/releases/latest)
[![downloads](https://img.shields.io/github/downloads/Owhed/kx7/total?label=downloads&color=3BA55D)](https://github.com/Owhed/kx7/releases)
[![stars](https://img.shields.io/github/stars/Owhed/kx7?label=stars&color=FAA61A)](https://github.com/Owhed/kx7/stargazers)

**[Скачать для Android или iPhone](https://github.com/Owhed/kx7/releases/latest)** ·
[Что нового](https://github.com/Owhed/kx7/releases) ·
[Сообщить об ошибке или предложить идею](https://github.com/Owhed/kx7/issues/new/choose)

| Чаты и колонка групп | Украшения профиля | Статистика музыки | Кастомизация |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/chats.png" width="200" alt="Чаты и колонка групп"> | <img src="docs/screenshots/profile.png" width="200" alt="Украшения профиля"> | <img src="docs/screenshots/stats.png" width="200" alt="Статистика музыки"> | <img src="docs/screenshots/discord-style.png" width="200" alt="Кастомизация"> |

## Скачать

Последняя версия — на странице **[Releases](https://github.com/Owhed/kx7/releases/latest)**:

| Файл | Устройство | Как установить |
|---|---|---|
| `kx7.apk` | Android | Скачайте на телефоне и откройте; если спросит — разрешите установку из этого источника. |
| `kx7.ipa` | iPhone | Установите через [Sideloadly](https://sideloadly.io) или [AltStore](https://altstore.io) со своим Apple ID. С бесплатным Apple ID приложение работает 7 дней, потом его нужно установить снова. |

## Что добавляет kx7

### Вид Discord
- Сообщения списком с аватарками и именами вместо пузырей, тёмная тема.
- Колонка групп и каналов сбоку (Android) и ряд людей, с которыми вы общаетесь, кто в сети — первыми.
- «Не беспокоить», тихие часы и свой статус (Android).

### Свой стиль
- 20 готовых образов, любой цвет акцента, чёрный фон или фон с оттенком, до 6 своих сохранённых образов.
- Код образа: отправьте свои цвета другу, код работает и на Android, и на iPhone.
- **Украшения профиля, которые видят все пользователи kx7**, без Premium: рамки аватарки, баннеры (готовые или своё
  фото), анимированные эффекты, плашки имени, цвет профиля и градиентный ник.

### Музыка
- Статистика того, что вы слушаете: топ исполнителей и треков, серии, рекорды, календарь и «Мой год в музыке».
- Цель на день, 20 достижений и викторина о вашей музыке.
- Поиск музыки через Telegram-бота @owhedsavebot; если бот не дал треков, kx7 ищет в открытых библиотеках (Audius, ccMixter, Internet Archive, отрывки Apple Music).
- Таймер сна.
- Виджет на главный экран в 4 стилях (Android).

### Приватность и удобство
- Скрыть номер в настройках для скриншотов, спрашивать перед звонком, не показывать, что вы печатаете, скрыть истории.
- «Когда заходил(а)»: когда собеседник был в сети и прочитал ваши сообщения.
- Уведомления без сервисов Google (Android).
- Уведомления на iPhone без открытия приложения: сразу, пока в kx7 играет музыка, а в остальное время — когда iOS разрешает kx7 проверить сообщения в фоне (от раза в 15 минут до нескольких раз в день; включите «Настройки → Основные → Обновление контента» и не смахивайте kx7 в переключателе приложений).
- Экраны kx7 на английском и русском.

## Это безопасно?

Здесь лежит весь код обоих приложений, его может прочитать любой. kx7 связывается только с серверами Telegram (и с
музыкальными библиотеками выше, когда вы ищете музыку, и с открытым API GitHub, чтобы узнать, вышла ли новая версия
kx7); своего сервера у kx7 нет. Косметика профиля хранится в
описании вашего же профиля Telegram невидимыми символами. Приложение для iPhone собирает GitHub из этого кода (вкладка
**Actions**, журнал сборки открыт); приложение для Android автор собирает из этого же кода.

## Для разработчиков

Как собираются приложения: [BUILDING.ru.md](https://github.com/Owhed/kx7/blob/main/BUILDING.ru.md).

Идеи, сообщения об ошибках и pull request'ы — в [Issues](https://github.com/Owhed/kx7/issues). Если kx7 вам нравится,
поставьте звезду: так его легче найти другим.

## Авторы

- [Owhed](https://github.com/Owhed) ([@owhed](https://t.me/owhed) в Telegram): создатель kx7.
- [y0kx7](https://github.com/y0kx7) ([@y0kx7](https://t.me/y0kx7) в Telegram): создатель идеи kx7.

## Лицензия

kx7 — неофициальный клиент на открытом коде Telegram
([Telegram for Android](https://github.com/DrKLO/Telegram),
[Telegram-iOS](https://github.com/TelegramMessenger/Telegram-iOS)) и, как Telegram, распространяется под лицензией
[GNU GPL](https://github.com/Owhed/kx7/blob/main/LICENSE). kx7 не связан с Telegram и Discord.
