// Accettazione: arriva un cliente (in officina: arriva una vettura). Si scrivono qui i suoi dati, quelli del
// veicolo (o dell'oggetto, secondo il settore) e i lavori richiesti; al salvataggio nasce, o si aggiorna, la
// cartella del cliente con i suoi dati, e dentro c'è la scheda «Accettazione» pronta da stampare e firmare.
// Il cliente passa da solo in tk-clienti con la rubrica della coppia (dati compresi).
// Ogni accettazione ha il suo numero: uno nuovo = un'accettazione (e un PDF) in più; lo stesso numero = la stessa
// accettazione corretta, il PDF si sovrascrive. Dall'accettazione nasce la scheda dei lavori, con lo stesso numero.
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../app.dart';
import '../dati/campi_cliente.dart';
import '../dati/conto.dart' show euro, giornoScritto;
import '../dati/coppia.dart';
import '../dati/modelli.dart';
import '../dati/promemoria.dart' show prossima;
import '../dati/scadenze.dart';
import '../dati/scheda.dart';
import '../tema.dart';
import 'cartella.dart' show pulsanteAggiungi;
import 'nota.dart';
import 'scegli_giorno.dart';
import 'scheda.dart';
import 'stampa.dart' show pdfStorico;

/// I nomi dei dati del cliente proposti: quelli del settore (per l'officina Targa, Modello, Km).
List<String> nomiDatiCliente() => modelloScelto?.campi ?? const [];

/// I dati di un cliente da mostrare nel modulo: i suoi, più quelli del settore che non ha ancora.
List<Campo> campiDaMostrare(String campi) {
  final l = leggiCampi(campi);
  for (final n in nomiDatiCliente()) {
    if (!l.any((c) => c.nome.toLowerCase().trim() == n.toLowerCase().trim())) l.add(Campo(n));
  }
  return l;
}

/// I dati del cliente da compilare: un campo per ogni dato, «Aggiungi un dato», nome cambiato o tolto con il
/// tocco lungo. Lavora sulla lista che riceve.
class EditorCampi extends StatefulWidget {
  const EditorCampi(this.campi, {super.key});

  final List<Campo> campi;

  @override
  State<EditorCampi> createState() => _EditorCampiState();
}

class _EditorCampiState extends State<EditorCampi> {
  final _testi = <Campo, TextEditingController>{};

  TextEditingController _testo(Campo c) => _testi.putIfAbsent(c, () {
    final t = TextEditingController(text: c.valore);
    t.addListener(() => c.valore = t.text);
    return t;
  });

  @override
  void dispose() {
    for (final t in _testi.values) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _aggiungi() async {
    final n = await chiediTesto(
      context,
      'Nuovo dato del cliente',
      suggerimento: 'es. Telaio, Colore, Matricola',
      ok: 'Aggiungi',
    );
    if (n == null || n.trim().isEmpty || !mounted) return;
    setState(() => widget.campi.add(Campo(n.trim().replaceAll(':', ' '))));
  }

  Future<void> _cambia(Campo c) async {
    final s = await scegli<String>(context, c.nome, [
      ('nome', Icons.edit_rounded, 'Cambia il nome'),
      ('togli', Icons.delete_rounded, 'Togli questo dato'),
    ]);
    if (s == null || !mounted) return;
    if (s == 'togli') {
      setState(() => widget.campi.remove(c));
      return;
    }
    final n = await chiediTesto(context, 'Nome del dato', iniziale: c.nome);
    if (n == null || n.trim().isEmpty || !mounted) return;
    setState(() => c.nome = n.trim().replaceAll(':', ' '));
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final c in widget.campi)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: TextField(
            controller: _testo(c),
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: c.nome,
              prefixIcon: const Icon(Icons.label_rounded),
              suffixIcon: IconButton(
                tooltip: 'Cambia o togli',
                icon: const Icon(Icons.more_vert_rounded),
                onPressed: () => _cambia(c),
              ),
            ),
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: _aggiungi,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Aggiungi un dato'),
        ),
      ),
    ],
  );
}

/// Salva le scadenze della vettura come note con il promemoria nella cartella del cliente.
Future<void> salvaScadenze(int cartella, List<Campo> mezzo, List<Scadenza> scadenze) async {
  final (salva, togli) = notePerScadenze(scadenze, cartella, mezzo, colore: impostazioni.coloreNuove);
  for (final n in salva) {
    await archivio.salvaNota(n);
  }
  for (final n in togli) {
    await archivio.cestina(n);
  }
}

/// La vettura esce dall'archivio del cliente: le sue scadenze non devono più suonare.
Future<void> togliScadenze(int cartella, List<Campo> mezzo) async {
  for (final s in leggiScadenze(archivio.tutteNote, cartella, targaDi(mezzo))) {
    if (s.nota != null) await archivio.cestina(s.nota!);
  }
}

/// Revisione e bollo: il giorno e ogni quanto. Quel giorno alle 9 arriva la notifica, sul telefono e sul computer.
/// Lavora sulla lista che riceve: si salva con la vettura.
class EditorScadenze extends StatefulWidget {
  const EditorScadenze(this.scadenze, {super.key});

  final List<Scadenza> scadenze;

  @override
  State<EditorScadenze> createState() => _EditorScadenzeState();
}

class _EditorScadenzeState extends State<EditorScadenze> {
  Future<void> _cambia(Scadenza s) async {
    if (s.giorno != null) {
      final x = await scegli<String>(context, s.tipo, [
        ('cambia', Icons.edit_calendar_rounded, 'Cambia la data'),
        ('togli', Icons.event_busy_rounded, 'Togli la scadenza'),
      ]);
      if (x == null || !mounted) return;
      if (x == 'togli') {
        setState(() => s.giorno = null);
        return;
      }
    }
    final ora = DateTime.now();
    final oggi = DateTime(ora.year, ora.month, ora.day);
    final g = await scegliGiorno(context,
        iniziale: s.giorno ?? oggi, primo: DateTime(ora.year - 10), ultimo: DateTime(ora.year + 20));
    if (g == null || !mounted) return;
    final r = await scegli<Ripeti>(
      context,
      'La notifica ti serve…',
      [
        (Ripeti.mai, Icons.looks_one_rounded, 'Solo questa volta'),
        (Ripeti.anno, Icons.repeat_rounded, 'Ogni anno'),
        (Ripeti.dueAnni, Icons.repeat_rounded, 'Ogni 2 anni'),
      ],
      attuale: s.giorno != null ? s.ripeti : (s.tipo == 'Revisione' ? Ripeti.dueAnni : Ripeti.anno),
    );
    if (r == null || !mounted) return;
    if (r == Ripeti.mai && DateTime(g.year, g.month, g.day, oraScadenzaMezzo).isBefore(ora)) {
      avviso(context, 'Questa data è già passata: scegline una più avanti, o fai ripetere la notifica.');
      return;
    }
    final si = await promemoria?.permesso() ?? true;
    if (!mounted) return;
    if (!si) avviso(context, 'Le notifiche sono spente: accendile nelle impostazioni del telefono per sentire l\'avviso.');
    setState(() {
      s.giorno = g;
      s.ripeti = r;
    });
  }

