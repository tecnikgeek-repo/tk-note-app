// Righe e azioni usate in più schermate: note, cartelle, documenti.
import 'dart:io';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../app.dart';
import '../dati/archivio.dart';
import '../dati/conto.dart';
import '../dati/scheda.dart';
import '../dati/formati.dart';
import '../dati/impostazioni.dart';
import '../dati/modelli.dart';
import '../dati/riquadri.dart';
import '../tema.dart';
import 'cartella.dart';
import 'conto.dart';
import 'lettore.dart';
import 'nota.dart';
import 'sicurezza.dart';
import 'stampa.dart';

Future<T?> vai<T>(BuildContext context, Widget schermata) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => schermata));

// ───────────────────────── note ─────────────────────────

List<Nota> ordina(List<Nota> note) {
  final o = impostazioni.ordine;
  int recente(Nota a, Nota b) => b.modificata.compareTo(a.modificata);
  return [...note]..sort((a, b) {
      final r = switch (o) {
        Ordine.modifica => 0,
        Ordine.creazione => b.creata.compareTo(a.creata),
        Ordine.titolo => a.nomeVisibile.toLowerCase().compareTo(b.nomeVisibile.toLowerCase()),
        Ordine.colore => a.colore.compareTo(b.colore),
        Ordine.promemoria => (a.promemoria == 0 ? 1 << 60 : a.promemoria).compareTo(b.promemoria == 0 ? 1 << 60 : b.promemoria),
      };
      return r != 0 ? r : recente(a, b);
    });
}

Future<void> apriNota(BuildContext context, Nota n) async {
  if (n.protetta && !await chiediPin(context, 'Nota protetta')) return;
  if (context.mounted) await vai(context, SchermataNota(n));
}

Future<void> nuovaNota(BuildContext context,
        {required bool lista, bool conto = false, Modello? scheda, int? cartella, int promemoria = 0}) =>
    vai(
    context,
    SchermataNota(Nota(
      lista: lista,
      conto: conto,
      scheda: scheda != null,
      testo: scheda == null ? '' : Scheda.daModello(scheda).testo,
      cartella: cartella,
      colore: impostazioni.coloreNuove,
      promemoria: promemoria,
      righe: lista ? [RigaLista('')] : null,
    )));

Future<void> condividiNota(Nota n) => n.scheda
    ? SharePlus.instance.share(ShareParams(text: Scheda.daTesto(n.testo).riepilogo(archivio.cartella(n.cartella)?.nome ?? '')))
    : n.conto
    ? condividiConto(Conto.daTesto(n.testo), n.titolo)
    : SharePlus.instance.share(ShareParams(text: [n.titolo, n.comeTesto].where((t) => t.trim().isNotEmpty).join('\n\n')));

/// Protegge una nota col PIN o le toglie la protezione. Vero se è cambiata.
Future<bool> cambiaProtezione(BuildContext context, Nota n) async {
  if (!n.protetta && !impostazioni.haPin) {
    if (!await impostaPin(context)) return false;
  } else if (!await chiediPin(context, n.protetta ? 'Togli la protezione' : 'Proteggi la nota')) {
    return false;
  }
  n.protetta = !n.protetta;
  return true;
}

Future<void> mettiRiquadro(BuildContext context, Nota n) async {
  await Riquadri.aggiorna(archivio.note);
  final ok = await Riquadri.metti(n.id);
  if (!ok && context.mounted) {
    avviso(
        context,
        defaultTargetPlatform == TargetPlatform.iOS
            ? 'Tieni premuto sulla schermata Home, tocca «Modifica», «Aggiungi widget» e scegli tk-note.'
            : 'Tieni premuto sulla schermata Home, tocca «Widget» e scegli tk-note.');
  }
}

/// Manda nel cestino e lascia annullare.
Future<void> cestinaConAnnulla(BuildContext context, Object o, String testo) async {
  final m = ScaffoldMessenger.of(context);
  await archivio.cestina(o);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(testo),
    persist: false,
    action: SnackBarAction(label: 'Annulla', textColor: const Color(0xFFFDBA74), onPressed: () => archivio.ripristina(o)),
  ));
}

