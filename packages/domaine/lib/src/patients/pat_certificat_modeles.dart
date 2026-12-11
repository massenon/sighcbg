/// M1 — LES MODÈLES DE TEXTE PROPOSÉS DES PIÈCES CERTIFIANTES (Direction, 10/12/2026 : « préremplir le Texte en vigueur avec le modèle de chacun des treize documents »).
///
/// Treize modèles papier de certificats et d'attestations, relevés mot pour mot (titre, paragraphes, champs à remplir), deviennent la GRAINE du texte en vigueur des types de pièce
/// correspondants. Ce sont des valeurs par DÉFAUT sans source officielle pour la clinique : chaque version semée porte la mention « Modèle proposé, à valider par » suivie du
/// libellé du rôle qui contresigne (mécanisme des mentions adoptées à contresigner), jusqu'à la contresignature. Qui contresigne est un GESTE réservé
/// (`gesteCertificatTextesContresigner`, origine : le Directeur Médical ; l'administrateur garde ce droit ; décision du 10/12/2026), jamais un nom de rôle écrit ici.
///
/// Doctrine :
///  * aucune donnée réelle : ni nom de médecin ou de patient, ni numéro d'ordre, ni signature, ni adresse ou téléphone de clinique. L'identité passe par les variables du moteur
///    (`{{clinique_nom}}`, `{{clinique_ville}}`…), le signataire par `{{medecin_signataire}}`, le patient par `{{patient_nom_complet}}` ;
///  * chaque partie VARIABLE du papier est une variable du jeu fermé (`pat_certificat_variables.dart`) ; chaque partie LIBRE (circonstances, diagnostic, lien de parenté, cases à
///    cocher) reste une zone « …… » à compléter, à la délivrance par le praticien qui rédige, ou à la main sur la pièce imprimée ;
///  * le TITRE, le numéro de référence, « Fait à …, le … » et le bloc « Le Médecin » ne sont pas dans le texte : la pièce imprimée les porte déjà (intitulé du type, numéro du
///    registre, lieu et date, signature avec le nom du signataire sous la ligne) ;
///  * le modèle s'associe à un type EXISTANT de la collection `typesPiece` par son intitulé (comparé sans casse, accents ni ponctuation) : aucune liste de types n'est écrite ici ;
///  * semer n'écrase rien : un type qui a déjà un texte (version en base, archivée comprise) le garde. La version semée est une version comme une autre (date d'effet du jour,
///    figée, `MODELE_FIGE`) : une pièce déjà délivrée ne change jamais.
library;

import 'dart:convert';

import '../configuration/cfa_regles.dart' show cfaTypeCertificat;
import 'pat_certificat_texte.dart';
import 'pat_trames.dart' show patTrameDuType;

/// Le libellé du valideur quand l'appelant ne le lit pas de la matrice (libellé d'ORIGINE du rôle qui détient le geste de contresignature, sans nom de personne).
const String patValideurModeleDefaut = 'Directeur Médical';

/// La mention portée par une version semée : « à valider par » nomme le rôle qui la contresigne ([valideur] : son libellé affiché, lu par l'appelant).
String patMentionModelePropose([String valideur = patValideurModeleDefaut]) => 'Modèle proposé, à valider par le $valideur (texte par défaut sans source officielle pour la clinique)';

/// Le motif de la version semée (historique du texte en vigueur).
String patMotifModelePropose([String valideur = patValideurModeleDefaut]) => 'Modèle proposé (graine du 10/12/2026), adopté par défaut, à contresigner par le $valideur';

/// L'auteur d'une version semée.
const String patAuteurModelePropose = 'Graine du logiciel';

/// Une zone libre à compléter.
const String _z = '……………………';

/// Un paragraphe d'un modèle : texte, mise en forme de la ligne (puce, centré) et des caractères (gras, italique).
class PatParagrapheModele {
  const PatParagrapheModele(this.texte, {this.gras = false, this.italique = false, this.puce = false, this.centre = false});
  final String texte;
  final bool gras, italique, puce, centre;
}