  String _quando(Scadenza s) {
    final g = s.giorno!;
    final inizio = DateTime(g.year, g.month, g.day, oraScadenzaMezzo);
    final p = prossima(inizio, s.ripeti, DateTime.now()) ?? inizio;
    return '${giornoScritto(p)}${s.ripeti == Ripeti.mai ? '' : ' · ${s.ripeti.etichetta.toLowerCase()}'}';
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final s in widget.scadenze)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(s.tipo == 'Bollo' ? Icons.receipt_long_rounded : Icons.fact_check_rounded),
          title: Text('Scadenza ${s.tipo.toLowerCase()}'),
          subtitle: Text(s.giorno == null ? 'Tocca per mettere la data' : _quando(s)),
          trailing: Icon(s.giorno == null ? Icons.add_rounded : Icons.notifications_active_rounded),
          onTap: () => _cambia(s),
        ),
      const Text(
        'Il giorno della scadenza, alle 9, ti arriva la notifica.',
        style: TextStyle(color: grigio500, fontSize: 12),
      ),
    ],
  );
}

/// «Vettura» per l'officina, «Impianto», «Dispositivo»… secondo il settore; «Dati» se il settore non lo dice.
String get titoloMezzo => switch (modelloScelto?.icona) {
  'auto' => 'Vettura',
  'moto' => 'Moto',
  'camion' => 'Mezzo',
  'barca' => 'Barca',
  'bici' => 'Bici',
  'clima' => 'Impianto',
  'pc' || 'telefono' => 'Dispositivo',
  'elettrodomestico' => 'Apparecchio',
  'animali' => 'Animale',
  _ => 'Dati',
};

/// Le schede di quella vettura nella cartella del cliente (la targa fra i loro dati), dalla più recente.
List<(Nota, Scheda)> lavoriSulMezzo(Cartella c, List<Campo> mezzo) {
  final k = chiaveMezzo(mezzo);
  if (k.isEmpty) return const [];
  String norma(String v) => v.toLowerCase().replaceAll(RegExp(r'[\s.\-]'), '');
  return [
    for (final n in archivio.tutteNote)
      if (radiceCliente(n.cartella) == c.id && n.scheda && n.cestinata == 0)
        if (Scheda.daTesto(n.testo) case final s when s.campi.any((x) => norma(x.valore) == k)) (n, s),
  ]..sort((a, b) => b.$2.data.compareTo(a.$2.data));
}

/// Lo storico del cliente: tutte le schede dei lavori (non le accettazioni) della sua cartella e delle sottocartelle,
/// dalla più recente. Quelle nel cestino no.
List<(Nota, Scheda)> lavoriDelCliente(int cliente) => [
  for (final n in archivio.tutteNote)
    if (n.scheda && n.cestinata == 0 && radiceCliente(n.cartella) == cliente)
      if (Scheda.daTesto(n.testo) case final s when !s.accettazione) (n, s),
]..sort((a, b) => b.$2.data.compareTo(a.$2.data));

/// Le accettazioni (anche quelle nel cestino: un numero già usato non si riusa).
List<(Nota, Scheda)> accettazioni() => [
  for (final n in archivio.tutteNote)
    if (n.scheda)
      if (Scheda.daTesto(n.testo) case final s when s.accettazione) (n, s),
];

/// Il numero della prossima accettazione: uno più del più alto usato.
String prossimoNumero() {
  var alto = 0;
  for (final (_, s) in accettazioni()) {
    final v = int.tryParse(s.numero.trim());
    if (v != null && v > alto) alto = v;
  }
  return '${alto + 1}';
}

/// Il cliente di una cartella: lei stessa o la prima cartella cliente sopra di lei (le sottocartelle del cliente,
/// es. «Manutenzione veicolo», valgono come la sua cartella: accettazione, vetture, intestazione dei PDF).
Cartella? clienteDi(int? id) {
  var c = archivio.cartella(id);
  for (var i = 0; c != null && i < 50; i++) {
    if (c.cliente) return c;
    c = archivio.cartella(c.padre);
  }
  return null;
}

/// I clienti per nome, telefono o dati della vettura (targa, modello); senza testo tutti, in ordine alfabetico.
List<Cartella> cercaClienti([String testo = '']) {
  String stretto(String x) => x.toLowerCase().replaceAll(RegExp(r'\s+'), '');
  final t = testo.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' '), k = stretto(testo);
  return [
    for (final c in archivio.tutteCartelle)
      if (c.cliente && c.cestinata == 0 && !archivio.cartellaNascosta(c.id))
        if (t.isEmpty ||
            c.nome.toLowerCase().contains(t) ||
            stretto(c.telefono).contains(k) ||
            leggiMezzi(c.campi).any((m) => m.any((x) => stretto(x.valore).contains(k))))
          c,
  ]..sort((a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()));
}

/// Elenco dei clienti con la ricerca (nome, telefono, targa), per partire dalla prima pagina.
class SchermataScegliCliente extends StatefulWidget {
  const SchermataScegliCliente(this.titolo, {super.key});

  final String titolo;

  @override
  State<SchermataScegliCliente> createState() => _SchermataScegliClienteState();
}

class _SchermataScegliClienteState extends State<SchermataScegliCliente> {
  String _testo = '';

