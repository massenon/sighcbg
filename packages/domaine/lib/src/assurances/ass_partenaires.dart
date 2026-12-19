/// LES COMPAGNIES PARTENAIRES : pilotage et fiche (spécification « Compagnies partenaires » et « Fiche compagnie », analysée le 08/12/2026, `docs/prd/ANALYSE-ASSURANCES-2026-12-08.md`).
///
/// 1. Le STATUT CONTRACTUEL d'une compagnie (actif, sous surveillance, suspendu pour impayés, résilié) : suspendre, réactiver ou résilier exige un MOTIF et une DOUBLE VALIDATION
///    (Direction et Comptabilité, deux personnes distinctes). Suspendue ou résiliée, la compagnie ne prend plus rien en charge : à l'accueil, à la caisse et à la pharmacie, la part de
///    l'assureur passe au comptant et le refus est nommé (`tiersPayantArreteLe`, `prise_en_charge.dart`).
/// 2. Les PIÈCES EXIGÉES par la compagnie (carte, pièce d'identité, feuille de soins signée, ordonnance, bon de prise en charge au-delà d'un seuil ou pour une hospitalisation) : un dossier
///    sans pièce exigée est « Pièce manquante » et n'entre pas dans la facture à la compagnie (refus nommé `PIECE_MANQUANTE`). Les pièces se POINTENT sur une fiche à part
///    (`piecesDossiersAssurance`) : la facture patient émise n'est jamais réécrite.
/// 3. L'ÉCHÉANCE d'une facture à la compagnie : date du dépôt + délai contractuel (`assEcheance`).
/// 4. Les CONTACTS : le médecin-conseil et le responsable comptabilité sont retirés de la fiche (10/12/2026) ; le courriel de la relance est celui de la FACTURATION, à défaut
///    l'adresse électronique générale de la compagnie ; sans l'un ni l'autre, la relance le dit (refus nommé `RELANCE_SANS_COURRIEL`), rien n'est inventé.
///
/// Fonctions PURES. Aucune valeur de clinique : les listes (catégories, pièces) sont des paramètres datés avec graine « à valider par la Direction » ; aucun seuil n'est semé.
library;

import '../caisse/prise_en_charge.dart' show compagnieDe;
import '../droits/gestes_reserves.dart';
import '../format/format_fr.dart';
import '../parametres/listes_reference.dart';
import 'ass_facture_compagnie.dart';
import 'ass_regles.dart';
import 'ass_suivi.dart' show assEcheance, assDelaiPaiement;

String _t(Object? v) => '${v ?? ''}'.trim();
double _n(Object? v) => v is num ? v.toDouble() : (double.tryParse(_t(v).replaceAll(RegExp(r'[\s  ]'), '').replaceAll(',', '.')) ?? 0);
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

VerdictFactureCompagnie _non(String code, String motif, String geste) => VerdictFactureCompagnie.refus(RefusFactureCompagnie(code, motif, geste));

// --- les listes paramétrées ------------------------------------------------------------------------------------------------------------------

/// La liste des CATÉGORIES de compagnie (réglage daté, entrées « code=Libellé ») : assurance commerciale, mutuelle, entreprise conventionnée, TPA, programme public / ONG.
const String assCleCategoriesCompagnie = 'listes.m9.categoriesCompagnie';

/// La liste des PIÈCES qu'une compagnie peut exiger d'un dossier (réglage daté, entrées « code=Libellé »).
const String assClePiecesExigibles = 'listes.m9.piecesExigibles';

/// Le code de la pièce « bon de prise en charge » : exigé au-delà du seuil de la fiche ou pour une hospitalisation, et réputé fourni quand la facture porte un numéro de bon.
const String assPieceBonPec = 'bon_pec';

List<EntreeReference> get assCategoriesCompagnie => ListesReference.entrees(assCleCategoriesCompagnie);
List<EntreeReference> get assPiecesExigibles => ListesReference.entrees(assClePiecesExigibles);

String _libelleDe(List<EntreeReference> l, Object? code) {
  for (final e in l) {
    if (e.code == _t(code)) return e.libelle;
  }
  return _t(code);
}

/// Le libellé de la catégorie d'une compagnie ; « Non renseignée » quand la fiche ne la dit pas.
String assLibelleCategorieCompagnie(Object? code) => _t(code).isEmpty ? 'Non renseignée' : _libelleDe(assCategoriesCompagnie, code);

