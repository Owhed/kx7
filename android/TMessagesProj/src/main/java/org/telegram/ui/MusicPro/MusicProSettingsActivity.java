package org.telegram.ui.MusicPro;

import static org.telegram.messenger.musicpro.MusicProText.t;

import android.content.Context;
import android.view.View;

import org.telegram.messenger.ApplicationLoader;
import org.telegram.messenger.NotificationCenter;
import org.telegram.messenger.R;
import org.telegram.messenger.SharedConfig;
import org.telegram.messenger.musicpro.KxKeepAlive;
import org.telegram.messenger.musicpro.ProMode;
import org.telegram.messenger.musicpro.SleepTimer;
import org.telegram.ui.ActionBar.AlertDialog;
import org.telegram.ui.Components.RecyclerListView;
import org.telegram.ui.Components.UItem;
import org.telegram.ui.Components.UniversalAdapter;
import org.telegram.ui.Components.UniversalFragment;
import org.telegram.ui.DebugSettingsActivity;
import org.telegram.ui.ThemeActivity;

import java.util.ArrayList;

/** "kx7 Settings": client-side Pro switches and the music tools. */
public class MusicProSettingsActivity extends UniversalFragment {

    private static final int ID_ENABLED = 1;
    private static final int ID_APP_ICONS = 2;
    private static final int ID_HIDE_UPSELL = 3;
    private static final int ID_MUSIC_TAB_FIRST = 4;
    private static final int ID_SEARCH_ARCHIVE = 5;
    private static final int ID_LOCAL_RESULTS = 6;
    private static final int ID_DEBUG_MENU = 7;
    private static final int ID_MUSIC_STATS = 8;
    private static final int ID_INTERNET_MUSIC = 9;
    private static final int ID_SLEEP_TIMER = 10;
    private static final int ID_PROFILE_DESIGN = 11;
    private static final int ID_CUSTOMIZE = 12;
    private static final int ID_KEEP_ALIVE = 13;
    private static final int ID_BATTERY = 14;
    private static final int ID_NOTIFY_PERMISSION = 15;
    private static final int ID_NOTIFY_CHECK = 16;
    private static final int ID_LANGUAGE = 17;
    private static final int ID_WHATS_NEW_OK = 18;
    private static final int ID_CONFIRM_CALLS = 19;
    private static final int ID_HIDE_PHONE = 20;
    private static final int ID_HIDE_TYPING = 21;

    private static final String WHATS_NEW_VERSION = "1.3";