  @override
  Widget build(BuildContext context) {
    final l = cercaClienti(_testo);
    final vettura = titoloMezzo == 'Vettura';
    return Scaffold(
      body: Column(children: [
        TestataSemplice(titolo: widget.titolo, indietro: () => Navigator.maybePop(context)),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 10),
          child: TextField(
            onChanged: (v) => setState(() => _testo = v),
            decoration: InputDecoration(
              labelText: 'Di quale cliente?',
              hintText: vettura ? 'Nome, telefono o targa' : 'Nome o telefono',
              prefixIcon: const Icon(Icons.search_rounded),
            ),
          ),
        ),
        Expanded(
          child: l.isEmpty
              ? const StatoVuoto(Icons.person_search_rounded, 'Nessun cliente trovato', 'Se è nuovo, parti da «Accettazione»')
              : ListView.separated(
                  padding: EdgeInsets.fromLTRB(14, 4, 14, 24 + MediaQuery.of(context).padding.bottom),
                  itemCount: l.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final c = l[i];
                    final mezzi = leggiMezzi(c.campi).map(nomeMezzo).join(', ');
                    return CardTk(
                      onTap: () => Navigator.pop(context, c),
                      child: Row(children: [
                        const Icon(Icons.person_rounded, color: accento),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(c.nome, style: const TextStyle(color: navy, fontSize: 15, fontWeight: FontWeight.w800)),
                            if (mezzi.isNotEmpty || c.telefono.isNotEmpty)
                              Text(mezzi.isNotEmpty ? mezzi : c.telefono,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: grigio500, fontSize: 12.5)),
                          ]),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: grigio500),
                      ]),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

/// La cartella del cliente di una cartella (o lei stessa se non è di un cliente): schede e accettazioni di tutte le
/// sottocartelle del cliente stanno insieme.
int? radiceCliente(int? id) => clienteDi(id)?.id ?? id;

/// L'accettazione con quel numero (fuori dal cestino), se c'è.
(Nota, Scheda)? accettazioneNumero(String numero) => numero.trim().isEmpty
    ? null
    : accettazioni().where((x) => x.$1.cestinata == 0 && x.$2.numero.trim() == numero.trim()).firstOrNull;

/// Le schede dei lavori (non accettazioni) di una cartella con quel numero.
Nota? schedaLavoriNumero(int? cartella, String numero) => numero.trim().isEmpty
    ? null
    : archivio.tutteNote
        .where((n) => n.scheda && n.cestinata == 0 && radiceCliente(n.cartella) == radiceCliente(cartella))
        .where((n) {
        final s = Scheda.daTesto(n.testo);
        return !s.accettazione && s.numero.trim() == numero.trim();
      }).firstOrNull;

/// Le accettazioni di un cliente che non hanno ancora la loro scheda dei lavori, dalla più recente.
List<(Nota, Scheda)> accettazioniDaLavorare(int cartella) => [
  for (final x in accettazioni())
    if (radiceCliente(x.$1.cartella) == radiceCliente(cartella) &&
        x.$1.cestinata == 0 &&
        schedaLavoriNumero(cartella, x.$2.numero) == null)
      x,
]..sort((a, b) => b.$2.data.compareTo(a.$2.data));

/// La scheda dei lavori dall'accettazione: stesso numero, stessi dati della vettura, i lavori richiesti come righe.
/// Se c'è già, si apre quella. [dove] = la cartella in cui nasce (es. la sottocartella aperta), altrimenti quella
/// dell'accettazione.
Future<void> schedaDaAccettazione(BuildContext context, Nota acc, {int? dove, Modello? modello}) async {
  final a = Scheda.daTesto(acc.testo);
  var n = schedaLavoriNumero(acc.cartella, a.numero);
  final nuova = n == null;
  if (n == null) {
    final m = modello ?? await modelloPerNuova(context);
    if (m == null) return;
    final s = Scheda.daModello(m)..numero = a.numero;
    String chiave(String x) => x.toLowerCase().trim();
    for (final c in s.campi) {
      final v = a.campi.where((x) => chiave(x.nome) == chiave(c.nome)).firstOrNull;
      if (v != null) c.valore = v.valore;
    }
    for (final x in a.campi.where((x) => x.valore.trim().isNotEmpty)) {
      if (!s.campi.any((k) => chiave(k.nome) == chiave(x.nome))) s.campi.add(Campo(x.nome, x.valore));
    }
    final righe = [
      for (final r in a.righe.where((r) => !r.vuota))
        RigaScheda(
          testi: [
            for (final col in s.colonne)
              if (a.colonne.indexWhere((x) => chiave(x) == chiave(col)) case final k when k >= 0 && k < r.testi.length)
                r.testi[k]
              else
                '',
          ],
          quantita: r.quantita,
          prezzo: r.prezzo,
          sconto: r.sconto,
          iva: r.iva > 0 ? r.iva : ivaRigheNuove,
        ),
    ];
    // i lavori scritti in una colonna che la scheda non ha: nella prima, per non perderli
    for (final (i, r) in a.righe.where((r) => !r.vuota).indexed) {
      if (righe[i].testi.every((t) => t.trim().isEmpty) && s.colonne.isNotEmpty) {
        righe[i].testi[0] = r.testi.where((t) => t.trim().isNotEmpty).join(' ');
      }
    }
    if (righe.isNotEmpty) s.righe = righe;
    if (a.note.trim().isNotEmpty) s.note = 'Problema riferito dal cliente: ${a.note.trim()}';
    n = Nota(scheda: true, testo: s.testo, cartella: dove ?? acc.cartella, colore: acc.colore);
    await archivio.salvaNota(n);
  }
  if (context.mounted) await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SchermataNota(n!, nuova: nuova)));
}

/// «Vetture», «Impianti», «Dispositivi»…: il plurale di [titoloMezzo].
String get titoloMezzi => switch (titoloMezzo) {
      'Vettura' => 'Vetture',
      'Mezzo' => 'Mezzi',
      'Barca' => 'Barche',
      'Impianto' => 'Impianti',
      'Dispositivo' => 'Dispositivi',
      'Apparecchio' => 'Apparecchi',
      'Animale' => 'Animali',
      final t => t,
    };

