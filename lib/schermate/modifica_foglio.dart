// Foglio di calcolo da compilare dentro l'app: si tocca una casella, si scrive nella barra in alto,
// «Invio» passa alla casella sotto. Si salva da solo, come le note.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../app.dart';
import '../dati/lettura.dart';
import '../dati/modelli.dart';
import '../dati/scrittura.dart';
import '../tema.dart';
import 'comuni.dart';

const _alta = 44.0, _numeri = 46.0;

class SchermataModificaFoglio extends StatefulWidget {
  const SchermataModificaFoglio(this.doc, this.fogli, {super.key});

  final Documento doc;
  final List<Foglio> fogli;

  @override
  State<SchermataModificaFoglio> createState() => _SchermataModificaFoglioState();
}

class _SchermataModificaFoglioState extends State<SchermataModificaFoglio> with WidgetsBindingObserver {
  late final List<Foglio> _fogli = widget.fogli.isEmpty
      ? [Foglio('Foglio1', [])]
      : [
          for (final f in widget.fogli)
            Foglio(f.nome, [
              for (final r in f.righe) [...r]
            ])
        ];
  int _n = 0;
  int _riga = 0, _col = 0;
  final _campo = TextEditingController();
  final _fuoco = FocusNode();
  final _verticale = ScrollController(), _orizzontale = ScrollController();
  Timer? _attesa;
  Future<void> _fila = Future.value();
  bool _modificato = false;
  String _stato = 'Si salva da solo';

  Foglio get f => _fogli[_n];
  bool get _csv => widget.doc.estensione == 'csv';

