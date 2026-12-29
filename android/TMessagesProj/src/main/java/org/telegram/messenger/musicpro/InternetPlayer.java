package org.telegram.messenger.musicpro;

import android.media.AudioAttributes;
import android.media.MediaPlayer;

import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.MediaController;
import org.telegram.messenger.MessageObject;

/**
 * Plays internet tracks ({@link InternetMusic}) and counts them in the listening statistics,
 * like music played in chats. One track at a time; starting one pauses Telegram's own player.
 */
public final class InternetPlayer {

    public interface Listener {
        void onStateChanged();

        /** Twice a second while a track is loaded. */
        void onProgress();
    }

    private static final InternetPlayer instance = new InternetPlayer();

    public static InternetPlayer getInstance() {
        return instance;
    }

    private MediaPlayer player;
    private InternetMusic.Track current;
    private boolean preparing;
    private Listener listener;
    private long owner;

    private final Runnable ticker = new Runnable() {
        @Override
        public void run() {
            tick();
            if (listener != null) {
                listener.onProgress();
            }
            if (player != null) {
                AndroidUtilities.runOnUIThread(this, 500);
            }
        }
    };

    private InternetPlayer() {
    }

    public void setListener(Listener listener) {
        this.listener = listener;
    }

    public InternetMusic.Track getCurrent() {
        return current;
    }

    public boolean isPreparing() {
        return preparing;
    }

    public boolean isPlaying() {
        try {
            return player != null && !preparing && player.isPlaying();
        } catch (Exception e) {
            return false;
        }
    }

    /** Length of the loaded track in milliseconds, 0 until it is ready. */
    public int getDuration() {
        try {
            return player != null && !preparing ? Math.max(0, player.getDuration()) : 0;
        } catch (Exception e) {
            return 0;
        }
    }

    public int getPosition() {
        try {
            return player != null && !preparing ? player.getCurrentPosition() : 0;
        } catch (Exception e) {
            return 0;
        }
    }

    public void seekTo(int positionMs) {
        if (player != null && !preparing) {
            try {
                player.seekTo(positionMs);
            } catch (Exception e) {
                FileLog.e(e);
            }
        }
    }

    /** Starts the track, or pauses/resumes it when it is the current one; while it still loads, gives it up. */
    public void toggle(InternetMusic.Track track) {
        if (current == track && track != null && preparing && player == null) {
            stop();
            return;
        }
        if (current != null && track != null && current.source == track.source && current.id.equals(track.id) && player != null) {
            if (preparing) {
                return;
            }
            if (player.isPlaying()) {
                player.pause();
            } else {
                pauseTelegramPlayer();
                player.start();
            }
            notifyChanged();
            return;
        }
        play(track);
    }

    private void play(InternetMusic.Track track) {
        stop();
        current = track;
        owner = MusicStats.currentOwner();
        preparing = true;
        notifyChanged();
        InternetMusic.resolve(track, ok -> {
            if (current != track) {
                return;
            }
            if (!ok) {
                preparing = false;
                current = null;
                notifyChanged();
                return;
            }
            try {
                pauseTelegramPlayer();
                final MediaPlayer mp = new MediaPlayer();
                mp.setAudioAttributes(new AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build());
                mp.setDataSource(track.audioUrl);
                mp.setOnPreparedListener(p -> {
                    if (player != p) {
                        return;
                    }
                    preparing = false;
                    p.start();
                    notifyChanged();
                });
                mp.setOnCompletionListener(p -> {
                    if (player == p) {
                        stop();
                    }
                });
                mp.setOnErrorListener((p, what, extra) -> {
                    if (player == p) {
                        stop();
                    }
                    return true;
                });
                player = mp;
                mp.prepareAsync();
                AndroidUtilities.runOnUIThread(ticker, 500);
            } catch (Exception e) {
                FileLog.e(e);
                stop();
            }
        });
    }

    public void pause() {
        if (player != null && !preparing && player.isPlaying()) {
            player.pause();
            notifyChanged();
        }
    }

    public void stop() {
        AndroidUtilities.cancelRunOnUIThread(ticker);
        if (player != null) {
            try {
                player.release();
            } catch (Exception ignore) {
            }
            player = null;
        }
        MusicStats.getInstance().onPlayerStopped();
        current = null;
        preparing = false;
        notifyChanged();
    }

    private void tick() {
        final InternetMusic.Track track = current;
        if (track == null || player == null) {
            return;
        }
        boolean playing;
        long position;
        try {
            playing = !preparing && player.isPlaying();
            position = preparing ? -1 : player.getCurrentPosition();
        } catch (Exception e) {
            playing = false;
            position = -1;
        }
        final ListeningClock.Track statsTrack = new ListeningClock.Track(owner, track.statsKey(), track.title, track.artist, track.durationSec * 1000L);
        MusicStats.getInstance().onExternalTick(statsTrack, playing, position);
    }

    private static void pauseTelegramPlayer() {
        final MediaController mc = MediaController.getInstance();
        final MessageObject playing = mc.getPlayingMessageObject();
        if (playing != null && !mc.isMessagePaused()) {
            mc.pauseMessage(playing);
        }
    }

    private void notifyChanged() {
        if (listener != null) {
            listener.onStateChanged();
        }
    }
}
