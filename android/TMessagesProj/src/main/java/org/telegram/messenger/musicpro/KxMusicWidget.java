package org.telegram.messenger.musicpro;

import static org.telegram.messenger.musicpro.MusicProText.t;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.os.Bundle;
import android.os.SystemClock;
import android.text.TextPaint;
import android.text.TextUtils;
import android.widget.RemoteViews;

import org.telegram.messenger.ApplicationLoader;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.R;

/**
 * kx7 Music, a home screen widget: today's listening against the daily goal, the streak and the top track of today.
 * Drawn as one picture, so it looks the same on every launcher.
 */
public class KxMusicWidget extends AppWidgetProvider {

    private static long lastRequest;

    public static final String[][] STYLE_NAMES = {
            {"Discord", "Discord"}, {"Accent", "Акцент"}, {"Black", "Чёрный"}, {"See-through", "Прозрачный"},
    };

    public static int style() {
        final int v = ApplicationLoader.applicationContext.getSharedPreferences("musicpro", Context.MODE_PRIVATE).getInt("kx_widget_style", 0);
        return v >= 0 && v < STYLE_NAMES.length ? v : 0;
    }

    /** Saves the look of the widget and redraws it at once. */
    public static void setStyle(int value) {
        ApplicationLoader.applicationContext.getSharedPreferences("musicpro", Context.MODE_PRIVATE).edit().putInt("kx_widget_style", value).apply();
        lastRequest = 0;
        requestUpdate();
    }

    /** Redraws the widgets, at most once a minute; does nothing when none is placed. */
    public static void requestUpdate() {
        final long now = SystemClock.elapsedRealtime();
        if (now - lastRequest < 60_000L) {
            return;
        }
        lastRequest = now;
        try {
            final Context context = ApplicationLoader.applicationContext;
            final AppWidgetManager manager = AppWidgetManager.getInstance(context);
            final int[] ids = manager.getAppWidgetIds(new ComponentName(context, KxMusicWidget.class));
            if (ids != null && ids.length > 0) {
                updateAll(context, manager, ids, null);
            }
        } catch (Throwable e) {
            FileLog.e(e);
        }
    }

    @Override
    public void onReceive(Context context, android.content.Intent intent) {
        if (intent != null && KxGoals.ACTION_STREAK.equals(intent.getAction())) {
            KxGoals.onStreakReminder(); // kx7 "Streak reminder", set by KxGoals with AlarmManager
            return;
        }
        super.onReceive(context, intent);
    }

    @Override
    public void onUpdate(Context context, AppWidgetManager manager, int[] ids) {
        final PendingResult pending = goAsync();
        updateAll(context, manager, ids, pending);
    }

    @Override
    public void onAppWidgetOptionsChanged(Context context, AppWidgetManager manager, int id, Bundle newOptions) {
        final PendingResult pending = goAsync();
        updateAll(context, manager, new int[]{id}, pending);
    }

    private static void updateAll(Context context, AppWidgetManager manager, int[] ids, PendingResult pending) {
        try {
            MusicStats.getInstance().load(MusicStats.currentOwner(), MusicStats.PERIOD_TODAY, s -> {
                try {
                    for (int id : ids) {
                        manager.updateAppWidget(id, views(context, manager, id, s));
                    }
                } catch (Throwable e) {
                    FileLog.e(e);
                }
                if (pending != null) {
                    pending.finish();
                }
            });
        } catch (Throwable e) {
            FileLog.e(e);
            if (pending != null) {
                pending.finish();
            }
        }
    }

