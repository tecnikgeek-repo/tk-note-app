// Prova della scheda lavori sul telefono finto: primo avvio con la scelta del settore, una scheda
// dell'officina compilata, il modulo dei campi, la scheda nell'elenco della cartella e il PDF.
// «FOTO nome» nel registro = il workflow fotografa lo schermo in quel momento.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tknote/app.dart';
import 'package:tknote/dati/modelli.dart';
import 'package:tknote/dati/scheda.dart';
import 'package:tknote/main.dart' as app;
import 'package:tknote/schermate/comuni.dart';
import 'package:tknote/schermate/cartella.dart';
import 'package:tknote/schermate/scheda.dart';
import 'package:tknote/schermate/stampa.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> aspetta(WidgetTester t, Finder f, {int secondi = 30}) async {
    for (var i = 0; i < secondi * 4; i++) {
      await t.pump(const Duration(milliseconds: 250));
      if (f.evaluate().isNotEmpty) return;
    }
    throw 'non trovato: $f';
  }

  // niente attesa dello schermo fermo: col cursore che lampeggia non si ferma mai e la prova resta appesa
  Future<void> fermo(WidgetTester t, [int ms = 800]) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  // la foto la fa la prova stessa (le stampe non arrivano al registro del telefono): PNG nei documenti dell'app
  Future<void> foto(WidgetTester t, String nome) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await fermo(t, 1200);
    final vista = t.binding.renderViews.first;
    final strato = vista.debugLayer! as OffsetLayer;
    await t.runAsync(() async {
      final img = await strato.toImage(vista.paintBounds, pixelRatio: vista.flutterView.devicePixelRatio);
      final dati = await img.toByteData(format: ui.ImageByteFormat.png);
      // a pezzi nel registro della prova: a fine prova l'app (e i suoi file) viene disinstallata
      final b64 = base64Encode(dati!.buffer.asUint8List());
      for (var i = 0; i < b64.length; i += 900) {
        // ignore: avoid_print
        print('IMG $nome ${b64.substring(i, i + 900 > b64.length ? b64.length : i + 900)}');
      }
    });
    // ignore: avoid_print
    print('FOTO $nome');
  }

  testWidgets('scheda lavori', (t) async {
    final gestore = FlutterError.onError;
    app.main();
    await aspetta(t, find.text('Inizia'), secondi: 60);
    FlutterError.onError = gestore; // l'app mette il suo: gli errori veri devono arrivare alla prova
    await t.tap(find.text('Inizia'));
    await aspetta(t, find.text('Di cosa ti occupi?'));
    await foto(t, '1-settore');
    await t.tap(find.text('Officina e autoricambi'));
    await fermo(t);
    expect(impostazioni.settore, 'auto');

    final c = await archivio.salvaCartella(
        Cartella(nome: 'Mario Rossi', cliente: true, telefono: '000 0000000', email: 'mario@example.com'));
    final ctx = t.element(find.byType(Scaffold).first);
    // ignore: unawaited_futures
    nuovaNota(ctx, lista: false, scheda: modelloScelto, cartella: c.id);
    await aspetta(t, find.widgetWithText(TextField, 'Targa'));
    await t.enterText(find.widgetWithText(TextField, 'Targa'), 'AB123CD');
    await t.enterText(find.widgetWithText(TextField, 'Modello'), 'Fiat Panda 1.2');
    await t.enterText(find.widgetWithText(TextField, 'Km'), '125.000');
    await t.enterText(find.widgetWithText(TextField, 'Codice').first, '0451103');
    await t.enterText(find.widgetWithText(TextField, 'Descrizione').first, 'Filtro olio');
    await t.enterText(find.widgetWithText(TextField, 'Prezzo €').first, '12,50');
    await t.testTextInput.receiveAction(TextInputAction.done);
    FocusManager.instance.primaryFocus?.unfocus();
    await foto(t, '2-testata');
    await t.ensureVisible(find.text('Aggiungi una riga'));
    await fermo(t, 400);
    await t.tap(find.text('Aggiungi una riga'));
    await fermo(t);
    await t.enterText(find.widgetWithText(TextField, 'Descrizione').last, 'Olio motore 5W30');
    await t.enterText(find.widgetWithText(TextField, 'Quantità').last, '4,5');
    await t.enterText(find.widgetWithText(TextField, 'Prezzo €').last, '9');
    FocusManager.instance.primaryFocus?.unfocus();
    await fermo(t);
    expect(find.text('53,00 €'), findsWidgets);
    expect(find.text('40,50 €'), findsWidgets);
    await foto(t, '3-righe');
    await foto(t, '4-totale');
    await t.ensureVisible(find.text('Crea il conto'));
    await fermo(t, 400);
    await t.tap(find.text('Crea il conto'));
    await fermo(t);
    await foto(t, '5-conto-creato');
    await t.ensureVisible(find.text('Manda al cliente'));
    await fermo(t, 400);
    await t.tap(find.text('Manda al cliente'));
    await fermo(t);
    await foto(t, '6-manda');
    await t.ensureVisible(find.text('Salva il PDF nella cartella del cliente'));
    await fermo(t, 400);
    await t.tap(find.text('Salva il PDF nella cartella del cliente'));
    await fermo(t, 1500);
    await t.ensureVisible(find.text('Campi'));
    await fermo(t, 400);
    await t.tap(find.text('Campi'));
    await fermo(t);
    await foto(t, '7-campi');
    await t.state<NavigatorState>(find.byType(Navigator).first).maybePop();
    await fermo(t);
    await t.state<NavigatorState>(find.byType(Navigator).first).maybePop();
    await fermo(t, 2500);

    final note = archivio.noteIn(c.id);
    final scheda = note.firstWhere((n) => n.scheda);
    final s = Scheda.daTesto(scheda.testo);
    // ignore: avoid_print
    print('PROVA scheda=${s.totale} conto=${note.where((n) => n.conto).length} doc=${archivio.documentiIn(c.id).length}');
    // ignore: avoid_print
    print('PROVA testo:\n${scheda.testo}');
    expect(s.totale, 5300);
    expect(note.where((n) => n.conto).length, 1);

    final pdf = await pdfDaScheda(s, cliente: c.nome, contatti: [c.telefono, c.email]);
    final p64 = base64Encode(pdf);
    for (var i = 0; i < p64.length; i += 900) {
      // ignore: avoid_print
      print('PDF ${p64.substring(i, i + 900 > p64.length ? p64.length : i + 900)}');
    }

    // ignore: unawaited_futures
    vai(t.element(find.byType(Scaffold).first), SchermataCartella(c.id)); // finisce solo quando si chiude
    await fermo(t, 1500);
    await foto(t, '8-cartella');

    // un altro settore: in edilizia niente targa né km
    await impostazioni.impostaSettore('edilizia');
    // ignore: unawaited_futures
    nuovaNota(t.element(find.byType(Scaffold).first), lista: false, scheda: modelloScelto, cartella: c.id);
    await aspetta(t, find.widgetWithText(TextField, 'Cantiere'));
    expect(find.widgetWithText(TextField, 'Targa'), findsNothing);
    await t.enterText(find.widgetWithText(TextField, 'Cantiere'), 'Ristrutturazione bagno');
    await t.enterText(find.widgetWithText(TextField, 'Indirizzo'), 'Via Roma 12');
    await t.enterText(find.widgetWithText(TextField, 'Lavorazione').first, 'Posa piastrelle');
    await t.enterText(find.widgetWithText(TextField, 'Unità').first, 'mq');
    await t.enterText(find.widgetWithText(TextField, 'Quantità').first, '18');
    await t.enterText(find.widgetWithText(TextField, 'Prezzo €').first, '25');
    FocusManager.instance.primaryFocus?.unfocus();
    await foto(t, '9-edilizia');
  });
}
