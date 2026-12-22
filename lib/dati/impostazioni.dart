// Impostazioni di tk-note: PIN, impronta, come si vedono le note.
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'coppia_nuvola.dart';

enum Ordine {
  modifica('Ultima modifica'),
  creazione('Data di creazione'),
  titolo('Ordine alfabetico'),
  colore('Ordina per colore'),
  promemoria('Promemoria');

  const Ordine(this.etichetta);
  final String etichetta;
}

class Impostazioni implements MemoriaCoppia {
  Impostazioni._(this._p, this._sicuro);

  final SharedPreferences _p;
  final FlutterSecureStorage _sicuro;
  String _pin = '';

  static Future<Impostazioni> carica({FlutterSecureStorage? sicuro}) async {
    final i = Impostazioni._(await SharedPreferences.getInstance(), sicuro ?? const FlutterSecureStorage());
    i._pin = await i._sicuro.read(key: 'pin') ?? '';
    return i;
  }

  // appunti della coppia con tk-clienti (presenze, messaggi già fatti, ultimo mandato e ricevuto)
  @override
  String coppiaLeggi(String chiave) => _p.getString(chiave) ?? '';
  @override
  Future<void> coppiaScrivi(String chiave, String valore) => _p.setString(chiave, valore);

  bool get haPin => _pin.isNotEmpty;
  bool get biometria => _p.getBool('biometria') ?? false;

  /// PIN chiesto anche per aprire l'app (altrimenti solo per le note protette).
  bool get bloccoApp => haPin && (_p.getBool('blocco_app') ?? false);
  bool get drive => _p.getBool('drive') ?? false;
  Future<void> impostaDrive(bool v) => _p.setBool('drive', v);

  int get ultimaSync => _p.getInt('ultima_sync') ?? 0;
  Future<void> impostaUltimaSync(int v) => _p.setInt('ultima_sync', v);

  /// Account Google collegato e altri telefoni trovati su Drive all'ultima sincronizzazione (per capire se sono collegati).
  String get driveAccount => _p.getString('drive_account') ?? '';

  /// La cartella scelta nel Drive (id e nome); vuota = lo spazio nascosto riservato alle app.
  String get driveCartella => _p.getString('drive_cartella') ?? '';
  String get driveCartellaNome => _p.getString('drive_cartella_nome') ?? '';
  Future<void> impostaDriveCartella(String id, String nome) async {
    await _p.setString('drive_cartella', id);
    await _p.setString('drive_cartella_nome', nome);
  }
  Future<void> impostaDriveAccount(String v) => _p.setString('drive_account', v);
  int get altriTelefoni => _p.getInt('altri_telefoni') ?? -1;
  int get ultimoAltri => _p.getInt('ultimo_altri') ?? 0;
  Future<void> impostaAltri(int quanti, int ultimo) async {
    await _p.setInt('altri_telefoni', quanti);
    await _p.setInt('ultimo_altri', ultimo);
  }

  /// Nome casuale di questo telefono, per il suo file su Drive.
  String get dispositivo {
    var d = _p.getString('dispositivo');
    if (d == null) {
      final r = Random.secure();
      d = List.generate(8, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      _p.setString('dispositivo', d);
    }
    return d;
  }

  bool get griglia => _p.getBool('griglia') ?? false;
  Ordine get ordine => Ordine.values[(_p.getInt('ordine') ?? 0).clamp(0, Ordine.values.length - 1)];
  int get coloreNuove => _p.getInt('colore_nuove') ?? 2;

  Future<void> impostaBiometria(bool v) => _p.setBool('biometria', v);
  Future<void> impostaBloccoApp(bool v) => _p.setBool('blocco_app', v);
  Future<void> impostaGriglia(bool v) => _p.setBool('griglia', v);
  Future<void> impostaOrdine(Ordine v) => _p.setInt('ordine', v.index);
  Future<void> impostaColoreNuove(int v) => _p.setInt('colore_nuove', v);

  /// Schede lavori: il settore scelto (id di un modello) e i modelli cambiati o creati dall'utente.
  /// Vuoto = non ancora chiesto (si chiede al primo avvio, si può saltare: Generico).
  String get settore => _p.getString('settore') ?? '';
  Future<void> impostaSettore(String v) => _p.setString('settore', v);
  /// Intestazione dell'attività (nome, indirizzo, P. IVA…) stampata sulle schede: i [campiIntestazione] di
  /// coppia_nuvola, gli stessi di tk-clienti, più `agg` (ultima modifica). Passa da sola fra le due app e fra i
  /// dispositivi con la rubrica della coppia: vince la più recente.
  Map<String, String> get intestazione {
    Map<String, Object?> j = const {};
    try {
      final x = jsonDecode(_p.getString('intestazione') ?? '{}');
      if (x is Map) j = x.cast<String, Object?>();
    } catch (_) {}
    return {for (final k in [...campiIntestazione, 'agg']) k: '${j[k] ?? ''}'.trim()};
  }

  /// Salva l'intestazione; senza `agg` è una modifica fatta qui adesso.
  Future<void> salvaIntestazione(Map<String, String> i) async {
    final agg = (i['agg'] ?? '').isNotEmpty ? i['agg']! : '${DateTime.now().millisecondsSinceEpoch}';
    await _p.setString('intestazione', jsonEncode({for (final k in campiIntestazione) k: (i[k] ?? '').trim(), 'agg': agg}));
  }

  /// L'IVA delle righe nuove delle schede lavori, in percentuale (0 = senza IVA).
  double get ivaRighe => _p.getDouble('iva_righe') ?? 22;
  Future<void> impostaIvaRighe(double v) => _p.setDouble('iva_righe', v);

  String get modelliPersonali => _p.getString('modelli_personali') ?? '[]';
  Future<void> impostaModelliPersonali(String v) => _p.setString('modelli_personali', v);

  // PIN: si salva solo l'impronta, con un pezzo casuale davanti («sale:impronta»), nella memoria protetta
  static String _impronta(String sale, String pin) => sha256.convert(utf8.encode('$sale:$pin')).toString();

  bool verificaPin(String pin) {
    final pezzi = _pin.split(':');
    return pezzi.length == 2 && _impronta(pezzi[0], pin) == pezzi[1];
  }

  Future<void> salvaPin(String pin) async {
    final r = Random.secure();
    final sale = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    final v = '$sale:${_impronta(sale, pin)}';
    await _sicuro.write(key: 'pin', value: v);
    _pin = v;
  }

  Future<void> rimuoviPin() async {
    await _sicuro.delete(key: 'pin');
    _pin = '';
    await _p.setBool('biometria', false);
    await _p.setBool('blocco_app', false);
  }
}
