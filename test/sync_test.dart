// Prove della sincronizzazione con uno spazio online finto e due telefoni.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tknote/dati/archivio.dart';
import 'package:tknote/dati/modelli.dart';
import 'package:tknote/dati/scheda.dart';
import 'package:tknote/dati/sincronizzazione.dart';

import 'dati_test.dart';

class Finta implements Nuvola {
  final Map<String, List<int>> file = {};
  @override
  Future<List<FileNuvola>> elenco() async => [for (final n in file.keys) FileNuvola(n, n, DateTime.now())];
  @override
  Future<String> leggiTesto(FileNuvola f) async => utf8.decode(file[f.nome]!);
  @override
  Future<void> scarica(FileNuvola f, File dest) async => dest.writeAsBytesSync(file[f.nome]!);
  @override
  Future<void> carica(String nome, File f, {FileNuvola? esistente}) async => file[nome] = f.readAsBytesSync();
  @override
  Future<void> elimina(FileNuvola f) async => file.remove(f.nome);
}

class Telefono {
  Telefono(this.a, this._s);
  final Archivio a;
  final Sincronizzatore _s;
  static Future<Telefono> nuovo(Nuvola n, String nome) async {
    final a = await archivioDiProva();
    return Telefono(a, Sincronizzatore(a, n, nome, Directory.systemTemp.createTempSync('tksync')));
  }

  Future<void> sync() => _s.esegui();

  Future<void> scrivi(Documento d, String t) async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    a.fileDi(d).writeAsStringSync(t);
    await a.controllaDocumenti();
  }
}

