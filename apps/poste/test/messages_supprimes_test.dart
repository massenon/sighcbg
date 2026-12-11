import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show CfaNs145, rhbNs131Reference, rhbNs132Reference, sansMentionNoteService;
import 'package:sigh_poste/impression/piece.dart';

import 'rg_non_affiche_test.dart' show litteraux;

/// Garde-fou (Direction, 23/11/2026) : des messages affichés (bandeaux, notes, aides de champ) ont été SUPPRIMÉS du logiciel. On supprime le
/// texte affiché, jamais la règle de gestion. Cette liste datée empêche qu'un de ces textes revienne dans un littéral de `lib/` ou du domaine.
/// Le détail (écran d'origine, fichiers modifiés) est dans `docs/modifications/messages-supprimes-23-11.md`.
const _supprimesLe23112026 = <String>[
  // A. liste de la Direction
  'Préfixe des codes et des numéros de pièces',
  'Répartition des secteurs de la clinique et désignation des responsables, signée le',
  'Deux référentiels administrables',
  'Texte tel qu’il s’écrit sur le papier',
  'Le catalogue tarifaire est le référentiel central',
  // B. captures du dossier « suppressions »
  'L’heure d’arrivée est tracée : c’est elle qui mesure l’attente',
  'Deux voies, et une seule à la fois',
  'L’écran reproduit le formulaire de la liasse de démonstration',
  'L’écran reproduit le formulaire déposé (feuillet 8/51)',
  'Le seuil repose sur une distinction et une seule',
  'L’écran reproduit les cinq feuillets de la liasse de démonstration',
  'Le compte de résultat 2025 n’est pas un simple archivage',
  'Rien n’est inventé ni recalculé : le document est cité',
  'L’AIB est un acompte prélevé à la source',
  'Chaque obligation du calendrier est déroulée sur l’exercice',
  'Trois états : ouvert, en clôture',
  'Seules les classes 1 à 5 se reportent : un compte de charge ou de produit',
  'Le badge ne porte aucune couleur en dur',
  'Un badge se RETIRE, il ne se supprime jamais',
  'Deux voies, selon le matériel',
  'La planche pose dix badges par feuille',
  'Le prélèvement total s’applique au salaire brut de l’agent',
  // C. demandes complémentaires du 23/11/2026 (catalogue tarifaire, nouvelle prestation)
  'La prestation est créée sans prix en vigueur',
  'Deux états, visibles : « Enregistrer » dépose une proposition',
  // D. réponses de la Direction du 23/11/2026 (nuit) : trois notes proches des cadres retirés (texte seul, les règles restent)
  'Le formulaire déposé ne se recoupe pas partout',
  'Seules les classes 1 à 5 se reportent. Un compte de charge',
  'Seules les classes 1 à 5 sont reportées : un compte de charge ou de produit ne passe jamais',
  'Grille de la note ',
  // E. demandes du 24/11/2026 (images 132 et 133 : certificats) : les deux bandeaux de l'écran « Certificats & attestations »
  'L’assurance ne couvre pas les certificats, à l’exception de SOS. La mention figure',
  'Chaque pièce reçoit un numéro d’ordre dans l’année et la direction émettrice',
];

/// Demandes de la Direction du 24/11/2026 (images 128 à 131 : bandeaux du boîtier ELTRADE CC300 et de l'imprimante de caisse ; aide du secret de la mère). Texte seul : les règles restent.
const _supprimesLe24112026 = <String>[
  'Boîtier physique : ',
  'est à la fois le MECeF et l’imprimante de caisse',
  'Ce réglage DÉCRIT l’appareil',
  'dans le fichier .env du relais',
];

/// Demandes de la Direction du 24/11/2026 (suite, images 134, 138 et 139) : le bandeau de la facture d'un patient et toute mention visible de « la décision de la Direction du 16/11/2026 »,
/// puis les bandeaux de la session de caisse et des crédits patients. Texte seul : les règles restent (au code et en commentaire).
const _supprimesLe24112026Suite = <String>[
  'le patient paie le total, décision de la Direction',
  'Direction du 16/11/2026',
  'Le caissier ouvre sa session en déclarant le fond de caisse reporté par coupure',
  'Le crédit d’un patient naît d’un avoir qui n’a pas été remboursé en espèces',
];

