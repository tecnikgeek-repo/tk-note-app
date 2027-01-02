import 'package:flutter_test/flutter_test.dart';
import 'package:tknote/dati/modelli.dart';
import 'package:tknote/dati/promemoria.dart';
import 'package:tknote/dati/scadenze.dart';
import 'package:tknote/dati/scheda.dart';

void main() {
  final mezzo = [Campo('Targa', 'ab 123 cd'), Campo('Modello', 'Fiat Panda'), Campo('Km', '')];

  test('«ogni 2 anni» salta un anno', () {
    final i = DateTime(2027, 3, 15, 9);
    expect(prossima(i, Ripeti.dueAnni, DateTime(2027, 1, 1)), i);
    expect(prossima(i, Ripeti.dueAnni, DateTime(2027, 3, 16)), DateTime(2029, 3, 15, 9));
    expect(prossima(i, Ripeti.dueAnni, DateTime(2029, 5, 1)), DateTime(2031, 3, 15, 9));
    expect(prossima(i, Ripeti.dueAnni, DateTime(2030, 1, 1)), DateTime(2031, 3, 15, 9));
    expect(prossima(DateTime(2028, 2, 29, 9), Ripeti.dueAnni, DateTime(2029, 1, 1)), DateTime(2030, 2, 28, 9));
  });

  test('le versioni vecchie leggono «ogni 2 anni» come un numero in fondo', () {
    expect(Ripeti.dueAnni.index, 5);
    expect(Ripeti.anno.index, 4);
  });

  test('solo i settori con la targa hanno le scadenze', () {
    expect(conScadenze(modelliPronti.firstWhere((m) => m.id == 'auto')), isTrue);
    expect(conScadenze(modelliPronti.firstWhere((m) => m.id == 'moto')), isTrue);
    expect(conScadenze(modelliPronti.firstWhere((m) => !m.campi.any((c) => c.toLowerCase().contains('targa')))),
        isFalse);
    expect(conScadenze(null), isFalse);
  });

  test('ogni scheda vettura ha le scadenze, anche senza il campo «Targa»', () {
    final officina = modelliPronti.firstWhere((m) => m.id == 'auto').copia()..campi = ['Tg', 'Veicolo', 'Km'];
    expect(conScadenze(officina), isTrue);
    final moto = modelliPronti.firstWhere((m) => m.id == 'moto').copia()..campi = ['Mezzo'];
    expect(conScadenze(moto), isTrue);
    final generico = modelliPronti.firstWhere((m) => m.id == 'generico');
    expect(conScadenze(generico), isFalse);
  });

  test('revisione e bollo diventano note con il promemoria, si ritrovano e si tolgono', () {
    final vuote = leggiScadenze(const [], 7, targaDi(mezzo));
    expect(vuote.map((s) => s.tipo), ['Revisione', 'Bollo']);
    expect(vuote.every((s) => s.giorno == null && s.nota == null), isTrue);

    vuote[0]
      ..giorno = DateTime(2027, 3, 15)
      ..ripeti = Ripeti.dueAnni;
    vuote[1]
      ..giorno = DateTime(2027, 1, 31)
      ..ripeti = Ripeti.anno;
    final (salva, togli) = notePerScadenze(vuote, 7, mezzo);
    expect(togli, isEmpty);
    expect(salva.map((n) => n.titolo), ['Revisione AB 123 CD', 'Bollo AB 123 CD']);
    expect(salva[0].testo, 'Scadenza della revisione: ab 123 cd · Fiat Panda');
    expect(salva[1].testo, 'Scadenza del bollo: ab 123 cd · Fiat Panda');
    expect(salva[0].promemoria, DateTime(2027, 3, 15, 9).millisecondsSinceEpoch);
    expect(salva[0].ripeti, Ripeti.dueAnni);
    expect(salva.every((n) => n.cartella == 7), isTrue);

    // la targa scritta in un altro modo è la stessa vettura; in un'altra cartella no
    final note = [for (final n in salva) n..id = salva.indexOf(n) + 1];
    final di = leggiScadenze(note, 7, 'AB123CD');
    expect(di.map((s) => s.nota?.id), [1, 2]);
    expect(di[0].giorno, DateTime(2027, 3, 15, 9));
    expect(di[0].ripeti, Ripeti.dueAnni);
    expect(leggiScadenze(note, 8, 'AB123CD').every((s) => s.nota == null), isTrue);

    // niente di cambiato: niente da salvare
    expect(notePerScadenze(di, 7, mezzo).$1, isEmpty);

    // cambia la data del bollo, la revisione si toglie
    di[1].giorno = DateTime(2028, 1, 31);
    di[0].giorno = null;
    final (s2, t2) = notePerScadenze(di, 7, mezzo);
    expect(s2.map((n) => n.id), [2]);
    expect(s2.single.promemoria, DateTime(2028, 1, 31, 9).millisecondsSinceEpoch);
    expect(t2.map((n) => n.id), [1]);
  });

  test('senza targa non nasce niente', () {
    final s = leggiScadenze(const [], 7, '')..first.giorno = DateTime(2027, 3, 15);
    expect(notePerScadenze(s, 7, [Campo('Targa', ''), Campo('Modello', '')]).$1, isEmpty);
  });
}