/// Le libellé d'une pièce exigible.
String assLibellePiece(Object? code) => _libelleDe(assPiecesExigibles, code);

// --- le statut contractuel -------------------------------------------------------------------------------------------------------------------

/// Les statuts contractuels d'une compagnie (code, libellé), dans l'ordre du circuit.
const List<(String, String)> assStatutsContrat = [
  ('actif', 'Actif'),
  ('surveillance', 'Sous surveillance'),
  ('suspendu', 'Suspendu pour impayés'),
  ('resilie', 'Résilié'),
];

/// Le statut contractuel d'une compagnie : celui de sa fiche, « actif » quand elle n'en porte pas (fiche d'avant le 08/12/2026).
String assStatutContrat(AssFiche? a) {
  final s = _t(a?['statutContrat']);
  return assStatutsContrat.any((x) => x.$1 == s) ? s : 'actif';
}

String assLibelleStatutContrat(Object? code) {
  for (final s in assStatutsContrat) {
    if (s.$1 == _t(code)) return s.$2;
  }
  return 'Actif';
}

/// Les changements qui arrêtent ou rétablissent le tiers payant exigent la DOUBLE VALIDATION (Direction et Comptabilité) ; la mise « sous surveillance » et son retour à l'actif
/// (sans effet sur la prise en charge) se décident par une seule personne habilitée.
bool assChangementDoubleValidation(String de, String vers) => vers == 'suspendu' || vers == 'resilie' || de == 'suspendu' || de == 'resilie';

/// Les deux qualités de la double validation : la Direction (geste « Valider les référentiels du ressort de la Direction ») et la Comptabilité (geste « Corriger une facture à un
/// tiers payeur (avoir, lettrage) »). Aucun nom de rôle n'est écrit : les gestes en force décident.
const String assQualiteDirection = 'direction';
const String assQualiteComptabilite = 'comptabilite';

List<String> _qualites(String role, DroitsGestes g) => [
      if (g.peut(role, gesteValiderRefDirection)) assQualiteDirection,
      if (g.peut(role, gesteCorrigerFactureTiers)) assQualiteComptabilite,
    ];

/// La demande de changement de statut en cours sur la fiche, ou `null`.
AssFiche? assDemandeStatut(AssFiche a) => a['demandeStatut'] is Map ? (a['demandeStatut'] as Map).cast<String, Object?>() : null;

AssFiche _appliquer(AssFiche a, String vers, String motif, String date, List<AssFiche> validations) => {
      'statutContrat': vers,
      'statutContratLe': _jour(date),
      'statutContratMotif': motif,
      'demandeStatut': null,
      'historiqueStatuts': [
        for (final h in (a['historiqueStatuts'] as List? ?? const [])) h,
        {'de': assStatutContrat(a), 'vers': vers, 'le': _jour(date), 'motif': motif, 'validations': validations},
      ],
    };

/// DEMANDER un changement de statut ([vers] : `actif`, `surveillance`, `suspendu`, `resilie`). Le MOTIF est obligatoire. Le demandeur vaut PREMIÈRE validation, sous l'une de ses
/// qualités ; un changement simple (surveillance) s'applique aussitôt. Refus nommés : compagnie introuvable, statut inconnu ou déjà en vigueur, motif absent, demande déjà en cours,
/// rôle sans l'une des deux qualités.
VerdictFactureCompagnie assDemanderStatut(AssFiche? a, String vers, {required String motif, required String role, DroitsGestes? gestes, required String auteur, required String date}) {
  if (a == null || a['statut'] == 'archive') return _non('COMPAGNIE_INTROUVABLE', 'Cette compagnie n’existe pas ou est archivée.', 'Choisir une compagnie du référentiel.');
  if (!assStatutsContrat.any((s) => s.$1 == vers)) return _non('STATUT_INCONNU', 'Le statut « $vers » n’existe pas.', 'Choisir : actif, sous surveillance, suspendu, résilié.');
  final de = assStatutContrat(a);
  if (de == vers) return _non('STATUT_DEJA', '${a['nom'] ?? a['code']} est déjà « ${assLibelleStatutContrat(vers)} ».', 'Rien à faire.');
  if (de == 'resilie') {
    return _non('STATUT_RESILIE', 'La convention de ${a['nom'] ?? a['code']} est résiliée : elle ne se rouvre pas par un changement de statut.', 'Enregistrer une nouvelle convention (« Conventions & garanties »), puis réactiver la compagnie.');
  }
  if (motif.trim().isEmpty) return _non('STATUT_MOTIF_OBLIGATOIRE', 'Le motif du changement de statut est obligatoire.', 'Saisir le motif (impayés, litige, fin de convention…).');
  if (assDemandeStatut(a) != null) {
    return _non('STATUT_DEMANDE_EN_COURS', 'Une demande (« ${assLibelleStatutContrat(assDemandeStatut(a)!['vers'])} ») attend déjà sa seconde validation.', 'La faire valider, ou l’abandonner.');
  }
  final q = _qualites(role, gestes ?? gestesOrigine());
  if (q.isEmpty) {
    return _non('STATUT_RESERVE', 'Changer le statut d’une compagnie est réservé à la Direction et à la Comptabilité.', 'Demander à la Direction ou au comptable.');
  }
  final v1 = <String, Object?>{'par': auteur, 'role': role, 'qualite': q.first, 'le': _jour(date)};
  if (!assChangementDoubleValidation(de, vers)) return VerdictFactureCompagnie.ok(_appliquer(a, vers, motif.trim(), date, [v1]));
  return VerdictFactureCompagnie.ok({
    'demandeStatut': {'de': de, 'vers': vers, 'motif': motif.trim(), 'demandePar': auteur, 'demandeLe': _jour(date), 'validations': [v1]},
  });
}

