// La tua attività: l'intestazione stampata sulle schede (accettazioni comprese). È la stessa di tk-clienti:
// passa da sola fra le due app e fra i dispositivi collegati a Google Drive (vince l'ultima modifica).
import 'package:flutter/material.dart';

import '../app.dart';
import '../tema.dart';

class SchermataAttivita extends StatefulWidget {
  const SchermataAttivita({super.key});

  @override
  State<SchermataAttivita> createState() => _SchermataAttivitaState();
}

class _SchermataAttivitaState extends State<SchermataAttivita> {
  static const _voci = [
    ('ragioneSociale', 'Nome dell\'attività', Icons.storefront_rounded, TextInputType.text),
    ('indirizzo', 'Indirizzo', Icons.place_rounded, TextInputType.streetAddress),
    ('cap', 'CAP', Icons.markunread_mailbox_rounded, TextInputType.number),
    ('citta', 'Città', Icons.location_city_rounded, TextInputType.text),
    ('provincia', 'Provincia', Icons.map_rounded, TextInputType.text),
    ('piva', 'Partita IVA', Icons.badge_rounded, TextInputType.number),
    ('codiceFiscale', 'Codice fiscale', Icons.badge_outlined, TextInputType.text),
    ('telefono', 'Telefono', Icons.call_rounded, TextInputType.phone),
    ('email', 'Email', Icons.mail_rounded, TextInputType.emailAddress),
    ('pec', 'PEC', Icons.mark_email_read_rounded, TextInputType.emailAddress),
    ('sito', 'Sito', Icons.language_rounded, TextInputType.url),
    ('iban', 'IBAN', Icons.account_balance_rounded, TextInputType.text),
    ('noteFooter', 'Nota in fondo alle stampe', Icons.notes_rounded, TextInputType.multiline),
  ];

  late final Map<String, TextEditingController> _testi = {
    for (final v in _voci) v.$1: TextEditingController(text: impostazioni.intestazione[v.$1]),
  };

  @override
  void dispose() {
    for (final t in _testi.values) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _salva() async {
    try {
      await impostazioni.salvaIntestazione({for (final e in _testi.entries) e.key: e.value.text.trim()});
      regista.fraPoco();
      if (!mounted) return;
      avviso(context, 'Intestazione salvata');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) avviso(context, fraseErrore('Non sono riuscito a salvare l\'intestazione.', e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [
          TestataSemplice(titolo: 'La tua attività', indietro: () => Navigator.maybePop(context)),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(14, 16, 14, 24 + MediaQuery.of(context).padding.bottom),
              children: [
                const Text(
                  'Esce in cima alle schede stampate e ai PDF. È la stessa di tk-clienti: si aggiorna da sola '
                  'sugli altri tuoi dispositivi collegati a Google Drive.',
                  style: TextStyle(color: grigio500, fontSize: 13.5, height: 1.35),
                ),
                const SizedBox(height: 12),
                CardTk(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final (k, nome, icona, tipo) in _voci)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TextField(
                          controller: _testi[k],
                          keyboardType: tipo,
                          minLines: tipo == TextInputType.multiline ? 2 : 1,
                          maxLines: tipo == TextInputType.multiline ? 4 : 1,
                          textCapitalization:
                              k == 'ragioneSociale' || k == 'citta' ? TextCapitalization.words : TextCapitalization.none,
                          decoration: InputDecoration(labelText: nome, prefixIcon: Icon(icona)),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 16),
                BottoneTk(testo: 'Salva', icona: Icons.check_rounded, onTap: _salva),
              ],
            ),
          ),
        ]),
      );
}
