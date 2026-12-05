// Colori e pezzi propri di tk-note; testata, card, dialoghi, Informazioni e splash sono nel kit comune.
import 'package:flutter/material.dart';

import 'dati/modelli.dart';
import 'kit_tk.dart';

export 'kit_tk.dart';

const accento = Color(0xFFEA580C);
const accentoScuro = Color(0xFFC2410C);
const accentoChiaro = Color(0xFFFFEDD5);

/// Simbolo di tk-note: foglietto bianco.
Widget simboloNote(double lato) => Icon(Icons.sticky_note_2_rounded, color: bianco, size: lato * .56);

const configNote = ConfigTk(
  nome: 'tk-note',
  motto: 'Note e clienti in ordine',
  descrizione: 'Note colorate e cartelle dei clienti',
  accento: accento,
  accentoScuro: accentoScuro,
  simbolo: simboloNote,
  logoOriginale: logoIcona,
  avvioColorato: true,
  altrove: ("C'è anche per Windows, Mac e Linux", 'https://pietrodefilippis.it/software/'),
  manifestUrl: 'https://dl.dropboxusercontent.com/scl/fi/qra151uqn4rnxqf8uodaz/note-version.json?rlkey=x0gsiz1jsgpshv6eletsr8kvm',
);

/// Colore di una nota: fondo del foglio, striscia e nome.
class ColoreNota {
  const ColoreNota(this.nome, this.fondo, this.striscia);
  final String nome;
  final Color fondo, striscia;
}

const coloriNota = [
  ColoreNota('Rosso', Color(0xFFFEE2E2), Color(0xFFDC2626)),
  ColoreNota('Arancione', Color(0xFFFFEDD5), Color(0xFFEA580C)),
  ColoreNota('Giallo', Color(0xFFFEF9C3), Color(0xFFEAB308)),
  ColoreNota('Verde', Color(0xFFDCFCE7), Color(0xFF16A34A)),
  ColoreNota('Azzurro', Color(0xFFCFFAFE), Color(0xFF0891B2)),
  ColoreNota('Blu', Color(0xFFDBEAFE), Color(0xFF2563EB)),
  ColoreNota('Viola', Color(0xFFF3E8FF), Color(0xFF9333EA)),
  ColoreNota('Grigio', Color(0xFFE2E8F0), Color(0xFF475569)),
  ColoreNota('Bianco', Color(0xFFFFFFFF), Color(0xFF94A3B8)),
];

ColoreNota coloreNota(int i) => coloriNota[i.clamp(0, coloriNota.length - 1)];

(IconData, Color) aspettoDoc(TipoDoc t) => switch (t) {
      TipoDoc.pdf => (Icons.picture_as_pdf_rounded, const Color(0xFFDC2626)),
      TipoDoc.excel => (Icons.table_chart_rounded, const Color(0xFF16A34A)),
      TipoDoc.word => (Icons.description_rounded, const Color(0xFF2563EB)),
      TipoDoc.immagine => (Icons.image_rounded, const Color(0xFF9333EA)),
      TipoDoc.altro => (Icons.insert_drive_file_rounded, grigio500),
    };

/// Riquadro con icona, a sinistra nelle righe.
class IconaRiga extends StatelessWidget {
  const IconaRiga(this.icona, this.colore, {super.key});
  final IconData icona;
  final Color colore;

  @override
  Widget build(BuildContext context) => Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: colore.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)),
        child: Icon(icona, color: colore),
      );
}

/// Pallini per scegliere il colore, sempre su una riga.
class ScegliColore extends StatelessWidget {
  const ScegliColore(this.scelto, this.onScelto, {super.key});
  final int scelto;
  final ValueChanged<int> onScelto;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, v) {
        final lato = (v.maxWidth / coloriNota.length).clamp(20.0, 46.0);
        return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (var i = 0; i < coloriNota.length; i++)
            Semantics(
              button: true,
              selected: i == scelto,
              label: coloriNota[i].nome,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onScelto(i),
                child: SizedBox(
                  width: lato,
                  height: 46,
                  child: Center(
                    child: Container(
                      width: lato - 6,
                      height: lato - 6,
                      decoration: BoxDecoration(
                        color: coloriNota[i].fondo,
                        shape: BoxShape.circle,
                        border: Border.all(color: coloriNota[i].striscia, width: i == scelto ? 3 : 1.5),
                      ),
                      child: i == scelto
                          ? Icon(Icons.check_rounded, size: lato * .5, color: coloriNota[i].striscia)
                          : null,
                    ),
                  ),
                ),
              ),
            ),
        ]);
      });
}

