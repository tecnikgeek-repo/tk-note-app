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
import '../dati/modelli.dart';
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
