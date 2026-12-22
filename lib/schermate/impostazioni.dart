// Impostazioni: PIN e impronta, copia di sicurezza, archivio e cestino.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app.dart';
import '../dati/archivio.dart';
import '../dati/coppia.dart';
import '../dati/coppia_nuvola.dart';
import '../dati/drive.dart';
import 'cartella_drive.dart';
import '../dati/formati.dart';
import '../dati/modelli.dart';
import '../tema.dart';
import 'attivita.dart';
import 'comuni.dart';
import 'coppia.dart';
import 'sicurezza.dart';
import '../dati/scheda.dart';
import 'scheda.dart';

class SchermataImpostazioni extends StatefulWidget {
  const SchermataImpostazioni({super.key});

  @override
  State<SchermataImpostazioni> createState() => _SchermataImpostazioniState();
}

class _SchermataImpostazioniState extends State<SchermataImpostazioni> {
  bool _bio = false, _occupata = false;

  @override
  void initState() {
    super.initState();
    biometriaDisponibile().then((v) {
      if (mounted) setState(() => _bio = v);
    });
  }

  void _ridisegna() {
    if (mounted) setState(() {});
  }

  Future<void> _togliPin() async {
    if ([...archivio.note, ...archivio.archiviate].any((n) => n.protetta) ||
        archivio.cestino.any((o) => o is Nota && o.protetta)) {
      avviso(context, 'Prima togli la protezione alle note protette.');
      return;
    }
    if (!await chiediPin(context, 'Togli il PIN', biometria: false)) return;
    await impostazioni.rimuoviPin();
    _ridisegna();
  }

