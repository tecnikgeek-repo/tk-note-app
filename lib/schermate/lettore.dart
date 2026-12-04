// I documenti si aprono qui dentro: PDF, immagini, fogli di calcolo e testi.
// Dalla testata: cerca nel documento, stampa, condividi, salva una copia, modifica il foglio.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../app.dart';
import '../dati/lettura.dart';
import '../dati/modelli.dart';
import '../tema.dart';
import 'comuni.dart';
import 'modifica_foglio.dart';
import 'stampa.dart';

/// Una casella trovata in un foglio.
typedef Trovata = ({int foglio, int riga, int colonna});

class SchermataDocumento extends StatefulWidget {
  const SchermataDocumento(this.doc, {super.key});
  final Documento doc;

  @override
  State<SchermataDocumento> createState() => _SchermataDocumentoState();
}

class _SchermataDocumentoState extends State<SchermataDocumento> with WidgetsBindingObserver {
  late Future<(Uint8List, Object?)> _contenuto = _leggi();
  (Uint8List, Object?)? _letto;
  String _sotto = '';

  // lente: PDF e foto si ingrandiscono davvero, fogli e testi con caratteri più grandi
  final _pdf = PdfViewerController();
  final _foto = TransformationController();
  Size _area = Size.zero;
  double _scala = 1;
  DateTime? _modificato;

  // ricerca nel documento
  late final _cercaPdf = PdfTextSearcher(_pdf)..addListener(_ricercaPdfCambiata);
  final _campoCerca = TextEditingController();
  final _fuocoCerca = FocusNode();
  bool _cerca = false;
  String _parola = '';
  List<Trovata> _caselle = [];
  List<int> _posizioni = []; // nei testi: dove comincia ogni risultato
  int _attuale = 0;
  final _fogli = GlobalKey<_FogliState>();
  final _scorriTesto = ScrollController();

