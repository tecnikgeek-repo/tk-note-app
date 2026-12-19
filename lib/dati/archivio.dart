// Tutti i dati dell'app in memoria, salvati nel database a ogni modifica; i documenti sono copie dentro l'app.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'modelli.dart';
import 'scheda.dart';

int adesso() => DateTime.now().millisecondsSinceEpoch;

final _caso = Random.secure();

/// Nome unico, uguale su tutti i dispositivi.
String nuovoUid() => [for (var i = 0; i < 16; i++) _caso.nextInt(256).toRadixString(16).padLeft(2, '0')].join();

Future<String> impronta(File f) async => (await md5.bind(f.openRead()).first).toString();

const _nonCopia = 'Il file scelto non è una copia di tk-note.';

class Archivio extends ChangeNotifier {
  Archivio(this.db, this.cartellaDocumenti);

  final Database db;

  /// Cartella dell'app con le copie dei documenti.
  final Directory cartellaDocumenti;

  final Map<int, Cartella> _cartelle = {};
  final Map<int, Nota> _note = {};
  final Map<int, Documento> _documenti = {};

  /// Le schede preferite: uid → (ultimo cambiamento, modello con id = uid).
  final Map<String, (int, Modello)> _preferite = {};

  /// Cose eliminate per sempre (uid → quando), così spariscono anche dagli altri dispositivi.
  final Map<String, int> eliminati = {};

  /// Nota aperta a schermo: la sincronizzazione non la cambia mentre si scrive.
  String? notaAperta;

  /// Chiamata dopo ogni modifica (promemoria e riquadri sulla schermata Home).
  void Function()? onModifica;

  Future<void> ricarica() async {
    final c = (await db.query('cartelle')).map(Cartella.daMappa).toList();
    final n = (await db.query('note')).map(Nota.daMappa).toList();
    final d = (await db.query('documenti')).map(Documento.daMappa).toList();
    final e = await db.query('eliminati');
    final pref = await db.query('preferite');
    _preferite.clear();
    for (final r in pref) {
      if (_modelloDa(r) case final m?) _preferite[m.id] = (r['agg'] as int, m);
    }
    eliminati
      ..clear()
      ..addEntries(e.map((x) => MapEntry(x['uid'] as String, x['quando'] as int)));
    _cartelle
      ..clear()
      ..addEntries(c.map((x) => MapEntry(x.id, x)));
    _note
      ..clear()
      ..addEntries(n.map((x) => MapEntry(x.id, x)));
    _documenti
      ..clear()
      ..addEntries(d.map((x) => MapEntry(x.id, x)));
    await _completa();
    notifyListeners();
  }

  /// Dati nati prima della sincronizzazione: mette uid, data del cambiamento e impronta dei documenti.
  Future<void> _completa() async {
    for (final c in _cartelle.values.where((x) => x.uid.isEmpty)) {
      c.uid = nuovoUid();
      c.agg = c.creata;
      await scriviRiga(c);
    }
    for (final n in _note.values.where((x) => x.uid.isEmpty)) {
      n.uid = nuovoUid();
      n.agg = n.modificata;
      await scriviRiga(n);
    }
    for (final d in _documenti.values.where((x) => x.uid.isEmpty || x.hash.isEmpty)) {
      if (d.uid.isEmpty) d.uid = nuovoUid();
      if (d.agg == 0) d.agg = d.creata;
      final f = fileDi(d);
      if (d.hash.isEmpty && f.existsSync()) d.hash = await impronta(f);
      await scriviRiga(d);
    }
  }

  // ── schede preferite ──

  /// In ordine alfabetico.
  List<Modello> get preferite =>
      [for (final (_, m) in _preferite.values) m]
        ..sort((a, b) => a.nomeScheda.toLowerCase().compareTo(b.nomeScheda.toLowerCase()));

  static Modello? _modelloDa(Map<String, Object?> r) {
    final uid = r['uid'], dati = r['dati'];
    if (uid is! String || uid.isEmpty || dati is! String || r['agg'] is! int) return null;
    return Modello.leggi('[$dati]').firstOrNull?.copia(id: uid);
  }

  Map<String, Object?> _rigaPreferita(String uid, int agg, Modello m) =>
      {'uid': uid, 'agg': agg, 'dati': jsonEncode(m.mappa)};

  /// Le righe per la sincronizzazione e per la copia di sicurezza.
  List<Map<String, Object?>> get righePreferite =>
      [for (final MapEntry(key: uid, value: (agg, m)) in _preferite.entries) _rigaPreferita(uid, agg, m)];

