// Anteprime delle schermate (caratteri veri) in build/anteprime/, per controllarle senza telefono.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tknote/app.dart';
import 'package:tknote/dati/impostazioni.dart';
import 'package:tknote/dati/modelli.dart';
import 'package:tknote/schermate/cartella.dart';
import 'package:tknote/schermate/home.dart';
import 'package:tknote/schermate/impostazioni.dart';
import 'package:tknote/schermate/nota.dart';
import 'package:tknote/tema.dart';

import 'caratteri.dart';
import 'dati_test.dart' show archivioDiProva, dati;

Future<void> _scatta(WidgetTester t, Widget w, String nome) async {
  final k = GlobalKey();
  await t.pumpWidget(RepaintBoundary(
    key: k,
    child: MaterialApp(
      key: ValueKey(nome),
      debugShowCheckedModeBanner: false,
      theme: temaKit(),
      locale: const Locale('it'),
      supportedLocales: const [Locale('it')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: w,
    ),
  ));
  await t.pump(const Duration(seconds: 1));
  expect(t.takeException(), isNull, reason: nome);
  await t.runAsync(() async {
    final img = await (k.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory('build/anteprime').createSync(recursive: true);
    File('build/anteprime/$nome.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 2));
}

void main() {
  late Cartella cliente, sotto;
  late Nota lista, testo;

  setUpAll(() async {
    configTk = configNote;
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await initializeDateFormatting('it_IT');
    impostazioni = await Impostazioni.carica();
    archivio = await archivioDiProva();
    cliente = await archivio.salvaCartella(Cartella(
        nome: 'Bar Esempio', cliente: true, colore: 1, telefono: '000 0000000', email: 'info@example.com', indirizzo: 'Via di Prova 1, Napoli'));
    await archivio.salvaCartella(Cartella(nome: 'Officina Demo', cliente: true, colore: 5));
    await archivio.salvaCartella(Cartella(nome: 'Casa', colore: 3));
    sotto = await archivio.salvaCartella(Cartella(nome: 'Preventivi', padre: cliente.id, colore: 4));
    await archivio.salvaCartella(Cartella(nome: 'Fatture', padre: cliente.id, colore: 6));
    for (final (c, n) in [
      (cliente.id, 'Contratto di assistenza.pdf'),
      (cliente.id, 'Listino prezzi.xlsx'),
      (sotto.id, 'Preventivo insegna.pdf'),
      (sotto.id, 'Calcolo costi.xlsx'),
    ]) {
      await archivio.aggiungiDocumento(c, n, dati('x' * 48000));
    }
    final o = DateTime.now();
    lista = await archivio.salvaNota(Nota(titolo: 'Lista della spesa', lista: true, colore: 5, righe: [
      RigaLista('Uova', fatta: true), RigaLista('Latte'), RigaLista('Frutta'), RigaLista('Succo')]));
    testo = await archivio.salvaNota(Nota(titolo: 'Sopralluogo', colore: 2, cartella: cliente.id,
        testo: 'Misurare la vetrina.\nChiedere le foto del locale.\nMandare il preventivo entro venerdì.',
        promemoria: DateTime(o.year, o.month, o.day, 23, 50).millisecondsSinceEpoch));
    await archivio.salvaNota(Nota(titolo: 'Ristoranti', testo: 'Roma, Italia', colore: 1));
    await archivio.salvaNota(Nota(titolo: 'Password', testo: 'segreta', colore: 3, protetta: true));
    await archivio.salvaNota(Nota(titolo: 'Viaggio', testo: 'Hotel\nAttività', colore: 6, fatta: true));
    await archivio.salvaNota(Nota(titolo: 'Appuntamento dal commercialista', testo: 'Portare i documenti', colore: 0));
    await caricaCaratteri();
  });

  testWidgets('anteprime', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    await _scatta(t, const SchermataHome(), '1-note');
    await t.runAsync(() => impostazioni.impostaGriglia(true));
    await _scatta(t, const SchermataHome(), '2-griglia');
    await t.runAsync(() => impostazioni.impostaGriglia(false));
    await _scatta(t, const SchermataHome(scheda: 1), '3-cartelle');
    await _scatta(t, SchermataCartella(cliente.id), '4-cliente');
    await _scatta(t, SchermataCartella(sotto.id), '5-sottocartella');
    await _scatta(t, SchermataNota(testo), '6-nota');
    await _scatta(t, SchermataNota(lista), '7-lista');
    await _scatta(t, const SchermataHome(scheda: 2), '8-calendario');
    await _scatta(t, const SchermataModificaCartella(cliente: true), '9-nuovo-cliente');
    await _scatta(t, const SchermataImpostazioni(), '10-impostazioni');
    await _scatta(t, const SchermataAvvio(), '11-avvio');
    // telefono stretto: niente deve uscire dai bordi
    t.view.physicalSize = const Size(320, 600);
    await _scatta(t, const SchermataHome(), 's-note');
    await _scatta(t, SchermataCartella(cliente.id), 's-cliente');
    await _scatta(t, SchermataNota(lista), 's-lista');
    await _scatta(t, const SchermataHome(scheda: 2), 's-calendario');
  });

  testWidgets('scrivere una nota la salva una volta sola', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    final prima = archivio.note.length;
    await t.pumpWidget(MaterialApp(home: SchermataNota(Nota())));
    await t.enterText(find.byType(TextField).first, 'Titolo di prova');
    await t.pump(const Duration(seconds: 1));
    await t.enterText(find.byType(TextField).last, 'Testo di prova');
    await t.runAsync(() async {
      await t.pumpWidget(const SizedBox());
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    expect(archivio.note.length, prima + 1);
    final n = archivio.note.firstWhere((n) => n.titolo == 'Titolo di prova');
    expect(n.testo, 'Testo di prova');
  });
}
