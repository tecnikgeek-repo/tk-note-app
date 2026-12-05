// Dentro una cartella: sottocartelle, note, liste e documenti (PDF, Excel…). Dati del cliente.
import 'package:flutter/material.dart';

import '../app.dart';
import '../dati/formati.dart';
import '../dati/collegamenti.dart';
import '../dati/modelli.dart';
import '../tema.dart';
import 'campo_collegamenti.dart';
import 'comuni.dart';
import 'coppia.dart';
import 'modifica_foglio.dart';
import 'scheda.dart';

/// Cosa aggiungere: foglio dal basso. [cartella] null = elenco principale (niente documenti).
Future<void> aggiungi(BuildContext context, int? cartella) async {
  final s = await scegli<String>(context, 'Aggiungi', [
    ('nota', Icons.sticky_note_2_rounded, 'Nota'),
    ('lista', Icons.checklist_rounded, 'Lista'),
    ('scheda', iconaSettore(modelloScelto?.icona ?? 'lavoro'),
        '${modelloScelto?.nomeScheda ?? 'Scheda lavori'} (righe, totale, PDF)'),
    ('conto', Icons.receipt_long_rounded, 'Conto da incassare (fattura e pagamenti)'),
    if (cartella == null) ('cliente', Icons.person_add_rounded, 'Cliente (la sua cartella)'),
    ('cartella', Icons.create_new_folder_rounded, cartella == null ? 'Cartella' : 'Sottocartella'),
    if (cartella != null) ...[
      ('scansione', Icons.document_scanner_rounded, 'Scansiona un documento'),
      ('pdf', Icons.picture_as_pdf_rounded, 'PDF'),
      ('foglio', Icons.grid_on_rounded, 'Nuovo foglio Excel da compilare'),
      ('excel', Icons.table_chart_rounded, 'Excel dal telefono'),
      ('file', Icons.attach_file_rounded, 'Altro file (Word, foto…)'),
    ],
  ]);
  if (s == null || !context.mounted) return;
  switch (s) {
    case 'nota':
      await nuovaNota(context, lista: false, cartella: cartella);
    case 'lista':
      await nuovaNota(context, lista: true, cartella: cartella);
    case 'scheda':
      final m = await modelloPerNuova(context);
      if (m != null && context.mounted) await nuovaNota(context, lista: false, scheda: m, cartella: cartella);
    case 'conto':
      await nuovaNota(context, lista: false, conto: true, cartella: cartella);
    case 'cliente':
      await vai(context, const SchermataModificaCartella(cliente: true));
    case 'cartella':
      await vai(context, SchermataModificaCartella(padre: cartella));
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
              body: Column(children: [
                TestataSemplice(titolo: 'Cartella', indietro: () => Navigator.maybePop(context)),
                const StatoVuoto(Icons.folder_off_rounded, 'Questa cartella non c\'è più', 'Guarda nel cestino'),
              ]),
            );
          }
          final cartelle = archivio.cartelleIn(id), note = archivio.noteIn(id), doc = archivio.documentiIn(id);
          final (k, n, d) = archivio.conteggio(id);
          final colore = coloreNota(c.colore).striscia;
          return Scaffold(
            floatingActionButton: pulsanteAggiungi(() => aggiungi(context, id)),
            body: Column(children: [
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
                  AzioneTk(impostazioni.griglia ? Icons.view_agenda_rounded : Icons.grid_view_rounded,
                      impostazioni.griglia ? 'Vedi in righe' : 'Vedi in griglia', () async {
                    await impostazioni.impostaGriglia(!impostazioni.griglia);
                    archivio.aggiornaVista();
                  }),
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
                        child: Column(children: [
                          if (c.telefono.isNotEmpty)
                            _Contatto(Icons.call_rounded, c.telefono, 'Chiama',
                                () => apriUri(context, Uri(scheme: 'tel', path: c.telefono.replaceAll(RegExp(r'[^\d+]'), '')), 'il telefono')),
                          if (c.email.isNotEmpty)
                            _Contatto(Icons.mail_rounded, c.email, 'Scrivi',
                                () => apriUri(context, Uri(scheme: 'mailto', path: c.email), 'la posta')),
                          if (c.indirizzo.isNotEmpty)
                            _Contatto(
                                Icons.place_rounded,
                                c.indirizzo,
                                'Mappa',
                                () => apriUri(
                                    context,
                                    uriMappa(c.indirizzo),
                                    'la mappa')),
                        ]),
                      ),
                      const SizedBox(height: 16),
                    ],
                    PulsantePreventivo(c),
                    if (cartelle.isEmpty && note.isEmpty && doc.isEmpty)
                      const StatoVuoto(Icons.folder_open_rounded, 'Cartella vuota',
                          'Tocca + per aggiungere sottocartelle, note, PDF ed Excel'),
                    if (cartelle.isNotEmpty) ...[
                      _Titolo('Cartelle', cartelle.length),
                      for (final x in cartelle) RigaCartella(x),
                      const SizedBox(height: 8),
                    ],
                    if (doc.isNotEmpty) ...[
                      _Titolo('Documenti', doc.length),
                      for (final x in doc) RigaDocumento(x),
                      const SizedBox(height: 8),
                    ],
                    if (note.isNotEmpty) ...[
                      _Titolo('Note', note.length),
                      ...elencoNote(note, mostraCartella: false),
                    ],
                  ],
                ),
              ),
            ]),
          );
        },
      );
}

class _Titolo extends StatelessWidget {
  const _Titolo(this.testo, this.n);
  final String testo;
  final int n;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
        child: Row(children: [TitoloSezione(testo), const Spacer(), TitoloSezione('$n')]),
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
        trailing: Text(azione, style: const TextStyle(color: accentoScuro, fontSize: 13, fontWeight: FontWeight.w800)),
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
            decoration: InputDecoration(labelText: nome, prefixIcon: Icon(icona))),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [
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
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    TextField(
                      controller: _nome,
                      autofocus: _v == null,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => _errore == null ? null : setState(() => _errore = null),
                      onSubmitted: (_) => _cliente ? null : _salva(),
                      decoration: InputDecoration(
                          labelText: _cliente ? 'Nome del cliente' : 'Nome della cartella',
                          prefixIcon: Icon(_cliente ? Icons.person_rounded : Icons.folder_rounded),
                          errorText: _errore),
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
                  ]),
                ),
                const SizedBox(height: 16),
                BottoneTk(testo: 'Salva', icona: Icons.check_rounded, onTap: _salva),
              ],
            ),
          ),
        ]),
      );
}
