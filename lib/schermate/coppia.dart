// tk-note e tk-clienti in coppia: cosa succede quando arriva qualcosa da tk-clienti, il pulsante «Fai un preventivo»
// della cartella del cliente, la sezione «In coppia» delle Impostazioni, il riquadro «Arrivato da tk-clienti» in
// Home e l'invito a installare l'altra app.
//
// Strada: tk-clienti su questo telefono → passaggio diretto, si apre subito; su un altro dispositivo con lo stesso
// account Google → messaggio nello spazio Google, lo prende alla sua sincronizzazione; da nessuna parte → «Ti serve».
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../app.dart';
import '../dati/coppia.dart';
import '../dati/coppia_nuvola.dart';
import '../dati/drive.dart';
import '../dati/modelli.dart';
import '../tema.dart';
import 'cartella.dart';
import 'comuni.dart';
import 'nota.dart';

/// Arrivato da tk-clienti sullo stesso telefono: PDF del preventivo, conto da incassare o solo il cliente.
/// Si esegue e si apre subito.
Future<void> arrivoDaTkClienti(BuildContext context, Map<String, dynamic> m) async {
  try {
    // PDF e conto: se il cliente ha delle sottocartelle (es. «Pick up») si sceglie dove metterli
    int? dove;
    if (m['cosa'] == 'documento' || m['cosa'] == 'conto') {
      final c = await cartellaDelCliente(archivio, ClienteCoppia.daJson(m['cliente'] as String?));
      final sotto = sottocartelleDi(archivio, c.id);
      if (sotto.isNotEmpty && context.mounted) {
        dove = await scegli<int>(context, m['cosa'] == 'conto' ? 'Dove metto il conto?' : 'Dove metto il PDF?', [
          (c.id, Icons.person_rounded, 'Cartella di ${c.nome}'),
          for (final (x, percorso) in sotto) (x.id, Icons.folder_rounded, percorso),
        ]);
      }
    }
    final e = await eseguiArrivo(archivio, m, colore: impostazioni.coloreNuove, dove: dove);
    await ricordaCoppia(impostazioni, 'coppia_ricevuto', e.testo);
    if (!context.mounted) return;
    // senza aspettare che la cartella si chiuda: il prossimo arrivo in fila non resta bloccato
    unawaited(vai(context, SchermataCartella(e.cartella.id)));
    if (e.nota != null) {
      unawaited(vai(context, SchermataNota(e.nota!)));
    } else if (m['cosa'] == 'documento') {
      avviso(context, e.testo);
    }
  } on String catch (e) {
    if (context.mounted) avviso(context, e);
  } catch (e) {
    if (context.mounted) avviso(context, fraseErrore('Non sono riuscito a mettere in tk-note quello che è arrivato.', e));
  }
}

/// «Fai un preventivo» nella cartella del cliente: tk-clienti qui → si apre coi suoi dati; su un altro dispositivo
/// → messaggio via Google; altrimenti si consiglia di installarla.
Future<void> faiPreventivo(BuildContext context, Cartella c) async {
  final dati = {'cosa': 'preventivo', 'cliente': ClienteCoppia.daCartella(c).json};
  final cosa = 'Preventivo per ${c.nome}';
  if (await Coppia.tkClientiInstallata()) {
    final ok = await Coppia.apriTkClienti(dati);
    if (ok) {
      await ricordaCoppia(impostazioni, 'coppia_mandato', cosa);
    } else if (context.mounted) {
      avviso(context, 'Non sono riuscito ad aprire tk-clienti. Riprova.');
    }
    return;
  }
  final altrove = impostazioni.drive ? CoppiaNuvola.presenze(impostazioni) : <Presenza>[];
  if (altrove.isEmpty) {
    if (context.mounted) await consigliaTkClienti(context);
    return;
  }
  final dove = altrove.first.nome.isEmpty ? 'un altro dispositivo' : altrove.first.nome;
  if (context.mounted) avviso(context, 'Mando a tk-clienti su $dove…');
  try {
    await (await coppiaNuvola()).manda(dati);
    await ricordaCoppia(impostazioni, 'coppia_mandato', '$cosa → $dove');
    if (context.mounted) avviso(context, 'Mandato a tk-clienti: lo trovi su $dove');
  } catch (e) {
    if (context.mounted) avviso(context, fraseErrore('Non sono riuscito a mandarlo a tk-clienti.', e));
  }
}

