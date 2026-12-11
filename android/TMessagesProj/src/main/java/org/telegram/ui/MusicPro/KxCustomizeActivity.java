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
import org.telegram.messenger.MessagesController;
import org.telegram.messenger.R;
import org.telegram.messenger.SharedConfig;
import org.telegram.messenger.musicpro.KxPublicStyle;
import org.telegram.messenger.musicpro.KxStyle;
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
    private static final int ID_WALLPAPER_BASE = 100;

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

    private static Drawable swatch(int[] colors) {
        final GradientDrawable d = new GradientDrawable(GradientDrawable.Orientation.TL_BR, colors);
        d.setShape(GradientDrawable.OVAL);
        d.setSize(dp(24), dp(24));
        return d;
    }

    @Override
    protected void fillItems(ArrayList<UItem> items, UniversalAdapter adapter) {
        final int mode = KxStyle.titleMode();

        items.add(UItem.asHeader(t("Chat list title", "Заголовок списка чатов")));
        items.add(UItem.asButton(ID_TITLE_MODE, R.drawable.msg_edit, t("Show", "Показывать"), titleModeName(mode)));
        if (mode == KxStyle.TITLE_TEXT) {
            items.add(UItem.asButton(ID_TITLE_TEXT, R.drawable.msg_text_outlined, t("Text", "Текст"), KxStyle.titleText()));
            items.add(UItem.asButton(ID_TITLE_GRADIENT, R.drawable.msg_colors, t("Text style", "Стиль текста"), KxStyle.gradientName(KxStyle.titleGradient())));
        }
        items.add(UItem.asShadow(t(
                "Like Nitro display name styles: put your own text with a gradient at the top of the chat list. Only you see it.",
                "Как стили ника в Nitro: свой текст с градиентом вверху списка чатов. Видите только вы.")));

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
        items.add(UItem.asButton(ID_BUBBLES, R.drawable.msg_message, t("Message corners", "Углы сообщений"), bubbleName(SharedConfig.bubbleRadius)));
        items.add(UItem.asButton(ID_APP_ICON, R.drawable.msg_premium_icons, t("App icon", "Иконка приложения")));
        items.add(UItem.asButton(ID_MORE_APPEARANCE, R.drawable.msg_theme, t("Themes, font size, night mode", "Темы, размер шрифта, ночной режим")));
        items.add(UItem.asShadow(t(
                "Profile effects and animated avatars from Nitro need Telegram's servers, so other people could not see them; kx7 changes only what is shown on this phone.",
                "Эффекты профиля и анимированные аватарки, как в Nitro, требуют серверов Telegram, и другие люди их бы не увидели. kx7 меняет только то, что показывается на этом телефоне.")));
    }

    private void showTitleModePicker() {
        final int[] modes = {KxStyle.TITLE_LOGO_KX7, KxStyle.TITLE_TEXT, KxStyle.TITLE_LOGO_TELEGRAM};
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

    @Override
    protected void onClick(UItem item, View view, int position, float x, float y) {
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

    @Override
    protected boolean onLongClick(UItem item, View view, int position, float x, float y) {
        return false;
    }
}