Future<void> azioniNota(BuildContext context, Nota n) async {
  final s = await scegli<String>(context, n.nomeVisibile, [
    ('fatta', n.fatta ? Icons.remove_done_rounded : Icons.check_rounded, n.fatta ? 'Segna da fare' : 'Segna come fatta'),
    ('sposta', Icons.drive_file_move_rounded, 'Sposta in una cartella'),
    ('protetta', n.protetta ? Icons.lock_open_rounded : Icons.lock_rounded,
        n.protetta ? 'Togli la protezione' : 'Proteggi con il PIN'),
    ('condividi', Icons.share_rounded, 'Condividi'),
    if (Riquadri.possibili && !n.archiviata) ('riquadro', Icons.add_to_home_screen_rounded, 'Metti sulla schermata Home'),
    ('archivia', n.archiviata ? Icons.unarchive_rounded : Icons.archive_rounded,
        n.archiviata ? 'Togli dall\'archivio' : 'Archivia'),
    ('elimina', Icons.delete_rounded, 'Elimina'),
  ]);
  if (s == null || !context.mounted) return;
  switch (s) {
    case 'fatta':
      n.fatta = !n.fatta;
      await archivio.salvaNota(n, toccata: false);
    case 'sposta':
      final c = await scegliCartella(context, attuale: n.cartella);
      if (c == null) return;
      n.cartella = c.id;
      await archivio.salvaNota(n, toccata: false);
    case 'protetta':
      if (await cambiaProtezione(context, n)) await archivio.salvaNota(n, toccata: false);
    case 'condividi':
      if (n.protetta && !await chiediPin(context, 'Nota protetta')) return;
      await condividiNota(n);
    case 'riquadro':
      await mettiRiquadro(context, n);
    case 'archivia':
      n.archiviata = !n.archiviata;
      await archivio.salvaNota(n, toccata: false);
    case 'elimina':
      if (n.protetta && !await chiediPin(context, 'Nota protetta')) return;
      if (context.mounted) await cestinaConAnnulla(context, n, 'Nota spostata nel cestino');
  }
}

/// Riga di una nota: striscia colorata, titolo, data.
class RigaNota extends StatelessWidget {
  const RigaNota(this.n, {super.key, this.mostraCartella = true});

  final Nota n;
  final bool mostraCartella;

  @override
  Widget build(BuildContext context) {
    final c = coloreNota(n.colore);
    final dove = mostraCartella ? archivio.nomePercorso(n.cartella) : '';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [BoxShadow(color: Color(0x12000000), blurRadius: 8, offset: Offset(0, 2))],
      ),
      child: Material(
        color: c.fondo,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => apriNota(context, n),
          onLongPress: () => azioniNota(context, n),
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: c.striscia, width: 5))),
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
            child: Row(children: [
              if (n.lista || n.conto || n.scheda) ...[
                Icon(n.scheda ? Icons.handyman_rounded : (n.conto ? Icons.receipt_long_rounded : Icons.checklist_rounded),
                    size: 20, color: c.striscia),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(n.nomeVisibile,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: n.fatta ? grigio500 : navy,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              decoration: n.fatta ? TextDecoration.lineThrough : null)),
                      if (n.conto && !n.protetta) RestoConto(n),
                      if (n.scheda && !n.protetta) RiassuntoScheda(n),
                      if (dove.isNotEmpty)
                        Text(dove,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: grigio500, fontSize: 12, fontWeight: FontWeight.w600)),
                    ]),
              ),
              const SizedBox(width: 8),
              if (n.fatta) const Icon(Icons.check_rounded, size: 18, color: grigio500),
              if (n.protetta) const Icon(Icons.lock_rounded, size: 16, color: grigio500),
              if (n.promemoria > 0) const Icon(Icons.alarm_rounded, size: 17, color: grigio500),
              const SizedBox(width: 4),
              Text(dataBreve(n.modificata),
                  style: const TextStyle(color: grigio500, fontSize: 12, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// «Resta da avere 500,00 € · scade il 12/12» oppure «Saldato», sotto il titolo di un conto.
class RestoConto extends StatelessWidget {
  const RestoConto(this.n, {super.key});
  final Nota n;

  @override
  Widget build(BuildContext context) {
    final c = Conto.daTesto(n.testo);
    if (c.importo == 0) return const SizedBox.shrink();
    final prossima = c.aperte.firstOrNull;
    final quando = prossima == null ? '' : ' · ${scadenzaBreve(prossima.giorno)}';
    return Text(c.saldato ? 'Saldato' : 'Resta da avere ${euro(c.resta)}$quando',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: c.saldato ? verde : accentoScuro, fontSize: 13, fontWeight: FontWeight.w800));
  }
}

/// «AB123CD · 05/12/2026 · 250,00 €», sotto il titolo di una scheda lavori.
class RiassuntoScheda extends StatelessWidget {
  const RiassuntoScheda(this.n, {super.key});
  final Nota n;

  @override
  Widget build(BuildContext context) {
    final s = Scheda.daTesto(n.testo);
    final testo = [
      if (n.titolo.trim().isNotEmpty) s.nome,
      s.oggetto,
      giornoScritto(s.data),
      if (s.totale > 0) euro(s.totale),
    ].where((x) => x.trim().isNotEmpty).join(' · ');
    return Text(testo,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: accentoScuro, fontSize: 13, fontWeight: FontWeight.w800));
  }
}