/// VALIDER la demande en cours (seconde validation) : par une AUTRE personne, sous la qualité qui manque (Direction si la Comptabilité a demandé, et inversement). Les deux qualités
/// réunies, le statut s'applique à la date. Refus nommés : aucune demande, même personne, qualité absente.
VerdictFactureCompagnie assValiderStatut(AssFiche? a, {required String role, DroitsGestes? gestes, required String auteur, required String date}) {
  if (a == null || a['statut'] == 'archive') return _non('COMPAGNIE_INTROUVABLE', 'Cette compagnie n’existe pas ou est archivée.', 'Choisir une compagnie du référentiel.');
  final d = assDemandeStatut(a);
  if (d == null) return _non('STATUT_SANS_DEMANDE', 'Aucune demande de changement de statut n’attend de validation.', 'Rien à valider.');
  final faites = [for (final v in (d['validations'] as List? ?? const [])) (v as Map).cast<String, Object?>()];
  if (faites.any((v) => _t(v['par']) == auteur.trim())) {
    return _non('STATUT_MEME_PERSONNE', 'La seconde validation doit venir d’une autre personne que la première (${faites.first['par']}).', 'Faire valider par ${faites.first['qualite'] == assQualiteDirection ? 'la Comptabilité' : 'la Direction'}.');
  }
  final manquante = faites.any((v) => v['qualite'] == assQualiteDirection) ? assQualiteComptabilite : assQualiteDirection;
  if (!_qualites(role, gestes ?? gestesOrigine()).contains(manquante)) {
    return _non('STATUT_VALIDATION_RESERVEE', 'La seconde validation revient à ${manquante == assQualiteDirection ? 'la Direction' : 'la Comptabilité'} : votre rôle n’en a pas le geste.',
        'Faire valider par ${manquante == assQualiteDirection ? 'la Direction' : 'la Comptabilité'}.');
  }
  final v2 = <String, Object?>{'par': auteur, 'role': role, 'qualite': manquante, 'le': _jour(date)};
  return VerdictFactureCompagnie.ok(_appliquer(a, '${d['vers']}', '${d['motif']}', date, [...faites, v2]));
}

/// ABANDONNER la demande en cours (motif obligatoire) : rien ne change, la demande est gardée dans l'historique.
VerdictFactureCompagnie assAbandonnerDemandeStatut(AssFiche? a, {required String motif, required String auteur, required String date}) {
  final d = a == null ? null : assDemandeStatut(a);
  if (d == null) return _non('STATUT_SANS_DEMANDE', 'Aucune demande de changement de statut n’est en cours.', 'Rien à abandonner.');
  if (motif.trim().isEmpty) return _non('STATUT_MOTIF_OBLIGATOIRE', 'Le motif de l’abandon est obligatoire.', 'Saisir le motif.');
  return VerdictFactureCompagnie.ok({
    'demandeStatut': null,
    'historiqueStatuts': [
      for (final h in (a!['historiqueStatuts'] as List? ?? const [])) h,
      {...d, 'abandonneePar': auteur, 'abandonneeLe': _jour(date), 'motifAbandon': motif.trim()},
    ],
  });
}