/// Un modèle proposé : son identifiant, le titre du papier, les intitulés de type qui le reçoivent, la trame dont il emploie les mentions (`null` : aucune), ses paragraphes,
/// les variables qu'il emploie et les ANOMALIES relevées sur le papier (signalées, jamais corrigées d'office, sauf faute évidente dite ici).
class PatModeleTexteCertificat {
  const PatModeleTexteCertificat({required this.id, required this.titre, required this.libelles, this.trame, required this.paragraphes, this.anomalies = const []});
  final String id;
  final String titre;
  final List<String> libelles;
  final String? trame;
  final List<PatParagrapheModele> paragraphes;
  final List<String> anomalies;

  /// Le texte en document riche (Delta) : une insertion par paragraphe, puis son saut de ligne (puce ou centrage portés par le saut de ligne, comme l'éditeur les écrit).
  String get corps {
    final ops = <Map<String, Object?>>[];
    for (final p in paragraphes) {
      final attrs = {if (p.gras) 'bold': true, if (p.italique) 'italic': true};
      ops.add({'insert': p.texte, if (attrs.isNotEmpty) 'attributes': attrs});
      final ligne = {if (p.puce) 'list': 'bullet', if (p.centre) 'align': 'center'};
      ops.add({'insert': '\n', if (ligne.isNotEmpty) 'attributes': ligne});
    }
    return jsonEncode(ops);
  }
}