/// Una scheda dei lavori nuova per una vettura dell'archivio: i suoi dati già scritti, i km vuoti (sono di oggi).
Future<void> schedaDaMezzo(BuildContext context, Cartella c, List<Campo> mezzo, Modello m, {int? dove}) async {
  final s = Scheda.daModello(m);
  String chiave(String x) => x.toLowerCase().trim();
  for (final k in s.campi) {
    final v = mezzo.where((x) => chiave(x.nome) == chiave(k.nome)).firstOrNull;
    if (v != null && !datoDellaVisita(v.nome)) k.valore = v.valore;
  }
  for (final x in mezzo.where((x) => x.valore.trim().isNotEmpty && !datoDellaVisita(x.nome))) {
    if (!s.campi.any((k) => chiave(k.nome) == chiave(x.nome))) s.campi.add(Campo(x.nome, x.valore));
  }
  final n = Nota(scheda: true, testo: s.testo, cartella: dove ?? c.id, colore: impostazioni.coloreNuove);
  await archivio.salvaNota(n);
  if (context.mounted) await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SchermataNota(n, nuova: true)));
}

/// L'archivio delle vetture del cliente: a parte, lo decide l'utente (aggiunge, cambia, toglie). Nell'accettazione e
/// nelle schede dei lavori se ne sceglie una.
class SchermataMezzi extends StatelessWidget {
  const SchermataMezzi(this.id, {super.key});

  final int id;

  Future<void> _apri(BuildContext context, Cartella c, int? i) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SchermataMezzo(c.id, i)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: archivio,
        builder: (context, _) {
          final c = archivio.cartella(id);
          final mezzi = c == null ? const <List<Campo>>[] : leggiMezzi(c.campi);
          return Scaffold(
            floatingActionButton: c == null
                ? null
                : pulsanteAggiungi(() => _apri(context, c, null)),
            body: Column(children: [
              TestataSemplice(
                  titolo: '$titoloMezzi${c == null ? '' : ' di ${c.nome}'}', indietro: () => Navigator.maybePop(context)),
              Expanded(
                child: mezzi.isEmpty
                    ? StatoVuoto(Icons.directions_car_rounded, 'Nessuna ${titoloMezzo.toLowerCase()}',
                        'Tocca + per aggiungerla: poi la scegli nell\'accettazione e nelle schede')
                    : ListView(
                        padding: EdgeInsets.fromLTRB(14, 14, 14, 100 + MediaQuery.of(context).padding.bottom),
                        children: [
                          for (var i = 0; i < mezzi.length; i++) ...[
                            CardTk(
                              onTap: () => _apri(context, c, i),
                              child: Row(children: [
                                const Icon(Icons.directions_car_rounded, color: accento),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(nomeMezzo(mezzi[i]),
                                        style: const TextStyle(color: navy, fontSize: 15, fontWeight: FontWeight.w800)),
                                    Text(
                                        [
                                          switch (lavoriSulMezzo(c!, mezzi[i]).length) {
                                            0 => 'nessun lavoro',
                                            1 => '1 lavoro',
                                            final n => '$n lavori',
                                          },
                                          ...mezzi[i]
                                              .where((x) => x.valore.trim().isNotEmpty && !datoDellaVisita(x.nome))
                                              .skip(2)
                                              .map((x) => x.valore.trim()),
                                        ].join(' · '),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: grigio500, fontSize: 12.5)),
                                  ]),
                                ),
                                const Icon(Icons.chevron_right_rounded, color: grigio500),
                              ]),
                            ),
                            const SizedBox(height: 10),
                          ],
                        ],
                      ),
              ),
            ]),
          );
        },
      );
}

/// Una vettura dell'archivio: i suoi dati, i lavori già fatti, «Togli».
class SchermataMezzo extends StatefulWidget {
  const SchermataMezzo(this.cartella, this.indice, {super.key});

  final int cartella;

  /// Null = nuova.
  final int? indice;

  @override
  State<SchermataMezzo> createState() => _SchermataMezzoState();
}

class _SchermataMezzoState extends State<SchermataMezzo> {
  late final Cartella? _c = archivio.cartella(widget.cartella);
  late final List<List<Campo>> _mezzi = leggiMezzi(_c?.campi ?? '');
  late final List<Campo> _campi = campiDaMostrare(
      widget.indice != null && widget.indice! < _mezzi.length ? scriviCampi(_mezzi[widget.indice!]) : '');
  late final List<Scadenza> _scadenze = leggiScadenze(archivio.tutteNote, _c?.id,
      widget.indice != null && widget.indice! < _mezzi.length ? targaDi(_mezzi[widget.indice!]) : '');

  Future<void> _salva() async {
    final c = _c;
    if (c == null) return;
    final m = [for (final x in _campi) Campo(x.nome, x.valore.trim())];
    if (chiaveMezzo(m).isEmpty) {
      avviso(context, 'Scrivi almeno la targa (o il primo dato)');
      return;
    }
    final i = widget.indice;
    if (i != null && i < _mezzi.length) {
      _mezzi[i] = m;
    } else if (_mezzi.any((x) => chiaveMezzo(x) == chiaveMezzo(m))) {
      avviso(context, 'C\'è già: ${nomeMezzo(m)}');
      return;
    } else {
      _mezzi.add(m);
    }
    c.campi = scriviMezzi(_mezzi);
    await archivio.salvaCartella(c);
    if (conScadenze(modelloScelto)) await salvaScadenze(c.id, m, _scadenze);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _togli() async {
    final c = _c, i = widget.indice;
    if (c == null || i == null || i >= _mezzi.length) return;
    if (!await conferma(context, 'Togliere ${nomeMezzo(_mezzi[i])}?',
        'Non compare più fra quelli di ${c.nome} e le sue scadenze si tolgono. Le schede dei lavori già fatti restano '
            'nella cartella.',
        si: 'Togli')) {
      return;
    }
    await togliScadenze(c.id, _mezzi[i]);
    _mezzi.removeAt(i);
    c.campi = scriviMezzi(_mezzi);
    await archivio.salvaCartella(c);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.indice;
    return Scaffold(
      body: Column(children: [
        TestataSemplice(
          titolo: i == null ? 'Nuova ${titoloMezzo.toLowerCase()}' : titoloMezzo,
          indietro: () => Navigator.maybePop(context),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(14, 16, 14, 24 + MediaQuery.of(context).padding.bottom),
            children: [
              CardTk(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  TitoloSezione(titoloMezzo),
                  EditorCampi(_campi),
                  if (i != null && _c != null && i < _mezzi.length) LavoriDelMezzo(_c, _mezzi[i]),
                ]),
              ),
              if (conScadenze(modelloScelto)) ...[
                const SizedBox(height: 14),
                CardTk(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const TitoloSezione('Scadenze'),
                    EditorScadenze(_scadenze),
                  ]),
                ),
              ],
              const SizedBox(height: 16),
              BottoneTk(testo: 'Salva', icona: Icons.check_rounded, onTap: _salva),
              if (i != null) ...[
                const SizedBox(height: 10),
                BottoneTk(testo: 'Togli dall\'archivio', icona: Icons.delete_rounded, chiaro: true, onTap: _togli),
              ],
            ],
          ),
        ),
      ]),
    );
  }
}

