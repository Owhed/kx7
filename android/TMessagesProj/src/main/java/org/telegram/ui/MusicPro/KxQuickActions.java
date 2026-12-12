package org.telegram.ui.MusicPro;

import static org.telegram.messenger.AndroidUtilities.dp;
import static org.telegram.messenger.musicpro.MusicProText.t;

import android.annotation.SuppressLint;
import android.content.Context;
import android.graphics.drawable.GradientDrawable;
import android.util.TypedValue;
import android.view.Gravity;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.R;
import org.telegram.ui.ActionBar.BaseFragment;
import org.telegram.ui.ActionBar.Theme;
import org.telegram.ui.Components.LayoutHelper;

/**
 * Discord's row of big buttons under the profile (there: Quests, Shop, Nitro, Settings), with kx7's own screens:
 * statistics, music from the internet, customization and kx7 Settings.
 */
@SuppressLint("ViewConstructor")
public class KxQuickActions extends FrameLayout {

    private final LinearLayout row;

    public KxQuickActions(Context context, BaseFragment fragment) {
        super(context);
        row = new LinearLayout(context);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setPadding(dp(6), dp(10), dp(6), dp(10));
        addView(row, LayoutHelper.createFrame(LayoutHelper.MATCH_PARENT, LayoutHelper.WRAP_CONTENT, Gravity.TOP, 12, 8, 12, 8));

        add(context, R.drawable.msg_stats, t("Stats", "Статистика"), () -> fragment.presentFragment(new MusicStatsActivity()));
        add(context, R.drawable.msg_media, t("Music", "Музыка"), () -> fragment.presentFragment(new InternetMusicActivity()));
        add(context, R.drawable.msg_palette, t("Style", "Оформление"), () -> fragment.presentFragment(new KxCustomizeActivity()));
        add(context, R.drawable.msg_settings, "kx7", () -> fragment.presentFragment(new MusicProSettingsActivity()));
        updateColors();
    }

    private void add(Context context, int icon, String label, Runnable action) {
        final LinearLayout button = new LinearLayout(context);
        button.setOrientation(LinearLayout.VERTICAL);
        button.setGravity(Gravity.CENTER_HORIZONTAL);
        button.setPadding(0, dp(4), 0, dp(4));
        button.setBackground(Theme.createSelectorDrawable(Theme.getColor(Theme.key_listSelector), Theme.RIPPLE_MASK_ROUNDRECT_6DP));
        button.setOnClickListener(v -> action.run());

        final ImageView image = new ImageView(context);
        image.setScaleType(ImageView.ScaleType.CENTER);
        image.setImageResource(icon);
        image.setTag("icon");
        button.addView(image, LayoutHelper.createLinear(28, 28));

        final TextView text = new TextView(context);
        text.setText(label);
        text.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 13);
        text.setTypeface(AndroidUtilities.bold());
        text.setSingleLine();
        text.setGravity(Gravity.CENTER);
        text.setTag("text");
        button.addView(text, LayoutHelper.createLinear(LayoutHelper.WRAP_CONTENT, LayoutHelper.WRAP_CONTENT, Gravity.CENTER_HORIZONTAL, 0, 4, 0, 0));

        row.addView(button, LayoutHelper.createLinear(0, LayoutHelper.WRAP_CONTENT, 1f));
    }

    public void updateColors() {
        final GradientDrawable bg = new GradientDrawable();
        bg.setColor(Theme.getColor(Theme.key_windowBackgroundGray));
        bg.setCornerRadius(dp(16));
        row.setBackground(bg);
        final int color = Theme.getColor(Theme.key_windowBackgroundWhiteBlackText);
        for (int i = 0; i < row.getChildCount(); i++) {
            final LinearLayout button = (LinearLayout) row.getChildAt(i);
            ((ImageView) button.findViewWithTag("icon")).setColorFilter(color);
            ((TextView) button.findViewWithTag("text")).setTextColor(color);
        }
    }
}
