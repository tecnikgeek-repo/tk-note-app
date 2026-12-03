// Telefoni, email, indirizzi e siti scritti dentro una nota.
import 'dart:io';

enum TipoCollegamento {
  telefono('Chiama', 'il telefono'),
  email('Scrivi', 'la posta'),
  indirizzo('Apri la mappa', 'la mappa'),
  sito('Apri il sito', 'il sito');

  const TipoCollegamento(this.azione, this.cosa);
  final String azione, cosa;
}

class Collegamento {
  const Collegamento(this.tipo, this.inizio, this.fine, this.testo);
  final TipoCollegamento tipo;
  final int inizio, fine;
  final String testo;

  Uri get uri => switch (tipo) {
        TipoCollegamento.telefono => Uri(scheme: 'tel', path: testo.replaceAll(RegExp(r'[^\d+]'), '')),
        TipoCollegamento.email => Uri(scheme: 'mailto', path: testo),
        TipoCollegamento.indirizzo => uriMappa(testo),
        TipoCollegamento.sito =>
          Uri.tryParse(RegExp('^https?://', caseSensitive: false).hasMatch(testo) ? testo : 'https://$testo') ?? Uri(),
      };
}

/// La mappa del telefono.
Uri uriMappa(String indirizzo) => Platform.isIOS
    ? Uri.https('maps.apple.com', '/', {'q': indirizzo.replaceAll(RegExp(r'\s+'), ' ')})
    : Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': indirizzo.replaceAll(RegExp(r'\s+'), ' ')});

final _email = RegExp(r"[A-Za-z0-9][A-Za-z0-9._%+'-]*@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}");
final _sito = RegExp(
    r"(?:https?://[^\s<>]+|www\.[^\s<>]+\.[^\s<>]+|(?<![\w.@-])[a-z0-9][a-z0-9-]*(?:\.[a-z0-9-]+)*\.(?:it|com|net|org|eu|info|biz|shop|store|app|dev|io)(?![\w.-]*\w)(?:/[^\s<>]*)?)",
    caseSensitive: false);
final _telefono = RegExp(r'(?<![\w.,/+-])(?:\+|00)?\(?\d(?:[ \t./()-]{0,2}\d){5,14}(?![\w/-]|[.,]\d)');
final _data = RegExp(r'^\d{1,4}[ ./-]\d{1,2}[ ./-]\d{2,4}$');
final _codice = RegExp(
    r'(?:p\.?\s*iva|partita\s+iva|c\.?\s?f\.?|codice\s+fiscale|iban|conto|fattura|ordine|codice|cod\.?|matricola|protocollo|sdi)(?:\s*(?:n\.?|n°|numero))?\s*[:#-]?\s*$',
    caseSensitive: false);

const _particelle = "di|del|dello|della|dell'|dell’|dei|degli|delle|da|dal|dalla|san|santa|santo|e|la|lo|le|il|d'|d’|al|alla|ai";
const _parola = r"[A-ZÀ-Ý][\wÀ-ÿ'’]*\.?";
const _nome = '(?:\\d{1,2}[ ]+)?(?:(?:$_particelle)[ ]*)*$_parola(?:[ ]+(?:(?:$_particelle)[ ]*)*$_parola){0,4}';
const _civico = r'(?:[ ]*,?[ ]*(?:n\.?[ ]*|n°[ ]*|civico[ ]+)?\d{1,4}(?!\d)(?:[ ]?/[ ]?[A-Za-z0-9]{1,3}|[A-Za-z](?![\wÀ-ÿ]))?)';
const _citta = '(?:[ ]*[,–-]?[ ]*\\d{5}(?:[ ]+$_parola(?:[ ]+(?:(?:$_particelle)[ ]*)*$_parola){0,3})?(?:[ ]*\\([A-Z]{2}\\))?'
    '|[ ]*[,–-][ ]*$_parola(?:[ ]+(?:(?:$_particelle)[ ]*)*$_parola){0,3}(?:[ ]*\\([A-Z]{2}\\))?)';
