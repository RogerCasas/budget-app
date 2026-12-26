package io.github.rogercasas.budget_app

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build

// GOAL: follow an update from the phone's notifications, like Grayjay:
//       a bar while it downloads and installs, gone when it's done
//       (Roger, 26 Dec 2026).
// HOW:  one notification (always the same id) that Dart updates with its
//       own translated texts and the progress. It holds no money data:
//       only "Updating Budget", the version and a bar. When the new
//       version replaces this one, Android stops Budget mid-install, so
//       the new version removes the leftover notification
//       (UpdatedReceiver, and MainActivity on start). Without the
//       POST_NOTIFICATIONS permission (Android 13+), Android drops it
//       silently and the dialog in the app still says everything.
// RESULT: the notification moves while Budget updates and disappears
//         when the new version is in place.
object UpdateNotification {
    private const val CHANNEL = "updates"
    private const val ID = 1

    fun allowed(context: Context): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED

    /// progress: 0..1 for a bar, below 0 for a moving bar, null for none
    /// (a final message, which you can swipe away).
    fun show(
        context: Context,
        channelName: String,
        title: String,
        text: String?,
        progress: Double?,
        error: Boolean,
    ) {
        if (!allowed(context)) return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        // Quiet: no sound or pop-up, only the icon and the bar. Creating
        // it again only renames it (for example after a language change).
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, channelName, NotificationManager.IMPORTANCE_LOW),
        )
        val builder = Notification.Builder(context, CHANNEL)
            .setSmallIcon(
                when {
                    error -> android.R.drawable.stat_notify_error
                    progress == null -> android.R.drawable.stat_sys_download_done
                    else -> android.R.drawable.stat_sys_download
                },
            )
            .setContentTitle(title)
            .setOnlyAlertOnce(true)
            .setOngoing(progress != null)
            .setAutoCancel(progress == null)
        if (text != null) builder.setContentText(text)
        if (progress != null) {
            if (progress < 0) builder.setProgress(0, 0, true)
            else builder.setProgress(1000, (progress * 1000).toInt().coerceIn(0, 1000), false)
        }
        manager.notify(ID, builder.build())
    }

    fun cancel(context: Context) {
        context.getSystemService(NotificationManager::class.java)?.cancel(ID)
    }
}

/// Runs in the new version right after an update: the old version was
/// stopped while its "Installing…" notification was showing, so the
/// notification goes away now, which tells you the update is done.
/// Not exported: Android's own MY_PACKAGE_REPLACED reaches it anyway.
class UpdatedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            UpdateNotification.cancel(context)
        }
    }
}
