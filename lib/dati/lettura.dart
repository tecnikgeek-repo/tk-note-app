// Legge il contenuto dei documenti (Excel, Word, testi) per mostrarlo dentro l'app.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Un foglio: nome e righe di celle già scritte come testo.
class Foglio {
  Foglio(this.nome, this.righe);
  final String nome;
  final List<List<String>> righe;
}

/// Oltre queste misure un foglio si taglia: sul telefono non si legge più e la memoria non basta.
const righeMassime = 2000, colonneMassime = 60;

/// Foglio di calcolo o testo, secondo l'estensione. Lancia se il formato non si legge.
Object leggiDocumento((String, Uint8List) d) => switch (d.$1) {
      'xlsx' || 'xlsm' => _xlsx(d.$2),
      'ods' => _ods(d.$2),
      'csv' => [Foglio('', leggiCsv(_testo(d.$2)))],
      'docx' => _docx(d.$2),
      'odt' => _odt(d.$2),
      'rtf' => leggiRtf(latin1.decode(d.$2)),
      _ => _testo(d.$2),
    };

String _testo(Uint8List b) {
  if (b.length >= 2 && b[0] == 0xFF && b[1] == 0xFE) {
    return String.fromCharCodes([for (var i = 2; i + 1 < b.length; i += 2) b[i] | b[i + 1] << 8]);
  }
  try {
    final t = utf8.decode(b);
    return t.startsWith('﻿') ? t.substring(1) : t;
  } on FormatException {
    return latin1.decode(b);
  }
}

XmlDocument? _xml(Archive a, String nome) {
  final f = a.findFile(nome);
  return f == null ? null : XmlDocument.parse(utf8.decode(f.readBytes()!, allowMalformed: true));
}

Iterable<XmlElement> _tutti(XmlNode n, String nome) => n.descendantElements.where((e) => e.localName == nome);
Iterable<XmlElement> _figli(XmlNode n, String nome) => n.childElements.where((e) => e.localName == nome);
String? _attr(XmlElement e, String nome) =>
    e.attributes.where((a) => a.localName == nome).firstOrNull?.value;

// ───────────────────────── Excel ─────────────────────────

List<Foglio> _xlsx(Uint8List b) {
  final a = ZipDecoder().decodeBytes(b);
  final comuni = _xml(a, 'xl/sharedStrings.xml');
  String scritte(XmlElement si) => _tutti(si, 't').where((t) => t.parentElement?.localName != 'rPh').map((t) => t.innerText).join();
  final testi = comuni == null ? <String>[] : [for (final s in _tutti(comuni, 'si')) scritte(s)];

  // stili: quali celle sono date, percentuali o numeri con i decimali fissi
  final stili = _xml(a, 'xl/styles.xml');
  final formati = <int, String>{};
  final stiliCelle = <int>[];
  if (stili != null) {
    for (final f in _tutti(stili, 'numFmt')) {
      formati[int.tryParse(_attr(f, 'numFmtId') ?? '') ?? -1] = _attr(f, 'formatCode') ?? '';
    }
    for (final x in _tutti(stili, 'cellXfs').take(1)) {
      stiliCelle.addAll(_figli(x, 'xf').map((e) => int.tryParse(_attr(e, 'numFmtId') ?? '') ?? 0));
    }
  }
  final libro = _xml(a, 'xl/workbook.xml')!;
  final date1904 = _tutti(libro, 'workbookPr').any((e) => const ['1', 'true'].contains(_attr(e, 'date1904')));
  final legami = {
    if (_xml(a, 'xl/_rels/workbook.xml.rels') case final r?)
      for (final e in _tutti(r, 'Relationship')) _attr(e, 'Id'): _attr(e, 'Target') ?? ''
  };
  final fogli = <Foglio>[];
  for (final s in _tutti(libro, 'sheet')) {
    if (_attr(s, 'state') != null && _attr(s, 'state') != 'visible') continue;
    final id = s.attributes.where((x) => x.localName == 'id' && x.name.prefix != null).firstOrNull?.value;
    var dove = legami[id] ?? '';
    dove = dove.startsWith('/') ? dove.substring(1) : 'xl/$dove';
    final x = _xml(a, dove);
    if (x == null) continue;
    final righe = <List<String>>[];
    for (final r in _tutti(x, 'row')) {
      final n = (int.tryParse(_attr(r, 'r') ?? '') ?? righe.length + 1) - 1;
      if (n >= righeMassime) break;
      while (righe.length < n) {
        righe.add([]);
      }
      final riga = <String>[];
      for (final c in _figli(r, 'c')) {
        final k = _colonna(_attr(c, 'r')) ?? riga.length;
        if (k >= colonneMassime) break;
        while (riga.length < k) {
          riga.add('');
        }
        final v = _figli(c, 'v').firstOrNull?.innerText ?? '';
        riga.add(switch (_attr(c, 't')) {
          's' => testi.elementAtOrNull(int.tryParse(v) ?? -1) ?? '',
          'inlineStr' => scritte(c),
          'b' => v == '1' ? 'VERO' : 'FALSO',
          'str' || 'e' => v,
          _ => _numero(v, stiliCelle.elementAtOrNull(int.tryParse(_attr(c, 's') ?? '') ?? 0) ?? 0, formati, date1904),
        });
      }
      righe.add(riga);
    }
    fogli.add(Foglio(_attr(s, 'name') ?? '', righe));
  }
  return fogli;
}

