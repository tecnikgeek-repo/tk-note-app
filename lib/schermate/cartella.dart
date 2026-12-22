// Dentro una cartella: sottocartelle, note, liste e documenti (PDF, Excel…). Dati del cliente.
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../app.dart';
import '../dati/formati.dart';
import '../dati/collegamenti.dart';
import '../dati/conto.dart' show euro, giornoScritto;
import '../dati/modelli.dart';
import '../dati/campi_cliente.dart' show leggiMezzi, nomeMezzo;
import '../dati/scheda.dart' show Campo, Modello, Scheda;
import '../tema.dart';
import 'accettazione.dart';
import 'campo_collegamenti.dart';
import 'comuni.dart';
import 'contatta.dart';
import 'coppia.dart';
import 'modifica_foglio.dart';
import 'scheda.dart';

/// Cosa aggiungere: foglio dal basso. [cartella] null = elenco principale (niente documenti).
Future<void> aggiungi(BuildContext context, int? cartella) async {
  // il cliente anche da una sua sottocartella (es. «Manutenzione veicolo»): lì si fa tutto come nella sua cartella
  final cliente = clienteDi(cartella);
  final s = await scegli<String>(context, 'Aggiungi', [
    if (cartella == null || cliente != null)
      (
        'accettazione',
        Icons.assignment_turned_in_rounded,
        cartella == null ? 'Accettazione (arriva un cliente)' : 'Accettazione (scheda con i dati di oggi)',
      ),
    // dritti alla scheda dei lavori, senza passare dalla cartella del cliente
    if (cartella == null)
      (
        'schedaCliente',
        iconaSettore(modelloScelto?.icona ?? 'lavoro'),
        '$nomeSchede di un cliente${titoloMezzo == 'Vettura' ? ' (scegli la vettura)' : ''}',
      ),
    ('nota', Icons.sticky_note_2_rounded, 'Nota'),
    ('lista', Icons.checklist_rounded, 'Lista'),
    (
      'scheda',
      cartella == null ? Icons.handyman_rounded : iconaSettore(modelloScelto?.icona ?? 'lavoro'),
      '$nomeSchede ${cartella == null ? 'senza cliente' : '(righe, totale, PDF)'}',
    ),
    ('conto', Icons.receipt_long_rounded, 'Conto da incassare (fattura e pagamenti)'),
    if (cartella == null) ('cliente', Icons.person_add_rounded, 'Cliente (la sua cartella)'),
    ('cartella', Icons.create_new_folder_rounded, cartella == null ? 'Cartella' : 'Sottocartella'),
    if (cartella != null) ...[
      ('foto', Icons.photo_camera_rounded, 'Scatta una foto (va subito nella cartella)'),
      ('scansione', Icons.document_scanner_rounded, 'Scansiona un documento'),
      ('pdf', Icons.picture_as_pdf_rounded, 'PDF'),
      ('foglio', Icons.grid_on_rounded, 'Nuovo foglio Excel da compilare'),
      ('excel', Icons.table_chart_rounded, 'Excel dal telefono'),
      ('file', Icons.attach_file_rounded, 'Altro file (Word, foto…)'),
    ],
  ]);
  if (s == null || !context.mounted) return;
  switch (s) {
    case 'accettazione':
      await vai(context, SchermataAccettazione(cartella: cliente, dove: cartella));
    case 'nota':
      await nuovaNota(context, lista: false, cartella: cartella);
    case 'lista':
      await nuovaNota(context, lista: true, cartella: cartella);
    case 'scheda':
      await nuovaSchedaIn(context, cartella);
    case 'schedaCliente':
      final m = await modelloPerNuova(context);
      if (m == null || !context.mounted) return;
      final c = await Navigator.of(context)
          .push(MaterialPageRoute<Cartella>(builder: (_) => SchermataScegliCliente(m.nomeScheda)));
      if (c != null && context.mounted) await nuovaSchedaIn(context, c.id, modello: m);
    case 'conto':
      await nuovaNota(context, lista: false, conto: true, cartella: cartella);
    case 'cliente':
      await vai(context, const SchermataModificaCartella(cliente: true));
    case 'cartella':
      await vai(context, SchermataModificaCartella(padre: cartella));
    case 'foto':
      await fotografa(context, cartella!);
    case 'scansione':
      await scansiona(context, cartella!);
    case 'pdf':
      await aggiungiDocumenti(context, cartella!, estensioni: const ['pdf']);
    case 'foglio':
      await nuovoFoglio(context, cartella!);
    case 'excel':
      await aggiungiDocumenti(context, cartella!, estensioni: const ['xls', 'xlsx', 'xlsm', 'ods', 'csv']);
    case 'file':
      await aggiungiDocumenti(context, cartella!);
  }
}