  /// Salva una scheda fra le preferite. Con l'id di una che c'è già la cambia; altrimenti, se ce n'è una con lo
  /// stesso nome, aggiorna quella.
  Future<Modello> salvaPreferita(Modello m) async {
    final nome = m.nomeScheda.trim().toLowerCase();
    final uid = _preferite.containsKey(m.id)
        ? m.id
        : preferite.where((x) => x.nomeScheda.trim().toLowerCase() == nome).firstOrNull?.id ?? nuovoUid();
    final prima = _preferite[uid]?.$1 ?? 0;
    final ora = adesso();
    final nuova = m.copia(id: uid);
    await _scriviPreferita(uid, ora > prima ? ora : prima + 1, nuova);
    _cambiato();
    return nuova;
  }

  Future<void> _scriviPreferita(String uid, int agg, Modello m) async {
    await db.insert('preferite', _rigaPreferita(uid, agg, m), conflictAlgorithm: ConflictAlgorithm.replace);
    _preferite[uid] = (agg, m);
  }

  Future<void> _togliPreferita(String uid, int quando) async {
    await db.transaction((t) async {
      await segnaEliminato(t, uid, quando);
      await t.delete('preferite', where: 'uid = ?', whereArgs: [uid]);
    });
    _preferite.remove(uid);
  }

  Future<void> eliminaPreferita(String uid) async {
    final prima = _preferite[uid]?.$1 ?? 0;
    final ora = adesso();
    await _togliPreferita(uid, ora > prima ? ora : prima);
    _cambiato();
  }

  /// Le preferite di un altro dispositivo (null = una versione di tk-note che non le ha): vale l'ultimo cambiamento.
  Future<void> unisciPreferite(List<Object?>? righe, Map<String, int> tolte) async {
    for (final MapEntry(key: uid, value: quando) in tolte.entries) {
      if (_preferite[uid] case (final agg, _) when agg <= quando) await _togliPreferita(uid, quando);
    }
    for (final r in righe ?? const []) {
      if (r is! Map) continue;
      final riga = r.cast<String, Object?>();
      final m = _modelloDa(riga);
      if (m == null) continue;
      final agg = riga['agg'] as int;
      if ((eliminati[m.id] ?? -1) >= agg || (_preferite[m.id]?.$1 ?? -1) >= agg) continue;
      await _scriviPreferita(m.id, agg, m);
    }
  }

  static String tabella(Object o) => switch (o) { Cartella() => 'cartelle', Nota() => 'note', _ => 'documenti' };

  /// Scrive nel database senza cambiare la data e senza avvisare (usata anche dalla sincronizzazione).
  Future<void> scriviRiga(Object o) async {
    final (int id, Map<String, Object?> m) = switch (o) {
      Cartella c => (c.id, c.mappa),
      Nota n => (n.id, n.mappa),
      Documento d => (d.id, d.mappa),
      _ => throw ArgumentError(),
    };
    if (id != 0) {
      await db.update(tabella(o), m, where: 'id = ?', whereArgs: [id]);
      return;
    }
    final nuovo = await db.insert(tabella(o), m);
    switch (o) {
      case Cartella c:
        _cartelle[c.id = nuovo] = c;
      case Nota n:
        _note[n.id = nuovo] = n;
      case Documento d:
        _documenti[d.id = nuovo] = d;
    }
  }

  Future<void> rileggiNota(int id) async {
    final r = await db.query('note', where: 'id = ?', whereArgs: [id]);
    if (r.isNotEmpty) _note[id] = Nota.daMappa(r.first);
  }

  Future<void> rileggiDocumento(int id) async {
    final r = await db.query('documenti', where: 'id = ?', whereArgs: [id]);
    if (r.isNotEmpty) _documenti[id] = Documento.daMappa(r.first);
  }

  final Map<int, (int, int)> _visti = {};

  /// Su iPhone: dove stanno le copie date alle altre app (visibili nell'app File). Null su Android.
  Directory? cartellaAperti;

  static String nomeFile(String nome) {
    final n = nome.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_');
    return RegExp(r'^\.*$').hasMatch(n) ? 'documento' : n;
  }

