// Stampare un documento e salvarne una copia fuori dall'app (Download, File, Drive…).
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../app.dart';
import '../dati/lettura.dart';
import '../dati/conto.dart';
import '../dati/modelli.dart';
import '../dati/scheda.dart';
import '../tema.dart';
import 'comuni.dart';

/// Il carattere dei PDF fatti qui: quello di serie dei PDF non ha l'euro e tante lettere accentate.
Future<pw.ThemeData> _tema() async => pw.ThemeData.withFont(
      base: pw.Font.ttf(await rootBundle.load('assets/font/Roboto-Regular.ttf')),
      bold: pw.Font.ttf(await rootBundle.load('assets/font/Roboto-Bold.ttf')),
    );

/// I fogli in un PDF orizzontale, una tabella per foglio.
Future<Uint8List> pdfDaFogli(String titolo, List<Foglio> fogli) async {
  final doc = pw.Document(theme: await _tema(), title: titolo);
  final grigio = PdfColor.fromInt(0xFFCBD5E1);
  for (final f in fogli) {
    final righe = f.righe;
    final colonne = righe.fold(0, (m, r) => r.length > m ? r.length : m);
    if (colonne == 0) continue;
    // colonne larghe quanto il testo più lungo, entro limiti leggibili
    final larghe = <int, pw.TableColumnWidth>{
      for (var k = 0; k < colonne; k++)
        k: pw.FlexColumnWidth(righe.fold(3, (m, r) => k < r.length && r[k].length > m ? r[k].length : m).clamp(3, 40).toDouble()),
    };
    doc.addPage(pw.MultiPage(
      pageFormat: colonne > 5 ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(24),
      header: (_) => fogli.length > 1 && f.nome.isNotEmpty
          ? pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 6),
              child: pw.Text(f.nome, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)))
          : pw.SizedBox(),
      footer: (c) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text('${c.pageNumber} / ${c.pagesCount}', style: const pw.TextStyle(fontSize: 8))),
      build: (_) => [
        pw.Table(
          border: pw.TableBorder.all(color: grigio, width: .5),
          columnWidths: larghe,
          children: [
            for (final r in righe)
              pw.TableRow(children: [
                for (var k = 0; k < colonne; k++)
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                    child: pw.Text(k < r.length ? r[k] : '', style: pw.TextStyle(fontSize: colonne > 12 ? 6.5 : 8.5)),
                  ),
              ]),
          ],
        ),
      ],
    ));
  }
  if (fogli.every((f) => f.righe.isEmpty)) {
    doc.addPage(pw.Page(build: (_) => pw.Center(child: pw.Text('Il foglio è vuoto'))));
  }
  return doc.save();
}

/// Un testo (Word, txt…) in un PDF A4.
Future<Uint8List> pdfDaTesto(String titolo, String testo) async {
  final doc = pw.Document(theme: await _tema(), title: titolo);
  // paragrafi corti: un pezzo di testo non può stare a cavallo di due pagine
  final pezzi = <String>[];
  for (final p in testo.split('\n')) {
    for (var i = 0; i < p.length || i == 0; i += 1200) {
      pezzi.add(p.length <= i + 1200 ? p.substring(i) : p.substring(i, i + 1200));
    }
  }
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(40),
    build: (_) => [for (final p in pezzi) pw.Text(p.isEmpty ? ' ' : p, style: const pw.TextStyle(fontSize: 11, lineSpacing: 2))],
  ));
  return doc.save();
}

