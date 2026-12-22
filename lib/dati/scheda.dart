// Scheda lavori: un lavoro fatto per il cliente (un tagliando, un intervento, una consegna…).
// Testata con i campi del settore (per l'auto Targa, Modello, Km), righe con le colonne del settore
// più quantità e prezzo, totale calcolato, note. Generica: i campi li decide il settore scelto
// al primo avvio, e si cambiano.
//
// Come il conto, sta tutto nel testo della nota, scritto in modo che si legga anche condiviso o in
// una versione vecchia di tk-note (nel database è `lista = 3`):
//
//   Manutenzione auto
//   Data: 05/12/2026
//   Targa: AB123CD
//   Modello: Fiat Panda
//   Km: 125.000
//
//   Righe: Codice | Descrizione | Quantità | Prezzo
//   • 0451103 | Filtro olio | 1 | 12,50 € → 12,50 €
//   • 0986494 | Pastiglie freni | 1 | 40,00 € → 36,00 € · sconto 10% · IVA 22%
//
//   Totale: 56,42 € (imponibile 48,50 €, IVA 7,92 €)
//
//   Note:
//   testo libero
//
// Le ultime due colonne sono sempre quantità e prezzo; l'importo e il totale si ricalcolano sempre.
// Sconto e IVA della riga stanno dopo la freccia (le versioni vecchie li saltano): l'importo è quello scontato,
// senza IVA; il totale è imponibile più IVA. Senza IVA e senza sconto tutto resta come prima.
// La scheda porta con sé i nomi dei suoi campi: cambiare settore dopo non rovina quelle già fatte.
import 'dart:convert';

import 'conto.dart';

class Campo {
  Campo(this.nome, [this.valore = '']);
  String nome, valore;
}

/// L'IVA delle righe nuove (Impostazioni, di serie 22%). Le righe rilette da una scheda hanno la loro.
double ivaRigheNuove = 0;

class RigaScheda {
  RigaScheda({List<String>? testi, this.quantita = '1', this.prezzo = 0, this.sconto = 0, this.iva = 0})
    : testi = testi ?? [];

  /// Una riga vuota da compilare, con l'IVA delle righe nuove.
  factory RigaScheda.nuova(int colonne) => RigaScheda(testi: List.filled(colonne, ''), iva: ivaRigheNuove);

  /// Un testo per ogni colonna libera (Codice, Descrizione…).
  List<String> testi;

  /// Scritta come la scrive l'utente: «1», «2,5», «0,5».
  String quantita;

  /// Prezzo unitario in centesimi, senza IVA.
  int prezzo;

  /// Sconto e IVA in percentuale (10 = 10%).
  double sconto, iva;

  double get quante => numeroDa(quantita) ?? 0;

  /// Quantità per prezzo, meno lo sconto: senza IVA.
  int get importo => (prezzo * quante * (1 - sconto.clamp(0, 100) / 100)).round();
  int get importoIva => (importo * iva / 100).round();
  bool get vuota => testi.every((t) => t.trim().isEmpty) && prezzo == 0;
}

/// «2,5» → 2.5; «1» → 1. Null se non è un numero.
double? numeroDa(String s) {
  var t = s.trim();
  if (t.isEmpty) return null;
  if (t.contains(',')) {
    t = t.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(t)) {
    t = t.replaceAll('.', ''); // 1.000 = mille
  }
  return double.tryParse(t);
}

/// 2.5 → «2,5»; 3.0 → «3».
String numeroScritto(double n) {
  if (n == n.roundToDouble()) return n.round().toString();
  return n.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '').replaceAll('.', ',');
}

class Scheda {
  Scheda({
    required this.nome,
    DateTime? data,
    List<Campo>? campi,
    List<String>? colonne,
    this.nomeQuantita = 'Quantità',
    List<RigaScheda>? righe,
    this.note = '',
    this.numero = '',
  }) : data = data ?? oggi(),
       campi = campi ?? [],
       colonne = colonne ?? ['Descrizione'],
       righe = righe ?? [];

  /// Il nome della scheda, es. «Manutenzione auto».
  String nome;
  DateTime data;
  List<Campo> campi;

  /// Le colonne libere delle righe (quantità e prezzo vengono sempre dopo).
  List<String> colonne;
  String nomeQuantita;
  List<RigaScheda> righe;
  String note;

  /// Il numero dell'accettazione («12»): la scheda dei lavori che nasce da lei ha lo stesso. Vuoto = senza numero.
  String numero;

