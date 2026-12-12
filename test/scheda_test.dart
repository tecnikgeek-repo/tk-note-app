import 'package:flutter_test/flutter_test.dart';
import 'package:tknote/dati/scheda.dart';

void main() {
  test('la scheda si scrive e si rilegge uguale', () {
    final m = modelliPronti.firstWhere((m) => m.id == 'auto');
    final s = Scheda.daModello(m)
      ..data = DateTime(2026, 12, 5)
      ..note = 'Prossimo tagliando a 140.000 km';
    s.campi[0].valore = 'AB123CD';
    s.campi[2].valore = '125.000';
    s.righe[0]
      ..testi = ['0451103', 'Filtro olio']
      ..quantita = '1'
      ..prezzo = 1250;
    s.righe.add(RigaScheda(testi: ['', 'Olio 5W30 | sintetico'], quantita: '4,5', prezzo: 900));
    expect(s.totale, 1250 + 4050);
    final t = s.testo;
    expect(t, contains('Targa: AB123CD'));
    expect(t, contains('Righe: Codice | Descrizione | Quantità | Prezzo'));
    final r = Scheda.daTesto(t);
    expect(r.nome, 'Manutenzione auto');
    expect(r.data, DateTime(2026, 12, 5));
    expect([for (final c in r.campi) '${c.nome}=${c.valore}'], ['Targa=AB123CD', 'Modello=', 'Km=125.000']);
    expect(r.colonne, ['Codice', 'Descrizione']);
    expect(r.righe.length, 2);
    expect(r.righe[1].testi, ['', 'Olio 5W30 / sintetico']);
    expect(r.righe[1].quante, 4.5);
    expect(r.totale, 5300);
    expect(r.note, 'Prossimo tagliando a 140.000 km');
    expect(r.testo, t);
  });

  test('una scheda vuota resta una scheda', () {
    final s = Scheda.daModello(modelliPronti.first);
    final r = Scheda.daTesto(s.testo);
    expect(r.nome, 'Scheda lavori');
    expect(r.righe.length, 1);
    expect(r.testo, s.testo);
  });

  test('i numeri scritti a mano', () {
    expect(numeroDa('1.000'), 1000);
    expect(numeroDa('1.5'), 1.5);
    expect(numeroDa('2,25'), 2.25);
    expect(numeroScritto(3), '3');
    expect(numeroScritto(2.5), '2,5');
  });

  test('tutti i settori hanno nome e colonne', () {
    expect(modelliPronti.length, greaterThanOrEqualTo(25));
    for (final m in modelliPronti) {
      expect(m.colonne, isNotEmpty);
      expect(m.nomeScheda, isNotEmpty);
    }
    final miei = [modelliPronti[1].copia()..campi.add('Telaio'), Modello(id: 'mio-1', settore: 'Sartoria', nomeScheda: 'Scheda sartoria', campi: ['Capo'], colonne: ['Lavorazione'])];
    final tutti = tuttiIModelli(Modello.leggi(Modello.scrivi(miei)));
    expect(tutti.length, modelliPronti.length + 1);
    expect(tutti[1].campi.last, 'Telaio');
    expect(tutti.last.settore, 'Sartoria');
  });

  test('numero: si scrive e si rilegge, il titolo e il PDF lo portano', () {
    final s = Scheda(nome: 'Accettazione · Manutenzione auto', campi: [Campo('Targa', 'AB123CD'), Campo('Numero di serie', 'X1')])
      ..numero = '12';
    final r = Scheda.daTesto(s.testo);
    expect(r.numero, '12');
    expect(r.campi.map((c) => c.nome), ['Targa', 'Numero di serie']);
    expect(r.titolo, 'Accettazione n. 12');
    expect(Scheda(nome: 'Manutenzione auto', numero: '12').titolo, 'Manutenzione auto n. 12');
    expect(Scheda(nome: 'Manutenzione auto').titolo, 'Manutenzione auto');
  });
}
