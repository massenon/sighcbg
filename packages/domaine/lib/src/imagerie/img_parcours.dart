/// LE PARCOURS DU POSTE D'IMAGERIE (Direction, 06/12/2026) : statut de paiement et statut d'examen d'une demande, indicateurs « du jour » par modalité, examen couvert par
/// un bon M10, annulation d'une demande non réglée, constantes techniques portées par la modalité, contrôle des contre-indications de l'IRM AVANT l'examen.
///
/// Rien n'est inventé : les statuts se LISENT sur la demande, sa pièce, son compte rendu et ses clichés ; la liste des contre-indications est un RÉGLAGE daté (graine « à valider ») ;
/// un refus se nomme (`code`, `motif`, `geste`).
library;

import '../parametres/parametres.dart' show DefinitionParametre, TypeParametre;
import 'img_demandes_etats.dart';

typedef FicheParcoursImg = Map<String, Object?>;

bool _vrai(Object? v) => v != null && v != '' && v != 0 && v != false;
String _t(Object? v) => v == null ? '' : '$v'.trim();
num _n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);

/// Un refus nommé du parcours d'imagerie : [code] stable, [motif] lisible, [geste] de correction.
class RefusParcoursImagerie implements Exception {
  const RefusParcoursImagerie(this.code, this.motif, this.geste);
  final String code, motif, geste;
  @override
  String toString() => '$code : $motif';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Statut de paiement d'une demande
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Payée et normalisée (MECeF) : la pièce porte son code fiscal, ou est réglée sans part d'assureur.
const String imgPaiementMecef = 'mecef';

/// Tiers payant (M9) : la pièce porte une part d'assureur.
const String imgPaiementTiersPayant = 'tiers_payant';

/// Couverte par un bon de prise en charge du personnel (M10) : NON FISCALISÉ, aucune facture.
const String imgPaiementBonM10 = 'bon_m10';

/// En attente de caisse : la pièce n'est pas réglée.
const String imgPaiementAttente = 'attente';

const imgStatutsPaiement = <(String, String)>[
  (imgPaiementMecef, 'Payé à la caisse (MECeF)'),
  (imgPaiementTiersPayant, 'Tiers payant (M9)'),
  (imgPaiementBonM10, 'Bon M10 du personnel'),
  (imgPaiementAttente, 'En attente de caisse'),
];

String imgLibellePaiement(String code) => imgStatutsPaiement.where((s) => s.$1 == code).firstOrNull?.$2 ?? code;

/// La pièce porte-t-elle son code MECeF (normalisée) ?
bool imgPieceNormalisee(FicheParcoursImg? facture) =>
    facture != null && (facture['statutMecef'] == 'valide' || _vrai(facture['codeMecef']) || _vrai(facture['numeroMecef']));

/// Les statuts de paiement d'une demande (une pièce peut être À LA FOIS normalisée et en tiers payant) : lus sur la demande et sur sa pièce [facture], jamais devinés.
Set<String> imgStatutsPaiementDe(FicheParcoursImg demande, FicheParcoursImg? facture) {
  if (_vrai(demande['bonM10Numero']) || demande['paiement'] == imgPaiementBonM10) return {imgPaiementBonM10};
  if (demande['statut'] == 'demandee') return {imgPaiementAttente};
  final s = <String>{};
  if (facture != null && _n(facture['partAssurance']) > 0) s.add(imgPaiementTiersPayant);
  if (imgPieceNormalisee(facture) || (facture != null && _n(facture['partAssurance']) <= 0)) s.add(imgPaiementMecef);
  if (s.isEmpty) s.add(imgPaiementMecef);
  return s;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Statut d'examen d'une demande
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String imgExamenARealiser = 'a_realiser';
const String imgExamenClichesAcquis = 'cliches_acquis';
const String imgExamenCrRedaction = 'cr_redaction';
const String imgExamenValide = 'valide';

const imgStatutsExamen = <(String, String)>[
  (imgExamenARealiser, 'À réaliser'),
  (imgExamenClichesAcquis, 'Clichés acquis'),
  (imgExamenCrRedaction, 'CR en rédaction'),
  (imgExamenValide, 'Validé'),
];

String imgLibelleExamen(String code) => imgStatutsExamen.where((s) => s.$1 == code).firstOrNull?.$2 ?? code;

/// Le statut d'EXAMEN d'une demande réglée (ou couverte par un bon) : validé (compte rendu rendu), CR en rédaction (compte rendu ouvert), clichés acquis (au moins un cliché
/// rattaché à la demande ou à son compte rendu), à réaliser sinon. `null` pour une demande non exécutable (attente de caisse, annulée).
String? imgStatutExamenDe(FicheParcoursImg demande, {FicheParcoursImg? compteRendu, Iterable<FicheParcoursImg> cliches = const []}) {
  final st = demande['statut'];
  if (st == 'validee' || compteRendu?['statut'] == 'rendu') return imgExamenValide;
  if (st != 'payee' && st != 'executee') return null;
  // « Exécutée » : le compte rendu est saisi (le registre le dit même quand la fiche n'est pas retrouvée).
  if (compteRendu != null || st == 'executee') return imgExamenCrRedaction;
  final acquis = cliches.any((x) => x['statut'] != 'archive' && x['demandeImagerieId'] == demande['id']);
  return acquis ? imgExamenClichesAcquis : imgExamenARealiser;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Indicateurs « du jour » par modalité
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Une ligne « du jour » : demandes reçues, examens démarrés, comptes rendus rédigés et rendus, à la date [jour] (AAAA-MM-JJ, horloge du poste).
class JourModaliteImagerie {
  const JourModaliteImagerie(this.modalite, {required this.demandes, required this.demarres, required this.redige, required this.rendus});
  final ModaliteDemandeImagerie modalite;
  final int demandes, demarres, redige, rendus;
}

bool _duJour(Object? instant, String jour) {
  final d = DateTime.tryParse(_t(instant));
  if (d == null) return false;
  final l = d.toLocal();
  final j = '${l.year.toString().padLeft(4, '0')}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')}';
  return j == jour;
}

/// Les cinq modalités, chiffrées pour le jour [jour]. Les fiches archivées et les demandes annulées ne comptent pas.
List<JourModaliteImagerie> imgIndicateursDuJour({
  required Iterable<FicheParcoursImg> demandes,
  required Iterable<FicheParcoursImg> comptesRendus,
  required Iterable<FicheParcoursImg> catalogue,
  required String jour,
}) {
  final dems = [for (final d in demandes) if (d['statut'] != 'archive' && d['statut'] != imgEtatAnnulee) d];
  final crs = [for (final r in comptesRendus) if (r['statut'] != 'archive') r];
  return [
    for (final m in modalitesDemandeImagerie)
      JourModaliteImagerie(m,
          demandes: dems.where((d) => modaliteDemandeDeExamen(catalogue, d['examenCode']) == m.code && _duJour(d['dateHeure'], jour)).length,
          demarres: dems.where((d) => modaliteDemandeDeExamen(catalogue, d['examenCode']) == m.code && _duJour(d['examenDemarreLe'], jour)).length,
          redige: crs.where((r) => modaliteDemandeDeExamen(catalogue, r['examenCode']) == m.code && _duJour(r['date'], jour)).length,
          rendus: crs.where((r) => modaliteDemandeDeExamen(catalogue, r['examenCode']) == m.code && r['statut'] == 'rendu' && _duJour(r['renduLe'], jour)).length),
  ];
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Bon M10 du personnel
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les lignes d'un bon M10 qui portent l'examen d'imagerie [examen] (fiche du catalogue) : même code, code tarifaire de l'examen, ou même désignation.
List<FicheParcoursImg> imgLignesBonPourExamen(FicheParcoursImg bon, FicheParcoursImg examen) {
  final codes = {_t(examen['code']), _t(examen['tarifCode'])}..remove('');
  final libelle = _t(examen['label']).toLowerCase();
  return [
    for (final l in (bon['lignes'] as List? ?? const []).whereType<Map>())
      if (codes.contains(_t(l['code'])) || (libelle.isNotEmpty && _t(l['designation']).toLowerCase() == libelle)) l.cast<String, Object?>()
  ];
}

/// Les examens d'imagerie qu'un bon M10 VALIDE porte et qu'aucune demande active n'a encore consommés : la file unifiée du poste les montre à côté des examens payés.
List<({FicheParcoursImg bon, FicheParcoursImg ligne, FicheParcoursImg examen})> imgExamensDesBons({
  required Iterable<FicheParcoursImg> bons,
  required Iterable<FicheParcoursImg> catalogue,
  required Iterable<FicheParcoursImg> demandes,
}) {
  final consommees = {
    for (final d in demandes)
      if (d['statut'] != 'archive' && d['statut'] != imgEtatAnnulee && _vrai(d['bonM10Id'])) '${d['bonM10Id']}|${d['bonM10LigneId']}'
  };
  final out = <({FicheParcoursImg bon, FicheParcoursImg ligne, FicheParcoursImg examen})>[];
  for (final b in bons) {
    if (b['statut'] == 'archive' || _t(b['statutBon']) != 'valide') continue;
    for (final x in catalogue) {
      if (x['statut'] == 'archive') continue;
      for (final l in imgLignesBonPourExamen(b, x)) {
        if (!consommees.contains('${b['id']}|${l['id']}')) out.add((bon: b, ligne: l, examen: x));
      }
    }
  }
  return out;
}

/// Le refus d'envoyer un examen par le bon [bon] (vérifié valide par le module M10) : le bon doit être celui du patient et porter l'examen, une ligne ne sert qu'une fois.
RefusParcoursImagerie? imgRefusBonPourExamen({
  required FicheParcoursImg? bon,
  required String? patientId,
  required FicheParcoursImg examen,
  required Iterable<FicheParcoursImg> demandes,
}) {
  if (bon == null) {
    return const RefusParcoursImagerie('IMG_BON_INTROUVABLE', 'Aucun bon M10 ne répond à ce numéro.', 'Lire le QR du ticket, ou saisir le numéro exact du bon.');
  }
  if (_vrai(patientId) && _vrai(bon['patientId']) && bon['patientId'] != patientId) {
    return RefusParcoursImagerie('IMG_BON_AUTRE_PATIENT', 'Le bon ${bon['numero']} est celui de ${bon['beneficiaire'] ?? 'un autre bénéficiaire'}, pas de ce patient.',
        'Choisir le dossier du bénéficiaire du bon, ou passer par la caisse.');
  }
  final lignes = imgLignesBonPourExamen(bon, examen);
  if (lignes.isEmpty) {
    return RefusParcoursImagerie('IMG_BON_SANS_EXAMEN', 'Le bon ${bon['numero']} ne porte pas l’examen « ${examen['label']} ».',
        'Faire émettre un bon qui porte cet examen (Assurance du personnel), ou passer par la caisse.');
  }
  final libre = imgLigneLibreDuBon(bon, lignes, demandes);
  if (libre == null) {
    return RefusParcoursImagerie('IMG_BON_DEJA_EXECUTE', 'L’examen « ${examen['label']} » du bon ${bon['numero']} a déjà sa demande.', 'Reprendre la demande existante.');
  }
  return null;
}

/// La première ligne du bon [lignes] qu'aucune demande active ne consomme encore.
FicheParcoursImg? imgLigneLibreDuBon(FicheParcoursImg bon, List<FicheParcoursImg> lignes, Iterable<FicheParcoursImg> demandes) {
  final prises = {
    for (final d in demandes)
      if (d['statut'] != 'archive' && d['statut'] != imgEtatAnnulee && d['bonM10Id'] == bon['id']) '${d['bonM10LigneId']}'
  };
  return lignes.where((l) => !prises.contains('${l['id']}')).firstOrNull;
}

/// Ce qu'une demande couverte par un bon M10 porte À LA PLACE d'une facture : réglée d'office (le bon EST la prise en charge), jamais normalisée, aucune pièce.
FicheParcoursImg imgPatchDemandeParBon(FicheParcoursImg bon, FicheParcoursImg ligne, {required String instant}) => {
      'statut': 'payee',
      'bloqueParPaiement': false,
      'paiement': imgPaiementBonM10,
      'bonM10Id': bon['id'],
      'bonM10Numero': bon['numero'],
      'bonM10LigneId': ligne['id'],
      'factureId': null,
      'factureNumero': null,
      'regleLe': instant,
    };

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Annulation d'une demande non réglée
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// L'état d'une demande annulée avec sa pièce (hors des quatre états du circuit : elle n'est plus ni à la caisse ni au poste).
const String imgEtatAnnulee = 'annulee';
const EtatImagerie etatImagerieAnnulee = EtatImagerie(imgEtatAnnulee, 'Annulée', 'neutral');

/// L'état affichable, annulée comprise.
EtatImagerie imgEtatAffiche(Object? id) => id == imgEtatAnnulee ? etatImagerieAnnulee : etatImagerie(id);

/// Le refus d'ANNULER la demande [demande] avec sa pièce [facture] : seule une demande NON RÉGLÉE (en attente de caisse) s'annule ici ; une pièce dont un versement est
/// encaissé passe par la caisse (avoir). `null` : l'annulation est possible.
RefusParcoursImagerie? imgRefusAnnulationDemande(FicheParcoursImg demande, FicheParcoursImg? facture) {
  if (demande['statut'] == imgEtatAnnulee) {
    return RefusParcoursImagerie('IMG_DEJA_ANNULEE', 'La demande ${demande['reference']} est déjà annulée.', 'Aucun geste.');
  }
  if (demande['statut'] != 'demandee' || _vrai(demande['bonM10Id'])) {
    return RefusParcoursImagerie('IMG_ANNULATION_REGLEE', 'La demande ${demande['reference']} est réglée ou couverte : elle ne s’annule pas ici.',
        'Passer par la caisse (« Remboursements & annulations » : avoir), ou annuler le bon dans l’assurance du personnel.');
  }
  if (facture != null && (_n(facture['montantPaye']) > 0 || (facture['statutPaiement'] != null && facture['statutPaiement'] != 'impayee'))) {
    return RefusParcoursImagerie('IMG_ANNULATION_REGLEE', 'La pièce ${facture['numero']} porte déjà un versement : elle ne s’annule pas depuis l’imagerie.',
        'Passer par la caisse (« Remboursements & annulations » : avoir).');
  }
  if (facture != null && facture['annulee'] == true) {
    return RefusParcoursImagerie('IMG_PIECE_DEJA_ANNULEE', 'La pièce ${facture['numero']} est déjà annulée.', 'Aucun geste.');
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Constantes techniques portées par la modalité
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Un champ technique du compte rendu (hors variables du catalogue) : porté par la MODALITÉ, rangé sur la fiche sous `technique[code]`.
class ChampTechniqueImagerie {
  const ChampTechniqueImagerie(this.code, this.libelle, {this.nombre = false, this.date = false, this.aide = ''});
  final String code, libelle, aide;
  final bool nombre, date;
}

/// Le titre de la carte technique de la modalité.
String imgTitreTechnique(String modalite) => switch (modalite) {
      'radiographie' => 'Constantes techniques',
      'scanner' => 'Produit de contraste — traçabilité',
      _ => '',
    };

/// Les champs techniques de la modalité : les CONSTANTES d'une radiographie, le LOT du produit de contraste d'un scanner. Aucune valeur n'est proposée d'avance.
List<ChampTechniqueImagerie> imgChampsTechniques(String modalite) => switch (modalite) {
      'radiographie' => const [
          ChampTechniqueImagerie('kv', 'Tension (kV)', nombre: true),
          ChampTechniqueImagerie('mas', 'Charge (mAs)', nombre: true),
          ChampTechniqueImagerie('distance', 'Distance foyer–récepteur (cm)', nombre: true),
          ChampTechniqueImagerie('pds', 'Produit dose × surface (si affiché)', aide: 'Tel que l’appareil l’affiche, avec son unité.'),
        ],
      'scanner' => const [
          ChampTechniqueImagerie('lotContraste', 'Lot du produit de contraste', aide: 'Le numéro porté par le flacon injecté. Obligatoire quand une injection est portée.'),
          ChampTechniqueImagerie('peremptionContraste', 'Péremption du lot', date: true),
        ],
      _ => const [],
    };

/// Un scanner INJECTÉ exige le lot du produit de contraste. [valeurs] : les variables du compte rendu ; [technique] : les champs techniques relevés.
RefusParcoursImagerie? imgRefusTechnique(String modalite, Map<String, Object?> valeurs, Map<String, Object?> technique) {
  if (modalite != 'scanner') return null;
  final injecte = valeurs.entries.any((e) {
    final k = e.key.toUpperCase();
    final v = _t(e.value).toLowerCase();
    if (!(k.contains('INJ') || k.contains('CONTRASTE')) || v.isEmpty || v.startsWith('sans') || v == 'non' || v.startsWith('aucun')) return false;
    return v.startsWith('avec') || v == 'oui' || v.contains('injecté') || v.contains('injection');
  });
  if (injecte && _t(technique['lotContraste']).isEmpty) {
    return const RefusParcoursImagerie('IMG_LOT_CONTRASTE_REQUIS', 'Une injection est portée : le lot du produit de contraste est obligatoire.', 'Saisir le numéro de lot porté par le flacon.');
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// IRM : contre-indications vérifiées AVANT l'examen
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// La clé du réglage daté : la liste des contre-indications à vérifier avant une IRM.
const String imgCleContreIndicationsIrm = 'listes.m2.contreIndicationsIrm';

/// La graine : les contre-indications que porte déjà le catalogue livré (variable « Contre-indications vérifiées » des examens d'IRM). À VALIDER par le radiologue.
const String imgContreIndicationsIrmSemence = 'pacemaker; clip ou implant métallique; claustrophobie; grossesse';

List<DefinitionParametre> imgDefinitionsParametres() => const [
      DefinitionParametre(
        cle: imgCleContreIndicationsIrm,
        famille: 'listes_m2',
        type: TypeParametre.texte,
        defaut: imgContreIndicationsIrmSemence,
        libelle: 'IRM : contre-indications à vérifier avant l’examen',
        aide:
            'La liste cochée AVANT toute IRM, valeurs séparées par un point-virgule (« ; »). Une contre-indication cochée BLOQUE l’examen ; seul un médecin la lève, avec un motif tracé. Liste d’attente reprise du catalogue livré (variable « Contre-indications vérifiées »), à valider par le radiologue. Se règle par une nouvelle version datée.',
        source: 'Proposition à valider par le radiologue : liste reprise du catalogue livré',
        branche: true,
        appliquePar: 'Poste d’imagerie : « Démarrer l’examen » d’une IRM',
      ),
    ];

/// Le contrôle AVANT l'IRM. [cochees] : les contre-indications constatées ; [levee] : la levée du médecin (`par`, `motif`). Une contre-indication cochée sans levée BLOQUE.
RefusParcoursImagerie? imgRefusContreIndicationsIrm(List<String> cochees, {Map<String, Object?>? levee}) {
  if (cochees.isEmpty) return null;
  if (levee != null && _t(levee['par']).isNotEmpty && _t(levee['motif']).isNotEmpty) return null;
  return RefusParcoursImagerie('IRM_CONTRE_INDICATION', 'Contre-indication à l’IRM constatée : ${cochees.join(', ')}. L’examen est bloqué.',
      'Un médecin lève le blocage en nommant son motif, ou l’examen n’a pas lieu.');
}

/// Ce que « Démarrer l'examen » écrit sur la demande (et, pour une IRM, le contrôle tracé).
FicheParcoursImg imgPatchDemarrage({required String instant, required String par, List<String>? contreIndications, Map<String, Object?>? levee}) => {
      'examenDemarreLe': instant,
      'examenDemarrePar': par,
      if (contreIndications != null)
        'controleIrm': {
          'le': instant,
          'par': par,
          'contreIndications': contreIndications,
          if (levee != null) 'levee': levee,
        },
    };