/// LA GRAINE : les treize modèles, dans l'ordre de la liste des documents reçus.
const List<PatModeleTexteCertificat> patGraineModelesTexte = [
  PatModeleTexteCertificat(
    id: 'attestation-grossesse',
    titre: 'Attestation de grossesse',
    libelles: ['Attestation de grossesse'],
    trame: 'grossesse',
    paragraphes: [
      PatParagrapheModele(
          'Je soussigné(e), Docteur {{medecin_signataire}}, Médecin en service à la {{clinique_nom}}, certifie avoir examiné Mme/Mlle {{patient_nom_complet}}, âgé(e) de {{patient_age}} ans, porteuse d’une grossesse de {termeSemaines} semaines d’aménorrhée dont le terme probable d’accouchement est le {datePresumee}.'),
      PatParagrapheModele('La date légale d’arrêt de travail est le $_z.'),
      PatParagrapheModele('En foi de quoi la présente attestation est établie pour servir et valoir ce que de droit.'),
    ],
    anomalies: [
      'Le terme de la grossesse est une zone libre sur le papier ; il reprend ici la mention de la trame du type ({termeSemaines}, en semaines d’aménorrhée, unité ajoutée).',
      'La date légale d’arrêt de travail n’est pas calculée (aucune règle fournie) : zone à compléter.',
      'Le papier porte deux exemplaires identiques sur la même page : un seul texte est repris.',
    ],
  ),
  PatModeleTexteCertificat(
    id: 'non-infirmite',
    titre: 'Certificat médical (de non infirmité)',
    libelles: ['Certificat médical de non-infirmité', 'Certificat médical de non infirmité', 'Certificat médical (de non infirmité)'],
    paragraphes: [
      PatParagrapheModele(
          'Je soussigné(e), Docteur {{medecin_signataire}}, Médecin en service à la {{clinique_nom}}, certifie avoir examiné Mr/Mme/Mlle {{patient_nom_complet}}, candidat(e) {{candidature}} et constaté qu’il (elle) ne souffre d’aucune infirmité ni maladie contagieuse cliniquement décelable.'),
      PatParagrapheModele('En conclusion, je déclare qu’il (elle) est apte/inapte à la candidature sollicitée.'),
    ],
    anomalies: [
      'Le nom de la clinique est mal orthographié sur le papier (une lettre doublée) : il vient ici de la variable {{clinique_nom}}.',
      '« apte/inapte » : mention à rayer, le papier ne dit pas laquelle garder.',
      'Titre sans accents (« INFIRMITE ») sur le papier.',
    ],
  ),
  PatModeleTexteCertificat(
    id: 'accouchement',
    titre: 'Certificat médical d’accouchement',
    libelles: ['Certificat médical d’accouchement', 'Attestation d’accouchement'],
    paragraphes: [
      PatParagrapheModele(
          'Je soussigné(e), Docteur {{medecin_signataire}}, Médecin exerçant à la {{clinique_nom}}, certifie que Mme/Mlle {{patient_nom_complet}}, âgée de {{patient_age}} ans, a accouché d’un enfant de sexe {{sexe_enfant}}, le {{date_evenement}}, au terme de $_z semaines d’aménorrhée soit $_z mois $_z jours.'),
      PatParagrapheModele('En foi de quoi, le présent certificat est délivré à l’intéressée et remis en mains propres pour servir et valoir ce que de droit.'),
    ],
    anomalies: [
      'Fautes corrigées : « Mme/Mle » devient « Mme/Mlle », « agée » devient « âgée ».',
      'Le terme (semaines d’aménorrhée, mois et jours) reste une zone libre : aucune règle de conversion n’est fournie.',
      'Le sigle de référence du papier (CMA) est aussi celui du certificat d’aptitude : collision de sigles, signalée à l’écran des types.',
    ],
  ),
  PatModeleTexteCertificat(
    id: 'aptitude',
    titre: 'Certificat médical d’aptitude',
    libelles: ['Certificat médical d’aptitude'],
    paragraphes: [
      PatParagrapheModele('Je soussigné(e), Docteur {{medecin_signataire}}, certifie avoir examiné M. {{patient_nom_complet}}, candidat(e) {{candidature}}, et constaté qu’il (elle) est sain(e) robuste, bien constitué(e) et paraît indemne de toute affection tuberculeuse, lépreuse ou autre cliniquement décelable.'),
      PatParagrapheModele('TA : $_z   Acuité visuelle OG : $_z   OD : $_z'),
      PatParagrapheModele('En conséquence, il (elle) est apte/inapte à la candidature sollicitée.'),
    ],
    anomalies: [
      '« Certifie avoir examiné M … » : la civilité « M » vaut pour tous ; les autres modèles écrivent « Mr/Mme/Mlle ».',
      'La tension et l’acuité visuelle restent des zones : elles ne sont pas lues des constantes (le papier ne dit pas de quel relevé).',
      'Pas de mention « Médecin en service à la clinique » ni de formule « En foi de quoi » sur ce papier.',
      'Sigle CMA partagé avec le certificat d’accouchement (collision).',
    ],
  ),
  PatModeleTexteCertificat(
    id: 'coups-blessures-volontaires',
    titre: 'Certificat médical de coups et blessures volontaires',
    libelles: ['Certificat médical de coups et blessures volontaires'],
    paragraphes: [
      PatParagrapheModele(
          'Je soussigné(e) {{medecin_signataire}}, en service à la {{clinique_nom}}, exerçant la profession de $_z, certifie avoir reçu le/la nommé(e) {{patient_nom_complet}}, âgé(e) de {{patient_age}} ans, qui m’a déclaré avoir été victime de coups et blessures volontaires.'),
      PatParagrapheModele('Circonstance : $_z'),
      PatParagrapheModele('Mécanisme : $_z'),
      PatParagrapheModele('Bilan lésionnel initial : $_z'),
      PatParagrapheModele(_z, puce: true),
      PatParagrapheModele(_z, puce: true),
      PatParagrapheModele(_z, puce: true),
      PatParagrapheModele('Diagnostic : $_z'),
      PatParagrapheModele('Conduite tenue', gras: true),
      PatParagrapheModele(_z, puce: true),
      PatParagrapheModele(_z, puce: true),
      PatParagrapheModele('Conclusion', gras: true),
      PatParagrapheModele('Lit : $_z jours'),
      PatParagrapheModele('Son état de santé nécessite une incapacité temporaire de travail de ({{duree_arret}}) jours sauf complications ultérieures.'),
      PatParagrapheModele('Le préjudice physique moyen :', puce: true),
      PatParagrapheModele('Le préjudice esthétique léger :', puce: true),
      PatParagrapheModele('L’incapacité partielle permanente : déterminés après consolidation des lésions', puce: true),
      PatParagrapheModele('En foi de quoi le présent certificat médical lui est délivré pour servir et valoir ce que de droit.'),
    ],
    anomalies: [
      'Faute corrigée : « sauf complication ultérieures » devient « sauf complications ultérieures ».',
      '« exerçant la profession de … » : ambigu (la profession du signataire, déjà « médecin ») ; zone laissée à compléter.',
      'Les trois lignes de préjudice portent déjà un qualificatif (« moyen », « léger ») suivi de deux-points sans valeur : ambigu, repris tel quel.',
      '« en service à la clinique » suivi d’un nom de clinique incomplet sur le papier : remplacé par {{clinique_nom}}.',
      'Référence du papier « CMCBV : 0…/0…/CN/20… » au format différent des autres pièces ; « Lit … jours » non expliqué (durée d’alitement ?).',
    ],
  ),
  PatModeleTexteCertificat(
    id: 'deces',
    titre: 'Certificat médical de décès',
    libelles: ['Certificat médical de décès'],
    paragraphes: [
      PatParagrapheModele('Je soussigné(e), Docteur {{medecin_signataire}}, Médecin en service à la {{clinique_nom}}, certifie avoir constaté le décès de : Mr/Mme/Mlle {{patient_nom_complet}}, à l’âge de {{patient_age}} ans.'),
      PatParagrapheModele('Il est décédé le {{date_evenement}} à {{heure_evenement}} heures.'),
      PatParagrapheModele('Lieu du décès : $_z'),
      PatParagrapheModele('Les causes de son décès sont consignées dans son dossier médical.'),
      PatParagrapheModele('En foi de quoi le présent certificat est établi sur demande des parents pour servir et valoir ce que de droit.'),
    ],
    anomalies: [
      '« Il est décédé » n’a pas de forme féminine sur le papier (« Il/elle est décédé(e) » sur le certificat de genre de mort).',
      '« à l’âge de … » sans unité : « ans » ajouté après la variable d’âge.',
      'Le papier porte deux exemplaires sur la même page, le second avec le titre sur la ligne de référence : un seul texte est repris.',
    ],
  ),
  PatModeleTexteCertificat(
    id: 'dispense-activites',
    titre: 'Certificat médical de dispense aux activités physiques et sportives',
    libelles: ['Certificat médical de dispense aux activités physiques et sportives', 'Certificat médical de dispense aux activités physique et sportive'],
    paragraphes: [
      PatParagrapheModele('Je soussigné(e) Docteur {{medecin_signataire}}, Médecin à la {{clinique_nom}}, certifie avoir visité le (la) nommé(e) {{patient_nom_complet}}.'),
      PatParagrapheModele('Son état de santé nécessite une dispense aux activités physiques et sportives pour une durée de {{duree}}.'),
      PatParagrapheModele('En foi de quoi, le présent certificat lui est délivré et remis en main propre pour servir et valoir ce que de droit.'),
    ],
    anomalies: [
      'Accord corrigé : « activités physique et sportive » devient « activités physiques et sportives ».',
    ],
  ),
  PatModeleTexteCertificat(
    id: 'genre-de-mort',
    titre: 'Certificat médical de genre de mort',
    libelles: ['Certificat médical de genre de mort'],
    paragraphes: [
      PatParagrapheModele('Je soussigné(e), Docteur {{medecin_signataire}}, Médecin en service à la {{clinique_nom}}, certifie que : Mr/Mme/Mlle {{patient_nom_complet}}, à l’âge de {{patient_age}} ans, a été hospitalisé(e) dans notre structure sanitaire du {{date_debut}} au {{date_fin}}.'),
      PatParagrapheModele('Il/elle est décédé(e) le {{date_evenement}} à $_z d’une mort $_z'),
      PatParagrapheModele('$_z$_z$_z'),
      PatParagrapheModele('En foi de quoi, le présent certificat a été établi et remis à $_z pour servir et valoir ce que de droit.'),
    ],
    anomalies: [
      'Accord corrigé : « a été hospitalisé » devient « a été hospitalisé(e) ».',
      '« décédé(e) le … à … » : le papier ne dit pas si « à » attend une heure ou un lieu ; zone laissée à compléter.',
      'Le genre de mort (naturelle, violente…) reste une zone libre : aucune liste de choix n’est fournie.',
      'Sigle CMD partagé avec le certificat de décès (collision).',
    ],
  ),
  PatModeleTexteCertificat(
    id: 'non-contre-indication',
    titre: 'Certificat médical de non contre-indication aux activités physiques et sportives',
    libelles: ['Certificat médical de non contre-indication aux activités physiques et sportives', 'Certificat médical de non contre-indication aux activités physique et sportive'],
    paragraphes: [
      PatParagrapheModele('Je soussigné(e) {{medecin_signataire}}, Médecin en service à la {{clinique_nom}}, certifie avoir consulté Mlle/Mme/Mr {{patient_nom_complet}}.'),
      PatParagrapheModele('Son état de santé ne contre-indique pas la pratique des activités physiques et sportives.'),
      PatParagrapheModele('En foi de quoi, le présent certificat lui est délivré et remis en main propre pour servir et valoir ce que de droit.'),
    ],
    anomalies: [
      'Accord corrigé : « activités physique et sportive » devient « activités physiques et sportives ».',
      'L’en-tête du papier porte des numéros de téléphone et un RCCM différents des autres modèles : sans effet ici, l’en-tête vient de l’identité de la clinique.',
    ],
  ),
  PatModeleTexteCertificat(
    id: 'visite-contre-visite',
    titre: 'Certificat médical de visite (et de contre-visite)',
    libelles: ['Certificat médical de visite et de contre-visite', 'Certificat médical de visite'],
    paragraphes: [
      PatParagrapheModele('Certificat médical de visite', gras: true, centre: true),
      PatParagrapheModele('Je soussigné(e), Docteur {{medecin_signataire}}, certifie avoir visité M., Mlle, Mme {{patient_nom_complet}}, candidat(e) {{candidature}}, et constaté qu’il (elle) est sain(e) robuste, bien constitué(e) et paraît indemne de toute affection tuberculeuse, lépreuse ou autre cliniquement décelable.'),
      PatParagrapheModele('En conséquence, il (elle) est apte/inapte à la candidature sollicitée.'),
      PatParagrapheModele('Certificat médical de contre-visite', gras: true, centre: true),
      PatParagrapheModele('Je soussigné(e), Docteur $_z, certifie avoir visité M., Mlle, Mme $_z, candidat(e) $_z, et constaté qu’il (elle) est sain(e) robuste, bien constitué(e) et paraît indemne de toute affection tuberculeuse, lépreuse ou autre cliniquement décelable.'),
      PatParagrapheModele('En conséquence, il (elle) est apte/inapte à la candidature sollicitée.'),
    ],
    anomalies: [
      'Le papier porte la visite et la contre-visite sur une même feuille : la visite est remplie par les variables, la contre-visite reste en zones (elle est faite plus tard, souvent par un autre médecin).',
      'Les deux moitiés ont chacune leur lieu et date et leur « Le Médecin » sur le papier ; la pièce imprimée n’en porte qu’un.',
    ],
  ),
  PatModeleTexteCertificat(
    id: 'hospitalisation-garde-malade',
    titre: 'Certificat médical d’hospitalisation (pour garde malade)',
    libelles: ['Certificat médical d’hospitalisation (garde-malade)', 'Certificat médical d’hospitalisation (pour garde malade)', 'Certificat médical d’hospitalisation'],
    paragraphes: [
      PatParagrapheModele(
          'Je soussigné(e), Docteur {{medecin_signataire}}, Médecin en service à la {{clinique_nom}}, certifie que Mr/Mme/Mlle {{patient_nom_complet}}, profession $_z, a été garde malade de (préciser lien de parenté, nom et prénom du malade) $_z, hospitalisé(e) du {{date_debut}} au {{date_fin}}.'),
      PatParagrapheModele('En foi de quoi le présent certificat est établi pour servir et valoir ce que de droit.'),
    ],
    anomalies: [
      'Ambigu : le « patient » de la pièce est ici le garde-malade (la personne à qui le certificat est délivré) ; le malade hospitalisé est une zone libre.',
      'La profession du garde-malade reste une zone : un garde-malade adressé de l’extérieur n’a pas de profession au dossier.',
      'Le papier n’a pas de ligne « N°/Réf » et nomme la clinique de façon incomplète.',
    ],
  ),
  PatModeleTexteCertificat(
    id: 'prenuptial',
    titre: 'Certificat médical prénuptial',
    libelles: ['Certificat médical prénuptial', 'Certificat prénuptial'],
    paragraphes: [
      PatParagrapheModele('Je soussigné(e) Docteur {{medecin_signataire}}, Médecin, exerçant à la {{clinique_nom}},'),
      PatParagrapheModele('Certifie avoir :', gras: true),
      PatParagrapheModele('consulté en vue du mariage M./Mlle {{patient_nom_complet}}, né(e) le {{patient_date_naissance}}, demeurant à {{patient_adresse}}, C.I.N. N° : $_z délivrée à $_z le $_z ;', puce: true),
      PatParagrapheModele('procédé à un examen clinique complet ;', puce: true),
      PatParagrapheModele(
          'pris connaissance des résultats des examens complémentaires prénuptiaux suivants (cocher la case correspondante) : GS-Rhésus ○  Hépatite B ○  Hépatite C ○  Syphilis ○  VIH ○  Électrophorèse de l’Hb ○',
          puce: true),
      PatParagrapheModele('Déclare en outre avoir :', gras: true),
      PatParagrapheModele('informé l’intéressé(e) des résultats des examens cliniques et complémentaires ;', puce: true),
      PatParagrapheModele('conseillé l’intéressé(e) de communiquer les résultats des examens à son (sa) conjoint(e) ;', puce: true),
      PatParagrapheModele('insisté sur les facteurs de risques des maladies potentiellement contagieuses ;', puce: true),
      PatParagrapheModele('prodigué des conseils sur (cocher la case correspondante) :', puce: true),
      PatParagrapheModele('○ Les méthodes de planification des naissances'),
      PatParagrapheModele('○ La nécessité de la surveillance des grossesses'),
      PatParagrapheModele(
          '○ Si la future conjointe est de Rhésus négatif, la prévention d’immunisation Rhésus D par injection de sérum anti-D, dans les 72 heures qui suivent chaque accouchement d’un enfant rhésus positif ou chaque interruption de grossesse ;'),
      PatParagrapheModele('conseillé l’intéressé(e) de se faire vacciner contre (cocher la case correspondante) : Hépatite B ○  Rubéole ○', puce: true),
      PatParagrapheModele('En conséquence, constate que l’intéressé(e) (cocher la case correspondante) :', gras: true),
      PatParagrapheModele('○ Ne présente aucun risque contagieux ou héréditaire pour son (sa) conjoint(e) et sa descendance.', gras: true),
      PatParagrapheModele('○ Présente un risque contagieux pour son (sa) conjoint(e)', gras: true),
      PatParagrapheModele('○ Présente un risque héréditaire pour sa descendance', gras: true),
      PatParagrapheModele('En foi de quoi, le présent certificat est délivré à l’intéressé(e) et remis en mains propres pour servir et valoir ce que de droit.'),
      PatParagrapheModele('1- Rayer la mention inutile', italique: true),
    ],
    anomalies: [
      'Fautes corrigées : « l’intéressé des résultats » devient « l’intéressé(e) des résultats », « son (sa) conjointe (e) » devient « son (sa) conjoint(e) », « Electrophorèse » prend son accent.',
      'Les cases à cocher (○) restent à cocher à la main : elles ne sont pas lues des résultats validés du laboratoire.',
      'Le renvoi « 1- Rayer la mention inutile » n’est appelé nulle part dans le texte du papier.',
      'La C.I.N. (numéro, lieu et date de délivrance) n’est pas tenue au dossier : zones à compléter.',
    ],
  ),
  PatModeleTexteCertificat(
    id: 'arret-travail-hospitalisation',
    titre: 'Certificat médical d’arrêt de travail et/ou d’hospitalisation',
    libelles: ['Certificat médical d’arrêt de travail et/ou d’hospitalisation', 'Certificat médical d’arrêt de travail et ou d’hospitalisation'],
    paragraphes: [
      PatParagrapheModele(
          'Je soussigné(e), Docteur {{medecin_signataire}}, Médecin en service à la {{clinique_nom}}, certifie avoir examiné ce jour {{date_examen}} Mr/Mme/Mlle {{patient_nom_complet}}, âgé(e) de {{patient_age}} ans.'),
      PatParagrapheModele('Son état de santé nécessite :'),
      PatParagrapheModele('Un arrêt de travail de {{duree_arret}} jours à compter du {{date_debut}} ;', puce: true),
      PatParagrapheModele('Une prorogation d’arrêt de travail du $_z au $_z ;', puce: true),
      PatParagrapheModele('Une hospitalisation du $_z au $_z.', puce: true),
      PatParagrapheModele('En foi de quoi, le présent certificat est établi pour servir et valoir ce que de droit.'),
    ],
    anomalies: [
      'Intitulé du fichier reçu : « certificat médicale » (faute) ; le titre du papier est correct.',
      'Les trois lignes (arrêt, prorogation, hospitalisation) sont des options : seul l’arrêt prend des variables ; prorogation et hospitalisation restent des zones à compléter ou à rayer.',
    ],
  ),
];

