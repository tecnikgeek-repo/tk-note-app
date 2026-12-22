// Scheda lavori dentro una nota: testata del settore, righe con quantità e prezzo, totale, note.
// Più la scelta del settore (primo avvio e Impostazioni) e il modulo per cambiarne i campi.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../app.dart';
import '../dati/conto.dart';
import '../dati/modelli.dart';
import '../dati/scheda.dart';
import '../tema.dart';
import 'accettazione.dart' show LavoriDelMezzo, clienteDi, lavoriPrecedenti, schedaDaAccettazione, schedaLavoriNumero;
import 'comuni.dart';
import 'conto.dart';
import 'scegli_giorno.dart';
import 'stampa.dart';

IconData iconaSettore(String i) => switch (i) {
  'auto' => Icons.directions_car_rounded,
  'moto' => Icons.two_wheeler_rounded,
  'camion' => Icons.local_shipping_rounded,
  'barca' => Icons.directions_boat_rounded,
  'bici' => Icons.pedal_bike_rounded,
  'edilizia' => Icons.foundation_rounded,
  'idraulica' => Icons.plumbing_rounded,
  'elettrico' => Icons.electrical_services_rounded,
  'clima' => Icons.ac_unit_rounded,
  'pittura' => Icons.format_paint_rounded,
  'falegname' => Icons.carpenter_rounded,
  'verde' => Icons.yard_rounded,
  'pulizie' => Icons.cleaning_services_rounded,
  'pc' => Icons.computer_rounded,
  'telefono' => Icons.smartphone_rounded,
  'elettrodomestico' => Icons.kitchen_rounded,
  'spesa' => Icons.shopping_basket_rounded,
  'cibo' => Icons.restaurant_rounded,
  'estetica' => Icons.content_cut_rounded,
  'animali' => Icons.pets_rounded,
  'noleggio' => Icons.key_rounded,
  _ => Icons.handyman_rounded,
};

List<Modello> get modelli => tuttiIModelli(Modello.leggi(impostazioni.modelliPersonali));

Modello? get modelloScelto {
  final id = impostazioni.settore;
  if (id.isEmpty) return null;
  return modelli.where((m) => m.id == id).firstOrNull ?? modelli.first;
}

/// Salva un modello cambiato o nuovo tra quelli dell'utente (stesso id = sostituito).
Future<void> salvaModello(Modello m) async {
  final l = Modello.leggi(impostazioni.modelliPersonali)..removeWhere((x) => x.id == m.id);
  l.add(m);
  await impostazioni.impostaModelliPersonali(Modello.scrivi(l));
}

/// Torna come era il settore già pronto (toglie le modifiche dell'utente) o elimina quello creato.
Future<void> togliModello(String id) async {
  final l = Modello.leggi(impostazioni.modelliPersonali)..removeWhere((x) => x.id == id);
  await impostazioni.impostaModelliPersonali(Modello.scrivi(l));
}

/// «Di cosa ti occupi?»: il settore dà i campi già pronti alle schede lavori. Null = chiuso senza scegliere.
Future<Modello?> scegliSettore(BuildContext context, {bool primoAvvio = false}) async {
  final l = modelli;
  final s = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: bianco,
    showDragHandle: true,
    isScrollControlled: true,
    isDismissible: !primoAvvio,
    constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .88),
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text(
              'Di cosa ti occupi?',
              style: TextStyle(color: navy, fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'Le schede lavori nascono con i campi giusti per il tuo lavoro (per l\'officina: targa, km, ricambi). '
              'Puoi cambiarli e aggiungerne quando vuoi.',
              textAlign: TextAlign.center,
              style: TextStyle(color: grigio500, fontSize: 13.5, height: 1.35),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final m in l)
                  ListTile(
                    leading: Icon(iconaSettore(m.icona), color: m.id == impostazioni.settore ? accento : grigio500),
                    title: Text(m.settore, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      [m.nomeScheda, ...m.campi].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: grigio500),
                    ),
                    trailing: m.id == impostazioni.settore ? const Icon(Icons.check_rounded, color: accento) : null,
                    onTap: () => Navigator.pop(c, m.id),
                  ),
                ListTile(
                  leading: const Icon(Icons.add_circle_outline_rounded, color: accento),
                  title: const Text(
                    'Il mio settore non c\'è: lo creo io',
                    style: TextStyle(color: accentoScuro, fontWeight: FontWeight.w700),
                  ),
                  onTap: () => Navigator.pop(c, '+'),
                ),
                if (primoAvvio)
                  ListTile(
                    leading: const Icon(Icons.skip_next_rounded, color: grigio500),
                    title: const Text(
                      'Salta (scheda generica)',
                      style: TextStyle(color: grigio500, fontWeight: FontWeight.w600),
                    ),
                    onTap: () => Navigator.pop(c, 'generico'),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ],
      ),
    ),
  );
  if (s == null || !context.mounted) return null;
  if (s == '+') {
    final nuovo = Modello(
      id: 'mio-${DateTime.now().millisecondsSinceEpoch}',
      settore: '',
      nomeScheda: 'Scheda lavori',
      campi: ['Oggetto'],
      colonne: ['Descrizione'],
    );
    final m = await vai<Modello>(context, SchermataModello(nuovo, nuovo: true));
    if (m == null) return null;
    await impostazioni.impostaSettore(m.id);
    return m;
  }
  await impostazioni.impostaSettore(s);
  return modelloScelto;
}