/// Demandes de la Direction du 24/11/2026 (images 140 à 144) : seuils de variation brutale, bornes du réactif, familles du Grand Stock, prototype hors ligne, aide de l'imprimante de caisse,
/// citation de documents du dépôt dans « Défauts : décisions… ». Texte seul : les règles restent.
const _supprimesLe24112026Suite2 = <String>[
  'Seuils de variation brutale. Aucun seuil n’est proposé',
  'Les bornes dépendent du réactif et de l’automate',
  'Les familles viennent du document',
  'Ce prototype fonctionne intégralement hors ligne',
  'est AUSSI l’imprimante de caisse (ticket 80 mm)',
  'DECISIONS-A-VALIDER',
];

/// Demandes de la Direction du 24/11/2026 (images 159 à 161) : les deux notes de « Rejoindre une clinique » (code d'appairage) et les aides des champs retirés du formulaire
/// « Demander l'accès » (adresse et empreinte de la clinique, désormais posées à l'installation). Texte seul : les règles restent.
const _supprimesLe24112026Acces = <String>[
  'Le code ne sert qu’une fois et vaut le temps que la mère annonce',
  'Le code et la clé ne servent qu’une fois',
  'ce poste n’a jamais besoin de la joindre en réseau local',
  'Aucune configuration n’est à refaire sur ce poste',
  'Empreinte de la clinique (facultatif)',
  'L’adresse de la mère en réseau local, ou celle du relais de la clinique (saisie comme à l’activation de la mère)',
  'la saisir garantit que la demande part à la bonne clinique',
];
/// Corrections du 24/11/2026 (essai piloté, image 167) : les bandeaux explicatifs de « Utilisateurs » (M14) et de la console de la mère (« Appareils et appairage » et les écrans de la
/// console qui héritaient de la même note). Règle générale : aucun bandeau explicatif. Texte seul : les règles restent.
const _supprimesLe24112026Console = <String>[
  'Aucun compte partagé : chaque agent dispose d’un identifiant individuel',
  'Ce module n’existe que sur le poste mère (serveur local)',
];
/// Décisions du 24/11/2026 (routes de la console, bandeaux, deux textes ; images 168 et 169) : les bandeaux explicatifs restants des écrans de la mère (notes « règle » et notes
/// d'explication), et les deux textes de « Rejoindre une clinique ». Texte seul : les règles restent (code et commentaires). Les messages d'ÉTAT (refus nommé, liaison, silence) restent.
const _supprimesLe24112026Mere = <String>[
  // « Rejoindre une clinique » (images 168 et 169)
  'Avec le code d’appairage affiché sur la console de la mère (réseau de la clinique ou relais)',
  'Votre demande est envoyée à la clinique ; un administrateur l’approuve (il peut changer le rôle) ou la refuse',
  'Votre mot de passe est chiffré sur ce poste : il ne voyage jamais en clair',
  // Notes « règle » des écrans de la mère
  'Une saisie faite à domicile remonte par le relais dès que le téléphone retrouve le réseau',
  'La clé de clinique n’est jamais envoyée au relais et n’apparaît jamais à l’écran',
  'Sert au superadmin en ligne : « la mère est-elle vivante, à jour, sauvegardée ? »',
  'Avant de débloquer : vérifier l’appareil en personne',
  'Ce journal est celui du service de la mère (table des évènements)',
  'Le relais est opaque : tout ce que la mère lui dépose est chiffré de bout en bout',
  'Par défaut, la mise en production ARCHIVE l’activité de démonstration',
  'Toute sauvegarde est chiffrée avec la clé de clinique avant d’être écrite',
  'Un poste jamais vu, un téléphone sans nouvelles ou un battement manquant se disent ici',
  'Le relais ne voit qu’un numéro et un texte déjà composés par la mère',
  'Le journal ne garde ni le texte ni le numéro en clair',
  'La clé n’est acceptée que si elle reproduit l’empreinte notée sur le scellé',
  'Ce poste écrit d’abord chez lui : la synchronisation se fait en arrière-plan',
  'Aucune inscription libre : un compte ne naît d’une demande que par l’approbation',
  'Le code de reprise s’émet sur la mère, vaut le temps qu’elle annonce',
  // Notes d'explication de même nature
  'Le relais en ligne ne lit aucun dossier. Avec cet interrupteur ouvert',
  'Débloquer remet l’appareil en circulation après vérification en personne',
  'La mère compose le SMS depuis un modèle de message et le dépose au relais',
];
/// Demandes de la Direction du 25/11/2026 (images 172 à 176, 179 et 181) : les textes d'aide des dialogues « Appairer un poste » et « Appairer un mobile » (et ceux de même
/// nature de la console de la mère), la mention « — NS 131/07/DM/DA/CBG/2026 » des écrans, l'explication longue de l'état vide de l'importation du Grand Stock.
/// Texte seul : les règles restent. Détail : `docs/modifications/ecrans-colonnes-textes-ns-25-11.md`.
const _supprimesLe25112026 = <String>[
  // Dialogues d'appairage (images 172 à 176)
  'Le code d’appairage est ATTRIBUÉ à cet utilisateur',
  'Liste : comptes actifs, avec leur rôle, qui n’ont pas déjà un appairage actif ou un code en attente',
  'Le service est fixé par ce code',
  'La fonction est fixée par ce code',
  'Le profil est fixé par ce code',
  // Même nature (console de la mère)
  'Le téléphone CONSULTE le tableau de bord, le pilotage et les validations',
  'Le téléphone consulte le tableau de bord et les validations, sans rien valider',
  'Le rôle souhaité est proposé ; vous pouvez en accorder un autre',
  // Mention de la note de service (image 179)
  '— NS 131/07/DM/DA/CBG/2026',
  r'— $rhbNs131Reference',
  r'$rhbNs131Reference —',
  r'exclusivement issues du barème $rhbNs131Reference',
  r'Les quatre axes du barème $rhbNs131Reference',
  // Mentions « (NS xxxx) » (image 181)
  'Évaluations mensuelles (NS 131)',
  'Primes diverses (NS 132)',
  'Évaluations (NS 131)',
  'Primes (NS 132)',
  'Secteurs (NS 145)',
  'Critères sanctionnés (NS 131)',
  'Sanctions (NS 131)',
  'Fiche d’évaluation (NS 131)',
  // Importation du Grand Stock (image 178)
  'il est analysé en entier avant toute écriture, puis validé par le Gestionnaire de Stock',
];