    private static String whatsNew() {
        return t("• Ready-made looks and up to 6 of your own, «Surprise me», «Color of the day», «Black at night» and look codes to share your colors with friends (they work between Android and iPhone)\n"
                        + "• Music: a daily goal with a notification when it is reached, «Week in music» on Mondays and «Month in music» on the 1st, a streak reminder at 20:00, new record notifications, 20 achievements to share as pictures, a calendar of the last 5 weeks, half a year as a grid of days, when you listen and what kind of listener you are, this year by month, listening by day of the week, «New this week», records, recently played tracks, forgotten favorites, an artist's tracks on tap, a quiz with «Who performs it?» questions, colors for the shared pictures, this week against the last one, your top as text, removing a track played by accident, export as a table (CSV), «My year in music» a sleep timer «When this track ends» and a daily time limit for kx7\n"
                        + "• New profile decorations: 6 avatar frames, 9 profile backgrounds, 8 nameplates, 6 name gradients and the «Bubbles», «Music notes», «Fireflies», «Rain» and «Starry sky» effects\n"
                        + "• A font for your chat list title and a greeting by the time of day («Good morning, Name»); 6 new chat wallpapers\n"
                        + "• The kx7 Music widget for the home screen: today's listening, the goal and the streak, in 4 styles\n"
                        + "• The column: icon shape, hide muted chats, unread chats first, unread counts; «Hide stories»; the playing song in the bottom panel; tap your photo there for «Do not disturb», quiet hours at night or a custom status\n"
                        + "• «Ask before calling», against calls by accident; «Hide my number in Settings» for screenshots; «Don't show that I'm typing»",
                "• Готовые образы и до 6 своих, «Удиви меня», «Цвет дня», «Чёрный фон ночью» и коды образа, чтобы делиться цветами с друзьями (работают между Android и iPhone)\n"
                        + "• Музыка: цель на день с уведомлением, когда она взята, «Итоги недели» по понедельникам и «Итоги месяца» первого числа, напоминание о серии в 20:00, уведомления о новых рекордах, 20 достижений с картинками, чтобы делиться, календарь за 5 недель, полгода сеткой дней, когда вы слушаете и какой вы слушатель, год по месяцам, музыка по дням недели, «Новое за неделю», рекорды, недавно игравшие треки, забытые любимые, треки исполнителя по нажатию, викторина с вопросами «Кто исполняет?», цвета картинок, неделя к неделе, топ текстом, удаление случайно включённого трека, выгрузка таблицей (CSV), «Мой год в музыке» таймер сна «Когда закончится этот трек» и лимит времени в kx7 на день\n"
                        + "• Новые украшения профиля: 6 рамок аватарки, 9 фонов профиля, 8 плашек имени, 6 градиентов ника и эффекты «Пузыри», «Ноты», «Светлячки», «Дождь» и «Звёздное небо»\n"
                        + "• Шрифт для своего заголовка списка чатов и приветствие по времени суток («Доброе утро, Имя»); 6 новых обоев для чатов\n"
                        + "• Виджет kx7 Music на главный экран: сколько слушали сегодня, цель и дни подряд, в 4 стилях\n"
                        + "• Колонка: форма иконок, скрыть заглушённые, непрочитанные первыми, число непрочитанных; «Скрыть истории»; играющий трек в нижней панели; нажмите на своё фото там — статус «Не беспокоить», тихие часы ночью или свой статус\n"
                        + "• «Спрашивать перед звонком», чтобы не позвонить случайно; «Скрывать мой номер» для скриншотов; «Не показывать, что я печатаю»");
    }

    private static boolean whatsNewSeen() {
        return WHATS_NEW_VERSION.equals(ApplicationLoader.applicationContext.getSharedPreferences("musicpro", Context.MODE_PRIVATE).getString("kx_whats_new_seen", ""));
    }

    private static final int[] SLEEP_MINUTES = {15, 30, 45, 60, 90, 120};

    @Override
    protected boolean useSimpleActionBar() {
        return true;
    }

    @Override
    public View createView(Context context) {
        setHasOwnBackground(true);
        fragmentView = super.createView(context);
        listView.setSections();
        listView.setSectionsDrawBackground(true);
        return fragmentView;
    }

    @Override
    public void onResume() {
        super.onResume();
        if (listView != null) {
            listView.adapter.update(false);
        }
    }

    @Override
    protected RecyclerListView getListViewForSimpleGlass() {
        return listView;
    }

    @Override
    public boolean isSupportEdgeToEdge() {
        return true;
    }

    @Override
    protected CharSequence getTitle() {
        return t("kx7 Settings", "Настройки kx7");
    }

