package it.pietrodefilippis.tknote

import android.content.Intent
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FragmentActivity: serve allo sblocco con impronta/volto (local_auth)
class MainActivity : FlutterFragmentActivity() {
    private var canale: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        TkAggiornamento.registra(flutterEngine, this)
        TkCoppia.registra(flutterEngine, this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tk-note/documenti").setMethodCallHandler { call, result ->
            if (call.method == "apri") {
                result.success(TkDocumenti.apri(this, call.argument<String>("percorso")!!, call.argument<String>("nome")!!))
            } else {
                result.notImplemented()
            }
        }
        canale = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tk-note/riquadri").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "aggiorna" -> {
                        TkRiquadro.memoria(this@MainActivity).edit().putString("note", call.arguments as String).apply()
                        TkRiquadro.ridisegnaTutti(this@MainActivity)
                        result.success(null)
                    }
                    "metti" -> result.success(TkRiquadro.metti(this@MainActivity, call.arguments as Int))
                    "notaIniziale" -> {
                        val id = intent?.getIntExtra(TkRiquadro.NOTA, 0) ?: 0
                        intent?.removeExtra(TkRiquadro.NOTA)
                        result.success(id)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        TkCoppia.nuovo(this, intent)
        val id = intent.getIntExtra(TkRiquadro.NOTA, 0)
        intent.removeExtra(TkRiquadro.NOTA)
        if (id != 0) canale?.invokeMethod("apri", id)
    }
}
