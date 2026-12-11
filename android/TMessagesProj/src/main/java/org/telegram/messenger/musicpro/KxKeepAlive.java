package org.telegram.messenger.musicpro;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.content.pm.ServiceInfo;
import android.net.Uri;
import android.os.Build;
import android.os.PowerManager;
import android.provider.Settings;

import androidx.core.app.NotificationCompat;

import org.telegram.messenger.ApplicationLoader;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.MessagesController;
import org.telegram.messenger.NotificationsService;
import org.telegram.messenger.R;
import org.telegram.messenger.SharedConfig;

/**
 * Notifications without Google push. Telegram's Firebase project only hands out push tokens to the official package,
 * so for kx7 the server has nobody to wake. Instead the app keeps its own connection: NotificationsService runs as a
 * foreground service (a silent, minimized notification) and the background connection stays on, so new messages
 * arrive and are shown as usual.
 */
public final class KxKeepAlive {

    public static final String CHANNEL_ID = "kx7_keepalive";
    private static final int NOTIFICATION_ID = 77077;

    private KxKeepAlive() {
    }

    /** On unless the user turned "Keep-Alive Service" off in Telegram's notification settings or in kx7 Settings. */
    public static boolean isEnabled() {
        return MessagesController.getGlobalNotificationsSettings().getBoolean("pushService", true);
    }

    public static void setEnabled(boolean enabled) {
        final SharedPreferences.Editor editor = MessagesController.getGlobalNotificationsSettings().edit();
        editor.putBoolean("pushService", enabled);
        if (enabled) {
            editor.putBoolean("pushConnection", true);
        }
        editor.apply();
        ApplicationLoader.startPushService();
    }

    /** Whether Google push works for this install (it normally does not for a renamed package). */
    public static boolean hasGooglePush() {
        return SharedConfig.pushString != null && !SharedConfig.pushString.isEmpty();
    }

    public static void start(Context context) {
        final Intent intent = new Intent(context, NotificationsService.class);
        try {
            if (Build.VERSION.SDK_INT >= 26) {
                context.startForegroundService(intent);
            } else {
                context.startService(intent);
            }
        } catch (Throwable e) {
            // Android refuses a foreground start from the background (no battery exemption): a plain start still
            // keeps the process up while the app is in recent use.
            FileLog.e(e);
            try {
                context.startService(intent);
            } catch (Throwable ignore) {
            }
        }
    }

