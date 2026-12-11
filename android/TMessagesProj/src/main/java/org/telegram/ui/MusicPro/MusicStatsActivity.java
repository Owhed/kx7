package org.telegram.ui.MusicPro;

import static org.telegram.messenger.AndroidUtilities.dp;
import static org.telegram.messenger.musicpro.MusicProText.t;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.content.Context;
import android.content.DialogInterface;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Shader;
import android.net.Uri;
import android.text.TextPaint;
import android.text.TextUtils;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.core.content.FileProvider;

import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.ApplicationLoader;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.LocaleController;
import org.telegram.messenger.R;
import org.telegram.messenger.UserConfig;
import org.telegram.messenger.UserObject;
import org.telegram.messenger.musicpro.KxCloudSync;
import org.telegram.messenger.musicpro.MusicProText;
import org.telegram.messenger.musicpro.MusicStats;
import org.telegram.tgnet.TLRPC;
import org.telegram.ui.ActionBar.AlertDialog;
import org.telegram.ui.ActionBar.Theme;
import org.telegram.ui.Components.BulletinFactory;
import org.telegram.ui.Components.LayoutHelper;
import org.telegram.ui.Components.RecyclerListView;
import org.telegram.ui.Components.UItem;
import org.telegram.ui.Components.UniversalAdapter;
import org.telegram.ui.Components.UniversalFragment;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.Date;
import java.util.Locale;

/**
 * "Music stats" of the current account: listening time for today, this month, this year and all time,
 * the streak, the last 7 days, top artists and the top 10 tracks; sharing as a picture; backup and restore.
 */
public class MusicStatsActivity extends UniversalFragment {

    private static final int ID_HERO = 1;
    private static final int ID_CARDS = 2;
    private static final int ID_EMPTY = 3;
    private static final int ID_RESET = 4;
    private static final int ID_WEEK = 5;
    private static final int ID_SHARE = 6;
    private static final int ID_EXPORT = 7;
    private static final int ID_IMPORT = 8;
    private static final int ID_ARTIST = 50;
    private static final int ID_TRACK = 100;
    private static final int ID_APP_CARDS = 9;
    private static final int ID_APP_WEEK = 10;
    private static final int ID_SYNC = 11;
    private static final int ID_SYNC_TOGGLE = 12;

    private static final int[][] APP_GRADIENTS = {
            {0xFF26A69A, 0xFF4DD0E1},
            {0xFF5C6BC0, 0xFF42A5F5},
            {0xFFAB47BC, 0xFF7E57C2},
            {0xFFEC407A, 0xFFFF7043},
    };

    private static final int REQUEST_IMPORT = 77031;

    private static final int[][] CARD_GRADIENTS = {
            {0xFF3E8BFF, 0xFF27C3E8},
            {0xFFA05CFF, 0xFFF0559B},
            {0xFFFF8A3D, 0xFFF2493D},
            {0xFF20B26B, 0xFF16A3A0},
    };

    private final long owner = MusicStats.currentOwner();
    private int topPeriod = MusicStats.PERIOD_MONTH;
    private MusicStats.Snapshot snapshot;
    private String shownSignature = "";

    private HeroView heroView;
    private CardsView cardsView;
    private WeekView weekView;
    private CardsView appCardsView;
    private WeekView appWeekView;
    private boolean syncing;
    private TextView emptyView;
    private final Row[] trackRows = new Row[10];
    private final Row[] artistRows = new Row[5];

    private boolean visible;
    private final Runnable refreshRunnable = this::refresh;

    @Override
    protected boolean useSimpleActionBar() {
        return true;
    }

    @Override
    public View createView(Context context) {
        heroView = new HeroView(context);
        cardsView = new CardsView(context, false);
        weekView = new WeekView(context, false);
        appCardsView = new CardsView(context, true);
        appWeekView = new WeekView(context, true);
        emptyView = new TextView(context);
        emptyView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 15);
        emptyView.setGravity(Gravity.CENTER);
        emptyView.setPadding(dp(24), dp(28), dp(24), dp(28));
        emptyView.setText(t(
                "Nothing here yet. Play any track in the built-in player and it will show up within a second.",
                "Пока пусто. Включите любой трек во встроенном плеере, и он появится здесь через секунду."));
        for (int i = 0; i < trackRows.length; i++) {
            trackRows[i] = new Row(context);
        }
        for (int i = 0; i < artistRows.length; i++) {
            artistRows[i] = new Row(context);
        }