  Documento get d => widget.doc;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cercaPdf
      ..removeListener(_ricercaPdfCambiata)
      ..dispose();
    _campoCerca.dispose();
    _fuocoCerca.dispose();
    _scorriTesto.dispose();
    super.dispose();
  }

  /// Tornando da un'altra app il documento può essere cambiato: si rilegge.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _rileggiSeCambiato();
  }

  void _rileggiSeCambiato() {
    final f = archivio.fileDi(d);
    if (f.existsSync() && f.lastModifiedSync() != _modificato) {
      setState(() {
        _contenuto = _leggi();
        _caselle = [];
        _posizioni = [];
      });
    }
  }

  Future<(Uint8List, Object?)> _leggi() async {
    final f = archivio.fileDi(d);
    _modificato = f.lastModifiedSync();
    final b = await f.readAsBytes();
    final r = (b, _daLeggere ? await compute(leggiDocumento, (d.estensione, b)) : null);
    _letto = r;
    // una ricerca scritta mentre il documento si leggeva: si rifà sul contenuto vero
    if (_parola.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _cercaNelTesto(_parola);
      });
    }
    return r;
  }

  bool get _daLeggere => d.estensione != 'xls' && d.estensione != 'doc' && (d.tipo == TipoDoc.excel || d.tipo == TipoDoc.word);

  /// Nei PDF, nei fogli e nei testi si può cercare; nelle foto no.
  bool get _siCerca => d.tipo == TipoDoc.pdf || _daLeggere;

  bool get _siModifica =>
      d.tipo == TipoDoc.excel && const ['xlsx', 'xlsm', 'ods', 'csv'].contains(d.estensione) && _letto?.$2 is List<Foglio>;

  // ───────────── ricerca ─────────────

  void _apriRicerca() {
    setState(() => _cerca = true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _fuocoCerca.requestFocus());
  }

  void _chiudiRicerca() {
    _campoCerca.clear();
    _cercaPdf.resetTextSearch();
    setState(() {
      _cerca = false;
      _parola = '';
      _caselle = [];
      _posizioni = [];
    });
  }

  void _cercaNelTesto(String t) {
    if (!mounted) return;
    final q = t.trim();
    _parola = q;
    if (d.tipo == TipoDoc.pdf) {
      _cercaPdf.startTextSearch(q, goToFirstMatch: true);
      setState(() {});
      return;
    }
    final letto = _letto?.$2;
    final p = q.toLowerCase();
    final caselle = <Trovata>[], posizioni = <int>[];
    if (p.isNotEmpty && letto is List<Foglio>) {
      for (final (i, f) in letto.indexed) {
        for (final (r, riga) in f.righe.indexed) {
          for (final (c, v) in riga.indexed) {
            if (v.toLowerCase().contains(p)) caselle.add((foglio: i, riga: r, colonna: c));
          }
        }
      }
    } else if (p.isNotEmpty && letto is String) {
      final basso = letto.toLowerCase();
      for (var i = basso.indexOf(p); i >= 0; i = basso.indexOf(p, i + p.length)) {
        posizioni.add(i);
      }
    }
    setState(() {
      _caselle = caselle;
      _posizioni = posizioni;
      _attuale = 0;
    });
    _vaiAlRisultato();
  }

  void _ricercaPdfCambiata() {
    if (mounted) setState(() {});
  }

  int get _quanti => d.tipo == TipoDoc.pdf ? _cercaPdf.matches.length : (_caselle.isNotEmpty ? _caselle.length : _posizioni.length);
  int get _qualeOra => d.tipo == TipoDoc.pdf ? (_cercaPdf.currentIndex ?? 0) : _attuale;

  Future<void> _risultato(bool avanti) async {
    if (_quanti == 0) return;
    if (d.tipo == TipoDoc.pdf) {
      await (avanti ? _cercaPdf.goToNextMatch() : _cercaPdf.goToPrevMatch());
      return;
    }
    setState(() => _attuale = (_attuale + (avanti ? 1 : -1)) % _quanti);
    _vaiAlRisultato();
  }

  void _vaiAlRisultato() {
    if (_caselle.isNotEmpty) {
      _fogli.currentState?.vaiA(_caselle[_attuale]);
    } else if (_posizioni.isNotEmpty) {
      final letto = _letto?.$2;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scorriTesto.hasClients || letto is! String || letto.isEmpty) return;
        final s = _scorriTesto.position;
        // posizione approssimata: in proporzione a dove sta la parola nel testo
        final y = (s.maxScrollExtent + s.viewportDimension) * _posizioni[_attuale] / letto.length - s.viewportDimension / 3;
        _scorriTesto.animateTo(y.clamp(0, s.maxScrollExtent), duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      });
    }
  }

  String get _esitoRicerca {
    if (_parola.isEmpty) return '';
    if (d.tipo == TipoDoc.pdf && _cercaPdf.isSearching && _quanti == 0) return 'Cerco…';
    if (_quanti == 0) return 'Nessuno';
    return '${_qualeOra + 1} di $_quanti';
  }

  Widget _barraRicerca() => Row(children: [
        Expanded(
          child: TextField(
            controller: _campoCerca,
            focusNode: _fuocoCerca,
            textInputAction: TextInputAction.search,
            onChanged: _cercaNelTesto,
            onSubmitted: (_) => _risultato(true),
            style: const TextStyle(color: navy, fontSize: 15),
            decoration: InputDecoration(
              hintText: 'Cerca nel documento',
              isDense: true,
              filled: true,
              fillColor: bianco,
              prefixIcon: const Icon(Icons.search_rounded),
              suffixText: _esitoRicerca,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
        ),
        AzioneTk(Icons.keyboard_arrow_up_rounded, 'Risultato prima', _quanti > 1 ? () => _risultato(false) : null),
        AzioneTk(Icons.keyboard_arrow_down_rounded, 'Risultato dopo', _quanti > 1 ? () => _risultato(true) : null),
        AzioneTk(Icons.close_rounded, 'Chiudi la ricerca', _chiudiRicerca),
      ]);

  // ───────────── azioni ─────────────

  Future<void> _altro() async {
    final s = await scegli<String>(context, d.nome, [
      if (_siModifica) ('modifica', Icons.edit_rounded, 'Modifica il foglio'),
      ('stampa', Icons.print_rounded, 'Stampa'),
      ('salva', Icons.download_rounded, 'Salva una copia sul telefono'),
      ('condividi', Icons.share_rounded, 'Condividi'),
      ('altra', Icons.open_in_new_rounded, 'Apri con un\'altra app'),
    ]);
    if (s == null || !mounted) return;
    switch (s) {
      case 'modifica':
        await _modifica();
      case 'stampa':
        await stampaDocumento(context, d, contenuto: _letto?.$1, letto: _letto?.$2);
      case 'salva':
        await salvaCopia(context, d);
      case 'condividi':
        await condividiDocumento(context, d);
      case 'altra':
        await apriConAltraApp(context, d);
    }
  }

  Future<void> _modifica() async {
    final l = _letto;
    if (l == null || l.$2 is! List<Foglio>) return;
    await modificaFoglio(context, d, l.$2 as List<Foglio>, l.$1);
    if (mounted) _rileggiSeCambiato();
  }

  // ───────────── contenuto ─────────────

  Widget _corpo(Uint8List b, Object? letto) {
    switch (d.tipo) {
      case TipoDoc.pdf:
        return PdfViewer.data(
          b,
          sourceName: '${d.uid}-${d.file}-${_modificato?.microsecondsSinceEpoch}',
          passwordProvider: () => chiediTesto(context, 'Password del PDF'),
          controller: _pdf,
          params: PdfViewerParams(
            backgroundColor: const Color(0xFFE2E8F0),
            pagePaintCallbacks: [_cercaPdf.pageTextMatchPaintCallback],
            onViewerReady: (doc, _) => _pagina(1, doc.pages.length),
            onPageChanged: (n) {
              if (n != null && _pagine > 0) _pagina(n, _pagine);
            },
            loadingBannerBuilder: (_, _, _) => const _Attesa(),
            errorBannerBuilder: (_, _, _, _) => _NonSiVede(d, 'Questo PDF non si riesce a leggere'),
          ),
        );
      case TipoDoc.immagine:
        return ColoredBox(
          color: navy,
          child: InteractiveViewer(
            transformationController: _foto,
            maxScale: 8,
            child: Center(child: Image.memory(b, errorBuilder: (_, _, _) => _NonSiVede(d, 'Questa immagine non si riesce a leggere'))),
          ),
        );
      case TipoDoc.excel when letto is List<Foglio>:
        return _Fogli(letto,
            key: _fogli,
            scala: _scala,
            parola: _parola,
            attuale: _caselle.isEmpty ? null : _caselle[_attuale]);
      case TipoDoc.word when letto is String:
        return SingleChildScrollView(
          controller: _scorriTesto,
          padding: EdgeInsets.fromLTRB(14, 14, 14, 24 + MediaQuery.of(context).padding.bottom),
          child: CardTk(
            child: SizedBox(
              width: double.infinity,
              child: letto.isEmpty
                  ? const Text('Il documento è vuoto')
                  : SelectableText.rich(_evidenziato(letto, TextStyle(color: navy, fontSize: 15.5 * _scala, height: 1.5))),
            ),
          ),
        );
      default:
        return _NonSiVede(d, 'Questo tipo di file non si vede qui');
    }
  }

  /// Il testo con le parole trovate evidenziate (quella attuale più forte).
  TextSpan _evidenziato(String t, TextStyle stile) {
    if (_posizioni.isEmpty || _parola.isEmpty) return TextSpan(text: t, style: stile);
    final pezzi = <TextSpan>[];
    var da = 0;
    for (final (i, p) in _posizioni.indexed) {
      if (p > da) pezzi.add(TextSpan(text: t.substring(da, p)));
      pezzi.add(TextSpan(
          text: t.substring(p, p + _parola.length),
          style: TextStyle(backgroundColor: i == _attuale ? const Color(0xFFFDBA74) : const Color(0xFFFEF08A))));
      da = p + _parola.length;
    }
    if (da < t.length) pezzi.add(TextSpan(text: t.substring(da)));
    return TextSpan(style: stile, children: pezzi);
  }

  bool get _conLente => switch (d.tipo) {
        TipoDoc.pdf || TipoDoc.immagine => true,
        TipoDoc.excel => d.estensione != 'xls',
        TipoDoc.word => d.estensione != 'doc',
        _ => false,
      };

  Future<void> _lente(bool piu) async {
    switch (d.tipo) {
      case TipoDoc.pdf:
        if (!_pdf.isReady) return;
        await (piu ? _pdf.zoomUp() : _pdf.zoomDown());
      case TipoDoc.immagine:
        final ora = _foto.value.getMaxScaleOnAxis();
        final nuova = (piu ? ora * 1.5 : ora / 1.5).clamp(1.0, 8.0);
        final c = _area.center(Offset.zero);
        // ingrandisce intorno al centro di quello che si vede adesso
        final centro = _foto.toScene(c);
        _foto.value = Matrix4.identity()
          ..translateByDouble(c.dx - centro.dx * nuova, c.dy - centro.dy * nuova, 0, 1)
          ..scaleByDouble(nuova, nuova, 1, 1);
      default:
        setState(() => _scala = (piu ? _scala * 1.25 : _scala / 1.25).clamp(0.64, 3.0));
    }
  }

  int _pagine = 0;
  void _pagina(int n, int totale) {
    if (!mounted) return;
    setState(() {
      _pagine = totale;
      _sotto = 'Pagina $n di $totale';
    });
  }

  @override
  Widget build(BuildContext context) {
    final sotto = MediaQuery.of(context).padding.bottom + (d.tipo == TipoDoc.excel ? 52 : 0);
    return Scaffold(
      body: Column(children: [
        Testata(
          titolo: d.nome,
          sottotitolo: _sotto,
          indietro: () => Navigator.maybePop(context),
          azioni: [
            if (_siCerca && !_cerca) AzioneTk(Icons.search_rounded, 'Cerca nel documento', _apriRicerca),
            AzioneTk(Icons.print_rounded, 'Stampa', () => stampaDocumento(context, d, contenuto: _letto?.$1, letto: _letto?.$2)),
            AzioneTk(Icons.share_rounded, 'Condividi', () => condividiDocumento(context, d)),
            AzioneTk(Icons.more_vert_rounded, 'Altro: salva una copia, modifica, apri con un\'altra app', _altro),
          ],
          sotto: _cerca ? _barraRicerca() : null,
        ),
        Expanded(
          child: FutureBuilder(
            future: _contenuto,
            builder: (context, s) => s.hasError
                ? _NonSiVede(d, 'Questo documento non si riesce a leggere')
                : !s.hasData
                    ? const _Attesa()
                    : LayoutBuilder(builder: (context, misure) {
                        _area = misure.biggest;
                        return Stack(children: [
                          Positioned.fill(child: _corpo(s.data!.$1, s.data!.$2)),
                          if (_conLente)
                            Positioned(
                              right: 14,
                              bottom: 18 + sotto,
                              child: Column(children: [
                                _BottoneLente(Icons.zoom_in_rounded, 'Ingrandisci', () => _lente(true)),
                                const SizedBox(height: 10),
                                _BottoneLente(Icons.zoom_out_rounded, 'Rimpicciolisci', () => _lente(false)),
                              ]),
                            ),
                          if (_siModifica)
                            Positioned(
                              left: 14,
                              bottom: 18 + sotto,
                              child: FloatingActionButton.extended(
                                heroTag: null,
                                backgroundColor: accento,
                                foregroundColor: bianco,
                                onPressed: _modifica,
                                icon: const Icon(Icons.edit_rounded),
                                label: const Text('Modifica', style: TextStyle(fontWeight: FontWeight.w800)),
                              ),
                            ),
                        ]);
                      }),
          ),
        ),
      ]),
    );
  }
}

class _BottoneLente extends StatelessWidget {
  const _BottoneLente(this.icona, this.testo, this.onTap);
  final IconData icona;
  final String testo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: testo,
        child: Material(
          color: navy,
          shape: const CircleBorder(),
          elevation: 4,
          shadowColor: const Color(0x55000000),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: 52, height: 52, child: Icon(icona, color: bianco, size: 28)),
          ),
        ),
      );
}

