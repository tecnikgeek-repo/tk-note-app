// Le scadenze della vettura (revisione e bollo): ognuna è una nota con il promemoria nella cartella del cliente,
// «Revisione AB123CD». Così suona sul telefono e sul computer, sta nel calendario e viaggia con la sincronizzazione
// senza niente di nuovo. Gemello di tknote/scadenze.py.
import 'campi_cliente.dart';
import 'modelli.dart';
import 'scheda.dart';

const tipiScadenza = ['Revisione', 'Bollo'];

/// Le notifiche delle scadenze arrivano alle 9 del giorno scritto.
const oraScadenzaMezzo = 9;

/// Le ripetizioni che si possono scegliere per una scadenza.
const ripetiScadenza = [Ripeti.mai, Ripeti.anno, Ripeti.dueAnni];

/// Ogni scheda vettura (o moto), comunque si chiamino i suoi campi, e ogni settore con la targa.
bool conScadenze(Modello? m) =>
    m != null && (const {'auto', 'moto'}.contains(m.icona) || m.campi.any((c) => c.toLowerCase().contains('targa')));

/// La targa: il primo valore scritto della vettura, in maiuscolo.
String targaDi(List<Campo> mezzo) =>
    (mezzo.where((c) => c.valore.trim().isNotEmpty).firstOrNull?.valore ?? '').trim().toUpperCase();

String titoloScadenza(String tipo, String targa) => '$tipo $targa'.trim();

String _norma(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s.\-]'), '');

class Scadenza {
  Scadenza(this.tipo, {this.nota, this.giorno, this.ripeti = Ripeti.mai});

  final String tipo;

  /// La nota che c'è già (null = ancora da fare).
  final Nota? nota;

  /// Null = nessuna scadenza.
  DateTime? giorno;
  Ripeti ripeti;
}

/// Le scadenze della vettura [targa] nella cartella [cartella]: una per tipo, vuota se non c'è.
List<Scadenza> leggiScadenze(Iterable<Nota> note, int? cartella, String targa) => [
      for (final t in tipiScadenza)
        if (targa.isEmpty || cartella == null)
          Scadenza(t)
        else if (note
            .where((n) =>
                n.cartella == cartella &&
                n.cestinata == 0 &&
                !n.scheda &&
                !n.conto &&
                n.promemoria > 0 &&
                _norma(n.titolo) == _norma(titoloScadenza(t, targa)))
            .firstOrNull case final n?)
          Scadenza(t, nota: n, giorno: DateTime.fromMillisecondsSinceEpoch(n.promemoria), ripeti: n.ripeti)
        else
          Scadenza(t),
    ];

/// Le note da salvare (nuove o cambiate) e quelle da cestinare perché la scadenza è stata tolta.
(List<Nota> salva, List<Nota> togli) notePerScadenze(
    List<Scadenza> scadenze, int cartella, List<Campo> mezzo, {int colore = 2}) {
  final salva = <Nota>[], togli = <Nota>[];
  final targa = targaDi(mezzo);
  if (targa.isEmpty) return (salva, togli);
  for (final s in scadenze) {
    final g = s.giorno;
    if (g == null) {
      if (s.nota != null) togli.add(s.nota!);
      continue;
    }
    final quando = DateTime(g.year, g.month, g.day, oraScadenzaMezzo).millisecondsSinceEpoch;
    final titolo = titoloScadenza(s.tipo, targa);
    final testo = 'Scadenza ${s.tipo == 'Bollo' ? 'del bollo' : 'della revisione'}: ${nomeMezzo(mezzo)}';
    final n = s.nota ?? Nota(cartella: cartella, colore: colore);
    if (s.nota != null &&
        n.promemoria == quando &&
        n.ripeti == s.ripeti &&
        n.titolo == titolo &&
        n.testo == testo &&
        !n.fatta &&
        !n.archiviata) {
      continue;
    }
    n
      ..cartella = cartella
      ..titolo = titolo
      ..testo = testo
      ..promemoria = quando
      ..ripeti = s.ripeti
      ..fatta = false
      ..archiviata = false;
    salva.add(n);
  }
  return (salva, togli);
}
