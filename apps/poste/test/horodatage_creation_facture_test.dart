import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/donnees/magasin.dart';

/// Décision AD du 23/11/2026 : une facture porte l'HORODATAGE DE SA CRÉATION, écrit une fois et jamais modifié. Le poste ne dit plus « émise après le lot » par prudence : il compare cet instant.
void main() {
  test('une facture insérée reçoit l\'instant de sa création (UTC), lu à l\'horloge du poste', () {
    final m = Magasin()..horloge = () => DateTime.utc(2026, 11, 23, 10, 5, 30);
    final f = m.collection('factures').inserer({'numero': 'F-1', 'patientId': 'P1', 'statut': 'actif'}, prefixe: 'FAC').fiche;
    expect(f['_creeLe'], '2026-11-23T10:05:30.000Z');
    expect(m.collection('factures').parId(f['id'])!['_creeLe'], '2026-11-23T10:05:30.000Z');
  });

  test('l\'horodatage s\'écrit UNE fois : modifier la facture le laisse tel quel, le changer ou le retirer est refusé en le disant', () {
    final m = Magasin()..horloge = () => DateTime.utc(2026, 11, 23, 10);
    final col = m.collection('factures');
    final f = col.inserer({'numero': 'F-1', 'statut': 'actif'}, prefixe: 'FAC').fiche;
    m.horloge = () => DateTime.utc(2026, 11, 24, 8);
    col.mettreAJour(f['id'], {'statut': 'payee'});
    expect(col.parId(f['id'])!['_creeLe'], '2026-11-23T10:00:00.000Z', reason: 'une mise à jour ne réécrit pas l\'instant de création');
    expect(() => col.mettreAJour(f['id'], {'_creeLe': '2026-11-24T08:00:00.000Z'}), throwsA(isA<EcritureRefusee>().having((e) => e.motif, 'motif', contains('HORODATAGE_FIGE'))));
    expect(() => col.mettreAJour(f['id'], {'_creeLe': null}), throwsA(isA<EcritureRefusee>()));
    expect(col.parId(f['id'])!['_creeLe'], '2026-11-23T10:00:00.000Z');
    // Écrire la même valeur n'est pas une modification.
    col.mettreAJour(f['id'], {'_creeLe': '2026-11-23T10:00:00.000Z'});
  });

  test('un instant déjà porté par la fiche à l\'insertion (reprise, import) est conservé ; une facture sans instant d\'avant la décision peut en recevoir un, une seule fois', () {
    final m = Magasin()..horloge = () => DateTime.utc(2026, 11, 23, 10);
    final col = m.collection('factures');
    final f = col.inserer({'numero': 'F-2', '_creeLe': '2026-11-01T08:00:00.000Z'}, prefixe: 'FAC').fiche;
    expect(f['_creeLe'], '2026-11-01T08:00:00.000Z');
    col.ajouterSansJournal({'id': 'ANCIENNE', 'numero': 'F-0', 'statut': 'actif'});
    col.mettreAJour('ANCIENNE', {'_creeLe': '2026-11-02T00:00:00.000Z'});
    expect(col.parId('ANCIENNE')!['_creeLe'], '2026-11-02T00:00:00.000Z');
    expect(() => col.mettreAJour('ANCIENNE', {'_creeLe': '2026-11-03T00:00:00.000Z'}), throwsA(isA<EcritureRefusee>()));
  });

  test('les autres collections ne reçoivent pas cet horodatage', () {
    final m = Magasin()..horloge = () => DateTime.utc(2026, 11, 23, 10);
    final p = m.collection('patients').inserer({'nom': 'X'}, prefixe: 'PAT').fiche;
    expect(p.containsKey('_creeLe'), isFalse);
  });
}