const _strade =
    r'[Vv]ia|VIA|[Vv]iale|VIALE|[Vv]\.le|[Pp]iazza|PIAZZA|[Pp]\.zza|[Pp]iazzale|[Pp]iazzetta|[Cc]orso|CORSO|[Cc]\.so|[Vv]ico|VICO|[Vv]icolo|[Tt]raversa|[Cc]ontrada|[Cc]\.da|[Ll]ungomare|[Ss]alita|[Cc]alata|[Cc]ircumvallazione|[Ss]trada|[Ll]argo|[Rr]ione|[Bb]orgo|[Vv]ia(?:le)? privata';

/// «Via Roma», «Corso Umberto I, 15 - 80138 Napoli (NA)».
final _indirizzo = RegExp('(?<![\\wÀ-ÿ])(?:$_strade)[ ]+$_nome(?:$_civico$_citta?)?');

/// «via roma 12», tutto minuscolo: solo se c'è il numero civico.
final _minuscolo = RegExp(
    "(?<![\\wÀ-ÿ])(?:via|viale|piazza|piazzale|piazzetta|vico|vicolo|traversa|corso)[ ]+[a-zà-ÿ'’.]+(?:[ ]+[a-zà-ÿ'’.]+){0,3}$_civico$_citta?");
final _nonStrada = RegExp(
    r'^via[ ]+(?:e-?mail|mail|pec|sms|fax|telefono|whatsapp|web|internet|radio|posta|skype|da|di|il|lo|la|le|con|per|alle|ore|entro)(?![\wÀ-ÿ])',
    caseSensitive: false);
final _corsoDiStudi = RegExp(r'^(?:corso|strada|largo|borgo|salita)[ ]+(?:di|da|per|del|della|e|al|alla)[ ]', caseSensitive: false);

bool _numeroValido(String t, String prima) {
  if (_data.hasMatch(t) || _codice.hasMatch(prima)) return false;
  final attaccato = RegExp(r'^\d+$').hasMatch(t);
  final c = t.replaceAll(RegExp(r'[^\d+]'), '');
  if (c.startsWith('+') || c.startsWith('00')) {
    final q = c.replaceFirst(RegExp(r'^(\+|00)'), '').length;
    return q >= 8 && q <= 15;
  }
  if (c.startsWith('3')) return c.length == 9 || c.length == 10;
  if (c.startsWith('0')) return c.length >= 6 && c.length <= (attaccato ? 10 : 11);
  if (RegExp('^(800|803|840|848|892|895|899|199)').hasMatch(c)) return c.length >= 6 && c.length <= 10;
  return false;
}

/// I collegamenti del testo, in ordine e senza sovrapposizioni.
List<Collegamento> trovaCollegamenti(String testo) {
  final out = <Collegamento>[];
  void prendi(RegExp re, TipoCollegamento tipo, [bool Function(String t, String prima)? vale]) {
    for (final m in re.allMatches(testo)) {
      var t = m[0]!;
      // la punteggiatura in fondo non fa parte del collegamento
      t = t.replaceFirst(tipo == TipoCollegamento.sito ? RegExp(r'''[.,;:!?)\]}'"»]+$''') : RegExp(r'[ .,;:/(-]+$'), '');
      final i = m.start, f = m.start + t.length;
      if (t.isEmpty || out.any((c) => i < c.fine && f > c.inizio)) continue;
      if (vale != null && !vale(t, testo.substring(i > 30 ? i - 30 : 0, i))) continue;
      out.add(Collegamento(tipo, i, f, t));
    }
  }

  prendi(_email, TipoCollegamento.email);
  prendi(_sito, TipoCollegamento.sito);
  bool strada(String t, String _) => !_nonStrada.hasMatch(t) && !_corsoDiStudi.hasMatch(t);
  prendi(_indirizzo, TipoCollegamento.indirizzo, strada);
  prendi(_minuscolo, TipoCollegamento.indirizzo, strada);
  prendi(_telefono, TipoCollegamento.telefono, _numeroValido);
  out.sort((a, b) => a.inizio.compareTo(b.inizio));
  return out;
}
