// Conto da incassare dentro una nota: numero e importo della fattura, i pagamenti con la data,
// e quanto resta da avere, ricalcolato a ogni pagamento.
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../dati/conto.dart';
import '../tema.dart';
import 'scegli_giorno.dart';

/// «1.000,00» (senza il simbolo): come si riscrive un importo in un campo.
String importoNelCampo(int centesimi) => centesimi == 0 ? '' : euro(centesimi).replaceAll(' €', '');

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

class _Esito {
  _Esito(this.giorno, this.centesimi, {this.elimina = false});
  final DateTime giorno;
  final int centesimi;
  final bool elimina;
}

/// Importo e giorno di un pagamento (oggi, se è nuovo).
class _FinestraPagamento extends StatefulWidget {
  const _FinestraPagamento(this.p);
  final Pagamento? p;

  @override
  State<_FinestraPagamento> createState() => _FinestraPagamentoState();
}

class _FinestraPagamentoState extends State<_FinestraPagamento> {
  late final _importo = TextEditingController(text: importoNelCampo(widget.p?.centesimi ?? 0));
  late DateTime _giorno = widget.p?.giorno ?? () {
    final o = DateTime.now();
    return DateTime(o.year, o.month, o.day);
  }();
  String? _errore;

  @override
  void dispose() {
    _importo.dispose();
    super.dispose();
  }

  void _ok() {
    final v = centesimiDa(_importo.text);
    if (v == null || v <= 0) {
      setState(() => _errore = 'Scrivi quanto ti ha dato, es. 200 o 150,50');
      return;
    }
    Navigator.pop(context, _Esito(_giorno, v));
  }

  Future<void> _cambiaGiorno() async {
    final o = DateTime.now();
    final g = await scegliGiorno(context, iniziale: _giorno, primo: DateTime(o.year - 10), ultimo: DateTime(o.year + 5));
    if (g != null && mounted) setState(() => _giorno = DateTime(g.year, g.month, g.day));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: bianco,
        title: Text(widget.p == null ? 'Nuovo pagamento' : 'Pagamento',
            style: const TextStyle(color: navy, fontWeight: FontWeight.w800)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _importo,
            autofocus: widget.p == null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => _errore == null ? null : setState(() => _errore = null),
            onSubmitted: (_) => _ok(),
            decoration: InputDecoration(
                labelText: 'Quanto ti ha dato', prefixIcon: const Icon(Icons.euro_rounded), errorText: _errore),
          ),
          const SizedBox(height: 12),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _cambiaGiorno,
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'Giorno', prefixIcon: Icon(Icons.event_rounded)),
              child: Text(giornoScritto(_giorno), style: const TextStyle(color: navy, fontWeight: FontWeight.w700)),
            ),
          ),
        ]),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          if (widget.p != null)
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
