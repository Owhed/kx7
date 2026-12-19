package org.telegram.ui.MusicPro;

import static org.telegram.messenger.AndroidUtilities.dp;
import static org.telegram.messenger.musicpro.MusicProText.t;

import android.app.DownloadManager;
import android.content.Context;
import android.graphics.PorterDuff;
import android.graphics.PorterDuffColorFilter;
import android.net.Uri;
import android.os.Environment;
import android.text.InputType;
import android.text.TextUtils;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.View;
import android.view.inputmethod.EditorInfo;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.ApplicationLoader;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.R;
import org.telegram.messenger.musicpro.InternetMusic;
import org.telegram.messenger.musicpro.InternetPlayer;
import org.telegram.ui.ActionBar.Theme;
import org.telegram.ui.Components.BackupImageView;
import org.telegram.ui.Components.BulletinFactory;
import org.telegram.ui.Components.LayoutHelper;
import org.telegram.ui.Components.RecyclerListView;
import org.telegram.ui.Components.UItem;
import org.telegram.ui.Components.UniversalAdapter;
import org.telegram.ui.Components.UniversalFragment;

import java.util.ArrayList;
import java.util.Locale;

/** Search music on the internet (Audius, ccMixter, Internet Archive, Apple Music previews), listen, and download what may be downloaded. */
public class InternetMusicActivity extends UniversalFragment implements InternetPlayer.Listener {

    private static final int ID_SEARCH = 1;
    private static final int ID_STATUS = 2;
    private static final int ID_EXTERNAL = 3;
    private static final int ID_BOT = 4;
    private static final int ID_ROW = 1000;

    private LinearLayout searchBar;
    private EditText searchField;
    private TextView statusView;
    private LinearLayout externalBar;
    private View botButton;
    private final ArrayList<ResultRow> rows = new ArrayList<>();
    private boolean loading;
    private String lastQuery;
    private int searchToken;

    @Override
    protected boolean useSimpleActionBar() {
        return true;
    }

    @Override
    public View createView(Context context) {
        searchBar = new LinearLayout(context);
        searchBar.setOrientation(LinearLayout.HORIZONTAL);
        searchBar.setGravity(Gravity.CENTER_VERTICAL);
        searchBar.setPadding(dp(16), dp(8), dp(8), dp(8));

        searchField = new EditText(context);
        searchField.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 17);
        searchField.setSingleLine(true);
        searchField.setInputType(InputType.TYPE_CLASS_TEXT);
        searchField.setImeOptions(EditorInfo.IME_ACTION_SEARCH | EditorInfo.IME_FLAG_NO_EXTRACT_UI);
        searchField.setHint(t("Artist or song", "Исполнитель или песня"));
        searchField.setTextColor(getThemedColor(Theme.key_windowBackgroundWhiteBlackText));
        searchField.setHintTextColor(getThemedColor(Theme.key_windowBackgroundWhiteHintText));
        searchField.setBackground(null);
        searchField.setOnEditorActionListener((v, actionId, event) -> {
            if (actionId == EditorInfo.IME_ACTION_SEARCH || event != null && event.getKeyCode() == KeyEvent.KEYCODE_ENTER) {
                runSearch();
                return true;
            }
            return false;
        });
        searchBar.addView(searchField, LayoutHelper.createLinear(0, LayoutHelper.WRAP_CONTENT, 1f));

        final ImageView searchButton = new ImageView(context);
        searchButton.setImageResource(R.drawable.msg_search);
        searchButton.setScaleType(ImageView.ScaleType.CENTER);
        searchButton.setColorFilter(new PorterDuffColorFilter(getThemedColor(Theme.key_windowBackgroundWhiteBlueText4), PorterDuff.Mode.SRC_IN));
        searchButton.setBackground(Theme.createSelectorDrawable(getThemedColor(Theme.key_listSelector), Theme.RIPPLE_MASK_CIRCLE_20DP));
        searchButton.setOnClickListener(v -> runSearch());
        searchBar.addView(searchButton, LayoutHelper.createLinear(44, 44));

