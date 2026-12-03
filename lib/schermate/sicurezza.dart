// PIN (e impronta/volto): blocco dell'app e delle note protette.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import '../app.dart';
import '../tema.dart';

final _auth = LocalAuthentication();

Future<bool> biometriaDisponibile() async {
  try {
    return await _auth.isDeviceSupported() && await _auth.canCheckBiometrics;
  } catch (_) {
    return false;
  }
}

Future<bool> _biometria(String motivo) async {
  try {
    return await _auth.authenticate(localizedReason: motivo, biometricOnly: true);
  } catch (_) {
    return false; // si usa il PIN
  }
}

final _cifre = [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(12)];

/// Sceglie un PIN nuovo. Se ce n'è già uno chiede prima quello vecchio.
Future<bool> impostaPin(BuildContext context) async {
  if (impostazioni.haPin && !await chiediPin(context, 'Scrivi il PIN attuale', biometria: false)) return false;
  if (!context.mounted) return false;
  final a = TextEditingController(), b = TextEditingController();
  String? errore;
  final pin = await showDialog<String>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, aggiorna) => AlertDialog(
        title: const Text('Scegli un PIN'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Almeno 4 cifre. Non si può recuperare: se lo dimentichi non apri più le note protette.',
              style: TextStyle(color: grigio500, fontSize: 13)),
          const SizedBox(height: 12),
          for (final (c, nome) in [(a, 'Nuovo PIN'), (b, 'Ripeti il PIN')])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                controller: c,
                autofocus: c == a,
                obscureText: true,
                keyboardType: TextInputType.number,
                inputFormatters: _cifre,
                decoration: InputDecoration(labelText: nome, errorText: c == b ? errore : null),
              ),
            ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Annulla')),
          FilledButton(
            onPressed: () {
              if (a.text.length < 4) {
                aggiorna(() => errore = 'Servono almeno 4 cifre');
              } else if (a.text != b.text) {
                aggiorna(() => errore = 'I due PIN sono diversi');
              } else {
                Navigator.pop(d, a.text);
              }
            },
            child: const Text('Salva'),
          ),
        ],
      ),
    ),
  );
  if (pin == null) return false;
  try {
    await impostazioni.salvaPin(pin);
    return true;
  } catch (e) {
    if (context.mounted) avviso(context, fraseErrore('Non sono riuscito a salvare il PIN.', e));
    return false;
  }
}

/// Chiede il PIN (o l'impronta). Vero se è giusto.
Future<bool> chiediPin(BuildContext context, String titolo, {bool biometria = true}) async {
  if (!impostazioni.haPin) return impostaPin(context);
  if (biometria && impostazioni.biometria && await biometriaDisponibile() && await _biometria(titolo)) return true;
  if (!context.mounted) return false;
  final c = TextEditingController();
  var sbagliato = false;
  return await showDialog<bool>(
        context: context,
        builder: (d) => StatefulBuilder(builder: (d, aggiorna) {
          void prova() {
            if (impostazioni.verificaPin(c.text)) {
              Navigator.pop(d, true);
            } else {
              c.clear();
              aggiorna(() => sbagliato = true);
            }
          }

          return AlertDialog(
            title: Text(titolo),
            content: TextField(
              controller: c,
              autofocus: true,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: _cifre,
              onSubmitted: (_) => prova(),
              decoration: InputDecoration(
                  labelText: 'PIN',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  errorText: sbagliato ? 'PIN errato' : null),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Annulla')),
              FilledButton(onPressed: prova, child: const Text('Apri')),
            ],
          );
        }),
      ) ??
      false;
}

/// Copre tutta l'app finché non si scrive il PIN: all'avvio e dopo due minuti fuori dall'app.
class Blocco extends StatefulWidget {
  const Blocco({super.key, required this.child});

  final Widget child;

  @override
  State<Blocco> createState() => _BloccoState();
}

class _BloccoState extends State<Blocco> with WidgetsBindingObserver {
  late bool _chiusa = impostazioni.bloccoApp;
  DateTime? _uscita;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) _uscita = DateTime.now();
    if (s == AppLifecycleState.resumed && _uscita != null) {
      final fuori = DateTime.now().difference(_uscita!);
      _uscita = null;
      if (impostazioni.bloccoApp && fuori.inSeconds >= 120) {
        FocusManager.instance.primaryFocus?.unfocus();
        setState(() => _chiusa = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        // sotto resta tutto com'era, ma non si vede e non si tocca
        Positioned.fill(
          child: Offstage(offstage: _chiusa, child: TickerMode(enabled: !_chiusa, child: widget.child)),
        ),
        if (_chiusa)
          Positioned.fill(
            child: HeroControllerScope.none(
              child: Navigator(
                onGenerateRoute: (_) => PageRouteBuilder<void>(
                    pageBuilder: (_, _, _) => _SchermataPin(aperta: () => setState(() => _chiusa = false))),
              ),
            ),
          ),
      ]);
}

class _SchermataPin extends StatefulWidget {
  const _SchermataPin({required this.aperta});

  final VoidCallback aperta;

  @override
  State<_SchermataPin> createState() => _SchermataPinState();
}

class _SchermataPinState extends State<_SchermataPin> {
  final _pin = TextEditingController();
  bool _errore = false, _bio = false;

  @override
  void initState() {
    super.initState();
    if (impostazioni.biometria) {
      biometriaDisponibile().then((si) {
        if (!mounted) return;
        setState(() => _bio = si);
        if (si) _prova();
      });
    }
  }

  Future<void> _prova() async {
    if (await _biometria('Sblocca tk-note') && mounted) widget.aperta();
  }

  void _sblocca() {
    if (impostazioni.verificaPin(_pin.text)) {
      widget.aperta();
    } else {
      setState(() {
        _errore = true;
        _pin.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: navy,
        body: Container(
          decoration: const BoxDecoration(
              gradient: LinearGradient(
                  colors: [navy, navy2, navy3], begin: Alignment.topCenter, end: Alignment.bottomCenter)),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
                child: Column(children: [
                  const LogoTk(lato: 96),
                  const SizedBox(height: 20),
                  const Text('tk-note', style: TextStyle(color: bianco, fontSize: 26, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  const Text('Inserisci il PIN per accedere',
                      style: TextStyle(color: grigio300, fontSize: 13.5, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 26),
                  CardTk(
                    padding: const EdgeInsets.all(20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      TextField(
                        controller: _pin,
                        autofocus: !impostazioni.biometria,
                        obscureText: true,
                        keyboardType: TextInputType.number,
                        inputFormatters: _cifre,
                        onChanged: (_) => setState(() => _errore = false),
                        onSubmitted: (_) => _sblocca(),
                        decoration: InputDecoration(
                            labelText: 'PIN',
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            errorText: _errore ? 'PIN errato' : null),
                      ),
                      const SizedBox(height: 16),
                      BottoneTk(
                          testo: 'Sblocca',
                          icona: Icons.lock_open_rounded,
                          onTap: _pin.text.length >= 4 ? _sblocca : null),
                      if (_bio) ...[
                        const SizedBox(height: 10),
                        BottoneTk(
                            testo: 'Usa impronta o volto',
                            icona: Icons.fingerprint_rounded,
                            chiaro: true,
                            onTap: _prova),
                      ],
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}