/// Demandes de la Direction du 25/11/2026 (suite 2, images 183 et 186) : l'explication de fin du bandeau « type(s) de pièce sans tarif » et le bandeau des effectifs
/// (« Prescripteurs & exécutants de soins »). Texte seul : les règles restent. Détail : `docs/modifications/ecrans-tarifs-editeur-grille-25-11.md`.
const _supprimesLe25112026Suite2 = <String>[
  'Une pièce non tarifée se délivre, elle ne se facture pas',
  'Les effectifs énoncés par la Direction',
  '3 médecins, 3 sages-femmes, 7 infirmiers',
];

/// Demande de l'utilisateur du 11/12/2026 (capture de l'écran « Catalogue de l'imagerie ») : le bandeau d'information sur l'origine des listes pré-insérées. Texte seul : les règles restent.
const _supprimesLe11122026 = <String>[
  'Les listes pré-insérées viennent du brouillon manuscrit',
];

/// Confirmation de la Direction du 25/11/2026 (« Textes DAF et DA restants ») : « DAF » et « DA » sont REMPLACÉS par « Direction » dans les textes qui décrivent une
/// validation ou un arbitrage. Les anciens textes ne reviennent pas ; les libellés qui nomment le RÔLE restent (liste et motifs :
/// `docs/modifications/direction-remplace-daf-da-relais-prerempli-25-11.md`).
const _remplacesParDirection25112026 = <String>[
  'Valider (DA)',
  'alidation DA requise',
  'attente de validation DA',
  'DAF attendue',
  '(DAF ou Direction)',
  'la Direction, la DAF ou l’administrateur',
  'appartient à la Direction, à la DAF',
  'est réservée à la Direction, à la DAF et à l’administrateur système',
  'Direction ou à la DAF',
  'la décision revient à la DAF',
  'Comptable principal et à la DAF',
  'la DA sur le bon',
  'la DAF le tarife',
  'La DAF le tarife',
  'La DAF l’y ouvre',
  'magasinier, DAF, représentant',
  'validée par la DAF ou le comptable',
  'la DAF ou le comptable pour les autres motifs',
  'le DAF ou le comptable',
  '(DAF, comptable)',
  'La validation est un geste de la DAF',
  'la DAF clôt',
  'la Direction ou la DAF',
  'Direction et DAF d’origine',
  'RH, DAF ou Direction',
  'Demander à la DAF de retirer',
  '(Direction, DAF…)',
  'appartient à la DAF ou à l’administrateur',
  'non facturable : la DAF est prévenue',
  'le demander au comptable ou à la DAF',
];

