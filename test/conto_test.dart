// Conto da incassare: importi scritti a mano, testo leggibile e ritorno dal testo.
import 'package:flutter_test/flutter_test.dart';
import 'package:tknote/dati/conto.dart';
import 'package:tknote/dati/modelli.dart';
import 'package:tknote/dati/promemoria.dart';

void main() {
  test('importi scritti in tanti modi', () {
    expect(centesimiDa('1000'), 100000);
    expect(centesimiDa('1.000'), 100000);
    expect(centesimiDa('1.000,50'), 100050);
    expect(centesimiDa('1000.5'), 100050);
    expect(centesimiDa('€ 30,5'), 3050);
    expect(centesimiDa('250 €'), 25000);
    expect(centesimiDa('abc'), isNull);
    expect(centesimiDa(''), isNull);
    expect(euro(123456), '1.234,56 €');
    expect(euro(-5000), '-50,00 €');
  });

  test('il testo si rilegge uguale e il resto si ricalcola', () {
    final c = Conto(fattura: '123/A', importo: 100000, pagamenti: [
      Pagamento(DateTime(2026, 12, 11), 30000),
      Pagamento(DateTime(2026, 12, 4), 20000),
    ]);
    final t = c.testo;
    expect(t, contains('Fattura n. 123/A'));
    expect(t, contains('04/12/2026 — 200,00 €'));
    expect(t, endsWith('Resta da avere: 500,00 €'));
    final r = Conto.daTesto(t);
    expect(r.fattura, '123/A');
    expect(r.importo, 100000);
    expect(r.pagamenti.length, 2);
    expect(r.pagamenti.first.giorno, DateTime(2026, 12, 4));
    expect(r.resta, 50000);
    expect(r.saldato, isFalse);
    r.pagamenti.add(Pagamento(DateTime(2026, 12, 20), 60000));
    expect(r.saldato, isTrue);
    expect(r.testo, endsWith('Pagato in più: 100,00 €'));
  });

  test('il riepilogo per il cliente', () {
    final c = Conto(fattura: '771 DEL 12/10/2026', importo: 51496, pagamenti: [Pagamento(DateTime(2026, 11, 4), 26000)]);
    expect(
        c.riepilogo('Rettifiche Punzo '),
        '*Riepilogo pagamenti*\n'
        'Rettifiche Punzo\n'
        'Fattura n. 771 DEL 12/10/2026\n'
        'Importo: 514,96 €\n'
        '\n'
        'Pagamenti ricevuti:\n'
        '04/11/2026 — 260,00 €\n'
        '\n'
        'Totale ricevuto: 260,00 €\n'
        '*Resta da saldare: 254,96 €*');
    c.pagamenti.add(Pagamento(DateTime(2026, 12, 4), 25496));
    expect(c.riepilogo(''), endsWith('*Fattura saldata, grazie!*'));
    expect(c.riepilogo(''), isNot(contains('\n\n\n')));
    expect(Conto().riepilogo(''), contains('Pagamenti ricevuti:\nnessuno'));
  });

  test('rate e scadenze: si dividono, si rileggono e i soldi coprono le più vecchie', () {
    final c = Conto(fattura: '771', importo: 51497, pagamenti: [Pagamento(DateTime(2026, 11, 4), 26000)])
      ..dividi(2, DateTime(2026, 11, 12));
    expect(c.rate.map((r) => r.centesimi), [25748, 25749]);
    expect(c.testo, contains('Scadenze:\nScade il 12/11/2026 — 257,48 €\nScade il 12/12/2026 — 257,49 €\n\nPagamenti:'));
    final r = Conto.daTesto(c.testo);
    expect(r.testo, c.testo);
    expect(r.pagamenti.length, 1, reason: 'una scadenza non è un pagamento');
    expect(r.mancanti, [0, 25497]);
    expect(r.aperte.single.giorno, DateTime(2026, 12, 12));
    expect(r.riepilogo(''), endsWith('*Resta da saldare: 254,97 €*\n\nScadenze:\n12/12/2026 — 254,97 €'));
    r.pagamenti.add(Pagamento(DateTime(2026, 12, 10), 25497));
    expect(r.aperte, isEmpty);
    expect(r.riepilogo(''), endsWith('*Fattura saldata, grazie!*'));
    expect(piuMesi(DateTime(2027, 1, 31), 1), DateTime(2027, 2, 28));
    expect(Conto(importo: 1000).testo, isNot(contains('Scadenze')));
  });

  test('le rate avvisano tre giorni prima e il giorno stesso, finché non sono pagate', () {
    final c = Conto(importo: 20000)..dividi(2, DateTime(2026, 11, 12));
    final n = Nota(conto: true, titolo: 'Bar', testo: c.testo);
    final a = programmaNotifiche([n], DateTime(2026, 11, 1));
    expect(a.map((x) => x.$2), [
      DateTime(2026, 11, 9, 9), DateTime(2026, 11, 12, 9), DateTime(2026, 12, 9, 9), DateTime(2026, 12, 12, 9)]);
    expect(a[0].$3, 'Scade fra 3 giorni, il 12/11/2026: 100,00 € da incassare');
    expect(a[1].$3, 'Scade oggi: 100,00 € da incassare');
    expect(scadeIl(n, DateTime(2026, 12, 12)), isTrue);
    c.pagamenti.add(Pagamento(DateTime(2026, 11, 2), 10000));
    n.testo = c.testo;
    expect(programmaNotifiche([n], DateTime(2026, 11, 3)).map((x) => x.$2.month), [12, 12]);
    expect(scadeIl(n, DateTime(2026, 11, 12)), isFalse);
    n.protetta = true;
    expect(programmaNotifiche([n], DateTime(2026, 11, 3)).first.$3, isNot(contains('€')));
    n.fatta = true;
    expect(programmaNotifiche([n], DateTime(2026, 11, 3)), isEmpty);
  });

  test('nel database un conto è lista = 2 e torna conto', () {
    final n = Nota(conto: true, testo: Conto(importo: 1000).testo);
    final m = n.mappa;
    expect(m['lista'], 2);
    final x = Nota.daMappa({...m, 'id': 1});
    expect(x.conto, isTrue);
    expect(x.lista, isFalse);
    expect(Conto.daTesto(x.testo).importo, 1000);
  });
}