    @Override
    protected void fillItems(ArrayList<UItem> items, UniversalAdapter adapter) {
        final boolean enabled = ProMode.isEnabled();

        if (!whatsNewSeen()) {
            items.add(UItem.asHeader(t("New in kx7 ", "Новое в kx7 ") + WHATS_NEW_VERSION));
            items.add(UItem.asButton(ID_WHATS_NEW_OK, R.drawable.msg_check_s, t("Got it", "Понятно")));
            items.add(UItem.asShadow(whatsNew()));
        }

        items.add(UItem.asButton(ID_CUSTOMIZE, R.drawable.msg_palette, t("Customization", "Кастомизация")));
        items.add(UItem.asButton(ID_LANGUAGE, R.drawable.msg2_language, t("kx7 language", "Язык kx7"),
                org.telegram.messenger.musicpro.MusicProText.languageName(org.telegram.messenger.musicpro.MusicProText.languageChoice())));
        items.add(UItem.asShadow(t("The language of kx7's own screens and settings. Telegram's texts follow Telegram's language.",
                "Язык экранов и настроек kx7. Тексты Telegram идут по языку Telegram.")));

        items.add(UItem.asHeader(t("Notifications", "Уведомления")));
        items.add(UItem.asCheck(ID_KEEP_ALIVE, t("Receive messages in the background", "Получать сообщения в фоне")).setChecked(KxKeepAlive.isEnabled()));
        if (getContext() != null) {
            final boolean battery = KxKeepAlive.isIgnoringBatteryOptimizations(getContext());
            items.add(UItem.asButton(ID_BATTERY, R.drawable.msg2_battery, t("Battery: no restrictions", "Батарея: без ограничений"),
                    battery ? t("Allowed", "Разрешено") : t("Restricted — tap", "Ограничено — нажмите")));
            final boolean canPost = KxKeepAlive.canPostNotifications(getContext());
            items.add(UItem.asButton(ID_NOTIFY_PERMISSION, R.drawable.msg_notifications, t("Notification permission", "Разрешение на уведомления"),
                    canPost ? t("Allowed", "Разрешено") : t("Off — tap", "Выключено — нажмите")));
        }
        items.add(UItem.asButton(ID_NOTIFY_CHECK, R.drawable.msg_retry, t("Check notifications", "Проверить уведомления")));
        items.add(UItem.asShadow(KxKeepAlive.hasGooglePush()
                ? t("Google push works on this phone, so background work is optional.",
                    "На этом телефоне работает Google push, поэтому фоновая работа не обязательна.")
                : t("Google push does not work for kx7 (it only serves the official app), so kx7 keeps its own connection in the background. Allow battery use without restrictions, or Android will stop it and messages will arrive only when you open the app. The silent \"kx7 is receiving messages\" notification can be hidden by tapping it.",
                    "Google push для kx7 не работает (он обслуживает только официальное приложение), поэтому kx7 держит своё соединение в фоне. Разрешите работу батареи без ограничений, иначе Android его остановит и сообщения будут приходить только при открытии приложения. Тихое уведомление «kx7 получает сообщения» можно скрыть, нажав на него.")));

        items.add(UItem.asHeader(t("Music", "Музыка")));
        items.add(UItem.asButton(ID_MUSIC_STATS, R.drawable.msg_stats, t("Music stats", "Музыкальная статистика")));
        items.add(UItem.asButton(ID_INTERNET_MUSIC, R.drawable.msg_search, t("Music from the internet", "Музыка из интернета")));
        final int left = SleepTimer.minutesLeft();
        items.add(UItem.asButton(ID_SLEEP_TIMER, R.drawable.msg_mute, t("Sleep timer", "Таймер сна"),
                SleepTimer.isEndOfTrack() ? t("End of the track", "До конца трека") : left > 0 ? left + t(" min left", " мин осталось") : t("Off", "Выкл.")));
        items.add(UItem.asCheck(ID_MUSIC_TAB_FIRST, t("Music tab first in search", "Вкладка «Музыка» первой в поиске")).setChecked(ProMode.musicTabFirst()));
        items.add(UItem.asCheck(ID_SEARCH_ARCHIVE, t("Search music in archived chats too", "Искать музыку и в архиве")).setChecked(ProMode.musicSearchIncludesArchive()));
        items.add(UItem.asCheck(ID_LOCAL_RESULTS, t("Show tracks from the device cache", "Показывать треки из кэша на телефоне")).setChecked(ProMode.musicLocalResults()));
        items.add(UItem.asShadow(t(
                "The sleep timer pauses any music at the set time. Chat music search looks through all chats and channels at once; music from the internet searches open libraries.",
                "Таймер сна ставит любую музыку на паузу в заданное время. Поиск музыки в чатах идёт сразу по всем чатам и каналам, «Музыка из интернета» ищет в открытых библиотеках.")));

        items.add(UItem.asHeader("Pro"));
        items.add(UItem.asCheck(ID_ENABLED, t("Pro mode", "Pro-режим")).setChecked(enabled));
        items.add(UItem.asButton(ID_APP_ICONS, R.drawable.msg_premium_icons, t("App icon", "Иконка приложения")));
        if (enabled) {
            items.add(UItem.asCheck(ID_HIDE_UPSELL, t("Hide Premium ads in Settings", "Скрыть рекламу Premium в настройках")).setChecked(ProMode.hidePremiumUpsell()));
        }
        items.add(UItem.asShadow(t(
                "Unlocks what the app decides on this phone: all app icons, a 4th account slot and the hidden menu (one tap on the version number). Premium features that Telegram's servers check are not affected.",
                "Открывает то, что приложение решает само на телефоне: все иконки, 4-й слот для аккаунта и скрытое меню (одно нажатие на номер версии). Функции Premium, которые проверяют серверы Telegram, это не включает.")));

        items.add(UItem.asHeader(t("Interface", "Интерфейс")));
        items.add(UItem.asCheck(ID_PROFILE_DESIGN, t("New profile design", "Новый дизайн профиля")).setChecked(SharedConfig.profileNewDesign));
        items.add(UItem.asCheck(ID_CONFIRM_CALLS, t("Ask before calling", "Спрашивать перед звонком")).setChecked(org.telegram.messenger.musicpro.KxDiscord.confirmCalls()));
        items.add(UItem.asCheck(ID_HIDE_PHONE, t("Hide my number in Settings", "Скрывать мой номер в настройках")).setChecked(org.telegram.messenger.musicpro.KxDiscord.hidePhone()));
        items.add(UItem.asCheck(ID_HIDE_TYPING, t("Don't show that I'm typing", "Не показывать, что я печатаю")).setChecked(org.telegram.messenger.musicpro.KxDiscord.hideTyping()));
        items.add(UItem.asButton(ID_DEBUG_MENU, R.drawable.msg_settings_old, t("Hidden settings", "Скрытые настройки")));
        items.add(UItem.asShadow(t(
                "Hidden settings include Telegram's experimental switches. Change them only if you know what they do.",
                "В скрытых настройках экспериментальные переключатели Telegram. Меняйте их, только если понимаете, что они делают.")));
    }