/// Una scheda dei lavori nuova in una cartella (null = nessuna). [modello] = già scelto, altrimenti si chiede.
Future<void> nuovaSchedaIn(BuildContext context, int? cartella, {Modello? modello}) async {
  final cliente = clienteDi(cartella);
  // dal cliente: si può partire da una sua accettazione (stesso numero, stessa vettura, lavori richiesti)
  // o da una vettura del suo archivio (i suoi dati già scritti, i km da scrivere)
  final da = cartella == null ? const <(Nota, Scheda)>[] : accettazioniDaLavorare(cartella);
  final mezzi = cliente != null ? leggiMezzi(cliente.campi) : const <List<Campo>>[];
  if (da.isNotEmpty || mezzi.isNotEmpty) {
    final k = await scegli<String>(context, 'Scheda dei lavori', [
      for (final (i, (_, a)) in da.indexed)
        ('a$i', Icons.assignment_turned_in_rounded,
            ['Dall\'accettazione n. ${a.numero}', a.oggetto, giornoScritto(a.data)].where((x) => x.trim().isNotEmpty).join(' · ')),
      for (final (i, m) in mezzi.indexed) ('m$i', Icons.directions_car_rounded, '$titoloMezzo: ${nomeMezzo(m)}'),
      ('vuota', Icons.note_add_rounded, 'Scheda vuota'),
    ]);
    if (k == null || !context.mounted) return;
    if (k.startsWith('a')) {
      await schedaDaAccettazione(context, da[int.parse(k.substring(1))].$1, dove: cartella, modello: modello);
      return;
    }
    if (k.startsWith('m')) {
      final m = modello ?? await modelloPerNuova(context);
      if (m != null && context.mounted) await schedaDaMezzo(context, cliente!, mezzi[int.parse(k.substring(1))], m, dove: cartella);
      return;
    }
  }
  final m = modello ?? await modelloPerNuova(context);
  if (m != null && context.mounted) await nuovaNota(context, lista: false, scheda: m, cartella: cartella);
}

/// L'intestazione completa del cliente, pronta da mandare (con il link alla posizione sulla mappa).
String testoCliente(Cartella c) => [
  c.nome,
  if (c.indirizzo.isNotEmpty) 'Indirizzo: ${c.indirizzo}',
  if (c.telefono.isNotEmpty) 'Telefono: ${c.telefono}',
  if (c.email.isNotEmpty) 'Email: ${c.email}',
  if (c.indirizzo.isNotEmpty)
    'Posizione: ${Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': c.indirizzo.replaceAll(RegExp(r'\s+'), ' ')})}',
].join('\n');

/// Tutti i dati del cliente in WhatsApp, email, SMS… (per mandare una squadra sul posto).
Future<void> condividiCliente(BuildContext context, Cartella c) async {
  try {
    await SharePlus.instance.share(ShareParams(text: testoCliente(c), subject: c.nome));
  } catch (e) {
    if (context.mounted) avviso(context, fraseErrore('Non sono riuscito a condividere i dati del cliente.', e));
  }
}

