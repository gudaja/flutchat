package io.github.gudaja.flutchat

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.FlutterShellArgs
import io.flutter.embedding.engine.dart.DartExecutor
import java.lang.ref.WeakReference

/**
 * FlutterFragmentActivity: local_auth (odcisk palca przy blokadzie) pokazuje okno
 * BiometricPrompt we fragmencie. Kanał udostępniania i linki działają bez zmian.
 *
 * Silnik Fluttera jest jeden na proces i przeżywa aktywność. „Wstecz” kończy aktywność, ale
 * proces zostaje. Silnik niszczony razem z nią zabierał kod wywołań zwrotnych odtwarzaczy
 * mpv, których nikt nie zdążył zwolnić (np. dźwięk powiadomień), a libmpv, wspólne dla
 * procesu, wołało je przy następnym filmie: SIGSEGV zaraz po „Odtwórz”.
 */
class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val ENGINE = "flutchat"

        /** Udostępnianie z innych aplikacji (SYS-05), intencje z [ShareActivity]; jeden na silnik. */
        private var shareIn: ShareInChannel? = null

        /** Ostatnio utworzona aktywność. */
        private var latest = WeakReference<MainActivity>(null)

        /** Dotknięcie powiadomienia i jego przycisku (flutter_local_notifications). */
        private val NOTIFICATION_ACTIONS =
            setOf("SELECT_NOTIFICATION", "SELECT_FOREGROUND_NOTIFICATION")
    }

    /** Odtworzenie aktywności: jej intencję już obsłużono. */
    private var restored = false

    override fun getCachedEngineId(): String = ENGINE

    // Domyślnie decyduje o tym dodatek intencji, a aktywność jest dostępna z zewnątrz.
    override fun shouldDestroyEngineWithHost(): Boolean = false

    private fun ensureEngine() {
        val cache = FlutterEngineCache.getInstance()
        if (cache.contains(ENGINE)) return
        // Argumenty z `flutter run` (np. zatrzymanie na starcie dla debuggera), jak w silniku
        // domyślnym. Wtyczki rejestruje konstruktor.
        val flags = FlutterShellArgs.fromIntent(intent).toArray()
        val engine = FlutterEngine(applicationContext, flags)
        shareIn = ShareInChannel(this, engine.dartExecutor.binaryMessenger)
        cache.put(ENGINE, engine)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        // Bez super: wtyczki są już zarejestrowane. FlutterFragmentActivity dołącza fragment
        // z silnikiem dopiero po onCreate, więc intencję z zimnego startu obsługujemy tutaj.
        if (!restored) shareIn?.handle(intent)
        val dart = flutterEngine.dartExecutor
        if (!dart.isExecutingDart) {
            // Silnika z pamięci podręcznej nikt inny nie uruchamia. Dopiero teraz, bo Dart na
            // początku pyta wtyczki o intencję aktywności (powiadomienie, link).
            dart.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
            return
        }
        // Nowa aktywność przy działającym Darcie: o powiadomienie, które uruchomiło aplikację,
        // już nie zapyta, więc dostaje je jak przy otwartej aktywności.
        val history = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (!restored && !history && intent.action in NOTIFICATION_ACTIONS) {
            flutterEngine.activityControlSurface.onNewIntent(intent)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        restored = savedInstanceState != null
        ensureEngine()
        // Silnik pokazuje jedną aktywność naraz: druga kopia (np. link otwarty w zadaniu innej
        // aplikacji) zostawiłaby poprzednią pustą.
        latest.get()?.takeIf { !it.isFinishing && !it.isDestroyed }?.finish()
        latest = WeakReference(this)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        shareIn?.handle(intent)
    }
}