  /// La copia da dare all'altra app; quello che ci viene salvato sopra torna nel documento.
  Future<File> copiaAperta(Documento d) async {
    await _riprendiCopie();
    final dir = Directory(p.join(cartellaAperti!.path, d.uid));
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    final f = await fileDi(d).copy(p.join(dir.path, nomeFile(d.nome)));
    // com'era quando l'ho data: solo se cambia torna nel documento
    File(p.join(dir.path, '.impronta')).writeAsStringSync(await impronta(f));
    return f;
  }

  Future<void> _riprendiCopie() async {
    final base = cartellaAperti;
    if (base == null || !base.existsSync()) return;
    for (final dir in base.listSync().whereType<Directory>().toList()) {
      final d = _documenti.values.where((x) => x.uid == p.basename(dir.path)).firstOrNull;
      final f = dir.listSync().whereType<File>().where((f) => !p.basename(f.path).startsWith('.')).firstOrNull;
      if (d == null || f == null) {
        dir.deleteSync(recursive: true);
        continue;
      }
      final h = await impronta(f);
      final segno = File(p.join(dir.path, '.impronta'));
      if (segno.existsSync() && segno.readAsStringSync() != h) {
        await f.copy(fileDi(d).path);
        segno.writeAsStringSync(h);
      } else if (DateTime.now().difference(f.lastModifiedSync()).inDays >= 7) {
        dir.deleteSync(recursive: true);
      }
    }
  }

  /// Mette un altro file al posto di quello attuale.
  Future<void> sostituisciDocumento(Documento d, Stream<List<int>> dati) async {
    final t = File('${fileDi(d).path}.nuovo');
    try {
      await dati.cast<List<int>>().pipe(t.openWrite());
      await t.rename(fileDi(d).path);
    } finally {
      if (t.existsSync()) t.deleteSync();
    }
    await controllaDocumenti();
  }

  static int _dopo(int prima) => max(adesso(), prima + 1);

  Iterable<Cartella> get tutteCartelle => _cartelle.values;
  Iterable<Nota> get tutteNote => _note.values;
  Iterable<Documento> get tuttiDocumenti => _documenti.values;

  /// Finita una sincronizzazione che ha portato novità.
  void sincronizzato() => _cambiato();

  /// Documenti cambiati da un'altra app (es. un Excel salvato): aggiorna peso e impronta. Vero se ce n'erano.
  Future<bool> controllaDocumenti() async {
    var cambiati = false;
    await _riprendiCopie();
    for (final d in _documenti.values.toList()) {
      final f = fileDi(d);
      if (!f.existsSync()) continue;
      final st = await f.stat();
      final segno = (st.modified.millisecondsSinceEpoch, st.size);
      if (_visti[d.id] == segno) continue;
      final h = await impronta(f);
      _visti[d.id] = segno;
      if (h == d.hash) continue;
      d
        ..hash = h
        ..dimensione = await f.length()
        ..agg = _dopo(d.agg);
      await scriviRiga(d);
      cambiati = true;
    }
    if (cambiati) _cambiato();
    return cambiati;
  }

  void _cambiato() {
    notifyListeners();
    onModifica?.call();
  }

  /// Ridisegna le schermate senza cambiare i dati (es. righe/griglia).
  void aggiornaVista() => notifyListeners();

  // ── letture ──

  Cartella? cartella(int? id) => id == null ? null : _cartelle[id];
  Nota? nota(int id) => _note[id];

  /// Vero se la cartella, o una di quelle che la contengono, è nel cestino (o non c'è più).
  bool cartellaNascosta(int? id) {
    final visti = <int>{};
    while (id != null && visti.add(id)) {
      final c = _cartelle[id];
      if (c == null || c.cestinata > 0) return true;
      id = c.padre;
    }
    return false;
  }

  bool visibile(Nota n) => n.cestinata == 0 && !cartellaNascosta(n.cartella);

  List<Cartella> cartelleIn(int? padre) =>
      _cartelle.values.where((c) => c.padre == padre && c.cestinata == 0).toList()
        ..sort((a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()));

  /// Tutte le note visibili e non archiviate.
  List<Nota> get note => _note.values.where((n) => visibile(n) && !n.archiviata).toList();
  List<Nota> get archiviate => _note.values.where((n) => visibile(n) && n.archiviata).toList();
  List<Nota> noteIn(int cartella) => note.where((n) => n.cartella == cartella).toList();

  List<Documento> documentiIn(int cartella) =>
      _documenti.values.where((d) => d.cartella == cartella && d.cestinata == 0).toList()
        ..sort((a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()));