class _Attesa extends StatelessWidget {
  const _Attesa();
  @override
  Widget build(BuildContext context) => const Center(child: CircularProgressIndicator(color: accento));
}

class _NonSiVede extends StatelessWidget {
  const _NonSiVede(this.d, this.titolo);
  final Documento d;
  final String titolo;

  @override
  Widget build(BuildContext context) => Container(
        color: const Color(0xFFEEF2F7),
        alignment: Alignment.center,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            StatoVuoto(Icons.description_rounded, titolo, 'Puoi aprirlo con un\'altra app del telefono'),
            const SizedBox(height: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: accento, foregroundColor: bianco),
              onPressed: () => apriConAltraApp(context, d),
              icon: const Icon(Icons.open_in_new_rounded),
              label: const Text('Apri con un\'altra app'),
            ),
          ]),
        ),
      );
}

/// Un foglio alla volta, si scorre in tutte le direzioni; sotto i nomi degli altri fogli.
/// Con una ricerca in corso le caselle trovate sono evidenziate e [attuale] si vede.
class _Fogli extends StatefulWidget {
  const _Fogli(this.fogli, {super.key, this.scala = 1, this.parola = '', this.attuale});
  final List<Foglio> fogli;
  final double scala;
  final String parola;
  final Trovata? attuale;