  // la griglia è sempre più grande dei dati, così c'è posto per scrivere
  int get _righe => (f.righe.length + 20).clamp(50, righeMassime);
  int get _colonne => (f.righe.fold(0, (m, r) => r.length > m ? r.length : m) + 3).clamp(8, colonneMassime);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _campo.text = _valore(0, 0);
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
    _campo.dispose();
    _fuoco.dispose();
    _verticale.dispose();
    _orizzontale.dispose();
    super.dispose();
  }

  String _valore(int r, int c) => r < f.righe.length && c < f.righe[r].length ? f.righe[r][c] : '';

  void _scrivi(String t) {
    while (f.righe.length <= _riga) {
      f.righe.add([]);
    }
    final r = f.righe[_riga];
    while (r.length <= _col) {
      r.add('');
    }
    r[_col] = t;
    setState(() {});
    _cambiato();
  }

  void _cambiato() {
    _modificato = true;
    _attesa?.cancel();
    _attesa = Timer(const Duration(milliseconds: 1200), _salva);
  }

  Future<void> _salva() {
    if (!_modificato) return _fila;
    _modificato = false;
    final dati = _csv ? scriviCsv(_fogli.first.righe) : scriviXlsx(_fogli);
    return _fila = _fila.then((_) async {
      try {
        await archivio.sostituisciDocumento(widget.doc, Stream<Uint8List>.value(dati));
        if (mounted) setState(() => _stato = 'Salvato');
      } catch (e) {
        _modificato = true;
        if (mounted) avviso(context, fraseErrore('Non sono riuscito a salvare il foglio.', e));
      }
    });
  }

  double _larga(int c) {
    var m = 0;
    for (final r in f.righe) {
      if (c < r.length && r[c].length > m) m = r[c].length;
    }
    return (m * 8.5 + 24).clamp(96.0, 220.0);
  }

  void _vaiA(int r, int c) {
    setState(() {
      _riga = r.clamp(0, righeMassime - 1);
      _col = c.clamp(0, colonneMassime - 1);
      _campo.text = _valore(_riga, _col);
      _campo.selection = TextSelection.collapsed(offset: _campo.text.length);
    });
    _fuoco.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) => _mostra());
  }

  /// Fa scorrere la griglia finché la casella scelta si vede.
  void _mostra() {
    if (!mounted || !_verticale.hasClients || !_orizzontale.hasClients) return;
    final v = _verticale.position, o = _orizzontale.position;
    final y = _riga * _alta;
    if (y < v.pixels) {
      _verticale.jumpTo(y);
    } else if (y + _alta > v.pixels + v.viewportDimension) {
      _verticale.jumpTo((y + _alta - v.viewportDimension).clamp(0, v.maxScrollExtent));
    }
    var x = _numeri;
    for (var k = 0; k < _col; k++) {
      x += _larga(k);
    }
    final w = _larga(_col);
    if (x - _numeri < o.pixels) {
      _orizzontale.jumpTo((x - _numeri).clamp(0, o.maxScrollExtent));
    } else if (x + w > o.pixels + o.viewportDimension) {
      _orizzontale.jumpTo((x + w - o.viewportDimension).clamp(0, o.maxScrollExtent));
    }
  }

  Future<void> _altro() async {
    final s = await scegli<String>(context, f.nome.isEmpty ? 'Foglio' : f.nome, [
      ('riga', Icons.table_rows_rounded, 'Inserisci una riga sopra ${_riga + 1}'),
      ('colonna', Icons.view_column_rounded, 'Inserisci una colonna prima di ${nomeColonna(_col)}'),
      ('togliRiga', Icons.remove_rounded, 'Togli la riga ${_riga + 1}'),
      ('togliColonna', Icons.remove_rounded, 'Togli la colonna ${nomeColonna(_col)}'),
      if (!_csv) ...[
        ('foglio', Icons.add_box_rounded, 'Aggiungi un foglio'),
        ('rinomina', Icons.edit_rounded, 'Rinomina questo foglio'),
        if (_fogli.length > 1) ('eliminaFoglio', Icons.delete_rounded, 'Elimina questo foglio'),
      ],
    ]);
    if (s == null || !mounted) return;
    switch (s) {
      case 'riga':
        if (_riga < f.righe.length) f.righe.insert(_riga, []);
      case 'colonna':
        for (final r in f.righe) {
          if (_col < r.length) r.insert(_col, '');
        }
      case 'togliRiga':
        if (_riga < f.righe.length) f.righe.removeAt(_riga);
      case 'togliColonna':
        for (final r in f.righe) {
          if (_col < r.length) r.removeAt(_col);
        }
      case 'foglio':
        _fogli.add(Foglio('Foglio${_fogli.length + 1}', []));
        _n = _fogli.length - 1;
        _riga = _col = 0;
      case 'rinomina':
        final nome = await chiediTesto(context, 'Nome del foglio', iniziale: f.nome);
        if (nome == null || nome.trim().isEmpty) return;
        _fogli[_n] = Foglio(nome.trim(), f.righe);
      case 'eliminaFoglio':
        if (!await conferma(context, 'Eliminare «${f.nome}»?', 'Si perde tutto quello che c\'è scritto in questo foglio.',
            si: 'Elimina')) {
          return;
        }
        _fogli.removeAt(_n);
        _n = 0;
        _riga = _col = 0;
    }
    if (!mounted) return;
    _vaiA(_riga, _col);
    _cambiato();
  }

  @override
  Widget build(BuildContext context) {
    final colonne = _colonne;
    final larghe = [for (var k = 0; k < colonne; k++) _larga(k)];
    final totale = _numeri + larghe.fold(0.0, (a, b) => a + b);
    const bordo = BorderSide(color: Color(0xFFDDE3EA));
    Widget intestazione(String t, double w, {bool scelta = false}) => Container(
          width: w,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: scelta ? accentoChiaro : const Color(0xFFEEF2F7), border: const Border(right: bordo, bottom: bordo)),
          child: Text(t,
              style: TextStyle(color: scelta ? accentoScuro : grigio500, fontSize: 12.5, fontWeight: FontWeight.w800)),
        );
    final eNumero = RegExp(r'^-?[\d.]+(,\d+)?$');

    return Scaffold(
      body: Column(children: [
        Testata(
          titolo: widget.doc.nome,
          sottotitolo: _stato,
          logo: false,
          indietro: () => Navigator.maybePop(context),
          azioni: [AzioneTk(Icons.tune_rounded, 'Righe, colonne e fogli', _altro)],
        ),
        // barra per scrivere nella casella scelta
        Container(
          color: bianco,
          padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
          child: Row(children: [
            Container(
              width: 54,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: accentoChiaro, borderRadius: BorderRadius.circular(10)),
              child: Text('${nomeColonna(_col)}${_riga + 1}',
                  style: const TextStyle(color: accentoScuro, fontWeight: FontWeight.w900, fontSize: 14)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _campo,
                focusNode: _fuoco,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.sentences,
                onChanged: _scrivi,
                onEditingComplete: () {}, // la tastiera resta aperta
                onSubmitted: (_) => _vaiA(_riga + 1, _col),
                decoration: const InputDecoration(hintText: 'Scrivi qui', isDense: true),
              ),
            ),
            IconButton(
                tooltip: 'Casella a destra',
                icon: const Icon(Icons.keyboard_tab_rounded, color: accento),
                onPressed: () => _vaiA(_riga, _col + 1)),
            IconButton(
                tooltip: 'Casella sotto',
                icon: const Icon(Icons.keyboard_return_rounded, color: accento),
                onPressed: () => _vaiA(_riga + 1, _col)),
          ]),
        ),
        const Divider(height: 1),
        Expanded(
          child: Scrollbar(
            controller: _orizzontale,
            child: SingleChildScrollView(
              key: ValueKey(_n),
              controller: _orizzontale,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: totale,
                child: Column(children: [
                  Row(children: [
                    intestazione('', _numeri),
                    for (var k = 0; k < colonne; k++) intestazione(nomeColonna(k), larghe[k], scelta: k == _col),
                  ]),
                  Expanded(
                    child: ListView.builder(
                      controller: _verticale,
                      padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom + 40),
                      itemExtent: _alta,
                      itemCount: _righe,
                      itemBuilder: (_, i) => Row(children: [
                        Container(
                          width: _numeri,
                          height: _alta,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                              color: i == _riga ? accentoChiaro : const Color(0xFFEEF2F7),
                              border: const Border(right: bordo, bottom: bordo)),
                          child: Text('${i + 1}',
                              style: TextStyle(
                                  color: i == _riga ? accentoScuro : grigio500, fontSize: 12.5, fontWeight: FontWeight.w700)),
                        ),
                        for (var k = 0; k < colonne; k++)
                          GestureDetector(
                            onTap: () => _vaiA(i, k),
                            child: Container(
                              width: larghe[k],
                              height: _alta,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              alignment: eNumero.hasMatch(_valore(i, k)) ? Alignment.centerRight : Alignment.centerLeft,
                              decoration: BoxDecoration(
                                color: bianco,
                                border: i == _riga && k == _col
                                    ? Border.all(color: accento, width: 2)
                                    : const Border(right: bordo, bottom: bordo),
                              ),
                              child: Text(_valore(i, k),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: navy, fontSize: 14, fontWeight: FontWeight.w500)),
                            ),
                          ),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
        if (_fogli.length > 1)
          Container(
            width: double.infinity,
            color: bianco,
            padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(children: [
                for (final (i, x) in _fogli.indexed)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(x.nome.isEmpty ? 'Foglio ${i + 1}' : x.nome),
                      selected: i == _n,
                      showCheckmark: false,
                      selectedColor: accentoChiaro,
                      onSelected: (_) {
                        setState(() => _n = i);
                        _vaiA(0, 0);
                      },
                    ),
                  ),
              ]),
            ),
          ),
      ]),
    );
  }
}

