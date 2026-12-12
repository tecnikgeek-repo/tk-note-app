import 'package:flutter_test/flutter_test.dart';
import 'package:tknote/dati/campi_cliente.dart';
import 'package:tknote/dati/scheda.dart';

void main() {
  test('dati del cliente: lettura, scrittura, completamento e aggiornamento', () {
    final l = leggiCampi('Targa: AB123CD\nModello: Fiat Panda\nKm:\n');
    expect([for (final c in l) '${c.nome}=${c.valore}'], ['Targa=AB123CD', 'Modello=Fiat Panda', 'Km=']);
    expect(scriviCampi(l), 'Targa: AB123CD\nModello: Fiat Panda\nKm: ');
    // quello arrivato riempie solo i vuoti e aggiunge i nomi che mancano
    expect(completaCampi('Targa: AB123CD\nKm: ', 'targa: ZZ999ZZ\nKm: 90000\nColore: Rosso'),
        'Targa: AB123CD\nKm: 90000\nColore: Rosso');
    // l'accettazione sostituisce i valori (i km cambiano), i vuoti non cancellano
    expect(aggiornaCampi('Targa: AB123CD\nKm: 90000', [Campo('Km', '125000'), Campo('Targa', '')]),
        'Targa: AB123CD\nKm: 125000');
    // due punti nel nome e a capo nel valore non rompono il formato
    expect(scriviCampi([Campo('Ora: arrivo', 'alle\n9')]), 'Ora  arrivo: alle 9');
  });
}