  List<Cartella> get cartelle => _cartelle.values.where((c) => !cartellaNascosta(c.id)).toList();
  List<Documento> get documenti =>
      _documenti.values.where((d) => d.cestinata == 0 && !cartellaNascosta(d.cartella)).toList();

  /// Dalla prima cartella fino a [id].
  List<Cartella> percorso(int? id) {
    final out = <Cartella>[];
    while (id != null && out.length < 50) {
      final c = _cartelle[id];
      if (c == null) break;
      out.insert(0, c);
      id = c.padre;
    }
    return out;
  }

  String nomePercorso(int? id) => percorso(id).map((c) => c.nome).join(' › ');

  /// [id] e tutte le cartelle che contiene, anche in profondità.
  Set<int> conDiscendenti(int id) {
    final out = {id};
    var prima = 0;
    while (out.length != prima) {
      prima = out.length;
      out.addAll(_cartelle.values.where((c) => out.contains(c.padre)).map((c) => c.id).toList());
    }
    return out;
  }

  /// Quante cose contiene una cartella, comprese le sottocartelle: (cartelle, note, documenti).
  (int, int, int) conteggio(int id) {
    final dentro = conDiscendenti(id).where((c) => !cartellaNascosta(c)).toSet();
    return (
      dentro.where((c) => c != id).length,
      note.where((n) => dentro.contains(n.cartella)).length,
      documenti.where((d) => dentro.contains(d.cartella)).length,
    );
  }

  File fileDi(Documento d) => File(p.join(cartellaDocumenti.path, d.file));

  // ── cartelle ──

  Future<Cartella> salvaCartella(Cartella c) async {
    if (c.id == 0) c.creata = adesso();
    if (c.uid.isEmpty) c.uid = nuovoUid();
    c.agg = _dopo(c.agg);
    await scriviRiga(c);
    _cartelle[c.id] = c;
    _cambiato();
    return c;
  }

  /// Sposta una cartella; falso se finirebbe dentro sé stessa.
  Future<bool> spostaCartella(Cartella c, int? padre) async {
    if (padre != null && conDiscendenti(c.id).contains(padre)) return false;
    c.padre = padre;
    await salvaCartella(c);
    return true;
  }

  // ── note ──

  /// Le note con promemoria «una volta sola» vanno da sole in Archivio finito il loro giorno.
  /// Quelle salvate dopo quel giorno (per esempio riprese dall'Archivio) restano dove sono.
  Future<int> archiviaScaduti() async {
    final ora = adesso();
    var quante = 0;
    for (final n in _note.values.toList()) {
      if (n.promemoria == 0 || n.ripeti != Ripeti.mai || n.cestinata > 0 || n.archiviata) continue;
      final g = DateTime.fromMillisecondsSinceEpoch(n.promemoria);
      final fine = DateTime(g.year, g.month, g.day + 1).millisecondsSinceEpoch;
      if (fine > ora || n.agg >= fine) continue;
      n.archiviata = true;
      await salvaNota(n, toccata: false);
      quante++;
    }
    return quante;
  }

  Future<Nota> salvaNota(Nota n, {bool toccata = true}) async {
    if (toccata) n.modificata = adesso();
    if (n.id == 0) n.creata = n.modificata = adesso();
    if (n.uid.isEmpty) n.uid = nuovoUid();
    n.agg = _dopo(n.agg);
    await scriviRiga(n);
    _note[n.id] = n;
    _cambiato();
    return n;
  }

  // ── documenti ──

  /// Copia [dati] dentro l'app e li mette nella cartella.
  Future<Documento> aggiungiDocumento(int cartella, String nome, Stream<List<int>> dati) async {
    await cartellaDocumenti.create(recursive: true);
    var est = p.extension(nome).toLowerCase();
    if (!RegExp(r'^\.[a-z0-9]{1,8}$').hasMatch(est)) est = '';
    final file = '${DateTime.now().microsecondsSinceEpoch}$est';
    final dest = File(p.join(cartellaDocumenti.path, file));
    final Documento d;
    try {
      await dati.cast<List<int>>().pipe(dest.openWrite());
      d = Documento(cartella: cartella, nome: nome, file: file, dimensione: await dest.length(), creata: adesso())
        ..uid = nuovoUid()
        ..agg = adesso()
        ..hash = await impronta(dest);
      await scriviRiga(d);
    } catch (_) {
      if (dest.existsSync()) dest.deleteSync();
      rethrow;
    }
    _documenti[d.id] = d;
    _cambiato();
    return d;
  }

