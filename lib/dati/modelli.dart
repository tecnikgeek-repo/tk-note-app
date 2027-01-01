// Cartelle (cliente o normali, una dentro l'altra), note, liste e documenti.
import 'dart:convert';

class Cartella {
  Cartella({
    this.id = 0,
    this.uid = '',
    this.agg = 0,
    this.padre,
    required this.nome,
    this.colore = 1,
    this.cliente = false,
    this.telefono = '',
    this.email = '',
    this.indirizzo = '',
    this.creata = 0,
    this.cestinata = 0,
    this.rifClienti = '',
    this.campi = '',
  });

  int id;

  /// Gli altri dati del cliente (Vettura, Targa, Km…), righe «Nome: valore»: vedi campi_cliente.dart.
  String campi;

  /// uid del cliente legato in tk-clienti (coppia); vuoto = non ancora legata.
  String rifClienti;

  /// Uguale su tutti i dispositivi, per la sincronizzazione.
  String uid;

  /// Momento dell'ultimo cambiamento di qualunque tipo.
  int agg;
  int? padre;
  String nome;
  int colore;
  bool cliente;
  String telefono, email, indirizzo;
  int creata;

  /// Momento in cui è finita nel cestino; 0 = non è nel cestino.
  int cestinata;

  factory Cartella.daMappa(Map<String, Object?> m) => Cartella(
        id: m['id'] as int,
        uid: m['uid'] as String? ?? '',
        agg: m['agg'] as int? ?? 0,
        padre: m['padre'] as int?,
        nome: m['nome'] as String,
        colore: m['colore'] as int,
        cliente: m['cliente'] == 1,
        telefono: m['telefono'] as String,
        email: m['email'] as String,
        indirizzo: m['indirizzo'] as String,
        creata: m['creata'] as int,
        cestinata: m['cestinata'] as int,
        rifClienti: m['rif_clienti'] as String? ?? '',
        campi: m['campi'] as String? ?? '',
      );

  Map<String, Object?> get mappa => {
        if (id > 0) 'id': id,
        'uid': uid,
        'agg': agg,
        'padre': padre,
        'nome': nome,
        'colore': colore,
        'cliente': cliente ? 1 : 0,
        'telefono': telefono,
        'email': email,
        'indirizzo': indirizzo,
        'creata': creata,
        'cestinata': cestinata,
        'rif_clienti': rifClienti,
        'campi': campi,
      };
}

class RigaLista {
  RigaLista(this.testo, {this.fatta = false});
  String testo;
  bool fatta;
}

enum Ripeti {
  mai('Una volta sola'),
  giorno('Ogni giorno'),
  settimana('Ogni settimana'),
  mese('Ogni mese'),
  anno('Ogni anno'),
  // in fondo: le versioni vecchie leggono un numero che non conoscono come «ogni anno»
  dueAnni('Ogni 2 anni');

  const Ripeti(this.etichetta);
  final String etichetta;
}

class Nota {
  Nota({
    this.id = 0,
    this.uid = '',
    this.agg = 0,
    this.cartella,
    this.lista = false,
    this.conto = false,
    this.scheda = false,
    this.titolo = '',
    this.testo = '',
    List<RigaLista>? righe,
    this.colore = 2,
    this.fatta = false,
    this.protetta = false,
    this.archiviata = false,
    this.promemoria = 0,
    this.ripeti = Ripeti.mai,
    this.creata = 0,
    this.modificata = 0,
    this.cestinata = 0,
  }) : righe = righe ?? [];

  int id;

  /// Uguale su tutti i dispositivi, per la sincronizzazione.
  String uid;

  /// Momento dell'ultimo cambiamento di qualunque tipo.
  int agg;
  int? cartella;
  bool lista;

  /// Conto da incassare (fattura e pagamenti): sta tutto nel testo, scritto in modo leggibile (vedi conto.dart).
  /// Nel database è `lista = 2`: le versioni vecchie la vedono come una nota normale, con lo stesso testo.
  bool conto;

  /// Scheda lavori (testata del settore, righe, totale): anche lei tutta nel testo (vedi scheda.dart).
  /// Nel database è `lista = 3`; le versioni vecchie la vedono come una nota normale.
  bool scheda;
  String titolo, testo;
  List<RigaLista> righe;
  int colore;
  bool fatta, protetta, archiviata;

  /// Giorno e ora del promemoria (millisecondi); 0 = nessuno.
  int promemoria;
  Ripeti ripeti;
  int creata, modificata, cestinata;

  bool get vuota =>
      titolo.trim().isEmpty && testo.trim().isEmpty && righe.every((r) => r.testo.trim().isEmpty);

