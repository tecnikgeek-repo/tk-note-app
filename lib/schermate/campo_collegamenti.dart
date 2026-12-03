// Campo di testo che riconosce telefoni, email, indirizzi e siti: un tocco li apre.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dati/collegamenti.dart';
import '../tema.dart';

Future<void> apriUri(BuildContext context, Uri u, String cosa) async {
  var ok = false;
  try {
    ok = await launchUrl(u, mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok && context.mounted) avviso(context, 'Non sono riuscito ad aprire $cosa.');
}

/// Sottolinea i collegamenti mentre si scrive.
class ControlloCollegamenti extends TextEditingController {
  ControlloCollegamenti({super.text});

  String? _letto;
  List<Collegamento> _trovati = const [];

  List<Collegamento> get collegamenti {
    if (_letto != text) {
      _letto = text;
      _trovati = trovaCollegamenti(text);
    }
    return _trovati;
  }

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final t = text;
    if (collegamenti.isEmpty) return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    const blu = TextStyle(color: Color(0xFF1D4ED8), decoration: TextDecoration.underline, decorationColor: Color(0xFF1D4ED8));
    final comp = withComposing && value.isComposingRangeValid ? value.composing : TextRange.empty;
    final tagli = <int>{0, t.length, for (final c in collegamenti) ...[c.inizio, c.fine], if (comp.isValid) ...[comp.start, comp.end]}
        .toList()
      ..sort();
    return TextSpan(style: style, children: [
      for (var i = 0; i + 1 < tagli.length; i++)
        TextSpan(
          text: t.substring(tagli[i], tagli[i + 1]),
          style: collegamenti.any((c) => c.inizio <= tagli[i] && tagli[i] < c.fine)
              ? blu
              : comp.isValid && comp.start <= tagli[i] && tagli[i] < comp.end
                  ? const TextStyle(decoration: TextDecoration.underline)
                  : null,
        ),
    ]);
  }
}

/// Tocco su un collegamento: con la tastiera chiusa si apre subito; mentre si scrive si sposta il cursore,
/// e un pulsante in basso permette di aprirlo.
class CampoCollegamenti extends StatefulWidget {
  const CampoCollegamenti({super.key, required this.controllo, required this.fuoco, required this.campo, this.trovato});

  final ControlloCollegamenti controllo;
  final FocusNode fuoco;
  final TextField Function(VoidCallback onTap) campo;

  /// Collegamento sotto il cursore mentre si scrive.
  final ValueNotifier<Collegamento?>? trovato;

  @override
  State<CampoCollegamenti> createState() => _CampoCollegamentiState();
}

class _CampoCollegamentiState extends State<CampoCollegamenti> {
  Collegamento? _toccato;

  @override
  void initState() {
    super.initState();
    widget.controllo.addListener(_cursore);
    widget.fuoco.addListener(_cursore);
  }

  @override
  void dispose() {
    widget.controllo.removeListener(_cursore);
    widget.fuoco.removeListener(_cursore);
    super.dispose();
  }

  void _cursore() {
    final n = widget.trovato;
    if (n == null) return;
    final s = widget.controllo.selection;
    Collegamento? c;
    if (widget.fuoco.hasFocus && s.isValid && s.isCollapsed) {
      for (final x in widget.controllo.collegamenti) {
        if (x.inizio <= s.baseOffset && s.baseOffset <= x.fine) c = x;
      }
    } else if (!widget.fuoco.hasFocus && n.value != null && !widget.controllo.collegamenti.contains(n.value)) {
      return; // è di un altro campo
    }
    // il cursore si muove anche durante il disegno
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) n.value = c;
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  RenderEditable? _editabile(RenderObject? o) {
    if (o == null || o is RenderEditable) return o as RenderEditable?;
    RenderEditable? r;
    o.visitChildren((f) => r ??= _editabile(f));
    return r;
  }

  Collegamento? _sotto(Offset punto) {
    final e = _editabile(context.findRenderObject());
    if (e == null) return null;
    final p = e.globalToLocal(punto);
    for (final c in widget.controllo.collegamenti) {
      final s = TextSelection(baseOffset: c.inizio, extentOffset: c.fine);
      if (e.getBoxesForSelection(s).any((b) => b.toRect().inflate(3).contains(p))) return c;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (e) {
          final scrive = MediaQuery.viewInsetsOf(context).bottom > 0 || View.of(context).viewInsets.bottom > 0;
          _toccato = scrive && widget.fuoco.hasFocus ? null : _sotto(e.position);
        },
        child: widget.campo(() {
          final c = _toccato;
          _toccato = null;
          if (c == null) return;
          widget.fuoco.unfocus();
          apriUri(context, c.uri, c.tipo.cosa);
        }),
      );
}

/// Pulsante sopra la tastiera: «Chiama 081 123456».
class BarraCollegamento extends StatelessWidget {
  const BarraCollegamento(this.trovato, {super.key});

  final ValueNotifier<Collegamento?> trovato;

  static const _icone = {
    TipoCollegamento.telefono: Icons.call_rounded,
    TipoCollegamento.email: Icons.mail_rounded,
    TipoCollegamento.indirizzo: Icons.place_rounded,
    TipoCollegamento.sito: Icons.public_rounded,
  };

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: trovato,
        builder: (context, c, _) => c == null
            ? const SizedBox.shrink()
            : Material(
                color: navy,
                child: InkWell(
                  onTap: () => apriUri(context, c.uri, c.tipo.cosa),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                      child: Row(children: [
                        Icon(_icone[c.tipo], color: bianco, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text('${c.tipo.azione}: ${c.testo}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: bianco, fontSize: 15, fontWeight: FontWeight.w700)),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
      );
}
