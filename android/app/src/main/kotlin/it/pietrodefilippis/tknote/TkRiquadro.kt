package it.pietrodefilippis.tknote

// Riquadro con una nota sulla schermata Home. I testi li manda Flutter (lib/dati/riquadri.dart) e restano nelle
// preferenze private dell'app; ogni riquadro ricorda il numero della sua nota.
// Copyright (C) 2026 Pietro De Filippis (TecnikGeek) — AGPL-3.0-or-later, vedi COPYING
import android.app.Activity
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.widget.ArrayAdapter
import android.widget.ListView
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject

class TkRiquadro : AppWidgetProvider() {
    override fun onUpdate(c: Context, m: AppWidgetManager, ids: IntArray) = ids.forEach { disegna(c, m, it) }

    override fun onDeleted(c: Context, ids: IntArray) {
        val e = memoria(c).edit()
        ids.forEach { e.remove("riquadro_$it") }
        e.apply()
    }

    companion object {
        const val NOTA = "tk_nota"

        fun memoria(c: Context) = c.getSharedPreferences("riquadri", Context.MODE_PRIVATE)!!

        fun note(c: Context): JSONArray = try {
            JSONArray(memoria(c).getString("note", "[]"))
        } catch (e: Exception) {
            JSONArray()
        }

        private fun trova(c: Context, id: Int): JSONObject? {
            val l = note(c)
            for (i in 0 until l.length()) if (l.getJSONObject(i).getInt("id") == id) return l.getJSONObject(i)
            return null
        }

        fun associa(c: Context, riquadro: Int, nota: Int) {
            memoria(c).edit().putInt("riquadro_$riquadro", nota).commit()
            disegna(c, AppWidgetManager.getInstance(c), riquadro)
        }

        fun ridisegnaTutti(c: Context) {
            val m = AppWidgetManager.getInstance(c)
            m.getAppWidgetIds(ComponentName(c, TkRiquadro::class.java)).forEach { disegna(c, m, it) }
        }

        fun disegna(c: Context, m: AppWidgetManager, riquadro: Int) {
            val id = memoria(c).getInt("riquadro_$riquadro", 0)
            val n = trova(c, id)
            val v = RemoteViews(c.packageName, R.layout.riquadro)
            v.setTextViewText(R.id.titolo, n?.getString("titolo") ?: "Nota non trovata")
            v.setTextViewText(R.id.testo, n?.getString("testo") ?: "Tocca per aprire tk-note")
            v.setInt(R.id.foglio, "setBackgroundColor", n?.getLong("fondo")?.toInt() ?: 0xFFFEF9C3.toInt())
            v.setInt(R.id.striscia, "setBackgroundColor", n?.getLong("striscia")?.toInt() ?: 0xFFEAB308.toInt())
            val apri = Intent(c, MainActivity::class.java)
                .setAction("tk_nota_$id")
                .putExtra(NOTA, if (n == null) 0 else id)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            v.setOnClickPendingIntent(
                R.id.foglio,
                PendingIntent.getActivity(c, riquadro, apri, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            )
            m.updateAppWidget(riquadro, v)
        }

        /** Chiede al telefono di mettere la nota sulla Home. Falso se la schermata Home non lo permette. */
        fun metti(c: Context, nota: Int): Boolean {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
            val m = AppWidgetManager.getInstance(c)
            if (!m.isRequestPinAppWidgetSupported) return false
            // il telefono aggiunge il numero del riquadro all'intent: per questo deve poter essere completato
            val modificabile = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
            val fatto = PendingIntent.getBroadcast(
                c, nota, Intent(c, TkRiquadroMesso::class.java).putExtra(NOTA, nota),
                PendingIntent.FLAG_UPDATE_CURRENT or modificabile
            )
            return m.requestPinAppWidget(ComponentName(c, TkRiquadro::class.java), null, fatto)
        }
    }
}

/** Il riquadro chiesto dall'app è stato messo: lo collega alla sua nota. */
class TkRiquadroMesso : android.content.BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        val riquadro = i.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, 0)
        val nota = i.getIntExtra(TkRiquadro.NOTA, 0)
        if (riquadro != 0 && nota != 0) TkRiquadro.associa(c, riquadro, nota)
    }
}

/** Riquadro aggiunto dal menu dei widget: si sceglie quale nota mostrare. */
class TkScegliNota : Activity() {
    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        setResult(RESULT_CANCELED)
        val riquadro = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, 0)
        if (riquadro == 0) return finish()
        title = "Scegli una nota"
        val note = TkRiquadro.note(this)
        val lista = ListView(this)
        lista.fitsSystemWindows = true
        val nomi = (0 until note.length()).map { note.getJSONObject(it).getString("titolo") }
        lista.adapter = ArrayAdapter(
            this, android.R.layout.simple_list_item_1, nomi.ifEmpty { listOf("Non ci sono note: scrivine una in tk-note") }
        )
        lista.setOnItemClickListener { _, _, i, _ ->
            if (i < note.length()) {
                TkRiquadro.associa(this, riquadro, note.getJSONObject(i).getInt("id"))
                setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, riquadro))
            }
            finish()
        }
        setContentView(lista)
    }
}
