// I documenti si aprono qui dentro: PDF, immagini, fogli di calcolo e testi.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../app.dart';
import '../dati/lettura.dart';
import '../dati/modelli.dart';
import '../tema.dart';
import 'comuni.dart';

class SchermataDocumento extends StatefulWidget {
  const SchermataDocumento(this.doc, {super.key});
  final Documento doc;

  @override
  State<SchermataDocumento> createState() => _SchermataDocumentoState();
}

class _SchermataDocumentoState extends State<SchermataDocumento> with WidgetsBindingObserver {
  late Future<(Uint8List, Object?)> _contenuto = _leggi();
  String _sotto = '';

  // lente: PDF e foto si ingrandiscono davvero, fogli e testi con caratteri più grandi
  final _pdf = PdfViewerController();
  final _foto = TransformationController();
  Size _area = Size.zero;
  double _scala = 1;
  DateTime? _modificato;

  Documento get d => widget.doc;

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

  /// Tornando da un'altra app il documento può essere cambiato: si rilegge.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed) return;
    final f = archivio.fileDi(d);
    if (f.existsSync() && f.lastModifiedSync() != _modificato) setState(() => _contenuto = _leggi());
  }

  Future<(Uint8List, Object?)> _leggi() async {
    final f = archivio.fileDi(d);
    _modificato = f.lastModifiedSync();
    final b = await f.readAsBytes();
    final daLeggere = d.estensione != 'xls' && d.estensione != 'doc' && (d.tipo == TipoDoc.excel || d.tipo == TipoDoc.word);
    return (b, daLeggere ? await compute(leggiDocumento, (d.estensione, b)) : null);
  }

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
        return _Fogli(letto, scala: _scala);
      case TipoDoc.word when letto is String:
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(14, 14, 14, 24 + MediaQuery.of(context).padding.bottom),
          child: CardTk(
            child: SizedBox(
              width: double.infinity,
              child: SelectableText(letto.isEmpty ? 'Il documento è vuoto' : letto,
                  style: TextStyle(color: navy, fontSize: 15.5 * _scala, height: 1.5)),
            ),
          ),
        );
      default:
        return _NonSiVede(d, 'Questo tipo di file non si vede qui');
    }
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
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [
          Testata(
            titolo: d.nome,
            sottotitolo: _sotto,
            indietro: () => Navigator.maybePop(context),
            azioni: [
              AzioneTk(Icons.share_rounded, 'Condividi', () => condividiDocumento(context, d)),
              AzioneTk(Icons.open_in_new_rounded, 'Apri con un\'altra app', () => apriConAltraApp(context, d)),
            ],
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
                                bottom: 18 + MediaQuery.of(context).padding.bottom + (d.tipo == TipoDoc.excel ? 52 : 0),
                                child: Column(children: [
                                  _BottoneLente(Icons.zoom_in_rounded, 'Ingrandisci', () => _lente(true)),
                                  const SizedBox(height: 10),
                                  _BottoneLente(Icons.zoom_out_rounded, 'Rimpicciolisci', () => _lente(false)),
                                ]),
                              ),
                          ]);
                        }),
            ),
          ),
        ]),
      );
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
class _Fogli extends StatefulWidget {
  const _Fogli(this.fogli, {this.scala = 1});
  final List<Foglio> fogli;
  final double scala;

  @override
  State<_Fogli> createState() => _FogliState();
}

class _FogliState extends State<_Fogli> {
  int _n = 0;
  final _orizzontale = ScrollController();

  @override
  void dispose() {
    _orizzontale.dispose();
    super.dispose();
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
    const bordo = BorderSide(color: Color(0xFFDDE3EA));
    Widget cella(String t, double w, {bool numero = false, bool intestazione = false}) => Container(
          width: w,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(
              color: intestazione ? const Color(0xFFEEF2F7) : bianco, border: const Border(right: bordo, bottom: bordo)),
          alignment: numero ? Alignment.centerRight : Alignment.centerLeft,
          child: Text(t,
              style: TextStyle(
                  color: intestazione ? grigio500 : navy, fontSize: 13.5 * widget.scala, fontWeight: intestazione ? FontWeight.w700 : FontWeight.w500)),
        );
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
                padding: EdgeInsets.zero,
                itemCount: f.righe.length,
                itemBuilder: (_, i) => IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    cella('${i + 1}', 44 * widget.scala, intestazione: true),
                    for (var k = 0; k < colonne; k++)
                      if (k < f.righe[i].length)
                        cella(f.righe[i][k], largo[k], numero: eNumero.hasMatch(f.righe[i][k]))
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