/// Il modello per una scheda nuova: quello del settore scelto (chiedendolo la prima volta) o, se l'utente ha delle
/// schede preferite, quella che sceglie.
Future<Modello?> modelloPerNuova(BuildContext context) async {
  final base = modelloScelto ?? await scegliSettore(context);
  final mie = archivio.preferite;
  if (base == null || mie.isEmpty || !context.mounted) return base;
  final id = await scegli<String>(context, 'Quale scheda?', [
    for (final m in mie) (m.id, Icons.star_rounded, m.nomeScheda),
    ('', iconaSettore(base.icona), '${base.nomeScheda} (campi del settore)'),
  ]);
  return id == null ? null : mie.where((m) => m.id == id).firstOrNull ?? base;
}

/// Come chiamare le schede nei menu: col nome del settore o, quando c'è da scegliere, in generale.
String get nomeSchede =>
    archivio.preferite.isEmpty ? modelloScelto?.nomeScheda ?? 'Scheda lavori' : 'Scheda lavori';

// ───────────────────────── pannello della scheda ─────────────────────────

/// Il nome del PDF: con il numero («Accettazione n. 12 AB123CD.pdf») resta lo stesso anche se si corregge, così
/// il PDF si sovrascrive; senza numero, nome, oggetto e data come prima.
String nomeFileScheda(Scheda s) {
  final pezzi =
      (s.numero.trim().isNotEmpty
              ? [s.titolo, s.oggetto]
              : [s.nome, s.oggetto, giornoScritto(s.data).replaceAll('/', '-')])
          .where((p) => p.trim().isNotEmpty);
  return '${pezzi.join(' ').replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim()}.pdf';
}

/// Salva il PDF della scheda nella sua cartella (anche una sottocartella del cliente), intestato al cliente: se c'è già
/// (stesso nome) si sovrascrive. True = aggiornato.
Future<bool> salvaPdfScheda(Nota n, Scheda s) async {
  final dove = archivio.cartella(n.cartella);
  if (dove == null) return false;
  final c = clienteDi(n.cartella) ?? dove;
  final pdf = await pdfDaScheda(s, cliente: c.nome, contatti: [c.telefono, c.email, c.indirizzo]);
  final nome = nomeFileScheda(s);
  final uguale = archivio.documentiIn(dove.id).where((d) => d.nome.toLowerCase() == nome.toLowerCase()).firstOrNull;
  if (uguale != null) {
    await archivio.sostituisciDocumento(uguale, Stream.value(pdf));
  } else {
    await archivio.aggiungiDocumento(dove.id, nome, Stream.value(pdf));
  }
  return uguale != null;
}

class PannelloScheda extends StatefulWidget {
  const PannelloScheda(this.scheda, {super.key, required this.nota, required this.colore, required this.cambiato});

  final Scheda scheda;
  final Nota nota;
  final Color colore;
  final VoidCallback cambiato;

  @override
  State<PannelloScheda> createState() => _PannelloSchedaState();
}

