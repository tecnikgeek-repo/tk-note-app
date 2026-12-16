// Una nota o una lista: si scrive e si salva da sola. Una scheda o un conto appena creati restano solo se lo decide
// l'utente: c'è «Salva», e uscendo senza averlo toccato si chiede. Intanto quello che si scrive è al sicuro
// nell'archivio (se il telefono chiude l'app non si perde): «Non salvare» lo toglie.
import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../dati/collegamenti.dart';
import '../dati/conto.dart';
import '../dati/formati.dart';
import '../dati/modelli.dart';
import '../dati/riquadri.dart';
import '../dati/scheda.dart';
import '../tema.dart';
import 'campo_collegamenti.dart';
import 'comuni.dart';
import 'conto.dart';
import 'scegli_giorno.dart';
import 'scheda.dart';

class SchermataNota extends StatefulWidget {
  const SchermataNota(this.nota, {super.key, this.nuova = false});

  final Nota nota;

  /// Una scheda appena creata (già nell'archivio): resta solo con «Salva».
  final bool nuova;

  @override
  State<SchermataNota> createState() => _SchermataNotaState();
}

class _Voce {
  _Voce(this.riga) : c = ControlloCollegamenti(text: riga.testo);
  final RigaLista riga;
  final ControlloCollegamenti c;
  final f = FocusNode();

  void chiudi() {
    c.dispose();
    f.dispose();
  }
}

class _SchermataNotaState extends State<SchermataNota> with WidgetsBindingObserver {
  Nota get n => widget.nota;
  late final _titolo = ControlloCollegamenti(text: n.titolo);
  late final _testo = ControlloCollegamenti(text: n.testo);
  final _fTitolo = FocusNode(), _fTesto = FocusNode();
  final _sottoCursore = ValueNotifier<Collegamento?>(null);
  late final List<_Voce> _voci = [for (final r in n.righe) _Voce(r)];
  late final Conto _conto = Conto.daTesto(n.conto ? n.testo : '');
  late final Scheda _scheda = Scheda.daTesto(n.scheda ? n.testo : '');
  late final bool _nuova = n.id == 0;
  Timer? _attesa;
  Future<void> _fila = Future.value();
  bool _modificata = false, _eliminata = false, _toccata = false;
  late bool _daConfermare = (n.scheda || n.conto) && (widget.nuova || n.id == 0);