/// I lavori già fatti sulla vettura di una scheda aperta, senza lei stessa e senza la sua accettazione (o la sua
/// scheda dei lavori): hanno lo stesso numero.
List<(Nota, Scheda)> lavoriPrecedenti(Nota nota, Scheda s) {
  final c = clienteDi(nota.cartella);
  if (c == null) return const [];
  final numero = s.numero.trim();
  return [
    for (final (n, x) in lavoriSulMezzo(c, s.campi))
      if (!identical(n, nota) &&
          (nota.id == 0 || n.id != nota.id) &&
          !(numero.isNotEmpty && x.numero.trim() == numero && x.accettazione != s.accettazione))
        (n, x),
  ];
}

/// «Lavori già fatti» su questa vettura: i tre più recenti sempre in vista, gli altri con «Mostra tutti»; toccandone
/// uno si apre.
class LavoriDelMezzo extends StatelessWidget {
  LavoriDelMezzo(Cartella cliente, List<Campo> mezzo, {super.key}) : lavori = lavoriSulMezzo(cliente, mezzo);

  const LavoriDelMezzo.elenco(this.lavori, {super.key});

  final List<(Nota, Scheda)> lavori;

  @override
  Widget build(BuildContext context) => lavori.isEmpty ? const SizedBox.shrink() : _ElencoLavori(lavori);
}

class _ElencoLavori extends StatefulWidget {
  const _ElencoLavori(this.lavori);

  final List<(Nota, Scheda)> lavori;

  @override
  State<_ElencoLavori> createState() => _ElencoLavoriState();
}

class _ElencoLavoriState extends State<_ElencoLavori> {
  bool _tutti = false;

  @override
  Widget build(BuildContext context) {
    final l = widget.lavori;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Row(
          children: [
            const Icon(Icons.history_rounded, color: accento, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Lavori già fatti (${l.length})',
                style: const TextStyle(color: navy, fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
            ),
          ],
        ),
        for (final (n, s) in _tutti ? l : l.take(3))
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SchermataNota(n))),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${giornoScritto(s.data)} · ${s.titolo}',
                          style: const TextStyle(color: navy, fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                        if (s.righe.any((r) => !r.vuota))
                          Text(
                            s.righe
                                .where((r) => !r.vuota)
                                .map((r) => r.testi.where((t) => t.trim().isNotEmpty).join(' '))
                                .join(', '),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: grigio500, fontSize: 13),
                          ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: grigio500),
                ],
              ),
            ),
          ),
        if (l.length > 3)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _tutti = !_tutti),
              child: Text(_tutti ? 'Mostra meno' : 'Mostra tutti (${l.length})'),
            ),
          ),
      ],
    );
  }
}

class SchermataAccettazione extends StatefulWidget {
  const SchermataAccettazione({super.key, this.cartella, this.dove});

  /// Il cliente già scelto (accettazione aperta dalla sua cartella).
  final Cartella? cartella;

  /// La cartella aperta da cui nasce (es. una sottocartella del cliente): l'accettazione e il suo PDF si salvano lì.
  final int? dove;

  @override
  State<SchermataAccettazione> createState() => _SchermataAccettazioneState();
}

class _SchermataAccettazioneState extends State<SchermataAccettazione> {
  late Cartella? _cliente = widget.cartella;
  final _nome = TextEditingController();
  final _telefono = TextEditingController();
  final _email = TextEditingController();
  final _indirizzo = TextEditingController();
  final _problema = TextEditingController();
  final _lavori = TextEditingController();
  late final _numero = TextEditingController(text: prossimoNumero());
  final _fuoco = FocusNode();
  // le vetture del cliente (nascoste nella sua cartella): se ne sceglie una, o se ne scrive una nuova
  late List<List<Campo>> _mezzi = leggiMezzi(widget.cartella?.campi ?? '');
  late int? _scelto = _mezzi.isEmpty ? null : 0;
  late List<Campo> _campi = _datiDel(_scelto);
  late List<Scadenza> _scadenze = _scadenzeDel(_scelto);
  int _versione = 0; // cambia quando si sceglie un cliente: i dati si ridisegnano con i suoi valori
  bool _salvando = false;
  String? _errore;

  @override
  void initState() {
    super.initState();
    if (_cliente != null) _riempi(_cliente!);
  }

  @override
  void dispose() {
    for (final c in [_nome, _telefono, _email, _indirizzo, _problema, _lavori, _numero]) {
      c.dispose();
    }
    _fuoco.dispose();
    super.dispose();
  }

  void _riempi(Cartella c) {
    _cliente = c;
    _nome.text = c.nome;
    _telefono.text = c.telefono;
    _email.text = c.email;
    _indirizzo.text = c.indirizzo;
    _mezzi = leggiMezzi(c.campi);
    _scelto = _mezzi.isEmpty ? null : 0;
    _campi = _datiDel(_scelto);
    _scadenze = _scadenzeDel(_scelto);
    _versione++;
  }

  /// Revisione e bollo della vettura scelta (quelli che ci sono già), vuoti per una nuova.
  List<Scadenza> _scadenzeDel(int? i) =>
      leggiScadenze(archivio.tutteNote, _cliente?.id, i == null || i >= _mezzi.length ? '' : targaDi(_mezzi[i]));

  /// I dati da compilare: quelli della vettura scelta (più quelli del settore che mancano), o vuoti per una nuova.
  /// I km (e gli altri dati della visita) restano vuoti: sono quelli di oggi, si riscrivono.
  List<Campo> _datiDel(int? i) => [
    for (final c in campiDaMostrare(i == null ? '' : scriviCampi(_mezzi[i])))
      datoDellaVisita(c.nome) ? Campo(c.nome) : c,
  ];

