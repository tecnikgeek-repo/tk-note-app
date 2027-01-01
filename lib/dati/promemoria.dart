// Promemoria: una notifica del telefono per ogni nota che ne ha uno. Si riprogrammano tutti a ogni modifica.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'conto.dart';
import 'modelli.dart';

/// Prossima volta dopo [da] (null = una volta sola e già passata). I mesi corti usano l'ultimo giorno.
DateTime? prossima(DateTime inizio, Ripeti r, DateTime da) {
  if (inizio.isAfter(da)) return inizio;
  DateTime mese(int n) {
    final ultimo = DateTime(inizio.year, inizio.month + n + 1, 0).day;
    return DateTime(
        inizio.year, inizio.month + n, inizio.day > ultimo ? ultimo : inizio.day, inizio.hour, inizio.minute);
  }

  DateTime giorno(int n) => DateTime(inizio.year, inizio.month, inizio.day + n, inizio.hour, inizio.minute);
  final giorni = da.difference(inizio).inDays;
  final mesi = (da.year - inizio.year) * 12 + da.month - inizio.month;
  final anni = da.year - inizio.year;
  final prove = switch (r) {
    Ripeti.mai => const <DateTime>[],
    Ripeti.giorno => [for (var i = giorni; i <= giorni + 2; i++) giorno(i)],
    Ripeti.settimana => [for (var i = giorni ~/ 7; i <= giorni ~/ 7 + 2; i++) giorno(i * 7)],
    Ripeti.mese => [for (var i = mesi; i <= mesi + 1; i++) mese(i)],
    Ripeti.anno => [for (var i = anni; i <= anni + 1; i++) mese(i * 12)],
    Ripeti.dueAnni => [for (var i = anni ~/ 2; i <= anni ~/ 2 + 1; i++) mese(i * 24)],
  };
  for (final d in prove) {
    if (d.isAfter(da)) return d;
  }
  return null;
}

/// Vero se il promemoria cade nel giorno [g] (per il calendario).
bool cadeIl(Nota n, DateTime g) {
  if (n.promemoria == 0) return false;
  final inizio = DateTime.fromMillisecondsSinceEpoch(n.promemoria);
  final mezzanotte = DateTime(g.year, g.month, g.day);
  final x = prossima(inizio, n.ripeti, mezzanotte.subtract(const Duration(milliseconds: 1)));
  return x != null && x.year == g.year && x.month == g.month && x.day == g.day;
}

/// Le rate ancora da incassare di un conto (nessuna per le altre note e per i conti segnati come fatti).
List<Rata> rateAperte(Nota n) => n.conto && !n.fatta ? Conto.daTesto(n.testo).aperte : const [];

/// Vero se nel giorno [g] scade una rata ancora da incassare.
bool scadeIl(Nota n, DateTime g) =>
    rateAperte(n).any((r) => r.giorno.year == g.year && r.giorno.month == g.month && r.giorno.day == g.day);

/// Le rate avvisano alle 9: qualche giorno prima e il giorno stesso.
const oraScadenza = 9, giorniPrimaScadenza = 3;

/// Gli avvisi delle rate dopo [da]: quando e cosa dire.
List<(DateTime, String)> avvisiRate(Nota n, DateTime da) => [
      for (final r in rateAperte(n))
        for (final prima in const [giorniPrimaScadenza, 0])
          if (DateTime(r.giorno.year, r.giorno.month, r.giorno.day - prima, oraScadenza) case final q when q.isAfter(da))
            (
              q,
              n.protetta
                  ? 'Scadenza di un pagamento'
                  : '${prima == 0 ? 'Scade oggi' : 'Scade fra $prima giorni, il ${giornoScritto(r.giorno)}'}: '
                      '${euro(r.centesimi)} da incassare'
            )
    ];

/// Le prossime notifiche da programmare, in ordine (iPhone ne tiene al massimo 64).
/// Il testo c'è solo per le rate: null = quello della nota.
List<(Nota, DateTime, String?)> programmaNotifiche(List<Nota> note, DateTime ora, {int massimo = 60}) {
  final out = <(Nota, DateTime, String?)>[];
  for (final n in note) {
    for (final (q, testo) in avvisiRate(n, ora)) {
      out.add((n, q, testo));
    }
    if (n.promemoria == 0 || n.fatta) continue;
    // chi si ripete prende le prossime 12 volte, così suona anche se l'app non viene aperta per un po'
    var da = ora;
    for (var i = 0; i < (n.ripeti == Ripeti.mai ? 1 : 12); i++) {
      final d = prossima(DateTime.fromMillisecondsSinceEpoch(n.promemoria), n.ripeti, da);
      if (d == null) break;
      out.add((n, d, null));
      da = d;
    }
  }
  out.sort((a, b) => a.$2.compareTo(b.$2));
  return out.take(massimo).toList();
}

class Promemoria {
  Promemoria(this.apri);

  /// Toccata la notifica: apre la nota.
  final void Function(int id) apri;
  final _p = FlutterLocalNotificationsPlugin();
  Timer? _attesa;
  Future<void> _fila = Future.value();
  bool _pronto = false;

  Future<void> avvia() async {
    try {
      await _p.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notifica'),
          iOS: DarwinInitializationSettings(
              requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
        ),
        onDidReceiveNotificationResponse: (r) {
          final id = int.tryParse(r.payload ?? '');
          if (id != null) apri(id);
        },
      );
      _pronto = true;
      final avvio = await _p.getNotificationAppLaunchDetails();
      if (avvio?.didNotificationLaunchApp ?? false) {
        final id = int.tryParse(avvio!.notificationResponse?.payload ?? '');
        if (id != null) apri(id);
      }
    } catch (e) {
      debugPrint('Promemoria non disponibili: $e');
    }
  }

  /// Chiede il permesso delle notifiche. Falso se l'utente ha detto no.
  Future<bool> permesso() async {
    try {
      final a = _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (a != null) return await a.requestNotificationsPermission() ?? false;
      final i = _p.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      return await i?.requestPermissions(alert: true, sound: true) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Riprogramma fra poco: più modifiche vicine contano come una.
  void pianifica(List<Nota> Function() note) {
    _attesa?.cancel();
    _attesa = Timer(const Duration(milliseconds: 700), () => _fila = _fila.then((_) => _programma(note())));
  }

  Future<void> _programma(List<Nota> note) async {
    if (!_pronto) return;
    try {
      await _p.cancelAllPendingNotifications();
      var k = 1;
      for (final (n, d, rata) in programmaNotifiche(note, DateTime.now())) {
        final testo = n.comeTesto.trim();
        await _p.zonedSchedule(
          id: k++,
          scheduledDate: tz.TZDateTime.from(d, tz.UTC),
          title: n.nomeVisibile,
          body: rata ?? (n.protetta || testo.isEmpty ? 'Promemoria' : testo),
          payload: '${n.id}',
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails('promemoria', 'Promemoria',
                channelDescription: 'Promemoria delle note', importance: Importance.high, priority: Priority.high),
            iOS: DarwinNotificationDetails(),
          ),
        );
      }
    } catch (e) {
      debugPrint('Promemoria non programmati: $e');
    }
  }
}