        setHasOwnBackground(true);
        fragmentView = super.createView(context);
        listView.setSections();
        listView.setSectionsDrawBackground(true);
        return fragmentView;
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
        return t("Statistics", "Статистика");
    }

    @Override
    public void onResume() {
        super.onResume();
        visible = true;
        refresh();
    }

    @Override
    public void onPause() {
        super.onPause();
        visible = false;
        AndroidUtilities.cancelRunOnUIThread(refreshRunnable);
    }

    @Override
    public void onFragmentDestroy() {
        visible = false;
        AndroidUtilities.cancelRunOnUIThread(refreshRunnable);
        super.onFragmentDestroy();
    }

    private String accountName() {
        final TLRPC.User user = UserConfig.getInstance(currentAccount).getCurrentUser();
        return user == null ? "" : UserObject.getUserName(user);
    }

    private void refresh() {
        AndroidUtilities.cancelRunOnUIThread(refreshRunnable);
        MusicStats.getInstance().load(owner, topPeriod, s -> {
            if (fragmentView == null || listView == null) {
                return;
            }
            if (s.topPeriod == topPeriod) {
                applySnapshot(s);
            }
            if (visible) {
                AndroidUtilities.runOnUIThread(refreshRunnable, 1000);
            }
        });
    }

    private void applySnapshot(MusicStats.Snapshot s) {
        snapshot = s;
        heroView.set(s);
        cardsView.set(s, topPeriod);
        weekView.set(s);
        appCardsView.set(s, -1);
        appWeekView.set(s);
        final StringBuilder signature = new StringBuilder().append(topPeriod).append('|');
        for (int i = 0; i < s.top.size() && i < trackRows.length; i++) {
            final MusicStats.TopTrack track = s.top.get(i);
            final String title = TextUtils.isEmpty(track.title) ? t("Unknown track", "Неизвестный трек") : track.title;
            final String artist = TextUtils.isEmpty(track.artist) ? t("Unknown artist", "Неизвестный исполнитель") : track.artist;
            trackRows[i].set(i + 1, title, artist + " · " + MusicProText.plays(track.plays), MusicProText.duration(track.listenedMs), i < s.top.size() - 1);
            signature.append(track.key).append('\n');
        }
        signature.append('|');
        for (int i = 0; i < s.topArtists.size() && i < artistRows.length; i++) {
            final MusicStats.TopArtist a = s.topArtists.get(i);
            artistRows[i].set(i + 1, a.name, MusicProText.tracks(a.tracks), MusicProText.duration(a.listenedMs), i < s.topArtists.size() - 1);
            signature.append(a.name).append('\n');
        }
        // Rows update in place every second; the list is rebuilt only when what it shows changes.
        if (!signature.toString().equals(shownSignature)) {
            shownSignature = signature.toString();
            listView.adapter.update(true);
        }
    }

    private static String periodName(int period) {
        switch (period) {
            case MusicStats.PERIOD_TODAY:
                return t("Today", "Сегодня");
            case MusicStats.PERIOD_MONTH:
                return t("This month", "За месяц");
            case MusicStats.PERIOD_YEAR:
                return t("This year", "За год");
            default:
                return t("All time", "За всё время");
        }
    }

    @Override
    protected void fillItems(ArrayList<UItem> items, UniversalAdapter adapter) {
        if (heroView == null) {
            return;
        }
        items.add(UItem.asCustom(ID_HERO, heroView));
        items.add(UItem.asCustom(ID_CARDS, cardsView));
        items.add(UItem.asShadow(t(
                "Statistics belong to the account you are signed in with: every account has its own. Only time while a track is actually playing counts; a play counts after 30 seconds. Tap a card to see its top lists.",
                "Статистика привязана к аккаунту, в который вы вошли: у каждого аккаунта своя. Считается только время, когда трек реально играет; прослушивание засчитывается через 30 секунд. Нажмите на карточку, чтобы увидеть её топы.")));

        items.add(UItem.asHeader(t("Last 7 days", "Последние 7 дней")));
        items.add(UItem.asCustom(ID_WEEK, weekView));
        items.add(UItem.asShadow(null));

        final int artists = snapshot == null ? 0 : Math.min(snapshot.topArtists.size(), artistRows.length);
        if (artists > 0) {
            items.add(UItem.asHeader(t("Top artists", "Топ исполнителей") + " · " + periodName(topPeriod)));
            for (int i = 0; i < artists; i++) {
                items.add(UItem.asCustom(ID_ARTIST + i, artistRows[i]));
            }
            items.add(UItem.asShadow(null));
        }

        items.add(UItem.asHeader(t("Top 10", "Топ-10") + " · " + periodName(topPeriod)));
        final int count = snapshot == null ? 0 : Math.min(snapshot.top.size(), trackRows.length);
        if (count == 0) {
            items.add(UItem.asCustom(ID_EMPTY, emptyView));
        } else {
            for (int i = 0; i < count; i++) {
                items.add(UItem.asCustom(ID_TRACK + i, trackRows[i]));
            }
        }
        items.add(UItem.asShadow(null));

        items.add(UItem.asHeader(t("Time in kx7", "Время в kx7")));
        items.add(UItem.asCustom(ID_APP_CARDS, appCardsView));
        items.add(UItem.asCustom(ID_APP_WEEK, appWeekView));
        items.add(UItem.asShadow(t(
                "Counted while kx7 is open on the screen, separately for every account.",
                "Считается, пока kx7 открыт на экране, отдельно для каждого аккаунта.")));

        items.add(UItem.asHeader(t("Account", "Аккаунт")));
        items.add(UItem.asCheck(ID_SYNC_TOGGLE, t("Keep statistics in the account", "Хранить статистику в аккаунте")).setChecked(KxCloudSync.isEnabled()));
        final long last = KxCloudSync.lastUpload(owner);
        items.add(UItem.asButton(ID_SYNC, R.drawable.msg_retry, t("Sync now", "Синхронизировать сейчас"),
                syncing ? t("Syncing…", "Идёт…") : last == 0 ? t("Never", "Ещё не было")
                        : LocaleController.formatDateAudio(last / 1000, true)));
        items.add(UItem.asShadow(t(
                "Statistics are saved as a file in Saved Messages (tagged #kx7sync) and come back automatically on any phone or iPhone with kx7 after you sign in. Do not delete that message.",
                "Статистика сохраняется файлом в «Избранном» (с меткой #kx7sync) и сама возвращается на любом телефоне или iPhone с kx7 после входа в аккаунт. Не удаляйте это сообщение.")));

        items.add(UItem.asButton(ID_SHARE, R.drawable.msg_share, t("Share as a picture", "Поделиться картинкой")));
        items.add(UItem.asButton(ID_EXPORT, R.drawable.msg_saved, t("Save a backup", "Сохранить резервную копию")));
        items.add(UItem.asButton(ID_IMPORT, R.drawable.msg_download, t("Restore from a backup", "Восстановить из копии")));
        items.add(UItem.asShadow(t(
                "A backup is a small file. Send it to Saved Messages, and on another phone restore it after signing in to the same account.",
                "Резервная копия — это небольшой файл. Отправьте его в «Избранное», а на другом телефоне после входа в тот же аккаунт восстановите из него.")));
        items.add(UItem.asButton(ID_RESET, R.drawable.msg_delete, t("Reset statistics", "Сбросить статистику")).red());
        items.add(UItem.asShadow(null));
    }

    @Override
    protected void onClick(UItem item, View view, int position, float x, float y) {
        switch (item.id) {
            case ID_RESET:
                confirmReset();
                break;
            case ID_SHARE:
                shareAsPicture();
                break;
            case ID_SYNC_TOGGLE:
                KxCloudSync.setEnabled(!KxCloudSync.isEnabled());
                listView.adapter.update(true);
                break;
            case ID_SYNC:
                if (syncing) {
                    break;
                }
                syncing = true;
                listView.adapter.update(true);
                KxCloudSync.syncNow(result -> {
                    syncing = false;
                    if (fragmentView == null) {
                        return;
                    }
                    BulletinFactory.of(this).createSimpleBulletin(R.raw.done, result).show();
                    shownSignature = "";
                    listView.adapter.update(true);
                    refresh();
                });
                break;
            case ID_EXPORT:
                exportBackup();
                break;
            case ID_IMPORT:
                try {
                    final Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT);
                    intent.addCategory(Intent.CATEGORY_OPENABLE);
                    intent.setType("*/*");
                    startActivityForResult(intent, REQUEST_IMPORT);
                } catch (Exception e) {
                    FileLog.e(e);
                }
                break;
        }
    }

    @Override
    protected boolean onLongClick(UItem item, View view, int position, float x, float y) {
        return false;
    }

    private void confirmReset() {
        final AlertDialog dialog = new AlertDialog.Builder(getContext(), getResourceProvider())
                .setTitle(t("Reset statistics?", "Сбросить статистику?"))
                .setMessage(t("All listening time and the top lists of this account will be deleted. This cannot be undone.",
                        "Всё время прослушивания и топы этого аккаунта будут удалены. Отменить это нельзя."))
                .setPositiveButton(t("Reset", "Сбросить"), (d, w) -> MusicStats.getInstance().reset(owner, () -> {
                    shownSignature = "";
                    refresh();
                }))
                .setNegativeButton(LocaleController.getString(R.string.Cancel), null)
                .create();
        showDialog(dialog);
        final View button = dialog.getButton(DialogInterface.BUTTON_POSITIVE);
        if (button instanceof TextView) {
            ((TextView) button).setTextColor(getThemedColor(Theme.key_text_RedRegular));
        }
    }

    private File shareDir() {
        // files/cache is exposed by the app's FileProvider (xml/provider_paths)
        final File dir = new File(ApplicationLoader.applicationContext.getFilesDir(), "cache");
        dir.mkdirs();
        return dir;
    }

    private void shareFile(File file, String mime) {
        final Activity activity = getParentActivity();
        if (activity == null) {
            return;
        }
        final Uri uri = FileProvider.getUriForFile(activity, ApplicationLoader.getApplicationId() + ".provider", file);
        final Intent intent = new Intent(Intent.ACTION_SEND);
        intent.setType(mime);
        intent.putExtra(Intent.EXTRA_STREAM, uri);
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        activity.startActivity(Intent.createChooser(intent, null));
    }

    private void exportBackup() {
        MusicStats.getInstance().export(owner, json -> {
            if (json == null) {
                BulletinFactory.of(this).createSimpleBulletin(R.raw.error, t("Could not create the backup.", "Не удалось создать копию.")).show();
                return;
            }
            try {
                final String date = new SimpleDateFormat("yyyy-MM-dd", Locale.US).format(new Date());
                final File file = new File(shareDir(), "kx7-music-stats-" + date + ".json");
                try (FileOutputStream out = new FileOutputStream(file)) {
                    out.write(json.getBytes("UTF-8"));
                }
                shareFile(file, "application/json");
            } catch (Exception e) {
                FileLog.e(e);
            }
        });
    }

    @Override
    public void onActivityResultFragment(int requestCode, int resultCode, Intent data) {
        if (requestCode != REQUEST_IMPORT || resultCode != Activity.RESULT_OK || data == null || data.getData() == null) {
            return;
        }
        try (InputStream in = ApplicationLoader.applicationContext.getContentResolver().openInputStream(data.getData())) {
            final ByteArrayOutputStream out = new ByteArrayOutputStream();
            final byte[] buf = new byte[16384];
            int n;
            while (in != null && (n = in.read(buf)) > 0 && out.size() < 32 * 1024 * 1024) {
                out.write(buf, 0, n);
            }
            MusicStats.getInstance().importBackup(owner, out.toString("UTF-8"), rows -> {
                if (rows < 0) {
                    BulletinFactory.of(this).createSimpleBulletin(R.raw.error, t("This is not a statistics backup.", "Это не резервная копия статистики.")).show();
                } else {
                    BulletinFactory.of(this).createSimpleBulletin(R.raw.done, t("Statistics restored", "Статистика восстановлена")).show();
                    shownSignature = "";
                    refresh();
                }
            });
        } catch (Exception e) {
            FileLog.e(e);
        }
    }

    /** A 1080x1350 card: total, streak and the top 3, ready to post anywhere. */
    private void shareAsPicture() {
        if (snapshot == null) {
            return;
        }
        try {
            final int w = 1080, h = 1350;
            final Bitmap bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
            final Canvas c = new Canvas(bitmap);
            final Paint bg = new Paint(Paint.ANTI_ALIAS_FLAG);
            bg.setShader(new LinearGradient(0, 0, w, h, 0xFF4B3FE8, 0xFFD2449A, Shader.TileMode.CLAMP));
            c.drawRect(0, 0, w, h, bg);

            final TextPaint p = new TextPaint(Paint.ANTI_ALIAS_FLAG);
            p.setColor(0xFFFFFFFF);
            p.setTypeface(AndroidUtilities.bold());
            p.setTextSize(54);
            c.drawText(t("My music · ", "Моя музыка · ") + periodName(topPeriod), 80, 150, p);
            p.setTextSize(170);
            c.drawText(MusicProText.hoursDecimal(snapshot.listenedMs[topPeriod]) + t(" h", " ч"), 80, 360, p);
            p.setTypeface(null);
            p.setTextSize(46);
            p.setColor(0xDDFFFFFF);
            c.drawText(MusicProText.tracks(snapshot.trackCount[topPeriod]) + " · " + MusicProText.plays(snapshot.plays[topPeriod]), 80, 440, p);
            c.drawText(t("Streak: ", "Дней подряд: ") + snapshot.streakDays, 80, 510, p);

            float y = 650;
            p.setTypeface(AndroidUtilities.bold());
            p.setColor(0xFFFFFFFF);
            p.setTextSize(52);
            c.drawText(t("Top tracks", "Топ треков"), 80, y, p);
            y += 30;
            final Paint card = new Paint(Paint.ANTI_ALIAS_FLAG);
            card.setColor(0x26FFFFFF);
            for (int i = 0; i < Math.min(3, snapshot.top.size()); i++) {
                final MusicStats.TopTrack track = snapshot.top.get(i);
                final RectF r = new RectF(60, y + 20, w - 60, y + 180);
                c.drawRoundRect(r, 36, 36, card);
                p.setTypeface(AndroidUtilities.bold());
                p.setTextSize(48);
                p.setColor(0xFFFFFFFF);
                c.drawText(String.valueOf(i + 1), 100, y + 120, p);
                final String title = TextUtils.isEmpty(track.title) ? "?" : track.title;
                c.drawText(TextUtils.ellipsize(title, p, w - 420, TextUtils.TruncateAt.END).toString(), 170, y + 90, p);
                p.setTypeface(null);
                p.setTextSize(38);
                p.setColor(0xCCFFFFFF);
                final String artist = TextUtils.isEmpty(track.artist) ? "" : track.artist;
                c.drawText(TextUtils.ellipsize(artist, p, w - 420, TextUtils.TruncateAt.END).toString(), 170, y + 145, p);
                final String time = MusicProText.duration(track.listenedMs);
                c.drawText(time, w - 100 - p.measureText(time), y + 120, p);
                y += 190;
            }
            p.setTextSize(36);
            p.setColor(0xAAFFFFFF);
            c.drawText("kx7", 80, h - 70, p);

            final File file = new File(shareDir(), "music-stats.png");
            try (FileOutputStream out = new FileOutputStream(file)) {
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, out);
            }
            bitmap.recycle();
            shareFile(file, "image/png");
        } catch (Exception e) {
            FileLog.e(e);
        }
    }

    private void selectPeriod(int period) {
        if (period == topPeriod) {
            return;
        }
        topPeriod = period;
        shownSignature = "";
        if (snapshot != null) {
            cardsView.set(snapshot, topPeriod);
        }
        refresh();
    }

    /** Big all-time number on top, with the account, streak and plays. */
    private class HeroView extends FrameLayout {
        private final TextView labelView;
        private final TextView valueView;
        private final TextView captionView;
        private final Paint bgPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF rect = new RectF();

        HeroView(Context context) {
            super(context);
            setWillNotDraw(false);
            final LinearLayout column = new LinearLayout(context);
            column.setOrientation(LinearLayout.VERTICAL);

            labelView = new TextView(context);
            labelView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 14);
            labelView.setTextColor(0xD9FFFFFF);
            labelView.setSingleLine();
            labelView.setEllipsize(TextUtils.TruncateAt.END);
            column.addView(labelView);

            valueView = new TextView(context);
            valueView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 40);
            valueView.setTypeface(AndroidUtilities.bold());
            valueView.setTextColor(0xFFFFFFFF);
            column.addView(valueView, LayoutHelper.createLinear(LayoutHelper.WRAP_CONTENT, LayoutHelper.WRAP_CONTENT, 0, 2, 0, 0));

            captionView = new TextView(context);
            captionView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 14);
            captionView.setTextColor(0xD9FFFFFF);
            column.addView(captionView);

            addView(column, LayoutHelper.createFrame(LayoutHelper.MATCH_PARENT, LayoutHelper.WRAP_CONTENT, Gravity.CENTER_VERTICAL, 34, 22, 34, 22));
        }

        void set(MusicStats.Snapshot s) {
            final String name = accountName();
            labelView.setText(TextUtils.isEmpty(name) ? t("Listened in total", "Всего прослушано") : t("Listened in total · ", "Всего прослушано · ") + name);
            valueView.setText(MusicProText.hoursDecimal(s.listenedMs[MusicStats.PERIOD_ALL]) + t(" h", " ч"));
            captionView.setText(MusicProText.duration(s.listenedMs[MusicStats.PERIOD_ALL]) + " · " + MusicProText.tracks(s.trackCount[MusicStats.PERIOD_ALL])
                    + "\n🔥 " + t("Streak: ", "Дней подряд: ") + s.streakDays + " · " + MusicProText.plays(s.plays[MusicStats.PERIOD_ALL]));
        }

        @Override
        protected void onSizeChanged(int w, int h, int oldw, int oldh) {
            super.onSizeChanged(w, h, oldw, oldh);
            bgPaint.setShader(new LinearGradient(0, 0, w, h, 0xFF5B5BF0, 0xFFB44CE8, Shader.TileMode.CLAMP));
        }

        @Override
        protected void onDraw(Canvas canvas) {
            rect.set(dp(14), dp(10), getWidth() - dp(14), getHeight() - dp(10));
            canvas.drawRoundRect(rect, dp(18), dp(18), bgPaint);
            super.onDraw(canvas);
        }
    }

    /** 2x2 cards: today, month, year, all time. Tapping one picks the period of the top lists. */
    private class CardsView extends View {
        private final Paint cardPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint strokePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint labelPaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint valuePaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint subPaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final RectF[] rects = {new RectF(), new RectF(), new RectF(), new RectF()};
        private final LinearGradient[] gradients = new LinearGradient[4];
        private final long[] ms = new long[4];
        private final int[] tracks = new int[4];
        private int selected = MusicStats.PERIOD_MONTH;
        private final boolean appTime;

        CardsView(Context context, boolean appTime) {
            super(context);
            this.appTime = appTime;
            labelPaint.setTextSize(dp(13));
            labelPaint.setColor(0xE6FFFFFF);
            valuePaint.setTextSize(dp(22));
            valuePaint.setTypeface(AndroidUtilities.bold());
            valuePaint.setColor(0xFFFFFFFF);
            subPaint.setTextSize(dp(12));
            subPaint.setColor(0xCCFFFFFF);
            strokePaint.setStyle(Paint.Style.STROKE);
            strokePaint.setStrokeWidth(dp(2.5f));
            strokePaint.setColor(0xFFFFFFFF);
        }

        void set(MusicStats.Snapshot s, int selectedPeriod) {
            System.arraycopy(appTime ? s.appMs : s.listenedMs, 0, ms, 0, 4);
            System.arraycopy(s.trackCount, 0, tracks, 0, 4);
            selected = selectedPeriod;
            invalidate();
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            setMeasuredDimension(MeasureSpec.getSize(widthMeasureSpec), dp(10 + 92 + 10 + 92 + 10));
        }

        @Override
        protected void onSizeChanged(int w, int h, int oldw, int oldh) {
            super.onSizeChanged(w, h, oldw, oldh);
            final float gap = dp(10);
            final float side = dp(14);
            final float cardW = (w - side * 2 - gap) / 2f;
            final float cardH = dp(92);
            for (int i = 0; i < 4; i++) {
                final float left = side + (i % 2) * (cardW + gap);
                final float top = gap + (i / 2) * (cardH + gap);
                rects[i].set(left, top, left + cardW, top + cardH);
                gradients[i] = new LinearGradient(rects[i].left, rects[i].top, rects[i].right, rects[i].bottom,
                        (appTime ? APP_GRADIENTS : CARD_GRADIENTS)[i][0], (appTime ? APP_GRADIENTS : CARD_GRADIENTS)[i][1], Shader.TileMode.CLAMP);
            }
        }

        @Override
        protected void onDraw(Canvas canvas) {
            for (int i = 0; i < 4; i++) {
                final RectF r = rects[i];
                if (gradients[i] == null) {
                    continue;
                }
                cardPaint.setShader(gradients[i]);
                canvas.drawRoundRect(r, dp(16), dp(16), cardPaint);
                if (i == selected) {
                    final float inset = strokePaint.getStrokeWidth() / 2f + dp(2);
                    canvas.drawRoundRect(r.left + inset, r.top + inset, r.right - inset, r.bottom - inset, dp(14), dp(14), strokePaint);
                }
                final float x = r.left + dp(14);
                final float maxW = r.width() - dp(28);
                canvas.drawText(ellipsize(periodName(i), labelPaint, maxW), x, r.top + dp(26), labelPaint);
                canvas.drawText(ellipsize(MusicProText.duration(ms[i]), valuePaint, maxW), x, r.top + dp(56), valuePaint);
                canvas.drawText(ellipsize(appTime ? MusicProText.hoursDecimal(ms[i]) + t(" h in the app", " ч в приложении") : MusicProText.tracks(tracks[i]), subPaint, maxW), x, r.top + dp(78), subPaint);
            }
        }

        private String ellipsize(String s, TextPaint paint, float width) {
            return TextUtils.ellipsize(s, paint, width, TextUtils.TruncateAt.END).toString();
        }

        @SuppressLint("ClickableViewAccessibility")
        @Override
        public boolean onTouchEvent(MotionEvent event) {
            if (appTime) {
                return super.onTouchEvent(event);
            }
            if (event.getAction() == MotionEvent.ACTION_DOWN) {
                return true;
            }
            if (event.getAction() == MotionEvent.ACTION_UP) {
                for (int i = 0; i < 4; i++) {
                    if (rects[i].contains(event.getX(), event.getY())) {
                        selectPeriod(i);
                        return true;
                    }
                }
            }
            return super.onTouchEvent(event);
        }
    }

    /** Bars for the last 7 days, today on the right. */
    private class WeekView extends View {
        private final Paint barPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint labelPaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint valuePaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final long[] ms = new long[7];
        private final int[] days = new int[7];
        private final RectF r = new RectF();
        private final boolean appTime;

        WeekView(Context context, boolean appTime) {
            super(context);
            this.appTime = appTime;
            labelPaint.setTextSize(dp(12));
            labelPaint.setTextAlign(Paint.Align.CENTER);
            valuePaint.setTextSize(dp(11));
            valuePaint.setTextAlign(Paint.Align.CENTER);
        }

        void set(MusicStats.Snapshot s) {
            System.arraycopy(appTime ? s.appLastWeekMs : s.lastWeekMs, 0, ms, 0, 7);
            System.arraycopy(s.lastWeekDays, 0, days, 0, 7);
            invalidate();
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            setMeasuredDimension(MeasureSpec.getSize(widthMeasureSpec), dp(150));
        }

        @Override
        protected void onDraw(Canvas canvas) {
            long max = 1;
            for (long v : ms) {
                max = Math.max(max, v);
            }
            labelPaint.setColor(getThemedColor(Theme.key_windowBackgroundWhiteGrayText));
            valuePaint.setColor(getThemedColor(Theme.key_windowBackgroundWhiteGrayText));
            final float side = dp(20);
            final float slot = (getWidth() - side * 2) / 7f;
            final float barW = Math.min(dp(26), slot * 0.6f);
            final float bottom = getHeight() - dp(26);
            final float maxH = bottom - dp(24);
            final String[] names = new java.text.DateFormatSymbols(MusicProText.isRussian() ? new Locale("ru") : Locale.ENGLISH).getShortWeekdays();
            for (int i = 0; i < 7; i++) {
                final float cx = side + slot * i + slot / 2f;
                final float hgt = ms[i] <= 0 ? dp(3) : Math.max(dp(6), maxH * ms[i] / (float) max);
                r.set(cx - barW / 2f, bottom - hgt, cx + barW / 2f, bottom);
                final int[][] palette = appTime ? APP_GRADIENTS : CARD_GRADIENTS;
                barPaint.setColor(i == 6 ? palette[1][0] : palette[0][0]);
                barPaint.setAlpha(ms[i] <= 0 ? 60 : 255);
                canvas.drawRoundRect(r, dp(6), dp(6), barPaint);
                if (ms[i] > 0) {
                    final long minutes = Math.max(1, ms[i] / 60000);
                    canvas.drawText(minutes >= 60 ? (minutes / 60) + t("h", "ч") : minutes + t("m", "м"), cx, bottom - hgt - dp(5), valuePaint);
                }
                final String dayName = days[i] > 0 && days[i] < names.length ? names[days[i]] : "";
                canvas.drawText(i == 6 ? t("today", "сег.") : dayName, cx, getHeight() - dp(8), labelPaint);
            }
        }
    }

    /** One line of a top list: rank, title and subtitle, time on the right. */
    private class Row extends LinearLayout {
        private final TextView rankView;
        private final TextView titleView;
        private final TextView subtitleView;
        private final TextView timeView;
        private final Paint dividerPaint = new Paint();
        private boolean divider;

        Row(Context context) {
            super(context);
            setOrientation(HORIZONTAL);
            setGravity(Gravity.CENTER_VERTICAL);
            setWillNotDraw(false);
            setPadding(dp(18), dp(10), dp(18), dp(10));

            rankView = new TextView(context);
            rankView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 17);
            rankView.setTypeface(AndroidUtilities.bold());
            rankView.setGravity(Gravity.CENTER);
            addView(rankView, LayoutHelper.createLinear(34, LayoutHelper.WRAP_CONTENT));

            final LinearLayout column = new LinearLayout(context);
            column.setOrientation(VERTICAL);
            titleView = new TextView(context);
            titleView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 16);
            titleView.setSingleLine();
            titleView.setEllipsize(TextUtils.TruncateAt.END);
            column.addView(titleView);
            subtitleView = new TextView(context);
            subtitleView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 13);
            subtitleView.setSingleLine();
            subtitleView.setEllipsize(TextUtils.TruncateAt.END);
            column.addView(subtitleView, LayoutHelper.createLinear(LayoutHelper.WRAP_CONTENT, LayoutHelper.WRAP_CONTENT, 0, 2, 0, 0));
            addView(column, LayoutHelper.createLinear(0, LayoutHelper.WRAP_CONTENT, 1f, 8, 0, 8, 0));

            timeView = new TextView(context);
            timeView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 14);
            timeView.setTypeface(AndroidUtilities.bold());
            addView(timeView, LayoutHelper.createLinear(LayoutHelper.WRAP_CONTENT, LayoutHelper.WRAP_CONTENT));
        }

        void set(int rank, String title, String subtitle, String time, boolean divider) {
            this.divider = divider;
            rankView.setText(String.valueOf(rank));
            rankView.setTextColor(rank <= 3 ? CARD_GRADIENTS[rank - 1][0] : getThemedColor(Theme.key_windowBackgroundWhiteGrayText));
            titleView.setText(title);
            titleView.setTextColor(getThemedColor(Theme.key_windowBackgroundWhiteBlackText));
            subtitleView.setText(subtitle);
            subtitleView.setTextColor(getThemedColor(Theme.key_windowBackgroundWhiteGrayText));
            timeView.setText(time);
            timeView.setTextColor(getThemedColor(Theme.key_windowBackgroundWhiteBlueText4));
            dividerPaint.setColor(getThemedColor(Theme.key_divider));
            invalidate();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            super.onDraw(canvas);
            if (divider) {
                canvas.drawRect(dp(60), getHeight() - Math.max(1, dp(0.5f)), getWidth(), getHeight(), dividerPaint);
            }
        }
    }
}