  Future<void> _copia() async {
    if (impostazioni.haPin && !await chiediPin(context, 'Copia di sicurezza')) return;
    setState(() => _occupata = true);
    File? f;
    try {
      final d = DateTime.now();
      String due(int n) => n.toString().padLeft(2, '0');
      f = File('${(await getTemporaryDirectory()).path}/tk-note-${d.year}-${due(d.month)}-${due(d.day)}.zip');
      await archivio.creaCopia(f);
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'application/zip')]));
    } catch (e) {
      if (mounted) avviso(context, fraseErrore('Copia non riuscita.', e));
    } finally {
      if (mounted) setState(() => _occupata = false);
    }
  }

  Future<void> _ripristina() async {
    if (impostazioni.haPin && !await chiediPin(context, 'Rimetti una copia')) return;
    File? temp;
    try {
      final f = await FilePicker.pickFile();
      if (f == null || !mounted) return;
      final si = await conferma(context, 'Rimettere questa copia?',
          'Tutte le note, le cartelle e i documenti di questo telefono vengono sostituiti da quelli di «${f.name}». Non si può annullare.',
          si: 'Sostituisci');
      if (!si || !mounted) return;
      setState(() => _occupata = true);
      temp = File('${(await getTemporaryDirectory()).path}/ripristino.zip');
      await f.readAsByteStream().cast<List<int>>().pipe(temp.openWrite());
      await archivio.ripristinaCopia(temp);
      if (mounted) avviso(context, 'Copia rimessa');
    } catch (e) {
      if (mounted) avviso(context, fraseErrore('Non sono riuscito a rimettere la copia.', e));
    } finally {
      try {
        if (temp != null && temp.existsSync()) temp.deleteSync();
      } catch (_) {}
      if (mounted) setState(() => _occupata = false);
    }
  }

  /// Finestra «Fatto» / «Non riuscito», come in tk-clienti.
  Future<void> _finestra(bool ok, String testo) => showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          icon: Icon(ok ? Icons.check_circle_rounded : Icons.error_rounded, color: ok ? verde : rosso, size: 40),
          title: Text(ok ? 'Fatto' : 'Non riuscito'),
          content: Text(testo),
          actions: [FilledButton(onPressed: () => Navigator.pop(d), child: const Text('OK'))],
        ),
      );

  Future<void> _collegaDrive() async {
    if (impostazioni.haPin && !await chiediPin(context, 'Collega Google Drive')) return;
    if (!mounted) return;
    final si = await conferma(
        context,
        'Collegare Google Drive?',
        'Note, liste, cartelle e documenti vengono salvati in una cartella del tuo Google Drive che crei o scegli '
            'subito dopo, e restano uguali su tutti i telefoni e i computer collegati allo stesso account. tk-note non '
            'vede gli altri tuoi file.\n\nAnche il testo delle note protette viene salvato lì. Il PIN resta su questo telefono: se colleghi '
            'altri telefoni, imposta un PIN anche su quelli.',
        si: 'Collega');
    if (!si || !mounted) return;
    setState(() => _occupata = true);
    try {
      if (!await AccessoGoogle.collega()) return;
      final email = impostazioni.driveAccount;
      if (!mounted) return;
      final scelta = await chiediCartellaAlCollegamento(context, app: 'tk-note');
      await impostazioni.impostaDrive(true);
      regista.cambia(sincronizzaDrive);
      await sincronizzaNellaCartella('tk-note', scelta,
          svuota: (d) async => sincronizzatoreDrive(await getTemporaryDirectory(), d).svuota());
      if (mounted) {
        final ok = regista.esito == 'Tutto OK';
        await _finestra(
            ok,
            ok
                ? 'Google Drive collegato: i dati sono al sicuro nella cartella «${nomeCartellaDrive()}» e arrivano '
                    'anche sugli altri dispositivi con $email.'
                : regista.esito);
      }
    } catch (e) {
      if (mounted) await _finestra(false, fraseErrore('Non sono riuscito a collegare Google Drive.', e));
    } finally {
      if (mounted) setState(() => _occupata = false);
    }
  }

  Future<void> _scollegaDrive({required bool cancella}) async {
    final ok = await conferma(
        context,
        cancella ? 'Cancellare i dati su Google Drive?' : 'Scollegare Google Drive?',
        cancella
            ? 'Quello che c\'è su questo telefono resta. Gli altri dispositivi collegati li caricheranno di nuovo: scollega prima quelli.'
            : 'I dati restano su questo telefono e su Google Drive, ma non si sincronizzano più.',
        si: cancella ? 'Cancella' : 'Scollega');
    if (!ok || !mounted) return;
    if (regista.inCorso) {
      avviso(context, 'Sto sincronizzando: riprova fra poco.');
      return;
    }
    setState(() => _occupata = true);
    try {
      regista.cambia(null);
      if (cancella) await sincronizzatoreDrive(await getTemporaryDirectory()).svuota();
      final coppia = await coppiaNuvola();
      await (cancella ? coppia.svuota() : coppia.togliPresenza());
      await AccessoGoogle.scollega();
      await impostazioni.impostaDrive(false);
      await impostazioni.impostaDriveCartella('', '');
      await impostazioni.impostaUltimaSync(0);
      if (mounted) avviso(context, 'Google Drive scollegato');
    } catch (e) {
      regista.cambia(sincronizzaDrive);
      if (mounted) await _finestra(false, fraseErrore('Non sono riuscito a scollegare Google Drive.', e));
    } finally {
      if (mounted) setState(() => _occupata = false);
    }
  }

  /// Google Drive: la stessa card di tk-clienti e dei due programmi per computer.
  Widget _cardDrive() => ListenableBuilder(
        listenable: regista,
        builder: (_, _) {
          final occupato = _occupata || regista.inCorso;
          if (!impostazioni.drive) {
            return _card('Google Drive', Icons.cloud_rounded,
                'Le tue note uguali su tutti i telefoni e i computer, e al sicuro se cambi telefono. Si sincronizzano da sole.', [
              BottoneTk(testo: 'Collega Google Drive', icona: Icons.cloud_rounded, onTap: occupato ? null : _collegaDrive),
            ]);
          }
          final altri = impostazioni.altriTelefoni;
          return _card('Google Drive', Icons.cloud_done_rounded, 'Note, liste, cartelle e documenti si sincronizzano da soli.', [
            if (impostazioni.driveAccount.isNotEmpty) InfoRiga('Account', impostazioni.driveAccount),
            InfoRiga('Cartella', nomeCartellaDrive()),
            InfoRiga('Stato', regista.inCorso ? 'Sto sincronizzando…' : (regista.esito.isEmpty ? '—' : regista.esito)),
            InfoRiga('Ultima volta', impostazioni.ultimaSync > 0 ? dataOraCoppia(impostazioni.ultimaSync) : '—'),
            InfoRiga(
                'Altri dispositivi',
                altri < 0
                    ? '—'
                    : altri == 0
                        ? 'nessuno: collega gli altri con la stessa email'
                        : '$altri${impostazioni.ultimoAltri > 0 ? ', ultimo invio ${dataOraCoppia(impostazioni.ultimoAltri)}' : ''}'),
            const SizedBox(height: 8),
            if (regista.esito.startsWith('Ricollega')) ...[
              BottoneTk(testo: 'Ricollega Google Drive', icona: Icons.login_rounded, onTap: occupato ? null : _collegaDrive),
              const SizedBox(height: 8),
            ],
            BottoneTk(testo: 'Sincronizza adesso', icona: Icons.sync_rounded, onTap: occupato ? null : () => regista.subito()),
            const SizedBox(height: 8),
            BottoneTk(
                testo: 'Scegli la cartella',
                icona: Icons.folder_open_rounded,
                chiaro: true,
                onTap: occupato
                    ? null
                    : () async {
                        await scegliCartellaDrive(context,
                            app: 'tk-note',
                            svuota: (d) async => sincronizzatoreDrive(await getTemporaryDirectory(), d).svuota());
                        if (mounted) setState(() {});
                      }),
            const SizedBox(height: 8),
            BottoneTk(
                testo: 'Scollega Google Drive',
                icona: Icons.link_off_rounded,
                chiaro: true,
                onTap: occupato ? null : () => _scollegaDrive(cancella: false)),
            Center(
              child: TextButton(
                onPressed: occupato ? null : () => _scollegaDrive(cancella: true),
                child: const Text('Scollega e cancella i dati su Google Drive', style: TextStyle(color: rosso)),
              ),
            ),
          ]);
        },
      );

  /// Card con titolo e icona, testo grigio e contenuto (come in tk-clienti).
  Widget _card(String titolo, IconData icona, String? testo, List<Widget> figli) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: CardTk(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TitoloCard(titolo, icona: icona),
            if (testo != null) ...[
              Text(testo, style: const TextStyle(color: grigio500, fontSize: 12.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
            ],
            ...figli,
          ]),
        ),
      );

  Widget _voce(IconData i, String titolo, String? sotto, VoidCallback onTap) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: accento.withValues(alpha: .13), borderRadius: BorderRadius.circular(10)),
          child: Icon(i, color: accentoScuro, size: 19),
        ),
        title: Text(titolo, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: sotto == null ? null : Text(sotto, style: const TextStyle(color: grigio500, fontSize: 12.5)),
        trailing: const Icon(Icons.chevron_right_rounded, color: grigio300),
        onTap: _occupata ? null : onTap,
      );

  Widget _interruttore(String titolo, bool v, Future<void> Function(bool) f) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        activeTrackColor: accento,
        value: v,
        title: Text(titolo, style: const TextStyle(fontWeight: FontWeight.w700)),
        onChanged: (x) async {
          await f(x);
          _ridisegna();
        },
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [
          TestataSemplice(titolo: 'Impostazioni', indietro: () => Navigator.maybePop(context)),
          if (_occupata) const LinearProgressIndicator(),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(14, 16, 14, 24 + MediaQuery.of(context).padding.bottom),
              children: [
                _cardDrive(),
                if (Coppia.possibile) const CardInCoppia(),
                _card('Le tue note', Icons.sticky_note_2_rounded, null, [
                  _voce(Icons.archive_rounded, 'Archivio', 'Note messe da parte',
                      () => vai(context, const SchermataArchivio())),
                  _voce(Icons.delete_rounded, 'Cestino', 'Recupera quello che hai eliminato',
                      () => vai(context, const SchermataCestino())),
                ]),
                _card('Schede lavori', Icons.handyman_rounded,
                    'Le schede dei lavori con i campi del tuo settore, da stampare o mandare in PDF.', [
                  _voce(Icons.storefront_rounded, 'La tua attività',
                      impostazioni.intestazione['ragioneSociale']!.isEmpty
                          ? 'L\'intestazione da stampare sulle schede'
                          : impostazioni.intestazione['ragioneSociale'], () async {
                    await vai(context, const SchermataAttivita());
                    _ridisegna();
                  }),
                  _voce(iconaSettore(modelloScelto?.icona ?? 'lavoro'), 'Settore: ${modelloScelto?.settore ?? 'da scegliere'}',
                      'I campi già pronti per le schede nuove', () async {
                    await scegliSettore(context);
                    _ridisegna();
                  }),
                  _voce(Icons.tune_rounded, 'Campi del settore',
                      modelloScelto == null ? null : [modelloScelto!.nomeScheda, ...modelloScelto!.campi].join(' · '), () async {
                    final m = modelloScelto ?? await scegliSettore(context);
                    if (m == null || !context.mounted) return;
                    await vai(context, SchermataModello(m));
                    _ridisegna();
                  }),
                  _voce(Icons.percent_rounded, 'IVA sulle righe nuove: ${numeroScritto(impostazioni.ivaRighe)}%',
                      'Si può cambiare in ogni riga, come lo sconto', () async {
                    final v = await scegli<double>(context, 'IVA sulle righe nuove', [
                      for (final x in const [22.0, 10.0, 5.0, 4.0, 0.0])
                        (x, Icons.percent_rounded, x == 0 ? 'Senza IVA' : '${numeroScritto(x)}%'),
                    ], attuale: impostazioni.ivaRighe);
                    if (v == null) return;
                    await impostazioni.impostaIvaRighe(v);
                    ivaRigheNuove = v;
                    _ridisegna();
                  }),
                  _voce(Icons.star_rounded, 'Schede preferite',
                      archivio.preferite.isEmpty
                          ? 'I tuoi campi, salvati con il nome che vuoi'
                          : archivio.preferite.map((m) => m.nomeScheda).join(' · '), () async {
                    await vai(context, const SchermataPreferite());
                    _ridisegna();
                  }),
                  if (modelloScelto != null && Modello.leggi(impostazioni.modelliPersonali).any((x) => x.id == modelloScelto!.id))
                    _voce(Icons.restart_alt_rounded,
                        modelliPronti.any((p) => p.id == modelloScelto!.id) ? 'Rimetti i campi di serie' : 'Elimina questo settore',
                        null, () async {
                      final pronto = modelliPronti.any((p) => p.id == modelloScelto!.id);
                      if (!await conferma(context, pronto ? 'Rimettere i campi di serie?' : 'Eliminare questo settore?',
                          'Le schede già fatte restano come sono.', si: pronto ? 'Rimetti' : 'Elimina')) {
                        return;
                      }
                      final id = modelloScelto!.id;
                      await togliModello(id);
                      if (!pronto) await impostazioni.impostaSettore('generico');
                      _ridisegna();
                    }),
                ]),
                _card('Sicurezza', Icons.lock_rounded, 'Un PIN protegge le note che scegli tu.', [
                  _voce(Icons.pin_rounded, impostazioni.haPin ? 'Cambia PIN' : 'Imposta un PIN',
                      impostazioni.haPin ? null : 'Serve per proteggere le note', () async {
                    if (await impostaPin(context) && context.mounted) avviso(context, 'PIN salvato');
                    _ridisegna();
                  }),
                  if (impostazioni.haPin) ...[
                    _interruttore('Chiedi il PIN per aprire l\'app', impostazioni.bloccoApp, (v) async {
                      if (!v && !await chiediPin(context, 'Scrivi il PIN')) return;
                      await impostazioni.impostaBloccoApp(v);
                    }),
                    if (_bio)
                      _interruttore('Usa impronta o volto', impostazioni.biometria, (v) async {
                        if (v && !await chiediPin(context, 'Scrivi il PIN', biometria: false)) return;
                        await impostazioni.impostaBiometria(v);
                      }),
                    _voce(Icons.no_encryption_rounded, 'Togli il PIN', null, _togliPin),
                  ],
                ]),
                _card('Copia di sicurezza', Icons.backup_rounded, null, [
                  _voce(Icons.backup_rounded, 'Crea una copia',
                      'Un file con tutto: note, cartelle e documenti. Chi ha il file può leggerlo, anche le note protette.', _copia),
                  _voce(Icons.restore_rounded, 'Rimetti una copia', 'Sostituisce quello che c\'è ora nell\'app', _ripristina),
                ]),
              ],
            ),
          ),
        ]),
      );
}