Future<void> consigliaTkClienti(BuildContext context) async {
  final si = await conferma(
      context,
      'Ti serve tk-clienti',
      'tk-clienti è l\'app dei preventivi: listino, clienti e PDF pronti da mandare. Con tutte e due installate '
          'il preventivo finisce da solo nella cartella del cliente e diventa un conto da incassare.\n\n'
          'Se ce l\'hai su un altro dispositivo, collega Google Drive con la stessa email in tutte e due le app.',
      si: 'Installala',
      pericolo: false);
  if (si) await Coppia.store();
}

/// Il pulsante nella cartella del cliente.
class PulsantePreventivo extends StatelessWidget {
  const PulsantePreventivo(this.c, {super.key});
  final Cartella c;

  @override
  Widget build(BuildContext context) => !Coppia.possibile || !c.cliente
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: BottoneTk(
              testo: 'Fai un preventivo con tk-clienti',
              icona: Icons.request_quote_rounded,
              chiaro: true,
              onTap: () => faiPreventivo(context, c)),
        );
}

/// Impostazioni: dov'è tk-clienti, l'ultimo messaggio mandato e ricevuto, «Scaricala» se manca
/// (la stessa card di tk-clienti e dei due programmi per computer).
class CardInCoppia extends StatelessWidget {
  const CardInCoppia({super.key});

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
        future: Coppia.tkClientiInstallata(),
        builder: (context, s) {
          final qui = s.data ?? false;
          final ora = DateTime.now().millisecondsSinceEpoch;
          final altrove = impostazioni.drive ? CoppiaNuvola.presenze(impostazioni, ora: ora) : <Presenza>[];
          final accoppiate = qui || altrove.isNotEmpty;
          final mandato = ricordoCoppia(impostazioni, 'coppia_mandato');
          final ricevuto = ricordoCoppia(impostazioni, 'coppia_ricevuto');
          const grigio = TextStyle(color: grigio500, fontSize: 12.5, fontWeight: FontWeight.w600);
          final colore = accoppiate ? verde : grigio500;
          final card = CardTk(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const TitoloCard('In coppia con tk-clienti', icona: Icons.swap_horiz_rounded),
              const Text(
                  'Il PDF del preventivo arriva da tk-clienti nella cartella del cliente e diventa un conto da incassare. '
                  'I clienti creati in una compaiono da soli anche nell\'altra, con Google Drive collegato alla stessa email.',
                  style: grigio),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: colore.withValues(alpha: .10), borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  Icon(accoppiate ? Icons.check_circle_rounded : Icons.link_off_rounded, color: colore, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(accoppiate ? 'Accoppiate' : 'Non ancora accoppiate',
                        style: TextStyle(color: colore, fontSize: 15, fontWeight: FontWeight.w800)),
                  ),
                ]),
              ),
              const SizedBox(height: 8),
              InfoRiga('Account', impostazioni.drive ? impostazioni.driveAccount : 'Google Drive non collegato'),
              InfoRiga('Su questo telefono', qui ? 'installata' : 'non installata'),
              InfoRiga(
                  'Altri dispositivi',
                  !impostazioni.drive
                      ? '—'
                      : altrove.isEmpty
                          ? 'nessuno con questo account'
                          : descriviPresenze(altrove, ora)),
              if (mandato != null) InfoRiga('Ultimo mandato', '${mandato.$1}, ${dataOraCoppia(mandato.$2)}'),
              if (ricevuto != null) InfoRiga('Ultimo ricevuto', '${ricevuto.$1}, ${dataOraCoppia(ricevuto.$2)}'),
              const SizedBox(height: 6),
              const Text(
                  'Come si accoppiano: sullo stesso telefono basta averle tutte e due; su dispositivi diversi collega '
                  'Google Drive con la stessa email in tk-note e in tk-clienti.',
                  style: grigio),
              if (!accoppiate) ...[
                const SizedBox(height: 10),
                BottoneTk(testo: 'Scaricala', icona: Icons.download_rounded, onTap: Coppia.store),
              ],
            ]),
          );
          return Padding(padding: const EdgeInsets.only(bottom: 12), child: card);
        },
      );
}

