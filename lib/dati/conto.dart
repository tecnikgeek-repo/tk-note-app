// Conto da incassare: una fattura (numero e importo) e i pagamenti che arrivano un po' alla volta.
// Sta tutto nel testo della nota, scritto in modo che si legga anche condiviso o in una versione
// vecchia di tk-note:
//
//   Fattura n. 123
//   Importo: 1.000,00 €
//
//   Scadenze:                          (solo se il conto è a rate)
//   Scade il 04/12/2026 — 500,00 €
//   Scade il 04/01/2027 — 500,00 €
//
//   Pagamenti:
//   04/12/2026 — 200,00 €
//
//   Pagato: 200,00 €
//   Resta da avere: 800,00 €
//
// Il testo si scrive da qui e si rilegge da qui: «Pagato» e «Resta» si ricalcolano sempre.
// Quali rate sono pagate non si scrive: i soldi arrivati coprono le rate dalla più vecchia.

class Pagamento {
  Pagamento(this.giorno, this.centesimi);

  /// Solo il giorno (ora a mezzanotte).
  DateTime giorno;
  int centesimi;
}

/// Una rata: quanto e entro che giorno (ora a mezzanotte).
class Rata {
  Rata(this.giorno, this.centesimi);

  DateTime giorno;
  int centesimi;
}

/// Lo stesso giorno [n] mesi dopo; nei mesi corti l'ultimo giorno (31/01 → 28/02).
DateTime piuMesi(DateTime d, int n) {
  final ultimo = DateTime(d.year, d.month + n + 1, 0).day;
  return DateTime(d.year, d.month + n, d.day > ultimo ? ultimo : d.day);
}

class Conto {
  Conto({this.fattura = '', this.importo = 0, List<Pagamento>? pagamenti, List<Rata>? rate})
      : pagamenti = pagamenti ?? [],
        rate = rate ?? [];

  String fattura;

  /// Importo della fattura, in centesimi.
  int importo;
  List<Pagamento> pagamenti;
  List<Rata> rate;

  int get totaleRate => rate.fold(0, (a, r) => a + r.centesimi);

  /// Quanto manca a ogni rata, nell'ordine di [rate]: 0 = pagata.
  List<int> get mancanti {
    ordina();
    var soldi = pagato;
    return [
      for (final r in rate)
        () {
          final coperto = soldi < 0 ? 0 : (soldi > r.centesimi ? r.centesimi : soldi);
          soldi -= coperto;
          return r.centesimi - coperto;
        }()
    ];
  }

  /// Le rate ancora da incassare, con quanto manca a ognuna. Conto saldato = nessuna.
  List<Rata> get aperte {
    if (saldato) return const [];
    final m = mancanti;
    return [
      for (final (i, r) in rate.indexed)
        if (m[i] > 0) Rata(r.giorno, m[i])
    ];
  }

  /// [quante] rate uguali, una al mese da [prima]; i centesimi che avanzano vanno sull'ultima.
  void dividi(int quante, DateTime prima) {
    final una = importo ~/ quante;
    rate = [for (var i = 0; i < quante; i++) Rata(piuMesi(prima, i), i == quante - 1 ? importo - una * i : una)];
  }

  int get pagato => pagamenti.fold(0, (a, p) => a + p.centesimi);
  int get resta => importo - pagato;
  bool get saldato => importo > 0 && resta <= 0;

  /// Pagamenti e rate dal più vecchio al più recente.
  void ordina() {
    pagamenti.sort((a, b) => a.giorno.compareTo(b.giorno));
    rate.sort((a, b) => a.giorno.compareTo(b.giorno));
  }

  String get testo {
    ordina();
    final b = StringBuffer()
      ..writeln('Fattura n. ${fattura.trim()}')
      ..writeln('Importo: ${euro(importo)}')
      ..writeln();
    if (rate.isNotEmpty) {
      b.writeln('Scadenze:');
      for (final r in rate) {
        b.writeln('Scade il ${giornoScritto(r.giorno)} — ${euro(r.centesimi)}');
      }
      b.writeln();
    }
    b.writeln('Pagamenti:');
    if (pagamenti.isEmpty) b.writeln('nessuno');
    for (final p in pagamenti) {
      b.writeln('${giornoScritto(p.giorno)} — ${euro(p.centesimi)}');
    }
    b
      ..writeln()
      ..writeln('Pagato: ${euro(pagato)}')
      ..write(resta < 0 ? 'Pagato in più: ${euro(-resta)}' : 'Resta da avere: ${euro(resta)}');
    return b.toString();
  }

