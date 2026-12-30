package org.telegram.messenger.musicpro;

import android.text.TextUtils;

import org.telegram.SQLite.SQLiteCursor;
import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.DialogObject;
import org.telegram.messenger.FileLoader;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.MediaDataController;
import org.telegram.messenger.MessageObject;
import org.telegram.messenger.MessagesController;
import org.telegram.messenger.MessagesStorage;
import org.telegram.messenger.UserConfig;
import org.telegram.messenger.Utilities;
import org.telegram.tgnet.NativeByteBuffer;
import org.telegram.tgnet.TLRPC;
import org.telegram.tlgen.*;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.Locale;

/**
 * Finds music in the local message cache of every chat at once (the media_v4 table the app
 * already fills), so tracks seen before are found even offline or when the server search misses them.
 */
public final class MusicLocalSearch {

    private static final int SCAN_LIMIT = 4000;
    public static final int RESULT_LIMIT = 50;

    private MusicLocalSearch() {
    }

    public static void search(int account, String query, Utilities.Callback<ArrayList<MessageObject>> onResult) {
        final String q = query == null ? "" : query.trim().toLowerCase(Locale.ROOT);
        final MessagesStorage storage = MessagesStorage.getInstance(account);
        storage.getStorageQueue().postRunnable(() -> {
            final ArrayList<MessageObject> result = new ArrayList<>();
            final ArrayList<TLGen_User> users = new ArrayList<>();
            final ArrayList<TLGen_Chat> chats = new ArrayList<>();
            SQLiteCursor cursor = null;
            try {
                final long selfId = UserConfig.getInstance(account).clientUserId;
                cursor = storage.getDatabase().queryFinalized(String.format(Locale.US,
                        "SELECT data, mid, uid FROM media_v4 WHERE type = %d AND mid > 0 AND uid != 0 ORDER BY date DESC, mid DESC LIMIT %d",
                        MediaDataController.MEDIA_MUSIC, SCAN_LIMIT));
                final HashSet<Long> seenDocuments = new HashSet<>();
                final HashSet<Long> userIds = new HashSet<>();
                final HashSet<Long> chatIds = new HashSet<>();
                while (cursor.next() && result.size() < RESULT_LIMIT) {
                    final long dialogId = cursor.longValue(2);
                    if (DialogObject.isEncryptedDialog(dialogId)) {
                        continue;
                    }
                    final NativeByteBuffer data = cursor.byteBufferValue(0);
                    if (data == null) {
                        continue;
                    }
                    final TLRPC.Message message = TLRPC.Message.TLdeserialize(data, data.readInt32(false), false);
                    if (message != null) {
                        message.readAttachPath(data, selfId);
                    }
                    data.reuse();
                    if (message == null || !MessageObject.isMusicMessage(message)) {
                        continue;
                    }
                    final TLRPC.Document document = MessageObject.getDocument(message);
                    if (document == null || !seenDocuments.add(document.id)) {
                        continue;
                    }
                    if (!q.isEmpty() && !matches(document, q)) {
                        continue;
                    }
                    message.id = cursor.intValue(1);
                    message.dialog_id = dialogId;
                    if (dialogId > 0) {
                        userIds.add(dialogId);
                    } else {
                        chatIds.add(-dialogId);
                    }
                    if (message.from_id != null && message.from_id.user_id != 0) {
                        userIds.add(message.from_id.user_id);
                    }
                    result.add(new MessageObject(account, message, false, true));
                }
                if (!userIds.isEmpty()) {
                    storage.getUsersInternal(new ArrayList<>(userIds), users);
                }
                if (!chatIds.isEmpty()) {
                    storage.getChatsInternal(TextUtils.join(",", chatIds), chats);
                }
            } catch (Exception e) {
                FileLog.e(e);
            } finally {
                if (cursor != null) {
                    cursor.dispose();
                }
            }
            AndroidUtilities.runOnUIThread(() -> {
                final MessagesController controller = MessagesController.getInstance(account);
                controller.putUsers(users, true);
                controller.putChats(chats, true);
                onResult.run(result);
            });
        });
    }

    private static boolean matches(TLRPC.Document document, String q) {
        for (int a = 0; a < document.attributes.size(); a++) {
            final TLRPC.DocumentAttribute attribute = document.attributes.get(a);
            if (attribute instanceof TLRPC.TL_documentAttributeAudio) {
                if (contains(attribute.title, q) || contains(attribute.performer, q)) {
                    return true;
                }
            }
        }
        return contains(FileLoader.getDocumentFileName(document), q);
    }

    private static boolean contains(String s, String q) {
        return s != null && s.toLowerCase(Locale.ROOT).contains(q);
    }
}
