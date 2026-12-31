// Sincronizzazione: ogni dispositivo scrive il SUO file con tutti i dati e legge quelli degli altri, così due telefoni
// non si cancellano a vicenda. Di ogni cosa vale l'ultimo cambiamento. I documenti stanno in file a parte, uno per contenuto.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'archivio.dart';
import 'modelli.dart';

class FileNuvola {
  FileNuvola(this.id, this.nome, this.cambiato);
  final String id, nome;
  final DateTime cambiato;
}

/// Lo spazio online (Google Drive; nelle prove uno finto).
abstract class Nuvola {
  Future<List<FileNuvola>> elenco();
  Future<String> leggiTesto(FileNuvola f);
  Future<void> scarica(FileNuvola f, File dest);

  /// Scrive un file; [esistente] = quello da sostituire.
  Future<void> carica(String nome, File f, {FileNuvola? esistente});
  Future<void> elimina(FileNuvola f);
}

/// Cartella per i documenti rimasti senza la loro.
const _uidRecuperati = 'recuperati';

class Sincronizzatore {
  Sincronizzatore(this.a, this.nuvola, this.dispositivo, this.temp, {this.fine});

  final VoidCallback? fine;

  final Archivio a;
  final Nuvola nuvola;
  final String dispositivo;
  final Directory temp;

  String get _mioFile => 'dati-$dispositivo.json';

  /// Dopo [esegui]: quanti altri telefoni scrivono su questo spazio e quando l'ultimo l'ha fatto.
  int altri = 0;
  DateTime? ultimoAltri;

  Map<String, Object?> stato() {
    String? cart(int? id) => a.cartella(id)?.uid;
    Map<String, Object?> pulita(Map<String, Object?> m) => m
      ..remove('id')
      ..remove('file')
      ..remove('hash_sync');
    return {
      'app': 'tk-note',
      'formato': 1,
      'cartelle': [for (final c in a.tutteCartelle) pulita(c.mappa)..['padre'] = cart(c.padre)],
      'note': [for (final n in a.tutteNote) pulita(n.mappa)..['cartella'] = cart(n.cartella)],
      'documenti': [for (final d in a.tuttiDocumenti) pulita(d.mappa)..['cartella'] = cart(d.cartella)],
      'preferite': a.righePreferite,
      'eliminati': a.eliminati,
    };
  }

  Future<void> esegui() async {
    await a.controllaDocumenti();
    var files = await nuvola.elenco();
    final doc = {for (final f in files) if (f.nome.startsWith('doc-')) f.nome: f};
    final stati = <Map<String, dynamic>>[];
    final degliAltri = files.where((f) => f.nome.startsWith('dati-') && f.nome != _mioFile).toList();
    altri = degliAltri.length;
    ultimoAltri = degliAltri.isEmpty ? null : degliAltri.map((f) => f.cambiato).reduce((x, y) => x.isAfter(y) ? x : y);
    for (final f in degliAltri) {
      final m = jsonDecode(await nuvola.leggiTesto(f)) as Map<String, dynamic>;
      // una versione futura dell'app: non la capisco, quindi non tocco niente
      if (m['app'] != 'tk-note' || m['formato'] != 1) throw 'Aggiorna tk-note: un altro dispositivo ha una versione più nuova.';
      stati.add(m);
    }
    for (final m in stati) {
      await _unisci(m, doc);
    }
    await _sistema();

    // prima i documenti, poi i dati che ne parlano
    for (final d in a.tuttiDocumenti.toList()) {
      final nome = 'doc-${d.hash}';
      final f = a.fileDi(d);
      if (d.hash.isEmpty || !f.existsSync()) continue;
      if (!doc.containsKey(nome)) {
        // copia ferma: se intanto un'altra app lo cambia, non carico un contenuto a metà
        final copia = await f.copy(p.join(temp.path, 'carica'));
        if (await impronta(copia) != d.hash) continue;
        await nuvola.carica(nome, copia);
        doc[nome] = FileNuvola('', nome, DateTime.now());
      }
      if (_versioni(d).firstOrNull != d.hash) {
        d.hashSync = _conVersione(d.hash, d);
        await a.scriviRiga(d);
      }
    }
    final mio = File(p.join(temp.path, _mioFile));
    await mio.writeAsString(jsonEncode(stato()), flush: true);
    final esistenti = files.where((f) => f.nome == _mioFile).toList();
    await nuvola.carica(_mioFile, mio, esistente: esistenti.firstOrNull);
    await mio.delete();

    // documenti che nessuno usa più, fermi da una settimana (prima potrebbero essere di un telefono a metà invio)
    final usati = {
      for (final d in a.tuttiDocumenti) 'doc-${d.hash}',
      for (final m in stati)
        for (final d in m['documenti'] as List) 'doc-${(d as Map)['hash']}',
    };
    final limite = DateTime.now().subtract(const Duration(days: 7));
    for (final f in doc.values) {
      if (f.id.isNotEmpty && !usati.contains(f.nome) && f.cambiato.isBefore(limite)) await nuvola.elimina(f);
    }
    fine?.call();
  }

