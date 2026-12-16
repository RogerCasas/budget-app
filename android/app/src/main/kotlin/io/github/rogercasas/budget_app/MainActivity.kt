package io.github.rogercasas.budget_app

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity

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
    }
}