  @override
  State<_Fogli> createState() => _FogliState();
}

class _FogliState extends State<_Fogli> {
  int _n = 0;
  final _orizzontale = ScrollController(), _verticale = ScrollController();
  List<double> _larghe = [];

  @override
  void dispose() {
    _orizzontale.dispose();
    _verticale.dispose();
    super.dispose();
  }

  /// Porta sullo schermo una casella trovata (cambiando foglio se serve).
  void vaiA(Trovata t) {
    if (t.foglio != _n) setState(() => _n = t.foglio);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_verticale.hasClients || !_orizzontale.hasClients) return;
      final righe = widget.fogli[_n].righe.length;
      final v = _verticale.position;
      // altezza media di una riga, poi la riga trovata a un terzo dello schermo
      final alta = righe == 0 ? 40.0 : (v.maxScrollExtent + v.viewportDimension) / righe;
      _verticale.jumpTo((t.riga * alta - v.viewportDimension / 3).clamp(0, v.maxScrollExtent));
      final o = _orizzontale.position;
      var x = 44 * widget.scala;
      for (var k = 0; k < t.colonna && k < _larghe.length; k++) {
        x += _larghe[k];
      }
      if (x < o.pixels || x + 120 > o.pixels + o.viewportDimension) {
        _orizzontale.jumpTo((x - 44 * widget.scala).clamp(0, o.maxScrollExtent));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.fogli.isEmpty || widget.fogli.every((f) => f.righe.isEmpty)) {
      return const StatoVuoto(Icons.table_chart_rounded, 'Il foglio è vuoto', '');
    }
    final f = widget.fogli[_n];
    final colonne = f.righe.fold(0, (m, r) => r.length > m ? r.length : m);
    // larghezza di ogni colonna dal testo più lungo, entro limiti leggibili
    final largo = List.generate(colonne, (k) {
      var m = 0;
      for (final r in f.righe) {
        if (k < r.length && r[k].length > m) m = r[k].length;
      }
      return (m * 9.0 + 28).clamp(56.0, 240.0) * widget.scala;
    });
    _larghe = largo;
    final p = widget.parola.toLowerCase();
    final a = widget.attuale;
    const bordo = BorderSide(color: Color(0xFFDDE3EA));
    Widget cella(String t, double w, {bool numero = false, bool intestazione = false, Color? fondo}) => Container(
          width: w,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(
              color: fondo ?? (intestazione ? const Color(0xFFEEF2F7) : bianco), border: const Border(right: bordo, bottom: bordo)),
          alignment: numero ? Alignment.centerRight : Alignment.centerLeft,
          child: Text(t,
              style: TextStyle(
                  color: intestazione ? grigio500 : navy, fontSize: 13.5 * widget.scala, fontWeight: intestazione ? FontWeight.w700 : FontWeight.w500)),
        );
    Color? fondo(int i, int k, String v) {
      if (p.isEmpty || !v.toLowerCase().contains(p)) return null;
      return a != null && a.foglio == _n && a.riga == i && a.colonna == k ? const Color(0xFFFDBA74) : const Color(0xFFFEF08A);
    }

