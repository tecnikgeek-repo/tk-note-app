<!-- README generato da Dropbox/CLAUDE/dev/agpl-rollout/readme/genera_readme_app.py: modificare lì -->
<div align="center">

<img src="docs/vetrina.png" alt="tk-note: Note e clienti, tutto in ordine." width="100%">

<br><br>

<a href="https://play.google.com/store/apps/details?id=it.pietrodefilippis.tknote"><img alt="Scarica da Google Play" src="https://img.shields.io/badge/Google%20Play-scarica%20gratis-01875f?style=for-the-badge&logo=googleplay&logoColor=white"></a> &nbsp; <a href="https://apps.apple.com/it/app/id6842535582"><img alt="Scarica da App Store" src="https://img.shields.io/badge/App%20Store-scarica%20gratis-0d96f6?style=for-the-badge&logo=appstore&logoColor=white"></a> &nbsp; <a href="https://pietrodefilippis.it/donazione/"><img alt="Offrimi un caffè" src="https://img.shields.io/badge/%E2%98%95%20%20Offrimi%20un%20caff%C3%A8-facoltativo-f59e0b?style=for-the-badge"></a>

<br><br>

<a href="COPYING"><img alt="Licenza AGPL-3.0" src="https://img.shields.io/badge/licenza-AGPL--3.0-16a34a?style=for-the-badge"></a> <img alt="Android" src="https://img.shields.io/badge/Android-telefono%20%C2%B7%20tablet-3DDC84?style=for-the-badge&logo=android&logoColor=white"> <img alt="iPhone" src="https://img.shields.io/badge/iPhone-iPhone%20%C2%B7%20iPad-111827?style=for-the-badge&logo=apple&logoColor=white"> <img alt="Versione" src="https://img.shields.io/github/v/tag/tecnikgeek-repo/tk-note-app?label=versione&style=for-the-badge&color=ea580c"> <img alt="Zero pubblicità" src="https://img.shields.io/badge/pubblicit%C3%A0-zero-0f172a?style=for-the-badge">

</div>

---

## ✨ Cosa fa

<table>
<tr>
<td width="50%" valign="top">

### 🗒️&nbsp; Note e liste
Nove colori, liste da spuntare, ricerca, archivio e cestino.

</td>
<td width="50%" valign="top">

### 📁&nbsp; Cartelle dei clienti
Recapiti del cliente e tutte le sottocartelle che vuoi.

</td>
</tr>
<tr>
<td width="50%" valign="top">

### 📄&nbsp; PDF e fogli di calcolo
Nella cartella anche documenti e file: si aprono con le app del telefono e le modifiche restano lì.

</td>
<td width="50%" valign="top">

### 📷&nbsp; Scansiona
I fogli di carta diventano un PDF nella cartella del cliente.

</td>
</tr>
<tr>
<td width="50%" valign="top">

### ⏰&nbsp; Promemoria
Con calendario, anche ogni giorno, settimana, mese o anno.

</td>
<td width="50%" valign="top">

### 🔄&nbsp; Su tutti i telefoni
Sincronizzazione facoltativa con il tuo Google Drive, PIN e impronta per le note protette.

</td>
</tr>
</table>

## 📱 Com'è fatta

<div align="center">

<table align="center">
<tr>
<td align="center" valign="top"><img src="docs/schermata-1.png" width="200" alt="Note"><br><sub><b>Note</b></sub></td>
<td align="center" valign="top"><img src="docs/schermata-2.png" width="200" alt="Cartella del cliente"><br><sub><b>Cartella del cliente</b></sub></td>
<td align="center" valign="top"><img src="docs/schermata-3.png" width="200" alt="Sottocartella"><br><sub><b>Sottocartella</b></sub></td>
</tr>
<tr>
<td align="center" valign="top"><img src="docs/schermata-4.png" width="200" alt="Lista"><br><sub><b>Lista</b></sub></td>
<td align="center" valign="top"><img src="docs/schermata-5.png" width="200" alt="Calendario"><br><sub><b>Calendario</b></sub></td>
<td align="center" valign="top"><img src="docs/schermata-6.png" width="200" alt="Griglia"><br><sub><b>Griglia</b></sub></td>
</tr>
</table>

</div>

## 🔒 I tuoi dati

- **Privacy:** note e documenti restano sul telefono. Se colleghi Google Drive vanno nello spazio riservato a tk-note del tuo account: l'app non vede gli altri tuoi file. La fotocamera serve solo per le scansioni. Le statistiche anonime (una volta al giorno: nome, versione, sistema e un codice casuale) partono solo se dici sì nel benvenuto o in Informazioni.
- **In coppia:** con tk-clienti e con tk-note per computer, sugli stessi file.

Nessuna pubblicità, nessun account da creare, nessun abbonamento: tutte le funzioni sono gratis, per tutti.

## 📥 Installazione

- **Android** — da [Google Play](https://play.google.com/store/apps/details?id=it.pietrodefilippis.tknote): si installa e si aggiorna come ogni altra app.
- **iPhone e iPad** — da [App Store](https://apps.apple.com/it/app/id6842535582).
- **Piattaforme:** Android e iPhone. C'è anche per Windows, Mac e Linux: [tk-note per computer](https://pietrodefilippis.it/software/).

<details>
<summary><b>🛠️ Compilare dal codice sorgente</b></summary>

<br>

Serve [Flutter](https://flutter.dev) (versione indicata in `.github/workflows/android.yml`):

```bash
flutter pub get
flutter test
flutter build apk --release
```

Senza la variabile `ANDROID_KEYSTORE` l'APK si firma con la chiave di debug di Flutter.

</details>

## 📜 Licenza

**tk-note** è software libero: © 2026 Pietro De Filippis (TecnikGeek), licenza
**[GNU Affero General Public License v3.0](COPYING)**. Puoi usarlo, studiarlo, modificarlo e condividerlo; è
fornito **così com'è, senza alcuna garanzia**.

> Il nome **tk-note** e il logo non sono coperti dalla licenza (AGPL, sezione 7): una versione modificata deve avere un nome diverso.

---

<div align="center">

**Ti è utile?** Tutte le funzioni sono gratis per tutti. Se vuoi, un caffè aiuta a migliorarla e a crearne altre.

<a href="https://pietrodefilippis.it/donazione/"><img alt="Offrimi un caffè" src="https://img.shields.io/badge/%E2%98%95%20%20Offrimi%20un%20caff%C3%A8-pietrodefilippis.it-f59e0b?style=for-the-badge"></a>

<sub>Creata da <a href="https://pietrodefilippis.it">Pietro De Filippis · TecnikGeek</a> — Webmaster & UX/UI Designer</sub>

</div>
