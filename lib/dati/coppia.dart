// tk-note e tk-clienti in coppia. Sullo stesso telefono: Android (TkCoppia.kt) e iPhone (TkCoppia in
// AppDelegate.swift). Su un altro dispositivo con lo stesso account Google: messaggi nello spazio comune
// (coppia_nuvola.dart). tk-clienti manda il PDF del preventivo, il conto da incassare e i dati del cliente; da qui
// si chiede a tk-clienti un preventivo per il cliente della cartella. Se l'altra app non c'è si consiglia.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'archivio.dart';
import 'campi_cliente.dart';
import 'conto.dart';
import 'coppia_nuvola.dart';
import 'modelli.dart';

/// Il cliente come lo passano le due app (stessi nomi dei campi in tk-clienti).
/// [uid] = la cartella qui, [rif] = il cliente in tk-clienti, se si conosce già.
class ClienteCoppia {
  ClienteCoppia({
    this.uid = '',
    this.rif = '',
    this.nome = '',
    this.telefono = '',
    this.email = '',
    this.indirizzo = '',
    this.campi = '',
    this.agg = '',
  });

  /// [campi] = gli altri dati del cliente, righe «Nome: valore» (vedi campi_cliente.dart); [agg] = l'ultima
  /// modifica (ms): gli altri dati più recenti sostituiscono i vecchi (i km cambiano).
  String uid, rif, nome, telefono, email, indirizzo, campi, agg;

  factory ClienteCoppia.daJson(String? t) {
    try {
      final m = jsonDecode(t ?? '') as Map<String, dynamic>;
      String s(String k) => '${m[k] ?? ''}'.trim();
      return ClienteCoppia(
        uid: s('uid'),
        rif: s('rif'),
        nome: s('nome'),
        telefono: s('telefono'),
        email: s('email'),
        indirizzo: s('indirizzo'),
        // le vetture viaggiano in «mezzi» (dalla 1.10.16); le versioni di prima mandavano una vettura sola in «campi»
        campi: s('mezzi').isNotEmpty ? s('mezzi') : s('campi'),
        agg: s('agg'),
      );
    } catch (_) {
      return ClienteCoppia();
    }
  }

  factory ClienteCoppia.daCartella(Cartella c) => ClienteCoppia(
    uid: c.uid,
    rif: c.rifClienti,
    nome: c.nome.trim(),
    telefono: c.telefono,
    email: c.email,
    indirizzo: c.indirizzo,
    campi: c.campi,
    agg: '${c.agg}',
  );

  factory ClienteCoppia.daMappa(Map<String, String> m) => ClienteCoppia(
    uid: m['uid'] ?? '',
    rif: m['rif'] ?? '',
    nome: m['nome'] ?? '',
    telefono: m['telefono'] ?? '',
    email: m['email'] ?? '',
    indirizzo: m['indirizzo'] ?? '',
    campi: (m['mezzi'] ?? '').isNotEmpty ? m['mezzi']! : m['campi'] ?? '',
    agg: m['agg'] ?? '',
  );

  Map<String, String> get mappa => {
    'uid': uid,
    'rif': rif,
    'nome': nome,
    'telefono': telefono,
    'email': email,
    'indirizzo': indirizzo,
    // «campi» vuoto: le versioni di prima lo leggevano come una vettura sola e avrebbero mischiato le vetture
    'campi': '',
    'mezzi': campi,
    'agg': agg,
  };

  String get json => jsonEncode(mappa);
}