void main() {
  late Finta nuvola;
  late Telefono uno, due;
  setUp(() async {
    nuvola = Finta();
    uno = await Telefono.nuovo(nuvola, 'uno');
    due = await Telefono.nuovo(nuvola, 'due');
  });

  test('tutto arriva sull\'altro telefono, al posto giusto', () async {
    // gli id dei due telefoni sono diversi
    await due.a.salvaCartella(Cartella(nome: 'Già qui'));
    final c = await uno.a.salvaCartella(Cartella(nome: 'Cliente', cliente: true));
    final s = await uno.a.salvaCartella(Cartella(nome: 'Preventivi', padre: c.id));
    await uno.a.aggiungiDocumento(s.id, 'Conti.xlsx', dati('v1'));
    await uno.a.salvaNota(Nota(cartella: s.id, lista: true, righe: [RigaLista('pane', fatta: true)]));
    await uno.sync();
    await due.sync();
    expect(due.a.nomePercorso(due.a.documenti.single.cartella), 'Cliente › Preventivi');
    expect(due.a.fileDi(due.a.documenti.single).readAsStringSync(), 'v1');
    expect(due.a.note.single.righe.single.fatta, isTrue);
    expect(due.a.nomePercorso(due.a.note.single.cartella), 'Cliente › Preventivi');
    await uno.sync();
    expect(uno.a.cartelle.length, 3);
    expect(uno.a.documenti, hasLength(1));
  });

  test('vince l\'ultima modifica, le eliminazioni passano', () async {
    final n = await uno.a.salvaNota(Nota(testo: 'a'));
    final x = await uno.a.salvaNota(Nota(testo: 'via'));
    await uno.sync();
    await due.sync();
    final m = due.a.note.firstWhere((z) => z.uid == n.uid)..testo = 'b';
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await due.a.salvaNota(m);
    await due.sync();
    await uno.sync();
    expect(uno.a.nota(n.id)!.testo, 'b');
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await uno.a.elimina(uno.a.nota(x.id)!);
    await uno.sync();
    await due.sync();
    expect(due.a.note.single.testo, 'b');
    await uno.sync();
    expect(uno.a.note, hasLength(1));
  });

  test('eliminata di qua, modificata dopo di là: resta', () async {
    final n = await uno.a.salvaNota(Nota(testo: 'a'));
    await uno.sync();
    await due.sync();
    await uno.a.elimina(uno.a.nota(n.id)!);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await due.a.salvaNota(due.a.note.single..testo = 'nuova');
    for (final t in [uno, due, uno, due]) {
      await t.sync();
    }
    expect(uno.a.note.single.testo, 'nuova');
    expect(due.a.note.single.testo, 'nuova');
  });

  test('documento modificato su tutti e due: si tengono tutte e due le versioni', () async {
    final c = await uno.a.salvaCartella(Cartella(nome: 'C'));
    final d = await uno.a.aggiungiDocumento(c.id, 'Conti.xlsx', dati('v1'));
    await uno.sync();
    await due.sync();
    await uno.scrivi(d, 'di uno');
    await due.scrivi(due.a.documenti.single, 'di due!');
    for (final t in [uno, due, uno, due, uno]) {
      await t.sync();
    }
    for (final t in [uno, due]) {
      expect({for (final x in t.a.documenti) t.a.fileDi(x).readAsStringSync()}, {'di uno', 'di due!'});
      expect(t.a.documenti, hasLength(2));
      expect(t.a.documenti.map((x) => x.nome), contains('Conti (altra versione).xlsx'));
    }
  });

  test('modifica semplice di un documento: niente doppioni', () async {
    final c = await uno.a.salvaCartella(Cartella(nome: 'C'));
    final d = await uno.a.aggiungiDocumento(c.id, 'Conti.xlsx', dati('v1'));
    await uno.sync();
    await due.sync();
    await uno.scrivi(d, 'versione 2');
    for (final t in [uno, due, uno, due]) {
      await t.sync();
    }
    expect(due.a.fileDi(due.a.documenti.single).readAsStringSync(), 'versione 2');
    expect(uno.a.documenti, hasLength(1));
  });

  test('modificato più volte mentre l\'altro telefono è fermo: niente «altra versione»', () async {
    // l'altro telefono resta indietro con la v1: non è una modifica sua, è solo vecchio
    final c = await uno.a.salvaCartella(Cartella(nome: 'Materiale'));
    final d = await uno.a.aggiungiDocumento(c.id, 'Da ordinare.xlsx', dati('v1'));
    await uno.sync();
    await due.sync();
    for (final v in ['v2', 'v3', 'v4', 'v5']) {
      await uno.scrivi(uno.a.documenti.single, v);
      await uno.sync();
    }
    expect(uno.a.documenti, hasLength(1));
    expect(uno.a.fileDi(uno.a.documenti.single).readAsStringSync(), 'v5');
    expect(uno.a.documenti.single.uid, d.uid);
    await due.sync();
    await uno.sync();
    expect(due.a.documenti, hasLength(1));
    expect(due.a.fileDi(due.a.documenti.single).readAsStringSync(), 'v5');
    expect(uno.a.documenti, hasLength(1));
  });

  test('cartella eliminata mentre di là ci si mette un documento: non si perde', () async {
    final c = await uno.a.salvaCartella(Cartella(nome: 'C'));
    await uno.sync();
    await due.sync();
    await due.a.aggiungiDocumento(due.a.cartelle.single.id, 'nuovo.pdf', dati('x'));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await uno.a.elimina(c);
    for (final t in [uno, due, uno, due]) {
      await t.sync();
    }
    for (final t in [uno, due]) {
      expect(t.a.documenti.single.nome, 'nuovo.pdf');
      expect(t.a.nomePercorso(t.a.documenti.single.cartella), 'Documenti recuperati');
    }
  });

  test('la nota aperta non cambia sotto le dita', () async {
    final n = await uno.a.salvaNota(Nota(testo: 'a'));
    await uno.sync();
    await due.sync();
    due.a.notaAperta = n.uid;
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await uno.a.salvaNota(uno.a.nota(n.id)!..testo = 'b');
    await uno.sync();
    await due.sync();
    expect(due.a.note.single.testo, 'a');
    due.a.notaAperta = null;
    await due.sync();
    expect(due.a.note.single.testo, 'b');
  });

  test('schede preferite: passano, si cambiano, si eliminano e stanno nella copia di sicurezza', () async {
    Modello m(String nome, List<String> campi) =>
        Modello(id: '', settore: nome, nomeScheda: nome, campi: campi, colonne: ['Codice', 'Descrizione']);
    await uno.a.salvaPreferita(m('Manutenzione auto', ['Targa', 'Km', 'Gomme']));
    final att = await uno.a.salvaPreferita(m('Manutenzione attrezzatura', ['Macchina', 'Matricola']));
    await uno.sync();
    await due.sync();
    expect(due.a.preferite.map((x) => x.nomeScheda), ['Manutenzione attrezzatura', 'Manutenzione auto']);
    expect(due.a.preferite.last.campi, ['Targa', 'Km', 'Gomme']);
    // stesso nome = si aggiorna quella, non se ne aggiunge un'altra
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await due.a.salvaPreferita(m('manutenzione AUTO', ['Targa']));
    expect(due.a.preferite, hasLength(2));
    await due.sync();
    await uno.sync();
    expect(uno.a.preferite.last.campi, ['Targa']);
    // restano riaprendo l'app e nella copia di sicurezza
    await uno.a.ricarica();
    expect(uno.a.preferite, hasLength(2));
    final zip = File('${Directory.systemTemp.createTempSync('tkcopia').path}/c.zip');
    await uno.a.creaCopia(zip);
    // eliminata di qua, sparisce di là e non torna
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await uno.a.eliminaPreferita(att.id);
    for (final t in [uno, due, uno]) {
      await t.sync();
    }
    expect(uno.a.preferite.single.campi, ['Targa']);
    expect(due.a.preferite.single.campi, ['Targa']);
    await uno.a.ripristinaCopia(zip);
    expect(uno.a.preferite, hasLength(2));
    await uno.sync();
    await due.sync();
    expect(due.a.preferite, hasLength(2));
    // una versione di tk-note che non le conosce non le tocca
    nuvola.file['dati-vecchio.json'] = utf8.encode(
        '{"app":"tk-note","formato":1,"cartelle":[],"note":[],"documenti":[],"eliminati":{}}');
    await due.sync();
    expect(due.a.preferite, hasLength(2));
  });

  test('dati di una versione futura: non tocca niente', () async {
    nuvola.file['dati-x.json'] = utf8.encode('{"app":"tk-note","formato":2}');
    await uno.a.salvaNota(Nota(testo: 'a'));
    await expectLater(uno.sync(), throwsA(isA<String>()));
    expect(uno.a.note, hasLength(1));
  });
}
