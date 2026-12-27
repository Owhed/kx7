package org.telegram.ui.MusicPro;

import static org.telegram.messenger.AndroidUtilities.dp;
import static org.telegram.messenger.musicpro.MusicProText.t;

import android.content.Context;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.text.InputFilter;
import android.text.InputType;
import android.view.View;
import android.widget.FrameLayout;

import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.NotificationCenter;
import org.telegram.messenger.MessagesController;
import org.telegram.messenger.R;
import org.telegram.messenger.SharedConfig;
import org.telegram.messenger.musicpro.KxDecor;
import org.telegram.messenger.musicpro.KxDiscord;
import org.telegram.messenger.musicpro.KxPublicStyle;
import org.telegram.messenger.musicpro.KxStyle;
import org.telegram.messenger.musicpro.KxTheme;
import org.telegram.ui.ActionBar.AlertDialog;
import org.telegram.ui.ActionBar.Theme;
import org.telegram.ui.Components.BulletinFactory;
import org.telegram.ui.Components.EditTextBoldCursor;
import org.telegram.ui.Components.LayoutHelper;
import org.telegram.ui.Components.RecyclerListView;
import org.telegram.ui.Components.UItem;
import org.telegram.ui.Components.UniversalAdapter;
import org.telegram.ui.Components.UniversalFragment;
import org.telegram.ui.ThemeActivity;
import org.telegram.ui.ThemePreviewActivity;
import org.telegram.ui.WallpapersListActivity;

import java.io.File;
import java.util.ArrayList;

/**
 * "Customization", in the spirit of Discord Nitro: the chat list title (logo or your own text with a gradient,
 * like Nitro's display name styles), gradient chat wallpapers (like Nitro app themes), message corners and the app
 * icon. All of it is local to this phone.
 */
public class KxCustomizeActivity extends UniversalFragment {

    private static final int ID_TITLE_MODE = 1;
    private static final int ID_TITLE_TEXT = 2;
    private static final int ID_TITLE_GRADIENT = 3;
    private static final int ID_BUBBLES = 4;
    private static final int ID_APP_ICON = 5;
    private static final int ID_MORE_APPEARANCE = 6;
    private static final int ID_PUBLIC_SHARE = 7;
    private static final int ID_PUBLIC_GRADIENT = 8;
    private static final int ID_DISCORD_THEME = 9;
    private static final int ID_DISCORD_FLAT = 10;
    private static final int ID_DISCORD_LAYOUT = 11;
    private static final int ID_PROFILE_COLOR = 12;
    private static final int ID_FRAME = 13;
    private static final int ID_BANNER = 14;
    private static final int ID_EFFECT = 15;
    private static final int ID_NAMEPLATE = 16;
    private static final int ID_UI_ACCENT = 17;
    private static final int ID_UI_BACKGROUND = 18;
    private static final int ID_UI_SAVED = 19;
    private static final int ID_UI_MUSIC = 20;
    private static final int ID_LAYOUT_RAIL_RIGHT = 21;
    private static final int ID_LAYOUT_FRIENDS = 22;
    private static final int ID_LAYOUT_PANEL = 23;
    private static final int ID_PROFILE_ORDER = 24;
    private static final int ID_LOOK_SURPRISE = 25;
    private static final int ID_LOOK_SHARE = 26;
    private static final int ID_LOOK_PASTE = 27;
    private static final int ID_RAIL_SHAPE = 28;
    private static final int ID_RAIL_HIDE_MUTED = 29;
    private static final int ID_RAIL_UNREAD_FIRST = 30;
    private static final int ID_HIDE_STORIES = 31;
    private static final int ID_TITLE_FONT = 32;
    private static final int ID_DAILY_COLOR = 33;
    private static final int ID_NIGHT_BLACK = 34;
    private static final int ID_RAIL_COUNTS = 35;
    private static final int ID_MY_LOOK_SAVE = 36;
    private static final int ID_PANEL_TRACK = 37;
    private static final int ID_TITLE_GREETING_NOW = 38;
    private static final int ID_BACKUP_EXPORT = 39;
    private static final int ID_BACKUP_IMPORT = 40;
    private static final int ID_RAIL_SIZE = 41;
    private static final int ID_AVATAR_SHAPE = 42;
    private static final int ID_MESSAGE_SECONDS = 43;
    private static final int ID_MY_LOOK_BASE = 300;
    private static final int ID_WALLPAPER_BASE = 100;
    private static final int ID_LOOK_BASE = 200;

    private boolean publicBusy;