int? _colonna(String? rif) {
  if (rif == null) return null;
  var n = 0;
  for (final c in rif.codeUnits) {
    if (c < 65 || c > 90) break;
    n = n * 26 + c - 64;
  }
  return n == 0 ? null : n - 1;
}

String _numero(String v, int formato, Map<int, String> formati, bool date1904) {
  final n = double.tryParse(v);
  if (n == null) return v;
  final codice = (formati[formato] ?? '').replaceAll(RegExp(r'"[^"]*"|\[[^\]]*\]|\\.'), '').split(';').first.toLowerCase();
  final nativo = formato >= 14 && formato <= 22 || formato >= 45 && formato <= 47;
  final eData = nativo || (codice.isNotEmpty && codice != 'general' && RegExp('[ymdhs]').hasMatch(codice));
  String due(int x) => x.toString().padLeft(2, '0');
  if (eData && n >= 0 && n < 2958466) {
    final t = DateTime.utc(date1904 ? 1904 : 1899, date1904 ? 1 : 12, date1904 ? 1 : 30)
        .add(Duration(seconds: (n * 86400).round()));
    final giorno = '${due(t.day)}/${due(t.month)}/${t.year}', ora = '${due(t.hour)}:${due(t.minute)}';
    final soloOra = formato >= 18 && formato <= 21 || formato >= 45 && formato <= 47 || (!nativo && !RegExp('[yd]').hasMatch(codice));
    if (soloOra) return ora;
    return n == n.truncateToDouble() ? giorno : '$giorno $ora';
  }
  if (formato == 9 || formato == 10 || codice.contains('%')) {
    return '${_italiano(n * 100, formato == 10 ? 2 : (RegExp(r'\.(0+)').firstMatch(codice)?[1]?.length ?? 0))}%';
  }
  final valuta = RegExp('[€\$£]').firstMatch(formati[formato] ?? '')?[0];
  if (formato == 2 || formato == 4 || formato == 39 || formato == 40 || codice.contains('0.00') || valuta != null) {
    final t = _italiano(n, codice.contains('.') || formato < 164 ? 2 : 0);
    return valuta == null ? t : '$t $valuta';
  }
  // al massimo 10 decimali: 0,1+0,2 non diventa 0,30000000000000004
  if (n == n.truncateToDouble() && n.abs() < 1e15) return n.toStringAsFixed(0);
  return n.toStringAsFixed(10).replaceFirst(RegExp(r'\.?0+$'), '').replaceFirst('.', ',');
}

String _italiano(double n, int decimali) {
  final t = n.abs().toStringAsFixed(decimali).split('.');
  final interi = t[0].replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');
  return '${n < 0 ? '-' : ''}$interi${t.length > 1 ? ',${t[1]}' : ''}';
}

List<Foglio> _ods(Uint8List b) {
  final x = _xml(ZipDecoder().decodeBytes(b), 'content.xml')!;
  return [
    for (final t in _tutti(x, 'table').where((e) => e.parentElement?.localName == 'spreadsheet'))
      Foglio(_attr(t, 'name') ?? '', _righeOds(t)),
  ];
}

List<List<String>> _righeOds(XmlElement t) {
  final righe = <List<String>>[];
  for (final r in _tutti(t, 'table-row')) {
    final riga = <String>[];
    for (final c in r.childElements.where((e) => e.localName == 'table-cell' || e.localName == 'covered-table-cell')) {
      final testo = _figli(c, 'p').map((p) => p.innerText).join('\n');
      final volte = (int.tryParse(_attr(c, 'number-columns-repeated') ?? '') ?? 1).clamp(1, colonneMassime);
      for (var i = 0; i < volte && riga.length < colonneMassime; i++) {
        riga.add(testo);
      }
    }
    while (riga.isNotEmpty && riga.last.isEmpty) {
      riga.removeLast();
    }
    final volte = (int.tryParse(_attr(r, 'number-rows-repeated') ?? '') ?? 1).clamp(1, righeMassime);
    for (var i = 0; i < volte && righe.length < righeMassime; i++) {
      righe.add(riga);
    }
  }
  while (righe.isNotEmpty && righe.last.isEmpty) {
    righe.removeLast();
  }
  return righe;
}

