package io.github.gudaja.flutchat

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * FlutterFragmentActivity: local_auth (odcisk palca przy blokadzie) pokazuje okno
 * BiometricPrompt we fragmencie. Kanał udostępniania i linki działają bez zmian.
 */
class MainActivity : FlutterFragmentActivity() {
    /** Udostępnianie z innych aplikacji (SYS-05), intencje z [ShareActivity]. */
    private var shareIn: ShareInChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        shareIn = ShareInChannel(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Silnik i kanał powstają w super.onCreate (configureFlutterEngine).
        super.onCreate(savedInstanceState)
        // Odtworzenie aktywności: jej intencję już obsłużono.
        if (savedInstanceState == null) shareIn?.handle(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        shareIn?.handle(intent)
    }
}
