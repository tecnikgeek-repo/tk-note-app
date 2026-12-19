// Database di tk-note (sqflite).
import 'package:sqflite/sqflite.dart';

const nomeDatabase = 'tk_note.db';

Future<Database> apriDatabase({String? percorso, DatabaseFactory? fabbrica}) =>
    (fabbrica ?? databaseFactory).openDatabase(
      percorso ?? nomeDatabase,
      options: OpenDatabaseOptions(
        version: 5,
        onUpgrade: (db, da, _) async {
          if (da < 2) await _versione2(db);
          if (da < 3) await _versione3(db);
          if (da < 4) await _versione4(db);
          if (da < 5) await _versione5(db);
        },
        onCreate: (db, _) async {
          await db.execute('''CREATE TABLE cartelle (
            id INTEGER PRIMARY KEY AUTOINCREMENT, padre INTEGER, nome TEXT NOT NULL, colore INTEGER NOT NULL,
            cliente INTEGER NOT NULL, telefono TEXT NOT NULL, email TEXT NOT NULL, indirizzo TEXT NOT NULL,
            creata INTEGER NOT NULL, cestinata INTEGER NOT NULL)''');
          await db.execute('''CREATE TABLE note (
            id INTEGER PRIMARY KEY AUTOINCREMENT, cartella INTEGER, lista INTEGER NOT NULL, titolo TEXT NOT NULL,
            testo TEXT NOT NULL, righe TEXT NOT NULL, colore INTEGER NOT NULL, fatta INTEGER NOT NULL,
            protetta INTEGER NOT NULL, archiviata INTEGER NOT NULL, promemoria INTEGER NOT NULL,
            ripeti INTEGER NOT NULL, creata INTEGER NOT NULL, modificata INTEGER NOT NULL,
            cestinata INTEGER NOT NULL)''');
          await db.execute('''CREATE TABLE documenti (
            id INTEGER PRIMARY KEY AUTOINCREMENT, cartella INTEGER NOT NULL, nome TEXT NOT NULL, file TEXT NOT NULL,
            dimensione INTEGER NOT NULL, creata INTEGER NOT NULL, cestinata INTEGER NOT NULL)''');
          await _versione2(db);
          await _versione3(db);
          await _versione4(db);
          await _versione5(db);
        },
      ),
    );

/// Quello che serve alla sincronizzazione.
Future<void> _versione2(Database db) async {
  for (final t in ['cartelle', 'note', 'documenti']) {
    await db.execute("ALTER TABLE $t ADD COLUMN uid TEXT NOT NULL DEFAULT ''");
    await db.execute('ALTER TABLE $t ADD COLUMN agg INTEGER NOT NULL DEFAULT 0');
  }
  for (final c in ['hash', 'hash_sync']) {
    await db.execute("ALTER TABLE documenti ADD COLUMN $c TEXT NOT NULL DEFAULT ''");
  }
  await db.execute('CREATE TABLE eliminati (uid TEXT PRIMARY KEY, quando INTEGER NOT NULL)');
}

/// Coppia con tk-clienti: l'uid del cliente legato alla cartella.
Future<void> _versione3(Database db) async {
  await db.execute("ALTER TABLE cartelle ADD COLUMN rif_clienti TEXT NOT NULL DEFAULT ''");
}

/// Gli altri dati del cliente nella sua cartella (Vettura, Targa, Km…), per l'accettazione.
Future<void> _versione4(Database db) async {
  await db.execute("ALTER TABLE cartelle ADD COLUMN campi TEXT NOT NULL DEFAULT ''");
}

/// Le schede preferite: i campi di una scheda lavori salvati col nome scelto dall'utente (`dati` = Modello in JSON).
Future<void> _versione5(Database db) async {
  await db.execute('CREATE TABLE preferite (uid TEXT PRIMARY KEY, agg INTEGER NOT NULL, dati TEXT NOT NULL)');
}