String _normale(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// Le ultime 9 cifre del telefono: «+39 333 1234567» e «3331234567» sono lo stesso numero.
String _cifre(String s) {
  final d = s.replaceAll(RegExp(r'\D'), '');
  return d.length > 9 ? d.substring(d.length - 9) : d;
}

/// La cartella del cliente: prima il legame (uid), poi lo stesso nome, poi lo stesso telefono, altrimenti una nuova.
/// Il legame col cliente si ricorda. I contatti che mancano si completano con quelli arrivati, quelli scritti qui
/// non si toccano.
Future<Cartella> cartellaDelCliente(Archivio a, ClienteCoppia c) async {
  final trovata = trovaCartellaDelCliente(a, c);
  if (trovata == null) {
    return a.salvaCartella(
      Cartella(
        uid: _uidDa(a, c.uid),
        nome: c.nome.isEmpty ? 'Cliente' : c.nome,
        cliente: true,
        telefono: c.telefono,
        email: c.email,
        indirizzo: c.indirizzo,
        campi: scriviMezzi(leggiMezzi(c.campi)),
        rifClienti: c.uid,
      ),
    );
  }
  return _completaCartella(a, trovata, c);
}

/// Il codice della cartella nuova = quello del cliente di tk-clienti: se due dispositivi ricevono lo stesso cliente
/// insieme, creano la stessa cartella e la sincronizzazione la fonde (prima nascevano due cartelle uguali).
String _uidDa(Archivio a, String uid) =>
    uid.isEmpty || a.tutteCartelle.any((x) => x.uid == uid) || a.eliminati.containsKey(uid) ? '' : uid;

/// I doppioni nati prima della 1.10.7, quando due dispositivi ricevevano lo stesso cliente da tk-clienti insieme:
/// delle cartelle legate allo stesso cliente resta quella col codice del cliente, poi quella con dentro qualcosa,
/// poi il codice più piccolo (la stessa scelta su tutti i dispositivi); le altre si tolgono, solo se vuote.
Future<void> unisciDoppioniCoppia(Archivio a) async {
  bool vuota(Cartella c) =>
      a.tutteNote.every((n) => n.cartella != c.id) &&
      a.documentiIn(c.id).isEmpty &&
      a.tutteCartelle.every((x) => x.padre != c.id);
  final gruppi = <String, List<Cartella>>{};
  for (final c in a.tutteCartelle) {
    if (c.cliente && c.cestinata == 0 && c.rifClienti.isNotEmpty) (gruppi[c.rifClienti] ??= []).add(c);
  }
  for (final e in gruppi.entries) {
    if (e.value.length < 2) continue;
    String chiave(Cartella c) => '${c.uid == e.key ? 0 : 1}${vuota(c) ? 1 : 0}${c.uid}';
    final l = e.value..sort((x, y) => chiave(x).compareTo(chiave(y)));
    for (final c in l.skip(1)) {
      if (vuota(c)) await a.elimina(c);
    }
  }
}

/// La cartella del cliente se c'è già (stesse regole di [cartellaDelCliente]), senza crearla.
Cartella? trovaCartellaDelCliente(Archivio a, ClienteCoppia c) {
  final nome = _normale(c.nome), tel = _cifre(c.telefono);
  final vive = a.tutteCartelle.where((x) => x.cestinata == 0 && !a.cartellaNascosta(x.id)).toList();
  Cartella? trovata;
  if (c.uid.isNotEmpty) trovata = vive.where((x) => x.rifClienti == c.uid).firstOrNull;
  if (trovata == null && c.rif.isNotEmpty) trovata = vive.where((x) => x.uid == c.rif).firstOrNull;
  if (trovata == null && nome.isNotEmpty) {
    trovata =
        vive.where((x) => x.cliente && _normale(x.nome) == nome).firstOrNull ??
        vive.where((x) => _normale(x.nome) == nome).firstOrNull;
  }
  if (trovata == null && tel.length >= 6) {
    trovata = vive.where((x) => x.cliente && _cifre(x.telefono) == tel).firstOrNull;
  }
  return trovata;
}

Future<Cartella> _completaCartella(Archivio a, Cartella trovata, ClienteCoppia c) async {
  var cambiata = false;
  if (c.uid.isNotEmpty && trovata.rifClienti != c.uid) {
    trovata.rifClienti = c.uid;
    cambiata = true;
  }
  if (!trovata.cliente) {
    trovata.cliente = true;
    cambiata = true;
  }
  if (trovata.telefono.isEmpty && c.telefono.isNotEmpty) {
    trovata.telefono = c.telefono;
    cambiata = true;
  }
  if (trovata.email.isEmpty && c.email.isNotEmpty) {
    trovata.email = c.email;
    cambiata = true;
  }
  if (trovata.indirizzo.isEmpty && c.indirizzo.isNotEmpty) {
    trovata.indirizzo = c.indirizzo;
    cambiata = true;
  }
  // le vetture: quelle nuove si aggiungono; per le altre i dati più recenti sostituiscono, i vecchi riempiono i vuoti
  final campi = unisciMezzi(trovata.campi, c.campi, vinceArrivato: (int.tryParse(c.agg) ?? 0) > trovata.agg);
  if (campi != scriviMezzi(leggiMezzi(trovata.campi))) {
    trovata.campi = campi;
    cambiata = true;
  }
  return cambiata ? a.salvaCartella(trovata) : trovata;
}

/// La rubrica di tk-note per il giro nello spazio Google: le cartelle dei clienti (non cestinate né nascoste)
/// vanno in tk-clienti, i clienti di tk-clienti diventano cartelle qui (quelli cancellati qui non tornano).
RubricaCoppia rubricaTkNote(Archivio a, {Map<String, String> Function()? intestazione,
        Future<void> Function(Map<String, String>)? nuovaIntestazione}) =>
    RubricaCoppia(
  intestazione: intestazione,
  nuovaIntestazione: nuovaIntestazione,
  mia: () => [
    for (final c in a.tutteCartelle)
      if (c.cliente && c.cestinata == 0 && c.uid.isNotEmpty && !a.cartellaNascosta(c.id))
        ClienteCoppia.daCartella(c).mappa,
  ],
  arriva: (m, {required nuovo}) async {
    final x = ClienteCoppia.daMappa(m);
    if (nuovo || trovaCartellaDelCliente(a, x) != null) await cartellaDelCliente(a, x);
  },
);

/// Quello che un arrivo da tk-clienti ha fatto: la cartella, il conto (se c'è) e la frase da mostrare.
class EsitoArrivo {
  EsitoArrivo(this.cartella, this.testo, {this.nota});
  final Cartella cartella;
  final Nota? nota;
  final String testo;
}

/// Esegue un arrivo da tk-clienti (stesso telefono o un altro dispositivo): PDF nella cartella del cliente
/// (lo stesso nome si aggiorna, non si raddoppia), un conto per preventivo, o solo la cartella.
/// Lancia una frase se il PDF non è arrivato.
/// Le sottocartelle di una cartella, a ogni livello, col percorso scritto («Pick up › Tagliandi»).
List<(Cartella, String)> sottocartelleDi(Archivio a, int id, [String prima = '']) => [
  for (final x in a.cartelleIn(id)) ...[
    (x, prima.isEmpty ? x.nome : '$prima › ${x.nome}'),
    ...sottocartelleDi(a, x.id, prima.isEmpty ? x.nome : '$prima › ${x.nome}'),
  ],
];

/// Il PDF arrivato nella cartella: se ce n'è già uno con lo stesso nome si aggiorna. True = aggiornato.
Future<bool> _metti(Archivio a, int cartella, File f, String nome) async {
  final uguale = a.documentiIn(cartella).where((d) => d.nome.toLowerCase() == nome.toLowerCase()).firstOrNull;
  if (uguale != null) {
    await a.sostituisciDocumento(uguale, f.openRead());
  } else {
    await a.aggiungiDocumento(cartella, nome, f.openRead());
  }
  try {
    f.deleteSync();
  } catch (_) {}
  return uguale != null;
}

/// [dove] = la cartella scelta (il cliente o una sua sottocartella, es. «Pick up»); altrimenti quella del cliente.
Future<EsitoArrivo> eseguiArrivo(Archivio a, Map<String, dynamic> m, {required int colore, int? dove}) async {
  final cli = await cartellaDelCliente(a, ClienteCoppia.daJson(m['cliente'] as String?));
  final scelta = dove == null ? null : a.cartella(dove);
  final c = scelta != null && (scelta.id == cli.id || sottocartelleDi(a, cli.id).any((x) => x.$1.id == scelta.id))
      ? scelta
      : cli;
  final percorso = m['percorso'] as String?;
  final pdf = percorso == null || !File(percorso).existsSync() ? null : File(percorso);
  final nome = (m['nome'] as String?)?.trim().isNotEmpty == true ? m['nome'] as String : 'Preventivo.pdf';
  switch (m['cosa']) {
    case 'documento':
      if (pdf == null) {
        throw 'Il PDF del preventivo non è arrivato: rimandalo da tk-clienti.';
      }
      final aggiornato = await _metti(a, c.id, pdf, nome);
      return EsitoArrivo(
        c,
        nome.toLowerCase().startsWith('accettazione')
            ? 'Accettazione messa in «${c.nome}»'
            : aggiornato
            ? 'Preventivo aggiornato in «${c.nome}»'
            : 'Preventivo messo in «${c.nome}»',
      );
    case 'conto':
      // il conto arriva col PDF del preventivo: tutti e due nella stessa cartella
      if (pdf != null) await _metti(a, c.id, pdf, nome);
      final titolo = (m['titolo'] as String?)?.trim() ?? '';
      final importo = int.tryParse('${m['importo'] ?? ''}') ?? 0;
      final gia = titolo.isEmpty ? null : a.noteIn(c.id).where((n) => n.conto && n.titolo.trim() == titolo).firstOrNull;
      final n =
          gia ??
          await a.salvaNota(
            Nota(
              conto: true,
              cartella: c.id,
              titolo: titolo,
              colore: colore,
              testo: Conto(fattura: (m['fattura'] as String?)?.trim() ?? '', importo: importo).testo,
            ),
          );
      return EsitoArrivo(
        c,
        gia != null
            ? '${titolo.isEmpty ? 'Conto' : titolo}: c\'era già in «${c.nome}»'
            : 'Conto ${titolo.isEmpty ? '' : '«$titolo» '}${pdf != null ? 'e PDF ' : ''}in «${c.nome}»',
        nota: n,
      );
    default:
      return EsitoArrivo(c, 'Cartella «${c.nome}»');
  }
}

/// Arrivato da tk-clienti su un altro dispositivo, mentre qui si sincronizzava: si esegue subito, il riquadro in
/// Home dice cosa è arrivato e lo apre. Mai in silenzio, anche se qualcosa non va.
Future<void> arrivoDaNuvola(Archivio a, MemoriaCoppia mem, Map<String, String> m, {required int colore}) async {
  final da = (m['dispositivo'] ?? '').isEmpty ? 'tk-clienti' : 'tk-clienti (${m['dispositivo']})';
  String testo;
  Map<String, String> apri = {};
  try {
    final e = await eseguiArrivo(a, m, colore: colore);
    testo = 'Da $da: ${e.testo}';
    apri = {'cartella': e.cartella.uid, 'nota': e.nota?.uid ?? ''};
  } on String catch (e) {
    testo = 'Da $da: $e';
  } catch (e) {
    debugPrint('coppia: $e');
    testo = 'Da $da è arrivato qualcosa che non sono riuscito a mettere in tk-note: rimandalo da tk-clienti.';
  }
  await ricordaCoppia(mem, 'coppia_ricevuto', testo);
  await mem.coppiaScrivi('coppia_arrivo', jsonEncode({...apri, 'testo': testo}));
  arrivoCoppia.value++;
}

/// Cambia quando c'è un riquadro «arrivato» nuovo da mostrare in Home.
final arrivoCoppia = ValueNotifier<int>(0);

class Coppia {
  static const _canale = MethodChannel('tk-note/coppia');
  static const tkClienti = 'it.pietrodefilippis.tkclienti';

  /// Le due app si trovano su Android e su iPhone.
  static bool get possibile =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static Future<bool> tkClientiInstallata() async {
    if (!possibile) return false;
    try {
      return await _canale.invokeMethod<bool>('installata', {'pacchetto': tkClienti}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// «Samsung SM-A536B», «iPhone»: come gli altri dispositivi vedono questo.
  static Future<String> nomeDispositivo() async {
    try {
      final n = (await _canale.invokeMethod<String>('dispositivo'))?.trim() ?? '';
      if (n.isNotEmpty) return n;
    } catch (_) {}
    return defaultTargetPlatform == TargetPlatform.iOS ? 'iPhone' : 'Telefono Android';
  }

  static String get piattaforma => defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  /// [arrivo] = dati mandati da tk-clienti (all'avvio o con l'app già aperta).
  static Future<void> ascolta(void Function(Map<String, dynamic> dati) arrivo) async {
    if (!possibile) return;
    _canale.setMethodCallHandler((c) async {
      if (c.method == 'arrivato' && c.arguments is Map) arrivo(Map<String, dynamic>.from(c.arguments as Map));
    });
    try {
      // tutti quelli arrivati prima che l'app fosse pronta, in ordine (le versioni vecchie ne davano uno solo)
      final x = await _canale.invokeMethod<Object?>('iniziale');
      for (final m in x is List ? x : [x]) {
        if (m is Map) arrivo(Map<String, dynamic>.from(m));
      }
    } catch (_) {}
  }

  static Future<bool> apriTkClienti(Map<String, String> dati) async {
    try {
      return await _canale.invokeMethod<bool>('apri', {'dati': dati}) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> store() async {
    try {
      await _canale.invokeMethod<void>('store', {'pacchetto': tkClienti});
    } catch (_) {}
  }
}