/// Foglio nuovo e vuoto nella cartella: si apre subito per scriverci.
Future<void> nuovoFoglio(BuildContext context, int cartella) async {
  final o = DateTime.now();
  String due(int n) => n.toString().padLeft(2, '0');
  final nome = await chiediTesto(context, 'Nome del foglio', iniziale: 'Foglio ${due(o.day)}-${due(o.month)}-${o.year}');
  if (nome == null || nome.trim().isEmpty || !context.mounted) return;
  try {
    final n = nome.trim().toLowerCase().endsWith('.xlsx') ? nome.trim() : '${nome.trim()}.xlsx';
    final vuoto = [Foglio('Foglio1', [])];
    final d = await archivio.aggiungiDocumento(cartella, n, Stream<Uint8List>.value(scriviXlsx(vuoto)));
    if (context.mounted) await vai(context, SchermataModificaFoglio(d, vuoto));
  } catch (e) {
    if (context.mounted) avviso(context, fraseErrore('Non sono riuscito a creare il foglio.', e));
  }
}

/// Dal lettore: i fogli fatti qui (e i CSV) si modificano così come sono; gli altri Excel come copia,
/// perché formule, colori e bordi dell'originale qui non si possono tenere.
Future<void> modificaFoglio(BuildContext context, Documento d, List<Foglio> fogli, Uint8List contenuto) async {
  final diretto = d.estensione == 'csv' || (d.estensione == 'xlsx' && scrittoDaTkNote(contenuto));
  if (diretto) {
    await vai(context, SchermataModificaFoglio(d, fogli));
    return;
  }
  final base = d.nome.contains('.') ? d.nome.substring(0, d.nome.lastIndexOf('.')) : d.nome;
  final nome = '$base (da modificare).xlsx';
  // la copia c'è già: si continua lì, non se ne fa un'altra a ogni modifica
  final gia = archivio.documentiIn(d.cartella).where((x) => x.id != d.id && x.nome.toLowerCase() == nome.toLowerCase()).firstOrNull;
  if (gia != null) {
    try {
      final b = await archivio.fileDi(gia).readAsBytes();
      final letti = leggiDocumento(('xlsx', b));
      if (letti is List<Foglio> && context.mounted) {
        avviso(context, 'Continui in «$nome», la copia che stai già modificando');
        await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => SchermataModificaFoglio(gia, letti)));
        return;
      }
    } catch (_) {
      // copia illeggibile: se ne fa una nuova qui sotto
    }
    if (!context.mounted) return;
  }
  final si = await conferma(context, 'Modificare una copia?',
      'Il foglio si modifica in «$nome», nella stessa cartella: l\'originale resta com\'è. '
      'Nella copia restano testi e numeri, non le formule, i colori e i bordi.',
      si: 'Crea la copia');
  if (!si || !context.mounted) return;
  try {
    final copia = await archivio.aggiungiDocumento(d.cartella, nome, Stream<Uint8List>.value(scriviXlsx(fogli)));
    if (context.mounted) await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => SchermataModificaFoglio(copia, fogli)));
  } catch (e) {
    if (context.mounted) avviso(context, fraseErrore('Non sono riuscito a creare la copia.', e));
  }
}