        statusView = new TextView(context);
        statusView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 14);
        statusView.setGravity(Gravity.CENTER);
        statusView.setPadding(dp(24), dp(24), dp(24), dp(24));
        statusView.setTextColor(getThemedColor(Theme.key_windowBackgroundWhiteGrayText));
        statusView.setText(t(
                "Type an artist or a song. The button above sends it to @" + InternetMusic.musicBot() + ". Full tracks come from Audius, ccMixter and the Internet Archive (free to download where the author allows it); Apple Music gives 30-second previews. Below the results you can open the same search in Spotify, Yandex Music, YouTube Music, VK and others.",
                "Введите исполнителя или песню. Кнопка выше отправит запрос в @" + InternetMusic.musicBot() + ". Полные треки — из Audius, ccMixter и Internet Archive (их можно скачать, если автор разрешил). Из Apple Music — отрывки по 30 секунд. Под результатами можно открыть тот же поиск в Spotify, Яндекс Музыке, YouTube Music, VK и других."));

        botButton = buildBotButton(context);

        setHasOwnBackground(true);
        fragmentView = super.createView(context);
        listView.setSections();
        listView.setSectionsDrawBackground(true);
        InternetPlayer.getInstance().setListener(this);
        AndroidUtilities.runOnUIThread(() -> {
            searchField.requestFocus();
            AndroidUtilities.showKeyboard(searchField);
        }, 300);
        return fragmentView;
    }

    @Override
    public void onFragmentDestroy() {
        if (InternetPlayer.getInstance() != null) {
            InternetPlayer.getInstance().setListener(null);
            InternetPlayer.getInstance().stop();
        }
        super.onFragmentDestroy();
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
        return t("Music from the internet", "Музыка из интернета");
    }

    @Override
    public void onStateChanged() {
        for (ResultRow row : rows) {
            row.updateState();
        }
    }

    /** Chips that open the same search in other streaming services (their app or site). */
    private void buildExternalBar(String query) {
        final Context context = getContext();
        if (context == null) {
            return;
        }
        externalBar = new LinearLayout(context);
        externalBar.setOrientation(LinearLayout.VERTICAL);
        externalBar.setPadding(dp(16), dp(10), dp(16), dp(12));
        final TextView header = new TextView(context);
        header.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 14);
        header.setTextColor(getThemedColor(Theme.key_windowBackgroundWhiteBlueHeader));
        header.setText(t("Find in other services", "Найти в других сервисах"));
        externalBar.addView(header);
        final android.widget.HorizontalScrollView scroll = new android.widget.HorizontalScrollView(context);
        scroll.setHorizontalScrollBarEnabled(false);
        final LinearLayout chips = new LinearLayout(context);
        chips.setOrientation(LinearLayout.HORIZONTAL);
        for (String[] link : InternetMusic.externalSearchLinks(query)) {
            final TextView chip = new TextView(context);
            chip.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 14);
            chip.setTextColor(getThemedColor(Theme.key_windowBackgroundWhiteBlackText));
            chip.setGravity(Gravity.CENTER);
            chip.setPadding(dp(14), 0, dp(14), 0);
            chip.setText(link[0]);
            chip.setBackground(Theme.createSimpleSelectorRoundRectDrawable(dp(16), getThemedColor(Theme.key_windowBackgroundGray), getThemedColor(Theme.key_listSelector)));
            chip.setOnClickListener(v -> openUrl(link[1]));
            chips.addView(chip, LayoutHelper.createLinear(LayoutHelper.WRAP_CONTENT, 32, 0, 0, 8, 0));
        }
        scroll.addView(chips);
        externalBar.addView(scroll, LayoutHelper.createLinear(LayoutHelper.MATCH_PARENT, LayoutHelper.WRAP_CONTENT, 0, 8, 0, 0));
    }

    /** "Search in @owhedsavebot": the same query goes to the bot as a message, and its chat opens with the answer. */
    private View buildBotButton(Context context) {
        final LinearLayout button = new LinearLayout(context);
        button.setOrientation(LinearLayout.HORIZONTAL);
        button.setGravity(Gravity.CENTER_VERTICAL);
        button.setPadding(dp(16), dp(10), dp(16), dp(10));
        button.setBackground(Theme.createSelectorDrawable(getThemedColor(Theme.key_listSelector), Theme.RIPPLE_MASK_ALL));

        final ImageView icon = new ImageView(context);
        icon.setImageResource(R.drawable.msg_bot);
        icon.setScaleType(ImageView.ScaleType.CENTER);
        icon.setColorFilter(new PorterDuffColorFilter(getThemedColor(Theme.key_windowBackgroundWhiteBlueText4), PorterDuff.Mode.SRC_IN));
        button.addView(icon, LayoutHelper.createLinear(28, 28));

        final LinearLayout texts = new LinearLayout(context);
        texts.setOrientation(LinearLayout.VERTICAL);
        final TextView title = new TextView(context);
        title.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 16);
        title.setSingleLine();
        title.setTextColor(getThemedColor(Theme.key_windowBackgroundWhiteBlueText4));
        title.setText(t("Search in @", "Искать в @") + InternetMusic.musicBot());
        texts.addView(title);
        final TextView subtitle = new TextView(context);
        subtitle.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 13);
        subtitle.setTextColor(getThemedColor(Theme.key_windowBackgroundWhiteGrayText));
        subtitle.setText(t("Sends the query to the bot and opens its chat", "Отправит запрос боту и откроет чат с ним"));
        texts.addView(subtitle, LayoutHelper.createLinear(LayoutHelper.WRAP_CONTENT, LayoutHelper.WRAP_CONTENT, 0, 2, 0, 0));
        button.addView(texts, LayoutHelper.createLinear(0, LayoutHelper.WRAP_CONTENT, 1f, 14, 0, 0, 0));

        button.setOnClickListener(v -> searchInBot());
        return button;
    }

    private void searchInBot() {
        final String query = searchField.getText().toString().trim();
        if (query.isEmpty()) {
            searchField.requestFocus();
            AndroidUtilities.showKeyboard(searchField);
            return;
        }
        AndroidUtilities.hideKeyboard(searchField);
        final String bot = InternetMusic.musicBot();
        getMessagesController().getUserNameResolver().resolve(bot, peerId -> {
            if (getParentActivity() == null) {
                return;
            }
            if (peerId == null || peerId <= 0) {
                BulletinFactory.of(this).createSimpleBulletin(R.raw.error, t("Could not find @", "Не удалось найти @") + bot).show();
                return;
            }
            if (getMessagesController().blockePeers.indexOfKey(peerId) >= 0) {
                getMessagesController().unblockPeer(peerId);
            }
            final android.os.Bundle args = new android.os.Bundle();
            args.putLong("user_id", peerId);
            presentFragment(new org.telegram.ui.ChatActivity(args));
            getSendMessagesHelper().sendMessage(org.telegram.messenger.SendMessagesHelper.SendMessageParams.of(query, peerId));
        });
    }

    private void openUrl(String url) {
        try {
            final android.content.Intent intent = new android.content.Intent(android.content.Intent.ACTION_VIEW, Uri.parse(url));
            intent.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK);
            getParentActivity().startActivity(intent);
        } catch (Exception e) {
            FileLog.e(e);
            org.telegram.messenger.browser.Browser.openUrl(getParentActivity(), url);
        }
    }

    private void runSearch() {
        final String query = searchField.getText().toString().trim();
        if (query.isEmpty() || loading && query.equals(lastQuery)) {
            return;
        }
        AndroidUtilities.hideKeyboard(searchField);
        lastQuery = query;
        loading = true;
        final int token = ++searchToken;
        rows.clear();
        buildExternalBar(query);
        statusView.setText(t("Searching…", "Ищу…"));
        listView.adapter.update(true);
        InternetMusic.search(query, result -> {
            if (token != searchToken || getContext() == null) {
                return;
            }
            loading = false;
            rows.clear();
            if (result == null) {
                statusView.setText(t("No connection to the music services. Check the internet and try again.", "Нет связи с музыкальными сервисами. Проверьте интернет и повторите."));
            } else if (result.isEmpty()) {
                statusView.setText(t("Nothing found.", "Ничего не найдено."));
            } else {
                for (InternetMusic.Track track : result) {
                    rows.add(new ResultRow(getContext(), track));
                }
            }
            listView.adapter.update(true);
        });
    }

    @Override
    protected void fillItems(ArrayList<UItem> items, UniversalAdapter adapter) {
        if (searchBar == null) {
            return;
        }
        items.add(UItem.asCustom(ID_SEARCH, searchBar));
        if (botButton != null) {
            items.add(UItem.asCustom(ID_BOT, botButton));
        }
        if (rows.isEmpty()) {
            items.add(UItem.asCustom(ID_STATUS, statusView));
        } else {
            for (int i = 0; i < rows.size(); i++) {
                items.add(UItem.asCustom(ID_ROW + i, rows.get(i)));
            }
        }
        if (externalBar != null) {
            items.add(UItem.asCustom(ID_EXTERNAL, externalBar));
        }
        items.add(UItem.asShadow(t(
                "Downloads go to Music/kx7. Tracks marked \"listen only\" are not offered for download by their authors; \"preview\" tracks play 30 seconds, the arrow button opens the full track in its service.",
                "Скачанное сохраняется в папку «Музыка/kx7». Треки «только слушать» авторы не разрешили скачивать; у треков «отрывок» играют 30 секунд, а кнопка со стрелкой открывает полный трек в сервисе.")));
    }

    @Override
    protected void onClick(UItem item, View view, int position, float x, float y) {
    }

    @Override
    protected boolean onLongClick(UItem item, View view, int position, float x, float y) {
        return false;
    }

    private void download(InternetMusic.Track track) {
        InternetMusic.resolve(track, ok -> {
            if (!ok) {
                BulletinFactory.of(this).createSimpleBulletin(R.raw.error, t("Could not get the file.", "Не удалось получить файл.")).show();
                return;
            }
            try {
                String name = (TextUtils.isEmpty(track.artist) ? "" : track.artist + " - ") + track.title;
                name = name.replaceAll("[\\\\/:*?\"<>|\\n\\r\\t]", "_").trim();
                if (name.length() > 120) {
                    name = name.substring(0, 120);
                }
                if (name.isEmpty()) {
                    name = track.id;
                }
                final DownloadManager.Request request = new DownloadManager.Request(Uri.parse(track.audioUrl));
                request.setTitle(name);
                request.setDescription(track.sourceName());
                request.setMimeType("audio/mpeg");
                request.addRequestHeader("User-Agent", "kx7-Android");
                request.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED);
                request.setDestinationInExternalPublicDir(Environment.DIRECTORY_MUSIC, "kx7/" + name + ".mp3");
                final DownloadManager dm = (DownloadManager) ApplicationLoader.applicationContext.getSystemService(Context.DOWNLOAD_SERVICE);
                dm.enqueue(request);
                BulletinFactory.of(this).createSimpleBulletin(R.raw.ic_download, t("Downloading to Music/kx7", "Скачивается в «Музыка/kx7»")).show();
            } catch (Exception e) {
                FileLog.e(e);
                BulletinFactory.of(this).createSimpleBulletin(R.raw.error, t("Download failed: ", "Ошибка скачивания: ") + e.getMessage()).show();
            }
        });
    }

    private class ResultRow extends FrameLayout {
        private final InternetMusic.Track track;
        private final ImageView playButton;

        ResultRow(Context context, InternetMusic.Track track) {
            super(context);
            this.track = track;
            setPadding(dp(14), dp(8), dp(8), dp(8));

            final LinearLayout line = new LinearLayout(context);
            line.setOrientation(LinearLayout.HORIZONTAL);
            line.setGravity(Gravity.CENTER_VERTICAL);
            addView(line, LayoutHelper.createFrame(LayoutHelper.MATCH_PARENT, LayoutHelper.WRAP_CONTENT));

            final BackupImageView cover = new BackupImageView(context);
            cover.setRoundRadius(dp(8));
            if (!TextUtils.isEmpty(track.artworkUrl)) {
                cover.setImage(track.artworkUrl, "48_48", Theme.createRoundRectDrawable(dp(8), getThemedColor(Theme.key_windowBackgroundGray)));
            } else {
                cover.setImageDrawable(Theme.createRoundRectDrawable(dp(8), getThemedColor(Theme.key_windowBackgroundGray)));
            }
            line.addView(cover, LayoutHelper.createLinear(48, 48));

            final LinearLayout texts = new LinearLayout(context);
            texts.setOrientation(LinearLayout.VERTICAL);
            final TextView title = new TextView(context);
            title.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 16);
            title.setSingleLine();
            title.setEllipsize(TextUtils.TruncateAt.END);
            title.setTextColor(getThemedColor(Theme.key_windowBackgroundWhiteBlackText));
            title.setText(TextUtils.isEmpty(track.title) ? track.id : track.title);
            texts.addView(title);
            final TextView subtitle = new TextView(context);
            subtitle.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 13);
            subtitle.setSingleLine();
            subtitle.setEllipsize(TextUtils.TruncateAt.END);
            subtitle.setTextColor(getThemedColor(Theme.key_windowBackgroundWhiteGrayText));
            final StringBuilder sb = new StringBuilder();
            if (!TextUtils.isEmpty(track.artist)) {
                sb.append(track.artist).append(" · ");
            }
            if (track.durationSec > 0) {
                sb.append(String.format(Locale.US, "%d:%02d · ", track.durationSec / 60, track.durationSec % 60));
            }
            sb.append(track.sourceName());
            if (track.previewOnly) {
                sb.append(" · ").append(t("preview", "отрывок"));
            } else if (!track.downloadable) {
                sb.append(" · ").append(t("listen only", "только слушать"));
            }
            subtitle.setText(sb);
            texts.addView(subtitle, LayoutHelper.createLinear(LayoutHelper.WRAP_CONTENT, LayoutHelper.WRAP_CONTENT, 0, 2, 0, 0));
            line.addView(texts, LayoutHelper.createLinear(0, LayoutHelper.WRAP_CONTENT, 1f, 12, 0, 4, 0));

            playButton = makeButton(context, R.drawable.msg_round_play_m);
            playButton.setOnClickListener(v -> InternetPlayer.getInstance().toggle(track));
            line.addView(playButton, LayoutHelper.createLinear(44, 44));

            if (track.previewOnly && !TextUtils.isEmpty(track.pageUrl)) {
                final ImageView openButton = makeButton(context, R.drawable.msg_openin);
                openButton.setOnClickListener(v -> openUrl(track.pageUrl));
                line.addView(openButton, LayoutHelper.createLinear(44, 44));
            }
            if (track.downloadable) {
                final ImageView downloadButton = makeButton(context, R.drawable.msg_download);
                downloadButton.setOnClickListener(v -> download(track));
                line.addView(downloadButton, LayoutHelper.createLinear(44, 44));
            }
            updateState();
        }

        private ImageView makeButton(Context context, int icon) {
            final ImageView button = new ImageView(context);
            button.setImageResource(icon);
            button.setScaleType(ImageView.ScaleType.CENTER);
            button.setColorFilter(new PorterDuffColorFilter(getThemedColor(Theme.key_windowBackgroundWhiteBlueText4), PorterDuff.Mode.SRC_IN));
            button.setBackground(Theme.createSelectorDrawable(getThemedColor(Theme.key_listSelector), Theme.RIPPLE_MASK_CIRCLE_20DP));
            return button;
        }

        void updateState() {
            final InternetPlayer p = InternetPlayer.getInstance();
            final InternetMusic.Track cur = p.getCurrent();
            final boolean isThis = cur != null && cur.source == track.source && cur.id.equals(track.id);
            playButton.setImageResource(isThis && (p.isPlaying() || p.isPreparing()) ? R.drawable.msg_round_pause_m : R.drawable.msg_round_play_m);
            playButton.setAlpha(isThis && p.isPreparing() ? 0.5f : 1f);
        }
    }
}