/// Foglietto di una nota (vista a griglia).
class FogliettoNota extends StatelessWidget {
  const FogliettoNota(this.n, {super.key});

  final Nota n;

  @override
  Widget build(BuildContext context) {
    final c = coloreNota(n.colore);
    return Material(
      color: c.fondo,
      borderRadius: BorderRadius.circular(12),
      elevation: 1.5,
      shadowColor: const Color(0x55000000),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => apriNota(context, n),
        onLongPress: () => azioniNota(context, n),
        child: Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: c.striscia, width: 4))),
          padding: const EdgeInsets.fromLTRB(9, 7, 9, 7),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(n.nomeVisibile,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: navy,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        decoration: n.fatta ? TextDecoration.lineThrough : null)),
              ),
              if (n.fatta) const Icon(Icons.check_rounded, size: 15, color: grigio500),
              if (n.promemoria > 0) const Icon(Icons.alarm_rounded, size: 14, color: grigio500),
            ]),
            const SizedBox(height: 4),
            Expanded(
              child: n.protetta
                  ? const Center(child: Icon(Icons.lock_rounded, color: grigio500))
                  : Text(n.lista ? n.righe.map((r) => '${r.fatta ? '✓' : '•'} ${r.testo}').join('\n') : n.testo,
                      maxLines: 6,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: navy3, fontSize: 12, height: 1.25)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Note in righe o in griglia, secondo la scelta dell'utente.
List<Widget> elencoNote(List<Nota> note, {bool mostraCartella = true}) {
  final l = ordina(note);
  if (!impostazioni.griglia) return [for (final n in l) RigaNota(n, mostraCartella: mostraCartella)];
  return [
    GridView.extent(
      maxCrossAxisExtent: 150,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 1,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      children: [for (final n in l) FogliettoNota(n)],
    ),
    const SizedBox(height: 8),
  ];
}

// ───────────────────────── cartelle ─────────────────────────

/// Cartella scelta: [id] null = nessuna (elenco principale).
class Destinazione {
  const Destinazione(this.id);
  final int? id;
}

/// Sceglie una cartella, con le sottocartelle rientrate. [esclusa] = cartella da non proporre (né quelle dentro).
Future<Destinazione?> scegliCartella(BuildContext context, {int? attuale, int? esclusa, bool conNessuna = true}) {
  final vietate = esclusa == null ? <int>{} : archivio.conDiscendenti(esclusa);
  final righe = <(Cartella, int)>[];
  void scendi(int? padre, int livello) {
    for (final c in archivio.cartelleIn(padre)) {
      if (vietate.contains(c.id)) continue;
      righe.add((c, livello));
      if (livello < 30) scendi(c.id, livello + 1);
    }
  }

  scendi(null, 0);
  return showModalBottomSheet<Destinazione>(
    context: context,
    backgroundColor: bianco,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .85),
    builder: (c) => SafeArea(
      child: ListView(shrinkWrap: true, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('Dove la metto?', style: TextStyle(color: navy, fontSize: 17, fontWeight: FontWeight.w800)),
        ),
        if (conNessuna)
          ListTile(
            leading: const Icon(Icons.home_rounded),
            title: const Text('Nessuna cartella', style: TextStyle(fontWeight: FontWeight.w600)),
            trailing: attuale == null ? const Icon(Icons.check_rounded, color: accento) : null,
            onTap: () => Navigator.pop(c, const Destinazione(null)),
          ),
        for (final (cart, livello) in righe)
          ListTile(
            contentPadding: EdgeInsets.only(left: 16.0 + 22 * livello.clamp(0, 6), right: 16),
            leading: Icon(cart.cliente ? Icons.person_rounded : Icons.folder_rounded,
                color: coloreNota(cart.colore).striscia),
            title: Text(cart.nome, style: const TextStyle(fontWeight: FontWeight.w600)),
            trailing: attuale == cart.id ? const Icon(Icons.check_rounded, color: accento) : null,
            onTap: () => Navigator.pop(c, Destinazione(cart.id)),
          ),
      ]),
    ),
  );
}

