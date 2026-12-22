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

  test('sconto e IVA: importo scontato, totale con l\'IVA, riletti uguali', () {
    final s = Scheda.daModello(modelliPronti.firstWhere((m) => m.id == 'auto'))..data = DateTime(2026, 12, 22);
    s.righe[0]
      ..testi = ['0451103', 'Filtro olio']
      ..prezzo = 1250;
    s.righe.add(RigaScheda(testi: ['0986494', 'Pastiglie freni'], prezzo: 4000, sconto: 10, iva: 22));
    expect(s.righe[1].importo, 3600);
    expect(s.righe[1].importoIva, 792);
    expect(s.imponibile, 4850);
    expect(s.iva, 792);
    expect(s.totale, 5642);
    final t = s.testo;
    expect(t, contains('• 0986494 | Pastiglie freni | 1 | 40,00 € → 36,00 € · sconto 10% · IVA 22%'));
    expect(t, contains('• 0451103 | Filtro olio | 1 | 12,50 € → 12,50 €\n'));
    expect(t, contains('Totale: 56,42 € (imponibile 48,50 €, IVA 7,92 €)'));
    final r = Scheda.daTesto(t);
    expect([for (final x in r.righe) (x.sconto, x.iva)], [(0.0, 0.0), (10.0, 22.0)]);
    expect(r.totale, 5642);
    expect(r.testo, t);
    expect(r.note, '', reason: 'la riga del totale non finisce nelle note');
    final m = s.riepilogo('Mario Rossi');
    expect(m, contains('• 0986494 — Pastiglie freni: 1 × 40,00 € − 10% = 36,00 € + IVA 22%'));
    expect(m, contains('Imponibile: 48,50 €\nIVA: 7,92 €\n*Totale: 56,42 €*'));
    // una riga nuova prende l'IVA delle Impostazioni
    ivaRigheNuove = 22;
    expect(RigaScheda.nuova(2).iva, 22);
    ivaRigheNuove = 0;
  });

  test('lo storico del cliente come messaggio, col totale di tutti i lavori', () {
    final a = Scheda.daModello(modelliPronti.firstWhere((m) => m.id == 'auto'))
      ..data = DateTime(2026, 12, 22)
      ..campi = [Campo('Targa', 'AB123CD')]
      ..righe = [RigaScheda(testi: ['0986494', 'Pastiglie freni'], prezzo: 4000, sconto: 10, iva: 22)];
    final b = Scheda.daModello(modelliPronti.firstWhere((m) => m.id == 'auto'))
      ..data = DateTime(2026, 11, 20)
      ..righe = [RigaScheda(testi: ['', 'Cambio olio e filtri'], prezzo: 8500)];
    expect(
      riepilogoStorico('Mario Rossi', [a, b]),
      '*Storico lavori*\nMario Rossi\n\n'
      '• 22/12/2026 Manutenzione auto · AB123CD: 43,92 €\n  0986494 Pastiglie freni\n'
      '• 20/11/2026 Manutenzione auto: 85,00 €\n  Cambio olio e filtri\n\n'
      'Imponibile: 121,00 €\nIVA: 7,92 €\n*Totale: 128,92 €*',
    );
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
