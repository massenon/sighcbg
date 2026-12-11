import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show registreNumeroProvisoire, colRangsNonUtilises;
import 'package:sigh_poste/core/plages_codes.dart' show PlagesNumeros, PlagesCodes;
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/registres_poste.dart';
import 'package:sigh_poste/donnees/secrets_clinique.dart';
import 'package:sigh_poste/modules/m10/rhe_complements.dart' show rheCleBadges, rheQrBadgeSigne, rheVerifierQrBadge, rheRenouvelerCleBadges, rheBadgesARerediter, rheReediterBadge;

/// LA PIÈCE DE REGISTRE HORS LIGNE (V-SYNC-1012-REG) et LE RENOUVELLEMENT DE LA CLÉ DES BADGES (V-SEC-1012-PURGE), décisions de l'utilisateur du 10/12/2026.
Magasin poste() => Magasin({'avortements': [], 'naissances': [], 'badges': [], 'secretsRh': [], 'audit': [], PlagesCodes.collection: [], colRangsNonUtilises: []}, 'POSTE');

void main() {
  tearDown(() {
    RegistresPoste.enLigne = null;
    SecretsClinique.cleClinique = null;
  });

  test('hors ligne avec une plage de secours : numéro DÉFINITIF ; plage épuisée : « N° provisoire » ; en ligne : la mère numérote', () async {
    final m = poste();
    m.etiquettePoste = 'MAT1';
    final demandes = <String>[];
    PlagesNumeros.de(m).obtenir = (nom, taille, minimum, {annee}) async {
      demandes.add('$nom/$annee/$taille');
      return (5, 5 + taille - 1);
    };
    RegistresPoste.enLigne = () => true;
    // Au retour du réseau, les plages de secours se rechargent, à la taille réglée (graine 10, à valider).
    await RegistresPoste.rechargerSecours(m, DateTime(2026, 3, 1));
    expect(demandes, contains('avortements/2026/10'));
    expect(RegistresPoste.ordre(m, date: DateTime(2026, 3, 1), historique: () => 'H'), startsWith('PROV-'), reason: 'en ligne : provisoire, la mère donne le définitif aussitôt');
    RegistresPoste.enLigne = () => false;
    final premier = RegistresPoste.ordre(m, date: DateTime(2026, 3, 1), historique: () => 'H');
    expect(premier, '0005/26', reason: 'hors ligne : le premier rang de la plage de secours, définitif');
    expect(RegistresPoste.ordre(m, date: DateTime(2026, 3, 1), historique: () => 'H'), '0006/26', reason: 'jamais deux fois le même rang');
    for (var i = 0; i < 8; i++) {
      RegistresPoste.ordre(m, date: DateTime(2026, 3, 1), historique: () => 'H');
    }
    final epuise = RegistresPoste.ordre(m, date: DateTime(2026, 3, 1), historique: () => 'H');
    expect(registreNumeroProvisoire(epuise), isTrue, reason: 'plage épuisée hors ligne : N° provisoire');
    // Le N° d'ordre des naissances, hors ligne, au format de la clinique.
    final o = RegistresPoste.ordreNaissance(m, format: 'N/{n}/{aaaa}', date: DateTime(2026, 3, 1), historique: () => const {});
    expect(o['numeroOrdre'], 'N/5/2026');
    expect(o['rangOrdre'], 5);
  });

  test('les pièces à rééditer et les trous justifiés sont DITS au registre', () {
    final m = poste();
    m.collection('avortements').ajouterSansJournal({'id': 'A1', 'statut': 'actif', 'numeroOrdre': '0012/26', 'numeroOrdreProvisoire': 'PROV-MAT1-X-1'});
    m.collection(colRangsNonUtilises).ajouterSansJournal(
        {'id': 'RNU-avortements-2025-3', 'statut': 'actif', 'collection': 'avortements', 'annee': 2025, 'rang': 3, 'numero': '0003/25', 'motif': 'Rang réservé au poste MAT1, non utilisé'});
    expect(RegistresPoste.piecesARerediter(m).single.definitif, '0012/26');
    final note = RegistresPoste.note(m, 'avortements');
    expect(note, contains('0003/25'));
    expect(note, contains('PROV-MAT1-X-1 → 0012/26'));
  });

  test('« Renouveler la clé des badges » : nouvelle clé chiffrée, badges marqués à rééditer, l’ancien QR ne se vérifie plus, le badge réédité se vérifie', () {
    SecretsClinique.cleClinique = () => List<int>.generate(32, (i) => i);
    final m = poste();
    rheCleBadges(m);
    m.collection('badges').ajouterSansJournal({'id': 'B1', 'statut': 'actif', 'numero': 'BDG-0001', 'matricule': 'MAT-0001', 'etat': 'remis'});
    final badge = m.collection('badges').parId('B1')!;
    final ancienQr = rheQrBadgeSigne(m, badge);
    m.collection('badges').mettreAJour('B1', {'jeton': ancienQr.split('|SIG:').last}, journaliser: false);
    expect(rheVerifierQrBadge(m, ancienQr).verdict, 'valide');
    expect(rheRenouvelerCleBadges(m, motif: '').refus?.code, 'MOTIF_REQUIS');
    final r = rheRenouvelerCleBadges(m, motif: 'Fin des essais');
    expect(r.refus, isNull);
    expect(r.aRerediter.map((b) => b['id']), ['B1']);
    expect(rheBadgesARerediter(m), hasLength(1));
    expect(rheVerifierQrBadge(m, ancienQr).verdict, 'invalide', reason: 'l’ancienne clé ne vérifie plus');
    expect(m.collection('audit').toutes.any((a) => a['action'] == 'Clé des badges renouvelée'), isTrue, reason: 'le geste est tracé');
    expect(rheReediterBadge(m, m.collection('badges').parId('B1')!), isTrue);
    expect(rheBadgesARerediter(m), isEmpty);
    final nouveau = rheQrBadgeSigne(m, m.collection('badges').parId('B1')!);
    expect(rheVerifierQrBadge(m, nouveau).verdict, 'valide', reason: 'le badge réédité se vérifie avec la nouvelle clé');
  });
}