// --- les pièces exigées ----------------------------------------------------------------------------------------------------------------------

/// La collection des POINTAGES de pièces d'un dossier (facture patient) : `{factureNumero, factureId, pieces: [codes], par, le}` ; le plus récent fait foi, aucun n'est réécrit.
const String assColPiecesDossiers = 'piecesDossiersAssurance';

/// Les pièces POINTÉES pour la facture [f] : celles du pointage le plus récent (non archivé).
Set<String> assPiecesPointees(AssFiche f, Iterable<AssFiche> pointages) {
  AssFiche? dernier;
  for (final p in pointages) {
    if (p['statut'] == 'archive') continue;
    final meme = (_t(p['factureNumero']).isNotEmpty && _t(p['factureNumero']) == _t(f['numero'])) || (_t(p['factureId']).isNotEmpty && _t(p['factureId']) == _t(f['id']));
    if (!meme) continue;
    if (dernier == null || _t(p['le']).compareTo(_t(dernier['le'])) >= 0) dernier = p;
  }
  return {for (final x in (dernier?['pieces'] as List? ?? const [])) '$x'};
}

bool _hospitalisation(AssFiche f) => _t(f['admissionId']).isNotEmpty || _t(f['type']).toLowerCase().contains('hospitalisation');

/// Les pièces EXIGÉES pour la facture [f] par la compagnie [a] : celles de sa fiche (`piecesExigees`), plus le bon de prise en charge au-delà du seuil de la fiche (`bonPecSeuil`, part
/// de l'assurance strictement supérieure) ou pour une hospitalisation (`bonPecHospitalisation`). Aucune exigence n'est supposée : une fiche sans réglage n'exige rien.
List<String> assPiecesExigeesPour(AssFiche f, AssFiche? a) {
  if (a == null) return const [];
  final l = <String>[for (final x in (a['piecesExigees'] as List? ?? const [])) if (_t(x).isNotEmpty) _t(x)];
  final seuil = _t(a['bonPecSeuil']).isEmpty ? null : _n(a['bonPecSeuil']);
  final bon = (seuil != null && _n(f['partAssurance']) > seuil + 0.001) || (a['bonPecHospitalisation'] == true && _hospitalisation(f));
  if (bon && !l.contains(assPieceBonPec)) l.add(assPieceBonPec);
  return l;
}

/// Les pièces MANQUANTES d'un dossier : les exigées moins les pointées ; le bon de prise en charge est fourni quand la facture porte un numéro de bon.
List<String> assPiecesManquantes(AssFiche f, AssFiche? a, {Iterable<AssFiche> pointages = const []}) {
  final pointees = assPiecesPointees(f, pointages);
  return [
    for (final p in assPiecesExigeesPour(f, a))
      if (!pointees.contains(p) && !(p == assPieceBonPec && _t(f['bonPriseEnCharge']).isNotEmpty)) p
  ];
}

/// Le REFUS NOMMÉ d'une facture à la compagnie dont un dossier est « Pièce manquante », ou `null`. [factures] : les factures patients du relevé ; [assureurs] : les fiches des
/// compagnies (celle de chaque facture se lit à son assureur).
RefusFactureCompagnie? assRefusPiecesManquantes(Iterable<AssFiche> factures, Iterable<AssFiche> assureurs, {Iterable<AssFiche> pointages = const []}) {
  final manque = <String>[];
  for (final f in factures) {
    final l = assPiecesManquantes(f, compagnieDe(assureurs, f['assureur']), pointages: pointages);
    if (l.isEmpty) continue;
    manque.add('${f['numero'] ?? f['id']}${_t(f['patient']).isEmpty ? '' : ' (${f['patient']})'} : ${l.map(assLibellePiece).join(', ')}');
  }
  if (manque.isEmpty) return null;
  return RefusFactureCompagnie('PIECE_MANQUANTE', 'Pièce manquante — ${manque.length} dossier(s) ne peuvent pas entrer dans la facture à la compagnie : ${manque.join(' ; ')}.',
      'Pointer les pièces reçues de chaque dossier (« Rejets & contestations › Pièces des dossiers »), puis refaire la facture.');
}