/// Les modèles de la graine (lecture unique de [patGraineModelesTexte] : l'association et le semis passent par elle).
List<PatModeleTexteCertificat> patModelesDeLaGraine() => patGraineModelesTexte;

/// Un intitulé comparé : sans casse, sans accents, sans ponctuation ni apostrophes, espaces réduits.
String patIntituleCompare(Object? s) {
  const avec = 'àâäáãçéèêëíìîïñóòôöõúùûüýÿœæ';
  const sans = 'aaaaaceeeeiiiinooooouuuuyy';
  final b = StringBuffer();
  for (final r in '${s ?? ''}'.toLowerCase().runes) {
    final ch = String.fromCharCode(r);
    final i = avec.indexOf(ch);
    if (ch == 'œ') {
      b.write('oe');
    } else if (ch == 'æ') {
      b.write('ae');
    } else if (i >= 0 && i < sans.length) {
      b.write(sans[i]);
    } else if (RegExp(r'[a-z0-9]').hasMatch(ch)) {
      b.write(ch);
    } else {
      b.write(' ');
    }
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Le modèle proposé du type [type] (fiche `typesPiece`), par son intitulé ; `null` : aucun modèle ne lui correspond.
PatModeleTexteCertificat? patModeleProposePour(Map<String, Object?> type) {
  final l = patIntituleCompare(type['libelle']);
  if (l.isEmpty) return null;
  for (final m in patModelesDeLaGraine()) {
    if (m.libelles.any((x) => patIntituleCompare(x) == l)) return m;
  }
  return null;
}

/// Une ligne du plan de semis : le type, sa clé de texte, le modèle, et soit la fiche de version à écrire, soit la raison pour laquelle rien n'est écrit.
class PatSemisModele {
  const PatSemisModele(this.typeId, this.libelle, this.cle, this.modele, {this.fiche, this.raison});
  final String typeId;
  final String libelle;
  final String cle;
  final PatModeleTexteCertificat modele;
  final Map<String, Object?>? fiche;
  final String? raison;
}

/// LE PLAN DE SEMIS des modèles proposés pour les [types] actifs : pour chaque type qui correspond à un modèle, la version à écrire (`fiche`) quand sa clé de texte n'a AUCUNE
/// version (archivées comprises : un texte retiré par la clinique ne revient pas), sinon la raison de ne rien écrire. Un modèle qui emploie les mentions d'une trame ne se sème que
/// sur un type qui porte cette trame. Aucune écriture : l'appelant insère les fiches.
List<PatSemisModele> patPlanSemisModeles(Iterable<Map<String, Object?>> types, Iterable<Map<String, Object?>> versions,
    {required String jour, required String par, required String le, String valideur = patValideurModeleDefaut}) {
  final tenues = <String>{for (final v in versions) '${v['trame']}'};
  final plan = <PatSemisModele>[];
  final cumul = [...versions];
  for (final t in types) {
    final m = patModeleProposePour(t);
    if (m == null) continue;
    final id = '${t['id']}';
    final trame = patTrameDuType(id, t);
    final cle = patCleModele(id, trame);
    final libelle = '${t['libelle'] ?? ''}';
    if (m.trame != null && trame != m.trame) {
      plan.add(PatSemisModele(id, libelle, cle, m, raison: 'le modèle emploie les mentions de la trame « ${cfaTypeCertificat(m.trame)?.libelle ?? m.trame} », que ce type ne porte pas'));
      continue;
    }
    if (tenues.contains(cle)) {
      plan.add(PatSemisModele(id, libelle, cle, m, raison: 'ce type a déjà un texte en vigueur (ou un texte retiré) : il le garde'));
      continue;
    }
    final fiche = {
      ...patFicheModele(cle, cumul, corps: m.corps, motif: patMotifModelePropose(valideur), dateEffet: jour, par: par, le: le),
      'aValider': true,
      'motifAValider': patMentionModelePropose(valideur),
      'modelePropose': m.id,
    };
    tenues.add(cle);
    cumul.add(fiche);
    plan.add(PatSemisModele(id, libelle, cle, m, fiche: fiche));
  }
  return plan;
}
