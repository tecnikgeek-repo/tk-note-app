package it.pietrodefilippis.tknote

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * tk-note e tk-clienti lavorano in coppia quando sono installate tutte e due: tk-clienti manda qui il PDF del
 * preventivo, il conto da incassare e i dati del cliente; da qui si apre tk-clienti per fare un preventivo al
 * cliente della cartella. Se l'altra app non c'è, l'app consiglia di installarla (Google Play).
 * Gemello di TkCoppia.kt di tk-clienti: stessi nomi delle azioni e dei campi.
 */
object TkCoppia {
    const val QUI = "it.pietrodefilippis.tknote.DA_TKCLIENTI"
    const val LA = "it.pietrodefilippis.tkclienti.DA_TKNOTE"
    const val TKCLIENTI = "it.pietrodefilippis.tkclienti"
    private const val MASSIMO = 60L * 1024 * 1024

    private var canale: MethodChannel? = null

    /** Arrivati prima che l'app fosse pronta: in fila, mai uno al posto dell'altro (si perdeva il secondo). */
    private val coda = mutableListOf<Map<String, Any?>>()
    private var pronto = false

    fun registra(engine: FlutterEngine, a: Activity) {
        pronto = false
        leggi(a, a.intent)?.let { coda.add(it) }
        canale = MethodChannel(engine.dartExecutor.binaryMessenger, "tk-note/coppia").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "installata" -> result.success(installata(a, call.argument<String>("pacchetto") ?: TKCLIENTI))
                    "iniziale" -> { result.success(coda.toList()); coda.clear(); pronto = true }
                    "apri" -> result.success(apri(a, call.argument<Map<String, Any?>>("dati") ?: emptyMap()))
                    "store" -> { store(a, call.argument<String>("pacchetto") ?: TKCLIENTI); result.success(true) }
                    "dispositivo" -> result.success(nomeDispositivo())
                    else -> result.notImplemented()
                }
            }
        }
    }

    /** Arrivato mentre l'app era già aperta. */
    fun nuovo(a: Activity, i: Intent) {
        val m = leggi(a, i) ?: return
        val c = canale
        if (c != null && pronto) c.invokeMethod("arrivato", m) else coda.add(m)
    }

    fun installata(a: Activity, pacchetto: String) =
        try { a.packageManager.getPackageInfo(pacchetto, 0); true } catch (_: Exception) { false }

    /** I dati mandati da tk-clienti; il file allegato si copia subito (il permesso di leggerlo dura poco). */
    private fun leggi(a: Activity, i: Intent?): Map<String, Any?>? {
        if (i == null || i.action != QUI) return null
        i.action = null // letto una volta sola, anche se l'attività si ricrea
        // tutti i campi di testo arrivati (cosa, cliente, nome, titolo, importo, fattura…): un elenco fisso
        // perdeva quelli nuovi, come il titolo del conto
        val m = mutableMapOf<String, Any?>()
        i.extras?.keySet()?.forEach { k -> i.getStringExtra(k)?.let { m[k] = it } }
        @Suppress("DEPRECATION")
        val uri = (i.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri) ?: i.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri
        if (uri != null) {
            try {
                val cartella = File(a.cacheDir, "da-tkclienti").apply { mkdirs() }
                val nome = (i.getStringExtra("nome") ?: "documento.pdf").replace(Regex("[\\\\/:*?\"<>|]"), " ").take(120)
                val f = File(cartella, "${System.currentTimeMillis()}-$nome")
                a.contentResolver.openInputStream(uri)?.use { dentro ->
                    f.outputStream().use { fuori ->
                        val b = ByteArray(64 * 1024)
                        var tot = 0L
                        while (true) {
                            val n = dentro.read(b)
                            if (n < 0) break
                            tot += n
                            if (tot > MASSIMO) throw IllegalStateException("troppo grande")
                            fuori.write(b, 0, n)
                        }
                    }
                }
                m["percorso"] = f.absolutePath
            } catch (_: Exception) {
                m["errore"] = "file"
            }
        }
        return m
    }

    /** Apre tk-clienti con i dati del cliente (fare un preventivo, aprire la scheda). */
    private fun apri(a: Activity, dati: Map<String, Any?>): Boolean {
        val i = Intent(LA).setPackage(TKCLIENTI).addFlags(
            Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        for ((k, v) in dati) if (v != null) i.putExtra(k, v.toString())
        return try { a.startActivity(i); true } catch (_: ActivityNotFoundException) { false }
    }

    fun store(a: Activity, pacchetto: String) {
        try {
            a.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$pacchetto"))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (_: ActivityNotFoundException) {
            a.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$pacchetto"))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    /** «Samsung SM-A536B»: il nome con cui gli altri dispositivi vedono questo telefono. */
    private fun nomeDispositivo(): String {
        val marca = android.os.Build.MANUFACTURER.orEmpty().replaceFirstChar { it.uppercase() }
        val modello = android.os.Build.MODEL.orEmpty()
        return if (modello.lowercase().startsWith(marca.lowercase())) modello else "$marca $modello".trim()
    }
}