  Future<void> salvaDocumento(Documento d) async {
    d.agg = _dopo(d.agg);
    await scriviRiga(d);
    _documenti[d.id] = d;
    _cambiato();
  }

  // ── cestino ──

  List<Object> get cestino => <Object>[
        ..._cartelle.values.where((c) => c.cestinata > 0),
        ..._note.values.where((n) => n.cestinata > 0),
        ..._documenti.values.where((d) => d.cestinata > 0),
      ]..sort((a, b) => quandoCestinato(b).compareTo(quandoCestinato(a)));

  static int quandoCestinato(Object o) => switch (o) {
        Cartella c => c.cestinata,
        Nota n => n.cestinata,
        Documento d => d.cestinata,
        _ => 0,
      };

  Future<void> cestina(Object o) => _segna(o, adesso());

  /// Rimette a posto. Se la cartella che li conteneva non c'è più, cartelle e note tornano nell'elenco principale.
  /// Falso se è un documento rimasto senza cartella.
  Future<bool> ripristina(Object o) async {
    if (o is Documento && cartellaNascosta(o.cartella)) return false;
    if (o is Cartella && cartellaNascosta(o.padre)) o.padre = null;
    if (o is Nota && cartellaNascosta(o.cartella)) o.cartella = null;
    await _segna(o, 0);
    return true;
  }

  Future<void> _segna(Object o, int quando) async {
    switch (o) {
      case Cartella c:
        c.cestinata = quando;
        await salvaCartella(c);
      case Nota n:
        n.cestinata = quando;
        await salvaNota(n, toccata: false);
      case Documento d:
        d.cestinata = quando;
        await salvaDocumento(d);
      default:
    }
  }

  /// Elimina per sempre: una cartella porta con sé tutto quello che contiene.
  Future<void> elimina(Object o) async {
    await eliminaRighe(o, adesso());
    _cambiato();
  }

