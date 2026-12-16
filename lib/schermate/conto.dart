// Conto da incassare dentro una nota: numero e importo della fattura, i pagamenti con la data,
// le eventuali rate con le scadenze (che avvisano da sole) e quanto resta da avere.
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../app.dart';
import '../dati/conto.dart';
import '../dati/promemoria.dart' show giorniPrimaScadenza;
import '../tema.dart';
import 'scegli_giorno.dart';

/// «1.000,00» (senza il simbolo): come si riscrive un importo in un campo.
String importoNelCampo(int centesimi) => centesimi == 0 ? '' : euro(centesimi).replaceAll(' €', '');

DateTime _oggi() {
  final o = DateTime.now();
  return DateTime(o.year, o.month, o.day);
}

/// Giorni da oggi a [d], senza farsi ingannare dall'ora legale.
int _fraGiorni(DateTime d) {
  final o = DateTime.now();
  return DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(o.year, o.month, o.day)).inDays;
}

/// «scade oggi», «scade il 12/12», «scaduta il 12/12» (con l'anno solo se non è questo).
String scadenzaBreve(DateTime d) {
  final fra = _fraGiorni(d);
  if (fra == 0) return 'scade oggi';
  final g = giornoScritto(d);
  return '${fra < 0 ? 'scaduta' : 'scade'} il ${d.year == DateTime.now().year ? g.substring(0, 5) : g}';
}

/// Manda il riepilogo al cliente: si apre la condivisione del telefono (WhatsApp, SMS, email…).
Future<void> condividiConto(Conto c, String cliente) => SharePlus.instance.share(ShareParams(text: c.riepilogo(cliente)));

class PannelloConto extends StatefulWidget {
  const PannelloConto(this.conto, {super.key, required this.colore, required this.cambiato, required this.cliente});

  final Conto conto;
  final Color colore;
  final VoidCallback cambiato;

  /// Il titolo della nota (nome del cliente), letto al momento di condividere.
  final String Function() cliente;

  @override
  State<PannelloConto> createState() => _PannelloContoState();
}

class _PannelloContoState extends State<PannelloConto> {
  Conto get c => widget.conto;
  late final _fattura = TextEditingController(text: c.fattura);
  late final _importo = TextEditingController(text: importoNelCampo(c.importo));
  String? _erroreImporto;

  @override
  void dispose() {
    _fattura.dispose();
    _importo.dispose();
    super.dispose();
  }

  void _nuovoImporto(String t) {
    final v = t.trim().isEmpty ? 0 : centesimiDa(t);
    setState(() => _erroreImporto = v == null ? 'Scrivi solo l\'importo, es. 1000 o 1.250,50' : null);
    if (v == null) return;
    c.importo = v;
    widget.cambiato();
  }

  Future<void> _pagamento([Pagamento? p]) async {
    final r = await showDialog<_Esito>(context: context, builder: (_) => _FinestraPagamento(p));
    if (r == null || !mounted) return;
    if (r.elimina) {
      if (!await conferma(context, 'Togliere questo pagamento?',
          '${giornoScritto(p!.giorno)} — ${euro(p.centesimi)}', si: 'Togli')) {
        return;
      }
      c.pagamenti.remove(p);
    } else if (p == null) {
      c.pagamenti.add(Pagamento(r.giorno, r.centesimi));
    } else {
      p
        ..giorno = r.giorno
        ..centesimi = r.centesimi;
    }
    c.ordina();
    widget.cambiato();
    if (!mounted || p != null || r.elimina) return;
    // appena arrivati i soldi: il riepilogo al cliente, così ha anche lui il promemoria
    final manda = await conferma(
        context,
        c.saldato ? 'Conto saldato!' : 'Pagamento salvato',
        'Mandi il riepilogo al cliente? Così vede anche lui quanto ha dato e ${c.saldato ? 'che è tutto saldato' : 'quanto resta'}.',
        si: 'Manda',
        pericolo: false);
    if (manda && mounted) await _manda();
  }

  // ── rate ──
  Future<void> _rateCambiate(bool avvisa) async {
    c.ordina();
    widget.cambiato();
    setState(() {});
    if (!avvisa) return;
    final si = await promemoria?.permesso() ?? true;
    if (!mounted) return;
    avviso(
        context,
        si
            ? 'Ti avviso $giorniPrimaScadenza giorni prima e il giorno della scadenza, alle 9'
            : 'Le notifiche sono spente: accendile nelle impostazioni del telefono per sapere quando scade una rata.');
  }

