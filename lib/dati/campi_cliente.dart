// Gli altri dati del cliente, oltre ai contatti: per un'officina Vettura, Targa, Km; per altri settori quello che
// serve. Stanno nella cartella del cliente come righe «Nome: valore» (si leggono anche condivise), viaggiano con la
// sincronizzazione e con la rubrica della coppia (campo `campi`, uguale in tk-clienti).
import 'scheda.dart';

/// «Targa: AB123CD\nKm: 125.000» → [Campo('Targa','AB123CD'), Campo('Km','125.000')].
List<Campo> leggiCampi(String testo) => [
      for (final r in testo.split('\n'))
        if (r.trim().isNotEmpty)
          r.contains(':')
              ? Campo(r.substring(0, r.indexOf(':')).trim(), r.substring(r.indexOf(':') + 1).trim())
              : Campo(r.trim()),
    ];

String _pulito(String s) => s.replaceAll('\n', ' ').trim();

/// I campi in testo; i nomi vuoti si tolgono, i valori vuoti restano (il nome dice cosa chiedere).
String scriviCampi(List<Campo> campi) => [
      for (final c in campi)
        if (_pulito(c.nome).isNotEmpty) '${_pulito(c.nome).replaceAll(':', ' ')}: ${_pulito(c.valore)}',
    ].join('\n');

String _chiave(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// I dati arrivati dall'altra app riempiono solo quello che qui manca o è vuoto: quello scritto qui non si tocca.
String completaCampi(String miei, String arrivati) {
  final l = leggiCampi(miei);
  for (final a in leggiCampi(arrivati)) {
    final c = l.where((x) => _chiave(x.nome) == _chiave(a.nome)).firstOrNull;
    if (c == null) {
      l.add(Campo(a.nome, a.valore));
    } else if (c.valore.trim().isEmpty) {
      c.valore = a.valore;
    }
  }
  return scriviCampi(l);
}

/// I valori nuovi (es. dall'accettazione: i km cambiano) sostituiscono quelli di prima; gli altri restano.
String aggiornaCampi(String miei, List<Campo> nuovi) {
  final l = leggiCampi(miei);
  for (final n in nuovi.where((n) => n.valore.trim().isNotEmpty)) {
    final c = l.where((x) => _chiave(x.nome) == _chiave(n.nome)).firstOrNull;
    if (c == null) {
      l.add(Campo(n.nome, n.valore.trim()));
    } else {
      c.valore = n.valore.trim();
    }
  }
  return scriviCampi(l);
}

// ── Le vetture del cliente (in generale gli oggetti su cui si lavora: vettura, caldaia, telefono…) ──
// Un cliente può averne più d'una: nel campo `campi` della cartella ogni vettura è un gruppo di righe «Nome: valore»,
// separato dagli altri da una riga vuota. Restano nascoste: si scelgono (o si aggiungono) nell'accettazione.
// Una vettura si riconosce dal primo valore scritto (la targa): stessa targa = stessa vettura, anche fra le due app.

/// «Targa: AB123CD\nKm: 1\n\nTarga: CD456EF» → due vetture. Quelle senza nessun valore si tolgono.
List<List<Campo>> leggiMezzi(String testo) => [
      for (final blocco in testo.replaceAll('\r', '').split(RegExp(r'\n\s*\n')))
        if (leggiCampi(blocco).any((c) => c.valore.trim().isNotEmpty)) leggiCampi(blocco),
    ];

String scriviMezzi(List<List<Campo>> mezzi) => [
      for (final m in mezzi)
        if (m.any((c) => c.valore.trim().isNotEmpty)) scriviCampi(m),
    ].join('\n\n');

/// Il segno di riconoscimento della vettura: il primo valore scritto, senza spazi, punti e trattini («AB 123 CD» =
/// «ab123cd»).
String chiaveMezzo(List<Campo> m) =>
    (m.where((c) => c.valore.trim().isNotEmpty).firstOrNull?.valore ?? '').toLowerCase().replaceAll(RegExp(r'[\s.\-]'), '');

/// «AB123CD · Fiat Panda»: i primi due valori scritti.
String nomeMezzo(List<Campo> m) => m.where((c) => c.valore.trim().isNotEmpty).take(2).map((c) => c.valore.trim()).join(' · ');

/// Le vetture arrivate dall'altra app: quelle nuove si aggiungono; per quelle che ci sono già (stessa targa)
/// [vinceArrivato] = i valori arrivati sostituiscono (sono più recenti), altrimenti riempiono solo i vuoti.
String unisciMezzi(String miei, String arrivati, {required bool vinceArrivato}) {
  final l = leggiMezzi(miei);
  for (final a in leggiMezzi(arrivati)) {
    final i = l.indexWhere((m) => chiaveMezzo(m) == chiaveMezzo(a));
    if (i < 0) {
      l.add(a);
    } else {
      l[i] = leggiCampi(vinceArrivato ? aggiornaCampi(scriviCampi(l[i]), a) : completaCampi(scriviCampi(l[i]), scriviCampi(a)));
    }
  }
  return scriviMezzi(l);
}

/// L'accettazione salva la vettura: [indice] = quella scelta (i valori nuovi sostituiscono: i km cambiano), null =
/// nuova (se la targa c'è già, si aggiorna quella).
String salvaMezzo(String testo, int? indice, List<Campo> nuovo) {
  final l = leggiMezzi(testo);
  var i = indice != null && indice >= 0 && indice < l.length ? indice : -1;
  if (i < 0 && chiaveMezzo(nuovo).isNotEmpty) i = l.indexWhere((m) => chiaveMezzo(m) == chiaveMezzo(nuovo));
  if (i < 0) {
    l.add([for (final c in nuovo) Campo(c.nome, c.valore.trim())]);
  } else {
    l[i] = leggiCampi(aggiornaCampi(scriviCampi(l[i]), nuovo));
  }
  return scriviMezzi(l);
}

/// I dati che cambiano a ogni visita (i km): scegliendo la vettura non si ripropongono quelli di prima, si riscrivono.
bool datoDellaVisita(String nome) =>
    RegExp(r'^(km|chilometri|chilometraggio|ore|ore motore|contaore)$', caseSensitive: false).hasMatch(nome.trim());