    private static RemoteViews views(Context context, AppWidgetManager manager, int id, MusicStats.Snapshot s) {
        final float density = context.getResources().getDisplayMetrics().density;
        int widthDp = 250, heightDp = 120;
        try {
            final Bundle options = manager.getAppWidgetOptions(id);
            if (options != null) {
                widthDp = Math.max(110, options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, widthDp));
                heightDp = Math.max(70, options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, heightDp));
            }
        } catch (Throwable ignore) {
        }
        // keep the picture small: RemoteViews refuse big bitmaps
        final float scale = Math.min(density, 2.5f);
        final int w = Math.round(Math.min(widthDp, 420) * scale);
        final int h = Math.round(Math.min(heightDp, 260) * scale);
        final RemoteViews views = new RemoteViews(context.getPackageName(), R.layout.kx_music_widget);
        views.setImageViewBitmap(R.id.kx_music_widget_image, draw(w, h, scale, s));
        final Intent open = context.getPackageManager().getLaunchIntentForPackage(context.getPackageName());
        if (open != null) {
            open.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            views.setOnClickPendingIntent(R.id.kx_music_widget_root,
                    PendingIntent.getActivity(context, 7701, open, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE));
        }
        return views;
    }

    private static Bitmap draw(int w, int h, float dp, MusicStats.Snapshot s) {
        final Bitmap bitmap = Bitmap.createBitmap(Math.max(1, w), Math.max(1, h), Bitmap.Config.ARGB_8888);
        final Canvas c = new Canvas(bitmap);
        final int accent = KxTheme.accent() | 0xFF000000;
        final Paint bg = new Paint(Paint.ANTI_ALIAS_FLAG);
        switch (style()) {
            case 1:
                bg.setShader(new LinearGradient(0, 0, w, h, mix(accent, 0xFF000000, 0.75f), mix(accent, 0xFFFFFFFF, 0.85f), Shader.TileMode.CLAMP));
                break;
            case 2:
                bg.setColor(0xFF000000);
                break;
            case 3:
                bg.setColor(0x66000000);
                break;
            default:
                bg.setShader(new LinearGradient(0, 0, w, h, 0xFF1E1F22, mix(accent, 0xFF1E1F22, 0.45f), Shader.TileMode.CLAMP));
                break;
        }
        final RectF r = new RectF(0, 0, w, h);
        c.drawRoundRect(r, 22 * dp, 22 * dp, bg);

        final float pad = 14 * dp;
        final TextPaint p = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        p.setColor(0xB3FFFFFF);
        p.setTextSize(12 * dp);
        p.setTypeface(Typeface.DEFAULT_BOLD);
        c.drawText(t("kx7 · MUSIC TODAY", "kx7 · МУЗЫКА СЕГОДНЯ"), pad, pad + 12 * dp, p);

        final long today = s.listenedMs[MusicStats.PERIOD_TODAY];
        final long minutes = today / 60_000L;
        p.setColor(0xFFFFFFFF);
        p.setTextSize(Math.min(34 * dp, h * 0.3f));
        final String big = minutes >= 60 ? (minutes / 60) + t(" h ", " ч ") + (minutes % 60) + t(" min", " мин") : minutes + t(" min", " мин");
        final float bigY = pad + 12 * dp + 8 * dp + p.getTextSize();
        c.drawText(TextUtils.ellipsize(big, p, w - pad * 2, TextUtils.TruncateAt.END).toString(), pad, bigY, p);

        float y = bigY + 10 * dp;
        final int goal = KxGoals.goalMinutes();
        if (goal > 0 && y + 8 * dp < h - pad) {
            final float progress = Math.min(1f, today / (goal * 60_000f));
            final Paint track = new Paint(Paint.ANTI_ALIAS_FLAG);
            track.setColor(0x33FFFFFF);
            final RectF bar = new RectF(pad, y, w - pad, y + 7 * dp);
            c.drawRoundRect(bar, 4 * dp, 4 * dp, track);
            if (progress > 0) {
                track.setColor(style() == 1 ? 0xFFFFFFFF : accent);
                c.drawRoundRect(new RectF(bar.left, bar.top, bar.left + Math.max(bar.height(), bar.width() * progress), bar.bottom), 4 * dp, 4 * dp, track);
            }
            y = bar.bottom + 4 * dp;
        }

        p.setTypeface(Typeface.DEFAULT);
        p.setTextSize(12 * dp);
        p.setColor(0xCCFFFFFF);
        final StringBuilder line = new StringBuilder("🔥 ").append(s.streakDays);
        if (goal > 0) {
            line.append("  ·  🎯 ").append(Math.min(100, Math.round(today * 100f / (goal * 60_000f)))).append('%');
        }
        line.append("  ·  🏆 ").append(KxGoals.unlockedCount(s)).append('/').append(KxGoals.ACHIEVEMENTS.length);
        y += 14 * dp;
        if (y < h - 4 * dp) {
            c.drawText(TextUtils.ellipsize(line, p, w - pad * 2, TextUtils.TruncateAt.END).toString(), pad, y, p);
        }
        if (!s.top.isEmpty() && y + 18 * dp < h - 6 * dp) {
            final MusicStats.TopTrack top = s.top.get(0);
            final String title = TextUtils.isEmpty(top.title) ? "?" : top.title;
            final String text = "♪ " + title + (TextUtils.isEmpty(top.artist) ? "" : " — " + top.artist);
            y += 18 * dp;
            c.drawText(TextUtils.ellipsize(text, p, w - pad * 2, TextUtils.TruncateAt.END).toString(), pad, y, p);
        }
        // kx7: the last 7 days as small bars along the bottom when the widget is tall enough
        final float barsTop = y + 12 * dp;
        final float barsBottom = h - pad;
        if (barsBottom - barsTop >= 28 * dp) {
            long max = 1;
            for (long v : s.lastWeekMs) {
                max = Math.max(max, v);
            }
            final Paint barPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
            final float slot = (w - pad * 2) / 7f;
            final float barW = Math.min(18 * dp, slot * 0.55f);
            final float maxH = Math.min(60 * dp, barsBottom - barsTop);
            for (int i = 0; i < 7; i++) {
                final long v = s.lastWeekMs[i];
                final float bh = v <= 0 ? 3 * dp : Math.max(5 * dp, maxH * v / (float) max);
                final float cx = pad + slot * i + slot / 2f;
                barPaint.setColor(i == 6 ? (style() == 1 ? 0xFFFFFFFF : accent) : 0x66FFFFFF);
                c.drawRoundRect(new RectF(cx - barW / 2f, barsBottom - bh, cx + barW / 2f, barsBottom), 4 * dp, 4 * dp, barPaint);
            }
        }
        return bitmap;
    }

    private static int mix(int a, int b, float k) {
        final int ar = (a >> 16) & 0xFF, ag = (a >> 8) & 0xFF, ab = a & 0xFF;
        final int br = (b >> 16) & 0xFF, bg = (b >> 8) & 0xFF, bb = b & 0xFF;
        return 0xFF000000 | (Math.round(ar * k + br * (1 - k)) << 16) | (Math.round(ag * k + bg * (1 - k)) << 8) | Math.round(ab * k + bb * (1 - k));
    }
}