class _Riga {
  _Riga(this.r, int colonne)
    : testi = [for (var i = 0; i < colonne; i++) TextEditingController(text: i < r.testi.length ? r.testi[i] : '')],
      quantita = TextEditingController(text: r.quantita),
      prezzo = TextEditingController(text: importoNelCampo(r.prezzo)),
      sconto = TextEditingController(text: r.sconto > 0 ? numeroScritto(r.sconto) : ''),
      iva = TextEditingController(text: r.iva > 0 ? numeroScritto(r.iva) : '');
  final RigaScheda r;
  final List<TextEditingController> testi;
  final TextEditingController quantita, prezzo, sconto, iva;
  String? errore;

  void chiudi() {
    for (final t in testi) {
      t.dispose();
    }
    quantita.dispose();
    prezzo.dispose();
    sconto.dispose();
    iva.dispose();
  }
}

class _PannelloSchedaState extends State<PannelloScheda> {
  Scheda get s => widget.scheda;
  late List<TextEditingController> _campi = _nuoviCampi();
  late List<_Riga> _righe = _nuoveRighe();
  late final _note = TextEditingController(text: s.note);

  List<TextEditingController> _nuoviCampi() => [for (final c in s.campi) TextEditingController(text: c.valore)];
  List<_Riga> _nuoveRighe() => [for (final r in s.righe) _Riga(r, s.colonne.length)];

  @override
  void dispose() {
    for (final c in _campi) {
      c.dispose();
    }
    for (final r in _righe) {
      r.chiudi();
    }
    _note.dispose();
    super.dispose();
  }

  void _cambiato() {
    setState(() {});
    widget.cambiato();
  }

  Future<void> _data() async {
    final o = DateTime.now();
    final g = await scegliGiorno(context, iniziale: s.data, primo: DateTime(o.year - 30), ultimo: DateTime(o.year + 5));
    if (g == null || !mounted) return;
    s.data = DateTime(g.year, g.month, g.day);
    _cambiato();
  }

  void _aggiungiRiga() {
    final r = RigaScheda.nuova(s.colonne.length);
    s.righe.add(r);
    _righe.add(_Riga(r, s.colonne.length));
    _cambiato();
  }

  Future<void> _togliRiga(_Riga r) async {
    if (!r.r.vuota &&
        !await conferma(
          context,
          'Togliere questa riga?',
          r.r.testi.where((t) => t.trim().isNotEmpty).join(' — '),
          si: 'Togli',
        )) {
      return;
    }
    s.righe.remove(r.r);
    _righe.remove(r);
    if (s.righe.isEmpty) {
      final nuova = RigaScheda.nuova(s.colonne.length);
      s.righe.add(nuova);
      _righe.add(_Riga(nuova, s.colonne.length));
    }
    _cambiato();
    WidgetsBinding.instance.addPostFrameCallback((_) => r.chiudi());
  }

  // il cliente anche dalle sue sottocartelle (es. «Manutenzione veicolo»)
  Cartella? get _cartellaCliente => clienteDi(widget.nota.cartella) ?? archivio.cartella(widget.nota.cartella);

  String get _cliente => _cartellaCliente?.nome ?? '';

  List<String> get _contatti {
    final c = _cartellaCliente;
    return c == null ? const [] : [c.telefono, c.email, c.indirizzo];
  }

  String get _nomeFile => nomeFileScheda(s);

  Future<void> _stampa() async {
    try {
      final pdf = await pdfDaScheda(s, cliente: _cliente, contatti: _contatti);
      await Printing.layoutPdf(onLayout: (_) async => pdf, name: _nomeFile);
    } catch (e) {
      if (mounted) avviso(context, fraseErrore('Non sono riuscito a preparare la stampa.', e));
    }
  }