  static DateTime oggi() {
    final o = DateTime.now();
    return DateTime(o.year, o.month, o.day);
  }

  factory Scheda.daModello(Modello m) => Scheda(
    nome: m.nomeScheda,
    campi: [for (final c in m.campi) Campo(c)],
    colonne: [...m.colonne],
    nomeQuantita: m.quantita,
    righe: [RigaScheda.nuova(m.colonne.length)],
  );

  int get imponibile => righe.fold(0, (a, r) => a + r.importo);
  int get iva => righe.fold(0, (a, r) => a + r.importoIva);

  /// Imponibile più IVA.
  int get totale => imponibile + iva;

  /// Con IVA o sconto in qualche riga: si mostrano le colonne e il totale diviso.
  bool get conIva => righe.any((r) => !r.vuota && r.iva > 0);
  bool get conSconto => righe.any((r) => !r.vuota && r.sconto > 0);

  /// Scheda nata da «Nuova accettazione»: nel PDF c'è lo spazio per la firma del cliente.
  bool get accettazione => nome.trim().toLowerCase().startsWith('accettazione');

  /// «Accettazione n. 12» / «Manutenzione auto n. 12»: il titolo con il numero (nel PDF e nella cartella).
  String get titolo {
    final n = accettazione ? 'Accettazione' : nome.trim();
    return numero.trim().isEmpty ? nome.trim() : '$n n. ${numero.trim()}';
  }

  /// Il primo campo compilato (la targa, il dispositivo…): dice di cosa è la scheda, nella cartella.
  String get oggetto => campi.where((c) => c.valore.trim().isNotEmpty).map((c) => c.valore.trim()).firstOrNull ?? '';

  static String _pulito(String s) => s.replaceAll('\n', ' ').replaceAll('|', '/').trim();

  String _riga(RigaScheda r) =>
      '• ${[for (var i = 0; i < colonne.length; i++) _pulito(i < r.testi.length ? r.testi[i] : ''), _pulito(r.quantita), euro(r.prezzo)].join(' | ')} → ${euro(r.importo)}'
      '${r.sconto > 0 ? ' · sconto ${numeroScritto(r.sconto)}%' : ''}${r.iva > 0 ? ' · IVA ${numeroScritto(r.iva)}%' : ''}';

  /// «Totale: 56,42 € (imponibile 48,50 €, IVA 7,92 €)»; senza IVA solo il totale.
  String get rigaTotale =>
      'Totale: ${euro(totale)}${iva > 0 ? ' (imponibile ${euro(imponibile)}, IVA ${euro(iva)})' : ''}';

  String get testo {
    final b = StringBuffer()
      ..writeln(_pulito(nome).isEmpty ? 'Scheda lavori' : _pulito(nome))
      ..writeln('Data: ${giornoScritto(data)}');
    if (_pulito(numero).isNotEmpty) b.writeln('Numero: ${_pulito(numero)}');
    for (final c in campi) {
      b.writeln('${_pulito(c.nome)}: ${_pulito(c.valore)}');
    }
    b
      ..writeln()
      ..writeln('Righe: ${[...colonne.map(_pulito), _pulito(nomeQuantita), 'Prezzo'].join(' | ')}');
    for (final r in righe.where((r) => !r.vuota)) {
      b.writeln(_riga(r));
    }
    b
      ..writeln()
      ..write(rigaTotale);
    if (note.trim().isNotEmpty) {
      b
        ..writeln()
        ..writeln()
        ..writeln('Note:')
        ..write(note.trim());
    }
    return b.toString();
  }

  /// Il messaggio per il cliente (WhatsApp, email…). *…* = grassetto su WhatsApp.
  String riepilogo(String cliente) {
    final b = StringBuffer()..writeln('*${_pulito(nome)}*');
    if (cliente.trim().isNotEmpty) b.writeln(cliente.trim());
    b.writeln('Data: ${giornoScritto(data)}');
    if (numero.trim().isNotEmpty) b.writeln('Numero: ${numero.trim()}');
    for (final c in campi.where((c) => c.valore.trim().isNotEmpty)) {
      b.writeln('${c.nome}: ${c.valore.trim()}');
    }
    b.writeln();
    for (final r in righe.where((r) => !r.vuota)) {
      final testi = r.testi.where((t) => t.trim().isNotEmpty).join(' — ');
      final q = r.quante == 1 && r.sconto == 0 ? '' : '${numeroScritto(r.quante)} × ${euro(r.prezzo)}'
          '${r.sconto > 0 ? ' − ${numeroScritto(r.sconto)}%' : ''} = ';
      b.writeln('• $testi: $q${euro(r.importo)}${r.iva > 0 ? ' + IVA ${numeroScritto(r.iva)}%' : ''}');
    }
    b.writeln();
    if (iva > 0) {
      b
        ..writeln('Imponibile: ${euro(imponibile)}')
        ..writeln('IVA: ${euro(iva)}');
    }
    b.write('*Totale: ${euro(totale)}*');
    if (note.trim().isNotEmpty) {
      b
        ..writeln()
        ..writeln()
        ..write(note.trim());
    }
    return b.toString();
  }