    final eNumero = RegExp(r'^-?[\d.]+(,\d+)?( ?[€$£%])?$');
    return Column(children: [
      Expanded(
        child: Scrollbar(
          controller: _orizzontale,
          child: SingleChildScrollView(
            key: ValueKey(_n),
            controller: _orizzontale,
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: 44 * widget.scala + largo.fold(0.0, (a, b) => a + b),
              child: ListView.builder(
                controller: _verticale,
                padding: EdgeInsets.zero,
                itemCount: f.righe.length,
                itemBuilder: (_, i) => IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    cella('${i + 1}', 44 * widget.scala, intestazione: true),
                    for (var k = 0; k < colonne; k++)
                      if (k < f.righe[i].length)
                        cella(f.righe[i][k], largo[k],
                            numero: eNumero.hasMatch(f.righe[i][k]), fondo: fondo(i, k, f.righe[i][k]))
                      else
                        cella('', largo[k]),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
      if (widget.fogli.length > 1)
        Container(
          width: double.infinity,
          color: bianco,
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(children: [
              for (final (i, x) in widget.fogli.indexed)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(x.nome.isEmpty ? 'Foglio ${i + 1}' : x.nome),
                    selected: i == _n,
                    showCheckmark: false,
                    selectedColor: accentoChiaro,
                    onSelected: (_) => setState(() => _n = i),
                  ),
                ),
            ]),
          ),
        )
      else
        SizedBox(height: MediaQuery.of(context).padding.bottom),
    ]);
  }
}