Future<void> azioniCartella(BuildContext context, Cartella c) async {
  final s = await scegli<String>(context, c.nome, [
    ('modifica', Icons.edit_rounded, 'Modifica'),
    ('sposta', Icons.drive_file_move_rounded, 'Sposta'),
    ('elimina', Icons.delete_rounded, 'Elimina'),
  ]);
  if (s == null || !context.mounted) return;
  switch (s) {
    case 'modifica':
      await vai(context, SchermataModificaCartella(cartella: c));
    case 'sposta':
      final d = await scegliCartella(context, attuale: c.padre, esclusa: c.id);
      if (d != null) await archivio.spostaCartella(c, d.id);
    case 'elimina':
      await eliminaCartella(context, c);
  }
}

/// Vero se è finita nel cestino.
Future<bool> eliminaCartella(BuildContext context, Cartella c) async {
  final (k, n, d) = archivio.conteggio(c.id);
  final dentro = [
    if (k > 0) quanti(k, 'sottocartella', 'sottocartelle'),
    if (n > 0) quanti(n, 'nota', 'note'),
    if (d > 0) quanti(d, 'documento', 'documenti'),
  ].join(', ');
  final si = await conferma(context, 'Eliminare «${c.nome}»?',
      dentro.isEmpty ? 'La cartella va nel cestino.' : 'Va nel cestino con tutto quello che contiene: $dentro.');
  if (si) await archivio.cestina(c);
  return si;
}

class RigaCartella extends StatelessWidget {
  const RigaCartella(this.c, {super.key});

  final Cartella c;

  @override
  Widget build(BuildContext context) {
    final (k, n, d) = archivio.conteggio(c.id);
    final testo = [
      if (k > 0) quanti(k, 'cartella', 'cartelle'),
      if (n > 0) quanti(n, 'nota', 'note'),
      if (d > 0) quanti(d, 'documento', 'documenti'),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: CardTk(
        padding: const EdgeInsets.all(12),
        onTap: () => vai(context, SchermataCartella(c.id)),
        onLongPress: () => azioniCartella(context, c),
        child: Row(children: [
          IconaRiga(c.cliente ? Icons.person_rounded : Icons.folder_rounded, coloreNota(c.colore).striscia),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.nome,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: navy, fontSize: 15.5, fontWeight: FontWeight.w800)),
              Text(testo.isEmpty ? 'Vuota' : testo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: grigio500, fontSize: 12.5, fontWeight: FontWeight.w600)),
            ]),
          ),
          const Icon(Icons.chevron_right_rounded, color: grigio300),
        ]),
      ),
    );
  }
}

// ───────────────────────── documenti ─────────────────────────

/// Sceglie uno o più file dal telefono e li copia nella cartella.
Future<void> aggiungiDocumenti(BuildContext context, int cartella, {List<String>? estensioni}) async {
  try {
    final scelti = await FilePicker.pickFiles(
        type: estensioni == null ? FileType.any : FileType.custom, allowedExtensions: estensioni);
    for (final f in scelti) {
      await archivio.aggiungiDocumento(cartella, f.name, f.readAsByteStream());
    }
    if (scelti.isNotEmpty && context.mounted) {
      avviso(context, scelti.length == 1 ? 'Documento aggiunto' : '${scelti.length} documenti aggiunti');
    }
  } catch (e) {
    if (context.mounted) avviso(context, fraseErrore('Non sono riuscito ad aggiungere il documento.', e));
  }
}

