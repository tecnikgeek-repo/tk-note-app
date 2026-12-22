// tk-note per Android e iPhone — TecnikGeek (pietrodefilippis.it)
// Note colorate, liste, promemoria e cartelle dei clienti con sottocartelle e documenti.
// Copyright (C) 2026 Pietro De Filippis (TecnikGeek) — AGPL-3.0-or-later, vedi COPYING
import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import 'app.dart';
import 'dati/archivio.dart';
import 'dati/coppia.dart';
import 'dati/database.dart';
import 'dati/drive.dart';
import 'dati/impostazioni.dart';
import 'dati/scheda.dart' show ivaRigheNuove;
import 'dati/promemoria.dart';
import 'dati/riquadri.dart';
import 'schermate/comuni.dart';
import 'schermate/coppia.dart';
import 'schermate/home.dart';
import 'schermate/sicurezza.dart';
import 'tema.dart';
import 'tk_licenza.dart';
import 'tk_pro.dart';

/// Errore non gestito dell'ultima volta.
String? crashPrecedente;
File? _fileCrash;

void _salvaCrash(Object errore, StackTrace? traccia) {
  try {
    _fileCrash?.writeAsStringSync('tk-note\n\n$errore\n\n${traccia ?? ''}');
  } catch (_) {}
}

final _navigatore = GlobalKey<NavigatorState>();

/// Nota toccata da una notifica o da un riquadro: si apre appena la schermata principale è pronta.
int? _daAprire;
bool _pronta = false;

void _chiediNota(int id) {
  _daAprire = id;
  if (_pronta) _apriNotaInAttesa();
}

// arrivati da tk-clienti: in fila, uno dopo l'altro, appena c'è la home (prima ne restava solo l'ultimo)
final _daTkClienti = <Map<String, dynamic>>[];
var _inLavoro = false;

void _chiediDaTkClienti(Map<String, dynamic> m) {
  _daTkClienti.add(m);
  if (_pronta) _arrivoInAttesa();
}

Future<void> _arrivoInAttesa() async {
  if (_inLavoro) return;
  _inLavoro = true;
  try {
    while (_daTkClienti.isNotEmpty) {
      final c = _navigatore.currentContext;
      if (c == null) return;
      await arrivoDaTkClienti(c, _daTkClienti.removeAt(0));
    }
  } finally {
    _inLavoro = false;
  }
}

void _apriNotaInAttesa() {
  final n = _daAprire == null ? null : archivio.nota(_daAprire!);
  _daAprire = null;
  final c = _navigatore.currentContext;
  if (n != null && c != null && archivio.visibile(n)) apriNota(c, n);
}

Future<void> _inizializza() async {
  final supporto = await getApplicationSupportDirectory();
  try {
    _fileCrash = File('${supporto.path}/last_crash.txt');
    if (_fileCrash!.existsSync()) {
      final t = _fileCrash!.readAsStringSync();
      if (t.trim().isNotEmpty) crashPrecedente = t;
      _fileCrash!.deleteSync();
    }
  } catch (_) {}
  await initializeDateFormatting('it_IT');
  impostazioni = await Impostazioni.carica();
  ivaRigheNuove = impostazioni.ivaRighe;
  archivio = Archivio(await apriDatabase(percorso: Platform.isIOS ? '${supporto.path}/$nomeDatabase' : null), Directory('${supporto.path}/documenti'));
  if (Platform.isIOS) {
    archivio.cartellaAperti = Directory('${(await getApplicationDocumentsDirectory()).path}/Documenti aperti');
  }
  await archivio.ricarica();
  promemoria = Promemoria(_chiediNota);
  await promemoria!.avvia();
  await Riquadri.ascolta(_chiediNota);
  await Coppia.ascolta(_chiediDaTkClienti);
  void aggiorna() {
    promemoria!.pianifica(() => archivio.note);
    Riquadri.aggiorna(archivio.note);
    regista.fraPoco();
  }

  if (impostazioni.drive) regista.cambia(sincronizzaDrive);

  archivio.onModifica = aggiorna;
  aggiorna();
  // al rientro: documenti cambiati da altre app, novità degli altri telefoni
  Future<void> rientro() async {
    try {
      await archivio.controllaDocumenti();
    } catch (e) {
      debugPrint('Controllo documenti: $e');
    }
    await regista.subito();
    // a telefono appena acceso Google a volte non dà ancora l'accesso: si riprova dopo pochi secondi
    if (regista.attiva && regista.esito != 'Tutto OK') {
      await Future<void>.delayed(const Duration(seconds: 5));
      await regista.subito();
    }
  }

  // mentre l'app è aperta guarda le novità degli altri telefoni ogni 30 secondi; in uscita invia subito le modifiche
  Timer? giro;
  void avviaGiro() {
    giro?.cancel();
    giro = Timer.periodic(const Duration(seconds: 30), (_) => regista.subito());
  }

  AppLifecycleListener(
    onResume: () {
      rientro();
      avviaGiro();
    },
    onHide: () {
      giro?.cancel();
      regista.inUscita();
    },
  );
  avviaGiro();
  rientro().ignore();
}

