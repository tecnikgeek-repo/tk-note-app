package it.pietrodefilippis.tknote

// Apre un documento con un'altra app dandole il permesso di salvarci sopra: le modifiche restano nella cartella di tk-note.
// Copyright (C) 2026 Pietro De Filippis (TecnikGeek) — AGPL-3.0-or-later, vedi COPYING
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import java.io.File

class TkDocumenti : FileProvider(R.xml.documenti) {
    companion object {
        /** Falso se sul telefono non c'è un'app adatta. */
        fun apri(a: Activity, percorso: String, nome: String): Boolean {
            val uri = getUriForFile(a, a.packageName + ".documenti", File(percorso), nome)
            val est = nome.substringAfterLast('.', "").lowercase()
            val tipo = MimeTypeMap.getSingleton().getMimeTypeFromExtension(est) ?: "*/*"
            val i = Intent(Intent.ACTION_VIEW).setDataAndType(uri, tipo)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            i.clipData = ClipData.newRawUri(nome, uri)
            return try {
                a.startActivity(i)
                true
            } catch (e: ActivityNotFoundException) {
                false
            }
        }
    }
}