  /// Il messaggio da mandare al cliente (WhatsApp, SMS, email…): visto dalla sua parte,
  /// quindi «resta da saldare», non «resta da avere». *…* = grassetto su WhatsApp.
  String riepilogo(String cliente) {
    ordina();
    final b = StringBuffer()..writeln('*Riepilogo pagamenti*');
    if (cliente.trim().isNotEmpty) b.writeln(cliente.trim());
    if (fattura.trim().isNotEmpty) b.writeln('Fattura n. ${fattura.trim()}');
    b
      ..writeln('Importo: ${euro(importo)}')
      ..writeln()
      ..writeln('Pagamenti ricevuti:');
    if (pagamenti.isEmpty) b.writeln('nessuno');
    for (final p in pagamenti) {
      b.writeln('${giornoScritto(p.giorno)} — ${euro(p.centesimi)}');
    }
    b
      ..writeln()
      ..writeln('Totale ricevuto: ${euro(pagato)}')
      ..write(resta < 0
          ? '*Pagato in più: ${euro(-resta)}*'
          : saldato
              ? '*Fattura saldata, grazie!*'
              : '*Resta da saldare: ${euro(resta)}*');
    final da = aperte;
    if (da.isNotEmpty) {
      b.write('\n\nScadenze:');
      for (final r in da) {
        b.write('\n${giornoScritto(r.giorno)} — ${euro(r.centesimi)}');
      }
    }
    return b.toString();
  }

  static final _fattura = RegExp(r'^\s*fattura\s*(?:n\.|n°|nr\.?|numero)?\s*(.*)$', caseSensitive: false);
  static final _importo = RegExp(r'^\s*importo\s*:?\s*(.+)$', caseSensitive: false);
  static final _pagamento = RegExp(r'^\s*(\d{1,2})/(\d{1,2})/(\d{4})\s*[—–-]?\s*(.+)$');

  static final _rata = RegExp(r'^\s*scade\s+il\s+(\d{1,2})/(\d{1,2})/(\d{4})\s*[—–-]?\s*(.+)$', caseSensitive: false);

  /// Rilegge il testo scritto da [testo]; le righe che non riconosce le salta.
  factory Conto.daTesto(String t) {
    final c = Conto();
    for (final riga in t.split('\n')) {
      if (_pagamento.firstMatch(riga) case final m?) {
        final soldi = centesimiDa(m[4]!);
        final g = int.parse(m[1]!), me = int.parse(m[2]!), a = int.parse(m[3]!);
        if (soldi != null && me >= 1 && me <= 12 && g >= 1 && g <= 31) c.pagamenti.add(Pagamento(DateTime(a, me, g), soldi));
      } else if (_rata.firstMatch(riga) case final m?) {
        final soldi = centesimiDa(m[4]!);
        final g = int.parse(m[1]!), me = int.parse(m[2]!), a = int.parse(m[3]!);
        if (soldi != null && me >= 1 && me <= 12 && g >= 1 && g <= 31) c.rate.add(Rata(DateTime(a, me, g), soldi));
      } else if (_importo.firstMatch(riga) case final m?) {
        c.importo = centesimiDa(m[1]!) ?? 0;
      } else if (_fattura.firstMatch(riga) case final m? when c.fattura.isEmpty) {
        c.fattura = m[1]!.trim();
      }
    }
    c.ordina();
    return c;
  }
}

String _due(int n) => n.toString().padLeft(2, '0');

String giornoScritto(DateTime d) => '${_due(d.day)}/${_due(d.month)}/${d.year}';

/// 123456 → «1.234,56 €».
String euro(int centesimi) {
  final meno = centesimi < 0;
  final c = centesimi.abs();
  final intero = (c ~/ 100).toString();
  final b = StringBuffer();
  for (var i = 0; i < intero.length; i++) {
    if (i > 0 && (intero.length - i) % 3 == 0) b.write('.');
    b.write(intero[i]);
  }
  return '${meno ? '-' : ''}$b,${_due(c % 100)} €';
}

/// Importo scritto a mano: «1000», «1.000», «1.000,50», «1000.50», «250 €», «€ 30,5». Null se non è un importo.
int? centesimiDa(String s) {
  var t = s.replaceAll(RegExp(r'[€\s]|eur(o)?', caseSensitive: false), '');
  if (t.isEmpty) return null;
  if (t.contains(',')) {
    t = t.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^-?\d{1,3}(\.\d{3})+$').hasMatch(t)) {
    t = t.replaceAll('.', ''); // 1.000 = mille
  }
  if (!RegExp(r'^-?\d+(\.\d{0,2})?$').hasMatch(t)) return null;
  return (double.parse(t) * 100).round();
}