  /// Elimina tutto quello che tk-note tiene online: solo i suoi file. Lo spazio è comune con tk-clienti
  /// (stesso progetto Google), quindi i file degli altri non si toccano.
  Future<void> svuota() async {
    for (final f in await nuvola.elenco()) {
      if (f.nome.startsWith('dati-') || f.nome.startsWith('doc-')) await nuvola.elimina(f);
    }
  }

  Future<void> _unisci(Map<String, dynamic> m, Map<String, FileNuvola> online) async {
    final tolti = (m['eliminati'] as Map).cast<String, int>();
    Object? mia(String uid) =>
        a.tutteCartelle.where((x) => x.uid == uid).firstOrNull ??
        a.tutteNote.where((x) => x.uid == uid).firstOrNull ??
        a.tuttiDocumenti.where((x) => x.uid == uid).firstOrNull;
    int agg(Object o) => switch (o) { Cartella c => c.agg, Nota n => n.agg, Documento d => d.agg, _ => 0 };
    for (final MapEntry(key: uid, value: quando) in tolti.entries) {
      final o = mia(uid);
      if (o == null) {
        await a.segnaEliminato(a.db, uid, quando);
      } else if (agg(o) <= quando && uid != a.notaAperta) {
        // solo lei: quello che contiene ha la sua riga fra gli eliminati, il resto si salva
        await a.eliminaRighe(o, quando, conContenuto: false);
      }
    }
    // dopo gli eliminati: una scheda tolta di là non torna
    await a.unisciPreferite(m['preferite'] as List?, tolti);
    bool morto(Map<String, Object?> r) => (a.eliminati[r['uid']] ?? -1) >= (r['agg'] as int);
    List<Map<String, Object?>> righe(String k) =>
        [for (final r in m[k] as List) (r as Map).cast<String, Object?>()].where((r) => !morto(r)).toList();

    // cartelle in due giri: prima esistono tutte, poi si mettono una dentro l'altra
    final cart = {for (final c in a.tutteCartelle) c.uid: c};
    final nuove = <(Cartella, String?)>[];
    for (final r in righe('cartelle')) {
      final c = cart[r['uid']];
      if (c != null && c.agg >= (r['agg'] as int)) continue;
      final x = Cartella.daMappa({...r, 'id': 0, 'padre': null});
      if (c != null) {
        c
          ..nome = x.nome
          ..colore = x.colore
          ..cliente = x.cliente
          ..telefono = x.telefono
          ..email = x.email
          ..indirizzo = x.indirizzo
          ..creata = x.creata
          ..cestinata = x.cestinata
          ..rifClienti = x.rifClienti
          ..campi = x.campi
          ..agg = x.agg;
      } else {
        await a.scriviRiga(x);
        cart[x.uid] = x;
      }
      nuove.add((c ?? x, r['padre'] as String?));
    }
    for (final (c, padre) in nuove) {
      c.padre = cart[padre]?.id;
      await a.scriviRiga(c);
    }

    final note = {for (final n in a.tutteNote) n.uid: n};
    for (final r in righe('note')) {
      final n = note[r['uid']];
      if ((n != null && n.agg >= (r['agg'] as int)) || r['uid'] == a.notaAperta) continue;
      await a.scriviRiga(Nota.daMappa({...r, 'id': n?.id ?? 0, 'cartella': cart[r['cartella']]?.id}));
      if (n != null) await a.rileggiNota(n.id);
    }

    final doc = {for (final d in a.tuttiDocumenti) d.uid: d};
    for (final r in righe('documenti')) {
      final d = doc[r['uid']];
      final remoto = r['hash'] as String;
      final diverso = d != null && remoto != d.hash;
      // cambiato qui E di là dopo l'ultima volta: si tengono tutti e due. Una versione già vista non è una modifica
      // di là: è un dispositivo rimasto indietro (prima ogni salvataggio faceva un'«altra versione» in più)
      final visti = d == null ? const <String>[] : _versioni(d);
      final conflitto = diverso && visti.isNotEmpty && d.hash != visti.first && !visti.contains(remoto);
      final vinceDiLa = d == null || (r['agg'] as int) > d.agg;
      if (!vinceDiLa && !conflitto) continue;
      File? nuovo;
      if (d == null || diverso) {
        final f = online['doc-$remoto'];
        if (f == null) continue; // non ancora arrivato: alla prossima
        nuovo = File(p.join(temp.path, 'scarica'));
        await nuvola.scarica(f, nuovo);
        if (await impronta(nuovo) != remoto) throw 'Un documento è arrivato incompleto: riprova.';
      }
      final nomeRemoto = r['nome'] as String;
      if (conflitto) {
        final perdente = vinceDiLa ? a.fileDi(d) : nuovo!;
        await a.aggiungiDocumento(d.cartella, _nomeCopia(vinceDiLa ? d.nome : nomeRemoto), perdente.openRead());
      }
      if (!vinceDiLa) {
        d.hashSync = _conVersione(remoto, d); // l'altra versione è al sicuro nella copia
        await a.scriviRiga(d);
        continue;
      }
      var cartella = cart[r['cartella']]?.id;
      if (cartella == null) {
        final c = cart[_uidRecuperati] ?? Cartella(nome: 'Documenti recuperati', uid: _uidRecuperati, creata: adesso(), agg: adesso());
        if (c.id == 0) await a.scriviRiga(c);
        cart[_uidRecuperati] = c;
        cartella = c.id;
      }
      var est = p.extension(nomeRemoto).toLowerCase();
      if (!RegExp(r'^\.[a-z0-9]{1,8}$').hasMatch(est)) est = '';
      final x = Documento.daMappa({
        ...r,
        'id': d?.id ?? 0,
        'cartella': cartella,
        'file': d?.file ?? '${DateTime.now().microsecondsSinceEpoch}$est',
        'hash_sync': d == null ? remoto : _conVersione(remoto, d),
      });
      if (nuovo != null) {
        await a.cartellaDocumenti.create(recursive: true);
        await nuovo.copy(a.fileDi(x).path);
      }
      await a.scriviRiga(x);
      if (d != null) await a.rileggiDocumento(d.id);
      doc[x.uid] = x;
    }
  }

