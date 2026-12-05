// tk-note e tk-clienti in coppia su Android (TkCoppia.kt) e su iPhone (TkCoppia in AppDelegate.swift).
// tk-clienti manda il PDF del preventivo, il conto da incassare e i dati del cliente; da qui si apre
// tk-clienti per fare un preventivo al cliente della cartella. Se l'altra app non c'è si consiglia di installarla.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'archivio.dart';
import 'modelli.dart';

/// Il cliente come lo passano le due app (stessi nomi dei campi in tk-clienti).
class ClienteCoppia {
  ClienteCoppia({this.nome = '', this.telefono = '', this.email = '', this.indirizzo = ''});

  String nome, telefono, email, indirizzo;

  factory ClienteCoppia.daJson(String? t) {
    try {
      final m = jsonDecode(t ?? '') as Map<String, dynamic>;
      String s(String k) => '${m[k] ?? ''}'.trim();
      return ClienteCoppia(nome: s('nome'), telefono: s('telefono'), email: s('email'), indirizzo: s('indirizzo'));
    } catch (_) {
      return ClienteCoppia();
    }
  }

  factory ClienteCoppia.daCartella(Cartella c) =>
      ClienteCoppia(nome: c.nome.trim(), telefono: c.telefono, email: c.email, indirizzo: c.indirizzo);

  String get json => jsonEncode({'nome': nome, 'telefono': telefono, 'email': email, 'indirizzo': indirizzo});
}

String _normale(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// Le ultime 9 cifre del telefono: «+39 333 1234567» e «3331234567» sono lo stesso numero.
String _cifre(String s) {
  final d = s.replaceAll(RegExp(r'\D'), '');
  return d.length > 9 ? d.substring(d.length - 9) : d;
}

/// La cartella del cliente: quella con lo stesso nome (o lo stesso telefono), altrimenti una nuova.
/// I contatti che mancano si completano con quelli arrivati, quelli scritti qui non si toccano.
Future<Cartella> cartellaDelCliente(Archivio a, ClienteCoppia c) async {
  final nome = _normale(c.nome), tel = _cifre(c.telefono);
  final vive = a.tutteCartelle.where((x) => x.cestinata == 0 && !a.cartellaNascosta(x.id)).toList();
  Cartella? trovata;
  if (nome.isNotEmpty) {
    trovata = vive.where((x) => x.cliente && _normale(x.nome) == nome).firstOrNull ??
        vive.where((x) => _normale(x.nome) == nome).firstOrNull;
  }
  if (trovata == null && tel.length >= 6) {
    trovata = vive.where((x) => x.cliente && _cifre(x.telefono) == tel).firstOrNull;
  }
  if (trovata == null) {
    return a.salvaCartella(Cartella(
        nome: c.nome.isEmpty ? 'Cliente' : c.nome,
        cliente: true,
        telefono: c.telefono,
        email: c.email,
        indirizzo: c.indirizzo));
  }
  var cambiata = false;
  if (!trovata.cliente) {
    trovata.cliente = true;
    cambiata = true;
  }
  if (trovata.telefono.isEmpty && c.telefono.isNotEmpty) {
    trovata.telefono = c.telefono;
    cambiata = true;
  }
  if (trovata.email.isEmpty && c.email.isNotEmpty) {
    trovata.email = c.email;
    cambiata = true;
  }
  if (trovata.indirizzo.isEmpty && c.indirizzo.isNotEmpty) {
    trovata.indirizzo = c.indirizzo;
    cambiata = true;
  }
  return cambiata ? a.salvaCartella(trovata) : trovata;
}

class Coppia {
  static const _canale = MethodChannel('tk-note/coppia');
  static const tkClienti = 'it.pietrodefilippis.tkclienti';

  /// Le due app si trovano su Android e su iPhone.
  static bool get possibile =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static Future<bool> tkClientiInstallata() async {
    if (!possibile) return false;
    try {
      return await _canale.invokeMethod<bool>('installata', {'pacchetto': tkClienti}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// [arrivo] = dati mandati da tk-clienti (all'avvio o con l'app già aperta).
  static Future<void> ascolta(void Function(Map<String, dynamic> dati) arrivo) async {
    if (!possibile) return;
    _canale.setMethodCallHandler((c) async {
      if (c.method == 'arrivato' && c.arguments is Map) arrivo(Map<String, dynamic>.from(c.arguments as Map));
    });
    try {
      // tutti quelli arrivati prima che l'app fosse pronta, in ordine (le versioni vecchie ne davano uno solo)
      final x = await _canale.invokeMethod<Object?>('iniziale');
      for (final m in x is List ? x : [x]) {
        if (m is Map) arrivo(Map<String, dynamic>.from(m));
      }
    } catch (_) {}
  }

  static Future<bool> apriTkClienti(Map<String, String> dati) async {
    try {
      return await _canale.invokeMethod<bool>('apri', {'dati': dati}) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> store() async {
    try {
      await _canale.invokeMethod<void>('store', {'pacchetto': tkClienti});
    } catch (_) {}
  }
}
