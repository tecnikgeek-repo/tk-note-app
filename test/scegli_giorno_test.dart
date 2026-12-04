import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tknote/schermate/scegli_giorno.dart';

void main() {
  testWidgets('la data si scrive con i soli numeri e gli slash si mettono da soli', (t) async {
    DateTime? scelto;
    final oggi = DateTime(2026, 12, 4);
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () async =>
              scelto = await scegliGiorno(c, iniziale: oggi, primo: oggi, ultimo: DateTime(2046)),
          child: const Text('apri'),
        ),
      ),
    ));
    await t.tap(find.text('apri'));
    await t.pumpAndSettle();
    final campo = find.byType(TextField);
    expect(t.widget<TextField>(campo).controller!.text, '04/12/2026');

    // si cancella e si riscrive cifra per cifra, come col tastierino
    await t.tap(find.byTooltip('Cancella'));
    await t.pump();
    var testo = '';
    for (final c in '25122026'.split('')) {
      testo = '${t.widget<TextField>(campo).controller!.text}$c';
      await t.enterText(campo, testo);
      await t.pump();
    }
    expect(t.widget<TextField>(campo).controller!.text, '25/12/2026');

    // data impossibile
    await t.enterText(campo, '31/02/2027');
    await t.pump();
    expect(find.text('Questa data non esiste'), findsOneWidget);

    await t.enterText(campo, '01/03/2027');
    await t.pump();
    await t.tap(find.text('Avanti'));
    await t.pumpAndSettle();
    expect(scelto, DateTime(2027, 3, 1));
  });
}