  /// Le versioni di un documento già passate dalla nuvola, la più recente prima (in hashSync, separate da virgole:
  /// resta un dato di questo telefono, non si manda agli altri).
  static List<String> _versioni(Documento d) => d.hashSync.isEmpty ? const [] : d.hashSync.split(',');

  static String _conVersione(String h, Documento d) => [h, ..._versioni(d).where((x) => x != h)].take(30).join(',');

  static String _nomeCopia(String nome) =>
      '${p.basenameWithoutExtension(nome)} (altra versione)${p.extension(nome)}';

  /// Dopo l'unione: niente cartelle che si contengono a vicenda, niente cose rimaste senza cartella.
  Future<void> _sistema() async {
    final esiste = {for (final c in a.tutteCartelle) c.id: c};
    for (final c in a.tutteCartelle.toList()..sort((x, y) => x.uid.compareTo(y.uid))) {
      if (c.padre != null && !esiste.containsKey(c.padre)) {
        c.padre = null;
        await a.scriviRiga(c);
      }
      final visti = {c.id};
      for (var q = c.padre; q != null; q = esiste[q]?.padre) {
        if (q == c.id) {
          c.padre = null;
          await a.scriviRiga(c);
          break;
        }
        if (!visti.add(q)) break;
      }
    }
    for (final n in a.tutteNote.where((n) => n.cartella != null && !esiste.containsKey(n.cartella)).toList()) {
      n.cartella = null;
      await a.scriviRiga(n);
    }
    for (final d in a.tuttiDocumenti.where((d) => !esiste.containsKey(d.cartella)).toList()) {
      var c = a.tutteCartelle.where((c) => c.uid == _uidRecuperati).firstOrNull;
      if (c == null) {
        c = Cartella(nome: 'Documenti recuperati', uid: _uidRecuperati, creata: adesso(), agg: adesso());
        await a.scriviRiga(c);
        esiste[c.id] = c;
      }
      c.cestinata = 0;
      await a.scriviRiga(c);
      d.cartella = c.id;
      await a.scriviRiga(d);
    }
  }
}