  /// Testo semplice, per condividere e per la ricerca.
  String get comeTesto => lista ? righe.map((r) => '${r.fatta ? '[x]' : '[ ]'} ${r.testo}').join('\n') : testo;

  /// Titolo da mostrare: quello scritto, altrimenti la prima riga (mai quella di una nota protetta).
  String get nomeVisibile {
    if (titolo.trim().isNotEmpty) return titolo.trim();
    if (protetta) return 'Nota protetta';
    final t = lista ? righe.map((r) => r.testo).join('\n') : testo;
    final prima = t.trim().split('\n').first.trim();
    return prima.isEmpty ? 'Senza titolo' : prima;
  }

  factory Nota.daMappa(Map<String, Object?> m) => Nota(
        id: m['id'] as int,
        uid: m['uid'] as String? ?? '',
        agg: m['agg'] as int? ?? 0,
        cartella: m['cartella'] as int?,
        lista: m['lista'] == 1,
        conto: m['lista'] == 2,
        scheda: m['lista'] == 3,
        titolo: m['titolo'] as String,
        testo: m['testo'] as String,
        righe: [
          for (final r in jsonDecode(m['righe'] as String) as List) RigaLista(r['t'] as String, fatta: r['f'] == true)
        ],
        colore: m['colore'] as int,
        fatta: m['fatta'] == 1,
        protetta: m['protetta'] == 1,
        archiviata: m['archiviata'] == 1,
        promemoria: m['promemoria'] as int,
        ripeti: Ripeti.values[(m['ripeti'] as int).clamp(0, Ripeti.values.length - 1)],
        creata: m['creata'] as int,
        modificata: m['modificata'] as int,
        cestinata: m['cestinata'] as int,
      );

  Map<String, Object?> get mappa => {
        if (id > 0) 'id': id,
        'uid': uid,
        'agg': agg,
        'cartella': cartella,
        'lista': scheda ? 3 : (conto ? 2 : (lista ? 1 : 0)),
        'titolo': titolo,
        'testo': testo,
        'righe': jsonEncode([for (final r in righe) {'t': r.testo, 'f': r.fatta}]),
        'colore': colore,
        'fatta': fatta ? 1 : 0,
        'protetta': protetta ? 1 : 0,
        'archiviata': archiviata ? 1 : 0,
        'promemoria': promemoria,
        'ripeti': ripeti.index,
        'creata': creata,
        'modificata': modificata,
        'cestinata': cestinata,
      };
}

enum TipoDoc { pdf, excel, word, immagine, altro }

class Documento {
  Documento({
    this.id = 0,
    this.uid = '',
    this.agg = 0,
    required this.cartella,
    required this.nome,
    required this.file,
    this.dimensione = 0,
    this.hash = '',
    this.hashSync = '',
    this.creata = 0,
    this.cestinata = 0,
  });

  int id;

  /// Uguale su tutti i dispositivi, per la sincronizzazione.
  String uid;

  /// Momento dell'ultimo cambiamento di qualunque tipo.
  int agg;
  int cartella;

  /// Nome che vede l'utente («Preventivo.pdf»).
  String nome;

  /// Nome del file dentro la cartella «documenti» dell'app.
  String file;
  int dimensione, creata, cestinata;

  /// Impronta del contenuto, e quella dell'ultima sincronizzazione.
  String hash, hashSync;

  String get estensione => nome.contains('.') ? nome.split('.').last.toLowerCase() : '';

  TipoDoc get tipo => switch (estensione) {
        'pdf' => TipoDoc.pdf,
        'xls' || 'xlsx' || 'xlsm' || 'ods' || 'csv' => TipoDoc.excel,
        'doc' || 'docx' || 'odt' || 'rtf' || 'txt' => TipoDoc.word,
        'jpg' || 'jpeg' || 'png' || 'webp' || 'gif' || 'heic' => TipoDoc.immagine,
        _ => TipoDoc.altro,
      };

  factory Documento.daMappa(Map<String, Object?> m) => Documento(
        id: m['id'] as int,
        uid: m['uid'] as String? ?? '',
        agg: m['agg'] as int? ?? 0,
        cartella: m['cartella'] as int,
        nome: m['nome'] as String,
        file: m['file'] as String,
        dimensione: m['dimensione'] as int,
        hash: m['hash'] as String? ?? '',
        hashSync: m['hash_sync'] as String? ?? '',
        creata: m['creata'] as int,
        cestinata: m['cestinata'] as int,
      );

  Map<String, Object?> get mappa => {
        if (id > 0) 'id': id,
        'uid': uid,
        'agg': agg,
        'cartella': cartella,
        'nome': nome,
        'file': file,
        'dimensione': dimensione,
        'hash': hash,
        'hash_sync': hashSync,
        'creata': creata,
        'cestinata': cestinata,
      };
}