  Future<void> segnaEliminato(DatabaseExecutor t, String uid, int quando) async {
    if (uid.isEmpty || (eliminati[uid] ?? -1) >= quando) return;
    eliminati[uid] = quando;
    await t.insert('eliminati', {'uid': uid, 'quando': quando}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> eliminaRighe(Object o, int quando, {bool conContenuto = true}) async {
    final cart = o is! Cartella ? <int>{} : conContenuto ? conDiscendenti(o.id) : {o.id};
    final note = o is Nota ? [o] : !conContenuto ? <Nota>[] : _note.values.where((n) => cart.contains(n.cartella)).toList();
    final doc = o is Documento ? [o] : !conContenuto ? <Documento>[] : _documenti.values.where((d) => cart.contains(d.cartella)).toList();
    await db.transaction((t) async {
      for (final c in cart) {
        await segnaEliminato(t, _cartelle[c]?.uid ?? '', quando);
        await t.delete('cartelle', where: 'id = ?', whereArgs: [c]);
      }
      for (final n in note) {
        await segnaEliminato(t, n.uid, quando);
        await t.delete('note', where: 'id = ?', whereArgs: [n.id]);
      }
      for (final d in doc) {
        await segnaEliminato(t, d.uid, quando);
        await t.delete('documenti', where: 'id = ?', whereArgs: [d.id]);
      }
    });
    cart.forEach(_cartelle.remove);
    for (final n in note) {
      _note.remove(n.id);
    }
    for (final d in doc) {
      _documenti.remove(d.id);
      try {
        final f = fileDi(d);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
  }

  Future<void> svuotaCestino() async {
    for (final o in cestino) {
      await elimina(o);
    }
  }

  // ── copia di sicurezza: uno ZIP con i dati e tutti i documenti ──

  Future<void> creaCopia(File dest) async {
    final zip = ZipFileEncoder()..create(dest.path);
    try {
      zip.addArchiveFile(ArchiveFile.string(
          'tk-note.json',
          jsonEncode({
            'app': 'tk-note',
            'formato': 1,
            'creata': adesso(),
            'cartelle': [for (final c in _cartelle.values) c.mappa],
            'note': [for (final n in _note.values) n.mappa],
            'documenti': [for (final d in _documenti.values) d.mappa],
            'preferite': righePreferite,
          })));
      for (final d in _documenti.values) {
        final f = fileDi(d);
        if (f.existsSync()) await zip.addFile(f, 'documenti/${d.file}');
      }
    } finally {
      await zip.close();
    }
  }

  /// Rimette i dati di una copia al posto di quelli attuali. Lancia una frase (String) se il file non va bene.
  Future<void> ripristinaCopia(File zip) async {
    final nuova = Directory('${cartellaDocumenti.path}-nuova');
    final vecchia = Directory('${cartellaDocumenti.path}-vecchia');
    final ingresso = InputFileStream(zip.path);
    try {
      final List<Cartella> cart;
      final List<Nota> note;
      final List<Documento> doc;
      // null = copia fatta prima delle schede preferite: restano quelle di adesso
      final List<Modello>? pref;
      final Archive a;
      try {
        a = ZipDecoder().decodeStream(ingresso);
        final j = jsonDecode(utf8.decode(a.findFile('tk-note.json')!.readBytes()!)) as Map<String, dynamic>;
        if (j['app'] != 'tk-note') throw const FormatException();
        cart = [for (final m in j['cartelle'] as List) Cartella.daMappa((m as Map).cast())];
        note = [for (final m in j['note'] as List) Nota.daMappa((m as Map).cast())];
        doc = [for (final m in j['documenti'] as List) Documento.daMappa((m as Map).cast())];
        pref = j['preferite'] == null
            ? null
            : [for (final m in j['preferite'] as List) ?_modelloDa((m as Map).cast())];
      } catch (e) {
        debugPrint('Copia non leggibile: $e');
        throw _nonCopia;
      }
      // solo nomi di file semplici: niente percorsi che escono dalla cartella dell'app
      if (doc.any((d) => !RegExp(r'^\d+(\.[a-z0-9]{1,8})?$').hasMatch(d.file))) throw _nonCopia;
      if (nuova.existsSync()) nuova.deleteSync(recursive: true);
      nuova.createSync(recursive: true);
      for (final d in doc) {
        final f = a.findFile('documenti/${d.file}');
        if (f == null) continue;
        final uscita = OutputFileStream(p.join(nuova.path, d.file));
        f.writeContent(uscita);
        await uscita.close();
      }
      final ora = adesso();
      final rimessi = <String>{};
      for (final c in cart) {
        c.agg = ora;
        if (c.uid.isEmpty) c.uid = nuovoUid();
        rimessi.add(c.uid);
      }
      for (final n in note) {
        n.agg = ora;
        if (n.uid.isEmpty) n.uid = nuovoUid();
        rimessi.add(n.uid);
      }
      for (final d in doc) {
        d
          ..agg = ora
          ..hash = ''
          ..hashSync = '';
        if (d.uid.isEmpty) d.uid = nuovoUid();
        rimessi.add(d.uid);
      }
      rimessi.addAll([for (final m in pref ?? const <Modello>[]) m.id]);
      final tolti = [
        if (pref != null) ..._preferite.keys,
        ..._cartelle.values.map((x) => x.uid),
        ..._note.values.map((x) => x.uid),
        ..._documenti.values.map((x) => x.uid)
      ].where((u) => u.isNotEmpty && !rimessi.contains(u)).toList();
      await db.transaction((t) async {
        for (final u in tolti) {
          await t.insert('eliminati', {'uid': u, 'quando': ora}, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        for (final u in rimessi) {
          await t.delete('eliminati', where: 'uid = ?', whereArgs: [u]);
        }
        for (final x in ['cartelle', 'note', 'documenti']) {
          await t.delete(x);
        }
        for (final c in cart) {
          await t.insert('cartelle', c.mappa);
        }
        for (final n in note) {
          await t.insert('note', n.mappa);
        }
        for (final d in doc) {
          await t.insert('documenti', d.mappa);
        }
        if (pref != null) {
          await t.delete('preferite');
          for (final m in pref!) {
            await t.insert('preferite', _rigaPreferita(m.id, ora, m), conflictAlgorithm: ConflictAlgorithm.replace);
          }
        }
        // i file si scambiano dentro la transazione: se non riesce, anche i dati tornano quelli di prima
        if (vecchia.existsSync()) vecchia.deleteSync(recursive: true);
        if (cartellaDocumenti.existsSync()) cartellaDocumenti.renameSync(vecchia.path);
        try {
          nuova.renameSync(cartellaDocumenti.path);
        } catch (_) {
          if (vecchia.existsSync()) vecchia.renameSync(cartellaDocumenti.path);
          rethrow;
        }
      });
      if (vecchia.existsSync()) vecchia.deleteSync(recursive: true);
    } finally {
      await ingresso.close();
      if (nuova.existsSync()) nuova.deleteSync(recursive: true);
    }
    await ricarica();
    onModifica?.call();
  }
}
