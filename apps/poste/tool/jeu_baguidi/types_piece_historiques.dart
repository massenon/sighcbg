// LES TYPES DE PIÈCES CERTIFIANTES TELS QUE LE LOGICIEL LES LIVRAIT JUSQU'AU 25/11/2026 (outil, jamais l'application).
//
// La Direction a fait VIDER le jeu livré des types (25/11/2026) : le code de l'application ne porte plus aucune liste de types, un poste neuf n'en a aucun. Cette liste reste ICI, dans les
// OUTILS, pour deux usages seulement :
//  * l'export du classeur de sauvegarde (`exporter_jeu_xlsx.dart` → `docs/donnees-livrees/types-pieces-certifiantes.xlsx`), qui se recharge par l'import « types-piece » ;
//  * les pièces FICTIVES du jeu de démonstration (`clinique_soins.dart`), dont la numérotation et le libellé restent ceux d'avant (le registre des pièces du jeu est de l'activité de démonstration).
//
// Elle réunit : les quatorze types de la référence (`test/fixtures/jeu_reference/typesPiece.json`), la fiche d'aptitude de la médecine du travail (TPC15, ajoutée par le générateur), et les
// types que le poste AMORÇAIT au démarrage (TPC16 « Certificat d'aptitude », note de la Direction du 16/11/2026 ; TPC17 à TPC19 repos, initial, guérison, décision du 23/11/2026), avec leur
// trame et leur marque « à valider ».
import 'dart:convert';
import 'dart:io';

/// Les types livrés jusqu'au 25/11/2026, dans l'ordre de leur identifiant. [dossierReference] : le jeu de référence des tests (lancé depuis `apps/poste`).
List<Map<String, Object?>> typesPieceHistoriques({String dossierReference = 'test/fixtures/jeu_reference'}) {
  final reference = [for (final x in jsonDecode(File('$dossierReference/typesPiece.json').readAsStringSync()) as List) (x as Map).cast<String, Object?>()];
  return [
    // L'attestation de grossesse recevait sa trame d'une table du code : elle la porte désormais en donnée.
    for (final t in reference) t['id'] == 'TPC01' ? {...t, 'trame': 'grossesse'} : t,
    {'id': 'TPC15', 'sigle': 'FAP', 'libelle': 'Fiche d’aptitude (médecine du travail)', 'direction': 'DM/DA', 'tarifCode': 'MT-FAP', 'statut': 'actif'},
    {
      'id': 'TPC16', 'sigle': 'CAP', 'libelle': 'Certificat d’aptitude', 'direction': 'DG/DE', 'tarifCode': 'CERT-APT-2', 'aValider': true, //
      'motifAValider': 'Type de pièce créé pour le second certificat d’aptitude, prestation CERT-APT-2) : sigle « CAP » et direction « DG/DE » proposés, à valider par la Direction.',
      'statut': 'actif',
    },
    for (final (id, sigle, libelle, code, trame) in const [
      ('TPC17', 'CRP', 'Certificat de repos', 'CERT-REP', 'repos'),
      ('TPC18', 'CIN', 'Certificat initial', 'CERT-INI', 'initial'),
      ('TPC19', 'CGU', 'Certificat de guérison', 'CERT-GUE', 'guerison'),
    ])
      {
        'id': id, 'sigle': sigle, 'libelle': libelle, 'direction': 'DG/DE', 'tarifCode': code, 'trame': trame, 'aValider': true, //
        'motifAValider': 'Type de pièce créé (le gabarit de texte existait sans type de pièce) : sigle et direction proposés, prix à valider ; aucun prix n’a été inventé. À valider par la Direction.',
        'statut': 'actif',
      },
  ];
}