  Future<void> _rata([Rata? r]) async {
    final manca = c.importo - c.totaleRate;
    final e = await showDialog<_Esito>(
        context: context,
        builder: (_) => _FinestraPagamento.rata(
            nuova: r == null,
            centesimi: r?.centesimi ?? (manca > 0 ? manca : 0),
            giorno: r?.giorno ?? piuMesi(c.rate.isEmpty ? _oggi() : c.rate.last.giorno, 1)));
    if (e == null || !mounted) return;
    if (e.elimina) {
      if (!await conferma(context, 'Togliere questa scadenza?', '${giornoScritto(r!.giorno)} — ${euro(r.centesimi)}',
          si: 'Togli')) {
        return;
      }
      c.rate.remove(r);
    } else if (r == null) {
      c.rate.add(Rata(e.giorno, e.centesimi));
    } else {
      r
        ..giorno = e.giorno
        ..centesimi = e.centesimi;
    }
    if (mounted) await _rateCambiate(!e.elimina);
  }

  Future<void> _dividi() async {
    if (c.importo <= 0) {
      avviso(context, 'Prima scrivi l\'importo della fattura.');
      return;
    }
    final e = await showDialog<(int, DateTime)>(
        context: context, builder: (_) => _FinestraRate(importo: c.importo, sostituisce: c.rate.isNotEmpty));
    if (e == null || !mounted) return;
    c.dividi(e.$1, e.$2);
    await _rateCambiate(true);
  }

  List<Widget> _scadenze() {
    final mancanti = c.mancanti;
    final differenza = c.importo - c.totaleRate;
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(children: [
          const TitoloSezione('Rate e scadenze'),
          const Spacer(),
          TitoloSezione('${c.rate.length}'),
        ]),
      ),
      const SizedBox(height: 8),
      if (c.rate.isEmpty)
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 2, 4, 6),
          child: Text('Il cliente paga a rate? Scrivi quante sono e quando scadono: ti avviso io prima di ogni scadenza.',
              style: TextStyle(color: grigio500, fontSize: 13.5, height: 1.4)),
        )
      else
        CardTk(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            for (final (i, r) in c.rate.indexed) ...[
              if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
              _RigaRata(r, c.saldato ? 0 : mancanti[i], colore: widget.colore, onTap: () => _rata(r)),
            ],
          ]),
        ),
      if (c.rate.isNotEmpty && c.importo > 0 && differenza != 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(
              differenza > 0
                  ? 'Le rate fanno ${euro(c.totaleRate)}: mancano ${euro(differenza)} per arrivare alla fattura.'
                  : 'Le rate fanno ${euro(c.totaleRate)}: ${euro(-differenza)} in più della fattura.',
              style: const TextStyle(color: rosso, fontSize: 13, fontWeight: FontWeight.w700, height: 1.35)),
        ),
      const SizedBox(height: 12),
      BottoneTk(testo: 'Dividi in rate', icona: Icons.calendar_month_rounded, chiaro: true, onTap: _dividi),
      const SizedBox(height: 10),
      BottoneTk(testo: 'Aggiungi una scadenza', icona: Icons.add_rounded, chiaro: true, onTap: () => _rata()),
      const SizedBox(height: 18),
    ];
  }

  Future<void> _manda() async {
    try {
      await condividiConto(c, widget.cliente());
    } catch (_) {
      if (mounted) avviso(context, 'Non sono riuscito ad aprire la condivisione. Riprova.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final resta = c.resta;
    final coloreResta = c.importo == 0 ? navy : (resta <= 0 ? verde : accentoScuro);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 6),
      CardTk(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            controller: _fattura,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.next,
            onChanged: (t) {
              c.fattura = t.trim();
              widget.cambiato();
            },
            decoration: const InputDecoration(labelText: 'Numero della fattura', prefixIcon: Icon(Icons.receipt_long_rounded)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _importo,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: _nuovoImporto,
            decoration: InputDecoration(
                labelText: 'Importo della fattura',
                prefixIcon: const Icon(Icons.euro_rounded),
                errorText: _erroreImporto),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      CardTk(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: _Cifra('Fattura', euro(c.importo), navy)),
            Expanded(child: _Cifra('Pagato', euro(c.pagato), verde)),
          ]),
          const Divider(height: 26),
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(resta < 0 ? 'PAGATO IN PIÙ' : 'RESTA DA AVERE',
                    style: const TextStyle(color: grigio500, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: .6)),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(euro(resta.abs()),
                      style: TextStyle(color: coloreResta, fontSize: 30, fontWeight: FontWeight.w900)),
                ),
              ]),
            ),
            if (c.saldato) const Pilla('SALDATO', verde),
          ]),
        ]),
      ),
      const SizedBox(height: 18),
      ..._scadenze(),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(children: [
          const TitoloSezione('Pagamenti'),
          const Spacer(),
          TitoloSezione('${c.pagamenti.length}'),
        ]),
      ),
      const SizedBox(height: 8),
      if (c.pagamenti.isEmpty)
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 2, 4, 6),
          child: Text('Ogni volta che il cliente ti dà qualcosa, aggiungi il pagamento: il resto si calcola da solo.',
              style: TextStyle(color: grigio500, fontSize: 13.5, height: 1.4)),
        )
      else
        CardTk(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            for (final (i, p) in c.pagamenti.indexed) ...[
              if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                leading: Icon(Icons.payments_rounded, color: widget.colore),
                title: Text(euro(p.centesimi), style: const TextStyle(color: navy, fontWeight: FontWeight.w800)),
                subtitle: Text(giornoScritto(p.giorno), style: const TextStyle(color: grigio500, fontWeight: FontWeight.w600)),
                trailing: const Icon(Icons.edit_rounded, size: 19, color: grigio400),
                onTap: () => _pagamento(p),
              ),
            ],
          ]),
        ),
      const SizedBox(height: 12),
      BottoneTk(testo: 'Aggiungi un pagamento', icona: Icons.add_rounded, onTap: () => _pagamento()),
      const SizedBox(height: 10),
      BottoneTk(
          testo: 'Manda il riepilogo al cliente',
          icona: Icons.share_rounded,
          chiaro: true,
          onTap: c.importo == 0 && c.pagamenti.isEmpty ? null : _manda),
    ]);
  }
}