/// Scatta una foto (per esempio l'etichetta di un'attrezzatura) e la mette subito nella cartella; poi se ne può
/// fare un'altra, senza passare dalla galleria del telefono.
Future<void> fotografa(BuildContext context, int cartella) async {
  var fatte = 0;
  try {
    while (context.mounted) {
      final f = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 85, maxWidth: 2560, maxHeight: 2560);
      if (f == null || !context.mounted) break;
      final o = DateTime.now();
      String due(int n) => n.toString().padLeft(2, '0');
      final punto = f.name.lastIndexOf('.');
      final est = punto > 0 ? f.name.substring(punto).toLowerCase() : '.jpg';
      final nome = 'Foto ${due(o.day)}-${due(o.month)}-${o.year} ${due(o.hour)}.${due(o.minute)}.${due(o.second)}$est';
      await archivio.aggiungiDocumento(cartella, nome, f.openRead());
      fatte++;
      try {
        File(f.path).deleteSync();
      } catch (_) {}
      if (!context.mounted) break;
      final altra = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Foto salvata nella cartella'),
          content: Text(fatte == 1 ? 'Vuoi farne un\'altra?' : 'Ne hai salvate $fatte. Vuoi farne un\'altra?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Basta così')),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: accento),
              onPressed: () => Navigator.pop(d, true),
              icon: const Icon(Icons.photo_camera_rounded),
              label: const Text('Un\'altra foto'),
            ),
          ],
        ),
      );
      if (altra != true) break;
    }
  } catch (e) {
    if (context.mounted) {
      avviso(context, fraseErrore('Non sono riuscito a fare la foto. Controlla che tk-note possa usare la fotocamera.', e));
    }
    return;
  }
  if (fatte > 1 && context.mounted) avviso(context, '$fatte foto salvate nella cartella');
}

/// Fotografa un documento, anche di più pagine, e lo mette nella cartella come PDF.
Future<void> scansiona(BuildContext context, int cartella) async {
  var pagine = <String>[];
  try {
    pagine = await CunningDocumentScanner.getPictures(scannerSource: ScannerSource.camera) ?? [];
    if (pagine.isEmpty || !context.mounted) return;
    final o = DateTime.now();
    String due(int n) => n.toString().padLeft(2, '0');
    final nome = await chiediTesto(context, 'Nome del documento',
        iniziale: 'Scansione ${due(o.day)}-${due(o.month)}-${o.year} ${due(o.hour)}.${due(o.minute)}');
    if (nome == null || nome.isEmpty) return;
    final pdf = await pdfDaImmagini([for (final f in pagine) await File(f).readAsBytes()]);
    await archivio.aggiungiDocumento(
        cartella, nome.toLowerCase().endsWith('.pdf') ? nome : '$nome.pdf', Stream.value(pdf));
    if (context.mounted) avviso(context, 'Scansione salvata nella cartella');
  } catch (e) {
    if (context.mounted) {
      avviso(context, fraseErrore('Non sono riuscito a scansionare. Controlla che tk-note possa usare la fotocamera.', e));
    }
  } finally {
    for (final f in pagine) {
      try {
        File(f).deleteSync();
      } catch (_) {}
    }
  }
}

/// Un PDF con una pagina per immagine, grande come un A4 in larghezza.
Future<Uint8List> pdfDaImmagini(List<Uint8List> immagini) {
  final doc = pw.Document();
  for (final b in immagini) {
    final img = pw.MemoryImage(b);
    final l = PdfPageFormat.a4.width;
    doc.addPage(pw.Page(
        pageFormat: PdfPageFormat(l, l * img.height! / img.width!),
        build: (_) => pw.Image(img, fit: pw.BoxFit.fill)));
  }
  return doc.save();
}

/// Si apre dentro l'app.
Future<void> apriDocumento(BuildContext context, Documento d) => vai(context, SchermataDocumento(d));

Future<void> condividiDocumento(BuildContext context, Documento d) async {
  try {
    await SharePlus.instance.share(ShareParams(files: [XFile(archivio.fileDi(d).path)], fileNameOverrides: [d.nome]));
  } catch (e) {
    if (context.mounted) avviso(context, fraseErrore('Non sono riuscito a condividere il documento.', e));
  }
}

Future<void> apriConAltraApp(BuildContext context, Documento d) async {
  try {
    final bool aperto;
    if (defaultTargetPlatform == TargetPlatform.android) {
      // il documento vero, non una copia: se l'altra app salva, la modifica resta qui
      aperto = await const MethodChannel('tk-note/documenti').invokeMethod<bool>(
              'apri', {'percorso': archivio.fileDi(d).path, 'nome': Archivio.nomeFile(d.nome)}) ??
          false;
    } else {
      aperto = (await OpenFilex.open((await archivio.copiaAperta(d)).path)).type == ResultType.done;
    }
    if (!aperto && context.mounted) avviso(context, 'Sul telefono non c\'è un\'app per aprire questo tipo di file.');
  } catch (e) {
    if (context.mounted) avviso(context, fraseErrore('Non sono riuscito ad aprire il documento.', e));
  }
}

