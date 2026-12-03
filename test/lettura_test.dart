// La lettura dei documenti dentro l'app, su file veri.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tknote/dati/lettura.dart';

Uint8List campione(String n) => File('test/campioni/$n').readAsBytesSync();

void main() {
  test('Excel: fogli, prezzi, date e percentuali', () {
    final f = leggiDocumento(('xlsx', campione('prova.xlsx'))) as List<Foglio>;
    expect(f.map((x) => x.nome), ['Listino', 'Note']);
    expect(f[0].righe[1].take(4), ['Vaso blu', '1.234,50 €', '04/12/2026', '15%']);
    expect(f[0].righe[4], ['Riga lontana', '0,3']);
  });
  test('Word', () {
    final t = leggiDocumento(('docx', campione('prova.docx'))) as String;
    expect(t, contains('Preventivo\nTesto con àccenti'));
    expect(t, contains('A  |  B'));
  });
  test('CSV, RTF e testo', () {
    expect(leggiCsv('a;b\n"x;y";"d""e"\n'), [['a', 'b'], ['x;y', 'd"e']]);
    expect(leggiRtf(r"{\rtf1{\fonttbl{\f0 Arial;}}Ciao \b mondo\b0\par perch\'e9 \u8364?5}"), 'Ciao mondo\nperché €5');
    expect(leggiDocumento(('txt', Uint8List.fromList(utf8.encode('è')))), 'è');
    expect(leggiDocumento(('txt', Uint8List.fromList([0xE8]))), 'è');
  });
}
