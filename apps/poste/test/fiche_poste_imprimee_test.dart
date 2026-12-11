import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/impression/pdf.dart';
import 'package:sigh_poste/impression/piece.dart';
import 'package:sigh_poste/modules/m10/fiche_poste_imprimee.dart';

import 'aide_polices.dart';

/// LA DESCRIPTION DE POSTE IMPRIMÉE (Direction, 29/11/2026) : les quatre parties du document (identification, missions et résultats attendus, relations et environnement, compétences), les activités
/// numérotées en continu, la colonne des missions qui couvre ses activités, et un PDF qui se produit. Fiche d'ESSAI : aucun contenu d'une clinique réelle.
final fiche = <String, Object?>{
  'intitule': 'Responsable d’essai',
  'archivage': 'ESS-001',
  'elaboration': '2026-11-01',
  'miseAJour': '',
  'rattachement': 'Service d’essai',
  'niveauN': 'Exécutant',
  'niveauSup': 'Direction',
  'niveauInf': 'Agents',
  'statut': 'Employé',
  'textes': '- Convention collective\n- Contrat de travail',
  'resume': 'Contrôler, superviser, rendre compte.',
  'missions': [
    {'mission': 'Contrôler le personnel', 'activites': 'Contrôler les soins\nVérifier les registres\nSurveiller les retards', 'indicateurs': '100 % des registres sont contrôlés\n95 % des retards sont notifiés'},
    {'mission': 'Participer aux soins', 'activites': 'Faire la visite des patients', 'indicateurs': ''},
  ],
  'relationsInternesEntites': 'Direction\nSecteur soins',
  'relationsInternesMoyens': 'Contacts physiques\nMails',
  'relationsExternesEntites': 'Zone sanitaire\nUsagers',
  'relationsExternesMoyens': 'Courriers',
  'environnementLieux': 'Clinique\nSecteur soins',
  'environnementMoyens': 'Mobilier de bureau\nOrdinateur\nImprimante',
  'diplomes': 'Diplôme d’État',
  'savoirFaire': 'Expérience de deux ans\nMaîtrise des textes',
  'savoirEtre': 'Respect de la hiérarchie\nCourtoisie',
};

void main() {
  setUpAll(chargerPolices);

  test('quatre parties, activités numérotées en continu, colonne des missions', () {
    final blocs = blocsDescriptionDePoste(fiche);
    final formulaires = blocs.whereType<BlocFormulaire>().toList();
    expect(formulaires.length, 4, reason: 'identification, missions, relations, compétences');
    final texte = PieceA4(titre: 'DESCRIPTION DE POSTE', reference: 'R', utilisateur: 'U', edite: DateTime(2026, 11, 29), blocs: blocs).textesImprimes.join('\n');
    for (final attendu in [
      'I-   IDENTIFICATION DU POSTE',
      'ÉLABORATION',
      'MISE À JOUR',
      'INTITULÉ DU POSTE',
      'RESPONSABLE D’ESSAI',
      'NUMÉRO D’ARCHIVAGE',
      'STRUCTURE DE RATTACHEMENT',
      'NIVEAU HIÉRARCHIQUE',
      'STATUT DU TITULAIRE',
      'TEXTES RÉGLEMENTAIRES LIÉS AU POSTE',
      '- Convention collective',
      'Résumé succinct du poste',
      'II-   MISSIONS, ACTIVITÉS ET TÂCHES',
      'ACTIVITÉS ET TÂCHES',
      'RÉSULTATS ATTENDUS ET INDICATEURS DE PERFORMANCES',
      'Mission 1 : ',
      'Activité 3 : ',
      'Mission 2 : ',
      'Activité 4 : ',
      '- 100 % des registres sont contrôlés',
      'III-   RELATIONS FONCTIONNELLES ET ENVIRONNEMENT DE TRAVAIL',
      'AU PLAN INTERNE',
      'AU PLAN EXTERNE',
      'POSTE ET ENTITÉS',
      'MOYENS DE CONTACT',
      '2-   ENVIRONNEMENT ET MOYENS DE TRAVAIL',
      'Mobilier de bureau, Ordinateur, Imprimante',
      'IV-   COMPÉTENCES ET QUALIFICATIONS REQUISES',
      'DIPLÔMES ATTENDUS',
      'COMPÉTENCES TECHNIQUES (SAVOIR-FAIRE)',
      'SAVOIR-ÊTRE',
    ]) {
      expect(texte, contains(attendu));
    }
    final groupes = formulaires[1].lignes.whereType<GroupeForm>().toList();
    expect(groupes.length, 2, reason: 'un groupe par mission');
    expect(groupes.every((g) => g.avant != null), isTrue, reason: 'la colonne des missions couvre les activités');
    expect(groupes[0].gauche.length, 3);
  });

  test('une fiche vide s\'imprime : rien n\'est inventé', () {
    final blocs = blocsDescriptionDePoste({'intitule': 'Poste sans contenu', 'rattachement': 'À compléter par la Direction'});
    final texte = PieceA4(titre: 'T', reference: 'R', utilisateur: 'U', edite: DateTime(2026, 11, 29), blocs: blocs).textesImprimes.join('\n');
    expect(texte, contains('Aucune mission n’est encore décrite pour ce poste.'));
    expect(texte, contains('POSTE SANS CONTENU'));
  });

  testWidgets('le PDF se produit', (t) async {
    final piece = PieceA4(titre: 'DESCRIPTION DE POSTE', reference: 'R', utilisateur: 'U', edite: DateTime(2026, 11, 29, 10), blocs: blocsDescriptionDePoste(fiche));
    final octets = await t.runAsync(() async => pdfA4(piece, await PolicesPdf.charger()));
    expect(octets!.length, greaterThan(8000));
    final sortie = Platform.environment['SIGH_FORM_SORTIE'];
    if (sortie != null) File('$sortie/description-de-poste.pdf').writeAsBytesSync(octets);
  });
}