/// Apre la finestra di stampa del telefono. [letto] = fogli o testo già letti dal lettore, se ci sono.
Future<void> stampaDocumento(BuildContext context, Documento d, {Uint8List? contenuto, Object? letto}) async {
  try {
    final b = contenuto ?? await archivio.fileDi(d).readAsBytes();
    final leggibile = d.estensione != 'xls' && d.estensione != 'doc';
    final Uint8List pdf;
    switch (d.tipo) {
      case TipoDoc.pdf:
        pdf = b;
      case TipoDoc.immagine:
        pdf = await pdfDaImmagini([b]);
      case TipoDoc.excel when leggibile:
        final f = letto is List<Foglio> ? letto : await compute(leggiDocumento, (d.estensione, b)) as List<Foglio>;
        pdf = await pdfDaFogli(d.nome, f);
      case TipoDoc.word when leggibile:
        final t = letto is String ? letto : await compute(leggiDocumento, (d.estensione, b)) as String;
        pdf = await pdfDaTesto(d.nome, t);
      default:
        if (context.mounted) avviso(context, 'Questo tipo di file si stampa dall\'app che lo apre: tocca «Apri con un\'altra app».');
        return;
    }
    await Printing.layoutPdf(onLayout: (_) async => pdf, name: d.nome);
  } catch (e) {
    if (context.mounted) avviso(context, fraseErrore('Non sono riuscito a preparare la stampa.', e));
  }
}

/// Salva una copia dove vuoi tu (Download, File, Drive…): il documento resta anche qui.
Future<void> salvaCopia(BuildContext context, Documento d) async {
  try {
    final b = await archivio.fileDi(d).readAsBytes();
    final dove = await FilePicker.saveFile(fileName: d.nome, bytes: b, dialogTitle: 'Dove salvo la copia?');
    if (dove != null && context.mounted) avviso(context, 'Copia salvata');
  } catch (e) {
    if (context.mounted) avviso(context, fraseErrore('Non sono riuscito a salvare la copia.', e));
  }
}

/// Una scheda lavori in un PDF A4, da stampare o mandare al cliente: testata, righe, totale, note.
/// L'intestazione dell'attività in righe da stampare: il nome, poi indirizzo, P. IVA, contatti. Vuota = niente.
(String, List<String>) righeIntestazione(Map<String, String> i) {
  String v(String k) => (i[k] ?? '').trim();
  final luogo = [v('cap'), v('citta'), if (v('provincia').isNotEmpty) '(${v('provincia')})'].where((x) => x.isNotEmpty).join(' ');
  final fiscali = [
    if (v('piva').isNotEmpty) 'P. IVA ${v('piva')}',
    if (v('codiceFiscale').isNotEmpty && v('codiceFiscale') != v('piva')) 'C.F. ${v('codiceFiscale')}',
  ].join(' · ');
  final contatti = [
    if (v('telefono').isNotEmpty) 'Tel. ${v('telefono')}',
    v('email'),
    v('sito'),
  ].where((x) => x.isNotEmpty).join(' · ');
  return (
    v('ragioneSociale'),
    [
      [v('indirizzo'), luogo].where((x) => x.isNotEmpty).join(', '),
      fiscali,
      contatti,
      if (v('pec').isNotEmpty) 'PEC ${v('pec')}',
    ].where((x) => x.isNotEmpty).toList(),
  );
}