class SchermataArchivio extends StatelessWidget {
  const SchermataArchivio({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: archivio,
        builder: (context, _) {
          final note = archivio.archiviate;
          return Scaffold(
            body: Column(children: [
              TestataSemplice(titolo: 'Archivio', indietro: () => Navigator.maybePop(context)),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(14, 14, 14, 24 + MediaQuery.of(context).padding.bottom),
                  children: note.isEmpty
                      ? const [StatoVuoto(Icons.archive_rounded, 'Archivio vuoto', 'Qui trovi le note che archivi')]
                      : elencoNote(note),
                ),
              ),
            ]),
          );
        },
      );
}

class SchermataCestino extends StatelessWidget {
  const SchermataCestino({super.key});

  Future<void> _tocca(BuildContext context, Object o, String nome) async {
    final s = await scegli<String>(context, nome, const [
      ('ripristina', Icons.restore_from_trash_rounded, 'Ripristina'),
      ('elimina', Icons.delete_forever_rounded, 'Elimina per sempre'),
    ]);
    if (s == null || !context.mounted) return;
    if (s == 'ripristina') {
      final ok = await archivio.ripristina(o);
      if (context.mounted) {
        avviso(context, ok ? 'Ripristinato' : 'Prima ripristina la cartella che conteneva questo documento.');
      }
      return;
    }
    if (o is Nota && o.protetta && !await chiediPin(context, 'Nota protetta')) return;
    if (!context.mounted) return;
    final si = await conferma(context, 'Eliminare per sempre?',
        o is Cartella ? '«$nome» e tutto quello che contiene non si potranno più recuperare.' : '«$nome» non si potrà più recuperare.');
    if (si) await archivio.elimina(o);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: archivio,
        builder: (context, _) {
          final l = archivio.cestino;
          return Scaffold(
            body: Column(children: [
              TestataSemplice(titolo: 'Cestino', indietro: () => Navigator.maybePop(context), azioni: [
                if (l.isNotEmpty)
                  AzioneTk(Icons.delete_sweep_rounded, 'Svuota', () async {
                    if (l.any((o) => o is Nota && o.protetta) && !await chiediPin(context, 'Note protette')) return;
                    if (!context.mounted) return;
                    if (await conferma(context, 'Svuotare il cestino?', 'Quello che c\'è dentro non si potrà più recuperare.',
                        si: 'Svuota')) {
                      await archivio.svuotaCestino();
                    }
                  }),
              ]),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(14, 14, 14, 24 + MediaQuery.of(context).padding.bottom),
                  children: [
                    if (l.isEmpty)
                      const StatoVuoto(Icons.delete_outline_rounded, 'Cestino vuoto', 'Qui trovi quello che elimini'),
                    for (final o in l)
                      Builder(builder: (context) {
                        final (nome, icona, colore) = switch (o) {
                          Cartella c => (c.nome, c.cliente ? Icons.person_rounded : Icons.folder_rounded, coloreNota(c.colore).striscia),
                          Nota n => (n.nomeVisibile, n.lista ? Icons.checklist_rounded : Icons.sticky_note_2_rounded, coloreNota(n.colore).striscia),
                          Documento d => (d.nome, aspettoDoc(d.tipo).$1, aspettoDoc(d.tipo).$2),
                          _ => ('', Icons.help_rounded, grigio500),
                        };
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: CardTk(
                            padding: const EdgeInsets.all(12),
                            onTap: () => _tocca(context, o, nome),
                            child: Row(children: [
                              IconaRiga(icona, colore),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(nome,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: navy, fontSize: 15, fontWeight: FontWeight.w800)),
                                  Text('Eliminato: ${dataBreve(Archivio.quandoCestinato(o))}',
                                      style: const TextStyle(color: grigio500, fontSize: 12.5)),
                                ]),
                              ),
                            ]),
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ]),
          );
        },
      );
}
