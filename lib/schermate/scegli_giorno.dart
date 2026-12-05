// Scelta del giorno: si scrive la data col tastierino numerico (gli slash si mettono da soli,
// perché su molte tastiere il tastierino della data non li ha) oppure si tocca il calendario.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tema.dart';

/// Solo cifre, al massimo 8, con «/» dopo il giorno e dopo il mese: 25122026 → 25/12/2026.
class _SlashAutomatici extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue vecchio, TextEditingValue nuovo) {
    var cifre = nuovo.text.replaceAll(RegExp(r'\D'), '');
    // cancellando subito dopo uno slash si toglie anche la cifra prima
    if (nuovo.text.length < vecchio.text.length && vecchio.text.endsWith('/') && !nuovo.text.endsWith('/')) {
      cifre = vecchio.text.replaceAll(RegExp(r'\D'), '');
      if (cifre.isNotEmpty) cifre = cifre.substring(0, cifre.length - 1);
    }
    if (cifre.length > 8) cifre = cifre.substring(0, 8);
    final b = StringBuffer();
    for (var i = 0; i < cifre.length; i++) {
      b.write(cifre[i]);
      if ((i == 1 || i == 3) && i < cifre.length - 1) b.write('/');
    }
    // dopo giorno o mese completi lo slash compare subito
    if (cifre.length == 2 || cifre.length == 4) b.write('/');
    final t = b.toString();
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

String _testo(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// Finestra col campo gg/mm/aaaa e il calendario; restituisce il giorno scelto o null.
Future<DateTime?> scegliGiorno(BuildContext context,
        {required DateTime iniziale, required DateTime primo, required DateTime ultimo}) =>
    showDialog<DateTime>(
        context: context, builder: (_) => _FinestraGiorno(iniziale: iniziale, primo: primo, ultimo: ultimo));

class _FinestraGiorno extends StatefulWidget {
  const _FinestraGiorno({required this.iniziale, required this.primo, required this.ultimo});
  final DateTime iniziale, primo, ultimo;

  @override
  State<_FinestraGiorno> createState() => _FinestraGiornoState();
}

class _FinestraGiornoState extends State<_FinestraGiorno> {
  late DateTime _giorno = DateUtils.dateOnly(widget.iniziale);
  late final _campo = TextEditingController(text: _testo(_giorno));
  String? _errore;

  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  /// La data scritta, se completa e valida (null altrimenti, con l'errore da mostrare).
  void _scritto(String t) {
    final c = t.replaceAll(RegExp(r'\D'), '');
    if (c.length < 8) {
      setState(() => _errore = null);
      return;
    }
    final g = int.parse(c.substring(0, 2)), m = int.parse(c.substring(2, 4)), a = int.parse(c.substring(4));
    final d = DateTime(a, m, g);
    if (d.day != g || d.month != m || d.year != a) {
      setState(() => _errore = 'Questa data non esiste');
    } else if (d.isBefore(DateUtils.dateOnly(widget.primo))) {
      setState(() => _errore = 'Scegli un giorno da oggi in poi');
    } else if (d.isAfter(widget.ultimo)) {
      setState(() => _errore = 'Scegli un giorno più vicino');
    } else {
      setState(() {
        _errore = null;
        _giorno = d;
      });
    }
  }

  bool get _completo => _campo.text.replaceAll(RegExp(r'\D'), '').length == 8 && _errore == null;

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: bianco,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Che giorno?', style: TextStyle(color: navy, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              TextField(
                controller: _campo,
                keyboardType: TextInputType.number,
                inputFormatters: [_SlashAutomatici()],
                onChanged: _scritto,
                onTap: () => _campo.selection = TextSelection.collapsed(offset: _campo.text.length),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 1),
                decoration: InputDecoration(
                  hintText: 'gg/mm/aaaa',
                  helperText: 'Scrivi solo i numeri: gli slash si mettono da soli',
                  errorText: _errore,
                  prefixIcon: const Icon(Icons.edit_calendar_rounded, color: accento),
                  suffixIcon: _campo.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Cancella',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => setState(() {
                                _campo.clear();
                                _errore = null;
                              })),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: accento, width: 2)),
                ),
              ),
              const SizedBox(height: 6),
              Theme(
                data: temaCalendario(context),
                child: CalendarDatePicker(
                key: ValueKey(_giorno),
                initialDate: _giorno,
                firstDate: widget.primo,
                lastDate: widget.ultimo,
                onDateChanged: (d) => setState(() {
                  _giorno = d;
                  _errore = null;
                  _campo.text = _testo(d);
                }),
              )),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annulla')),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: accento),
                  onPressed: _completo ? () => Navigator.pop(context, _giorno) : null,
                  child: const Text('Avanti'),
                ),
              ]),
            ]),
          ),
        ),
      );
}