/// Avvia la sincronizzazione al momento giusto, una alla volta.
class Regista extends ChangeNotifier {
  Regista(this.lavoro);

  /// Il lavoro vero; null = non collegata.
  Future<void> Function()? lavoro;
  bool inCorso = false;
  String esito = '';
  Timer? _attesa;
  bool _ancora = false, _silenzio = false;

  bool get attiva => lavoro != null;

  /// Fra poco (dopo una modifica). Le novità portate dalla sincronizzazione stessa non la fanno ripartire.
  void fraPoco() {
    if (lavoro == null || _silenzio) return;
    if (inCorso) {
      _ancora = true;
      return;
    }
    _attesa?.cancel();
    _attesa = Timer(const Duration(seconds: 3), subito);
  }

  Future<void> subito() async {
    final l = lavoro;
    if (l == null || inCorso) return;
    _attesa?.cancel();
    inCorso = true;
    _ancora = false;
    notifyListeners();
    try {
      await l();
      esito = 'Tutto OK';
    } on String catch (e) {
      esito = e;
    } catch (e) {
      debugPrint('Sincronizzazione: $e');
      esito = e is SocketException || e is TimeoutException ? 'Senza Internet: riprovo più tardi.' : 'Non riuscita: riprovo più tardi.';
    } finally {
      inCorso = false;
      notifyListeners();
    }
    if (_ancora) fraPoco();
  }

  /// C'è una modifica in attesa di partire.
  bool get inAttesa => _attesa?.isActive ?? false;

  /// L'app va in secondo piano: quello che aspettava parte subito, prima che il telefono la fermi.
  void inUscita() {
    if (inAttesa || _ancora) subito().ignore();
  }

  void cambia(Future<void> Function()? nuovo) {
    lavoro = nuovo;
    esito = '';
    _attesa?.cancel();
    notifyListeners();
  }

  /// [f] avvisa l'archivio senza far ripartire la sincronizzazione.
  void inSilenzio(VoidCallback f) {
    _silenzio = true;
    try {
      f();
    } finally {
      _silenzio = false;
    }
  }
}