/// In Home: quello che è arrivato da tk-clienti su un altro dispositivo. Toccandolo si apre, la X lo chiude.
class RiquadroArrivo extends StatelessWidget {
  const RiquadroArrivo({super.key});

  Map<String, Object?> get _arrivo {
    try {
      final j = jsonDecode(impostazioni.coppiaLeggi('coppia_arrivo'));
      return j is Map ? j.cast<String, Object?>() : {};
    } catch (_) {
      return {};
    }
  }

  Future<void> _chiudi() async {
    await impostazioni.coppiaScrivi('coppia_arrivo', '');
    arrivoCoppia.value++;
  }

  Future<void> _apri(BuildContext context, Map<String, Object?> a) async {
    final c = archivio.tutteCartelle.where((c) => c.uid == a['cartella'] && c.cestinata == 0).firstOrNull;
    final n = archivio.tutteNote.where((n) => n.uid == a['nota'] && n.cestinata == 0).firstOrNull;
    await _chiudi();
    if (c == null || !context.mounted) return;
    unawaited(vai(context, SchermataCartella(c.id)));
    if (n != null) unawaited(vai(context, SchermataNota(n)));
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: arrivoCoppia,
        builder: (context, _, _) {
          final a = _arrivo;
          final testo = '${a['testo'] ?? ''}';
          if (testo.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: Material(
              color: accento.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _apri(context, a),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                  child: Row(children: [
                    const Icon(Icons.move_to_inbox_rounded, color: accento),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text(testo,
                            style: const TextStyle(color: navy, fontSize: 13.5, fontWeight: FontWeight.w700))),
                    IconButton(
                        tooltip: 'Chiudi',
                        onPressed: _chiudi,
                        icon: const Icon(Icons.close_rounded, color: grigio500, size: 20)),
                  ]),
                ),
              ),
            ),
          );
        },
      );
}

/// In Home: «Lo sapevi che…» se tk-clienti non c'è da nessuna parte, dopo 3 giorni d'uso (regola in coppia_nuvola.dart).
class RiquadroSapevi extends StatefulWidget {
  const RiquadroSapevi({super.key});

  @override
  State<RiquadroSapevi> createState() => _RiquadroSapeviState();
}

class _RiquadroSapeviState extends State<RiquadroSapevi> {
  bool _mostra = false;

  @override
  void initState() {
    super.initState();
    _controlla();
  }

  Future<void> _controlla() async {
    if (!Coppia.possibile) return;
    final altraCe = await Coppia.tkClientiInstallata() ||
        (impostazioni.drive && CoppiaNuvola.presenze(impostazioni).isNotEmpty);
    final si = await sapeviDaMostrare(impostazioni, altraCe: altraCe);
    if (mounted && si) setState(() => _mostra = true);
  }

  Future<void> _chiudi({bool mai = false}) async {
    await sapeviChiuso(impostazioni, mai: mai);
    if (mounted) setState(() => _mostra = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_mostra) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      child: Material(
        color: accento.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 4, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.lightbulb_rounded, color: accento)),
              const SizedBox(width: 10),
              const Expanded(
                  child: Text(
                      'Lo sapevi che tk-note lavora in coppia con tk-clienti? Dalla cartella di un cliente fai il '
                      'preventivo, e il PDF torna qui da solo.',
                      style: TextStyle(color: navy, fontSize: 13.5, fontWeight: FontWeight.w700))),
              IconButton(
                  tooltip: 'Chiudi',
                  onPressed: _chiudi,
                  icon: const Icon(Icons.close_rounded, color: grigio500, size: 20)),
            ]),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Row(children: [
                Expanded(
                    child: BottoneTk(
                        testo: 'Scaricala',
                        icona: Icons.download_rounded,
                        onTap: () async {
                          await _chiudi();
                          await Coppia.store();
                        })),
                const SizedBox(width: 8),
                Expanded(
                    child: BottoneTk(
                        testo: 'Non mostrarlo più',
                        icona: Icons.visibility_off_rounded,
                        chiaro: true,
                        onTap: () => _chiudi(mai: true))),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
