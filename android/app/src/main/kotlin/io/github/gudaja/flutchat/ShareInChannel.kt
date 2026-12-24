package io.github.gudaja.flutchat

import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Parcelable
import android.provider.OpenableColumns
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.UUID
import java.util.concurrent.Executors

/**
 * Treść udostępniona z innych aplikacji (SYS-05), kanał `flutchat/share_in`.
 *
 * Pliki od razu trafiają do katalogu aplikacji (`noBackupFilesDir/share_in/<paczka>/<n>/data`):
 * prawo do `content://` znika razem z aktywnością, a wysyłka może ruszyć dopiero po
 * odblokowaniu, zalogowaniu albo restarcie (kolejka wysyłek wznawia pliki z dysku). Nazwę
 * i typ z obcej aplikacji oddajemy surowe, przycięte do [MAX_NAME] znaków; bezpieczną nazwę
 * nadaje Dart (`lib/src/share_in/shared_content.dart`), który też sprząta kopie.
 *
 * Protokół: gotowa paczka czeka tutaj, Dart dostaje `available` i odbiera wszystkie czekające
 * przez `take` (także paczkę z zimnego startu, zanim Dart zaczął słuchać).
 */
class ShareInChannel(context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL = "flutchat/share_in"
        const val ACTION_SHARE = "io.github.gudaja.flutchat.action.SHARE_IN"

        /** Ile plików adresów nie dało się przekazać z [ShareActivity]. */
        const val EXTRA_UNREADABLE = "io.github.gudaja.flutchat.extra.UNREADABLE"

        /** Więcej plików naraz nie przyjmujemy (reszta jako pominięte). */
        const val MAX_FILES = 100

        /** Dłuższy tekst jest przycinany (tyle i tak nie zmieści się w wiadomości). */
        const val MAX_TEXT = 100_000

        /** Surowa nazwa z obcej aplikacji, zanim Dart zrobi z niej bezpieczną. */
        const val MAX_NAME = 1_000

        /** Pliku większego niż 2 GiB nie kopiujemy (serwery Rocket.Chat mają limit dużo niższy). */
        const val MAX_BYTES = 2L * 1024 * 1024 * 1024

        /** Tyle miejsca zostawiamy wolne po skopiowaniu. */
        const val RESERVE_BYTES = 200L * 1024 * 1024

        private const val TAG = "flutchat/share_in"

        fun text(intent: Intent, key: String): String? =
            intent.getCharSequenceExtra(key)?.toString()?.take(MAX_TEXT)?.takeIf { it.isNotBlank() }

        /** Adresy plików: `EXTRA_STREAM` (jeden albo lista), a bez niego z [android.content.ClipData]. */
        fun streams(intent: Intent): List<Uri> {
            val found = LinkedHashSet<Uri>()
            when (val extra = streamExtra(intent)) {
                is Uri -> found.add(extra)
                is ArrayList<*> -> extra.filterIsInstance<Uri>().forEach { found.add(it) }
            }
            if (found.isEmpty()) {
                val clip = intent.clipData
                if (clip != null) {
                    for (i in 0 until clip.itemCount) clip.getItemAt(i).uri?.let { found.add(it) }
                }
            }
            return found.toList()
        }

        private fun streamExtra(intent: Intent): Any? {
            val list = if (Build.VERSION.SDK_INT >= 33) {
                intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableArrayListExtra<Parcelable>(Intent.EXTRA_STREAM)
            }
            if (list != null) return list
            return if (Build.VERSION.SDK_INT >= 33) {
                intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra<Parcelable>(Intent.EXTRA_STREAM)
            }
        }
    }

    private val context = context.applicationContext
    private val channel = MethodChannel(messenger, CHANNEL)
    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    /** Paczki gotowe do odebrania (tylko wątek główny). */
    private val ready = ArrayList<Map<String, Any?>>()

    /** Ile paczek jeszcze się kopiuje (tylko wątek główny). */
    private var copying = 0

    private val root: File get() = File(context.noBackupFilesDir, "share_in")

    init {
        channel.setMethodCallHandler(this)
    }

    /** Przyjmuje intencję z [ShareActivity] (albo wysłaną wprost); inne pomija. */
    fun handle(intent: Intent?) {
        if (intent == null || intent.action != ACTION_SHARE) return
        // Start z listy ostatnich aplikacji powtarza intencję, z którą zadanie powstało.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        val text = text(intent, Intent.EXTRA_TEXT)
        val subject = text(intent, Intent.EXTRA_SUBJECT)
        val type = intent.type?.take(MAX_NAME)
        val all = streams(intent)
        val uris = all.take(MAX_FILES)
        val unreadable = intent.getIntExtra(EXTRA_UNREADABLE, 0)
        if (text == null && subject == null && all.isEmpty() && unreadable == 0) return
        copying++
        channel.invokeMethod("copying", copying)
        executor.execute {
            val batch = try {
                copy(text, subject, type, uris, all.size - uris.size, unreadable)
            } catch (error: Exception) {
                Log.w(TAG, "kopiowanie: ${error.javaClass.simpleName}")
                null
            }
            main.post {
                copying--
                if (batch != null) ready.add(batch)
                channel.invokeMethod("available", copying)
            }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "take" -> {
                val batches = ArrayList(ready)
                ready.clear()
                result.success(
                    mapOf("root" to root.absolutePath, "copying" to copying, "batches" to batches),
                )
            }
            else -> result.notImplemented()
        }
    }

    private fun copy(
        text: String?,
        subject: String?,
        type: String?,
        uris: List<Uri>,
        overflow: Int,
        unreadable: Int,
    ): Map<String, Any?> {
        val id = "${System.currentTimeMillis()}-${UUID.randomUUID()}"
        val dir = File(root, id)
        val resolver = context.contentResolver
        val files = ArrayList<Map<String, Any?>>()
        val skipped = ArrayList<Map<String, Any?>>()
        uris.forEachIndexed { index, uri ->
            if (!allowed(uri)) {
                skipped.add(mapOf("reason" to "forbidden"))
                return@forEachIndexed
            }
            val (name, declared) = describe(resolver, uri)
            val mime = try {
                resolver.getType(uri)
            } catch (error: Exception) {
                null
            } ?: type?.takeIf { uris.size == 1 }
            val target = File(dir, "$index/data")
            val free = context.noBackupFilesDir.usableSpace - RESERVE_BYTES
            val limit = minOf(MAX_BYTES, maxOf(0L, free))
            if (declared > limit) {
                skipped.add(mapOf("name" to name, "reason" to "tooLarge", "size" to declared))
                return@forEachIndexed
            }
            when (val size = save(resolver, uri, target, limit)) {
                null -> skipped.add(mapOf("name" to name, "reason" to "unreadable"))
                -1L -> skipped.add(mapOf("name" to name, "reason" to "tooLarge", "size" to declared))
                else -> files.add(
                    mapOf(
                        "path" to target.absolutePath,
                        "name" to name,
                        "mimeType" to mime?.take(MAX_NAME),
                        "size" to size,
                    ),
                )
            }
        }
        repeat(overflow) { skipped.add(mapOf("reason" to "tooMany")) }
        repeat(unreadable) { skipped.add(mapOf("reason" to "unreadable")) }
        if (files.isEmpty()) dir.deleteRecursively()
        return mapOf(
            "id" to id,
            "dir" to dir.absolutePath,
            "text" to text,
            "subject" to subject,
            "files" to files,
            "skipped" to skipped,
        )
    }

    /**
     * Tylko `content://` od innej aplikacji. `file://` i dostawcy tej aplikacji dawałyby obcej
     * aplikacji dostęp do naszych prywatnych plików (baza, klucze), które poszłyby na serwer.
     */
    private fun allowed(uri: Uri): Boolean {
        if (uri.scheme != ContentResolver.SCHEME_CONTENT) return false
        val authority = uri.authority ?: return false
        val provider = context.packageManager.resolveContentProvider(authority, 0)
        return provider == null || provider.packageName != context.packageName
    }

    /** Nazwa (surowa, przycięta) i deklarowany rozmiar (-1: nieznany). */
    private fun describe(resolver: ContentResolver, uri: Uri): Pair<String?, Long> {
        var name: String? = null
        var size = -1L
        try {
            resolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameColumn = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    val sizeColumn = cursor.getColumnIndex(OpenableColumns.SIZE)
                    if (nameColumn >= 0 && !cursor.isNull(nameColumn)) name = cursor.getString(nameColumn)
                    if (sizeColumn >= 0 && !cursor.isNull(sizeColumn)) size = cursor.getLong(sizeColumn)
                }
            }
        } catch (error: Exception) {
            Log.w(TAG, "opis pliku: ${error.javaClass.simpleName}")
        }
        if (name.isNullOrBlank()) name = uri.lastPathSegment
        return Pair(name?.take(MAX_NAME), size)
    }

    /** Rozmiar kopii; -1, gdy przekroczyła [limit]; null, gdy nie dało się czytać. */
    private fun save(resolver: ContentResolver, uri: Uri, target: File, limit: Long): Long? {
        target.parentFile?.mkdirs()
        try {
            val input = resolver.openInputStream(uri) ?: return null
            var total = 0L
            input.use { source ->
                target.outputStream().use { out ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val read = source.read(buffer)
                        if (read < 0) break
                        total += read
                        if (total > limit) {
                            out.close()
                            target.delete()
                            return -1L
                        }
                        out.write(buffer, 0, read)
                    }
                }
            }
            return total
        } catch (error: SecurityException) {
            Log.w(TAG, "brak prawa do pliku")
        } catch (error: IOException) {
            Log.w(TAG, "odczyt pliku: ${error.javaClass.simpleName}")
        }
        target.delete()
        return null
    }
}