class _Cifra extends StatelessWidget {
  const _Cifra(this.etichetta, this.valore, this.colore);
  final String etichetta, valore;
  final Color colore;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(etichetta.toUpperCase(),
            style: const TextStyle(color: grigio500, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: .6)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(valore, style: TextStyle(color: colore, fontSize: 18, fontWeight: FontWeight.w800)),
        ),
      ]);
}

/// Una rata: quanto, quando scade e a che punto è.
class _RigaRata extends StatelessWidget {
  const _RigaRata(this.r, this.manca, {required this.colore, required this.onTap});
  final Rata r;
  final int manca;
  final Color colore;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fra = _fraGiorni(r.giorno);
    final (stato, tinta) = manca == 0
        ? ('Pagata', verde)
        : fra < 0
            ? ('Scaduta', rosso)
            : fra == 0
                ? ('Oggi', accentoScuro)
                : (fra == 1 ? 'Domani' : 'Fra $fra giorni', fra <= giorniPrimaScadenza ? accentoScuro : grigio500);
    return ListTile(
      leading: Icon(manca == 0 ? Icons.check_circle_rounded : Icons.event_rounded, color: manca == 0 ? verde : colore),
      title: Text(euro(r.centesimi), style: const TextStyle(color: navy, fontWeight: FontWeight.w800)),
      subtitle: Text(
          giornoScritto(r.giorno) + (manca > 0 && manca < r.centesimi ? '\nMancano ${euro(manca)}' : ''),
          style: const TextStyle(color: grigio500, fontWeight: FontWeight.w600)),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Pilla(stato, tinta, piena: manca == 0 || fra <= giorniPrimaScadenza),
        const SizedBox(width: 10),
        const Icon(Icons.edit_rounded, size: 19, color: grigio400),
      ]),
      onTap: onTap,
    );
  }
}

/// Quante rate e quando scade la prima: le altre vengono una al mese.
class _FinestraRate extends StatefulWidget {
  const _FinestraRate({required this.importo, required this.sostituisce});
  final int importo;
  final bool sostituisce;

  @override
  State<_FinestraRate> createState() => _FinestraRateState();
}

class _FinestraRateState extends State<_FinestraRate> {
  int _quante = 2;
  late DateTime _prima = piuMesi(_oggi(), 1);

  Future<void> _cambiaGiorno() async {
    final o = DateTime.now();
    final g = await scegliGiorno(context, iniziale: _prima, primo: DateTime(o.year - 10), ultimo: DateTime(o.year + 10));
    if (g != null && mounted) setState(() => _prima = DateTime(g.year, g.month, g.day));
  }

