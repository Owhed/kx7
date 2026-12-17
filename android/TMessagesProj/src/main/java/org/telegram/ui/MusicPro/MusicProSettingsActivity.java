package org.telegram.ui.MusicPro;

import static org.telegram.messenger.musicpro.MusicProText.t;

import android.content.Context;
import android.view.View;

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
        return "kx7 Settings";
    }

    @Override
    protected void fillItems(ArrayList<UItem> items, UniversalAdapter adapter) {
        final boolean enabled = ProMode.isEnabled();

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
                left > 0 ? left + t(" min left", " мин осталось") : t("Off", "Выкл.")));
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
        items.add(UItem.asButton(ID_DEBUG_MENU, R.drawable.msg_settings_old, t("Hidden settings", "Скрытые настройки")));
        items.add(UItem.asShadow(t(
                "Hidden settings include Telegram's experimental switches. Change them only if you know what they do.",
                "В скрытых настройках экспериментальные переключатели Telegram. Меняйте их, только если понимаете, что они делают.")));
    }

    private void showSleepTimerPicker() {
        final CharSequence[] labels = new CharSequence[SLEEP_MINUTES.length + 1];
        for (int i = 0; i < SLEEP_MINUTES.length; i++) {
            labels[i] = SLEEP_MINUTES[i] + t(" min", " мин");
        }
        labels[SLEEP_MINUTES.length] = t("Turn off", "Выключить");
        final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
        builder.setTitle(t("Pause music in…", "Поставить музыку на паузу через…"));
        builder.setItems(labels, (dialog, which) -> {
            if (which < SLEEP_MINUTES.length) {
                SleepTimer.start(SLEEP_MINUTES[which]);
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