/// Benvenuto, statistiche (solo col consenso) e invito al caffè: tutte le funzioni sono per tutti.
Future<void> _avviaLicenza() async {
  try {
    final info = await PackageInfo.fromPlatform();
    final lic = Licenza(slug: 'tk-note', versione: info.version);
    await lic.carica();
    proTk = ProTk(lic);
    lic.avvia(); // segnale del giorno in sottofondo, SOLO se l'utente ha detto sì alle statistiche
  } catch (_) {
    proTk = null; // senza memoria niente benvenuto né statistiche: l'app funziona lo stesso
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  pdfrxFlutterInitialize();
  configTk = configNote;
  registraLicenzaAgpl();
  await _avviaLicenza();
  FlutterError.onError = (d) {
    FlutterError.presentError(d);
    _salvaCrash(d.exception, d.stack);
  };
  PlatformDispatcher.instance.onError = (e, s) {
    _salvaCrash(e, s);
    return false;
  };
  runApp(AppNote(avvio: _inizializza()));
}

class AppNote extends StatelessWidget {
  const AppNote({super.key, required this.avvio});

  final Future<void> avvio;

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
        future: avvio,
        builder: (_, s) => MaterialApp(
          navigatorKey: _navigatore,
          builder: (_, figlio) {
            final app = GestureDetector(
              behavior: HitTestBehavior.translucent,
              // iPhone: la tastiera non ha un tasto per chiuderla, si chiude toccando fuori dal campo
              onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
              child: ColonnaTablet(child: figlio),
            );
            // il blocco sta SOPRA tutte le schermate: nemmeno una notifica lo scavalca
            final pronto = s.connectionState == ConnectionState.done && !s.hasError;
            return KeyedSubtree(
                key: const ValueKey('app'), child: pronto ? Blocco(child: app) : Stack(children: [Positioned.fill(child: app)]));
          },
          title: 'tk-note',
          debugShowCheckedModeBanner: false,
          theme: temaKit(),
          locale: const Locale('it'),
          supportedLocales: const [Locale('it')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: ConAvvio(
            child: Builder(builder: (_) {
              if (s.hasError) {
                debugPrint('Avvio non riuscito: ${s.error}');
                return const _ErroreAvvio();
              }
              if (s.connectionState != ConnectionState.done) return const SchermataAvvio();
              return SchermataHome(
                crash: crashPrecedente,
                onPronta: () {
                  _pronta = true;
                  _apriNotaInAttesa();
                  _arrivoInAttesa();
                },
              );
            }),
          ),
        ),
      );
}

class _ErroreAvvio extends StatelessWidget {
  const _ErroreAvvio();

  @override
  Widget build(BuildContext context) => const Scaffold(
        backgroundColor: navy,
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.error_outline_rounded, color: rosso, size: 56),
              SizedBox(height: 14),
              Text('Non riesco ad aprire le note',
                  style: TextStyle(color: bianco, fontSize: 20, fontWeight: FontWeight.w800)),
              SizedBox(height: 8),
              Text(
                  'I dati non sono stati toccati. Chiudi e riapri l\'app: se non si apre ancora, scrivi a TecnikGeek.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: grigio400, fontSize: 13)),
            ]),
          ),
        ),
      );
}