    private void showSleepTimerPicker() {
        final CharSequence[] labels = new CharSequence[SLEEP_MINUTES.length + 2];
        for (int i = 0; i < SLEEP_MINUTES.length; i++) {
            labels[i] = SLEEP_MINUTES[i] + t(" min", " мин");
        }
        labels[SLEEP_MINUTES.length] = t("When this track ends", "Когда закончится этот трек");
        labels[SLEEP_MINUTES.length + 1] = t("Turn off", "Выключить");
        final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
        builder.setTitle(t("Pause music in…", "Поставить музыку на паузу через…"));
        builder.setItems(labels, (dialog, which) -> {
            if (which < SLEEP_MINUTES.length) {
                SleepTimer.start(SLEEP_MINUTES[which]);
            } else if (which == SLEEP_MINUTES.length) {
                if (!SleepTimer.startEndOfTrack()) {
                    org.telegram.ui.Components.BulletinFactory.of(this).createSimpleBulletin(R.raw.info, t("Nothing is playing in Telegram's player.", "В плеере Telegram сейчас ничего не играет.")).show();
                }
            } else {
                SleepTimer.cancel();
            }
            listView.adapter.update(true);
        });
        showDialog(builder.create());
    }

    @Override
    protected void onClick(UItem item, View view, int position, float x, float y) {
        switch (item.id) {
            case ID_HIDE_PHONE:
                org.telegram.messenger.musicpro.KxDiscord.setHidePhone(!org.telegram.messenger.musicpro.KxDiscord.hidePhone());
                listView.adapter.update(true);
                return;
            case ID_HIDE_TYPING:
                org.telegram.messenger.musicpro.KxDiscord.setHideTyping(!org.telegram.messenger.musicpro.KxDiscord.hideTyping());
                listView.adapter.update(true);
                return;
            case ID_CONFIRM_CALLS:
                org.telegram.messenger.musicpro.KxDiscord.setConfirmCalls(!org.telegram.messenger.musicpro.KxDiscord.confirmCalls());
                listView.adapter.update(true);
                return;
            case ID_WHATS_NEW_OK:
                ApplicationLoader.applicationContext.getSharedPreferences("musicpro", Context.MODE_PRIVATE).edit().putString("kx_whats_new_seen", WHATS_NEW_VERSION).apply();
                listView.adapter.update(true);
                return;
            case ID_LANGUAGE: {
                final CharSequence[] names = new CharSequence[3];
                for (int i = 0; i < 3; i++) {
                    names[i] = org.telegram.messenger.musicpro.MusicProText.languageName(i);
                }
                final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
                builder.setTitle(t("kx7 language", "Язык kx7"));
                builder.setItems(names, (d, which) -> {
                    org.telegram.messenger.musicpro.MusicProText.setLanguageChoice(which);
                    listView.adapter.update(true);
                });
                showDialog(builder.create());
                return;
            }
            case ID_ENABLED:
                ProMode.setEnabled(!ProMode.isEnabled());
                NotificationCenter.getGlobalInstance().postNotificationName(NotificationCenter.premiumStatusChangedGlobal);
                break;
            case ID_HIDE_UPSELL:
                ProMode.setHidePremiumUpsell(!ProMode.hidePremiumUpsell());
                break;
            case ID_MUSIC_TAB_FIRST:
                ProMode.setMusicTabFirst(!ProMode.musicTabFirst());
                break;
            case ID_SEARCH_ARCHIVE:
                ProMode.setMusicSearchIncludesArchive(!ProMode.musicSearchIncludesArchive());
                break;
            case ID_LOCAL_RESULTS:
                ProMode.setMusicLocalResults(!ProMode.musicLocalResults());
                break;
            case ID_PROFILE_DESIGN:
                SharedConfig.toggleProfileNewDesign();
                break;
            case ID_KEEP_ALIVE:
                KxKeepAlive.setEnabled(!KxKeepAlive.isEnabled());
                break;
            case ID_BATTERY:
                if (getParentActivity() != null) {
                    KxKeepAlive.requestIgnoreBatteryOptimizations(getParentActivity());
                }
                return;
            case ID_NOTIFY_PERMISSION:
                if (getParentActivity() != null) {
                    if (android.os.Build.VERSION.SDK_INT >= 33 && !KxKeepAlive.canPostNotifications(getParentActivity())
                            && getParentActivity().shouldShowRequestPermissionRationale(android.Manifest.permission.POST_NOTIFICATIONS)) {
                        getParentActivity().requestPermissions(new String[]{android.Manifest.permission.POST_NOTIFICATIONS}, 77032);
                    } else {
                        KxKeepAlive.openAppNotificationSettings(getParentActivity());
                    }
                }
                return;
            case ID_NOTIFY_CHECK:
                if (getParentActivity() != null) {
                    KxKeepAlive.postTestNotification(getParentActivity());
                    final AlertDialog.Builder check = new AlertDialog.Builder(getParentActivity(), getResourceProvider());
                    check.setTitle(t("Notification check", "Проверка уведомлений"));
                    check.setMessage(KxKeepAlive.diagnostics(getParentActivity(), currentAccount)
                            + "\n\n" + t("A test notification has just been sent.", "Только что отправлено тестовое уведомление."));
                    check.setPositiveButton(t("OK", "Понятно"), null);
                    showDialog(check.create());
                }
                return;
            case ID_CUSTOMIZE:
                presentFragment(new KxCustomizeActivity());
                return;
            case ID_SLEEP_TIMER:
                showSleepTimerPicker();
                return;
            case ID_APP_ICONS:
                presentFragment(new ThemeActivity(ThemeActivity.THEME_TYPE_BASIC));
                return;
            case ID_DEBUG_MENU:
                presentFragment(new DebugSettingsActivity());
                return;
            case ID_MUSIC_STATS:
                presentFragment(new MusicStatsActivity());
                return;
            case ID_INTERNET_MUSIC:
                presentFragment(new InternetMusicActivity());
                return;
            default:
                return;
        }
        listView.adapter.update(true);
    }

    @Override
    protected boolean onLongClick(UItem item, View view, int position, float x, float y) {
        return false;
    }
}
