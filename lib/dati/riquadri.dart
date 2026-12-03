// Riquadri con le note sulla schermata Home : parlano con TkRiquadro.kt e con ios/Riquadro.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../tema.dart';
import 'modelli.dart';

class Riquadri {
  static const _canale = MethodChannel('tk-note/riquadri');

  static bool get possibili => 
      defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

  /// [apri] = toccato un riquadro: apre la nota.
  static Future<void> ascolta(void Function(int id) apri) async {
    if (!possibili) return;
    _canale.setMethodCallHandler((c) async {
      if (c.method == 'apri') apri(c.arguments as int);
    });
    try {
      final id = await _canale.invokeMethod<int>('notaIniziale');
      if (id != null && id > 0) apri(id);
    } catch (_) {}
  }

  static Future<void> aggiorna(List<Nota> note) async {
    if (!possibili) return;
    final ordinate = [...note]..sort((a, b) => b.modificata.compareTo(a.modificata));
    try {
      await _canale.invokeMethod<void>(
          'aggiorna',
          jsonEncode([
            for (final n in ordinate.take(200))
              {
                'id': n.id,
                'titolo': n.nomeVisibile,
                // le note protette non mostrano mai il testo fuori dall'app
                'testo': _corto(n.protetta
                    ? 'Tocca per aprire'
                    : n.lista
                        ? n.righe.map((r) => '${r.fatta ? '✓' : '•'} ${r.testo}').join('\n')
                        : n.testo),
                'fondo': coloreNota(n.colore).fondo.toARGB32(),
                'striscia': coloreNota(n.colore).striscia.toARGB32(),
              }
          ]));
    } catch (_) {}
  }

  static String _corto(String t) => t.length > 1500 ? t.substring(0, 1500) : t;

  static Future<bool> metti(int id) async {
    try {
      return await _canale.invokeMethod<bool>('metti', id) ?? false;
    } catch (_) {
      return false;
    }
  }
}
