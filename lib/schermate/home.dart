// Schermata principale: Note, Cartelle, Calendario, Cerca.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';

import '../app.dart';
import '../dati/formati.dart';
import '../dati/impostazioni.dart';
import '../dati/modelli.dart';
import '../dati/promemoria.dart';
import '../tema.dart';
import '../tk_pro.dart';
import 'cartella.dart';
import 'comuni.dart';
import 'coppia.dart';
import 'impostazioni.dart';
import 'scheda.dart';

class SchermataHome extends StatefulWidget {
  const SchermataHome({super.key, this.crash, this.scheda = 0, this.onPronta});

  final String? crash;
  final int scheda;

  /// Finito il benvenuto: si può aprire la nota toccata da una notifica o da un riquadro.
  final VoidCallback? onPronta;

  @override
  State<SchermataHome> createState() => _SchermataHomeState();
}

/// L'elenco della scheda ricorda a che punto era, con la sua PageStorageKey. Quello che scorre al suo
/// interno userebbe la stessa casella: il calendario leggeva i pixel dell'elenco come numero del mese
/// e finiva nel 2020 o nel 2023. Qui dentro non si ricorda niente.
class _SenzaMemoria extends PageStorageBucket {
  @override
  void writeState(BuildContext context, dynamic data, {Object? identifier}) {}

  @override
  dynamic readState(BuildContext context, {Object? identifier}) => null;
}