  @override
  void initState() {
    super.initState();
    _nuova;
    _daConfermare;
    archivio.notaAperta = n.uid;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) _salva();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _attesa?.cancel();
    _salva();
    archivio.notaAperta = null;
    _titolo.dispose();
    _testo.dispose();
    _fTitolo.dispose();
    _fTesto.dispose();
    _sottoCursore.dispose();
    for (final v in _voci) {
      v.chiudi();
    }
    super.dispose();
  }

  void _cambiata() {
    _modificata = _toccata = true;
    _attesa?.cancel();
    _attesa = Timer(const Duration(milliseconds: 900), _salva);
  }

  void _raccogli() {
    n.titolo = _titolo.text;
    n.testo = n.scheda ? _scheda.testo : (n.conto ? _conto.testo : _testo.text);
    for (final v in _voci) {
      v.riga.testo = v.c.text;
    }
    n.righe = [for (final v in _voci) v.riga];
  }

  /// Un salvataggio alla volta, così una nota nuova non viene creata due volte.
  Future<void> _salva({bool toccata = true}) {
    _raccogli();
    if (!_modificata || _eliminata || (n.id == 0 && n.vuota)) return _fila;
    _modificata = false;
    return _fila = _fila.then((_) async {
      try {
        await archivio.salvaNota(n, toccata: toccata);
        if (mounted) archivio.notaAperta = n.uid;
      } catch (e) {
        _modificata = true;
        debugPrint('Nota non salvata: $e');
        if (mounted) avviso(context, fraseErrore('Non sono riuscito a salvare la nota.', e));
      }
    });
  }

  /// Il tasto «Salva» di una scheda o di un conto nuovo: da qui in poi resta, e le modifiche si salvano da sole.
  Future<void> _confermaSalva() async {
    _raccogli();
    if (n.id == 0 && n.vuota) {
      avviso(context, 'Scrivi prima qualcosa');
      return;
    }
    _modificata = true;
    await _salva();
    if (!mounted || _modificata) return; // non riuscito: l'avviso l'ha già dato _salva
    setState(() => _daConfermare = false);
    final dove = archivio.nomePercorso(n.cartella);
    avviso(context, '${n.scheda ? 'Salvata' : 'Salvato'}${dove.isEmpty ? '' : ' in «$dove»'}');
  }

  /// Uscendo da una scheda o un conto nuovo senza «Salva»: si sceglie se tenerlo. Toccando fuori si resta qui.
  Future<void> _esci() async {
    _raccogli();
    if (n.id > 0 || (_toccata && !n.vuota)) {
      final s = await scegli<String>(context, n.scheda ? 'Salvare ${_scheda.titolo}?' : 'Salvare il conto?', [
        ('salva', Icons.check_rounded, n.cartella == null ? 'Salva' : 'Salva nella cartella'),
        ('butta', Icons.delete_outline_rounded, 'Non salvare (era una prova)'),
      ]);
      if (s == null || !mounted) return;
      if (s == 'salva') {
        await _confermaSalva();
        if (mounted && !_daConfermare) Navigator.pop(context);
        return;
      }
    }
    _attesa?.cancel();
    _eliminata = true;
    await _fila;
    if (n.id > 0) {
      try {
        await archivio.elimina(n);
      } catch (e) {
        _eliminata = false;
        if (mounted) avviso(context, fraseErrore('Non sono riuscito a toglierla.', e));
        return;
      }
    }
    if (mounted) Navigator.pop(context);
  }

  /// Cambia una proprietà della nota (colore, protezione…) e la salva.
  Future<void> _imposta(VoidCallback f) async {
    setState(f);
    _modificata = true;
    await _salva(toccata: n.id == 0);
  }

  Future<void> _colore() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: bianco,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Colore della nota', style: TextStyle(color: navy, fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            ScegliColore(n.colore, (i) {
              Navigator.pop(c);
              impostazioni.impostaColoreNuove(i);
              _imposta(() => n.colore = i);
            }),
          ]),
        ),
      ),
    );
  }

  Future<void> _promemoria() async {
    if (n.promemoria > 0) {
      final s = await scegli<String>(context, dataOra(n.promemoria), [
        ('cambia', Icons.edit_calendar_rounded, 'Cambia giorno e ora'),
        ('togli', Icons.alarm_off_rounded, 'Togli il promemoria'),
      ]);
      if (s == null || !mounted) return;
      if (s == 'togli') {
        return _imposta(() {
          n.promemoria = 0;
          n.ripeti = Ripeti.mai;
        });
      }
    }
    final ora = DateTime.now();
    final base = n.promemoria > 0 ? DateTime.fromMillisecondsSinceEpoch(n.promemoria) : ora.add(const Duration(hours: 1));
    final oggi = DateTime(ora.year, ora.month, ora.day);
    final g = await scegliGiorno(context,
        iniziale: base.isBefore(oggi) ? oggi : base, primo: oggi, ultimo: DateTime(ora.year + 20));
    if (g == null || !mounted) return;
    final h = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(base));
    if (h == null || !mounted) return;
    final quando = DateTime(g.year, g.month, g.day, h.hour, h.minute);
    final r = await scegli<Ripeti>(context, 'Quante volte?',
        [for (final r in Ripeti.values) (r, r == Ripeti.mai ? Icons.looks_one_rounded : Icons.repeat_rounded, r.etichetta)],
        attuale: n.ripeti);
    if (r == null || !mounted) return;
    if (r == Ripeti.mai && !quando.isAfter(DateTime.now())) {
      avviso(context, 'Quest\'ora è già passata: scegline una più avanti.');
      return;
    }
    final si = await promemoria?.permesso() ?? true;
    if (!mounted) return;
    if (!si) avviso(context, 'Le notifiche sono spente: accendile nelle impostazioni del telefono per sentire il promemoria.');
    await _imposta(() {
      n.promemoria = quando.millisecondsSinceEpoch;
      n.ripeti = r;
      if (n.vuota) _titolo.text = 'Promemoria';
    });
  }

  Future<void> _altro() async {
    _raccogli();
    final s = await scegli<String>(context, n.nomeVisibile, [
      ('fatta', n.fatta ? Icons.remove_done_rounded : Icons.check_rounded, n.fatta ? 'Segna da fare' : 'Segna come fatta'),
      ('cartella', Icons.drive_file_move_rounded, 'Sposta in una cartella'),
      if (!n.conto && !n.scheda)
        ('tipo', n.lista ? Icons.notes_rounded : Icons.checklist_rounded,
            n.lista ? 'Trasforma in nota' : 'Trasforma in lista'),
      ('protetta', n.protetta ? Icons.lock_open_rounded : Icons.lock_rounded,
          n.protetta ? 'Togli la protezione' : 'Proteggi con il PIN'),
      ('condividi', Icons.share_rounded, 'Condividi'),
      if (Riquadri.possibili && !n.archiviata)
        ('riquadro', Icons.add_to_home_screen_rounded, 'Metti sulla schermata Home'),
      ('archivia', n.archiviata ? Icons.unarchive_rounded : Icons.archive_rounded,
          n.archiviata ? 'Togli dall\'archivio' : 'Archivia'),
      ('elimina', Icons.delete_rounded, 'Elimina'),
    ]);
    if (s == null || !mounted) return;
    switch (s) {
      case 'fatta':
        await _imposta(() => n.fatta = !n.fatta);
      case 'cartella':
        final c = await scegliCartella(context, attuale: n.cartella);
        if (c != null && mounted) await _imposta(() => n.cartella = c.id);
      case 'tipo':
        _cambiaTipo();
      case 'protetta':
        if (await cambiaProtezione(context, n) && mounted) await _imposta(() {});
      case 'condividi':
        await condividiNota(n);
      case 'riquadro':
        await _salva();
        if (mounted && n.id > 0) await mettiRiquadro(context, n);
      case 'archivia':
        await _imposta(() => n.archiviata = !n.archiviata);
      case 'elimina':
        await _salva();
        if (!mounted) return;
        _eliminata = true;
        if (n.id > 0) await cestinaConAnnulla(context, n, 'Nota spostata nel cestino');
        if (mounted) Navigator.pop(context);
    }
  }

  void _cambiaTipo() {
    _raccogli();
    final prima = [..._voci];
    _imposta(() {
      if (n.lista) {
        _testo.text = n.righe.map((r) => r.testo).where((t) => t.isNotEmpty).join('\n');
        _voci.clear();
      } else {
        _voci.addAll([
          for (final t in n.testo.split('\n'))
            if (t.trim().isNotEmpty) _Voce(RigaLista(t.trim()))
        ]);
        if (_voci.isEmpty) _voci.add(_Voce(RigaLista('')));
        _testo.clear();
      }
      n.lista = !n.lista;
    });
    // i campi vecchi sono ancora a schermo: si chiudono dopo il ridisegno
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final v in prima) {
        v.chiudi();
      }
    });
  }

  void _aggiungiVoce([int? dopo]) {
    final v = _Voce(RigaLista(''));
    setState(() => _voci.insert(dopo == null ? _voci.length : dopo + 1, v));
    _cambiata();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) v.f.requestFocus();
    });
  }

  void _togliVoce(_Voce v) {
    setState(() => _voci.remove(v));
    _cambiata();
    WidgetsBinding.instance.addPostFrameCallback((_) => v.chiudi());
  }

  InputDecoration _senzaBordi(String suggerimento) => InputDecoration(
        hintText: suggerimento,
        hintStyle: const TextStyle(color: grigio400),
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
      );

  @override
  Widget build(BuildContext context) {
    final c = coloreNota(n.colore);
    final dove = archivio.nomePercorso(n.cartella);
    final fatte = _voci.where((v) => v.riga.fatta).length;
    return PopScope(
      canPop: !_daConfermare,
      onPopInvokedWithResult: (uscita, _) {
        if (!uscita) _esci();
      },
      child: Scaffold(
      backgroundColor: c.fondo,
      // barra fissa: i messaggi in basso le stanno sopra e non coprono il tasto
      bottomNavigationBar: !_daConfermare
          ? null
          : Padding(
              padding: EdgeInsets.fromLTRB(18, 8, 18, 10 + MediaQuery.of(context).padding.bottom),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                BottoneTk(
                    testo: n.scheda ? 'Salva la scheda' : 'Salva il conto',
                    icona: Icons.check_rounded,
                    onTap: _confermaSalva),
              ]),
            ),
      body: Column(children: [
        Testata(
          titolo: n.scheda
              ? _scheda.nome
              : n.conto
              ? (_nuova ? 'Nuovo conto' : 'Conto da incassare')
              : _nuova
                  ? (n.lista ? 'Nuova lista' : 'Nuova nota')
                  : (n.lista ? 'Lista' : 'Nota'),
          sottotitolo: dove.isEmpty ? null : dove,
          logo: false,
          indietro: () => Navigator.maybePop(context),
          azioni: [
            AzioneTk(Icons.palette_rounded, 'Colore', _colore),
            AzioneTk(n.promemoria > 0 ? Icons.alarm_on_rounded : Icons.alarm_add_rounded, 'Promemoria', _promemoria),
            AzioneTk(Icons.tune_rounded, 'Altro', _altro),
          ],
        ),
        Container(height: 4, color: c.striscia),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(18, 6, 18, 30 + MediaQuery.of(context).padding.bottom),
            children: [
              CampoCollegamenti(controllo: _titolo, fuoco: _fTitolo, trovato: _sottoCursore, campo: (onTap) => TextField(
                controller: _titolo,
          focusNode: _fTitolo,
          onTap: onTap,
                autofocus: _nuova && (n.lista || n.conto),
                maxLines: null,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                onChanged: (_) => _cambiata(),
                style: TextStyle(
                    color: navy,
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    decoration: n.fatta ? TextDecoration.lineThrough : null),
                decoration: _senzaBordi(n.conto ? 'Cliente o descrizione' : (n.scheda ? 'Titolo (facoltativo)' : 'Titolo')),
              ),),
              Wrap(spacing: 14, runSpacing: 4, children: [
                if (n.modificata > 0) _Dato(Icons.schedule_rounded, dataBreve(n.modificata)),
                if (n.promemoria > 0)
                  _Dato(Icons.alarm_rounded,
                      '${dataOra(n.promemoria)}${n.ripeti == Ripeti.mai ? '' : ' · ${n.ripeti.etichetta.toLowerCase()}'}'),
                if (n.protetta) const _Dato(Icons.lock_rounded, 'Protetta'),
                if (n.lista && _voci.isNotEmpty) _Dato(Icons.check_rounded, '$fatte su ${_voci.length}'),
              ]),
              const SizedBox(height: 4),
              if (n.scheda)
                PannelloScheda(_scheda, nota: n, colore: c.striscia, cambiato: () {
                  setState(() {});
                  _cambiata();
                })
              else if (n.conto)
                PannelloConto(_conto, colore: c.striscia, cliente: () => _titolo.text, cambiato: () {
                  setState(() {});
                  _cambiata();
                })
              else if (n.lista)
                ..._lista(c)
              else
                _foglio(c),
            ],
          ),
        ),
        BarraCollegamento(_sottoCursore),
      ]),
      ),
    );
  }

  Widget _foglio(ColoreNota c) => CustomPaint(
        painter: _Righe(c.striscia.withValues(alpha: .22), 28, 10),
        child: CampoCollegamenti(controllo: _testo, fuoco: _fTesto, trovato: _sottoCursore, campo: (onTap) => TextField(
          controller: _testo,
          focusNode: _fTesto,
          onTap: onTap,
          autofocus: _nuova,
          maxLines: null,
          minLines: 16,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => _cambiata(),
          strutStyle: const StrutStyle(fontSize: 17, height: 28 / 17, forceStrutHeight: true),
          style: const TextStyle(color: navy2, fontSize: 17, height: 28 / 17),
          decoration: _senzaBordi('Scrivi qui…'),
        ),),
      );

  List<Widget> _lista(ColoreNota c) => [
        ReorderableListView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: _voci.length,
          onReorderItem: (da, a) {
            setState(() => _voci.insert(a, _voci.removeAt(da)));
            _cambiata();
          },
          itemBuilder: (_, i) {
            final v = _voci[i];
            return Material(
              key: ObjectKey(v),
              color: Colors.transparent,
              child: Container(
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.striscia.withValues(alpha: .22)))),
                child: Row(children: [
                  Checkbox(
                    value: v.riga.fatta,
                    activeColor: c.striscia,
                    onChanged: (x) {
                      setState(() => v.riga.fatta = x ?? false);
                      _cambiata();
                    },
                  ),
                  Expanded(
                    child: CampoCollegamenti(controllo: v.c, fuoco: v.f, trovato: _sottoCursore, campo: (onTap) => TextField(
                      controller: v.c,
          focusNode: v.f,
          onTap: onTap,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) => _cambiata(),
                      onEditingComplete: () {}, // resta nella lista: «avanti» crea la voce dopo
                      onSubmitted: (_) => _aggiungiVoce(_voci.indexOf(v)),
                      style: TextStyle(
                          color: v.riga.fatta ? grigio500 : navy2,
                          fontSize: 16.5,
                          decoration: v.riga.fatta ? TextDecoration.lineThrough : null),
                      decoration: _senzaBordi('Voce della lista'),
                    ),),
                  ),
                  IconButton(
                      tooltip: 'Togli',
                      icon: const Icon(Icons.close_rounded, size: 20, color: grigio500),
                      onPressed: () => _togliVoce(v)),
                  ReorderableDragStartListener(
                    index: i,
                    child: const Padding(
                        padding: EdgeInsets.all(8), child: Icon(Icons.drag_indicator_rounded, color: grigio400)),
                  ),
                ]),
              ),
            );
          },
        ),
        const SizedBox(height: 14),
        BottoneTk(testo: 'Aggiungi una voce', icona: Icons.add_rounded, chiaro: true, onTap: _aggiungiVoce),
        if (_voci.any((v) => v.riga.fatta)) ...[
          const SizedBox(height: 10),
          BottoneTk(
            testo: 'Togli le voci fatte',
            icona: Icons.cleaning_services_rounded,
            chiaro: true,
            onTap: () async {
              final via = _voci.where((v) => v.riga.fatta).toList();
              final si = await conferma(context, 'Togliere le voci fatte?',
                  via.length == 1 ? 'Ne verrà tolta 1.' : 'Ne verranno tolte ${via.length}.', si: 'Togli');
              if (si && mounted) via.forEach(_togliVoce);
            },
          ),
        ],
      ];
}

class _Dato extends StatelessWidget {
  const _Dato(this.icona, this.testo);
  final IconData icona;
  final String testo;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icona, size: 15, color: grigio500),
        const SizedBox(width: 4),
        Flexible(
            child: Text(testo, style: const TextStyle(color: grigio500, fontSize: 12.5, fontWeight: FontWeight.w600))),
      ]);
}

/// Righe del foglio.
class _Righe extends CustomPainter {
  _Righe(this.colore, this.passo, this.sopra);
  final Color colore;
  final double passo, sopra;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = colore;
    for (var y = sopra + passo; y < size.height; y += passo) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant _Righe old) => old.colore != colore;
}