    /** Called by NotificationsService: shows the silent notification that keeps the process alive. */
    public static void enterForeground(Service service) {
        try {
            if (Build.VERSION.SDK_INT >= 26) {
                final NotificationManager manager = (NotificationManager) service.getSystemService(Context.NOTIFICATION_SERVICE);
                if (manager.getNotificationChannel(CHANNEL_ID) == null) {
                    final NotificationChannel channel = new NotificationChannel(CHANNEL_ID,
                            MusicProText.t("Background work", "Фоновая работа"), NotificationManager.IMPORTANCE_MIN);
                    channel.setDescription(MusicProText.t(
                            "Keeps kx7 connected so messages arrive. You can hide this notification here.",
                            "Держит kx7 на связи, чтобы приходили сообщения. Здесь это уведомление можно скрыть."));
                    channel.setShowBadge(false);
                    channel.enableVibration(false);
                    channel.setSound(null, null);
                    manager.createNotificationChannel(channel);
                }
            }
            final NotificationCompat.Builder builder = new NotificationCompat.Builder(service, CHANNEL_ID)
                    .setSmallIcon(R.drawable.notification)
                    .setContentTitle(MusicProText.t("kx7 is receiving messages", "kx7 получает сообщения"))
                    .setContentText(MusicProText.t("Tap to hide this notification", "Нажмите, чтобы скрыть это уведомление"))
                    .setPriority(NotificationCompat.PRIORITY_MIN)
                    .setCategory(NotificationCompat.CATEGORY_SERVICE)
                    .setOngoing(true)
                    .setShowWhen(false)
                    .setSilent(true);
            if (Build.VERSION.SDK_INT >= 26) {
                final Intent settings = new Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, service.getPackageName())
                        .putExtra(Settings.EXTRA_CHANNEL_ID, CHANNEL_ID)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                builder.setContentIntent(PendingIntent.getActivity(service, 0, settings, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT));
            }
            final Notification notification = builder.build();
            if (Build.VERSION.SDK_INT >= 34) {
                service.startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_REMOTE_MESSAGING);
            } else if (Build.VERSION.SDK_INT >= 29) {
                service.startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC);
            } else {
                service.startForeground(NOTIFICATION_ID, notification);
            }
        } catch (Throwable e) {
            FileLog.e(e);
        }
    }

    public static boolean isIgnoringBatteryOptimizations(Context context) {
        if (Build.VERSION.SDK_INT < 23) {
            return true;
        }
        final PowerManager pm = (PowerManager) context.getSystemService(Context.POWER_SERVICE);
        return pm != null && pm.isIgnoringBatteryOptimizations(context.getPackageName());
    }

    /** Opens Android's "allow running in the background" prompt for kx7. */
    public static void requestIgnoreBatteryOptimizations(Context context) {
        if (Build.VERSION.SDK_INT < 23) {
            return;
        }
        try {
            final Intent intent = new Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:" + context.getPackageName()));
            context.startActivity(intent);
        } catch (Throwable e) {
            try {
                context.startActivity(new Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS));
            } catch (Throwable ignore) {
            }
        }
    }

    public static boolean canPostNotifications(Context context) {
        if (Build.VERSION.SDK_INT < 33) {
            return true;
        }
        return context.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED;
    }

    private static final String TEST_CHANNEL_ID = "kx7_test";

    private static String mark(boolean ok) {
        return ok ? "✅ " : "❌ ";
    }

    /** A checklist of everything a background message needs on this phone, for the user to read. */
    public static String diagnostics(Context context, int account) {
        final StringBuilder sb = new StringBuilder();
        sb.append(mark(true)).append(MusicProText.t("Network core: classic, with background connection", "Сетевое ядро: классическое, с фоновым соединением")).append('\n');
        final boolean pushConnection = org.telegram.tgnet.ConnectionsManager.getInstance(account).isPushConnectionEnabled();
        sb.append(mark(pushConnection)).append(MusicProText.t("Background connection", "Фоновое соединение")).append('\n');
        sb.append(mark(isEnabled())).append(MusicProText.t("Background work (silent notification)", "Фоновая работа (тихое уведомление)")).append('\n');
        sb.append(mark(isIgnoringBatteryOptimizations(context))).append(MusicProText.t("Battery: no restrictions", "Батарея: без ограничений")).append('\n');
        sb.append(mark(canPostNotifications(context))).append(MusicProText.t("Notification permission", "Разрешение на уведомления")).append('\n');
        boolean backgroundData = true;
        try {
            final android.net.ConnectivityManager cm = (android.net.ConnectivityManager) context.getSystemService(Context.CONNECTIVITY_SERVICE);
            if (Build.VERSION.SDK_INT >= 24 && cm != null) {
                backgroundData = cm.getRestrictBackgroundStatus() != android.net.ConnectivityManager.RESTRICT_BACKGROUND_STATUS_ENABLED;
            }
        } catch (Throwable ignore) {
        }
        sb.append(mark(backgroundData)).append(MusicProText.t("Background data allowed (Data Saver off for kx7)", "Фоновые данные разрешены (экономия трафика не мешает kx7)")).append('\n');
        boolean chats = true;
        try {
            chats = org.telegram.messenger.NotificationsController.getInstance(account).isGlobalNotificationsEnabled(org.telegram.messenger.NotificationsController.TYPE_PRIVATE);
        } catch (Throwable ignore) {
        }
        sb.append(mark(chats)).append(MusicProText.t("Notifications for private chats on", "Уведомления из личных чатов включены")).append('\n');
        sb.append('\n').append(MusicProText.t(
                "Google push does not work for kx7, that is expected: messages come through kx7's own connection. On Xiaomi, Huawei, Honor, Oppo, Vivo and Samsung also allow kx7 \"Autostart\" / \"Run in background\" in the phone settings, and do not swipe kx7 away from recent apps.",
                "Google push для kx7 не работает, так и должно быть: сообщения идут через собственное соединение kx7. На Xiaomi, Huawei, Honor, Oppo, Vivo и Samsung также разрешите kx7 «Автозапуск» / «Работу в фоне» в настройках телефона и не смахивайте kx7 из недавних приложений."));
        return sb.toString();
    }

    /** Posts a test notification right away: if it does not appear, the phone blocks kx7's notifications. */
    public static void postTestNotification(Context context) {
        try {
            final NotificationManager manager = (NotificationManager) context.getSystemService(Context.NOTIFICATION_SERVICE);
            if (Build.VERSION.SDK_INT >= 26 && manager.getNotificationChannel(TEST_CHANNEL_ID) == null) {
                manager.createNotificationChannel(new NotificationChannel(TEST_CHANNEL_ID, MusicProText.t("Test", "Проверка"), NotificationManager.IMPORTANCE_HIGH));
            }
            final Notification n = new NotificationCompat.Builder(context, TEST_CHANNEL_ID)
                    .setSmallIcon(R.drawable.notification)
                    .setContentTitle("kx7")
                    .setContentText(MusicProText.t("Notifications work on this phone", "Уведомления на этом телефоне работают"))
                    .setPriority(NotificationCompat.PRIORITY_HIGH)
                    .setAutoCancel(true)
                    .build();
            manager.notify(77078, n);
        } catch (Throwable e) {
            FileLog.e(e);
        }
    }

    /** Opens the app's notification settings page. */
    public static void openAppNotificationSettings(Context context) {
        try {
            final Intent intent = new Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, context.getPackageName());
            context.startActivity(intent);
        } catch (Throwable e) {
            FileLog.e(e);
        }
    }
}