  static final _data = RegExp(r'^\s*data\s*:\s*(\d{1,2})/(\d{1,2})/(\d{4})\s*$', caseSensitive: false);
  static final _numero = RegExp(r'^\s*numero\s*:\s*(.*?)\s*$', caseSensitive: false);
  static final _campo = RegExp(r'^([^:•]{1,40}):\s?(.*)$');

  /// Rilegge il testo scritto da [testo]; quello che non riconosce lo mette nelle note.
  factory Scheda.daTesto(String t, {Modello? senza}) {
    final righe = t.replaceAll('\r', '').split('\n');
    final s = Scheda(nome: '', colonne: [], righe: []);
    var i = 0;
    while (i < righe.length && righe[i].trim().isEmpty) {
      i++;
    }
    if (i < righe.length && !_campo.hasMatch(righe[i])) s.nome = righe[i++].trim();
    // testata: «Nome: valore» fino alla prima riga vuota
    for (; i < righe.length && righe[i].trim().isNotEmpty; i++) {
      final r = righe[i];
      if (_data.firstMatch(r) case final m?) {
        final g = int.parse(m[1]!), me = int.parse(m[2]!), a = int.parse(m[3]!);
        if (me >= 1 && me <= 12 && g >= 1 && g <= 31) s.data = DateTime(a, me, g);
      } else if (_numero.firstMatch(r) case final m?) {
        s.numero = m[1]!;
      } else if (_campo.firstMatch(r) case final m?) {
        if (m[1]!.trim().toLowerCase() == 'righe') break;
        s.campi.add(Campo(m[1]!.trim(), m[2]!.trim()));
      }
    }
    final note = <String>[];
    var inNote = false;
    for (; i < righe.length; i++) {
      final r = righe[i];
      final basso = r.trim().toLowerCase();
      if (inNote) {
        note.add(r);
      } else if (basso.startsWith('righe:')) {
        final nomi = r.substring(r.indexOf(':') + 1).split('|').map((x) => x.trim()).toList();
        if (nomi.length >= 2) {
          s.nomeQuantita = nomi[nomi.length - 2];
          s.colonne = nomi.sublist(0, nomi.length - 2);
        }
      } else if (r.trimLeft().startsWith('•')) {
        var corpo = r.trimLeft().substring(1);
        final freccia = corpo.lastIndexOf('→');
        final dopo = freccia >= 0 ? corpo.substring(freccia) : '';
        if (freccia >= 0) corpo = corpo.substring(0, freccia);
        double perCento(String nome) =>
            numeroDa(RegExp('$nome\\s+([\\d.,]+)\\s*%', caseSensitive: false).firstMatch(dopo)?[1] ?? '') ?? 0;
        final pezzi = corpo.split('|').map((x) => x.trim()).toList();
        if (pezzi.length >= 2) {
          final prezzo = centesimiDa(pezzi.last) ?? 0;
          final q = pezzi[pezzi.length - 2];
          final testi = pezzi.sublist(0, pezzi.length - 2);
          while (testi.length < s.colonne.length) {
            testi.add('');
          }
          s.righe.add(
            RigaScheda(
              testi: testi.take(s.colonne.length).toList(),
              quantita: q.isEmpty ? '1' : q,
              prezzo: prezzo,
              sconto: perCento('sconto'),
              iva: perCento('iva'),
            ),
          );
        }
      } else if (basso.startsWith('totale:')) {
        // si ricalcola
      } else if (basso == 'note:') {
        inNote = true;
      } else if (r.trim().isNotEmpty) {
        note.add(r);
      }
    }
    s.note = note.join('\n').trim();
    if (s.colonne.isEmpty) s.colonne = ['Descrizione'];
    if (s.nome.isEmpty) s.nome = 'Scheda lavori';
    if (s.righe.isEmpty) s.righe.add(RigaScheda.nuova(s.colonne.length));
    return s;
  }
}