Future<void> azioniDocumento(BuildContext context, Documento d) async {
  final s = await scegli<String>(context, d.nome, [
    ('apri', Icons.visibility_rounded, 'Apri'),
    ('altra', Icons.open_in_new_rounded, 'Apri con un\'altra app'),
    ('condividi', Icons.share_rounded, 'Condividi'),
    ('stampa', Icons.print_rounded, 'Stampa'),
    ('salva', Icons.download_rounded, 'Salva una copia sul telefono'),
    ('sostituisci', Icons.published_with_changes_rounded, 'Sostituisci con un altro file'),
    ('rinomina', Icons.edit_rounded, 'Rinomina'),
    ('sposta', Icons.drive_file_move_rounded, 'Sposta'),
    ('elimina', Icons.delete_rounded, 'Elimina'),
  ]);
  if (s == null || !context.mounted) return;
  switch (s) {
    case 'apri':
      await apriDocumento(context, d);
    case 'altra':
      await apriConAltraApp(context, d);
    case 'condividi':
      await condividiDocumento(context, d);
    case 'stampa':
      await stampaDocumento(context, d);
    case 'salva':
      await salvaCopia(context, d);
    case 'sostituisci':
      try {
        final f = await FilePicker.pickFile();
        if (f == null || !context.mounted) return;
        if (f.name.split('.').last.toLowerCase() != d.estensione) {
          avviso(context, 'Scegli un file dello stesso tipo.');
          return;
        }
        if (!await conferma(context, 'Sostituire «${d.nome}»?', 'Al suo posto va «${f.name}». Non si può annullare.', si: 'Sostituisci')) {
          return;
        }
        await archivio.sostituisciDocumento(d, f.readAsByteStream().cast<List<int>>());
        if (context.mounted) avviso(context, 'Documento sostituito');
      } catch (e) {
        if (context.mounted) avviso(context, fraseErrore('Non sono riuscito a sostituire il documento.', e));
      }
    case 'rinomina':
      final nome = await chiediTesto(context, 'Rinomina', iniziale: d.nome);
      if (nome == null || nome.isEmpty) return;
      // se l'utente toglie «.pdf» lo rimetto: senza, il file non si aprirebbe più
      final est = d.estensione;
      d.nome = est.isNotEmpty && !nome.toLowerCase().endsWith('.$est') ? '$nome.$est' : nome;
      await archivio.salvaDocumento(d);
    case 'sposta':
      final c = await scegliCartella(context, attuale: d.cartella, conNessuna: false);
      if (c?.id == null) return;
      d.cartella = c!.id!;
      await archivio.salvaDocumento(d);
    case 'elimina':
      await cestinaConAnnulla(context, d, 'Documento spostato nel cestino');
  }
}

/// Il nome di un file va a capo dopo «_», «-» e «.», non a metà parola («Rossi.p / df»).
String nomeSpezzabile(String nome) => nome.replaceAllMapped(RegExp(r'[_\-.]'), (m) => '${m[0]}\u200B');

class RigaDocumento extends StatelessWidget {
  const RigaDocumento(this.d, {super.key, this.mostraCartella = false});

  final Documento d;
  final bool mostraCartella;

  @override
  Widget build(BuildContext context) {
    final (icona, colore) = aspettoDoc(d.tipo);
    final sotto = mostraCartella ? archivio.nomePercorso(d.cartella) : '${dimensione(d.dimensione)} · ${dataBreve(d.creata)}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: CardTk(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        onTap: () => apriDocumento(context, d),
        onLongPress: () => azioniDocumento(context, d),
        child: Row(children: [
          IconaRiga(icona, colore),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(nomeSpezzabile(d.nome),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: navy, fontSize: 14.5, fontWeight: FontWeight.w700)),
              Text(sotto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: grigio500, fontSize: 12, fontWeight: FontWeight.w600)),
            ]),
          ),
          IconButton(
              tooltip: 'Altro',
              icon: const Icon(Icons.more_horiz_rounded, color: grigio500),
              onPressed: () => azioniDocumento(context, d)),
        ]),
      ),
    );
  }
}
