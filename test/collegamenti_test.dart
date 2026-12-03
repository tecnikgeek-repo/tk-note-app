import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tknote/dati/collegamenti.dart';
import 'package:tknote/schermate/campo_collegamenti.dart';

List<String> t(String s) => [for (final c in trovaCollegamenti(s)) '${c.tipo.name}:${c.testo}'];

void main() {
  test('telefoni', () {
    expect(t('Chiamare 333 1234567 o 081.1234567.'), ['telefono:333 1234567', 'telefono:081.1234567']);
    expect(t('+39 081 123 4567'), ['telefono:+39 081 123 4567']);
    expect(t('0823/1234567'), ['telefono:0823/1234567']);
    expect(trovaCollegamenti('+39 081 123 4567').single.uri.toString(), 'tel:+390811234567');
  });
  test('email e siti', () {
    expect(t('Scrivi a mario.rossi@esempio.it, grazie'), ['email:mario.rossi@esempio.it']);
    expect(t('vai su www.esempio.it/pagina?x=1. Poi esempio.com'), ['sito:www.esempio.it/pagina?x=1', 'sito:esempio.com']);
    expect(trovaCollegamenti('esempio.com').single.uri.toString(), 'https://esempio.com');
  });
  test('indirizzi', () {
    expect(t('Consegna in Via Roma 12, 80100 Napoli (NA) entro domani'), ['indirizzo:Via Roma 12, 80100 Napoli (NA)']);
    expect(t('Corso Umberto I, 15 - Napoli'), ['indirizzo:Corso Umberto I, 15 - Napoli']);
    expect(t('via giuseppe verdi 3'), ['indirizzo:via giuseppe verdi 3']);
    expect(t('Via 25 Aprile 8/B'), ['indirizzo:Via 25 Aprile 8/B']);
    expect(t("Piazza dell'Unità, n. 4"), ["indirizzo:Piazza dell'Unità, n. 4"]);
    expect(t('Via Roma 12\n333 1234567'), ['indirizzo:Via Roma 12', 'telefono:333 1234567']);
  });
  test('quello che non va toccato', () {
    for (final s in [
      '03/12/2026', '2026-12-03', 'ore 09:30', '1.250,00 euro', '350.000', 'P.IVA 01234567890', 'P. IVA: 0123456789',
      'IBAN IT60X0542811101000000123456', 'vado via alle 10', 'via email 2 volte', 'Corso di inglese 2', 'Ordine n. 3331234567',
      'misure 30 x 40', 'fine.Poi', '12 uova', 'L. 104 del 1992',
    ]) {
      expect(t(s), isEmpty, reason: s);
    }
  });
  testWidgets('il tocco apre solo sopra al collegamento', (w) async {
    final c = ControlloCollegamenti(text: 'ciao 333 1234567'), f = FocusNode();
    var toccato = false;
    await w.pumpWidget(MaterialApp(
        home: Scaffold(
            body: CampoCollegamenti(
                controllo: c,
                fuoco: f,
                campo: (onTap) => TextField(
                    controller: c,
                    focusNode: f,
                    onTap: () {
                      toccato = true;
                      onTap();
                    })))));
    final r = w.getRect(find.byType(EditableText));
    await w.tapAt(r.centerLeft + const Offset(120, 0)); // sopra il numero
    await w.pump(const Duration(milliseconds: 400));
    expect(toccato, isTrue);
    expect(f.hasFocus, isFalse, reason: 'apre e non scrive');
    await w.pump(const Duration(seconds: 1));
    await w.tapAt(r.centerRight - const Offset(5, 0)); // spazio vuoto a destra
    await w.pump(const Duration(milliseconds: 400));
    expect(f.hasFocus, isTrue, reason: 'si scrive');
    await w.pumpWidget(const SizedBox());
    await w.pump(const Duration(seconds: 5));
  });
}