/// Les références des notes de service (Direction, 25/11/2026, images 179 et 181) ne sont lues, dans `lib/`, que par le JOURNAL : tout écran passe par
/// `sansMentionNoteService`, et les PIÈCES IMPRIMÉES (fiche d'évaluation, note de service, notification de sanction, état des primes, répartition des secteurs) n'en
/// portent plus aucune depuis la validation de la Direction du 25/11/2026 (« plus aucune mention à l'écran ni sur papier »). Nombre d'usages bruts permis par fichier.
const _refNotesPermis = <String, int>{
  'cfb_systeme.dart': 2, // journal (ouverture et fermeture de la porte du barème)
  'mes_poste.dart': 2, // identifiants des notes passés à l'espace « Mes… » (jamais affichés)
};
final _refNoteBrute =
    RegExp(r'(?<!sansMentionNoteService\()\b(rhbNs13[12]Reference|cfbNs13[12]\.reference|admNs13[12]\.(?:reference|source)|CfaNs145\.(?:reference|source))\b');

/// Aucune mention « NS 131 », « (NS 132) », « NS n° 132/… » dans un littéral de `lib/`, hors pièces imprimées et journal (liste fermée ci-dessous).
final _mentionNs = RegExp(r'\bNS (n° )?\d{3}\b|\(NS ');
const _mentionNsPermise = <String>{
  'Modification du barème NS 131', // action du journal (donnée, pas un écran)
};

/// Demandes de la Direction du 24/11/2026 (images 145 à 149) : AUCUN texte visible ne cite une décision de la Direction DATÉE (« décision de la Direction du 16/11/2026 »,
/// « Direction de Baguidi du … », « la Direction le … »), et AUCUN texte visible ne nomme le logiciel tiers de l'inventaire d'origine (mot SAGE ; « sage-femme » reste permis).
/// La règle reste dans le code et en commentaire, jamais à l'écran.
final _directionDatee = RegExp(
    r'direction[^\n.;]{0,40}?(\d{1,2}/\d{1,2}/\d{4}|\d{1,2}(er)? (janvier|février|mars|avril|mai|juin|juillet|août|septembre|octobre|novembre|décembre) \d{4})',
    caseSensitive: false);
// ÉCART VOULU (référentiel SYSCOHADA de la Direction, 07/12/2026) : l'export des écritures au gabarit « Sage Saari » est DEMANDÉ (gabarit paramétrable, à valider par le comptable) ;
// il n'est pas l'ancien logiciel de l'inventaire (Sage 100, IMPORT-SAGE), qui reste interdit à l'écran.
final _logicielTiers = RegExp(r'(?<!export-)\bsage\b(?!-femme|[ _-]saari)|\bsage[ _]100|IMPORT-SAGE', caseSensitive: false);