    private static final int[] BUBBLE_RADII = {0, 6, 11, 17};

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
        return t("Customization", "Кастомизация");
    }

    private static String titleModeName(int mode) {
        switch (mode) {
            case KxStyle.TITLE_TEXT:
                return t("Your text", "Свой текст");
            case KxStyle.TITLE_LOGO_TELEGRAM:
                return t("Telegram logo", "Логотип Telegram");
            case KxStyle.TITLE_GREETING:
                return t("Greeting by the time of day", "Приветствие по времени суток");
            default:
                return t("kx7 logo", "Логотип kx7");
        }
    }

    private static String bubbleName(int radius) {
        if (radius <= 0) {
            return t("Square", "Острые");
        } else if (radius <= 6) {
            return t("Slightly rounded", "Слегка скруглённые");
        } else if (radius <= 11) {
            return t("Rounded", "Скруглённые");
        }
        return t("Round (default)", "Круглые (обычные)");
    }

    /** A round color sample. The list paints every icon grey with a color filter, a sample keeps its own colors. */
    private static final class Swatch extends GradientDrawable {
        Swatch(int[] colors) {
            super(GradientDrawable.Orientation.TL_BR, colors);
        }

        @Override
        public void setColorFilter(android.graphics.ColorFilter colorFilter) {
        }
    }

    private static Drawable swatch(int[] colors) {
        final GradientDrawable d = new Swatch(colors);
        d.setShape(GradientDrawable.OVAL);
        d.setSize(dp(24), dp(24));
        return d;
    }

    @Override
    protected void fillItems(ArrayList<UItem> items, UniversalAdapter adapter) {
        final int mode = KxStyle.titleMode();

        items.add(UItem.asHeader(t("Discord style", "Стиль Discord")));
        items.add(UItem.asCheck(ID_DISCORD_LAYOUT, t("Channels and groups in a column", "Каналы и группы в колонке слева")).setChecked(KxDiscord.isLayoutEnabled()));
        items.add(UItem.asCheck(ID_DISCORD_FLAT, t("Messages without bubbles", "Сообщения без пузырей")).setChecked(SharedConfig.compactMode));
        items.add(UItem.asButton(ID_DISCORD_THEME, R.drawable.msg_theme, t("Discord theme again", "Снова поставить тему Discord")));
        items.add(UItem.asShadow(t(
                "On by default: the dark Discord theme, messages as a list with names instead of bubbles, and the home screen like Discord's: groups and channels as round icons on the left, personal chats on the right. The column change shows after the app restarts. Another theme: Themes, font size, night mode below.",
                "Включено по умолчанию: тёмная тема Discord, сообщения списком с именами вместо пузырей и главный экран как в Discord — группы и каналы круглыми иконками слева, личные чаты справа. Колонка меняется после перезапуска приложения. Другая тема: «Темы, размер шрифта, ночной режим» ниже.")));

        items.add(UItem.asHeader(t("Layout", "Расположение")));
        items.add(UItem.asCheck(ID_LAYOUT_RAIL_RIGHT, t("Column on the right", "Колонка справа")).setChecked(KxDiscord.railRight()));
        items.add(UItem.asButton(ID_RAIL_SHAPE, R.drawable.msg_groups, t("Icons in the column", "Иконки в колонке"), KxDiscord.railShapeName(KxDiscord.railShape())));
        items.add(UItem.asButton(ID_RAIL_SIZE, R.drawable.msg_groups, t("Icon size in the column", "Размер иконок в колонке"), KxDiscord.railSizeName(KxDiscord.railSize())));
        items.add(UItem.asCheck(ID_RAIL_HIDE_MUTED, t("Hide muted chats from the column", "Скрывать заглушённые из колонки")).setChecked(KxDiscord.railHideMuted()));
        items.add(UItem.asCheck(ID_RAIL_UNREAD_FIRST, t("Unread chats first in the column", "Непрочитанные первыми в колонке")).setChecked(KxDiscord.railUnreadFirst()));
        items.add(UItem.asCheck(ID_RAIL_COUNTS, t("Unread counts in the column", "Число непрочитанных в колонке")).setChecked(KxDiscord.railCounts()));
        items.add(UItem.asCheck(ID_PANEL_TRACK, t("Playing track in the bottom panel", "Играющий трек в нижней панели")).setChecked(KxDiscord.panelTrack()));
        items.add(UItem.asCheck(ID_LAYOUT_FRIENDS, t("People row at the top", "Ряд собеседников сверху")).setChecked(KxDiscord.friendsRow()));
        items.add(UItem.asCheck(ID_HIDE_STORIES, t("Hide stories", "Скрыть истории")).setChecked(KxDiscord.hideStories()));
        items.add(UItem.asCheck(ID_LAYOUT_PANEL, t("Your panel at the bottom", "Ваша панель снизу")).setChecked(KxDiscord.userPanel()));
        items.add(UItem.asButton(ID_PROFILE_ORDER, R.drawable.msg_contacts, t("Profile rows", "Строки в профиле"), KxDiscord.profileOrderName(KxDiscord.profileOrderSetting())));
        items.add(UItem.asShadow(t("The column, the row and the panel change after the app restarts.", "Колонка, ряд и панель меняются после перезапуска приложения.")));

        items.add(UItem.asHeader(t("Ready-made looks", "Готовые образы")));
        for (int i = 0; i < KxTheme.LOOK_NAMES.length; i++) {
            final int color = KxTheme.LOOK_ACCENTS[i] == 0 ? 0xFF5865F2 : KxTheme.LOOK_ACCENTS[i];
            final UItem look = UItem.asButton(ID_LOOK_BASE + i, swatch(new int[]{color, color}), t(KxTheme.LOOK_NAMES[i][0], KxTheme.LOOK_NAMES[i][1]));
            look.textValue = backgroundName(KxTheme.LOOK_BACKGROUNDS[i]);
            items.add(look);
        }
        final java.util.ArrayList<String> myLooks = KxTheme.myLooks();
        for (int i = 0; i < myLooks.size(); i++) {
            final int color = KxTheme.lookCodeColor(myLooks.get(i));
            final UItem mine = UItem.asButton(ID_MY_LOOK_BASE + i, swatch(new int[]{color, color}), t("My look ", "Мой образ ") + (i + 1));
            mine.textValue = myLooks.get(i);
            items.add(mine);
        }
        items.add(UItem.asButton(ID_MY_LOOK_SAVE, R.drawable.msg_saved, t("Save my current look", "Сохранить текущий образ")));
        items.add(UItem.asButton(ID_LOOK_SURPRISE, R.drawable.msg_colors, t("Surprise me", "Удиви меня")));
        items.add(UItem.asCheck(ID_DAILY_COLOR, t("Color of the day", "Цвет дня")).setChecked(KxTheme.dailyColor()));
        items.add(UItem.asCheck(ID_NIGHT_BLACK, t("Black at night (22:00–7:00)", "Чёрный фон ночью (22:00–7:00)")).setChecked(KxTheme.nightBlack()));
        items.add(UItem.asButton(ID_LOOK_SHARE, R.drawable.msg_share, t("Share my look", "Поделиться образом"), KxTheme.lookCode()));
        items.add(UItem.asButton(ID_LOOK_PASTE, R.drawable.msg_copy, t("Apply a look code", "Применить код образа")));
        items.add(UItem.asShadow(t(
                "A look sets the accent and the background at once. Save up to 6 of your own looks to switch between them. «Color of the day» picks a new accent every day. Share your look as a code: kx7 on Android and on iPhone can apply it.",
                "Образ ставит акцент и фон сразу. Сохраните до 6 своих образов, чтобы переключаться между ними. «Цвет дня» каждый день ставит новый акцент. Поделитесь своим образом кодом: его примет kx7 и на Android, и на iPhone.")));

        items.add(UItem.asHeader(t("Interface color", "Цвет интерфейса")));
        items.add(UItem.asButton(ID_UI_ACCENT, R.drawable.msg_colors, t("Accent", "Акцент"), accentName()));
        items.add(UItem.asButton(ID_UI_BACKGROUND, R.drawable.msg_background, t("Background", "Фон"), backgroundName(KxTheme.background())));
        items.add(UItem.asButton(ID_UI_SAVED, R.drawable.msg_saved, t("Saved Messages icon", "Иконка «Избранного»"), savedName(KxTheme.savedIcon())));
        items.add(UItem.asCheck(ID_UI_MUSIC, t("Gradients move with the music", "Градиенты двигаются под музыку")).setChecked(KxTheme.musicReactive()));
        items.add(UItem.asShadow(t(
                "The accent colors buttons, links, switches and icons. \"As my profile\" takes your profile color. With \"move with the music\" the gradient title and names run faster when the song gets louder.",
                "Акцент красит кнопки, ссылки, переключатели и иконки. «Как профиль» берёт цвет вашего профиля. С «Градиенты двигаются под музыку» градиентный заголовок и ники бегут быстрее, когда песня громче.")));

        items.add(UItem.asHeader(t("Chat list title", "Заголовок списка чатов")));
        items.add(UItem.asButton(ID_TITLE_MODE, R.drawable.msg_edit, t("Show", "Показывать"), titleModeName(mode)));
        if (mode == KxStyle.TITLE_TEXT || mode == KxStyle.TITLE_GREETING) {
            if (mode == KxStyle.TITLE_TEXT) {
                items.add(UItem.asButton(ID_TITLE_TEXT, R.drawable.msg_text_outlined, t("Text", "Текст"), KxStyle.titleText()));
            } else {
                items.add(UItem.asButton(ID_TITLE_GREETING_NOW, R.drawable.msg_text_outlined, t("Now", "Сейчас"), KxStyle.greeting()));
            }
            items.add(UItem.asButton(ID_TITLE_GRADIENT, R.drawable.msg_colors, t("Text style", "Стиль текста"), KxStyle.gradientName(KxStyle.titleGradient())));
            items.add(UItem.asButton(ID_TITLE_FONT, R.drawable.msg_text_outlined, t("Font", "Шрифт"), KxStyle.fontName(KxStyle.titleFont())));
        }
        items.add(UItem.asShadow(t(
                "Like Nitro display name styles: put your own text with a gradient at the top of the chat list. Only you see it.",
                "Как стили ника в Nitro: свой текст с градиентом вверху списка чатов. Видите только вы.")));

        items.add(UItem.asHeader(t("Profile color", "Цвет профиля")));
        final int profileColor = KxPublicStyle.ownColor();
        final MessagesController.PeerColor chosen = profileColor >= 0 && getMessagesController().peerColors != null ? getMessagesController().peerColors.getColor(profileColor) : null;
        final Drawable colorIcon = chosen != null
                ? swatch(new int[]{0xFF000000 | chosen.getColor(0, null), 0xFF000000 | (chosen.getColor(1, null) != 0 ? chosen.getColor(1, null) : chosen.getColor(0, null))})
                : getContext().getResources().getDrawable(R.drawable.msg_colors);
        final UItem colorItem = UItem.asButton(ID_PROFILE_COLOR, colorIcon, t("Name and profile color", "Цвет имени и профиля"));
        colorItem.textValue = profileColor < 0 ? t("Telegram's", "Как в Telegram") : t("Color ", "Цвет ") + (profileColor + 1);
        items.add(colorItem);
        items.add(UItem.asShadow(getUserConfig().isPremium()
                ? t("Any color from Telegram's palette. You have Premium, so it is also set as your real color that every Telegram app shows.",
                    "Любой цвет из палитры Telegram. У вас есть Premium, поэтому он ставится и как настоящий цвет, который видят во всех приложениях Telegram.")
                : t("Any color from Telegram's palette, without Premium: you and everybody with kx7 see it on your name and profile (it is saved in your bio as invisible characters). Other apps keep showing Telegram's color.",
                    "Любой цвет из палитры Telegram, без Premium: его видите вы и все, у кого kx7, — на вашем имени и в профиле (он хранится в описании профиля невидимыми символами). Другие приложения показывают обычный цвет Telegram.")));

        items.add(UItem.asHeader(t("Profile decorations", "Оформление профиля")));
        final UItem frameItem = UItem.asButton(ID_FRAME, decorIcon(KxDecor.FRAMES[Math.max(1, KxPublicStyle.ownFrame())]), t("Avatar decoration", "Украшение аватарки"));
        frameItem.textValue = KxDecor.frameName(KxPublicStyle.ownFrame());
        items.add(frameItem);
        final int ownBanner = KxPublicStyle.ownBanner();
        final UItem bannerItem = UItem.asButton(ID_BANNER, ownBanner > 0 && ownBanner < KxDecor.BANNERS.length ? swatch(new int[]{KxDecor.BANNERS[ownBanner][0], KxDecor.BANNERS[ownBanner][1]}) : getContext().getResources().getDrawable(ownBanner == KxDecor.BANNER_PHOTO ? R.drawable.msg_photos : R.drawable.msg_colors), t("Profile banner", "Баннер профиля"));
        bannerItem.textValue = KxDecor.bannerName(ownBanner);
        items.add(bannerItem);
        final UItem effectItem = UItem.asButton(ID_EFFECT, R.drawable.menu_premium_effects, t("Profile effect", "Эффект профиля"));
        effectItem.textValue = KxDecor.effectName(KxPublicStyle.ownEffect());
        items.add(effectItem);
        final int ownPlate = KxPublicStyle.ownNameplate();
        final UItem plateItem = UItem.asButton(ID_NAMEPLATE, ownPlate > 0 ? swatch(KxDecor.NAMEPLATES[ownPlate]) : getContext().getResources().getDrawable(R.drawable.msg_colors), t("Nameplate", "Плашка имени"));
        plateItem.textValue = KxDecor.nameplateName(ownPlate);
        items.add(plateItem);
        items.add(UItem.asShadow(t(
                "Like Discord's profile cosmetics. Everybody with kx7 (Android or iPhone) sees your avatar decoration in chats, the chat list and your profile, your banner and the effect on your profile, and your nameplate in chat lists. It is saved in your bio as invisible characters, without Premium. \"Your photo\" banner uses your public profile photo.",
                "Как косметика профиля в Discord. Все, у кого kx7 (Android или iPhone), видят украшение вашей аватарки в чатах, в списке чатов и в профиле, баннер и эффект в вашем профиле и плашку имени в списках чатов. Хранится в описании профиля невидимыми символами, Premium не нужен. Баннер «Своё фото» — это ваше публичное фото профиля.")));

        items.add(UItem.asHeader(t("Seen by other kx7 users", "Видят другие пользователи kx7")));
        items.add(UItem.asCheck(ID_PUBLIC_SHARE, t("Gradient name for kx7 users", "Градиентный ник для пользователей kx7")).setChecked(KxPublicStyle.isSharing()));
        items.add(UItem.asButton(ID_PUBLIC_GRADIENT, R.drawable.msg_colors, t("Name style", "Стиль ника"),
                publicBusy ? t("Saving…", "Сохраняю…") : KxStyle.gradientName(KxPublicStyle.ownGradient())));
        items.add(UItem.asShadow(t(
                "Your name is drawn with this gradient in the chat header and your profile for everyone who uses kx7 (Android or iPhone). There is no kx7 server, so the style is saved in your profile bio as a few invisible characters; other apps show the bio as usual.",
                "Ваше имя рисуется этим градиентом в шапке чата и в профиле у всех, кто пользуется kx7 (Android или iPhone). Своего сервера у kx7 нет, поэтому стиль записывается в описание профиля несколькими невидимыми символами. Другие приложения показывают описание как обычно.")));

        items.add(UItem.asHeader(t("Gradient themes", "Градиентные темы")));
        for (int i = 0; i < KxStyle.WALLPAPERS.length; i++) {
            items.add(UItem.asButton(ID_WALLPAPER_BASE + i, swatch(KxStyle.WALLPAPERS[i]), t(KxStyle.WALLPAPER_NAMES[i][0], KxStyle.WALLPAPER_NAMES[i][1])));
        }
        items.add(UItem.asShadow(t(
                "An animated four-color background for all chats, like Nitro app themes. You will see a preview first; tap Apply there.",
                "Анимированный фон из четырёх цветов для всех чатов, как темы в Nitro. Сначала откроется предпросмотр, там нажмите «Применить».")));

        items.add(UItem.asHeader(t("Look", "Вид")));
        items.add(UItem.asButton(ID_AVATAR_SHAPE, R.drawable.msg_contacts, t("Avatar shape", "Форма аватарок"), KxDiscord.railShapeName(KxDiscord.avatarShape())));
        items.add(UItem.asCheck(ID_MESSAGE_SECONDS, t("Seconds in message time", "Секунды во времени сообщений")).setChecked(KxDiscord.messageSeconds()));
        items.add(UItem.asButton(ID_BUBBLES, R.drawable.msg_message, t("Message corners", "Углы сообщений"), bubbleName(SharedConfig.bubbleRadius)));
        items.add(UItem.asButton(ID_APP_ICON, R.drawable.msg_premium_icons, t("App icon", "Иконка приложения")));
        items.add(UItem.asButton(ID_MORE_APPEARANCE, R.drawable.msg_theme, t("Themes, font size, night mode", "Темы, размер шрифта, ночной режим")));
        items.add(UItem.asShadow(t(
                "The avatar shape works in the chat list and next to messages; people with a kx7 avatar decoration stay round. Seconds show in chats you open after the change. Profile effects and animated avatars from Nitro need Telegram's servers, so other people could not see them; kx7 changes only what is shown on this phone.",
                "Форма аватарок работает в списке чатов и рядом с сообщениями; у людей с украшением аватарки kx7 она остаётся круглой. Секунды видны в чатах, открытых после изменения. Эффекты профиля и анимированные аватарки, как в Nitro, требуют серверов Telegram, и другие люди их бы не увидели. kx7 меняет только то, что показывается на этом телефоне.")));

        items.add(UItem.asHeader(t("Settings backup", "Копия настроек")));
        items.add(UItem.asButton(ID_BACKUP_EXPORT, R.drawable.msg_share, t("Share my kx7 settings", "Поделиться настройками kx7")));
        items.add(UItem.asButton(ID_BACKUP_IMPORT, R.drawable.msg_download, t("Paste a settings code", "Вставить код настроек")));
        items.add(UItem.asShadow(t(
                "All kx7 looks and switches as one code: send it to Saved Messages and paste it on a new phone. Statistics are not in it.",
                "Все образы и переключатели kx7 одним кодом: отправьте его в «Избранное» и вставьте на новом телефоне. Статистики в нём нет.")));
    }

    private void showBackupImport() {
        final Context context = getContext();
        final EditTextBoldCursor editText = new EditTextBoldCursor(context);
        editText.setHint("KX7SET:…");
        editText.setMaxLines(4);
        editText.setTextColor(Theme.getColor(Theme.key_dialogTextBlack, getResourceProvider()));
        editText.setHintTextColor(Theme.getColor(Theme.key_dialogTextHint, getResourceProvider()));
        editText.setCursorColor(Theme.getColor(Theme.key_dialogTextBlack, getResourceProvider()));
        editText.setLineColors(Theme.getColor(Theme.key_dialogInputField, getResourceProvider()),
                Theme.getColor(Theme.key_dialogInputFieldActivated, getResourceProvider()),
                Theme.getColor(Theme.key_text_RedBold, getResourceProvider()));
        editText.setTextSize(android.util.TypedValue.COMPLEX_UNIT_DIP, 14);
        editText.setBackground(null);
        editText.setPadding(0, dp(6), 0, dp(6));
        try {
            final android.content.ClipboardManager clipboard = (android.content.ClipboardManager) context.getSystemService(Context.CLIPBOARD_SERVICE);
            if (clipboard != null && clipboard.hasPrimaryClip() && clipboard.getPrimaryClip() != null && clipboard.getPrimaryClip().getItemCount() > 0) {
                final CharSequence clip = clipboard.getPrimaryClip().getItemAt(0).getText();
                if (clip != null && clip.toString().contains("KX7SET:")) {
                    editText.setText(clip);
                }
            }
        } catch (Throwable ignore) {
        }
        final FrameLayout container = new FrameLayout(context);
        container.addView(editText, LayoutHelper.createFrame(LayoutHelper.MATCH_PARENT, LayoutHelper.WRAP_CONTENT, 0, 24, 6, 24, 0));
        final AlertDialog.Builder builder = new AlertDialog.Builder(context, getResourceProvider());
        builder.setTitle(t("Paste a settings code", "Вставить код настроек"));
        builder.setMessage(t("Your current kx7 looks and switches will be replaced by the ones in the code.", "Текущие образы и переключатели kx7 заменятся теми, что в коде."));
        builder.setView(container);
        builder.setPositiveButton(t("Apply", "Применить"), (dialog, which) -> {
            final int n = org.telegram.messenger.musicpro.KxBackup.importCode(editText.getText() == null ? "" : editText.getText().toString());
            if (n < 0) {
                BulletinFactory.of(this).createSimpleBulletin(R.raw.error, t("This is not a kx7 settings code", "Это не код настроек kx7")).show();
                return;
            }
            NotificationCenter.getGlobalInstance().postNotificationName(NotificationCenter.didSetNewTheme, false, false);
            listView.adapter.update(true);
            BulletinFactory.of(this).createSimpleBulletin(R.raw.done, t("Settings applied: ", "Настроек применено: ") + n,
                    t("Restart kx7 if something has not changed yet.", "Перезапустите kx7, если что-то ещё не поменялось.")).show();
        });
        builder.setNegativeButton(t("Cancel", "Отмена"), null);
        showDialog(builder.create());
    }

    private void showTitleModePicker() {
        final int[] modes = {KxStyle.TITLE_LOGO_KX7, KxStyle.TITLE_TEXT, KxStyle.TITLE_GREETING, KxStyle.TITLE_LOGO_TELEGRAM};
        final CharSequence[] labels = new CharSequence[modes.length];
        for (int i = 0; i < modes.length; i++) {
            labels[i] = titleModeName(modes[i]);
        }
        final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
        builder.setTitle(t("Chat list title", "Заголовок списка чатов"));
        builder.setItems(labels, (dialog, which) -> {
            KxStyle.setTitleMode(modes[which]);
            listView.adapter.update(true);
        });
        showDialog(builder.create());
    }

    private void showGradientPicker() {
        final CharSequence[] labels = new CharSequence[KxStyle.GRADIENT_NAMES.length];
        for (int i = 0; i < labels.length; i++) {
            labels[i] = KxStyle.gradientName(i);
        }
        final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
        builder.setTitle(t("Text style", "Стиль текста"));
        builder.setItems(labels, (dialog, which) -> {
            KxStyle.setTitleGradient(which);
            listView.adapter.update(true);
        });
        showDialog(builder.create());
    }

    private void showTitleTextEditor() {
        final Context context = getContext();
        final EditTextBoldCursor editText = new EditTextBoldCursor(context);
        editText.setText(KxStyle.titleText());
        editText.setSelection(editText.length());
        editText.setSingleLine(true);
        editText.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES);
        editText.setFilters(new InputFilter[]{new InputFilter.LengthFilter(KxStyle.MAX_TITLE_LENGTH)});
        editText.setTextColor(Theme.getColor(Theme.key_dialogTextBlack, getResourceProvider()));
        editText.setCursorColor(Theme.getColor(Theme.key_dialogTextBlack, getResourceProvider()));
        editText.setLineColors(Theme.getColor(Theme.key_dialogInputField, getResourceProvider()),
                Theme.getColor(Theme.key_dialogInputFieldActivated, getResourceProvider()),
                Theme.getColor(Theme.key_text_RedBold, getResourceProvider()));
        editText.setTextSize(android.util.TypedValue.COMPLEX_UNIT_DIP, 18);
        editText.setBackground(null);
        editText.setPadding(0, dp(6), 0, dp(6));
        final FrameLayout container = new FrameLayout(context);
        container.addView(editText, LayoutHelper.createFrame(LayoutHelper.MATCH_PARENT, LayoutHelper.WRAP_CONTENT, 0, 24, 6, 24, 0));

        final AlertDialog.Builder builder = new AlertDialog.Builder(context, getResourceProvider());
        builder.setTitle(t("Title text", "Текст заголовка"));
        builder.setView(container);
        builder.setPositiveButton(t("Save", "Сохранить"), (dialog, which) -> {
            KxStyle.setTitleText(editText.getText() == null ? "" : editText.getText().toString());
            listView.adapter.update(true);
        });
        builder.setNegativeButton(t("Cancel", "Отмена"), null);
        final AlertDialog dialog = builder.create();
        showDialog(dialog);
        editText.requestFocus();
        AndroidUtilities.runOnUIThread(() -> AndroidUtilities.showKeyboard(editText), 200);
    }

    private void savePublicStyle(boolean share, int gradient) {
        publicBusy = true;
        listView.adapter.update(true);
        KxPublicStyle.setSharing(currentAccount, share, gradient, error -> {
            publicBusy = false;
            if (fragmentView == null) {
                return;
            }
            if (error != null) {
                BulletinFactory.of(this).createSimpleBulletin(R.raw.error, error).show();
            } else {
                BulletinFactory.of(this).createSimpleBulletin(R.raw.done, share
                        ? t("Saved: kx7 users will see your style", "Готово: пользователи kx7 увидят ваш стиль")
                        : t("Style removed from your profile", "Стиль убран из профиля")).show();
            }
            listView.adapter.update(true);
        });
    }

    private void showProfileColorPicker() {
        final MessagesController.PeerColors palette = getMessagesController().peerColors;
        final ArrayList<Integer> ids = new ArrayList<>();
        final ArrayList<CharSequence> labels = new ArrayList<>();
        ids.add(-1);
        labels.add(t("As in Telegram (none)", "Как в Telegram (без цвета)"));
        if (palette != null) {
            for (MessagesController.PeerColor color : palette.colors) {
                if (color == null || color.hidden) {
                    continue;
                }
                final android.text.SpannableStringBuilder label = new android.text.SpannableStringBuilder("●●●  " + t("Color ", "Цвет ") + (color.id + 1));
                final boolean dark = Theme.isCurrentThemeDark();
                final int c1 = color.getColor1(), c2 = color.getColor2(dark) != 0 ? color.getColor2(dark) : c1, c3 = color.getColor3(dark) != 0 ? color.getColor3(dark) : c2;
                label.setSpan(new android.text.style.ForegroundColorSpan(c1), 0, 1, 0);
                label.setSpan(new android.text.style.ForegroundColorSpan(c2), 1, 2, 0);
                label.setSpan(new android.text.style.ForegroundColorSpan(c3), 2, 3, 0);
                ids.add(color.id);
                labels.add(label);
            }
        } else {
            for (int i = 0; i < 7; i++) {
                ids.add(i);
                labels.add(t("Color ", "Цвет ") + (i + 1));
            }
        }
        final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
        builder.setTitle(t("Name and profile color", "Цвет имени и профиля"));
        builder.setItems(labels.toArray(new CharSequence[0]), (dialog, which) -> {
            publicBusy = true;
            listView.adapter.update(true);
            KxPublicStyle.setProfileColor(currentAccount, ids.get(which), error -> {
                publicBusy = false;
                if (fragmentView == null) {
                    return;
                }
                if (error != null) {
                    BulletinFactory.of(this).createSimpleBulletin(R.raw.error, error).show();
                } else {
                    BulletinFactory.of(this).createSimpleBulletin(R.raw.done, t("Color saved", "Цвет сохранён")).show();
                    if (KxTheme.accentMode() == KxTheme.ACCENT_PROFILE) {
                        KxTheme.apply();
                    }
                }
                listView.adapter.update(true);
            });
        });
        showDialog(builder.create());
    }

    /** A round icon with the frame's colors, for the list and the picker. */
    private android.graphics.drawable.Drawable decorIcon(int[] colors) {
        final GradientDrawable d = new Swatch(colors);
        d.setShape(GradientDrawable.OVAL);
        d.setSize(dp(24), dp(24));
        d.setStroke(dp(3), colors[0]);
        return d;
    }

    private void showDecorPicker(boolean frames) {
        final int count = frames ? KxDecor.FRAMES.length : KxDecor.BANNERS.length;
        final CharSequence[] labels = new CharSequence[count + (frames ? 0 : 1)];
        if (!frames) {
            labels[count] = "🖼  " + t("Your photo…", "Своё фото…");
        }
        for (int i = 0; i < count; i++) {
            final String name = frames ? KxDecor.frameName(i) : KxDecor.bannerName(i);
            final int[] c = frames ? KxDecor.FRAMES[i] : KxDecor.BANNERS[i];
            if (c == null) {
                labels[i] = name;
                continue;
            }
            final android.text.SpannableStringBuilder label = new android.text.SpannableStringBuilder("●●●  " + name);
            for (int k = 0; k < 3; k++) {
                label.setSpan(new android.text.style.ForegroundColorSpan(c[Math.min(k, c.length - 1)]), k, k + 1, 0);
            }
            labels[i] = label;
        }
        final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
        builder.setTitle(frames ? t("Avatar decoration", "Украшение аватарки") : t("Profile banner", "Баннер профиля"));
        builder.setItems(labels, (dialog, whichItem) -> {
            final boolean photo = !frames && whichItem == count;
            final int which = photo ? KxDecor.BANNER_PHOTO : whichItem;
            if (photo) {
                // the banner photo is your public profile photo, set on Telegram's own screen
                presentFragment(new org.telegram.ui.PrivacyControlActivity(org.telegram.messenger.ContactsController.PRIVACY_RULES_TYPE_PHOTO));
                AndroidUtilities.runOnUIThread(() -> {
                    if (getParentLayout() != null && getParentLayout().getLastFragment() != null) {
                        BulletinFactory.of(getParentLayout().getLastFragment()).createSimpleBulletin(R.raw.info,
                                t("Tap \"Set Public Photo\" below: that photo becomes your banner for kx7 users.",
                                  "Нажмите внизу «Установить публичное фото»: это фото станет вашим баннером у пользователей kx7.")).show();
                    }
                }, 500);
            }
            publicBusy = true;
            listView.adapter.update(true);
            KxPublicStyle.setDecor(currentAccount, frames ? which : -1, frames ? -1 : which, error -> {
                publicBusy = false;
                if (fragmentView == null) {
                    return;
                }
                if (error != null) {
                    BulletinFactory.of(this).createSimpleBulletin(R.raw.error, error).show();
                } else {
                    BulletinFactory.of(this).createSimpleBulletin(R.raw.done, t("Saved: kx7 users see it now", "Сохранено: пользователи kx7 уже видят")).show();
                }
                listView.adapter.update(true);
            });
        });
        showDialog(builder.create());
    }

    private void showEffectPicker(boolean effects) {
        final int count = effects ? KxDecor.EFFECT_NAMES.length : KxDecor.NAMEPLATES.length;
        final CharSequence[] labels = new CharSequence[count];
        for (int i = 0; i < count; i++) {
            labels[i] = effects ? KxDecor.effectName(i) : KxDecor.nameplateName(i);
            if (!effects && KxDecor.NAMEPLATES[i] != null) {
                final android.text.SpannableStringBuilder label = new android.text.SpannableStringBuilder("●●  " + labels[i]);
                label.setSpan(new android.text.style.ForegroundColorSpan(KxDecor.NAMEPLATES[i][0]), 0, 1, 0);
                label.setSpan(new android.text.style.ForegroundColorSpan(KxDecor.NAMEPLATES[i][1]), 1, 2, 0);
                labels[i] = label;
            }
        }
        final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
        builder.setTitle(effects ? t("Profile effect", "Эффект профиля") : t("Nameplate", "Плашка имени"));
        builder.setItems(labels, (dialog, which) -> {
            publicBusy = true;
            listView.adapter.update(true);
            KxPublicStyle.setEffects(currentAccount, effects ? which : -1, effects ? -1 : which, error -> {
                publicBusy = false;
                if (fragmentView == null) {
                    return;
                }
                if (error != null) {
                    BulletinFactory.of(this).createSimpleBulletin(R.raw.error, error).show();
                } else {
                    BulletinFactory.of(this).createSimpleBulletin(R.raw.done, t("Saved: kx7 users see it now", "Сохранено: пользователи kx7 уже видят")).show();
                }
                listView.adapter.update(true);
            });
        });
        showDialog(builder.create());
    }

    private void showPublicGradientPicker() {
        final CharSequence[] labels = new CharSequence[KxStyle.GRADIENT_NAMES.length - 1];
        for (int i = 1; i < KxStyle.GRADIENT_NAMES.length; i++) {
            labels[i - 1] = KxStyle.gradientName(i);
        }
        final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
        builder.setTitle(t("Name style", "Стиль ника"));
        builder.setItems(labels, (dialog, which) -> savePublicStyle(KxPublicStyle.isSharing(), which + 1));
        showDialog(builder.create());
    }

    private void showBubblePicker() {
        final CharSequence[] labels = new CharSequence[BUBBLE_RADII.length];
        for (int i = 0; i < BUBBLE_RADII.length; i++) {
            labels[i] = bubbleName(BUBBLE_RADII[i]);
        }
        final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
        builder.setTitle(t("Message corners", "Углы сообщений"));
        builder.setItems(labels, (dialog, which) -> {
            SharedConfig.bubbleRadius = BUBBLE_RADII[which];
            MessagesController.getGlobalMainSettings().edit().putInt("bubbleRadius", SharedConfig.bubbleRadius).apply();
            listView.adapter.update(true);
        });
        showDialog(builder.create());
    }

    private void setFlatMessages(boolean flat) {
        if (SharedConfig.compactMode != flat) {
            SharedConfig.toggleCompactMode();
            Theme.applyChatTheme(false, false);
            NotificationCenter.getGlobalInstance().postNotificationName(NotificationCenter.didSetNewWallpapper);
        }
    }

    /** The bundled Discord theme, opened in Telegram's theme preview (Apply there), plus flat messages. */
    private void applyDiscordLook() {
        try {
            final File file = KxDiscord.themeFile();
            setFlatMessages(true);
            Theme.selectedAutoNightType = Theme.AUTO_NIGHT_TYPE_NONE; // Discord stays dark in the daytime too
            Theme.saveAutoNightThemeConfig();
            final Theme.ThemeInfo themeInfo = Theme.applyThemeFile(file, KxDiscord.THEME_NAME, null, true);
            if (themeInfo != null) {
                presentFragment(new ThemePreviewActivity(themeInfo));
            }
        } catch (Exception e) {
            FileLog.e(e);
            BulletinFactory.of(this).createSimpleBulletin(R.raw.error, t("Could not open the theme", "Не удалось открыть тему")).show();
        }
    }

    private void shareLookCode() {
        final String code = KxTheme.lookCode();
        AndroidUtilities.addToClipboard(code);
        try {
            final android.content.Intent intent = new android.content.Intent(android.content.Intent.ACTION_SEND);
            intent.setType("text/plain");
            intent.putExtra(android.content.Intent.EXTRA_TEXT, t("My kx7 look: ", "Мой образ kx7: ") + code);
            getParentActivity().startActivity(android.content.Intent.createChooser(intent, null));
        } catch (Exception e) {
            FileLog.e(e);
            BulletinFactory.of(this).createSimpleBulletin(R.raw.copy, t("Code copied", "Код скопирован")).show();
        }
    }

    private void showLookCodeEditor() {
        final Context context = getContext();
        final EditTextBoldCursor editText = new EditTextBoldCursor(context);
        final android.content.ClipboardManager clipboard = (android.content.ClipboardManager) context.getSystemService(Context.CLIPBOARD_SERVICE);
        try {
            if (clipboard != null && clipboard.hasPrimaryClip() && clipboard.getPrimaryClip().getItemCount() > 0) {
                final CharSequence clip = clipboard.getPrimaryClip().getItemAt(0).coerceToText(context);
                if (clip != null && clip.toString().toUpperCase(java.util.Locale.US).contains("KX7:")) {
                    editText.setText(clip);
                }
            }
        } catch (Exception ignore) {
        }
        editText.setHint("KX7:2EF444430");
        editText.setSingleLine(true);
        editText.setTextColor(Theme.getColor(Theme.key_dialogTextBlack, getResourceProvider()));
        editText.setHintTextColor(Theme.getColor(Theme.key_dialogTextHint, getResourceProvider()));
        editText.setCursorColor(Theme.getColor(Theme.key_dialogTextBlack, getResourceProvider()));
        editText.setTextSize(android.util.TypedValue.COMPLEX_UNIT_DIP, 18);
        editText.setBackground(null);
        final FrameLayout container = new FrameLayout(context);
        container.addView(editText, LayoutHelper.createFrame(LayoutHelper.MATCH_PARENT, LayoutHelper.WRAP_CONTENT, 0, 24, 6, 24, 0));
        final AlertDialog.Builder builder = new AlertDialog.Builder(context, getResourceProvider());
        builder.setTitle(t("Look code", "Код образа"));
        builder.setView(container);
        builder.setPositiveButton(t("Apply", "Применить"), (dialog, which) -> {
            if (KxTheme.applyLookCode(editText.getText() == null ? null : editText.getText().toString())) {
                listView.adapter.update(true);
                BulletinFactory.of(this).createSimpleBulletin(R.raw.done, t("Look applied", "Образ применён")).show();
            } else {
                BulletinFactory.of(this).createSimpleBulletin(R.raw.error, t("No kx7 look code here", "Здесь нет кода образа kx7")).show();
            }
        });
        builder.setNegativeButton(t("Cancel", "Отмена"), null);
        showDialog(builder.create());
        editText.requestFocus();
        AndroidUtilities.runOnUIThread(() -> AndroidUtilities.showKeyboard(editText), 200);
    }

    @Override
    protected void onClick(UItem item, View view, int position, float x, float y) {
        if (item.id == ID_BACKUP_EXPORT) {
            final String code = org.telegram.messenger.musicpro.KxBackup.export();
            if (code == null || getParentActivity() == null) {
                return;
            }
            final android.content.Intent intent = new android.content.Intent(android.content.Intent.ACTION_SEND);
            intent.setType("text/plain");
            intent.putExtra(android.content.Intent.EXTRA_TEXT, t("My kx7 settings (kx7 → Customization → Paste a settings code):\n", "Мои настройки kx7 (kx7 → Кастомизация → Вставить код настроек):\n") + code);
            getParentActivity().startActivity(android.content.Intent.createChooser(intent, t("Share settings", "Поделиться настройками")));
            return;
        }
        if (item.id == ID_BACKUP_IMPORT) {
            showBackupImport();
            return;
        }
        if (item.id >= ID_LOOK_BASE && item.id < ID_LOOK_BASE + KxTheme.LOOK_NAMES.length) {
            KxTheme.applyLook(item.id - ID_LOOK_BASE);
            listView.adapter.update(true);
            return;
        }
        if (item.id == ID_MY_LOOK_SAVE) {
            final boolean saved = KxTheme.saveMyLook();
            listView.adapter.update(true);
            BulletinFactory.of(this).createSimpleBulletin(R.raw.done, saved ? t("Look saved", "Образ сохранён") : t("This look is saved already", "Этот образ уже сохранён")).show();
            return;
        }
        if (item.id >= ID_MY_LOOK_BASE && item.id < ID_MY_LOOK_BASE + 6) {
            final java.util.ArrayList<String> looks = KxTheme.myLooks();
            final int index = item.id - ID_MY_LOOK_BASE;
            if (index >= looks.size()) {
                return;
            }
            final String code = looks.get(index);
            final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
            builder.setTitle(t("My look ", "Мой образ ") + (index + 1));
            builder.setMessage(code);
            builder.setPositiveButton(t("Apply", "Применить"), (d, w) -> {
                KxTheme.applyLookCode(code);
                listView.adapter.update(true);
            });
            builder.setNegativeButton(t("Delete", "Удалить"), (d, w) -> {
                KxTheme.removeMyLook(code);
                listView.adapter.update(true);
            });
            showDialog(builder.create());
            return;
        }
        if (item.id == ID_PANEL_TRACK) {
            KxDiscord.setPanelTrack(!KxDiscord.panelTrack());
            listView.adapter.update(true);
            NotificationCenter.getInstance(currentAccount).postNotificationName(NotificationCenter.messagePlayingPlayStateChanged, 0);
            return;
        }
        if (item.id == ID_RAIL_COUNTS) {
            KxDiscord.setRailCounts(!KxDiscord.railCounts());
            listView.adapter.update(true);
            NotificationCenter.getInstance(currentAccount).postNotificationName(NotificationCenter.dialogsNeedReload);
            return;
        }
        if (item.id == ID_NIGHT_BLACK) {
            KxTheme.setNightBlack(!KxTheme.nightBlack());
            listView.adapter.update(true);
            return;
        }
        if (item.id == ID_DAILY_COLOR) {
            KxTheme.setDailyColor(!KxTheme.dailyColor());
            listView.adapter.update(true);
            return;
        }
        if (item.id == ID_TITLE_FONT) {
            final CharSequence[] names = new CharSequence[KxStyle.FONT_NAMES.length];
            for (int i = 0; i < names.length; i++) {
                final android.text.SpannableString name = new android.text.SpannableString(KxStyle.fontName(i));
                name.setSpan(new org.telegram.ui.Components.TypefaceSpan(KxStyle.fontTypeface(i)), 0, name.length(), 0);
                names[i] = name;
            }
            final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
            builder.setTitle(t("Font", "Шрифт"));
            builder.setItems(names, (d, which) -> {
                KxStyle.setTitleFont(which);
                listView.adapter.update(true);
            });
            showDialog(builder.create());
            return;
        }
        if (item.id == ID_HIDE_STORIES) {
            KxDiscord.setHideStories(!KxDiscord.hideStories());
            listView.adapter.update(true);
            BulletinFactory.of(this).createSimpleBulletin(R.raw.info, t("Restart the app to see it", "Перезапустите приложение, чтобы увидеть")).show();
            return;
        }
        if (item.id == ID_RAIL_HIDE_MUTED || item.id == ID_RAIL_UNREAD_FIRST) {
            if (item.id == ID_RAIL_HIDE_MUTED) {
                KxDiscord.setRailHideMuted(!KxDiscord.railHideMuted());
            } else {
                KxDiscord.setRailUnreadFirst(!KxDiscord.railUnreadFirst());
            }
            listView.adapter.update(true);
            NotificationCenter.getInstance(currentAccount).postNotificationName(NotificationCenter.dialogsNeedReload);
            return;
        }
        if (item.id == ID_MESSAGE_SECONDS) {
            KxDiscord.setMessageSeconds(!KxDiscord.messageSeconds());
            listView.adapter.update(true);
            return;
        }
        if (item.id == ID_RAIL_SIZE || item.id == ID_AVATAR_SHAPE) {
            final boolean size = item.id == ID_RAIL_SIZE;
            final CharSequence[] names = new CharSequence[3];
            for (int i = 0; i < 3; i++) {
                names[i] = size ? KxDiscord.railSizeName(i) : KxDiscord.railShapeName(i);
            }
            final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
            builder.setTitle(size ? t("Icon size in the column", "Размер иконок в колонке") : t("Avatar shape", "Форма аватарок"));
            builder.setItems(names, (d, which) -> {
                if (size) {
                    KxDiscord.setRailSize(which);
                    BulletinFactory.of(this).createSimpleBulletin(R.raw.info, t("Restart the app to see it", "Перезапустите приложение, чтобы увидеть")).show();
                } else {
                    KxDiscord.setAvatarShape(which);
                    NotificationCenter.getInstance(currentAccount).postNotificationName(NotificationCenter.updateInterfaces, MessagesController.UPDATE_MASK_AVATAR | MessagesController.UPDATE_MASK_CHAT_AVATAR);
                }
                listView.adapter.update(true);
            });
            showDialog(builder.create());
            return;
        }
        if (item.id == ID_RAIL_SHAPE) {
            final CharSequence[] names = new CharSequence[3];
            for (int i = 0; i < 3; i++) {
                names[i] = KxDiscord.railShapeName(i);
            }
            final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
            builder.setTitle(t("Icons in the column", "Иконки в колонке"));
            builder.setItems(names, (d, which) -> {
                KxDiscord.setRailShape(which);
                listView.adapter.update(true);
                BulletinFactory.of(this).createSimpleBulletin(R.raw.info, t("Restart the app to see it", "Перезапустите приложение, чтобы увидеть")).show();
            });
            showDialog(builder.create());
            return;
        }
        if (item.id == ID_LOOK_SURPRISE) {
            KxTheme.surprise();
            listView.adapter.update(true);
            return;
        }
        if (item.id == ID_LOOK_SHARE) {
            shareLookCode();
            return;
        }
        if (item.id == ID_LOOK_PASTE) {
            showLookCodeEditor();
            return;
        }
        if (item.id == ID_UI_ACCENT) {
            showAccentPicker();
            return;
        }
        if (item.id == ID_UI_BACKGROUND || item.id == ID_UI_SAVED) {
            final boolean bg = item.id == ID_UI_BACKGROUND;
            final CharSequence[] names = new CharSequence[bg ? 4 : 3];
            for (int i = 0; i < names.length; i++) {
                names[i] = bg ? backgroundName(i) : savedName(i);
            }
            final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
            builder.setTitle(bg ? t("Background", "Фон") : t("Saved Messages icon", "Иконка «Избранного»"));
            builder.setItems(names, (d, which) -> {
                if (bg) {
                    KxTheme.setBackground(which);
                } else {
                    KxTheme.setSavedIcon(which);
                }
                listView.adapter.update(true);
            });
            showDialog(builder.create());
            return;
        }
        if (item.id == ID_LAYOUT_RAIL_RIGHT || item.id == ID_LAYOUT_FRIENDS || item.id == ID_LAYOUT_PANEL) {
            if (item.id == ID_LAYOUT_RAIL_RIGHT) {
                KxDiscord.setRailRight(!KxDiscord.railRight());
            } else if (item.id == ID_LAYOUT_FRIENDS) {
                KxDiscord.setFriendsRow(!KxDiscord.friendsRow());
            } else {
                KxDiscord.setUserPanel(!KxDiscord.userPanel());
            }
            listView.adapter.update(true);
            BulletinFactory.of(this).createSimpleBulletin(R.raw.info, t("Restart the app to see it", "Перезапустите приложение, чтобы увидеть")).show();
            return;
        }
        if (item.id == ID_PROFILE_ORDER) {
            final CharSequence[] names = new CharSequence[KxDiscord.PROFILE_ORDERS.length];
            for (int i = 0; i < names.length; i++) {
                names[i] = KxDiscord.profileOrderName(KxDiscord.PROFILE_ORDERS[i]);
            }
            final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
            builder.setTitle(t("Profile rows", "Строки в профиле"));
            builder.setItems(names, (d, which) -> {
                KxDiscord.setProfileOrder(KxDiscord.PROFILE_ORDERS[which]);
                listView.adapter.update(true);
            });
            showDialog(builder.create());
            return;
        }
        if (item.id == ID_UI_MUSIC) {
            KxTheme.setMusicReactive(!KxTheme.musicReactive());
            listView.adapter.update(true);
            return;
        }
        if (item.id == ID_DISCORD_THEME) {
            applyDiscordLook();
            return;
        }
        if (item.id == ID_EFFECT || item.id == ID_NAMEPLATE) {
            showEffectPicker(item.id == ID_EFFECT);
            return;
        }
        if (item.id == ID_FRAME || item.id == ID_BANNER) {
            showDecorPicker(item.id == ID_FRAME);
            return;
        }
        if (item.id == ID_PROFILE_COLOR) {
            if (!publicBusy) {
                showProfileColorPicker();
            }
            return;
        }
        if (item.id == ID_DISCORD_LAYOUT) {
            KxDiscord.setLayoutEnabled(!KxDiscord.isLayoutEnabled());
            listView.adapter.update(true);
            return;
        }
        if (item.id == ID_DISCORD_FLAT) {
            setFlatMessages(!SharedConfig.compactMode);
            listView.adapter.update(true);
            return;
        }
        if (item.id >= ID_WALLPAPER_BASE && item.id < ID_WALLPAPER_BASE + KxStyle.WALLPAPERS.length) {
            final int[] c = KxStyle.WALLPAPERS[item.id - ID_WALLPAPER_BASE];
            final WallpapersListActivity.ColorWallpaper wallpaper = new WallpapersListActivity.ColorWallpaper(Theme.COLOR_BACKGROUND_SLUG, c[0], c[1], c[2], c[3]);
            presentFragment(new ThemePreviewActivity(wallpaper, null, true, false));
            return;
        }
        switch (item.id) {
            case ID_TITLE_MODE:
                showTitleModePicker();
                break;
            case ID_TITLE_TEXT:
                showTitleTextEditor();
                break;
            case ID_TITLE_GRADIENT:
                showGradientPicker();
                break;
            case ID_BUBBLES:
                showBubblePicker();
                break;
            case ID_PUBLIC_SHARE:
                if (!publicBusy) {
                    savePublicStyle(!KxPublicStyle.isSharing(), KxPublicStyle.ownGradient());
                }
                break;
            case ID_PUBLIC_GRADIENT:
                if (!publicBusy) {
                    showPublicGradientPicker();
                }
                break;
            case ID_APP_ICON:
            case ID_MORE_APPEARANCE:
                presentFragment(new ThemeActivity(ThemeActivity.THEME_TYPE_BASIC));
                break;
        }
    }

    private String accentName() {
        switch (KxTheme.accentMode()) {
            case KxTheme.ACCENT_PROFILE:
                return t("As my profile", "Как профиль");
            case KxTheme.ACCENT_CUSTOM:
                return String.format("#%06X", KxTheme.customColor() & 0xFFFFFF);
            default:
                return "Discord";
        }
    }

    private static String backgroundName(int v) {
        switch (v) {
            case KxTheme.BG_BLACK:
                return t("Black", "Чёрный");
            case KxTheme.BG_TINTED:
                return t("Accent tint", "С оттенком акцента");
            case KxTheme.BG_FULL:
                return t("Full color", "Полностью в цвет");
            default:
                return t("Discord grey", "Серый Discord");
        }
    }

    private static String savedName(int v) {
        switch (v) {
            case KxTheme.SAVED_BLACK:
                return t("Black", "Чёрная");
            case KxTheme.SAVED_TELEGRAM:
                return t("Telegram blue", "Голубая Telegram");
            default:
                return t("Accent color", "Цвет акцента");
        }
    }

    private void showAccentPicker() {
        final ArrayList<CharSequence> labels = new ArrayList<>();
        labels.add("Discord");
        labels.add(t("As my profile", "Как профиль"));
        labels.add(t("Enter a color code (#RRGGBB)…", "Ввести код цвета (#RRGGBB)…"));
        for (int c : KxTheme.PALETTE) {
            final android.text.SpannableStringBuilder label = new android.text.SpannableStringBuilder("\u2B24  " + String.format("#%06X", c & 0xFFFFFF));
            label.setSpan(new android.text.style.ForegroundColorSpan(c), 0, 1, 0);
            labels.add(label);
        }
        final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
        builder.setTitle(t("Accent", "Акцент"));
        builder.setItems(labels.toArray(new CharSequence[0]), (d, which) -> {
            if (which == 0) {
                KxTheme.setAccent(KxTheme.ACCENT_DISCORD, KxTheme.customColor());
            } else if (which == 1) {
                KxTheme.setAccent(KxTheme.ACCENT_PROFILE, KxTheme.customColor());
            } else if (which == 2) {
                showHexEditor();
                return;
            } else {
                KxTheme.setAccent(KxTheme.ACCENT_CUSTOM, KxTheme.PALETTE[which - 3]);
            }
            listView.adapter.update(true);
        });
        showDialog(builder.create());
    }

    private void showHexEditor() {
        final Context context = getContext();
        final EditTextBoldCursor editText = new EditTextBoldCursor(context);
        editText.setText(String.format("#%06X", KxTheme.customColor() & 0xFFFFFF));
        editText.setSelection(editText.length());
        editText.setSingleLine(true);
        editText.setFilters(new InputFilter[]{new InputFilter.LengthFilter(7)});
        editText.setTextColor(Theme.getColor(Theme.key_dialogTextBlack, getResourceProvider()));
        editText.setCursorColor(Theme.getColor(Theme.key_dialogTextBlack, getResourceProvider()));
        editText.setTextSize(android.util.TypedValue.COMPLEX_UNIT_DIP, 18);
        editText.setBackground(null);
        final FrameLayout container = new FrameLayout(context);
        container.addView(editText, LayoutHelper.createFrame(LayoutHelper.MATCH_PARENT, LayoutHelper.WRAP_CONTENT, 0, 24, 6, 24, 0));
        final AlertDialog.Builder builder = new AlertDialog.Builder(context, getResourceProvider());
        builder.setTitle(t("Color code", "Код цвета"));
        builder.setView(container);
        builder.setPositiveButton(t("Save", "Сохранить"), (dialog, which) -> {
            try {
                final String text = editText.getText() == null ? "" : editText.getText().toString().trim().replace("#", "");
                KxTheme.setAccent(KxTheme.ACCENT_CUSTOM, (int) Long.parseLong(text, 16));
                listView.adapter.update(true);
            } catch (Exception e) {
                BulletinFactory.of(this).createSimpleBulletin(R.raw.error, t("Use a code like #FF3366", "Нужен код вида #FF3366")).show();
            }
        });
        builder.setNegativeButton(t("Cancel", "Отмена"), null);
        showDialog(builder.create());
        editText.requestFocus();
        AndroidUtilities.runOnUIThread(() -> AndroidUtilities.showKeyboard(editText), 200);
    }

    @Override
    protected boolean onLongClick(UItem item, View view, int position, float x, float y) {
        return false;
    }
}
