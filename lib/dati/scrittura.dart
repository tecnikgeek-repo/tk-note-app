// Scrive i fogli fatti o cambiati dentro tk-note: Excel (.xlsx) e CSV.
// L'xlsx è il minimo che Excel, LibreOffice e Google Fogli aprono senza lamentarsi: testi, numeri,
// larghezza delle colonne. Formule, colori e bordi non ci sono.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'lettura.dart';

/// Lo scrive nei file fatti qui: così si sa che si possono riscrivere senza perdere niente.
const firmaTkNote = '<Application>tk-note</Application>';

/// Vero se l'xlsx l'ha scritto tk-note (riscriverlo non toglie formule o colori che non ha).
bool scrittoDaTkNote(Uint8List b) {
  try {
    final f = ZipDecoder().decodeBytes(b).findFile('docProps/app.xml');
    return f != null && utf8.decode(f.readBytes()!, allowMalformed: true).contains(firmaTkNote);
  } catch (_) {
    return false;
  }
}

/// Un numero scritto all'italiana («1.250,50», «-3», «0,5») o col punto («12.5»). Null se è un testo:
/// anche i codici con lo zero davanti («00123», telefoni) restano testi.
({double valore, bool decimali})? numeroDa(String s) {
  final t = s.trim();
  if (t.isEmpty || t.length > 18) return null;
  if (RegExp(r'^-?0\d').hasMatch(t)) return null;
  if (RegExp(r'^-?\d{1,3}(\.\d{3})+(,\d+)?$').hasMatch(t) || RegExp(r'^-?\d+,\d+$').hasMatch(t)) {
    return (valore: double.parse(t.replaceAll('.', '').replaceAll(',', '.')), decimali: true);
  }
  if (RegExp(r'^-?\d+(\.\d+)?$').hasMatch(t)) return (valore: double.parse(t), decimali: false);
  return null;
}

String _x(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

String nomeColonna(int k) {
  var n = k + 1, s = '';
  while (n > 0) {
    final r = (n - 1) % 26;
    s = String.fromCharCode(65 + r) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

/// Toglie le righe e le colonne vuote in fondo.
List<List<String>> potate(List<List<String>> righe) {
  final r = [
    for (final x in righe) [...x]
  ];
  for (final x in r) {
    while (x.isNotEmpty && x.last.trim().isEmpty) {
      x.removeLast();
    }
  }
  while (r.isNotEmpty && r.last.isEmpty) {
    r.removeLast();
  }
  return r;
}

Uint8List scriviXlsx(List<Foglio> fogli) {
  if (fogli.isEmpty) fogli = [Foglio('Foglio1', [])];
  final a = Archive();
  void metti(String nome, String testo) {
    final b = utf8.encode(testo);
    a.addFile(ArchiveFile(nome, b.length, b));
  }

  const intestazione = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';
  final nomi = <String>[];
  for (final (i, f) in fogli.indexed) {
    // nomi dei fogli: unici, al massimo 31 caratteri, senza i simboli che Excel rifiuta
    var n = f.nome.replaceAll(RegExp(r'[\\/*?:\[\]]'), ' ').trim();
    if (n.isEmpty) n = 'Foglio${i + 1}';
    if (n.length > 31) n = n.substring(0, 31);
    var u = n, k = 2;
    while (nomi.any((x) => x.toLowerCase() == u.toLowerCase())) {
      u = '${n.length > 27 ? n.substring(0, 27) : n} (${k++})';
    }
    nomi.add(u);
  }

  metti('[Content_Types].xml', '$intestazione<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '${[for (var i = 1; i <= fogli.length; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
      '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
      '<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>'
      '</Types>');
  metti('_rels/.rels', '$intestazione<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>'
      '</Relationships>');
  metti('docProps/app.xml', '$intestazione<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">'
      '$firmaTkNote</Properties>');
  metti('xl/workbook.xml', '$intestazione<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
      '${[for (final (i, n) in nomi.indexed) '<sheet name="${_x(n)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
      '</sheets></workbook>');
  metti('xl/_rels/workbook.xml.rels', '$intestazione<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '${[for (var i = 1; i <= fogli.length; i++) '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
      '<Relationship Id="rId${fogli.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
      '</Relationships>');
  // stile 0 = normale, stile 1 = numero con i decimali e il separatore delle migliaia (#,##0.00)
  metti('xl/styles.xml', '$intestazione<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<fonts count="1"><font><sz val="11"/><name val="Calibri"/></font></fonts>'
      '<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>'
      '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
      '<cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
      '<xf numFmtId="4" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/></cellXfs>'
      '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
      '</styleSheet>');

  for (final (i, f) in fogli.indexed) {
    final righe = potate(f.righe);
    final colonne = righe.fold(0, (m, r) => r.length > m ? r.length : m);
    final b = StringBuffer('$intestazione<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">');
    if (colonne > 0) {
      b.write('<cols>');
      for (var k = 0; k < colonne; k++) {
        var m = 0;
        for (final r in righe) {
          if (k < r.length && r[k].length > m) m = r[k].length;
        }
        b.write('<col min="${k + 1}" max="${k + 1}" width="${(m + 2).clamp(9, 60)}" customWidth="1"/>');
      }
      b.write('</cols>');
    }
    b.write('<sheetData>');
    for (final (n, r) in righe.indexed) {
      if (r.isEmpty) continue;
      b.write('<row r="${n + 1}">');
      for (final (k, v) in r.indexed) {
        if (v.isEmpty) continue;
        final rif = '${nomeColonna(k)}${n + 1}';
        final numero = numeroDa(v);
        if (numero != null) {
          final x = numero.valore;
          final scritto = x == x.truncateToDouble() && x.abs() < 1e15 ? x.toStringAsFixed(0) : x.toString();
          b.write('<c r="$rif"${numero.decimali ? ' s="1"' : ''}><v>$scritto</v></c>');
        } else {
          b.write('<c r="$rif" t="inlineStr"><is><t xml:space="preserve">${_x(v)}</t></is></c>');
        }
      }
      b.write('</row>');
    }
    b.write('</sheetData></worksheet>');
    metti('xl/worksheets/sheet${i + 1}.xml', b.toString());
  }
  return Uint8List.fromList(ZipEncoder().encode(a));
}

/// CSV col punto e virgola, come lo vuole Excel in italiano.
Uint8List scriviCsv(List<List<String>> righe) {
  String cella(String v) => RegExp('[;"\n\r]').hasMatch(v) ? '"${v.replaceAll('"', '""')}"' : v;
  final t = potate(righe).map((r) => r.map(cella).join(';')).join('\r\n');
  return Uint8List.fromList(utf8.encode('﻿$t\r\n'));
}
