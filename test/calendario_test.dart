// Il calendario va avanti e indietro di un mese alla volta anche dopo aver cambiato scheda o
// fatto scorrere la pagina: l'elenco ricorda la sua posizione e il calendario non deve leggerla.
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tknote/app.dart';
import 'package:tknote/dati/impostazioni.dart';
import 'package:tknote/dati/modelli.dart';
import 'package:tknote/schermate/home.dart';
import 'package:tknote/tema.dart';

import 'dati_test.dart' show archivioDiProva;

void main() {
  setUpAll(() async {
    configTk = configNote;
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await initializeDateFormatting('it_IT');
    impostazioni = await Impostazioni.carica();
    archivio = await archivioDiProva();
    final o = DateTime.now();
    for (var i = 0; i < 12; i++) {
      await archivio.salvaNota(Nota(
          titolo: 'Nota $i', testo: 'Prova', promemoria: DateTime(o.year, o.month, o.day, 23, i).millisecondsSinceEpoch));
    }
  });

  final o = DateTime.now();
  String mese(int n) => DateFormat.yMMMM('it_IT').format(DateTime(o.year, o.month + n));

  Future<void> apri(WidgetTester t) async {
    t.view.physicalSize = const Size(400, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: temaKit(), home: const SchermataHome()));
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> scheda(WidgetTester t, String nome) async {
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(nome)));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> freccia(WidgetTester t, IconData i) async {
    await t.tap(find.byIcon(i));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> scorri(WidgetTester t, double dy) async {
    await t.drag(find.byType(ListView).first, Offset(0, dy));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }

  testWidgets('cambiando scheda il calendario riparte da oggi e la freccia va al mese dopo', (t) async {
    await apri(t);
    await scheda(t, 'Calendario');
    await freccia(t, Icons.chevron_right_rounded);
    expect(find.text(mese(1)), findsOneWidget);
    await scorri(t, -47);
    await scheda(t, 'Note');
    await scheda(t, 'Calendario');
    expect(find.text(mese(0)), findsOneWidget);
    await freccia(t, Icons.chevron_right_rounded);
    expect(find.text(mese(1)), findsOneWidget);
    await freccia(t, Icons.chevron_right_rounded);
    expect(find.text(mese(2)), findsOneWidget);
    await freccia(t, Icons.chevron_left_rounded);
    expect(find.text(mese(1)), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('scorrendo in fondo e tornando su il calendario resta sul mese che si guardava', (t) async {
    await apri(t);
    await scheda(t, 'Calendario');
    await freccia(t, Icons.chevron_right_rounded);
    await freccia(t, Icons.chevron_right_rounded);
    await scorri(t, -900);
    await scorri(t, 2000);
    expect(find.text(mese(2)), findsOneWidget);
    await freccia(t, Icons.chevron_right_rounded);
    expect(find.text(mese(3)), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });
}
