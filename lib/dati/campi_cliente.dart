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
