package io.github.rogercasas.budget_app

import android.app.Activity
import android.app.ActivityManager
import android.content.Intent
import android.os.Bundle

// GOAL: open a partner's update file tapped in WhatsApp (or shared from
//       any app) in the Budget window you already have.
// HOW:  this screen has no window. Android would otherwise start a second
//       Budget inside WhatsApp's own task (MainActivity has
//       taskAffinity="" against StrandHogg, so it can't be matched to its
//       task by affinity), and two copies would open the same database.
//       So it forwards the file's address, with permission to read it, to
//       the Budget task that already runs, or to a new one, and closes.
//       It reads nothing itself; MainActivity.receiveFile does, with a
//       size limit, and Dart checks it like any picked file.
// RESULT: one Budget, brought to the front, importing the file.
class OpenFileActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val incoming = intent
        val forward = Intent(this, MainActivity::class.java).apply {
            action = incoming.action
            // Same address and type; only content:// is passed on.
            if (incoming.data?.scheme == "content") {
                setDataAndType(incoming.data, incoming.type)
            }
            incoming.clipData?.let { clipData = it }
            incoming.extras?.let { putExtras(it) }
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP,
            )
        }
        val running = getSystemService(ActivityManager::class.java)
            ?.appTasks
            ?.firstOrNull {
                try {
                    it.taskInfo.baseActivity?.className == MainActivity::class.java.name
                } catch (e: IllegalArgumentException) {
                    false // already gone
                }
            }
        if (running != null) {
            running.moveToFront()
            running.startActivity(this, forward, null)
        } else {
            startActivity(forward.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
        finish()
    }
}