void main() {
  test('aucun littéral de lib/ et du domaine ne cite une décision datée de la Direction ni le logiciel tiers de l’inventaire', () {
    final fautes = <String>[];
    for (final racine in ['lib', '../../packages/domaine/lib', '../mobile/lib']) {
      for (final f in Directory(racine).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
        for (final t in litteraux(f.readAsStringSync())) {
          if (_directionDatee.hasMatch(t) || _logicielTiers.hasMatch(t)) {
            fautes.add('${f.path} : ${t.length > 110 ? t.substring(0, 110) : t}');
          }
        }
      }
    }
    expect(fautes, isEmpty, reason: 'texte visible à retirer (Direction datée, logiciel tiers) :\n${fautes.join('\n')}');
  });

  test('les messages supprimés le 23/11/2026 ne reviennent pas dans les littéraux de lib/ et du domaine', () {
    final fautes = <String>[];
    for (final racine in ['lib', '../../packages/domaine/lib']) {
      for (final f in Directory(racine).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
        for (final t in litteraux(f.readAsStringSync())) {
          for (final x in [..._supprimesLe23112026, ..._supprimesLe24112026, ..._supprimesLe24112026Suite, ..._supprimesLe24112026Suite2, ..._supprimesLe24112026Acces, ..._supprimesLe24112026Console, ..._supprimesLe24112026Mere, ..._supprimesLe25112026, ..._supprimesLe25112026Suite2, ..._supprimesLe11122026, ..._remplacesParDirection25112026]) {
            if (t.contains(x)) fautes.add('${f.path} : $x');
          }
        }
      }
    }
    expect(fautes, isEmpty, reason: 'message supprimé par la Direction (23/11/2026) revenu :\n${fautes.join('\n')}');
  });

  test('25/11/2026 (images 179 et 181) : aucune mention de note de service (« NS 131 », « (NS 132) », « — NS 131/07/… ») à l’écran ; les références ne servent qu’aux pièces imprimées et au journal', () {
    final fautes = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final nom = f.uri.pathSegments.last;
      final src = f.readAsStringSync();
      final n = _refNoteBrute.allMatches(src).length;
      if (n > (_refNotesPermis[nom] ?? 0)) fautes.add('${f.path} : $n usage(s) brut(s) d’une référence de note, ${_refNotesPermis[nom] ?? 0} permis');
      for (final t in litteraux(src)) {
        if (_mentionNs.hasMatch(t) && !_mentionNsPermise.contains(t)) fautes.add('${f.path} : ${t.length > 110 ? t.substring(0, 110) : t}');
      }
    }
    expect(fautes, isEmpty, reason: 'mention de note de service revenue à l’écran :\n${fautes.join('\n')}');
    expect(sansMentionNoteService('Barème d’évaluation — $rhbNs131Reference'), 'Barème d’évaluation');
    expect(sansMentionNoteService('Évaluations mensuelles (NS 131)'), 'Évaluations mensuelles');
    expect(sansMentionNoteService('$rhbNs132Reference — prime d’incinération'), 'prime d’incinération');
    expect(sansMentionNoteService(rhbNs132Reference, siVide: 'Note de service'), 'Note de service');
    expect(sansMentionNoteService('Primes et retenues'), 'Primes et retenues', reason: 'un texte sans mention passe inchangé');
  });

  test('25/11/2026 (validation de la Direction) : AUCUNE mention « NS 1xx » dans les textes rendus d’une pièce imprimée ; une ligne de cartouche qui ne portait que la référence disparaît', () {
    final piece = PieceA4(
      titre: 'Note de service (NS 131)',
      sousTitre: 'N/Réf. : $rhbNs131Reference',
      reference: 'CBG-20261125-0001',
      utilisateur: 'Agent Fictif',
      edite: DateTime(2026, 11, 25),
      cartouche: [('Référence', rhbNs131Reference), ('Objet', 'Évaluation du rendement'), ('Barème', '$rhbNs132Reference — prime d’incinération')],
      filtres: [('Source', CfaNs145.reference)],
      blocs: [BlocTexte('En application du barème $rhbNs131Reference, il est procédé à une retenue.'), const BlocTexte('Texte sans mention.')],
    );
    final textes = piece.textesImprimes;
    final mention = RegExp(r'\bNS (n° )?\d{3}|\(NS ');
    expect(textes.where(mention.hasMatch), isEmpty, reason: textes.join(' | '));
    expect(piece.titre, 'Note de service');
    expect(piece.cartouche.map((x) => x.$1), ['Objet', 'Barème'], reason: 'la ligne « Référence » ne portait que la note : elle disparaît');
    expect(piece.cartouche.last.$2, 'prime d’incinération');
    expect(piece.filtres, isEmpty);
    expect(textes, contains('Texte sans mention.'));
    // La donnée de base reste entière.
    expect(rhbNs131Reference, contains('NS 131'));
  });
}
