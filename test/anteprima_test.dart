import 'dart:async';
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
import 'package:tknote/dati/conto.dart';
import 'package:tknote/dati/coppia.dart';
import 'package:tknote/dati/impostazioni.dart';
import 'package:tknote/dati/lettura.dart';
import 'package:tknote/dati/modelli.dart';
import 'package:tknote/dati/scrittura.dart';
import 'package:tknote/dati/campi_cliente.dart';
import 'package:tknote/dati/scheda.dart';
import 'package:tknote/schermate/accettazione.dart';
import 'package:tknote/schermate/attivita.dart';
import 'package:tknote/schermate/cartella.dart';
import 'package:tknote/schermate/stampa.dart';
import 'package:tknote/schermate/home.dart';
import 'package:tknote/schermate/impostazioni.dart';
import 'package:tknote/schermate/lettore.dart';
import 'package:tknote/schermate/modifica_foglio.dart';
import 'package:tknote/schermate/nota.dart';
import 'package:tknote/schermate/scheda.dart';
import 'package:tknote/tema.dart';

import 'caratteri.dart';
import 'dati_test.dart' show archivioDiProva, dati;

Future<void> _scatta(WidgetTester t, Widget w, String nome, {Future<void> Function()? prima}) async {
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
  if (prima != null) await prima();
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
  late Nota lista, testo, conto;
  late Documento foglio;
  final spese = [
    Foglio('Spese', [
      ['Data', 'Cosa', 'Importo'],
      ['04/12/2026', 'Benzina furgone', '85,40'],
      ['05/12/2026', 'Pranzo cliente', '32,00'],
      ['06/12/2026', 'Benzina furgone', '79,10'],
      ['', 'Totale', '196,50'],
    ]),
    Foglio('Note', [
      ['Promemoria'],
    ]),
  ];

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
    conto = await archivio.salvaNota(Nota(
        titolo: 'Bar Esempio, consegna arredi',
        conto: true,
        colore: 4,
        cartella: cliente.id,
        testo: Conto(fattura: '87/2026', importo: 100000, rate: [
          Rata(DateTime(2026, 11, 20), 50000),
          Rata(DateTime(o.year, o.month, o.day), 25000),
          Rata(DateTime(o.year, o.month + 1, 12), 25000),
        ], pagamenti: [
          Pagamento(DateTime(2026, 11, 20), 20000),
          Pagamento(DateTime(2026, 11, 27), 30000),
          Pagamento(DateTime(2026, 12, 4), 10000),
        ]).testo));
    foglio = await archivio.aggiungiDocumento(cliente.id, 'Spese furgone.xlsx', Stream.value(scriviXlsx(spese)));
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
    t.view.physicalSize = const Size(390, 1500);
    await _scatta(t, SchermataNota(conto), '12-conto');
    await _scatta(t, SchermataNota(conto), '12b-conto-dividi', prima: () async {
      await t.tap(find.text('Dividi in rate'));
      await t.pumpAndSettle();
      expect(find.text('2 rate'), findsOneWidget);
    });
    t.view.physicalSize = const Size(390, 844);
    await _scatta(t, SchermataModificaFoglio(foglio, spese), '13-foglio-modifica');
    // accettazione (officina) e intestazione dell'attività
    await t.runAsync(() async {
      await impostazioni.impostaSettore('auto');
      await impostazioni.salvaIntestazione({
        'ragioneSociale': 'Officina Esempio', 'indirizzo': 'Via di Prova 10', 'cap': '80100', 'citta': 'Napoli',
        'provincia': 'NA', 'piva': '01234567890', 'telefono': '000 0000000', 'email': 'officina@example.com',
        'noteFooter': 'I ricambi sostituiti restano a disposizione del cliente per 7 giorni.',
      });
      cliente.campi = 'Targa: AB123CD\nModello: Fiat Panda\nKm: 125.000\n\nTarga: EF456GH\nModello: Opel Meriva\nKm: 236.000';
      await archivio.salvaCartella(cliente);
      // un lavoro già fatto sulla Panda: compare nell'accettazione
      final fatta = Scheda.daModello(modelliPronti.firstWhere((m) => m.id == 'auto'))
        ..data = DateTime(2026, 11, 20)
        ..campi = [Campo('Targa', 'AB123CD'), Campo('Modello', 'Fiat Panda'), Campo('Km', '118.000')]
        ..righe = [RigaScheda(testi: ['', 'Cambio olio e filtri'], prezzo: 8500)];
      await archivio.salvaNota(Nota(scheda: true, testo: fatta.testo, cartella: cliente.id));
    });
    await _scatta(t, const SchermataAccettazione(), '15-accettazione');
    await _scatta(t, SchermataAccettazione(cartella: cliente), '16-accettazione-cliente');
    await _scatta(t, const SchermataScegliCliente('Manutenzione auto'), '16b-scegli-cliente');
    // una manutenzione nuova sulla Panda: i lavori già fatti si vedono mentre si scrive
    final nuovaPanda = Scheda.daModello(modelliPronti.firstWhere((m) => m.id == 'auto'))
      ..campi = [Campo('Targa', 'AB 123 CD'), Campo('Modello', 'Fiat Panda'), Campo('Km')];
    await _scatta(t, SchermataNota(Nota(scheda: true, testo: nuovaPanda.testo, cartella: cliente.id)), '16c-manutenzione-storia',
        prima: () async {
      expect(find.text('Lavori già fatti (1)'), findsOneWidget);
      expect(find.textContaining('Cambio olio e filtri'), findsOneWidget);
    });
    // revisione e bollo della Panda: una nota con il promemoria nella cartella del cliente
    final revisione = Nota(
        cartella: cliente.id,
        titolo: 'Revisione AB123CD',
        testo: 'Scadenza della revisione: AB123CD · Fiat Panda',
        promemoria: DateTime(2027, 3, 15, 9).millisecondsSinceEpoch,
        ripeti: Ripeti.dueAnni);
    await t.runAsync(() => archivio.salvaNota(revisione));
    await _scatta(t, SchermataMezzo(cliente.id, 0), '16d-vettura-scadenze', prima: () async {
      expect(find.text('Scadenza revisione'), findsOneWidget);
      expect(find.textContaining('ogni 2 anni'), findsOneWidget);
      expect(find.text('Tocca per mettere la data'), findsOneWidget);
    });
    await t.runAsync(() => archivio.cestina(revisione));
    await _scatta(t, const SchermataAttivita(), '17-attivita');
    // sconto e IVA nelle righe, poi lo storico dei lavori del cliente col totale
    final conIva = Scheda.daModello(modelliPronti.firstWhere((m) => m.id == 'auto'))
      ..data = DateTime(2026, 12, 22)
      ..campi = [Campo('Targa', 'AB123CD'), Campo('Modello', 'Fiat Panda'), Campo('Km', '126.500')]
      ..righe = [
        RigaScheda(testi: ['0986494', 'Pastiglie freni anteriori'], prezzo: 4000, sconto: 10, iva: 22),
        RigaScheda(testi: ['', 'Manodopera'], quantita: '1,5', prezzo: 3500, iva: 22),
      ];
    t.view.physicalSize = const Size(390, 1700);
    await _scatta(t, SchermataNota(Nota(scheda: true, testo: conIva.testo, cartella: cliente.id)), '28-sconto-iva');
    t.view.physicalSize = const Size(390, 844);
    await t.runAsync(() async {
      await archivio.salvaNota(Nota(scheda: true, testo: conIva.testo, cartella: cliente.id));
      final pdf = await pdfDaScheda(conIva, cliente: 'Bar Esempio', contatti: ['000 0000000']);
      File('build/anteprime/28b-sconto-iva.pdf').writeAsBytesSync(pdf);
    });
    expect(lavoriDelCliente(cliente.id).length, 2);
    await _scatta(t, SchermataCartella(cliente.id), '29-cliente-storico', prima: () async {
      expect(find.text('Storico lavori (2)'), findsOneWidget);
    });
    await _scatta(t, SchermataStorico(cliente.id), '30-storico', prima: () async {
      expect(find.text(euro(8500 + conIva.totale)), findsOneWidget);
      expect(find.text('Manda al cliente'), findsOneWidget);
      expect(find.text('Stampa lo storico'), findsOneWidget);
    });
    await t.runAsync(() async {
      final pdf = await pdfStorico([for (final (_, s) in lavoriDelCliente(cliente.id)) s],
          cliente: 'Bar Esempio', contatti: ['000 0000000']);
      File('build/anteprime/30b-storico.pdf').writeAsBytesSync(pdf);
    });
    // schede preferite: si salvano dai campi di una scheda, si scelgono quando se ne aggiunge una
    await _scatta(t, const SchermataPreferite(), '23-preferite-vuote');
    final auto = Modello.leggi(Modello.scrivi([modelliPronti.firstWhere((m) => m.id == 'auto')])).single;
    await _scatta(t, SchermataModello(auto.copia()..nomeScheda = 'Manutenzione attrezzatura', perScheda: true),
        '24-preferita-salva', prima: () async {
      await t.scrollUntilVisible(find.text('Salvala fra le schede preferite'), 300, scrollable: find.byType(Scrollable).first);
      await t.drag(find.byType(ListView), const Offset(0, -600));
      await t.pumpAndSettle();
      await t.tap(find.text('Salvala fra le schede preferite'));
      await t.pumpAndSettle();
    });
    await _scatta(t, SchermataModello(auto.copia()..nomeScheda = 'Manutenzione attrezzatura', perScheda: true),
        '24b-salvata', prima: () async {
      await t.drag(find.byType(ListView), const Offset(0, -1200));
      await t.pumpAndSettle();
      await t.tap(find.text('Salvala fra le schede preferite'));
      await t.pumpAndSettle();
      await t.runAsync(() async {
        await t.tap(find.text('Salva').last);
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await t.pump(const Duration(seconds: 1));
    });
    expect(archivio.preferite.single.nomeScheda, 'Manutenzione attrezzatura');
    await t.runAsync(() => archivio.salvaPreferita(auto.copia(id: '')
      ..nomeScheda = 'Tagliando furgoni'
      ..campi = ['Targa', 'Km', 'Autista', 'Prossimo controllo']));
    await _scatta(t, const SchermataPreferite(), '25-preferite');
    await _scatta(t, SchermataModello(archivio.preferite.last, preferita: true), '25b-preferita');
    await _scatta(t, const SchermataHome(), '26-quale-scheda', prima: () async {
      final BuildContext ctx = t.element(find.byType(NavigationBar));
      unawaited(nuovaSchedaIn(ctx, null));
      await t.pumpAndSettle();
      expect(find.text('Manutenzione auto (campi del settore)'), findsOneWidget);
    });
    await _scatta(t, const SchermataHome(), '27-scheda-da-preferita', prima: () async {
      final BuildContext ctx = t.element(find.byType(NavigationBar));
      unawaited(nuovaSchedaIn(ctx, null));
      await t.pumpAndSettle();
      await t.tap(find.text('Tagliando furgoni'));
      await t.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Autista'), findsOneWidget);
    });
    await t.runAsync(() async {
      for (final m in archivio.preferite) {
        await archivio.eliminaPreferita(m.id);
      }
    });
    await _scatta(t, SchermataMezzi(cliente.id), '21-vetture');
    await _scatta(t, SchermataMezzo(cliente.id, 0), '22-vettura');
    await _scatta(t, SchermataCartella(cliente.id), '18-cliente-con-dati');
    await _scatta(t, SchermataModificaCartella(cartella: cliente), '19-modifica-cliente');
    await t.runAsync(() async {
      final s = Scheda.daModello(modelliPronti.firstWhere((m) => m.id == 'auto'))
        ..nome = 'Accettazione · Manutenzione auto'
        ..campi = [Campo('Targa', 'AB123CD'), Campo('Modello', 'Fiat Panda'), Campo('Km', '125.000')]
        ..righe = [RigaScheda(testi: ['', 'Tagliando']), RigaScheda(testi: ['', 'Controllo freni'])]
        ..note = 'Rumore quando frena, spia motore accesa a freddo';
      final pdf = await pdfDaScheda(s, cliente: 'Bar Esempio', contatti: ['000 0000000']);
      Directory('build/anteprime').createSync(recursive: true);
      File('build/anteprime/20-accettazione.pdf').writeAsBytesSync(pdf);
    });
    await _scatta(t, SchermataDocumento(foglio), '14-foglio-cerca', prima: () async {
      // il foglio si legge in un altro isolato: si aspetta davvero, finché compare
      for (var i = 0; i < 50 && find.text('Benzina furgone').evaluate().isEmpty; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await t.pump();
      }
      expect(find.text('Benzina furgone'), findsWidgets);
      await t.tap(find.byTooltip('Cerca nel documento'));
      await t.pump();
      await t.enterText(find.byType(TextField), 'benzina');
      await t.pump(const Duration(milliseconds: 300));
    });
    // telefono stretto: niente deve uscire dai bordi
    t.view.physicalSize = const Size(320, 600);
    await _scatta(t, const SchermataHome(), 's-note');
    await _scatta(t, SchermataCartella(cliente.id), 's-cliente');
    await _scatta(t, SchermataNota(lista), 's-lista');
    await _scatta(t, SchermataNota(conto), 's-conto');
    await _scatta(t, SchermataModificaFoglio(foglio, spese), 's-foglio-modifica');
    await _scatta(t, const SchermataHome(scheda: 2), 's-calendario');
  });

  testWidgets('accettazione: crea il cliente con i suoi dati e la scheda nella sua cartella', (t) async {
    t.view.physicalSize = const Size(390, 2400);
    t.view.devicePixelRatio = 1;
    await t.runAsync(() => impostazioni.impostaSettore('auto'));
    await t.pumpWidget(MaterialApp(home: const SchermataAccettazione()));
    await t.pump(const Duration(milliseconds: 300));
    await t.enterText(find.widgetWithText(TextField, 'Nome e cognome'), 'Giulia Verdi');
    await t.enterText(find.widgetWithText(TextField, 'Telefono'), '333 7654321');
    await t.enterText(find.widgetWithText(TextField, 'Targa'), 'ZZ999ZZ');
    await t.enterText(find.widgetWithText(TextField, 'Km'), '80.000');
    await t.enterText(find.widgetWithText(TextField, 'Cosa ha notato il cliente, es. rumore quando frena'), 'Vibra in autostrada');
    await t.enterText(find.byType(TextField).last, 'Tagliando\nCambio gomme');
    await t.runAsync(() async {
      await t.tap(find.text('Salva e apri la scheda'));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await t.pump(const Duration(milliseconds: 300));
    final c = archivio.tutteCartelle.firstWhere((x) => x.nome == 'Giulia Verdi');
    expect(c.cliente, isTrue);
    expect(c.telefono, '333 7654321');
    expect(c.campi, contains('Targa: ZZ999ZZ'));
    expect(c.campi, isNot(contains('80.000')), reason: 'i km sono della visita, non dell\'archivio');
    final n = archivio.tutteNote.firstWhere((x) => x.cartella == c.id && x.scheda);
    final s = Scheda.daTesto(n.testo);
    expect(s.accettazione, isTrue);
    expect(s.campi.firstWhere((x) => x.nome == 'Targa').valore, 'ZZ999ZZ');
    expect(s.righe.map((r) => r.testi.join(' ').trim()), ['Tagliando', 'Cambio gomme']);
    expect(s.note, 'Vibra in autostrada');
    expect(s.numero, isNotEmpty);
    final primo = s.numero;
    String pdfDel(String num) => 'Accettazione n. $num';
    expect(archivio.documentiIn(c.id).where((d) => d.nome.startsWith(pdfDel(primo))).length, 1, reason: 'PDF salvato da solo');

    // seconda accettazione dello stesso cliente: la vettura si sceglie, i km restano vuoti, il numero è il prossimo
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(MaterialApp(home: SchermataAccettazione(cartella: c)));
    await t.pump(const Duration(milliseconds: 300));
    final km = t.widget<TextField>(find.widgetWithText(TextField, 'Km'));
    expect(km.controller!.text, '', reason: 'i km sono quelli di oggi');
    final targa = t.widget<TextField>(find.widgetWithText(TextField, 'Targa'));
    expect(targa.controller!.text, 'ZZ999ZZ');
    final numero = t.widget<TextField>(find.byType(TextField).first);
    expect(numero.controller!.text, '${int.parse(primo) + 1}');
    // stesso numero della prima = correzione: si sovrascrive, accettazione e PDF
    await t.enterText(find.byType(TextField).first, primo);
    await t.pump();
    expect(find.textContaining('salvando la correggi'), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField).last).controller!.text, 'Tagliando\nCambio gomme',
        reason: 'scrivendo il numero si ricaricano i suoi dati');
    await t.enterText(find.widgetWithText(TextField, 'Km'), '80.500');
    await t.enterText(find.widgetWithText(TextField, 'Cosa ha notato il cliente, es. rumore quando frena'), 'Vibra a 120 all\'ora');
    await t.runAsync(() async {
      await t.tap(find.text('Salva e apri la scheda'));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await t.pump(const Duration(milliseconds: 300));
    final acc = accettazioni().where((x) => x.$1.cartella == c.id).toList();
    expect(acc.length, 1, reason: 'stesso numero: nessuna accettazione in più');
    expect(acc.single.$2.note, 'Vibra a 120 all\'ora');
    expect(archivio.documentiIn(c.id).where((d) => d.nome.startsWith(pdfDel(primo))).length, 1, reason: 'PDF sovrascritto');

    // dall'accettazione la scheda dei lavori: stesso numero, stessa vettura, i lavori come righe
    late BuildContext ctx;
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    })));
    expect(accettazioniDaLavorare(c.id).length, 1);
    await t.runAsync(() async {
      unawaited(schedaDaAccettazione(ctx, acc.single.$1));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await t.pump(const Duration(milliseconds: 300));
    final lavori = archivio.tutteNote
        .where((x) => x.cartella == c.id && x.scheda)
        .map((x) => Scheda.daTesto(x.testo))
        .where((x) => !x.accettazione)
        .single;
    expect(lavori.numero, primo);
    expect(lavori.campi.firstWhere((x) => x.nome == 'Targa').valore, 'ZZ999ZZ');
    expect(lavori.righe.map((r) => r.testi.join(' ').trim()), ['Tagliando', 'Cambio gomme']);
    expect(accettazioniDaLavorare(c.id), isEmpty);
    expect(lavori.titolo, 'Manutenzione auto n. $primo');

    // la vettura scelta non cambia l'archivio (lo decide l'utente); una scheda nuova parte dalla vettura, km vuoti
    expect(leggiMezzi(archivio.cartella(c.id)!.campi).length, 1);
    final prima = archivio.tutteNote.length;
    await t.runAsync(() async {
      unawaited(schedaDaMezzo(ctx, archivio.cartella(c.id)!, leggiMezzi(archivio.cartella(c.id)!.campi).first,
          modelliPronti.firstWhere((m) => m.id == 'auto')));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await t.pump(const Duration(milliseconds: 300));
    expect(archivio.tutteNote.length, prima + 1);
    final daMezzo = archivio.tutteNote
        .where((x) => x.cartella == c.id && x.scheda)
        .map((x) => Scheda.daTesto(x.testo))
        .where((x) => !x.accettazione && x.numero.isEmpty)
        .single;
    expect(daMezzo.campi.firstWhere((x) => x.nome == 'Targa').valore, 'ZZ999ZZ');
    expect(daMezzo.campi.firstWhere((x) => x.nome == 'Km').valore, '');

    // dalla prima pagina dritti alla manutenzione: il cliente (cercato per targa), poi la sua vettura
    expect(cercaClienti('zz 999').map((x) => x.id), [c.id]);
    expect(cercaClienti('nessuno così'), isEmpty);
    final primaDiretta = {for (final x in archivio.tutteNote) x.id};
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      ctx = c;
      return const Scaffold();
    })));
    unawaited(aggiungi(ctx, null));
    await t.pumpAndSettle();
    await t.tap(find.text('Manutenzione auto di un cliente (scegli la vettura)'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'zz999');
    await t.pumpAndSettle();
    await t.tap(find.text(c.nome));
    await t.pumpAndSettle();
    await t.runAsync(() async {
      await t.tap(find.textContaining('Vettura: ZZ999ZZ'));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await t.pump(const Duration(milliseconds: 500));
    final diretta = archivio.tutteNote.where((x) => !primaDiretta.contains(x.id)).single;
    expect(diretta.cartella, c.id);
    expect(Scheda.daTesto(diretta.testo).campi.firstWhere((x) => x.nome == 'Targa').valore, 'ZZ999ZZ');
    final precedenti = lavoriPrecedenti(diretta, Scheda.daTesto(diretta.testo));
    expect(precedenti, isNotEmpty, reason: 'nella manutenzione diretta si vedono i lavori già fatti');
    expect(precedenti.any((x) => x.$1.id == diretta.id), isFalse, reason: 'senza lei stessa');
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 300)); // la pagina finisce di aprirsi
    }
    expect(find.text('Lavori già fatti (${precedenti.length})'), findsOneWidget);

    // da una sottocartella del cliente («Manutenzione veicolo») si fa tutto come dalla sua cartella:
    // accettazione col cliente e la sua vettura, PDF intestato a lui ma salvato nella sottocartella
    final sotto = await t.runAsync(() => archivio.salvaCartella(Cartella(padre: c.id, nome: 'Manutenzione veicolo')));
    expect(clienteDi(sotto!.id)?.id, c.id);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(MaterialApp(home: SchermataAccettazione(cartella: clienteDi(sotto.id), dove: sotto.id)));
    await t.pump(const Duration(milliseconds: 300));
    expect(t.widget<TextField>(find.widgetWithText(TextField, 'Targa')).controller!.text, 'ZZ999ZZ',
        reason: 'la vettura del cliente si prende da sola');
    final nuovo = t.widget<TextField>(find.byType(TextField).first).controller!.text;
    await t.enterText(find.widgetWithText(TextField, 'Km'), '81.000');
    await t.runAsync(() async {
      await t.tap(find.text('Salva e apri la scheda'));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await t.pump(const Duration(milliseconds: 300));
    final accSotto = accettazioni().where((x) => x.$2.numero == nuovo).single;
    expect(accSotto.$1.cartella, sotto.id, reason: 'resta nella sottocartella');
    expect(archivio.documentiIn(sotto.id).where((d) => d.nome.startsWith(pdfDel(nuovo))).length, 1);
    expect(accettazioniDaLavorare(sotto.id).map((x) => x.$2.numero), [nuovo]);
    expect(accettazioniDaLavorare(c.id).map((x) => x.$2.numero), [nuovo], reason: 'il cliente le vede tutte');
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    })));
    await t.runAsync(() async {
      unawaited(schedaDaAccettazione(ctx, accSotto.$1, dove: sotto.id));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await t.pump(const Duration(milliseconds: 300));
    expect(schedaLavoriNumero(sotto.id, nuovo)?.cartella, sotto.id);
    expect(accettazioniDaLavorare(sotto.id), isEmpty);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('una scheda nuova resta solo se si salva', (t) async {
    t.view.physicalSize = const Size(390, 1600);
    t.view.devicePixelRatio = 1;
    final auto = modelliPronti.firstWhere((m) => m.id == 'auto');
    final c = await t.runAsync(() => archivio.salvaCartella(
        Cartella(nome: 'Prova Salva', cliente: true, campi: 'Targa: SS111SS\nModello: Fiat Uno')));
    int quante() => archivio.tutteNote.where((x) => x.cartella == c!.id).length;
    Future<void> attendi() async {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 300));
      }
    }

    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(theme: temaKit(), home: Builder(builder: (x) {
      ctx = x;
      return const Scaffold(body: Text('Prima pagina'));
    })));
    Future<void> nuova() async {
      await t.runAsync(() async {
        unawaited(schedaDaMezzo(ctx, c!, leggiMezzi(c.campi).first, auto));
        await Future<void>.delayed(const Duration(milliseconds: 400));
      });
      await attendi();
      expect(find.text('Salva la scheda'), findsOneWidget);
    }

    Future<void> indietro() async {
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    }

    // una prova: «Non salvare» e non resta niente, nemmeno nel cestino
    await nuova();
    await indietro();
    expect(find.text('Salva nella cartella'), findsOneWidget, reason: 'uscendo si chiede');
    await t.tap(find.text('Non salvare (era una prova)'));
    await t.pumpAndSettle();
    await attendi();
    expect(find.text('Prima pagina'), findsOneWidget);
    expect(quante(), 0);

    // uscendo si sceglie «Salva»
    await nuova();
    await indietro();
    await t.tap(find.text('Salva nella cartella'));
    await t.pumpAndSettle();
    await attendi();
    expect(find.text('Prima pagina'), findsOneWidget);
    expect(quante(), 1);

    // il tasto «Salva»: sparisce, e poi si esce senza domande
    await nuova();
    await t.tap(find.text('Salva la scheda'));
    await attendi();
    expect(find.text('Salva la scheda'), findsNothing);
    await indietro();
    await attendi();
    expect(find.text('Prima pagina'), findsOneWidget);
    expect(quante(), 2);

    // aperta vuota e richiusa senza scrivere: non chiede e non resta
    unawaited(Navigator.of(ctx).push(MaterialPageRoute<void>(
        builder: (_) => SchermataNota(Nota(scheda: true, testo: Scheda.daModello(auto).testo, cartella: c!.id)))));
    await t.pumpAndSettle();
    await indietro();
    await attendi();
    expect(find.text('Prima pagina'), findsOneWidget);
    expect(quante(), 2);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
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

  testWidgets('il cliente di tk-clienti ritrova la sua cartella e completa i contatti', (t) async {
    await t.runAsync(() async {
      final x = await archivio.salvaCartella(Cartella(nome: 'RETTIFICHE  Punzo', cliente: true, telefono: '333 1234567'));
      final a = await cartellaDelCliente(archivio, ClienteCoppia(nome: 'Rettifiche Punzo', email: 'info@esempio.it'));
      expect(a.id, x.id);
      expect(a.email, 'info@esempio.it');
      expect(a.telefono, '333 1234567');
      final b = await cartellaDelCliente(archivio, ClienteCoppia(nome: 'Altro nome', telefono: '+39 3331234567'));
      expect(b.id, x.id, reason: 'stesso telefono = stesso cliente');
      final c = await cartellaDelCliente(archivio, ClienteCoppia(nome: 'Cliente nuovo', telefono: '081 555'));
      expect(c.id == x.id, isFalse);
      expect(c.cliente, isTrue);
      expect(ClienteCoppia.daJson(ClienteCoppia.daCartella(c).json).nome, 'Cliente nuovo');
    });
  });

  testWidgets('un pagamento aggiunto cambia il resto e resta nel testo della nota', (t) async {
    t.view.physicalSize = const Size(390, 1400);
    t.view.devicePixelRatio = 1;
    final n = await t.runAsync(() => archivio.salvaNota(
        Nota(conto: true, testo: Conto(fattura: '1', importo: 50000).testo)));
    await t.pumpWidget(MaterialApp(theme: temaKit(), home: SchermataNota(n!)));
    await t.pump();
    expect(find.text('500,00 €'), findsWidgets);
    await t.tap(find.text('Aggiungi un pagamento'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Quanto ti ha dato'), '120,50');
    await t.tap(find.text('Salva'));
    await t.pumpAndSettle();
    expect(find.text('Pagamento salvato'), findsOneWidget, reason: 'dopo il pagamento propone di mandare il riepilogo');
    await t.tap(find.text('Annulla'));
    await t.pumpAndSettle();
    expect(find.text('379,50 €'), findsOneWidget);
    expect(find.text('Manda il riepilogo al cliente'), findsOneWidget);
    await t.runAsync(() async {
      await t.pumpWidget(const SizedBox());
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    final salvata = archivio.note.firstWhere((x) => x.id == n.id);
    expect(salvata.conto, isTrue);
    expect(Conto.daTesto(salvata.testo).resta, 37950);
  });

  testWidgets('un conto si divide in rate e le scadenze restano nella nota', (t) async {
    t.view.physicalSize = const Size(390, 1400);
    t.view.devicePixelRatio = 1;
    final n = await t.runAsync(() => archivio.salvaNota(
        Nota(conto: true, testo: Conto(fattura: '2', importo: 51496).testo)));
    await t.pumpWidget(MaterialApp(theme: temaKit(), home: SchermataNota(n!)));
    await t.pump();
    await t.tap(find.text('Dividi in rate'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Una rata in più'));
    await t.pumpAndSettle();
    expect(find.text('3 rate'), findsOneWidget);
    await t.tap(find.text('Dividi'));
    await t.pumpAndSettle();
    expect(find.text('171,65 €'), findsNWidgets(2));
    expect(find.text('171,66 €'), findsOneWidget);
    // si cambia l'importo di una rata: lo dice se non tornano con la fattura
    await t.tap(find.text('171,66 €'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Importo della rata'), '100');
    await t.tap(find.text('Salva'));
    await t.pumpAndSettle();
    expect(find.textContaining('mancano 71,66 €'), findsOneWidget);
    await t.runAsync(() async {
      await t.pumpWidget(const SizedBox());
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    final salvata = Conto.daTesto(archivio.note.firstWhere((x) => x.id == n.id).testo);
    expect(salvata.rate.map((r) => r.centesimi), [17165, 17165, 10000]);
  });
}
