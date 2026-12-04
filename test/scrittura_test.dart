// Fogli scritti da tk-note: si rileggono uguali, numeri come numeri, codici come testi.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tknote/dati/lettura.dart';
import 'package:tknote/dati/scrittura.dart';

void main() {
  test('xlsx scritto e riletto', () {
    final b = scriviXlsx([
      Foglio('Spese', [
        ['Data', 'Cosa', 'Importo'],
        ['04/12/2026', 'Benzina', '1.250,50'],
        ['', 'Codice', '00123'],
        ['', 'Totale', '42'],
        [],
        ['', '<&> "x"', '0,5', ''],
      ]),
      Foglio('', []),
    ]);
    expect(scrittoDaTkNote(b), isTrue);
    final l = leggiDocumento(('xlsx', b)) as List<Foglio>;
    expect(l.map((f) => f.nome), ['Spese', 'Foglio2']);
    expect(l[0].righe[1], ['04/12/2026', 'Benzina', '1.250,50']);
    expect(l[0].righe[2], ['', 'Codice', '00123']);
    expect(l[0].righe[3], ['', 'Totale', '42']);
    expect(l[0].righe[5], ['', '<&> "x"', '0,50']);
  });

  test('un Excel fatto altrove non è «nostro»', () {
    expect(scrittoDaTkNote(Uint8List.fromList([1, 2, 3])), isFalse);
  });

  test('csv col punto e virgola', () {
    final b = scriviCsv([
      ['a;b', 'c"d'],
      ['1', ''],
    ]);
    expect(b.take(3), [0xEF, 0xBB, 0xBF], reason: 'il BOM fa capire a Excel che è UTF-8');
    final t = utf8.decode(b.sublist(3));
    expect(t, '"a;b";"c""d"\r\n1\r\n');
    expect(leggiCsv(t), [
      ['a;b', 'c"d'],
      ['1'],
    ]);
  });

  test('nomi delle colonne', () {
    expect([0, 25, 26, 701, 702].map(nomeColonna), ['A', 'Z', 'AA', 'ZZ', 'AAA']);
  });
}