  Future<void> _manda() async {
    final scelta = await scegli<String>(context, 'Manda la scheda', [
      ('pdf', Icons.picture_as_pdf_rounded, 'Come PDF (WhatsApp, email…)'),
      ('testo', Icons.chat_rounded, 'Come messaggio di testo'),
      if (widget.nota.cartella != null) ('salva', Icons.save_alt_rounded, 'Salva il PDF nella cartella del cliente'),
    ]);
    if (scelta == null || !mounted) return;
    try {
      if (scelta == 'testo') {
        await SharePlus.instance.share(ShareParams(text: s.riepilogo(_cliente)));
        return;
      }
      if (scelta == 'salva') {
        // la stessa scheda salvata di nuovo: il PDF di prima si aggiorna, non se ne aggiunge un altro
        final aggiornato = await salvaPdfScheda(widget.nota, s);
        if (mounted) {
          avviso(
            context,
            'PDF ${aggiornato ? 'aggiornato' : 'salvato'} nella cartella di ${_cliente.isEmpty ? 'questo cliente' : _cliente}',
          );
        }
        return;
      }
      final pdf = await pdfDaScheda(s, cliente: _cliente, contatti: _contatti);
      final dir = await getTemporaryDirectory();
      final f = await File('${dir.path}/schede/$_nomeFile').create(recursive: true);
      await f.writeAsBytes(pdf);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(f.path, mimeType: 'application/pdf')],
          text: s.nome,
        ),
      );
    } catch (e) {
      if (mounted) avviso(context, fraseErrore('Non sono riuscito a preparare la scheda.', e));
    }
  }

  Future<void> _creaConto() async {
    if (s.totale <= 0) {
      avviso(context, 'Prima scrivi i prezzi: il conto parte dal totale della scheda.');
      return;
    }
    final titolo = [s.nome, s.oggetto, 'del ${giornoScritto(s.data)}'].where((p) => p.trim().isNotEmpty).join(' ');
    final gia = widget.nota.cartella == null
        ? null
        : archivio.noteIn(widget.nota.cartella!).where((n) => n.conto && n.titolo.trim() == titolo).firstOrNull;
    if (gia != null) {
      if (!await conferma(
        context,
        'C\'è già il conto di questa scheda',
        'Aggiorno l\'importo a ${euro(s.totale)}?',
        si: 'Aggiorna',
        pericolo: false,
      )) {
        return;
      }
      final c = Conto.daTesto(gia.testo)..importo = s.totale;
      gia.testo = c.testo;
      await archivio.salvaNota(gia);
    } else {
      await archivio.salvaNota(
        Nota(
          conto: true,
          cartella: widget.nota.cartella,
          titolo: titolo,
          colore: widget.nota.colore,
          testo: Conto(importo: s.totale).testo,
        ),
      );
    }
    if (mounted) {
      avviso(context, 'Conto da incassare di ${euro(s.totale)} ${gia == null ? 'creato' : 'aggiornato'} nella cartella');
    }
  }

  /// Cambia i campi e le colonne di questa scheda (e, se si vuole, del settore).
  Future<void> _cambiaCampi() async {
    final base = Modello(
      id: modelloScelto?.id ?? 'generico',
      settore: modelloScelto?.settore ?? 'Generico',
      nomeScheda: s.nome,
      campi: [for (final c in s.campi) c.nome],
      colonne: [...s.colonne],
      quantita: s.nomeQuantita,
      icona: modelloScelto?.icona ?? 'lavoro',
    );
    final m = await vai<Modello>(context, SchermataModello(base, perScheda: true));
    if (m == null || !mounted) return;
    // i valori seguono il loro campo per nome; quelli dei campi tolti restano nelle note, mai persi
    final vecchi = {for (final c in s.campi) c.nome: c.valore};
    final persi = <String>[
      for (final c in s.campi)
        if (!m.campi.contains(c.nome) && c.valore.trim().isNotEmpty) '${c.nome}: ${c.valore.trim()}',
    ];
    final vecchieColonne = s.colonne;
    for (final r in s.righe) {
      r.testi = [
        for (final nome in m.colonne)
          vecchieColonne.contains(nome) && vecchieColonne.indexOf(nome) < r.testi.length
              ? r.testi[vecchieColonne.indexOf(nome)]
              : '',
      ];
    }
    s
      ..nome = m.nomeScheda
      ..campi = [for (final nome in m.campi) Campo(nome, vecchi[nome] ?? '')]
      ..colonne = [...m.colonne]
      ..nomeQuantita = m.quantita;
    if (persi.isNotEmpty) s.note = [s.note.trim(), ...persi].where((x) => x.isNotEmpty).join('\n');
    for (final c in _campi) {
      c.dispose();
    }
    for (final r in _righe) {
      r.chiudi();
    }
    _campi = _nuoviCampi();
    _righe = _nuoveRighe();
    _note.text = s.note;
    _cambiato();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 6),
        CardTk(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.titolo.toUpperCase(),
                      style: TextStyle(
                        color: widget.colore,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: .7,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _cambiaCampi,
                    icon: const Icon(Icons.tune_rounded, size: 18),
                    label: const Text('Campi'),
                    style: TextButton.styleFrom(foregroundColor: grigio500, visualDensity: VisualDensity.compact),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _data,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Data del lavoro',
                    prefixIcon: Icon(Icons.event_rounded),
                  ),
                  child: Text(
                    giornoScritto(s.data),
                    style: const TextStyle(color: navy, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              for (final (i, c) in s.campi.indexed) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _campi[i],
                  textCapitalization: c.nome.toLowerCase().contains('targa')
                      ? TextCapitalization.characters
                      : TextCapitalization.sentences,
                  keyboardType:
                      RegExp(r'^(km|ore|ore motore|peso|persone|chilometri)$', caseSensitive: false).hasMatch(c.nome)
                      ? TextInputType.number
                      : TextInputType.text,
                  textInputAction: TextInputAction.next,
                  onChanged: (t) {
                    c.valore = t;
                    _cambiato(); // con un'altra targa cambiano anche i lavori già fatti
                  },
                  decoration: InputDecoration(labelText: c.nome),
                ),
              ],
            ],
          ),
        ),
        // i lavori già fatti sulla stessa vettura: si vedono mentre si scrive la manutenzione
        if (lavoriPrecedenti(widget.nota, s) case final l when l.isNotEmpty) ...[
          const SizedBox(height: 12),
          CardTk(child: LavoriDelMezzo.elenco(l)),
        ],
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              const TitoloSezione('Righe'),
              const Spacer(),
              TitoloSezione('${s.righe.where((r) => !r.vuota).length}'),
            ],
          ),
        ),
        const SizedBox(height: 8),
        for (final r in _righe) ...[_cartaRiga(r), const SizedBox(height: 10)],
        BottoneTk(testo: 'Aggiungi una riga', icona: Icons.add_rounded, chiaro: true, onTap: _aggiungiRiga),
        const SizedBox(height: 14),
        CardTk(
          child: Column(
            children: [
              // con l'IVA: prima l'imponibile e l'IVA, poi il totale da pagare
              if (s.iva > 0) ...[
                _rigaConto('Imponibile', s.imponibile),
                _rigaConto('IVA', s.iva),
                const Divider(height: 18),
              ],
              Row(
            children: [
              const Text(
                'TOTALE',
                style: TextStyle(color: grigio500, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .6),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    euro(s.totale),
                    style: const TextStyle(color: navy, fontSize: 28, fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ],
          ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        CardTk(
          child: TextField(
            controller: _note,
            maxLines: null,
            minLines: 2,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (t) {
              s.note = t;
              widget.cambiato();
            },
            decoration: InputDecoration(
              labelText: s.accettazione ? 'Problema riferito dal cliente' : 'Note (garanzia, prossimo controllo…)',
              alignLabelWithHint: true,
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (s.accettazione && widget.nota.cartella != null) ...[
          BottoneTk(
            testo: schedaLavoriNumero(widget.nota.cartella, s.numero) == null
                ? 'Crea la scheda dei lavori'
                : 'Apri la scheda dei lavori',
            icona: Icons.build_rounded,
            onTap: () async {
              await schedaDaAccettazione(context, widget.nota);
              if (mounted) setState(() {});
            },
          ),
          const SizedBox(height: 10),
        ],
        BottoneTk(testo: 'Manda al cliente', icona: Icons.share_rounded, onTap: _manda),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: BottoneTk(testo: 'Stampa', icona: Icons.print_rounded, chiaro: true, onTap: _stampa),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: BottoneTk(
                testo: 'Crea il conto',
                icona: Icons.receipt_long_rounded,
                chiaro: true,
                onTap: _creaConto,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _rigaConto(String nome, int c) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Text(nome, style: const TextStyle(color: grigio500, fontSize: 14, fontWeight: FontWeight.w700)),
        const Spacer(),
        Text(euro(c), style: const TextStyle(color: navy, fontSize: 15, fontWeight: FontWeight.w800)),
      ],
    ),
  );

  Widget _cartaRiga(_Riga r) {
    InputDecoration dec(String l, {String? errore}) => InputDecoration(labelText: l, isDense: true, errorText: errore);
    Widget campo(int k) => TextField(
      controller: r.testi[k],
      maxLines: null,
      textCapitalization: s.colonne[k].toLowerCase() == 'codice'
          ? TextCapitalization.characters
          : TextCapitalization.sentences,
      onChanged: (t) {
        while (r.r.testi.length < s.colonne.length) {
          r.r.testi.add('');
        }
        r.r.testi[k] = t;
        widget.cambiato();
      },
      decoration: dec(s.colonne[k]),
    );
    // tutta la larghezza della carta per i campi: sui telefoni stretti il prezzo non si taglia
    return CardTk(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: campo(0)),
              IconButton(
                tooltip: 'Togli la riga',
                onPressed: () => _togliRiga(r),
                icon: const Icon(Icons.close_rounded, color: grigio400, size: 20),
              ),
            ],
          ),
          for (var k = 1; k < s.colonne.length; k++) ...[const SizedBox(height: 8), campo(k)],
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: TextField(
                  controller: r.quantita,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (t) {
                    r.r.quantita = t.trim().isEmpty ? '1' : t.trim();
                    _cambiato();
                  },
                  decoration: dec(s.nomeQuantita),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: TextField(
                  controller: r.prezzo,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (t) {
                    final v = t.trim().isEmpty ? 0 : centesimiDa(t);
                    r.errore = v == null ? 'Solo il prezzo, es. 12,50' : null;
                    if (v != null) r.r.prezzo = v;
                    _cambiato();
                  },
                  decoration: dec('Prezzo €', errore: r.errore),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // sconto e IVA in percentuale; vuoto = niente
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: r.sconto,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (t) {
                    r.r.sconto = (numeroDa(t) ?? 0).clamp(0, 100).toDouble();
                    _cambiato();
                  },
                  decoration: dec('Sconto %'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: r.iva,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (t) {
                    r.r.iva = (numeroDa(t) ?? 0).clamp(0, 100).toDouble();
                    _cambiato();
                  },
                  decoration: dec('IVA %'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Spacer(),
              const Text(
                'IMPORTO  ',
                style: TextStyle(color: grigio500, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .6),
              ),
              Text(
                euro(r.r.importo),
                style: const TextStyle(color: navy, fontSize: 15, fontWeight: FontWeight.w800),
              ),
              if (r.r.iva > 0)
                Text(
                  '  + IVA ${euro(r.r.importoIva)}',
                  style: const TextStyle(color: grigio500, fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── campi del settore ─────────────────────────

/// Nome della scheda, campi della testata, colonne delle righe, nome della quantità.
/// [perScheda]: si cambia la scheda aperta, con la possibilità di salvarlo anche per le prossime o fra le preferite.
/// [preferita]: si cambia o si crea una scheda preferita.
class SchermataModello extends StatefulWidget {
  const SchermataModello(this.modello, {super.key, this.nuovo = false, this.perScheda = false, this.preferita = false});

  final Modello modello;
  final bool nuovo, perScheda, preferita;

  @override
  State<SchermataModello> createState() => _SchermataModelloState();
}

class _SchermataModelloState extends State<SchermataModello> {
  late final Modello m = widget.modello.copia();
  late final _settore = TextEditingController(text: m.settore);
  late final _scheda = TextEditingController(text: m.nomeScheda);
  late final _quantita = TextEditingController(text: m.quantita);
  bool _ancheProssime = false, _fraPreferite = false;

  @override
  void dispose() {
    _settore.dispose();
    _scheda.dispose();
    _quantita.dispose();
    super.dispose();
  }

  Future<String?> _nome(String titolo, [String attuale = '']) async {
    final c = TextEditingController(text: attuale);
    final r = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: bianco,
        title: Text(
          titolo,
          style: const TextStyle(color: navy, fontWeight: FontWeight.w800),
        ),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (t) => Navigator.pop(d, t),
          decoration: const InputDecoration(labelText: 'Nome'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Annulla')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: accento, foregroundColor: bianco),
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Salva'),
          ),
        ],
      ),
    );
    c.dispose();
    final t = r?.replaceAll(RegExp(r'[:|•\n]'), ' ').trim();
    return t == null || t.isEmpty ? null : t;
  }

  Future<void> _salva() async {
    String pulito(TextEditingController c) => c.text.replaceAll(RegExp(r'[:|•\n]'), ' ').trim();
    if (widget.preferita && pulito(_scheda).isEmpty) {
      avviso(context, 'Scrivi il nome della scheda, es. Manutenzione auto.');
      return;
    }
    m
      ..settore = _settore.text.trim().isEmpty ? _scheda.text.trim() : _settore.text.trim()
      ..nomeScheda = pulito(_scheda).isEmpty ? 'Scheda lavori' : pulito(_scheda)
      ..quantita = pulito(_quantita).isEmpty ? 'Quantità' : pulito(_quantita);
    if (m.colonne.isEmpty) m.colonne.add('Descrizione');
    if (widget.preferita) {
      await archivio.salvaPreferita(m);
    } else if (!widget.perScheda || _ancheProssime) {
      await salvaModello(m);
    }
    if (_fraPreferite) {
      await archivio.salvaPreferita(m.copia(id: ''));
      if (mounted) avviso(context, '«${m.nomeScheda}» è fra le preferite: la trovi quando aggiungi una scheda');
    }
    if (mounted) Navigator.pop(context, m);
  }

  Widget _elenco(String titolo, String spiegazione, List<String> l, String aggiungi) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(padding: const EdgeInsets.fromLTRB(4, 18, 4, 4), child: TitoloSezione(titolo)),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(spiegazione, style: const TextStyle(color: grigio500, fontSize: 13, height: 1.35)),
      ),
      CardTk(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            for (final (i, nome) in l.indexed)
              ListTile(
                dense: true,
                title: Text(
                  nome,
                  style: const TextStyle(color: navy, fontWeight: FontWeight.w700, fontSize: 15),
                ),
                onTap: () async {
                  final n = await _nome('Cambia il nome', nome);
                  if (n != null) setState(() => l[i] = n);
                },
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Più su',
                      onPressed: i == 0 ? null : () => setState(() => l.insert(i - 1, l.removeAt(i))),
                      icon: const Icon(Icons.arrow_upward_rounded, size: 19),
                    ),
                    IconButton(
                      tooltip: 'Togli',
                      onPressed: () => setState(() => l.removeAt(i)),
                      icon: const Icon(Icons.delete_outline_rounded, size: 19, color: rosso),
                    ),
                  ],
                ),
              ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.add_rounded, color: accento),
              title: Text(
                aggiungi,
                style: const TextStyle(color: accentoScuro, fontWeight: FontWeight.w700),
              ),
              onTap: () async {
                final n = await _nome(aggiungi);
                if (n != null && !l.contains(n)) setState(() => l.add(n));
              },
            ),
          ],
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: grigio50,
    body: Column(
      children: [
        Testata(
          titolo: widget.preferita
              ? (widget.nuovo ? 'Nuova preferita' : 'Scheda preferita')
              : widget.nuovo
              ? 'Nuovo settore'
              : (widget.perScheda ? 'Campi della scheda' : 'Campi del settore'),
          logo: false,
          indietro: () => Navigator.maybePop(context),
          azioni: [AzioneTk(Icons.check_rounded, 'Salva', _salva)],
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 30 + MediaQuery.of(context).padding.bottom),
            children: [
              CardTk(
                child: Column(
                  children: [
                    if (!widget.perScheda && !widget.preferita) ...[
                      TextField(
                        controller: _settore,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(labelText: 'Settore (es. Officina, Edilizia)'),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: _scheda,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(labelText: 'Nome della scheda (es. Manutenzione auto)'),
                    ),
                  ],
                ),
              ),
              _elenco(
                'Campi in alto',
                'Quello che scrivi una volta per lavoro: targa, km, indirizzo, dispositivo…',
                m.campi,
                'Aggiungi un campo',
              ),
              _elenco(
                'Colonne delle righe',
                'Le colonne di ogni riga, prima di quantità e prezzo: codice, descrizione…',
                m.colonne,
                'Aggiungi una colonna',
              ),
              Padding(padding: const EdgeInsets.fromLTRB(4, 18, 4, 8), child: const TitoloSezione('Quantità')),
              CardTk(
                child: TextField(
                  controller: _quantita,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Come si chiama (Quantità, Ore, Mq, Giorni…)'),
                ),
              ),
              if (widget.perScheda) ...[
                const SizedBox(height: 14),
                CardTk(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Column(
                    children: [
                      SwitchListTile(
                        value: _fraPreferite,
                        activeThumbColor: accento,
                        onChanged: (v) => setState(() => _fraPreferite = v),
                        title: const Text(
                          'Salvala fra le schede preferite',
                          style: TextStyle(color: navy, fontWeight: FontWeight.w700),
                        ),
                        subtitle: const Text(
                          'Con il nome scritto in alto: la scegli quando aggiungi una scheda. '
                          'Se c\'è già una preferita con questo nome, si aggiorna.',
                          style: TextStyle(color: grigio500, fontSize: 12.5, height: 1.35),
                        ),
                      ),
                      SwitchListTile(
                        value: _ancheProssime,
                        activeThumbColor: accento,
                        onChanged: (v) => setState(() => _ancheProssime = v),
                        title: const Text(
                          'Usali come campi del settore',
                          style: TextStyle(color: navy, fontWeight: FontWeight.w700),
                        ),
                        subtitle: const Text(
                          'Valgono per le prossime schede quando non scegli una preferita.',
                          style: TextStyle(color: grigio500, fontSize: 12.5, height: 1.35),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              BottoneTk(testo: 'Salva', icona: Icons.check_rounded, onTap: _salva),
            ],
          ),
        ),
      ],
    ),
  );
}

// ───────────────────────── schede preferite ─────────────────────────

/// Le schede salvate dall'utente col nome che vuole lui («Manutenzione auto», «Manutenzione attrezzatura»…).
class SchermataPreferite extends StatelessWidget {
  const SchermataPreferite({super.key});

  Future<void> _nuova(BuildContext context) async {
    // si parte dai campi del settore: di solito ne cambiano pochi
    final m = (modelloScelto ?? modelli.first).copia(id: '')..nomeScheda = '';
    await vai(context, SchermataModello(m, nuovo: true, preferita: true));
  }

  Future<void> _elimina(BuildContext context, Modello m) async {
    if (await conferma(context, 'Eliminare «${m.nomeScheda}»?', 'Le schede già fatte restano come sono.', si: 'Elimina')) {
      await archivio.eliminaPreferita(m.id);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: archivio,
    builder: (context, _) {
      final l = archivio.preferite;
      return Scaffold(
        backgroundColor: grigio50,
        body: Column(
          children: [
            Testata(
              titolo: 'Schede preferite',
              logo: false,
              indietro: () => Navigator.maybePop(context),
              azioni: [AzioneTk(Icons.add_rounded, 'Aggiungi', () => _nuova(context))],
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(16, 14, 16, 30 + MediaQuery.of(context).padding.bottom),
                children: [
                  if (l.isEmpty)
                    const StatoVuoto(
                      Icons.star_rounded,
                      'Le tue schede, con il nome che vuoi',
                      'Salva i campi che usi di più, per esempio «Manutenzione auto» e «Manutenzione attrezzatura»: '
                          'li scegli quando aggiungi una scheda, senza rifarli ogni volta',
                    ),
                  for (final m in l)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: CardTk(
                        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                        onTap: () => vai(context, SchermataModello(m, preferita: true)),
                        child: Row(
                          children: [
                            const IconaRiga(Icons.star_rounded, accento),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.nomeScheda,
                                    style: const TextStyle(color: navy, fontSize: 15, fontWeight: FontWeight.w800),
                                  ),
                                  Text(
                                    [...m.campi, ...m.colonne].join(' · '),
                                    style: const TextStyle(color: grigio500, fontSize: 12.5, height: 1.35),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Elimina',
                              onPressed: () => _elimina(context, m),
                              icon: const Icon(Icons.delete_outline_rounded, size: 20, color: rosso),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  BottoneTk(
                    testo: 'Aggiungi una scheda preferita',
                    icona: Icons.add_rounded,
                    chiaro: l.isNotEmpty,
                    onTap: () => _nuova(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}
