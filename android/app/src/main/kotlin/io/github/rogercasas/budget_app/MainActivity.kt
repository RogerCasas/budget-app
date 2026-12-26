package io.github.rogercasas.budget_app

import android.Manifest
import android.app.ActivityManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

// FlutterFragmentActivity (instead of FlutterActivity) is required by the
// local_auth plugin to show Android's fingerprint / PIN dialog.
class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // SECURITY: FLAG_SECURE makes Android show a blank card for this app
        // in the recent-apps screen and blocks screenshots and screen
        // recording (including by other apps), so your amounts never end up
        // in a thumbnail or a capture. See docs/SECURITY.md (T7).
        window.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE,
        )
        closeOtherCards()
        // A leftover "Installing…" from an update that has finished (or
        // whose app was stopped) must not stay on the phone.
        UpdateNotification.cancel(this)
        receiveFile(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        receiveFile(intent)
    }

    // GOAL: open a partner's update file tapped in WhatsApp (Roger, 26 Dec
    //       2026) without saving it and picking it in Import.
    // HOW:  for "Open with" (VIEW) or "Share to" (SEND) with a content://
    //       address, read at most maxIncomingBytes on a background thread
    //       (a bigger file is dropped, never read whole), keep the bytes
    //       until Dart asks for them ("take"), and tell Dart one arrived.
    //       Dart checks and imports it exactly like a picked file.
    // RESULT: tap the file, Budget opens and says what it imported.
    private fun receiveFile(intent: Intent?) {
        val uri: Uri = when (intent?.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND ->
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM)
                }
            else -> null
        } ?: return
        if (uri.scheme != "content") return
        // Handled once: a screen rotation or restart must not import again.
        setIntent(Intent(Intent.ACTION_MAIN))
        background.execute {
            val bytes = try {
                contentResolver.openInputStream(uri)?.use { input ->
                    val out = java.io.ByteArrayOutputStream()
                    val buf = ByteArray(64 * 1024)
                    var total = 0
                    while (true) {
                        val n = input.read(buf)
                        if (n < 0) break
                        total += n
                        if (total > maxIncomingBytes) return@use null
                        out.write(buf, 0, n)
                    }
                    out.toByteArray()
                }
            } catch (e: Exception) {
                null // unreadable or permission revoked: nothing to import
            }
            mainThread.post {
                pendingFile = bytes ?: ByteArray(0) // empty = "couldn't read"
                incomingChannel?.invokeMethod("arrived", null)
            }
        }
    }

    private var pendingFile: ByteArray? = null

    /// Same limit as an update file in Dart (maxUpdateBytes, 5 MiB).
    private val maxIncomingBytes = 5 * 1024 * 1024
    private var incomingChannel: MethodChannel? = null

    // GOAL: one Budget card in the recent-apps screen, also after updates.
    // HOW:  Android stops Budget to update it but keeps its old card; the
    //       installer's "Open" then starts a new one beside it (2 cards,
    //       measured by scripts/device_selfcheck.sh). Launch settings can't
    //       merge them while taskAffinity="" is kept (it stops other apps
    //       from joining Budget's task: StrandHogg, and our minSdk 28
    //       predates Android 11's own fix). So when Budget starts, it
    //       removes its OTHER cards. appTasks lists only this app's own
    //       tasks, so nothing of another app is touched.
    // RESULT: the card you just opened is the only one.
    private fun closeOtherCards() {
        val am = getSystemService(ActivityManager::class.java) ?: return
        for (task in am.appTasks) {
            val id = try {
                val info = task.taskInfo
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    info.taskId
                } else {
                    @Suppress("DEPRECATION")
                    info.persistentId
                }
            } catch (e: IllegalArgumentException) {
                continue // already gone
            }
            if (id != taskId) {
                task.finishAndRemoveTask()
            } else {
                // Undo hideCardWhileInstalling if an update was cancelled
                // or this task was reused: the open app keeps its card.
                task.setExcludeFromRecents(false)
            }
        }
    }

    // GOAL: Budget really closes after an update, without a card left
    //       behind in the recent-apps screen (Roger, 24 Dec 2026).
    // HOW:  Android stops Budget to replace it and keeps the old card. As
    //       soon as Android starts installing (you confirmed), this task
    //       is marked "not in recents": it stays on screen with the
    //       "Installing…" message, and once Android stops it, its card is
    //       gone. If the install fails, or Budget starts again, the mark
    //       is removed (closeOtherCards).
    // RESULT: after the update, the home screen and no Budget card.
    private fun hideCardWhileInstalling(hide: Boolean) {
        val am = getSystemService(ActivityManager::class.java) ?: return
        for (task in am.appTasks) {
            try {
                val info = task.taskInfo
                val id = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    info.taskId
                } else {
                    @Suppress("DEPRECATION")
                    info.persistentId
                }
                if (id == taskId) task.setExcludeFromRecents(hide)
            } catch (e: IllegalArgumentException) {
                // already gone
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // One-tap updates (lib/services/app_installer.dart, T16 in
        // docs/SECURITY.md). Dart downloads and checks the APK; this only
        // hands it to Android's installer, which asks you to confirm and
        // installs it only if it is signed with the same key as this app.
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "budget/installer")
        installerChannel = channel
        incomingChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "budget/incoming",
        ).also {
            it.setMethodCallHandler { call, result ->
                if (call.method == "take") {
                    result.success(pendingFile)
                    pendingFile = null
                } else {
                    result.notImplemented()
                }
            }
        }
        // Only the number: the system's message text may name other apps
        // or paths, and the app shows its own translated text anyway.
        installResult = { status ->
            mainThread.post { installerChannel?.invokeMethod("installResult", status) }
        }
        // Finding the partner's phone on the Wi-Fi (LocalDiscovery.kt).
        val nsdChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "budget/nsd")
        val finder = LocalDiscovery(this, nsdChannel)
        discovery = finder
        nsdChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "advertise" -> finder.advertise(
                    call.argument<String>("name") ?: "",
                    call.argument<Int>("port") ?: 0,
                )
                "discover" -> finder.discover(call.argument<String>("name") ?: "")
                "stop" -> finder.stop()
                else -> { result.notImplemented(); return@setMethodCallHandler }
            }
            result.success(null)
        }
        channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "notify" -> {
                        UpdateNotification.show(
                            this,
                            call.argument<String>("channel") ?: "",
                            call.argument<String>("title") ?: "",
                            call.argument<String>("text"),
                            call.argument<Double>("progress"),
                            call.argument<Boolean>("error") ?: false,
                        )
                        result.success(null)
                    }
                    "cancelNotification" -> {
                        UpdateNotification.cancel(this)
                        result.success(null)
                    }
                    "askNotifications" -> {
                        // Asked when you tap Update (rule 1: only when
                        // needed). Not awaited: the update goes on either
                        // way, and the notification starts once allowed.
                        if (!UpdateNotification.allowed(this)) {
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
                        }
                        result.success(null)
                    }
                    "canInstall" ->
                        result.success(packageManager.canRequestPackageInstalls())
                    "openInstallSettings" -> {
                        startActivity(
                            Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName"),
                            ),
                        )
                        result.success(null)
                    }
                    "install" -> {
                        // Copying 100+ MB into Android's installer takes a
                        // few seconds: do it off the main thread, or the
                        // whole screen freezes with no message (Roger's
                        // first one-tap update, 23 Dec 2026). The answer
                        // goes back on the main thread, as Flutter needs.
                        val path = call.argument<String>("path")
                        background.execute {
                            val error = try {
                                install(path)
                                null
                            } catch (e: Exception) {
                                e.javaClass.simpleName
                            }
                            mainThread.post {
                                if (error == null) result.success(null)
                                else result.error("install", error, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private var installerChannel: MethodChannel? = null

    private var discovery: LocalDiscovery? = null

    override fun onDestroy() {
        // Don't keep a closed screen alive through the static callback,
        // and stop announcing and searching on the Wi-Fi.
        installResult = null
        discovery?.stop()
        super.onDestroy()
    }

    companion object {
        /// Set while the app runs; InstallReceiver calls it with the
        /// installer's final status (PackageInstaller.STATUS_*).
        @JvmStatic
        var installResult: ((Int) -> Unit)? = null
    }
    private val background = Executors.newSingleThreadExecutor()
    private val mainThread = Handler(Looper.getMainLooper())

    // GOAL: give a downloaded APK to Android's installer.
    // HOW:  only a file inside this app's own cache is accepted; it is
    //       copied into a PackageInstaller session, and the session's
    //       result goes to InstallReceiver, which shows Android's
    //       confirmation screen.
    // RESULT: "Do you want to update this app?" from Android itself.
    private fun install(path: String?) {
        val cache = cacheDir.canonicalFile
        val file = File(path ?: throw IllegalArgumentException("no path")).canonicalFile
        if (!file.path.startsWith(cache.path + File.separator) || !file.isFile) {
            throw IllegalArgumentException("not in the app's cache")
        }
        val installer = packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(
            PackageInstaller.SessionParams.MODE_FULL_INSTALL,
        )
        params.setAppPackageName(packageName)
        val sessionId = installer.createSession(params)
        installer.openSession(sessionId).use { session ->
            file.inputStream().use { input ->
                session.openWrite("budget.apk", 0, file.length()).use { output ->
                    input.copyTo(output)
                    session.fsync(output)
                }
            }
            // FLAG_MUTABLE: Android adds the result to this intent. The
            // intent names our own receiver, so nothing else can get it.
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0)
            val pending = PendingIntent.getBroadcast(
                this,
                sessionId,
                Intent(this, InstallReceiver::class.java),
                flags,
            )
            session.commit(pending.intentSender)
        }
        watchProgress(installer, sessionId)
    }

    // GOAL: "Installing…" in Budget after you confirm Android's question.
    // HOW:  watch this one install session; Android reports its progress
    //       while it installs, and each step goes to Dart ('installing').
    //       Registered after commit, so our own copying doesn't count.
    //       Budget is stopped when the new version replaces it.
    // RESULT: a moving bar instead of a silent screen (Roger, 23 Dec 2026).
    private fun watchProgress(installer: PackageInstaller, sessionId: Int) {
        val callback = object : PackageInstaller.SessionCallback() {
            var hidden = false
            override fun onCreated(id: Int) {}
            override fun onBadgingChanged(id: Int) {}
            override fun onActiveChanged(id: Int, active: Boolean) {}
            override fun onProgressChanged(id: Int, progress: Float) {
                if (id == sessionId) {
                    if (!hidden) {
                        hidden = true
                        hideCardWhileInstalling(true)
                    }
                    installerChannel?.invokeMethod("installing", progress.toDouble())
                }
            }
            override fun onFinished(id: Int, success: Boolean) {
                if (id != sessionId) return
                installer.unregisterSessionCallback(this)
                // Cancelled or failed: Budget keeps running, so its card
                // comes back. On success Android is about to stop Budget,
                // and the card must stay hidden.
                if (!success && hidden) hideCardWhileInstalling(false)
            }
        }
        installer.registerSessionCallback(callback, mainThread)
    }
}