  Future<void> _togli(int i) async {
    final c = _cliente;
    if (c == null) return;
    if (!await conferma(
      context,
      'Togliere ${nomeMezzo(_mezzi[i])}?',
      'Non compare più fra quelli di ${c.nome} e le sue scadenze si tolgono. Le schede dei lavori già fatti restano '
          'nella cartella.',
      si: 'Togli',
    )) {
      return;
    }
    await togliScadenze(c.id, _mezzi[i]);
    _mezzi.removeAt(i);
    c.campi = scriviMezzi(_mezzi);
    await archivio.salvaCartella(c);
    if (mounted) _scegli(_mezzi.isEmpty ? null : 0);
  }

  int? _caricata;

  /// Lo stesso numero di una già fatta: si ricaricano i suoi dati, da correggere.
  void _caricaSeEsiste() {
    final x = accettazioneNumero(_numero.text);
    if (x == null || x.$1.id == _caricata) return;
    _caricata = x.$1.id;
    final (n, s) = x;
    final c = clienteDi(n.cartella) ?? archivio.cartella(n.cartella);
    if (c != null) _riempi(c);
    final k = chiaveMezzo(s.campi);
    final i = k.isEmpty ? -1 : _mezzi.indexWhere((m) => chiaveMezzo(m) == k);
    _scelto = i < 0 ? null : i;
    _scadenze = _scadenzeDel(_scelto);
    _campi = [for (final x in s.campi) Campo(x.nome, x.valore)];
    for (final x in campiDaMostrare('')) {
      if (!_campi.any((y) => y.nome.toLowerCase().trim() == x.nome.toLowerCase().trim())) _campi.add(x);
    }
    _versione++;
    _problema.text = s.note;
    _lavori.text = s.righe.where((r) => !r.vuota).map((r) => r.testi.where((t) => t.trim().isNotEmpty).join(' ')).join('\n');
  }

  void _scegli(int? i) => setState(() {
    _scelto = i;
    _campi = _datiDel(i);
    _scadenze = _scadenzeDel(i);
    _versione++;
  });

  List<Cartella> _clienti(String testo) {
    final t = testo.toLowerCase().trim();
    if (t.length < 2) return const [];
    return archivio.tutteCartelle
        .where((c) => c.cliente && c.cestinata == 0 && !archivio.cartellaNascosta(c.id))
        .where((c) => c.nome.toLowerCase().contains(t) || (t.length >= 4 && c.telefono.replaceAll(' ', '').contains(t)))
        .take(6)
        .toList();
  }