class _SchermataHomeState extends State<SchermataHome> with WidgetsBindingObserver {
  late int _scheda = widget.scheda;
  int? _colore;
  // all'apertura si vedono solo le note di oggi (se ce ne sono); «Tutte le note» mostra il resto
  bool _soloOggi = true;
  DateTime _giornoVista = DateTime.now();
  String _cerca = '';
  final _campoCerca = TextEditingController();
  DateTime _giorno = DateTime.now(), _mese = DateTime.now();
  final _senzaMemoria = _SenzaMemoria();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    archivio.archiviaScaduti();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final primoAvvio = !(proTk?.lic.benvenutoVisto ?? true);
      await benvenutoTk(context, righeExtra: const [
        'Note, clienti e documenti restano **su questo telefono**. Dalle Impostazioni puoi collegare il tuo **Google Drive** o fare una **copia di sicurezza**.'
      ]);
      if (!mounted) return;
      // al primo avvio: il settore, così le schede lavori nascono con i campi giusti (si può saltare)
      if (primoAvvio && impostazioni.settore.isEmpty) await scegliSettore(context, primoAvvio: true);
      if (!mounted) return;
      if (widget.crash != null) await _mostraCrash(widget.crash!);
      widget.onPronta?.call();
      if (!mounted) return;
      if (configTk.manifestUrl.isNotEmpty) proponiAggiornamento(context, avvisaSeAggiornata: false);
      invitoCaffe(context, puoMostrare: () => ModalRoute.of(context)?.isCurrent ?? false);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _campoCerca.dispose();
    super.dispose();
  }

  // si torna nell'app (magari il giorno dopo): via in Archivio i promemoria passati, e «Oggi» si rifà
  @override
  void didChangeAppLifecycleState(AppLifecycleState stato) {
    if (stato != AppLifecycleState.resumed) return;
    archivio.archiviaScaduti();
    final ora = DateTime.now();
    if (!DateUtils.isSameDay(ora, _giornoVista)) {
      _giornoVista = ora;
      _soloOggi = true; // un giorno nuovo: di nuovo solo le note di oggi
    }
    if (mounted) setState(() {});
  }

  Future<void> _mostraCrash(String testo) => showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text("L'app si era chiusa per un errore"),
          content: const Text(
              'Le tue note sono al sicuro. Se succede ancora, premi «Copia i dettagli» e mandali a TecnikGeek.'),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: testo));
                avviso(context, 'Copiato: incollalo in un messaggio a TecnikGeek');
              },
              child: const Text('Copia i dettagli'),
            ),
            FilledButton(onPressed: () => Navigator.pop(d), child: const Text('Continua')),
          ],
        ),
      );

  Future<void> _ordina() async {
    final o = await scegli<Ordine>(
        context, 'Ordina le note', [for (final o in Ordine.values) (o, _icone[o]!, o.etichetta)],
        attuale: impostazioni.ordine);
    if (o == null) return;
    await impostazioni.impostaOrdine(o);
    if (mounted) setState(() {});
  }

  static const _icone = {
    Ordine.modifica: Icons.schedule_rounded,
    Ordine.creazione: Icons.event_rounded,
    Ordine.titolo: Icons.sort_by_alpha_rounded,
    Ordine.colore: Icons.palette_rounded,
    Ordine.promemoria: Icons.alarm_rounded,
  };

  static const _sottotitoli = ['Note e liste', 'Clienti e cartelle', 'Promemoria', 'Cerca ovunque'];

  Future<List<(String, String)>> _dati() async => [
        ('Note e liste', '${archivio.note.length + archivio.archiviate.length}'),
        ('Cartelle', '${archivio.cartelle.length}'),
        ('Documenti', '${archivio.documenti.length}'),
      ];

  void _piu() {
    switch (_scheda) {
      case 2:
        final o = DateTime.now();
        var q = DateTime(_giorno.year, _giorno.month, _giorno.day, 9);
        if (!q.isAfter(o)) q = isSameDay(_giorno, o) ? o.add(const Duration(hours: 1)) : q;
        // giorno passato: nota senza promemoria
        promemoria?.permesso();
        nuovaNota(context, lista: false, promemoria: q.isAfter(o) ? q.millisecondsSinceEpoch : 0);
      default:
        aggiungi(context, null);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        // «indietro» dalle altre schede torna alle note, poi esce
        canPop: _scheda == 0,
        onPopInvokedWithResult: (uscita, _) {
          if (!uscita) setState(() => _scheda = 0);
        },
        child: ListenableBuilder(
          listenable: archivio,
          builder: (context, _) => Scaffold(
            floatingActionButton: _scheda == 3 ? null : pulsanteAggiungi(_piu),
            bottomNavigationBar: NavigationBarTheme(
              data: NavigationBarThemeData(
                backgroundColor: bianco,
                indicatorColor: accentoChiaro,
                height: 64,
                labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: s.contains(WidgetState.selected) ? accentoScuro : grigio500)),
                iconTheme: WidgetStateProperty.resolveWith(
                    (s) => IconThemeData(color: s.contains(WidgetState.selected) ? accentoScuro : grigio500)),
              ),
              child: NavigationBar(
                selectedIndex: _scheda,
                onDestinationSelected: (i) => setState(() {
                  // il calendario si apre sempre sul mese di oggi
                  if (i == 2 && _scheda != 2) _vaiAOggi();
                  _scheda = i;
                }),
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.sticky_note_2_rounded), label: 'Note'),
                  NavigationDestination(icon: Icon(Icons.folder_shared_rounded), label: 'Cartelle'),
                  NavigationDestination(icon: Icon(Icons.calendar_month_rounded), label: 'Calendario'),
                  NavigationDestination(icon: Icon(Icons.search_rounded), label: 'Cerca'),
                ],
              ),
            ),
            body: Column(children: [
              Testata(
                sottotitolo: _sottotitoli[_scheda],
                azioni: [
                  if (_scheda == 0) ...[
                    AzioneTk(impostazioni.griglia ? Icons.view_agenda_rounded : Icons.grid_view_rounded,
                        impostazioni.griglia ? 'Vedi in righe' : 'Vedi in griglia', () async {
                      await impostazioni.impostaGriglia(!impostazioni.griglia);
                      if (mounted) setState(() {});
                    }),
                  ],
                  AzioneTk(Icons.settings_rounded, 'Impostazioni', () => vai(context, const SchermataImpostazioni())),
                  AzioneTk(Icons.info, 'Informazioni', () => apriInformazioni(context, righe: _dati)),
                ],
                sotto: _scheda == 3
                    ? TextField(
                        controller: _campoCerca,
                        autofocus: true,
                        onChanged: (t) => setState(() => _cerca = t.trim().toLowerCase()),
                        decoration: const InputDecoration(
                            hintText: 'Cerca note, clienti, documenti…',
                            prefixIcon: Icon(Icons.search_rounded),
                            isDense: true),
                      )
                    : null,
              ),
              // barretta sottile mentre arrivano o partono le novità dagli altri telefoni
              ListenableBuilder(
                listenable: regista,
                builder: (_, _) => SizedBox(
                  height: 3,
                  child: regista.inCorso
                      ? LinearProgressIndicator(minHeight: 3, color: accentoScuro, backgroundColor: accentoChiaro)
                      : null,
                ),
              ),
              const RiquadroArrivo(),
              const RiquadroSapevi(),
              Expanded(
                child: ListView(
                  key: PageStorageKey(_scheda),
                  padding: EdgeInsets.fromLTRB(14, 14, 14, _scheda == 3 ? 24 : 96),
                  children: [
                    for (final w in switch (_scheda) { 0 => _note(), 1 => _cartelle(), 2 => _calendario(), _ => _ricerca() })
                      PageStorage(key: w.key, bucket: _senzaMemoria, child: w),
                  ],
                ),
              ),
            ]),
          ),
        ),
      );

  List<Widget> _note() {
    final tutte = archivio.note;
    final colori = tutte.map((n) => n.colore).toSet();
    if (_colore != null && !colori.contains(_colore)) _colore = null;
    final viste = tutte.where((n) => _colore == null || n.colore == _colore).toList();
    // gli appuntamenti di oggi in evidenza, ripetuti compresi, in ordine d'orario
    final ora = DateTime.now();
    int minuti(Nota n) {
      if (!cadeIl(n, ora)) return -1; // la scadenza di una rata non ha un orario: in cima
      final d = DateTime.fromMillisecondsSinceEpoch(n.promemoria);
      return d.hour * 60 + d.minute;
    }
    final oggi = [
      ...tutte.where((n) => cadeIl(n, ora) || scadeIl(n, ora)),
      ...archivio.archiviate.where((n) => cadeIl(n, ora)),
    ]
      ..sort((a, b) => minuti(a).compareTo(minuti(b)));
    if (_soloOggi && oggi.isNotEmpty) {
      return [
        _Oggi(oggi),
        Row(children: [
          Expanded(
            child: _Tasto(onTap: () => setState(() => _soloOggi = false), children: [
              const Icon(Icons.sticky_note_2_rounded, size: 17, color: grigio500),
              const SizedBox(width: 6),
              Text('Tutte le note (${tutte.length})',
                  style: const TextStyle(color: navy3, fontSize: 13, fontWeight: FontWeight.w700)),
            ]),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _Tasto(onTap: () => vai(context, const SchermataArchivio()), children: [
              const Icon(Icons.archive_rounded, size: 17, color: grigio500),
              const SizedBox(width: 6),
              Text('Archivio${archivio.archiviate.isEmpty ? '' : ' (${archivio.archiviate.length})'}',
                  style: const TextStyle(color: navy3, fontSize: 13, fontWeight: FontWeight.w700)),
            ]),
          ),
        ]),
      ];
    }
    return [
      if (colori.length > 1 || oggi.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SizedBox(
            height: 36,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              if (oggi.isNotEmpty)
                _Filtro('Oggi (${oggi.length})', accento, false, () => setState(() {
                      _soloOggi = true;
                      _colore = null;
                    })),
              _Filtro('Tutte', null, _colore == null, () => setState(() => _colore = null)),
              for (var i = 0; i < coloriNota.length; i++)
                if (colori.contains(i))
                  _Filtro(coloriNota[i].nome, coloriNota[i].striscia, _colore == i, () => setState(() => _colore = i)),
            ]),
          ),
        ),
      // l'ordine e l'Archivio a portata di mano, sulla prima schermata
      if (tutte.length > 1 || archivio.archiviate.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            if (tutte.length > 1)
              Expanded(
                child: _Tasto(onTap: _ordina, children: [
                  Icon(_icone[impostazioni.ordine], size: 17, color: grigio500),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(impostazioni.ordine.etichetta,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: navy3, fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
                  const Icon(Icons.arrow_drop_down_rounded, color: grigio500),
                ]),
              ),
            if (tutte.length > 1) const SizedBox(width: 8),
            Expanded(
              child: _Tasto(onTap: () => vai(context, const SchermataArchivio()), children: [
                const Icon(Icons.archive_rounded, size: 17, color: grigio500),
                const SizedBox(width: 6),
                Text('Archivio${archivio.archiviate.isEmpty ? '' : ' (${archivio.archiviate.length})'}',
                    style: const TextStyle(color: navy3, fontSize: 13, fontWeight: FontWeight.w700)),
              ]),
            ),
          ]),
        ),
      if (viste.isEmpty)
        const StatoVuoto(Icons.sticky_note_2_rounded, 'Nessuna nota', 'Tocca + per scrivere la prima')
      else
        ...elencoNote(viste),
    ];
  }

  List<Widget> _cartelle() {
    final c = archivio.cartelleIn(null);
    final clienti = c.where((x) => x.cliente).toList(), altre = c.where((x) => !x.cliente).toList();
    return [
      if (c.isEmpty)
        const StatoVuoto(Icons.folder_shared_rounded, 'Nessuna cartella',
            'Tocca + per creare un cliente: nella sua cartella metti sottocartelle, note, PDF ed Excel'),
      if (clienti.isNotEmpty) ...[
        const Padding(padding: EdgeInsets.fromLTRB(4, 2, 4, 8), child: TitoloSezione('Clienti')),
        for (final x in clienti) RigaCartella(x),
        const SizedBox(height: 8),
      ],
      if (altre.isNotEmpty) ...[
        const Padding(padding: EdgeInsets.fromLTRB(4, 2, 4, 8), child: TitoloSezione('Altre cartelle')),
        for (final x in altre) RigaCartella(x),
      ],
    ];
  }

  Widget _freccia(IconData i) => Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
            color: grigio50, border: Border.all(color: grigio200), borderRadius: BorderRadius.circular(10)),
        child: Icon(i, color: navy, size: 20),
      );

  void _vaiAOggi() {
    final o = DateTime.now();
    _giorno = o;
    _mese = o;
  }

  List<Widget> _calendario() {
    final note = archivio.note.where((n) => n.promemoria > 0).toList();
    // le rate da incassare, giorno per giorno: si leggono una volta sola per tutto il mese
    final rate = [
      for (final n in archivio.note)
        for (final r in rateAperte(n)) (n, r.giorno)
    ];
    List<Nota> scadono(DateTime g) => {for (final (n, d) in rate) if (isSameDay(d, g)) n}.toList();
    final conScadenza = scadono(_giorno);
    final oggi = note.where((n) => cadeIl(n, _giorno)).toList()
      ..sort((a, b) => ora(DateTime.fromMillisecondsSinceEpoch(a.promemoria))
          .compareTo(ora(DateTime.fromMillisecondsSinceEpoch(b.promemoria))));
    Widget riga(String quando, Nota n) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 52,
            child: Padding(
              padding: const EdgeInsets.only(top: 19),
              child: Text(quando, style: const TextStyle(color: accentoScuro, fontWeight: FontWeight.w800)),
            ),
          ),
          Expanded(child: RigaNota(n)),
        ]);
    return [
      CardTk(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
        child: TableCalendar<Nota>(
          locale: 'it_IT',
          firstDay: DateTime(2020),
          lastDay: DateTime(DateTime.now().year + 21),
          focusedDay: _mese,
          startingDayOfWeek: StartingDayOfWeek.monday,
          availableGestures: AvailableGestures.horizontalSwipe,
          availableCalendarFormats: const {CalendarFormat.month: 'Mese'},
          rowHeight: 46,
          daysOfWeekHeight: 26,
          daysOfWeekStyle: DaysOfWeekStyle(
            dowTextFormatter: (d, l) => DateFormat.E(l).format(d).toUpperCase(),
            weekdayStyle: const TextStyle(color: grigio400, fontSize: 11, fontWeight: FontWeight.w800),
            weekendStyle: const TextStyle(color: grigio400, fontSize: 11, fontWeight: FontWeight.w800),
          ),
          selectedDayPredicate: (d) => isSameDay(d, _giorno),
          onDaySelected: (d, f) => setState(() {
            _giorno = d;
            _mese = f;
          }),
          // con setState: se il calendario si ricrea scorrendo la pagina, riparte dal mese che si guardava
          onPageChanged: (f) => setState(() => _mese = f),
          eventLoader: (d) => [...note.where((n) => cadeIl(n, d)), ...scadono(d)],
          // come CalendarioTk dei programmi per computer
          headerStyle: HeaderStyle(
              titleCentered: true,
              formatButtonVisible: false,
              leftChevronIcon: _freccia(Icons.chevron_left_rounded),
              rightChevronIcon: _freccia(Icons.chevron_right_rounded),
              titleTextStyle: const TextStyle(color: navy, fontSize: 16, fontWeight: FontWeight.w800)),
          calendarStyle: const CalendarStyle(
            outsideDaysVisible: true,
            cellMargin: EdgeInsets.all(4),
            markersMaxCount: 1,
            markerSize: 5,
            markerDecoration: BoxDecoration(color: accento, shape: BoxShape.circle),
            defaultDecoration: BoxDecoration(borderRadius: BorderRadius.all(Radius.circular(12))),
            weekendDecoration: BoxDecoration(borderRadius: BorderRadius.all(Radius.circular(12))),
            outsideDecoration: BoxDecoration(borderRadius: BorderRadius.all(Radius.circular(12))),
            holidayDecoration: BoxDecoration(borderRadius: BorderRadius.all(Radius.circular(12))),
            disabledDecoration: BoxDecoration(borderRadius: BorderRadius.all(Radius.circular(12))),
            selectedDecoration: BoxDecoration(color: accento, borderRadius: BorderRadius.all(Radius.circular(12))),
            todayDecoration: BoxDecoration(
                color: accentoChiaro, border: Border.fromBorderSide(BorderSide(color: accento, width: 1.6)), borderRadius: BorderRadius.all(Radius.circular(12))),
            defaultTextStyle: TextStyle(color: navy, fontWeight: FontWeight.w700),
            weekendTextStyle: TextStyle(color: navy, fontWeight: FontWeight.w700),
            outsideTextStyle: TextStyle(color: grigio300),
            selectedTextStyle: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
            todayTextStyle: TextStyle(color: accentoScuro, fontWeight: FontWeight.w800),
          ),
        ),
      ),
      // torna al giorno di oggi da qualsiasi mese
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Center(
            child: SizedBox(
              width: 160,
              child: _Tasto(onTap: () => setState(_vaiAOggi), children: const [
                Icon(Icons.today_rounded, size: 17, color: accento),
                SizedBox(width: 6),
                Text('Oggi', style: TextStyle(color: navy3, fontSize: 13, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ),
      const SizedBox(height: 16),
      if (oggi.isEmpty && conScadenza.isEmpty)
        const StatoVuoto(Icons.event_available_rounded, 'Nessun promemoria', 'Tocca + per aggiungerne uno a questo giorno')
      else ...[
        for (final n in conScadenza) riga('Scade', n),
        for (final n in oggi) riga(ora(DateTime.fromMillisecondsSinceEpoch(n.promemoria)), n),
      ],
    ];
  }

  List<Widget> _ricerca() {
    if (_cerca.isEmpty) {
      return const [StatoVuoto(Icons.search_rounded, 'Cosa cerchi?', 'Una parola, un cliente, il nome di un file')];
    }
    bool c(String t) => t.toLowerCase().contains(_cerca);
    final cartelle = archivio.cartelle.where((x) => c(x.nome) || c(x.telefono) || c(x.email) || c(x.indirizzo)).toList();
    final doc = archivio.documenti.where((x) => c(x.nome)).toList();
    // il testo delle note protette non si cerca
    final note = [...archivio.note, ...archivio.archiviate]
        .where((x) => c(x.titolo) || (!x.protetta && c(x.comeTesto)))
        .toList();
    Widget t(String x) => Padding(padding: const EdgeInsets.fromLTRB(4, 2, 4, 8), child: TitoloSezione(x));
    return [
      if (cartelle.isEmpty && doc.isEmpty && note.isEmpty)
        const StatoVuoto(Icons.search_off_rounded, 'Nessun risultato', 'Prova con un\'altra parola'),
      if (cartelle.isNotEmpty) ...[t('Cartelle'), for (final x in cartelle) RigaCartella(x), const SizedBox(height: 8)],
      if (doc.isNotEmpty) ...[
        t('Documenti'),
        for (final x in doc) RigaDocumento(x, mostraCartella: true),
        const SizedBox(height: 8)
      ],
      if (note.isNotEmpty) ...[t('Note'), ...elencoNote(note)],
    ];
  }
}

/// Il riquadro in cima alle note: gli appuntamenti di oggi.
class _Oggi extends StatelessWidget {
  const _Oggi(this.note);

  final List<Nota> note;

  @override
  Widget build(BuildContext context) {
    final giorno = DateFormat('EEEE d MMMM', 'it_IT').format(DateTime.now());
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      decoration: BoxDecoration(
        color: accento.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accento.withValues(alpha: .35), width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Row(children: [
            const Icon(Icons.today_rounded, size: 20, color: accento),
            const SizedBox(width: 8),
            const Text('Oggi', style: TextStyle(color: accento, fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(giorno,
                  overflow: TextOverflow.ellipsis, style: const TextStyle(color: grigio500, fontSize: 13)),
            ),
            Text(note.length == 1 ? '1 appuntamento' : '${note.length} appuntamenti',
                style: const TextStyle(color: navy3, fontSize: 12, fontWeight: FontWeight.w700)),
          ]),
        ),
        for (final n in note) RigaNota(n),
      ]),
    );
  }
}

/// Tasto bianco della prima schermata (ordine, Archivio).
class _Tasto extends StatelessWidget {
  const _Tasto({required this.onTap, required this.children});

  final VoidCallback onTap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
        color: bianco,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox(
            height: 40,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: children),
          ),
        ),
      );
}

class _Filtro extends StatelessWidget {
  const _Filtro(this.testo, this.colore, this.attivo, this.onTap);

  final String testo;
  final Color? colore;
  final bool attivo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Material(
          color: attivo ? navy : bianco,
          shape: StadiumBorder(side: BorderSide(color: attivo ? navy : grigio200)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                if (colore != null) ...[
                  Container(
                      width: 11, height: 11, decoration: BoxDecoration(color: colore, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                ],
                Text(testo,
                    style: TextStyle(
                        color: attivo ? bianco : grigio500, fontSize: 12.5, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        ),
      );
}