/// Più documenti insieme (per esempio le foto delle attrezzature): si spuntano e partono tutti nella stessa mail.
Future<void> condividiDocumenti(BuildContext context, List<Documento> documenti, {String oggetto = ''}) async {
  final scelti = {for (final d in documenti) d.id};
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (f) => StatefulBuilder(
      builder: (f, aggiorna) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(f).size.height * .8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Text(
                  'Invia i documenti',
                  style: TextStyle(color: navy, fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'Spunta quelli da mandare: partono tutti insieme, per email, WhatsApp o dove scegli.',
                  style: TextStyle(color: grigio500, fontSize: 13.5),
                ),
              ),
              CheckboxListTile(
                value: scelti.length == documenti.length,
                activeColor: accento,
                title: const Text('Tutti', style: TextStyle(fontWeight: FontWeight.w800)),
                onChanged: (v) => aggiorna(() {
                  scelti.clear();
                  if (v == true) scelti.addAll(documenti.map((d) => d.id));
                }),
              ),
              const Divider(height: 1),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final d in documenti)
                      CheckboxListTile(
                        value: scelti.contains(d.id),
                        activeColor: accento,
                        secondary: Icon(aspettoDoc(d.tipo).$1, color: aspettoDoc(d.tipo).$2),
                        title: Text(d.nome, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(dimensione(d.dimensione)),
                        onChanged: (v) => aggiorna(() => v == true ? scelti.add(d.id) : scelti.remove(d.id)),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: BottoneTk(
                  testo: scelti.isEmpty ? 'Spunta almeno un documento' : 'Condividi (${scelti.length})',
                  icona: Icons.share_rounded,
                  onTap: scelti.isEmpty ? null : () => Navigator.pop(f, true),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (ok != true) return;
  final x = documenti.where((d) => scelti.contains(d.id)).toList();
  // due documenti con lo stesso nome: «foto (2).jpg», così la mail non ne perde uno
  final usati = <String>{}, nomi = <String>[];
  for (final d in x) {
    var n = d.nome;
    final punto = n.lastIndexOf('.');
    final (base, est) = punto > 0 ? (n.substring(0, punto), n.substring(punto)) : (n, '');
    for (var i = 2; usati.contains(n.toLowerCase()); i++) {
      n = '$base ($i)$est';
    }
    usati.add(n.toLowerCase());
    nomi.add(n);
  }
  try {
    await SharePlus.instance.share(
      ShareParams(
        files: [for (final d in x) XFile(archivio.fileDi(d).path)],
        fileNameOverrides: nomi,
        subject: oggetto.isEmpty ? null : oggetto,
      ),
    );
  } catch (e) {
    if (context.mounted) avviso(context, fraseErrore('Non sono riuscito a condividere i documenti.', e));
  }
}

Widget pulsanteAggiungi(VoidCallback onTap) => FloatingActionButton(
  onPressed: onTap,
  tooltip: 'Aggiungi',
  backgroundColor: accento,
  foregroundColor: bianco,
  child: const Icon(Icons.add_rounded, size: 30),
);

class SchermataCartella extends StatelessWidget {
  const SchermataCartella(this.id, {super.key});

  final int id;

  Future<void> _altro(BuildContext context, Cartella c) async {
    final s = await scegli<String>(context, c.nome, [
      ('modifica', Icons.edit_rounded, 'Modifica'),
      ('sposta', Icons.drive_file_move_rounded, 'Sposta'),
      ('elimina', Icons.delete_rounded, 'Elimina'),
    ]);
    if (s == null || !context.mounted) return;
    switch (s) {
      case 'modifica':
        await vai(context, SchermataModificaCartella(cartella: c));
      case 'sposta':
        final d = await scegliCartella(context, attuale: c.padre, esclusa: c.id);
        if (d != null) await archivio.spostaCartella(c, d.id);
      case 'elimina':
        if (await eliminaCartella(context, c) && context.mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: archivio,
    builder: (context, _) {
      final c = archivio.cartella(id);
      if (c == null || archivio.cartellaNascosta(id)) {
        return Scaffold(
          body: Column(
            children: [
              TestataSemplice(titolo: 'Cartella', indietro: () => Navigator.maybePop(context)),
              const StatoVuoto(Icons.folder_off_rounded, 'Questa cartella non c\'è più', 'Guarda nel cestino'),
            ],
          ),
        );
      }
      final cartelle = archivio.cartelleIn(id), note = archivio.noteIn(id), doc = archivio.documentiIn(id);
      final (k, n, d) = archivio.conteggio(id);
      final colore = coloreNota(c.colore).striscia;
      return Scaffold(
        floatingActionButton: pulsanteAggiungi(() => aggiungi(context, id)),
        body: Column(
          children: [
            Testata(
              titolo: c.nome,
              sottotitolo: c.padre == null
                  ? '${quanti(k, 'cartella', 'cartelle')} · ${quanti(n, 'nota', 'note')} · ${quanti(d, 'documento', 'documenti')}'
                  : archivio.nomePercorso(c.padre),
              indietro: () => Navigator.maybePop(context),
              marchio: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: colore, borderRadius: BorderRadius.circular(12)),
                child: Icon(c.cliente ? Icons.person_rounded : Icons.folder_rounded, color: bianco),
              ),
              azioni: [
                AzioneTk(
                  impostazioni.griglia ? Icons.view_agenda_rounded : Icons.grid_view_rounded,
                  impostazioni.griglia ? 'Vedi in righe' : 'Vedi in griglia',
                  () async {
                    await impostazioni.impostaGriglia(!impostazioni.griglia);
                    archivio.aggiornaVista();
                  },
                ),
                AzioneTk(Icons.tune_rounded, 'Altro', () => _altro(context, c)),
              ],
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(14, 14, 14, 100 + MediaQuery.of(context).padding.bottom),
                children: [
                  if (c.telefono.isNotEmpty || c.email.isNotEmpty || c.indirizzo.isNotEmpty) ...[
                    CardTk(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        children: [
                          if (c.telefono.isNotEmpty)
                            _Contatto(Icons.call_rounded, c.telefono, 'Contatta', () => contatta(context, c.telefono)),
                          if (c.email.isNotEmpty)
                            _Contatto(
                              Icons.mail_rounded,
                              c.email,
                              'Scrivi',
                              () => apriUri(context, Uri(scheme: 'mailto', path: c.email), 'la posta'),
                            ),
                          if (c.indirizzo.isNotEmpty)
                            _Contatto(
                              Icons.place_rounded,
                              c.indirizzo,
                              'Mappa',
                              () => apriUri(context, uriMappa(c.indirizzo), 'la mappa'),
                            ),
                          // gli altri dati (Vettura, Targa, Km…)
                          // tutta l'intestazione insieme: per mandare una squadra dal cliente
                          _Contatto(
                            Icons.share_rounded,
                            'Condividi i dati del cliente',
                            'Invia',
                            () => condividiCliente(context, c),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  // le vetture del cliente anche dalle sue sottocartelle (es. «Manutenzione veicolo»)
                  if (clienteDi(c.id) case final cli?) ...[
                    CardTk(
                      onTap: () => vai(context, SchermataMezzi(cli.id)),
                      child: Row(children: [
                        const Icon(Icons.directions_car_rounded, color: accento),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text('$titoloMezzi del cliente (${leggiMezzi(cli.campi).length})',
                              style: const TextStyle(color: navy, fontSize: 15, fontWeight: FontWeight.w800)),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: grigio500),
                      ]),
                    ),
                    const SizedBox(height: 10),
                    // lo storico: tutte le schede dei lavori del cliente con il totale
                    if (lavoriDelCliente(cli.id) case final l when l.isNotEmpty)
                      CardTk(
                        onTap: () => vai(context, SchermataStorico(cli.id)),
                        child: Row(children: [
                          const Icon(Icons.history_rounded, color: accento),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text('Storico lavori (${l.length})',
                                style: const TextStyle(color: navy, fontSize: 15, fontWeight: FontWeight.w800)),
                          ),
                          Text(euro(l.fold(0, (a, x) => a + x.$2.totale)),
                              style: const TextStyle(color: navy, fontSize: 15, fontWeight: FontWeight.w800)),
                          const Icon(Icons.chevron_right_rounded, color: grigio500),
                        ]),
                      ),
                    const SizedBox(height: 16),
                  ],
                  PulsantePreventivo(c),
                  if (cartelle.isEmpty && note.isEmpty && doc.isEmpty)
                    const StatoVuoto(
                      Icons.folder_open_rounded,
                      'Cartella vuota',
                      'Tocca + per aggiungere sottocartelle, note, PDF ed Excel',
                    ),
                  if (cartelle.isNotEmpty) ...[
                    _Titolo('Cartelle', cartelle.length),
                    for (final x in cartelle) RigaCartella(x),
                    const SizedBox(height: 8),
                  ],
                  if (doc.isNotEmpty) ...[
                    _Titolo(
                      'Documenti',
                      doc.length,
                      azione: ('Invia', () => condividiDocumenti(context, doc, oggetto: c.nome)),
                    ),
                    for (final x in doc) RigaDocumento(x),
                    const SizedBox(height: 8),
                  ],
                  if (note.isNotEmpty) ...[_Titolo('Note', note.length), ...elencoNote(note, mostraCartella: false)],
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _Titolo extends StatelessWidget {
  const _Titolo(this.testo, this.n, {this.azione});
  final String testo;
  final int n;
  final (String, VoidCallback)? azione;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(4, azione == null ? 2 : 0, 4, azione == null ? 8 : 4),
    child: Row(
      children: [
        TitoloSezione(testo),
        if (azione == null) ...[
          const Spacer(),
          TitoloSezione('$n'),
        ] else ...[
          const SizedBox(width: 6),
          TitoloSezione('$n'),
          const Spacer(),
        ],
        if (azione != null)
          TextButton.icon(
            onPressed: azione!.$2,
            style: TextButton.styleFrom(foregroundColor: accentoScuro, visualDensity: VisualDensity.compact),
            icon: const Icon(Icons.share_rounded, size: 17),
            label: Text(azione!.$1, style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
      ],
    ),
  );
}

class _Contatto extends StatelessWidget {
  const _Contatto(this.icona, this.testo, this.azione, this.onTap);
  final IconData icona;
  final String testo, azione;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    leading: Icon(icona, color: accento),
    title: Text(testo, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
    trailing: Text(
      azione,
      style: const TextStyle(color: accentoScuro, fontSize: 13, fontWeight: FontWeight.w800),
    ),
    onTap: onTap,
  );
}

/// Crea o modifica una cartella o un cliente.
class SchermataModificaCartella extends StatefulWidget {
  const SchermataModificaCartella({super.key, this.cartella, this.padre, this.cliente = false});

  final Cartella? cartella;
  final int? padre;
  final bool cliente;

  @override
  State<SchermataModificaCartella> createState() => _SchermataModificaCartellaState();
}

class _SchermataModificaCartellaState extends State<SchermataModificaCartella> {
  late final Cartella? _v = widget.cartella;
  late final _nome = TextEditingController(text: _v?.nome);
  late final _telefono = TextEditingController(text: _v?.telefono);
  late final _email = TextEditingController(text: _v?.email);
  late final _indirizzo = TextEditingController(text: _v?.indirizzo);
  late int _colore = _v?.colore ?? (widget.padre == null ? 1 : archivio.cartella(widget.padre)?.colore ?? 1);
  late bool _cliente = _v?.cliente ?? widget.cliente;
  bool _salvando = false;
  String? _errore;

  @override
  void dispose() {
    for (final c in [_nome, _telefono, _email, _indirizzo]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _salva() async {
    if (_salvando) return;
    if (_nome.text.trim().isEmpty) {
      setState(() => _errore = 'Scrivi un nome');
      return;
    }
    _salvando = true;
    try {
      final c = _v ?? Cartella(nome: '', padre: widget.padre);
      c
        ..nome = _nome.text.trim()
        ..colore = _colore
        ..cliente = _cliente
        ..telefono = _cliente ? _telefono.text.trim() : ''
        ..email = _cliente ? _email.text.trim() : ''
        ..indirizzo = _cliente ? _indirizzo.text.trim() : '';
      await archivio.salvaCartella(c);
      if (!mounted) return;
      // una cartella nuova si apre subito
      _v == null
          ? Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => SchermataCartella(c.id)))
          : Navigator.pop(context);
    } catch (e) {
      if (mounted) avviso(context, fraseErrore('Non sono riuscito a salvare la cartella.', e));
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
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        TestataSemplice(
          titolo: _v != null
              ? (_cliente ? 'Modifica cliente' : 'Modifica cartella')
              : _cliente
              ? 'Nuovo cliente'
              : widget.padre == null
              ? 'Nuova cartella'
              : 'Nuova sottocartella',
          indietro: () => Navigator.maybePop(context),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(14, 16, 14, 24 + MediaQuery.of(context).padding.bottom),
            children: [
              CardTk(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _nome,
                      autofocus: _v == null,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => _errore == null ? null : setState(() => _errore = null),
                      onSubmitted: (_) => _cliente ? null : _salva(),
                      decoration: InputDecoration(
                        labelText: _cliente ? 'Nome del cliente' : 'Nome della cartella',
                        prefixIcon: Icon(_cliente ? Icons.person_rounded : Icons.folder_rounded),
                        errorText: _errore,
                      ),
                    ),
                    if (_cliente) ...[
                      _campo(_telefono, 'Telefono', Icons.call_rounded, TextInputType.phone),
                      _campo(_email, 'Email', Icons.mail_rounded, TextInputType.emailAddress),
                      _campo(_indirizzo, 'Indirizzo', Icons.place_rounded, TextInputType.streetAddress),
                    ],
                    const SizedBox(height: 18),
                    const TitoloSezione('Colore'),
                    const SizedBox(height: 6),
                    ScegliColore(_colore, (i) => setState(() => _colore = i)),
                    if (widget.padre == null && _v?.padre == null) ...[
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        activeTrackColor: accento,
                        value: _cliente,
                        onChanged: (v) => setState(() => _cliente = v),
                        title: const Text('È un cliente', style: TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: const Text('Aggiunge telefono, email e indirizzo'),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              BottoneTk(testo: 'Salva', icona: Icons.check_rounded, onTap: _salva),
            ],
          ),
        ),
      ],
    ),
  );
}