  Future<void> _salva() async {
    if (_salvando) return;
    final nome = _nome.text.trim();
    if (nome.isEmpty) {
      setState(() => _errore = 'Scrivi il nome del cliente');
      return;
    }
    final numero = _numero.text.trim().isEmpty ? prossimoNumero() : _numero.text.trim();
    final gia = accettazioneNumero(numero);
    _salvando = true;
    try {
      // il cliente: quello scelto, altrimenti si cerca per nome o telefono, altrimenti nasce
      var c = _cliente != null && _cliente!.nome.trim().toLowerCase() == nome.toLowerCase()
          ? _cliente!
          : trovaCartellaDelCliente(archivio, ClienteCoppia(nome: nome, telefono: _telefono.text.trim()));
      c ??= Cartella(nome: nome, cliente: true, colore: impostazioni.coloreNuove);
      c
        ..nome = nome
        ..cliente = true;
      // quello scritto qui è il dato di oggi: sostituisce quello di prima (i km cambiano)
      if (_telefono.text.trim().isNotEmpty) c.telefono = _telefono.text.trim();
      if (_email.text.trim().isNotEmpty) c.email = _email.text.trim();
      if (_indirizzo.text.trim().isNotEmpty) c.indirizzo = _indirizzo.text.trim();
      // la vettura: quella scelta si aggiorna (i km cambiano), una nuova si aggiunge all'archivio del cliente
      // l'archivio delle vetture lo decide Pietro: una vettura scelta non cambia (i km sono di questa visita, stanno
      // nella scheda); una nuova («Aggiungi») entra nell'archivio, senza i dati della visita
      if (!identical(c, _cliente) || _scelto == null) {
        c.campi = salvaMezzo(c.campi, null, [
          for (final x in _campi) datoDellaVisita(x.nome) ? Campo(x.nome) : x,
        ]);
      }
      await archivio.salvaCartella(c);
      // revisione e bollo: note con il promemoria nella cartella del cliente
      if (conScadenze(modelloScelto)) await salvaScadenze(c.id, _campi, _scadenze);

      // la scheda dell'accettazione nella sua cartella, con i dati di oggi e i lavori richiesti
      final m = modelloScelto ?? modelli.first;
      final s = Scheda.daModello(m)..numero = numero;
      s.nome = 'Accettazione · ${m.nomeScheda}';
      for (final campo in s.campi) {
        final v = _campi.where((x) => x.nome.toLowerCase().trim() == campo.nome.toLowerCase().trim()).firstOrNull;
        if (v != null) campo.valore = v.valore.trim();
      }
      // gli altri dati del cliente compilati qui finiscono anche nella scheda
      for (final x in _campi.where((x) => x.valore.trim().isNotEmpty)) {
        if (!s.campi.any((k) => k.nome.toLowerCase().trim() == x.nome.toLowerCase().trim())) {
          s.campi.add(Campo(x.nome, x.valore.trim()));
        }
      }
      final lavori = _lavori.text.split('\n').map((r) => r.trim()).where((r) => r.isNotEmpty).toList();
      if (lavori.isNotEmpty) {
        var k = s.colonne.indexWhere((x) => x.toLowerCase().startsWith('desc') || x.toLowerCase().startsWith('lavor'));
        if (k < 0) k = 0;
        s.righe = [
          for (final l in lavori)
            RigaScheda(testi: [for (var i = 0; i < s.colonne.length; i++) i == k ? l : ''], prezzo: 0),
        ];
      }
      // il problema che racconta il cliente: nelle note della scheda (nell'accettazione si chiamano così)
      s.note = _problema.text.trim();
      // stesso numero = la stessa accettazione corretta: si sovrascrive, con il suo PDF
      // dove: la cartella aperta (anche una sottocartella del cliente, es. «Manutenzione veicolo»), altrimenti la sua;
      // una correzione resta dov'era, se è dello stesso cliente
      final dove = widget.dove != null && radiceCliente(widget.dove) == c.id ? widget.dove! : c.id;
      final n = gia?.$1 ?? Nota(scheda: true, testo: '', cartella: dove, colore: impostazioni.coloreNuove);
      n
        ..testo = s.testo
        ..cartella = gia != null && radiceCliente(gia.$1.cartella) == c.id ? gia.$1.cartella : dove;
      await archivio.salvaNota(n);
      await salvaPdfScheda(n, s);
      if (!mounted) return;
      avviso(
        context,
        'Accettazione n. $numero ${gia == null ? 'salvata' : 'corretta'} nella cartella di ${c.nome}, con il PDF',
      );
      Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => SchermataNota(n)));
    } catch (e) {
      if (mounted) avviso(context, fraseErrore('Non sono riuscito a salvare l\'accettazione.', e));
    } finally {
      _salvando = false;
    }
  }

  Widget _campo(TextEditingController c, String nome, IconData icona, TextInputType tipo) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TextField(
      controller: c,
      keyboardType: tipo,
      decoration: InputDecoration(labelText: nome, prefixIcon: Icon(icona)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          TestataSemplice(titolo: 'Nuova accettazione', indietro: () => Navigator.maybePop(context)),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(14, 16, 14, 24 + MediaQuery.of(context).padding.bottom),
              children: [
                CardTk(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const TitoloSezione('Numero dell\'accettazione'),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _numero,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(_caricaSeEsiste),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.tag_rounded),
                          helperMaxLines: 3,
                          helperText: switch (accettazioneNumero(_numero.text)) {
                            (final n, _) =>
                              'C\'è già l\'accettazione n. ${_numero.text.trim()}'
                                  '${(clienteDi(n.cartella) ?? archivio.cartella(n.cartella))?.nome.replaceFirst(RegExp(r'^'), ' di ') ?? ''}: salvando la correggi '
                                  '(si sovrascrive, PDF compreso).',
                            null =>
                              'Una nuova ha il numero dopo l\'ultimo. Lo stesso numero di una già fatta la corregge.',
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                CardTk(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const TitoloSezione('Cliente'),
                      const SizedBox(height: 6),
                      // il nome cerca fra i clienti che ci sono già: toccandone uno si riempie tutto
                      RawAutocomplete<Cartella>(
                        textEditingController: _nome,
                        focusNode: _fuoco,
                        displayStringForOption: (c) => c.nome,
                        optionsBuilder: (v) => widget.cartella != null ? const [] : _clienti(v.text),
                        onSelected: (c) => setState(() => _riempi(c)),
                        fieldViewBuilder: (context, controller, focus, _) => TextField(
                          controller: controller,
                          focusNode: focus,
                          autofocus: widget.cartella == null,
                          textCapitalization: TextCapitalization.words,
                          onChanged: (_) => _errore == null ? null : setState(() => _errore = null),
                          decoration: InputDecoration(
                            labelText: 'Nome e cognome',
                            prefixIcon: const Icon(Icons.person_rounded),
                            helperText: widget.cartella == null
                                ? 'Se è già un tuo cliente, sceglilo dall\'elenco'
                                : null,
                            errorText: _errore,
                          ),
                        ),
                        optionsViewBuilder: (context, scelto, opzioni) => Align(
                          alignment: Alignment.topLeft,
                          child: Material(
                            elevation: 6,
                            borderRadius: BorderRadius.circular(14),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: 280,
                                maxWidth: MediaQuery.of(context).size.width - 60,
                              ),
                              child: ListView(
                                padding: EdgeInsets.zero,
                                shrinkWrap: true,
                                children: [
                                  for (final c in opzioni)
                                    ListTile(
                                      leading: const Icon(Icons.person_rounded, color: accento),
                                      title: Text(c.nome, style: const TextStyle(fontWeight: FontWeight.w700)),
                                      subtitle: c.telefono.isEmpty ? null : Text(c.telefono),
                                      onTap: () => scelto(c),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      _campo(_telefono, 'Telefono', Icons.call_rounded, TextInputType.phone),
                      _campo(_email, 'Email', Icons.mail_rounded, TextInputType.emailAddress),
                      _campo(_indirizzo, 'Indirizzo', Icons.place_rounded, TextInputType.streetAddress),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                CardTk(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TitoloSezione(titoloMezzo),
                      if (_mezzi.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (var i = 0; i < _mezzi.length; i++)
                              // tocco lungo: si toglie dall'archivio del cliente (venduta, rottamata…)
                              GestureDetector(
                                onLongPress: () => _togli(i),
                                child: ChoiceChip(
                                  label: Text(nomeMezzo(_mezzi[i])),
                                  selected: _scelto == i,
                                  onSelected: (_) => _scegli(i),
                                ),
                              ),
                            ChoiceChip(
                              avatar: _scelto == null ? null : const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Aggiungi'),
                              selected: _scelto == null,
                              onSelected: (_) => _scegli(null),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Tocca per scegliere; tieni premuto per toglierla dall\'elenco.',
                          style: TextStyle(color: grigio500, fontSize: 12),
                        ),
                      ],
                      // subito sotto la vettura scelta: in fondo ai dati non si vedeva
                      if (_scelto != null && _cliente != null) LavoriDelMezzo(_cliente!, _mezzi[_scelto!]),
                      EditorCampi(_campi, key: ValueKey(_versione)),
                      if (conScadenze(modelloScelto)) ...[
                        const SizedBox(height: 12),
                        EditorScadenze(_scadenze, key: ValueKey('s$_versione')),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                CardTk(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const TitoloSezione('Problema riferito dal cliente'),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _problema,
                        minLines: 2,
                        maxLines: 8,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          hintText: 'Cosa ha notato il cliente, es. rumore quando frena',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                CardTk(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const TitoloSezione('Lavori da fare'),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _lavori,
                        minLines: 3,
                        maxLines: 8,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(hintText: 'Uno per riga, es. Tagliando, Controllo freni'),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Quello che fai dopo (ricambi, ore, prezzi) lo scrivi nella scheda; sul foglio stampato ci sono '
                        'le righe vuote per scriverlo a penna.',
                        style: TextStyle(color: grigio500, fontSize: 12.5, height: 1.35),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                BottoneTk(testo: 'Salva e apri la scheda', icona: Icons.check_rounded, onTap: _salva),
                const SizedBox(height: 8),
                const Text(
                  'Il cliente e i suoi dati restano nella sua cartella; la scheda si stampa con l\'intestazione della tua attività.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: grigio500, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Il nome del PDF dello storico: uno per cliente, salvato di nuovo si aggiorna.
String nomeFileStorico(Cartella c) =>
    '${'Storico lavori ${c.nome}'.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim()}.pdf';

Future<Uint8List> _pdfStorico(Cartella c) =>
    pdfStorico([for (final (_, s) in lavoriDelCliente(c.id)) s], cliente: c.nome, contatti: [c.telefono, c.email, c.indirizzo]);

/// Stampa lo storico dei lavori del cliente: un solo PDF con tutti i lavori e il totale.
Future<void> stampaStorico(BuildContext context, Cartella c) async {
  try {
    final pdf = await _pdfStorico(c);
    await Printing.layoutPdf(onLayout: (_) async => pdf, name: nomeFileStorico(c));
  } catch (e) {
    if (context.mounted) avviso(context, fraseErrore('Non sono riuscito a preparare la stampa.', e));
  }
}

/// Manda lo storico al cliente: PDF, messaggio di testo o PDF salvato nella sua cartella.
Future<void> mandaStorico(BuildContext context, Cartella c) async {
  final scelta = await scegli<String>(context, 'Manda lo storico', [
    ('pdf', Icons.picture_as_pdf_rounded, 'Come PDF (WhatsApp, email…)'),
    ('testo', Icons.chat_rounded, 'Come messaggio di testo'),
    ('salva', Icons.save_alt_rounded, 'Salva il PDF nella cartella del cliente'),
  ]);
  if (scelta == null || !context.mounted) return;
  try {
    if (scelta == 'testo') {
      await SharePlus.instance.share(
          ShareParams(text: riepilogoStorico(c.nome, [for (final (_, s) in lavoriDelCliente(c.id)) s])));
      return;
    }
    final pdf = await _pdfStorico(c);
    final nome = nomeFileStorico(c);
    if (scelta == 'salva') {
      // salvato di nuovo: il PDF di prima si aggiorna, non se ne aggiunge un altro
      final uguale = archivio.documentiIn(c.id).where((d) => d.nome.toLowerCase() == nome.toLowerCase()).firstOrNull;
      if (uguale != null) {
        await archivio.sostituisciDocumento(uguale, Stream.value(pdf));
      } else {
        await archivio.aggiungiDocumento(c.id, nome, Stream.value(pdf));
      }
      if (context.mounted) avviso(context, 'PDF ${uguale != null ? 'aggiornato' : 'salvato'} nella cartella di ${c.nome}');
      return;
    }
    final dir = await getTemporaryDirectory();
    final f = await File('${dir.path}/schede/$nome').create(recursive: true);
    await f.writeAsBytes(pdf);
    await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'application/pdf')], text: 'Storico lavori'));
  } catch (e) {
    if (context.mounted) avviso(context, fraseErrore('Non sono riuscito a preparare lo storico.', e));
  }
}

/// Lo storico dei lavori di un cliente: ogni scheda con data, vettura e totale, e il totale di tutte.
class SchermataStorico extends StatelessWidget {
  const SchermataStorico(this.cliente, {super.key});

  final int cliente;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: archivio,
    builder: (context, _) {
      final c = archivio.cartella(cliente);
      final l = lavoriDelCliente(cliente);
      final totale = l.fold(0, (a, x) => a + x.$2.totale);
      return Scaffold(
        backgroundColor: grigio50,
        body: Column(
          children: [
            Testata(
              titolo: 'Storico lavori',
              sottotitolo: c?.nome,
              logo: false,
              indietro: () => Navigator.maybePop(context),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(14, 14, 14, 30 + MediaQuery.of(context).padding.bottom),
                children: [
                  if (l.isEmpty)
                    const StatoVuoto(
                      Icons.history_rounded,
                      'Ancora nessun lavoro',
                      'Qui trovi tutte le schede dei lavori fatte per questo cliente, con il totale',
                    )
                  else ...[
                    CardTk(
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              l.length == 1 ? '1 lavoro' : '${l.length} lavori',
                              style: const TextStyle(color: grigio500, fontSize: 14, fontWeight: FontWeight.w700),
                            ),
                          ),
                          const Text(
                            'TOTALE  ',
                            style: TextStyle(color: grigio500, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .6),
                          ),
                          Text(
                            euro(totale),
                            style: const TextStyle(color: navy, fontSize: 24, fontWeight: FontWeight.w900),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final (n, s) in l)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: CardTk(
                          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SchermataNota(n))),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      [giornoScritto(s.data), s.titolo, s.oggetto].where((x) => x.trim().isNotEmpty).join(' · '),
                                      style: const TextStyle(color: navy, fontSize: 14.5, fontWeight: FontWeight.w800),
                                    ),
                                    if (s.righe.any((r) => !r.vuota))
                                      Text(
                                        s.righe
                                            .where((r) => !r.vuota)
                                            .map((r) => r.testi.where((t) => t.trim().isNotEmpty).join(' '))
                                            .join(', '),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: grigio500, fontSize: 13),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                euro(s.totale),
                                style: const TextStyle(color: navy, fontSize: 15, fontWeight: FontWeight.w800),
                              ),
                              const Icon(Icons.chevron_right_rounded, color: grigio500),
                            ],
                          ),
                        ),
                      ),
                    // un solo PDF con tutti i lavori e il totale, come nella scheda: al cliente o in stampa
                    if (c != null) ...[
                      const SizedBox(height: 8),
                      BottoneTk(testo: 'Manda al cliente', icona: Icons.share_rounded, onTap: () => mandaStorico(context, c)),
                      const SizedBox(height: 10),
                      BottoneTk(
                        testo: 'Stampa lo storico',
                        icona: Icons.print_rounded,
                        chiaro: true,
                        onTap: () => stampaStorico(context, c),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}
