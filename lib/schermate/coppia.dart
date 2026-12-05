// tk-note e tk-clienti in coppia: cosa succede quando arriva qualcosa da tk-clienti, il pulsante
// «Fai un preventivo» della cartella del cliente e l'invito a installare l'altra app.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../app.dart';
import '../dati/conto.dart';
import '../dati/coppia.dart';
import '../dati/modelli.dart';
import '../tema.dart';
import 'cartella.dart';
import 'comuni.dart';
import 'nota.dart';

/// Arrivato da tk-clienti: PDF del preventivo, conto da incassare o solo il cliente.
Future<void> arrivoDaTkClienti(BuildContext context, Map<String, dynamic> m) async {
  final cliente = ClienteCoppia.daJson(m['cliente'] as String?);
  try {
    final c = await cartellaDelCliente(archivio, cliente);
    if (!context.mounted) return;
    switch (m['cosa']) {
      case 'documento':
        final percorso = m['percorso'] as String?;
        if (percorso == null) {
          avviso(context, 'Il PDF del preventivo non è arrivato: riprova da tk-clienti.');
          return;
        }
        final f = File(percorso);
        final nome = (m['nome'] as String?)?.trim().isNotEmpty == true ? m['nome'] as String : 'Preventivo.pdf';
        // lo stesso preventivo mandato di nuovo: si aggiorna, non si raddoppia
        final uguale = archivio.documentiIn(c.id).where((d) => d.nome.toLowerCase() == nome.toLowerCase()).firstOrNull;
        if (uguale != null) {
          await archivio.sostituisciDocumento(uguale, f.openRead());
        } else {
          await archivio.aggiungiDocumento(c.id, nome, f.openRead());
        }
        try {
          f.deleteSync();
        } catch (_) {}
        if (!context.mounted) return;
        // senza aspettare che la cartella si chiuda: il prossimo arrivo in fila non resta bloccato
        unawaited(vai(context, SchermataCartella(c.id)));
        avviso(context, uguale != null ? 'Preventivo aggiornato in «${c.nome}»' : 'Preventivo messo in «${c.nome}»');
      case 'conto':
        final titolo = (m['titolo'] as String?)?.trim() ?? '';
        final importo = int.tryParse('${m['importo'] ?? ''}') ?? 0;
        // un conto per preventivo: se c'è già si apre quello
        final gia = titolo.isEmpty ? null : archivio.noteIn(c.id).where((n) => n.conto && n.titolo.trim() == titolo).firstOrNull;
        final n = gia ??
            await archivio.salvaNota(Nota(
              conto: true,
              cartella: c.id,
              titolo: titolo,
              colore: impostazioni.coloreNuove,
              testo: Conto(fattura: (m['fattura'] as String?)?.trim() ?? '', importo: importo).testo,
            ));
        if (!context.mounted) return;
        unawaited(vai(context, SchermataCartella(c.id)));
        unawaited(vai(context, SchermataNota(n)));
      default:
        unawaited(vai(context, SchermataCartella(c.id)));
    }
  } catch (e) {
    if (context.mounted) avviso(context, fraseErrore('Non sono riuscito a mettere in tk-note quello che è arrivato.', e));
  }
}

/// «Fai un preventivo» nella cartella del cliente: apre tk-clienti con i suoi dati, o consiglia di installarla.
Future<void> faiPreventivo(BuildContext context, Cartella c) async {
  if (!await Coppia.tkClientiInstallata()) {
    if (context.mounted) await consigliaTkClienti(context);
    return;
  }
  final ok = await Coppia.apriTkClienti({'cosa': 'preventivo', 'cliente': ClienteCoppia.daCartella(c).json});
  if (!ok && context.mounted) avviso(context, 'Non sono riuscito ad aprire tk-clienti. Riprova.');
}

Future<void> consigliaTkClienti(BuildContext context) async {
  final si = await conferma(
      context,
      'Ti serve tk-clienti',
      'tk-clienti è l\'app dei preventivi: listino, clienti e PDF pronti da mandare. Con tutte e due installate '
          'il preventivo finisce da solo nella cartella del cliente e diventa un conto da incassare.',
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
