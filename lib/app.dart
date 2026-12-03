// Oggetti condivisi dell'app, creati in main.dart all'avvio.
import 'dati/archivio.dart';
import 'dati/impostazioni.dart';
import 'dati/promemoria.dart';
import 'dati/sincronizzazione.dart';

late Archivio archivio;
late Impostazioni impostazioni;
Promemoria? promemoria;
final regista = Regista(null);
