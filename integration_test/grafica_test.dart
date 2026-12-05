// Foto della grafica nuova sul telefono finto: calendario e Impostazioni (come tk-note per computer).
// «FOTO nome» nel registro = il workflow ricostruisce l'immagine.
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tknote/app.dart';
import 'package:tknote/dati/modelli.dart';
import 'package:tknote/main.dart' as app;
import 'package:tknote/schermate/impostazioni.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> aspetta(WidgetTester t, Finder f, {int secondi = 30}) async {
    for (var i = 0; i < secondi * 4; i++) {
      await t.pump(const Duration(milliseconds: 250));
      if (f.evaluate().isNotEmpty) return;
    }
    throw 'non trovato: $f';
  }

  Future<void> fermo(WidgetTester t, [int ms = 800]) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> foto(WidgetTester t, String nome) async {
    await fermo(t, 1200);
    final vista = t.binding.renderViews.first;
    final strato = vista.debugLayer! as OffsetLayer;
    await t.runAsync(() async {
      final img = await strato.toImage(vista.paintBounds, pixelRatio: vista.flutterView.devicePixelRatio);
      final dati = await img.toByteData(format: ui.ImageByteFormat.png);
      final b64 = base64Encode(dati!.buffer.asUint8List());
      for (var i = 0; i < b64.length; i += 900) {
        // ignore: avoid_print
        print('IMG $nome ${b64.substring(i, i + 900 > b64.length ? b64.length : i + 900)}');
      }
    });
    // ignore: avoid_print
    print('FOTO $nome');
  }

  testWidgets('grafica', (t) async {
    final gestore = FlutterError.onError;
    app.main();
    await aspetta(t, find.text('Inizia'), secondi: 60);
    FlutterError.onError = gestore;
    await t.tap(find.text('Inizia'));
    await aspetta(t, find.text('Di cosa ti occupi?'));
    await t.tap(find.text('Officina e autoricambi'));
    await fermo(t);
    final domani = DateTime.now().add(const Duration(days: 2));
    await archivio.salvaNota(Nota(titolo: 'Richiamare il cliente',
        promemoria: DateTime(domani.year, domani.month, domani.day, 9).millisecondsSinceEpoch));
    await t.tap(find.text('Calendario'));
    await fermo(t);
    await foto(t, '1-calendario');
    // ignore: unawaited_futures
    Navigator.of(t.element(find.byType(Scaffold).first)).push(MaterialPageRoute(builder: (_) => const SchermataImpostazioni()));
    await aspetta(t, find.text('In coppia con tk-clienti'));
    await foto(t, '2-impostazioni');
    await t.drag(find.byType(ListView).last, const Offset(0, -900));
    await foto(t, '3-impostazioni-sotto');
  });
}