/// La tabella delle righe di una scheda (anche nello storico). Sconto e IVA solo se qualche riga li ha: le schede di
/// sempre restano come prima. Nell'accettazione i prezzi a zero restano in bianco e ci sono [vuote] righe da riempire.
pw.Widget _tabellaRighe(Scheda s, {int vuote = 0}) {
  final grigio = PdfColor.fromInt(0xFFCBD5E1);
  final chiaro = PdfColor.fromInt(0xFFF1F5F9);
  final righe = s.righe.where((r) => !r.vuota).toList();
  final acc = s.accettazione;
  final conSconto = s.conSconto, conIva = s.conIva;
  final extra = (conSconto ? 1 : 0) + (conIva ? 1 : 0);
  String prezzo(int c) => acc && c == 0 ? '' : euro(c);
  String perCento(double x) => x > 0 ? '${numeroScritto(x)}%' : '';
  pw.Widget cella(String t, {bool grassetto = false, bool destra = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        child: pw.Text(t,
            textAlign: destra ? pw.TextAlign.right : pw.TextAlign.left,
            style: pw.TextStyle(fontSize: 9.5, fontWeight: grassetto ? pw.FontWeight.bold : null)),
      );
  return pw.Table(
        border: pw.TableBorder(horizontalInside: pw.BorderSide(color: grigio, width: .5), bottom: pw.BorderSide(color: grigio)),
        columnWidths: {
          for (var k = 0; k < s.colonne.length; k++)
            k: pw.FlexColumnWidth(s.colonne[k].toLowerCase().startsWith('desc') ||
                    s.colonne[k].toLowerCase().startsWith('lavoraz') ||
                    s.colonne.length == 1
                ? 5
                : 2),
          s.colonne.length: const pw.FlexColumnWidth(1.2),
          s.colonne.length + 1: const pw.FlexColumnWidth(1.8),
          s.colonne.length + 2: pw.FlexColumnWidth(extra > 0 ? 1.1 : 1.9),
          if (extra > 1) s.colonne.length + 3: const pw.FlexColumnWidth(1.1),
          s.colonne.length + 2 + extra: const pw.FlexColumnWidth(1.9),
        },
        children: [
          pw.TableRow(decoration: pw.BoxDecoration(color: chiaro), children: [
            for (final c in s.colonne) cella(c, grassetto: true),
            cella(s.nomeQuantita, grassetto: true, destra: true),
            cella('Prezzo', grassetto: true, destra: true),
            if (conSconto) cella('Sconto', grassetto: true, destra: true),
            if (conIva) cella('IVA', grassetto: true, destra: true),
            cella('Importo', grassetto: true, destra: true),
          ]),
          for (final r in righe)
            pw.TableRow(children: [
              for (var k = 0; k < s.colonne.length; k++) cella(k < r.testi.length ? r.testi[k] : ''),
              cella(numeroScritto(r.quante), destra: true),
              cella(prezzo(r.prezzo), destra: true),
              if (conSconto) cella(perCento(r.sconto), destra: true),
              if (conIva) cella(perCento(r.iva), destra: true),
              cella(prezzo(r.importo), destra: true),
            ]),
          for (var i = 0; i < vuote; i++)
            pw.TableRow(children: [
              for (var k = 0; k < s.colonne.length + 3 + extra; k++) pw.SizedBox(height: 22),
            ]),
        ],
      );
}

/// Lo storico dei lavori di un cliente in un solo PDF: ogni scheda con data, dati, righe e totale, poi il totale di tutte.
Future<Uint8List> pdfStorico(List<Scheda> lavori,
    {String cliente = '', List<String> contatti = const [], Map<String, String>? intestazione}) async {
  final doc = pw.Document(theme: await _tema(), title: 'Storico lavori $cliente'.trim());
  final dati = intestazione ?? impostazioni.intestazione;
  final (attivita, righeAttivita) = righeIntestazione(dati);
  final navyPdf = PdfColor.fromInt(0xFF0F172A);
  final accentoPdf = PdfColor.fromInt(0xFFEA580C);
  final grigio = PdfColor.fromInt(0xFFCBD5E1);
  final imponibile = lavori.fold(0, (a, s) => a + s.imponibile);
  final iva = lavori.fold(0, (a, s) => a + s.iva);
  final totale = imponibile + iva;
  final oggi = DateTime.now();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(36),
    footer: (c) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('${c.pageNumber} / ${c.pagesCount}', style: const pw.TextStyle(fontSize: 8))),
    build: (_) => [
      if (attivita.isNotEmpty || righeAttivita.isNotEmpty) ...[
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          if (attivita.isNotEmpty)
            pw.Text(attivita, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: navyPdf)),
          for (final r in righeAttivita) pw.Text(r, style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
        ]),
        pw.Container(height: .6, color: grigio, margin: const pw.EdgeInsets.only(top: 8, bottom: 14)),
      ],
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('Storico lavori', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: navyPdf)),
            pw.SizedBox(height: 3),
            pw.Text('${lavori.length == 1 ? '1 lavoro' : '${lavori.length} lavori'} · al ${giornoScritto(oggi)}',
                style: const pw.TextStyle(fontSize: 10.5)),
          ]),
        ),
        if (cliente.trim().isNotEmpty)
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            pw.Text('CLIENTE', style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600, fontWeight: pw.FontWeight.bold)),
            pw.Text(cliente.trim(), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
            for (final c in contatti.where((c) => c.trim().isNotEmpty)) pw.Text(c.trim(), style: const pw.TextStyle(fontSize: 9)),
          ]),
      ]),
      pw.Container(height: 2, color: accentoPdf, margin: const pw.EdgeInsets.symmetric(vertical: 12)),
      for (final s in lavori) ...[
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Expanded(
            child: pw.Text([giornoScritto(s.data), s.titolo].join(' · '),
                style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: navyPdf)),
          ),
          pw.Text(euro(s.totale), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: navyPdf)),
        ]),
        if (s.campi.any((c) => c.valore.trim().isNotEmpty))
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 2),
            child: pw.Text(
                s.campi.where((c) => c.valore.trim().isNotEmpty).map((c) => '${c.nome}: ${c.valore.trim()}').join('   '),
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
          ),
        pw.SizedBox(height: 5),
        if (s.righe.any((r) => !r.vuota)) _tabellaRighe(s),
        if (s.iva > 0)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 4, right: 5),
            child: pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Text('Imponibile ${euro(s.imponibile)} · IVA ${euro(s.iva)} · Totale ${euro(s.totale)}',
                  style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
            ),
          ),
        pw.SizedBox(height: 16),
      ],
      if (iva > 0)
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Padding(
            padding: const pw.EdgeInsets.only(right: 14, bottom: 6),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text('Imponibile  ${euro(imponibile)}', style: const pw.TextStyle(fontSize: 10.5)),
              pw.SizedBox(height: 2),
              pw.Text('IVA  ${euro(iva)}', style: const pw.TextStyle(fontSize: 10.5)),
            ]),
          ),
        ),
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: pw.BoxDecoration(color: navyPdf, borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Text('Totale di tutti i lavori  ${euro(totale)}',
              style: pw.TextStyle(color: PdfColors.white, fontSize: 14, fontWeight: pw.FontWeight.bold)),
        ),
      ),
    ],
  ));
  return doc.save();
}