/// CSV con virgola, punto e virgola o tabulazione; le virgolette possono contenere a capo.
List<List<String>> leggiCsv(String t) {
  final prima = t.split('\n').first;
  final sep = [';', '\t', ','].reduce((a, b) => b.allMatches(prima).length > a.allMatches(prima).length ? b : a);
  final righe = <List<String>>[];
  var riga = <String>[], dentro = false;
  final cella = StringBuffer();
  void chiudiCella() {
    riga.add(cella.toString());
    cella.clear();
  }

  for (var i = 0; i < t.length && righe.length < righeMassime; i++) {
    final c = t[i];
    if (dentro) {
      if (c != '"') {
        cella.write(c);
      } else if (i + 1 < t.length && t[i + 1] == '"') {
        cella.write('"');
        i++;
      } else {
        dentro = false;
      }
    } else if (c == '"' && cella.isEmpty) {
      dentro = true;
    } else if (c == sep) {
      chiudiCella();
    } else if (c == '\n') {
      chiudiCella();
      righe.add(riga);
      riga = [];
    } else if (c != '\r') {
      cella.write(c);
    }
  }
  if (cella.isNotEmpty || riga.isNotEmpty) {
    chiudiCella();
    righe.add(riga);
  }
  return righe;
}

// ───────────────────────── Word ─────────────────────────

String _docx(Uint8List b) {
  final x = _xml(ZipDecoder().decodeBytes(b), 'word/document.xml')!;
  final out = StringBuffer();
  void paragrafo(XmlElement p) {
    if (_tutti(p, 'numPr').isNotEmpty) out.write('• ');
    for (final e in _tutti(p, 'r').expand((r) => r.childElements)) {
      switch (e.localName) {
        case 't':
          out.write(e.innerText);
        case 'tab':
          out.write('\t');
        case 'br' || 'cr':
          out.write('\n');
      }
    }
  }

  void blocchi(XmlNode n) {
    for (final e in n.childElements) {
      switch (e.localName) {
        case 'p':
          paragrafo(e);
          out.write('\n');
        case 'tbl':
          for (final r in _figli(e, 'tr')) {
            out.writeln(_figli(r, 'tc')
                .map((c) => _tutti(c, 'p').map((p) => _tutti(p, 't').map((t) => t.innerText).join()).join(' '))
                .join('  |  '));
          }
        case 'sdt' || 'sdtContent' || 'body':
          blocchi(e);
      }
    }
  }

  blocchi(x.rootElement);
  return out.toString().trim();
}

String _odt(Uint8List b) {
  final x = _xml(ZipDecoder().decodeBytes(b), 'content.xml')!;
  return _tutti(x, 'text')
      .take(1)
      .expand((t) => t.descendantElements.where((e) => e.localName == 'p' || e.localName == 'h'))
      .map((p) => p.innerText)
      .join('\n')
      .trim();
}

/// Il testo di un RTF, senza grassetti e colori.
String leggiRtf(String t) {
  final out = StringBuffer();
  final salta = <bool>[false];
  const vuoti = {'fonttbl', 'colortbl', 'stylesheet', 'info', 'pict', 'header', 'footer', 'themedata', 'datastore', 'listtable', 'generator'};
  final pezzi = RegExp(r"\\'([0-9a-fA-F]{2})|\\([a-z]+)(-?\d+)? ?|\\(.)|([{}])|([^\\{}]+)", dotAll: true);
  var unicode = 0;
  for (final m in pezzi.allMatches(t)) {
    if (m[5] == '{') {
      salta.add(salta.last);
    } else if (m[5] == '}') {
      if (salta.length > 1) salta.removeLast();
    } else if (m[4] == '*' || vuoti.contains(m[2])) {
      salta.last = true;
    } else if (salta.last) {
      continue;
    } else if (m[1] != null) {
      if (unicode > 0) {
        unicode--;
      } else {
        final c = int.parse(m[1]!, radix: 16);
        out.write(c == 0x80 ? '€' : c == 0x92 ? '’' : c == 0x93 ? '“' : c == 0x94 ? '”' : c == 0x96 ? '–' : String.fromCharCode(c));
      }
    } else if (m[2] == 'par' || m[2] == 'line') {
      out.write('\n');
    } else if (m[2] == 'tab' || m[2] == 'cell') {
      out.write('\t');
    } else if (m[2] == 'row') {
      out.write('\n');
    } else if (m[2] == 'u' && m[3] != null) {
      out.writeCharCode(int.parse(m[3]!) & 0xFFFF);
      unicode = 1;
    } else if (m[4] != null) {
      if ('\\{}'.contains(m[4]!)) out.write(m[4]);
      if (m[4] == '~') out.write(' ');
    } else if (m[6] != null) {
      var s = m[6]!.replaceAll(RegExp(r'[\r\n]'), '');
      if (unicode > 0 && s.isNotEmpty) {
        s = s.substring(1);
        unicode--;
      }
      out.write(s);
    }
  }
  return out.toString().trim();
}