/// Un settore: come nasce una scheda nuova. Tutto modificabile dall'utente.
class Modello {
  Modello({
    required this.id,
    required this.settore,
    required this.nomeScheda,
    required this.campi,
    required this.colonne,
    this.quantita = 'Quantità',
    this.icona = 'lavoro',
  });

  final String id;
  String settore, nomeScheda, quantita, icona;
  List<String> campi, colonne;

  Modello copia({String? id}) => Modello(
    id: id ?? this.id,
    settore: settore,
    nomeScheda: nomeScheda,
    campi: [...campi],
    colonne: [...colonne],
    quantita: quantita,
    icona: icona,
  );

  Map<String, Object?> get mappa => {
    'id': id,
    'settore': settore,
    'scheda': nomeScheda,
    'campi': campi,
    'colonne': colonne,
    'quantita': quantita,
    'icona': icona,
  };

  static Modello? daMappa(Object? o) {
    if (o is! Map) return null;
    try {
      return Modello(
        id: o['id'] as String,
        settore: o['settore'] as String,
        nomeScheda: o['scheda'] as String,
        campi: [for (final c in o['campi'] as List) c as String],
        colonne: [for (final c in o['colonne'] as List) c as String],
        quantita: o['quantita'] as String? ?? 'Quantità',
        icona: o['icona'] as String? ?? 'lavoro',
      );
    } catch (_) {
      return null;
    }
  }

  static List<Modello> leggi(String json) {
    try {
      return [for (final o in jsonDecode(json) as List) ?daMappa(o)];
    } catch (_) {
      return [];
    }
  }

  static String scrivi(List<Modello> l) => jsonEncode([for (final m in l) m.mappa]);
}

const _cqp = ['Codice', 'Descrizione'];

Modello _m(
  String id,
  String settore,
  String scheda,
  List<String> campi,
  List<String> colonne, {
  String quantita = 'Quantità',
  String icona = 'lavoro',
}) => Modello(
  id: id,
  settore: settore,
  nomeScheda: scheda,
  campi: campi,
  colonne: colonne,
  quantita: quantita,
  icona: icona,
);