Future<Uint8List> pdfDaScheda(Scheda s,
    {String cliente = '', List<String> contatti = const [], Map<String, String>? intestazione}) async {
  final doc = pw.Document(theme: await _tema(), title: s.titolo);
  final dati = intestazione ?? impostazioni.intestazione;
  final (attivita, righeAttivita) = righeIntestazione(dati);
  final piede = [if ((dati['iban'] ?? '').trim().isNotEmpty) 'IBAN ${dati['iban']!.trim()}', (dati['noteFooter'] ?? '').trim()]
      .where((r) => r.isNotEmpty);
  final navyPdf = PdfColor.fromInt(0xFF0F172A);
  final accentoPdf = PdfColor.fromInt(0xFFEA580C);
  final grigio = PdfColor.fromInt(0xFFCBD5E1);
  final righe = s.righe.where((r) => !r.vuota).toList();
  // l'accettazione si stampa da riempire a penna: righe vuote per ricambi e lavori fatti, prezzi a zero lasciati in bianco
  final acc = s.accettazione;
  final vuote = acc ? (righe.length < 12 ? 15 - righe.length : 3) : 0;
  final soldi = !acc || s.totale > 0;
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(36),
    footer: (c) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('${c.pageNumber} / ${c.pagesCount}', style: const pw.TextStyle(fontSize: 8))),
    build: (_) => [
      // intestazione dell'attività (Impostazioni → La tua attività)
      if (attivita.isNotEmpty || righeAttivita.isNotEmpty) ...[
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          if (attivita.isNotEmpty)
            pw.Text(attivita, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: navyPdf)),
          for (final r in righeAttivita) pw.Text(r, style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
        ]),
        pw.Container(height: .6, color: grigio, margin: const pw.EdgeInsets.only(top: 8, bottom: 14)),
      ],
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(s.titolo, style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: navyPdf)),
            pw.SizedBox(height: 3),
            pw.Text('Data: ${giornoScritto(s.data)}', style: const pw.TextStyle(fontSize: 10.5)),
          ]),
        ),
        if (cliente.trim().isNotEmpty)
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            pw.Text('CLIENTE', style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600, fontWeight: pw.FontWeight.bold)),
            pw.Text(cliente.trim(), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
            for (final c in contatti.where((c) => c.trim().isNotEmpty)) pw.Text(c.trim(), style: const pw.TextStyle(fontSize: 9)),
          ]),
      ]),
      pw.Container(height: 2, color: accentoPdf, margin: const pw.EdgeInsets.symmetric(vertical: 12)),
      if (s.campi.any((c) => c.valore.trim().isNotEmpty))
        pw.Wrap(spacing: 22, runSpacing: 8, children: [
          for (final c in s.campi.where((c) => c.valore.trim().isNotEmpty))
            pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(c.nome.toUpperCase(),
                  style: pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600, fontWeight: pw.FontWeight.bold)),
              pw.Text(c.valore.trim(), style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
            ]),
        ]),
      pw.SizedBox(height: 16),
      // il problema che racconta il cliente, prima dei lavori; vuoto = righe per scriverlo a mano
      if (acc) ...[
        pw.Text('PROBLEMA RIFERITO DAL CLIENTE',
            style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.Container(
          width: double.infinity,
          constraints: const pw.BoxConstraints(minHeight: 54),
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: grigio), borderRadius: pw.BorderRadius.circular(4)),
          child: pw.Text(s.note.trim(), style: const pw.TextStyle(fontSize: 10, lineSpacing: 2)),
        ),
        pw.SizedBox(height: 14),
        pw.Text('LAVORI E RICAMBI', style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
      ],
      _tabellaRighe(s, vuote: vuote),
      pw.SizedBox(height: 10),
      if (soldi && s.iva > 0)
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Padding(
            padding: const pw.EdgeInsets.only(right: 14, bottom: 6),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text('Imponibile  ${euro(s.imponibile)}', style: const pw.TextStyle(fontSize: 10.5)),
              pw.SizedBox(height: 2),
              pw.Text('IVA  ${euro(s.iva)}', style: const pw.TextStyle(fontSize: 10.5)),
            ]),
          ),
        ),
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: soldi
              ? pw.BoxDecoration(color: navyPdf, borderRadius: pw.BorderRadius.circular(6))
              : pw.BoxDecoration(border: pw.Border.all(color: navyPdf), borderRadius: pw.BorderRadius.circular(6)),
          // senza prezzi il totale resta in bianco, da scrivere a penna
          child: soldi
              ? pw.Text('Totale  ${euro(s.totale)}',
                  style: pw.TextStyle(color: PdfColors.white, fontSize: 14, fontWeight: pw.FontWeight.bold))
              : pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
                  pw.Text('Totale', style: pw.TextStyle(color: navyPdf, fontSize: 14, fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(width: 110, height: 18),
                ]),
        ),
      ),
      if (!acc && s.note.trim().isNotEmpty) ...[
        pw.SizedBox(height: 18),
        pw.Text('NOTE', style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 3),
        pw.Text(s.note.trim(), style: const pw.TextStyle(fontSize: 10, lineSpacing: 2)),
      ],
      // l'accettazione si firma: il cliente lascia il veicolo (o l'oggetto) per i lavori scritti sopra
      if (s.accettazione) ...[
        pw.SizedBox(height: 36),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
            pw.Container(width: 200, height: .6, color: navyPdf),
            pw.SizedBox(height: 4),
            pw.Text('Firma del cliente per accettazione', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
          ]),
        ]),
      ],
      for (final r in piede) ...[
        pw.SizedBox(height: 14),
        pw.Text(r, style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
      ],
    ],
  ));
  return doc.save();
}