/// Foglio dal basso con un elenco di scelte.
Future<T?> scegli<T>(BuildContext context, String titolo, List<(T, IconData, String)> voci, {T? attuale}) =>
    showModalBottomSheet<T>(
      context: context,
      backgroundColor: bianco,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .85),
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(titolo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: navy, fontSize: 17, fontWeight: FontWeight.w800)),
            ),
            for (final (v, icona, testo) in voci)
              ListTile(
                leading: Icon(icona, color: attuale != null && v == attuale ? accento : grigio500),
                title: Text(testo, style: const TextStyle(fontWeight: FontWeight.w600)),
                trailing: attuale != null && v == attuale ? const Icon(Icons.check_rounded, color: accento) : null,
                onTap: () => Navigator.pop(c, v),
              ),
            const SizedBox(height: 8),
          ]),
        ),
      ),
    );

/// Riquadro «niente da mostrare» con icona.
class StatoVuoto extends StatelessWidget {
  const StatoVuoto(this.icona, this.titolo, this.sottotitolo, {super.key});
  final IconData icona;
  final String titolo, sottotitolo;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: Column(children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: accentoChiaro, borderRadius: BorderRadius.circular(20)),
            child: Icon(icona, color: accentoScuro, size: 32),
          ),
          const SizedBox(height: 12),
          Text(titolo,
              textAlign: TextAlign.center,
              style: const TextStyle(color: navy, fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(sottotitolo,
              textAlign: TextAlign.center,
              style: const TextStyle(color: grigio500, fontSize: 13, fontWeight: FontWeight.w600)),
        ]),
      );
}

// Gli stessi componenti di tk-clienti (app e programmi gemelli: cambia solo il colore).
/// Etichetta a sinistra, valore a destra (riepiloghi, contatti).
class InfoRiga extends StatelessWidget {
  const InfoRiga(this.etichetta, this.valore, {super.key, this.colore = navy, this.grande = false});

  final String etichetta, valore;
  final Color colore;
  final bool grande;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(etichetta,
              style: TextStyle(
                  color: grande ? navy : grigio500,
                  fontSize: grande ? 15 : 13.5,
                  fontWeight: grande ? FontWeight.w800 : FontWeight.w600)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(valore,
                textAlign: TextAlign.right,
                style: TextStyle(color: colore, fontSize: grande ? 18 : 13.5, fontWeight: FontWeight.w800)),
          ),
        ]),
      );
}

/// Titolo di una card con l'icona colorata.
class TitoloCard extends StatelessWidget {
  const TitoloCard(this.titolo, {super.key, this.icona, this.colore = accento, this.destra});

  final String titolo;
  final IconData? icona;
  final Color colore;
  final Widget? destra;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          if (icona != null) ...[
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(color: colore.withValues(alpha: .13), borderRadius: BorderRadius.circular(10)),
              child: Icon(icona, color: colore, size: 18),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(child: Text(titolo, style: const TextStyle(color: navy, fontSize: 15, fontWeight: FontWeight.w800))),
          ?destra,
        ]),
      );
}


/// Calendario come nei programmi per computer (CalendarioTk): giorno scelto pieno nel colore, oggi cerchiato,
/// testata grigia in maiuscolo. Per le finestre di scelta della data: `Theme(data: temaCalendario(context), …)`.
ThemeData temaCalendario(BuildContext context) {
  final t = Theme.of(context);
  final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return t.copyWith(
    colorScheme: t.colorScheme.copyWith(primary: accento, onPrimary: Colors.white),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: navy,
      headerForegroundColor: Colors.white,
      dayShape: WidgetStatePropertyAll(forma),
      dayStyle: const TextStyle(fontWeight: FontWeight.w700),
      weekdayStyle: const TextStyle(color: grigio400, fontSize: 11, fontWeight: FontWeight.w800),
      todayBorder: const BorderSide(color: accento, width: 1.6),
      todayForegroundColor: const WidgetStatePropertyAll(accentoScuro),
      todayBackgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? accento : accentoChiaro),
      dayBackgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accento : null),
      dayForegroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : navy),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      confirmButtonStyle: TextButton.styleFrom(foregroundColor: accentoScuro, textStyle: const TextStyle(fontWeight: FontWeight.w800)),
      cancelButtonStyle: TextButton.styleFrom(foregroundColor: grigio500, textStyle: const TextStyle(fontWeight: FontWeight.w700)),
    ),
  );
}