/// POINTER les pièces reçues d'un dossier : la fiche à insérer (un nouveau pointage, jamais une réécriture). Refus : facture inconnue, pièce hors liste.
VerdictFactureCompagnie assPointerPieces(AssFiche? f, Iterable<String> pieces, {required String auteur, required String date, List<EntreeReference>? liste}) {
  if (f == null || f['statut'] == 'archive') return _non('FACTURE_INTROUVABLE', 'Cette facture patient n’existe pas ou est archivée.', 'Choisir un dossier.');
  final connues = {for (final e in (liste ?? assPiecesExigibles)) e.code};
  final inconnues = [for (final p in pieces) if (!connues.contains(p)) p];
  if (inconnues.isNotEmpty) return _non('PIECE_INCONNUE', 'Pièce hors de la liste en vigueur : ${inconnues.join(', ')}.', 'Choisir dans la liste, ou l’ajouter aux Paramètres (« Pièces exigibles d’un dossier »).');
  return VerdictFactureCompagnie.ok({
    'factureNumero': f['numero'],
    'factureId': f['id'],
    'patient': f['patient'],
    'assureur': f['assureur'],
    'pieces': [...pieces],
    'par': auteur,
    'le': date,
    'statut': 'actif',
  });
}

// --- l'échéance, les contacts ----------------------------------------------------------------------------------------------------------------

/// L'ÉCHÉANCE d'une facture à la compagnie : la date de son DÉPÔT (à défaut, de son émission) plus le délai contractuel de la compagnie. Vide sans délai sur la fiche (rien n'est inventé).
String assEcheanceFactureCompagnie(AssFiche mere, AssFiche? assureur) {
  final delai = assDelaiPaiement(assureur);
  if (delai <= 0) return '';
  final base = _jour(mere['deposeeLe']).isNotEmpty ? mere['deposeeLe'] : mere['dateEmission'];
  return assEcheance(base, delai);
}

/// Le COURRIEL d'une relance (décision de l'utilisateur du 10/12/2026) : celui de la FACTURATION de la compagnie, à défaut l'adresse électronique GÉNÉRALE de la fiche (`email`) ; vide
/// sinon. Ni le médecin-conseil ni le responsable comptabilité (retirés de la fiche, valeurs gardées en base) n'en sont le destinataire.
String assCourrielRelance(AssFiche? a) {
  for (final k in const ['facturationEmail', 'email']) {
    if (_t(a?[k]).isNotEmpty) return _t(a![k]);
  }
  return '';
}

/// Le destinataire nommé d'une relance, dans le même ordre que son courriel : le contact facturation, à défaut la personne de contact générale de la compagnie (`contact`).
String assDestinataireRelance(AssFiche? a) {
  for (final k in const ['facturationNom', 'contact']) {
    if (_t(a?[k]).isNotEmpty) return _t(a![k]);
  }
  return '';
}

/// Le code du refus d'une relance sans courriel connu.
const String codeRelanceSansCourriel = 'RELANCE_SANS_COURRIEL';

/// Le REFUS NOMMÉ d'une relance par courriel quand la compagnie n'a ni courriel de facturation ni adresse électronique générale (`null` : un courriel est connu). La lettre imprimée
/// reste possible ; aucune adresse n'est devinée.
({String code, String motif, String geste})? assRefusCourrielRelance(AssFiche? a) => assCourrielRelance(a).isNotEmpty
    ? null
    : (
        code: codeRelanceSansCourriel,
        motif: 'Aucun courriel connu pour cette compagnie (ni celui de la facturation, ni l’adresse électronique générale) : la relance ne part pas par courriel.',
        geste: 'Renseigner le courriel de facturation ou l’adresse électronique de la compagnie (écran Compagnies), ou remettre la lettre imprimée.',
      );

/// L'encours face au PLAFOND de la fiche : la part consommée (0 à 1 et plus), `null` sans plafond ; le comportement réglé (`plafondMode` : `alerte` par défaut, `blocage`).
({double? ratio, bool bloquant}) assPlafondEncours(AssFiche a, double encours) {
  final p = _t(a['plafondGlobal']).isEmpty ? null : _n(a['plafondGlobal']);
  return (ratio: p == null || p <= 0 ? null : encours / p, bloquant: a['plafondMode'] == 'blocage');
}

/// Le texte de la convention qui expire dans [jours] jours au plus (date de fin `conventionFin` de la fiche), ou `null`.
bool assConventionExpireDans(AssFiche a, DateTime auj, int jours) {
  final fin = _jour(a['conventionFin']);
  if (!assDateValide(fin)) return false;
  final j = assJours(iso(auj), assDate(fin));
  return j >= 0 && j <= jours;
}
