package io.github.rogercasas.budget_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.os.Build

// Gets the installer's answer for one-tap updates (see MainActivity).
// Not exported: only Android's installer, through our own PendingIntent,
// can reach it.
class InstallReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -1)
        if (status != PackageInstaller.STATUS_PENDING_USER_ACTION) {
            // Cancelled, blocked (for example by Samsung's Auto Blocker) or
            // failed: tell the open app, so its dialog can say so instead
            // of waiting forever (Roger, 26 Dec 2026). On success Android
            // has already stopped Budget, so nobody is listening.
            val app = MainActivity.installResult
            if (app != null) {
                app.invoke(status) // the app updates the notification
            } else if (status != PackageInstaller.STATUS_SUCCESS) {
                // Budget's screen is gone: don't leave "Installing…".
                UpdateNotification.cancel(context)
            }
            return
        }
        // Android's own "Do you want to update this app?" screen.
        val confirm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_INTENT)
        } ?: return
        confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(confirm)
    }
}
