package io.github.gudaja.flutchat

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.os.Bundle

/**
 * Cel „Udostępnij” z innych aplikacji (SYS-05): tekst, odnośnik, jeden albo wiele plików.
 *
 * Bez własnego wyglądu. Przekazuje treść do [MainActivity] w zadaniu aplikacji i od razu się
 * zamyka. Gdyby filtr „Udostępnij” miał sama [MainActivity] (`singleTop`), system uruchomiłby
 * jej drugą kopię w zadaniu aplikacji udostępniającej, a z nią drugi silnik Fluttera i drugie
 * połączenie z bazą.
 *
 * Prawo do odczytu plików (`content://`) dostaje ta aktywność i traci je przy zamknięciu,
 * więc przekazuje je dalej flagą [Intent.FLAG_GRANT_READ_URI_PERMISSION] na liście [ClipData].
 * Pliki kopiuje dopiero [ShareInChannel], który też odrzuca adresy spoza `content://`
 * i dostawców tej aplikacji (to samo musi robić przy intencji wysłanej wprost do
 * [MainActivity], która jest dostępna z zewnątrz).
 */
class ShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Odtworzenie po śmierci procesu: treść już raz przekazano.
        if (savedInstanceState == null) forward(intent)
        finish()
    }

    private fun forward(source: Intent?) {
        val action = source?.action
        if (action != Intent.ACTION_SEND && action != Intent.ACTION_SEND_MULTIPLE) return
        val streams = ShareInChannel.streams(source).take(ShareInChannel.MAX_FILES)
        val target = Intent(this, MainActivity::class.java).apply {
            this.action = ShareInChannel.ACTION_SHARE
            type = source.type
            ShareInChannel.text(source, Intent.EXTRA_TEXT)?.let { putExtra(Intent.EXTRA_TEXT, it) }
            ShareInChannel.text(source, Intent.EXTRA_SUBJECT)?.let {
                putExtra(Intent.EXTRA_SUBJECT, it)
            }
            if (streams.isNotEmpty()) {
                putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList(streams))
                val clip = ClipData.newRawUri(null, streams.first())
                streams.drop(1).forEach { clip.addItem(ClipData.Item(it)) }
                clipData = clip
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            startActivity(target)
        } catch (error: SecurityException) {
            // Adres, do którego sami nie mamy prawa: nie da się go przekazać. Bez plików
            // zostaje tekst, jeśli był.
            target.removeExtra(Intent.EXTRA_STREAM)
            target.clipData = null
            target.flags = Intent.FLAG_ACTIVITY_NEW_TASK
            target.putExtra(ShareInChannel.EXTRA_UNREADABLE, streams.size)
            startActivity(target)
        }
    }
}
