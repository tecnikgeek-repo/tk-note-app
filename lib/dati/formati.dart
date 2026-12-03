// Date e dimensioni scritte in italiano.
const _mesi = ['gen', 'feb', 'mar', 'apr', 'mag', 'giu', 'lug', 'ago', 'set', 'ott', 'nov', 'dic'];
String _due(int n) => n.toString().padLeft(2, '0');

String ora(DateTime d) => '${_due(d.hour)}:${_due(d.minute)}';

/// «17:23» se è oggi, «3 dic» se è di quest'anno, altrimenti «3 dic 2025».
String dataBreve(int ms, {DateTime? oggi}) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms), o = oggi ?? DateTime.now();
  if (d.year == o.year && d.month == o.month && d.day == o.day) return ora(d);
  final g = '${d.day} ${_mesi[d.month - 1]}';
  return d.year == o.year ? g : '$g ${d.year}';
}

String dataOra(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.day} ${_mesi[d.month - 1]} ${d.year}, ${ora(d)}';
}

String dimensione(int b) {
  if (b < 1024) return '$b byte';
  if (b < 1024 * 1024) return '${(b / 1024).round()} KB';
  return '${(b / 1024 / 1024).toStringAsFixed(1).replaceAll('.', ',')} MB';
}

String quanti(int n, String uno, String tanti) => n == 1 ? '1 $uno' : '$n $tanti';