/// I settori già pronti. L'id non cambia mai (le modifiche dell'utente si salvano con lo stesso id).
final List<Modello> modelliPronti = List.unmodifiable([
  _m('generico', 'Generico', 'Scheda lavori', ['Oggetto'], ['Descrizione']),
  _m('auto', 'Officina e autoricambi', 'Manutenzione auto', ['Targa', 'Modello', 'Km'], _cqp, icona: 'auto'),
  _m('moto', 'Moto e scooter', 'Manutenzione moto', ['Targa', 'Modello', 'Km'], _cqp, icona: 'moto'),
  _m('gomme', 'Gommista', 'Scheda pneumatici', ['Targa', 'Modello', 'Km', 'Misura gomme'], _cqp, icona: 'auto'),
  _m(
    'carrozzeria',
    'Carrozzeria',
    'Scheda carrozzeria',
    ['Targa', 'Modello', 'Colore'],
    ['Descrizione'],
    quantita: 'Ore',
    icona: 'auto',
  ),
  _m(
    'mezzi',
    'Mezzi pesanti e agricoli',
    'Manutenzione mezzo',
    ['Targa o matricola', 'Modello', 'Ore motore'],
    _cqp,
    icona: 'camion',
  ),
  _m('nautica', 'Nautica', 'Manutenzione barca', ['Nome barca', 'Motore', 'Ore motore'], _cqp, icona: 'barca'),
  _m('bici', 'Biciclette', 'Scheda bici', ['Modello', 'Telaio'], ['Descrizione'], icona: 'bici'),
  _m('edilizia', 'Edilizia', 'Scheda cantiere', ['Cantiere', 'Indirizzo'], ['Lavorazione', 'Unità'], icona: 'edilizia'),
  _m('idraulica', 'Idraulica', 'Scheda intervento', ['Indirizzo', 'Impianto'], _cqp, icona: 'idraulica'),
  _m('elettrico', 'Impianti elettrici', 'Scheda intervento', ['Indirizzo', 'Impianto'], _cqp, icona: 'elettrico'),
  _m(
    'caldaie',
    'Caldaie e climatizzatori',
    'Manutenzione impianto',
    ['Marca e modello', 'Matricola', 'Indirizzo'],
    _cqp,
    icona: 'clima',
  ),
  _m(
    'imbianchino',
    'Imbianchino e cartongesso',
    'Scheda lavori',
    ['Indirizzo', 'Locali'],
    ['Lavorazione'],
    quantita: 'Mq',
    icona: 'pittura',
  ),
  _m(
    'falegname',
    'Falegnameria e serramenti',
    'Scheda lavori',
    ['Indirizzo', 'Misure'],
    ['Descrizione'],
    icona: 'falegname',
  ),
  _m(
    'giardino',
    'Giardinaggio',
    'Scheda verde',
    ['Indirizzo', 'Superficie'],
    ['Lavorazione'],
    quantita: 'Ore',
    icona: 'verde',
  ),
  _m('pulizie', 'Pulizie', 'Scheda servizio', ['Indirizzo', 'Locali'], ['Servizio'], quantita: 'Ore', icona: 'pulizie'),
  _m('traslochi', 'Traslochi e trasporti', 'Scheda trasporto', ['Da', 'A', 'Mezzo'], ['Descrizione'], icona: 'camion'),
  _m(
    'informatica',
    'Informatica',
    'Scheda assistenza',
    ['Dispositivo', 'Numero di serie'],
    ['Descrizione'],
    icona: 'pc',
  ),
  _m(
    'telefoni',
    'Telefoni ed elettronica',
    'Scheda riparazione',
    ['Dispositivo', 'IMEI o seriale', 'Difetto'],
    _cqp,
    icona: 'telefono',
  ),
  _m(
    'elettrodomestici',
    'Elettrodomestici',
    'Scheda riparazione',
    ['Apparecchio', 'Marca e modello', 'Matricola'],
    _cqp,
    icona: 'elettrodomestico',
  ),
  _m(
    'alimentari',
    'Alimentari e forniture',
    'Ordine / consegna',
    ['Consegna il'],
    ['Codice', 'Prodotto'],
    icona: 'spesa',
  ),
  _m('ristorazione', 'Ristorazione e catering', 'Scheda evento', ['Evento', 'Persone'], ['Portata'], icona: 'cibo'),
  _m(
    'estetica',
    'Parrucchiere ed estetica',
    'Scheda trattamento',
    ['Trattamento'],
    ['Servizio o prodotto'],
    icona: 'estetica',
  ),
  _m(
    'animali',
    'Animali (toelettatura, veterinario)',
    'Scheda animale',
    ['Nome', 'Razza', 'Peso'],
    ['Servizio o prodotto'],
    icona: 'animali',
  ),
  _m(
    'noleggio',
    'Noleggio',
    'Scheda noleggio',
    ['Oggetto', 'Dal', 'Al'],
    ['Descrizione'],
    quantita: 'Giorni',
    icona: 'noleggio',
  ),
]);

/// Pronti (con le modifiche dell'utente al loro posto) + quelli creati dall'utente, in fondo.
List<Modello> tuttiIModelli(List<Modello> personali) {
  final perId = {for (final m in personali) m.id: m};
  return [
    for (final p in modelliPronti) perId[p.id] ?? p.copia(),
    for (final m in personali)
      if (!modelliPronti.any((p) => p.id == m.id)) m,
  ];
}

/// Lo storico dei lavori di un cliente come messaggio (WhatsApp, email…): una riga per lavoro, poi il totale di tutti.
String riepilogoStorico(String cliente, List<Scheda> lavori) {
  final b = StringBuffer()..writeln('*Storico lavori*');
  if (cliente.trim().isNotEmpty) b.writeln(cliente.trim());
  b.writeln();
  for (final s in lavori) {
    final cosa = [s.titolo, s.oggetto].where((x) => x.trim().isNotEmpty).join(' · ');
    final righe = s.righe.where((r) => !r.vuota).map((r) => r.testi.where((t) => t.trim().isNotEmpty).join(' ')).join(', ');
    b.writeln('• ${giornoScritto(s.data)} $cosa: ${euro(s.totale)}');
    if (righe.isNotEmpty) b.writeln('  $righe');
  }
  final imponibile = lavori.fold(0, (a, s) => a + s.imponibile);
  final iva = lavori.fold(0, (a, s) => a + s.iva);
  b.writeln();
  if (iva > 0) {
    b
      ..writeln('Imponibile: ${euro(imponibile)}')
      ..writeln('IVA: ${euro(iva)}');
  }
  b.write('*Totale: ${euro(imponibile + iva)}*');
  return b.toString();
}
