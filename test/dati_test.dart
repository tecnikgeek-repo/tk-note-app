// Prove dei dati: cartelle una dentro l'altra, documenti, cestino, copia di sicurezza, promemoria.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tknote/dati/archivio.dart';
import 'package:tknote/dati/database.dart';
import 'package:tknote/dati/modelli.dart';
import 'package:tknote/dati/promemoria.dart';
import 'package:tknote/schermate/comuni.dart' show pdfDaImmagini;

Future<Archivio> archivioDiProva() async {
  sqfliteFfiInit();
  final dir = Directory.systemTemp.createTempSync('tknote');
  final db = await databaseFactoryFfiNoIsolate.openDatabase(inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false));
  await db.close();
  final a = Archivio(await apriDatabase(percorso: '${dir.path}/prova.db', fabbrica: databaseFactoryFfiNoIsolate),
      Directory('${dir.path}/documenti'));
  await a.ricarica();
  return a;
}

Stream<List<int>> dati(String s) => Stream.value(s.codeUnits);

void main() {
  test('cliente con sottocartelle, PDF, Excel e note', () async {
    final a = await archivioDiProva();
    final cliente = await a.salvaCartella(Cartella(nome: 'Cliente Demo', cliente: true));
    final sotto = await a.salvaCartella(Cartella(nome: 'Preventivi', padre: cliente.id));
    final sotto2 = await a.salvaCartella(Cartella(nome: '2026', padre: sotto.id));
    final pdf = await a.aggiungiDocumento(sotto2.id, 'Preventivo.PDF', dati('pdf'));
    final xls = await a.aggiungiDocumento(sotto2.id, 'Conti.xlsx', dati('excel'));
    await a.salvaNota(Nota(cartella: sotto.id, testo: 'prova'));
    expect(pdf.tipo, TipoDoc.pdf);
    expect(xls.tipo, TipoDoc.excel);
    expect(a.fileDi(xls).readAsStringSync(), 'excel');
    expect(a.conteggio(cliente.id), (2, 1, 2));
    expect(a.nomePercorso(sotto2.id), 'Cliente Demo › Preventivi › 2026');
    expect(await a.spostaCartella(cliente, sotto2.id), isFalse);
    expect(cliente.padre, isNull);
    // tutto resta anche riaprendo
    await a.ricarica();
    expect(a.conteggio(cliente.id), (2, 1, 2));
  });

  test('i file scelti dal telefono arrivano come Uint8List', () async {
    final a = await archivioDiProva();
    final c = await a.salvaCartella(Cartella(nome: 'A'));
    final Stream<List<int>> vero = Stream<Uint8List>.value(Uint8List.fromList([1, 2, 3]));
    final d = await a.aggiungiDocumento(c.id, 'f.pdf', vero);
    expect(d.dimensione, 3);
    await a.sostituisciDocumento(d, Stream<Uint8List>.value(Uint8List.fromList([4, 5])));
    expect(a.fileDi(d).readAsBytesSync(), [4, 5]);
  });

  test('scansione: due foto diventano un PDF', () async {
    final png = File('assets/icona.png').readAsBytesSync();
    final pdf = await pdfDaImmagini([png, png]);
    expect(String.fromCharCodes(pdf.take(4)), '%PDF');
  });

  test('cestino: la cartella porta con sé il contenuto e torna intera', () async {
    final a = await archivioDiProva();
    final c = await a.salvaCartella(Cartella(nome: 'A'));
    final s = await a.salvaCartella(Cartella(nome: 'B', padre: c.id));
    final n = await a.salvaNota(Nota(cartella: s.id, testo: 'x'));
    final d = await a.aggiungiDocumento(s.id, 'f.pdf', dati('1'));
    await a.cestina(c);
    expect(a.note, isEmpty);
    expect(a.documenti, isEmpty);
    expect(a.cestino, hasLength(1));
    await a.ripristina(c);
    expect(a.note.single, n);
    await a.cestina(d);
    await a.cestina(n);
    await a.cestina(c);
    expect(await a.ripristina(d), isFalse);
    expect(await a.ripristina(n), isTrue);
    expect(a.note.single.cartella, isNull);
    final f = a.fileDi(d);
    expect(f.existsSync(), isTrue);
    await a.svuotaCestino();
    expect(f.existsSync(), isFalse);
    expect(a.note, hasLength(1));
    await a.ricarica();
    expect(a.cartelle, isEmpty);
  });

  test('copia di sicurezza: andata e ritorno, file sbagliato rifiutato', () async {
    final a = await archivioDiProva(), b = await archivioDiProva();
    final c = await a.salvaCartella(Cartella(nome: 'Cliente', cliente: true, telefono: '1'));
    final d = await a.aggiungiDocumento(c.id, 'listino.xlsx', dati('tabella'));
    await a.salvaNota(Nota(cartella: c.id, lista: true, righe: [RigaLista('pane', fatta: true)], protetta: true));
    final zip = File('${a.cartellaDocumenti.parent.path}/copia.zip');
    await a.creaCopia(zip);
    await b.salvaNota(Nota(testo: 'da sostituire'));
    await b.ripristinaCopia(zip);
    expect(b.note.single.righe.single.fatta, isTrue);
    expect(b.note.single.protetta, isTrue);
    expect(b.cartelle.single.telefono, '1');
    expect(b.fileDi(b.documenti.single).readAsStringSync(), 'tabella');
    final brutto = File('${a.cartellaDocumenti.parent.path}/brutto.zip')..writeAsStringSync('non sono uno zip');
    await expectLater(b.ripristinaCopia(brutto), throwsA(isA<String>()));
    expect(b.note, hasLength(1));
    expect(b.fileDi(d).existsSync(), isTrue);
  });

  test('promemoria: volte successive', () {
    final i = DateTime(2026, 1, 31, 9);
    expect(prossima(i, Ripeti.mai, DateTime(2026, 2, 1)), isNull);
    expect(prossima(i, Ripeti.mese, DateTime(2026, 2, 1)), DateTime(2026, 2, 28, 9));
    expect(prossima(i, Ripeti.giorno, DateTime(2026, 2, 1, 10)), DateTime(2026, 2, 2, 9));
    expect(prossima(i, Ripeti.settimana, DateTime(2026, 2, 1)), DateTime(2026, 2, 7, 9));
    expect(prossima(i, Ripeti.anno, DateTime(2026, 2, 1)), DateTime(2027, 1, 31, 9));
    final n = Nota(promemoria: i.millisecondsSinceEpoch, ripeti: Ripeti.settimana);
    expect(cadeIl(n, DateTime(2026, 2, 7)), isTrue);
    expect(cadeIl(n, DateTime(2026, 2, 8)), isFalse);
    expect(cadeIl(n, DateTime(2026, 1, 24)), isFalse);
    expect(programmaNotifiche([n], DateTime(2026, 2, 1)), hasLength(12));
  });

  test('nota protetta: il testo non si vede nel nome', () {
    expect(Nota(testo: 'segreto', protetta: true).nomeVisibile, 'Nota protetta');
  });
}
