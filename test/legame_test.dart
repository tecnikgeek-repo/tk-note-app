// Legame cartella ↔ cliente di tk-clienti e arrivi (stesso telefono o da un altro dispositivo via Google).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tknote/dati/coppia.dart';
import 'package:tknote/dati/coppia_nuvola.dart';
import 'package:tknote/dati/modelli.dart';

import 'dati_test.dart' show archivioDiProva;

class _Memoria implements MemoriaCoppia {
  final m = <String, String>{};
  @override
  String coppiaLeggi(String chiave) => m[chiave] ?? '';
  @override
  Future<void> coppiaScrivi(String chiave, String valore) async => m[chiave] = valore;
}

void main() {
  test('PDF e conto da tk-clienti nella sottocartella scelta; il conto porta anche il PDF', () async {
    final a = await archivioDiProva();
    final cli = ClienteCoppia(uid: 'cli7', nome: 'Paolo Neri', telefono: '333 7777777');
    final c = await cartellaDelCliente(a, cli);
    final pick = await a.salvaCartella(Cartella(padre: c.id, nome: 'Pick up'));
    expect(sottocartelleDi(a, c.id).map((x) => x.$2), ['Pick up']);
    final tmp = await Directory.systemTemp.createTemp('tknote-arrivo');
    File pdf(String n) => File('${tmp.path}/$n')..writeAsBytesSync(utf8.encode('%PDF-1.4 prova'));
    final e = await eseguiArrivo(a,
        {'cosa': 'documento', 'cliente': cli.json, 'percorso': pdf('p1.pdf').path, 'nome': 'Preventivo 7.pdf'},
        colore: 1, dove: pick.id);
    expect(e.cartella.id, pick.id);
    expect(a.documentiIn(pick.id).map((d) => d.nome), ['Preventivo 7.pdf']);
    expect(a.documentiIn(c.id), isEmpty);
    final k = await eseguiArrivo(a, {
      'cosa': 'conto', 'cliente': cli.json, 'titolo': 'Preventivo 8', 'importo': '12000',
      'percorso': pdf('p2.pdf').path, 'nome': 'Preventivo 8.pdf',
    }, colore: 1, dove: pick.id);
    expect(k.nota?.cartella, pick.id);
    expect(a.documentiIn(pick.id).map((d) => d.nome).toSet(), {'Preventivo 7.pdf', 'Preventivo 8.pdf'});
    // senza scelta (o con una cartella di un altro) va nella cartella del cliente
    final altro = await a.salvaCartella(Cartella(nome: 'Altro'));
    final z = await eseguiArrivo(a,
        {'cosa': 'documento', 'cliente': cli.json, 'percorso': pdf('p3.pdf').path, 'nome': 'Preventivo 9.pdf'},
        colore: 1, dove: altro.id);
    expect(z.cartella.id, c.id);
  });

  test('il legame tiene anche se cambiano nome e telefono', () async {
    final a = await archivioDiProva();
    final c = await cartellaDelCliente(a, ClienteCoppia(uid: 'cli1', nome: 'Mario Rossi', telefono: '333 1234567'));
    expect(c.rifClienti, 'cli1');
    expect(c.cliente, isTrue);
    expect(ClienteCoppia.daCartella(c).rif, 'cli1');
    // cambiati in tk-clienti: la cartella si ritrova dal legame
    final x = await cartellaDelCliente(a, ClienteCoppia(uid: 'cli1', nome: 'Rossi Impianti srl', telefono: '081 1'));
    expect(x.id, c.id);
    expect(x.nome, 'Mario Rossi'); // quello scritto qui non si tocca
    // e anche dal solo uid della cartella
    expect((await cartellaDelCliente(a, ClienteCoppia(rif: c.uid, nome: 'Altro'))).id, c.id);
    expect(a.tutteCartelle.where((x) => x.cestinata == 0).length, 1);
  });

  test('vetture: i dati più recenti sostituiscono, i vecchi riempiono i vuoti, quelle nuove si aggiungono', () async {
    final a = await archivioDiProva();
    final c = await cartellaDelCliente(a, ClienteCoppia(uid: 'cli9', nome: 'Luca Verdi', campi: 'Targa: CD456EF\nKm: 80.000'));
    expect(c.campi, 'Targa: CD456EF\nKm: 80.000');
    expect(ClienteCoppia.daCartella(c).agg, '${c.agg}');
    // le vetture viaggiano in «mezzi»; «campi» resta vuoto per le versioni di prima
    expect(ClienteCoppia.daCartella(c).mappa['mezzi'], 'Targa: CD456EF\nKm: 80.000');
    expect(ClienteCoppia.daCartella(c).mappa['campi'], '');
    // vecchio: i km restano, il colore che mancava si aggiunge
    var x = await cartellaDelCliente(a, ClienteCoppia(uid: 'cli9', campi: 'Targa: CD 456 EF\nKm: 50.000\nColore: rosso', agg: '1'));
    expect(x.campi, 'Targa: CD456EF\nKm: 80.000\nColore: rosso');
    // più recente (accettazione fatta in tk-clienti): i km nuovi arrivano, e una seconda vettura si aggiunge
    x = await cartellaDelCliente(a,
        ClienteCoppia.daMappa({'uid': 'cli9', 'mezzi': 'Targa: CD456EF\nKm: 95.000\n\nTarga: ZZ999ZZ\nModello: Fiat Panda', 'agg': '${x.agg + 1000}'}));
    expect(x.campi, 'Targa: CD456EF\nKm: 95.000\nColore: rosso\n\nTarga: ZZ999ZZ\nModello: Fiat Panda');
    // uguale: niente da salvare, niente rimbalzi
    final prima = x.agg;
    x = await cartellaDelCliente(a, ClienteCoppia(uid: 'cli9', campi: 'Targa: ZZ999ZZ\nModello: Fiat Panda', agg: '${prima + 5000}'));
    expect(x.agg, prima);
  });

  test('il legame resta nei dati che si sincronizzano', () async {
    final a = await archivioDiProva();
    final c = await cartellaDelCliente(a, ClienteCoppia(uid: 'cli2', nome: 'Anna'));
    final m = c.mappa;
    expect(m['rif_clienti'], 'cli2');
    expect(Cartella.daMappa({...m, 'id': 0}).rifClienti, 'cli2');
    expect(Cartella.daMappa({...m..remove('rif_clienti'), 'id': 0}).rifClienti, '');
  });

  test('arrivo da un altro dispositivo: PDF nella cartella, poi conto; il riquadro lo dice', () async {
    final a = await archivioDiProva();
    final mem = _Memoria();
    final pdf = File('${Directory.systemTemp.createTempSync('pdf').path}/coppia-x.pdf')..writeAsBytesSync([1, 2, 3]);
    final cliente = jsonEncode({'uid': 'cli3', 'nome': 'Luca Verdi'});
    await arrivoDaNuvola(a, mem,
        {'cosa': 'documento', 'cliente': cliente, 'nome': 'Preventivo-1.pdf', 'percorso': pdf.path, 'dispositivo': 'PC'},
        colore: 2);
    final c = a.tutteCartelle.singleWhere((c) => c.rifClienti == 'cli3');
    expect(a.documentiIn(c.id).single.nome, 'Preventivo-1.pdf');
    var arrivo = jsonDecode(mem.coppiaLeggi('coppia_arrivo')) as Map;
    expect(arrivo['testo'], 'Da tk-clienti (PC): Preventivo messo in «Luca Verdi»');
    expect(arrivo['cartella'], c.uid);
    // lo stesso PDF di nuovo: si aggiorna
    final pdf2 = File('${pdf.parent.path}/coppia-y.pdf')..writeAsBytesSync([4, 5]);
    await arrivoDaNuvola(a, mem, {'cosa': 'documento', 'cliente': cliente, 'nome': 'Preventivo-1.pdf', 'percorso': pdf2.path},
        colore: 2);
    expect(a.documentiIn(c.id).length, 1);
    // conto: uno per titolo
    for (var i = 0; i < 2; i++) {
      await arrivoDaNuvola(a, mem, {'cosa': 'conto', 'cliente': cliente, 'titolo': 'Preventivo 2026-001', 'importo': '163480'},
          colore: 2);
    }
    expect(a.noteIn(c.id).where((n) => n.conto).length, 1);
    arrivo = jsonDecode(mem.coppiaLeggi('coppia_arrivo')) as Map;
    expect(arrivo['nota'], isNotEmpty);
    // PDF che non arriva: lo dice
    await arrivoDaNuvola(a, mem, {'cosa': 'documento', 'cliente': cliente, 'nome': 'X.pdf'}, colore: 2);
    expect(ricordoCoppia(mem, 'coppia_ricevuto')!.$1, contains('non è arrivato'));
  });
}