  @override
  Widget build(BuildContext context) {
    const nota = TextStyle(color: grigio500, fontSize: 13.5, height: 1.4);
    return AlertDialog(
      backgroundColor: bianco,
      title: const Text('Dividi in rate', style: TextStyle(color: navy, fontWeight: FontWeight.w800)),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            IconButton.filledTonal(
                tooltip: 'Una rata in meno',
                onPressed: _quante > 2 ? () => setState(() => _quante--) : null,
                icon: const Icon(Icons.remove_rounded)),
            Expanded(
              child: Text('$_quante rate',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: navy, fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            IconButton.filledTonal(
                tooltip: 'Una rata in più',
                onPressed: _quante < 36 ? () => setState(() => _quante++) : null,
                icon: const Icon(Icons.add_rounded)),
          ]),
          const SizedBox(height: 14),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _cambiaGiorno,
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'La prima scade il', prefixIcon: Icon(Icons.event_rounded)),
              child: Text(giornoScritto(_prima), style: const TextStyle(color: navy, fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(height: 12),
          Text(
              '${euro(widget.importo ~/ _quante)} l\'una, una al mese. Poi tocca una rata per cambiarne giorno o importo.'
              '${widget.sostituisce ? '\nLe scadenze di adesso vengono sostituite.' : ''}',
              style: nota),
        ]),
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annulla')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: accento, foregroundColor: bianco),
          onPressed: () => Navigator.pop(context, (_quante, _prima)),
          child: const Text('Dividi'),
        ),
      ],
    );
  }
}

class _Esito {
  _Esito(this.giorno, this.centesimi, {this.elimina = false});
  final DateTime giorno;
  final int centesimi;
  final bool elimina;
}

/// Importo e giorno di un pagamento (oggi, se è nuovo) oppure di una rata.
class _FinestraPagamento extends StatefulWidget {
  _FinestraPagamento(Pagamento? p)
      : nuova = p == null,
        rata = false,
        centesimi = p?.centesimi ?? 0,
        giorno = p?.giorno ?? _oggi();

  const _FinestraPagamento.rata({required this.nuova, required this.centesimi, required this.giorno}) : rata = true;

  final bool nuova, rata;
  final int centesimi;
  final DateTime giorno;

  @override
  State<_FinestraPagamento> createState() => _FinestraPagamentoState();
}

class _FinestraPagamentoState extends State<_FinestraPagamento> {
  late final _importo = TextEditingController(text: importoNelCampo(widget.centesimi));
  late DateTime _giorno = widget.giorno;
  String? _errore;

  @override
  void dispose() {
    _importo.dispose();
    super.dispose();
  }

  void _ok() {
    final v = centesimiDa(_importo.text);
    if (v == null || v <= 0) {
      setState(() => _errore = widget.rata ? 'Scrivi quanto deve darti, es. 250' : 'Scrivi quanto ti ha dato, es. 200 o 150,50');
      return;
    }
    Navigator.pop(context, _Esito(_giorno, v));
  }

  Future<void> _cambiaGiorno() async {
    final o = DateTime.now();
    final g = await scegliGiorno(context, iniziale: _giorno, primo: DateTime(o.year - 10), ultimo: DateTime(o.year + 10));
    if (g != null && mounted) setState(() => _giorno = DateTime(g.year, g.month, g.day));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: bianco,
        title: Text(
            widget.rata
                ? (widget.nuova ? 'Nuova scadenza' : 'Scadenza')
                : (widget.nuova ? 'Nuovo pagamento' : 'Pagamento'),
            style: const TextStyle(color: navy, fontWeight: FontWeight.w800)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _importo,
            autofocus: widget.nuova,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => _errore == null ? null : setState(() => _errore = null),
            onSubmitted: (_) => _ok(),
            decoration: InputDecoration(
                labelText: widget.rata ? 'Importo della rata' : 'Quanto ti ha dato',
                prefixIcon: const Icon(Icons.euro_rounded), errorText: _errore),
          ),
          const SizedBox(height: 12),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _cambiaGiorno,
            child: InputDecorator(
              decoration: InputDecoration(
                  labelText: widget.rata ? 'Scade il' : 'Giorno', prefixIcon: const Icon(Icons.event_rounded)),
              child: Text(giornoScritto(_giorno), style: const TextStyle(color: navy, fontWeight: FontWeight.w700)),
            ),
          ),
        ]),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          if (!widget.nuova)
            TextButton(
              onPressed: () => Navigator.pop(context, _Esito(_giorno, 0, elimina: true)),
              child: const Text('Togli', style: TextStyle(color: rosso, fontWeight: FontWeight.w700)),
            )
          else
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annulla')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: accento, foregroundColor: bianco),
            onPressed: _ok,
            child: const Text('Salva'),
          ),
        ],
      );
}
