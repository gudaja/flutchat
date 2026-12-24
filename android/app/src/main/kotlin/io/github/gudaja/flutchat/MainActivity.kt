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

    /** Odtworzenie aktywności: jej intencję już obsłużono. */
    private var restored = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        shareIn = ShareInChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        // FlutterFragmentActivity dołącza fragment z silnikiem dopiero po onCreate, więc
        // intencję z zimnego startu obsługujemy tutaj (w onCreate kanału jeszcze nie ma).
        if (!restored) shareIn?.handle(intent)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        restored = savedInstanceState != null
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        shareIn?.handle(intent)
    }
}
