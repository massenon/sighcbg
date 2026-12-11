import 'package:flutter/foundation.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;

import '../core/service_parametres.dart' show serviceParametres;
import 'gestes_magasin.dart';
import 'magasin.dart';

/// LA COLLE DU POSTE des dotations, dons & gratuités (Direction, 08/12/2026, `docs/prd/ANALYSE-DOTATIONS-2026-12-08.md`) : lire les fiches et les réglages en vigueur, appeler le
/// domaine (`dot_regles.dart`), écrire ce qu'il rend (fiches, écritures en brouillon équilibrées RG-10, lots et mouvements de stock), journaliser (RG-12). Aucune règle ici ; un refus
/// n'écrit RIEN. Chaque geste rend de quoi le défaire (archivage, RG-14 : jamais de suppression physique).

/// Ce qu'a rendu un geste : le refus nommé, ou la fiche écrite et de quoi défaire.
class ResultatDotation {
  const ResultatDotation({this.refus, this.fiche, this.annuler = _rien, this.message = ''});
  final d.DotRefus? refus;
  final Map<String, Object?>? fiche;
  final VoidCallback annuler;
  final String message;
  bool get ok => refus == null;
}

void _rien() {}

ResultatDotation _non(d.DotRefus r) => ResultatDotation(refus: r);

VoidCallback _tout(List<VoidCallback> l) => () {
      for (final a in l.reversed) {
        a();
      }
    };

String _p(Magasin m, String cle, DateTime date) => '${serviceParametres(m, auteur: () => 'lecture').valeur(cle, d.parametreDateIso(date)) ?? ''}'.trim();

String _ou(String v, String defaut) => v.isEmpty ? defaut : v;

/// Les comptes du circuit, lus EN BASE à la date (graine « proposé, à valider par le comptable »).
d.DotComptes comptesDotations(Magasin m, DateTime date) {
  const g = d.DotComptes();
  return d.DotComptes(
    fondsDedies: _ou(_p(m, d.dotCleCompteFondsDedies, date), g.fondsDedies),
    donsAccordes: _ou(_p(m, d.dotCleCompteDonsAccordes, date), g.donsAccordes),
    banque: _ou(_p(m, d.dotCleCompteBanqueReception, date), g.banque),
    immobilisation: _ou(_p(m, d.dotCleCompteImmobilisation, date), g.immobilisation),
    subventionInvestissement: _ou(_p(m, d.dotCleCompteSubventionInvestissement, date), g.subventionInvestissement),
    achatsDonNature: _ou(_p(m, d.dotCleCompteAchatsDonNature, date), g.achatsDonNature),
    produitDonNature: _ou(_p(m, d.dotCleCompteProduitDonNature, date), g.produitDonNature),
  );
}

/// Le seuil au-delà duquel la Direction approuve (FCFA), lu en base.
num seuilValidationDotation(Magasin m, DateTime date) =>
    num.tryParse(_p(m, d.dotCleSeuilValidationDirection, date)) ?? (d.definitionDeParametre(d.dotCleSeuilValidationDirection)!.defaut as num);

/// Les seuils des enveloppes « à surveiller » des statistiques des dotations (08/12/2026 au soir), lus en base ; à défaut, la graine du registre.
({num epuisementPct, int expirationJours}) seuilsAlerteDotations(Magasin m, DateTime date) => (
      epuisementPct: num.tryParse(_p(m, d.dotCleAlerteEpuisementPct, date)) ?? (d.definitionDeParametre(d.dotCleAlerteEpuisementPct)!.defaut as num),
      expirationJours: int.tryParse(_p(m, d.dotCleAlerteExpirationJours, date)) ?? (d.definitionDeParametre(d.dotCleAlerteExpirationJours)!.defaut as int),
    );

/// La valorisation des dons en nature, lue en base.
String valorisationDonsNature(Magasin m, DateTime date) => _ou(_p(m, d.dotCleValorisationDonsNature, date), d.dotValorisationZero);

/// Le choix MECeF en vigueur pour une prestation offerte (question ouverte ; défaut prudent).
String mecefPrestationOfferte(Magasin m, DateTime date) => _ou(_p(m, d.dotCleMecefPrestationOfferte, date), d.dotMecefNormaliser);

bool peutGeste(Magasin m, String role, String geste) => gestesDuMagasin(m).peut(role, geste);

d.DotRefus _sansGeste(String libelle) => d.DotRefus('DOT_GESTE_RESERVE', 'Ce geste est réservé : « $libelle ».', 'Le demander à un rôle qui le détient (fiche de rôle).');

String _iso(DateTime t) => d.iso(t);

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Donateurs et enveloppes (dotations entrantes)
// ---------------------------------------------------------------------------------------------------------------------------------------------

ResultatDotation enregistrerDonateur(Magasin m, {required String nom, required String categorie, String contact = '', String telephone = '', required String role}) {
  if (!peutGeste(m, role, d.gesteDotationGerer)) return _non(_sansGeste('Gérer les dotations'));
  if (nom.trim().isEmpty) return _non(const d.DotRefus('DOT_DONATEUR_SANS_NOM', 'Un donateur porte un nom.', 'Saisir le nom du donateur ou du partenaire.'));
  final col = m.collection(d.dotColDonateurs);
  if (col.actives.any((x) => '${x['nom']}'.trim().toLowerCase() == nom.trim().toLowerCase())) {
    return _non(d.DotRefus('DOT_DONATEUR_EXISTANT', '« ${nom.trim()} » est déjà au répertoire des donateurs.', 'Le choisir dans la liste.'));
  }
  final x = col.inserer({'nom': nom.trim(), 'categorie': categorie, 'contact': contact.trim(), 'telephone': telephone.trim(), 'statut': 'actif'}, prefixe: 'DNT');
  return ResultatDotation(fiche: x.fiche, annuler: x.annuler);
}

/// ENREGISTRER UN DON ENTRANT : une enveloppe EN ATTENTE de validation (elle ne règle rien et n'entre au stock qu'une fois validée).
ResultatDotation enregistrerDon(
  Magasin m, {
  required String type,
  required String donateurId,
  required String libelle,
  num montant = 0,
  num valeurEstimee = 0,
  required String dateReception,
  String dateExpiration = '',
  List<String> perimetre = const [],
  List<Map<String, Object?>> lignesNature = const [],
  Map<String, Object?>? equipement,
  required String role,
  required DateTime maintenant,
}) {
  if (!peutGeste(m, role, d.gesteDotationGerer)) return _non(_sansGeste('Gérer les dotations'));
  final don = m.collection(d.dotColDonateurs).parId(donateurId);
  if (don == null) return _non(const d.DotRefus('DOT_DONATEUR_ABSENT', 'Un don entrant porte son donateur.', 'Choisir le donateur, ou l’ajouter au répertoire.'));
  if (type == d.dotTypeFinanciere && !(montant > 0)) {
    return _non(const d.DotRefus('DOT_MONTANT_INVALIDE', 'Une dotation financière porte son montant alloué.', 'Saisir le montant (FCFA).'));
  }
  if (type == d.dotTypeEquipement && (equipement == null || '${equipement['designation'] ?? ''}'.trim().isEmpty)) {
    return _non(const d.DotRefus('DOT_EQUIPEMENT_SANS_DESIGNATION', 'Un équipement reçu porte sa désignation.', 'Saisir l’appareil reçu (échographe, lit…).'));
  }
  if (dateExpiration.isNotEmpty && dateExpiration.compareTo(dateReception) < 0) {
    return _non(const d.DotRefus('DOT_EXPIRATION_INVALIDE', 'La date d’expiration précède la date de réception.', 'Corriger l’une des deux dates.'));
  }
  final col = m.collection(d.dotColEnveloppes);
  final numero = d.dotNumeroSuivant('ENV', dateReception, col.toutes);
  final x = col.inserer({
    'numero': numero,
    'type': type,
    'donateurId': donateurId,
    'donateur': don['nom'],
    'categorieDonateur': don['categorie'],
    'libelle': libelle.trim(),
    if (type == d.dotTypeFinanciere) 'montant': montant,
    if (valeurEstimee > 0) 'valeurEstimee': valeurEstimee,
    'dateReception': dateReception,
    if (dateExpiration.isNotEmpty) 'dateExpiration': dateExpiration,
    'perimetre': perimetre,
    if (lignesNature.isNotEmpty) 'lignesNature': lignesNature,
    if (equipement != null) 'equipement': equipement,
    'validee': false,
    'statutEnveloppe': 'ouverte',
    'enregistrePar': m.utilisateur,
    'enregistreLe': maintenant.toIso8601String(),
    'statut': 'actif',
  }, prefixe: 'ENV');
  m.journaliser('Dotation : don entrant enregistré', 'M8', 'Dotation', numero, null, {'donateur': don['nom'], 'type': d.dotLibelle(d.dotTypes, type), if (montant > 0) 'montant': montant});
  return ResultatDotation(fiche: x.fiche, annuler: x.annuler);
}

/// Le type de versement « Dotation / Fonds social » (créé à la première validation) : une collection VIDE retombe sur les valeurs d'attente ; on les écrit d'abord pour ne rien retirer.
List<VoidCallback> _assurerTypeVersement(Magasin m, d.DotComptes comptes) {
  final out = <VoidCallback>[];
  final types = m.collection(d.colTypesVersement);
  if (types.toutes.isEmpty) {
    for (final t in d.typesVersementSemence()) {
      types.ajouterSansJournal(t);
    }
  }
  if (!types.toutes.any((t) => t['code'] == d.dotCodeTypeVersement)) {
    out.add(types.inserer({
      'code': d.dotCodeTypeVersement,
      'libelle': d.dotLibelleTypeVersement,
      'compteTresorerie': comptes.fondsDedies,
      'referenceExigee': false,
      'actif': true,
      'ordre': 90,
      'aConfirmer': false,
      'source': 'Dotations & action sociale : chaque modalité est une enveloppe, à son compte (adopté par la Direction, à contresigner par le comptable).',
    }, prefixe: 'TVD').annuler);
  } else {
    final t = types.toutes.firstWhere((t) => t['code'] == d.dotCodeTypeVersement);
    if (t['actif'] == false || t['statut'] == 'archive') out.add(types.mettreAJour(t['id'], {'actif': true}));
  }
  final mods = m.collection(d.colModalitesVersement);
  if (mods.toutes.isEmpty) {
    for (final x in d.modalitesVersementSemence()) {
      mods.ajouterSansJournal(x);
    }
  }
  return out;
}

/// VALIDER une enveloppe : la réception s'écrit (brouillon), l'enveloppe financière devient une MODALITÉ du versement « Dotation / Fonds social » (à son compte), l'équipement
/// devient une fiche d'immobilisation (mention « Don de … — inaliénable »).
ResultatDotation validerEnveloppe(Magasin m, String id, {required String role, required DateTime maintenant}) {
  if (!peutGeste(m, role, d.gesteDotationGerer)) return _non(_sansGeste('Gérer les dotations'));
  final col = m.collection(d.dotColEnveloppes);
  final env = col.parId(id);
  if (env == null) return _non(const d.DotRefus('DOT_ENVELOPPE_INTROUVABLE', 'Enveloppe introuvable.', 'Rafraîchir la liste.'));
  if (env['validee'] == true) return _non(d.DotRefus('DOT_DEJA_VALIDEE', 'L’enveloppe ${env['numero']} est déjà validée.', 'Rien à faire.'));
  final jour = _iso(maintenant);
  final comptes = comptesDotations(m, maintenant);
  final ecrs = d.dotEcritureReception(env, jour: jour, numero: d.dotNumeroSuivant('DOT', jour, m.collection('ecritures').toutes), comptes: comptes, valorisation: valorisationDonsNature(m, maintenant));
  final des = d.cpaRefusEquilibreAuto(ecrs, origine: 'Écriture de réception d’une dotation');
  if (des != null) return _non(d.DotRefus(des.code, des.motif, des.geste));
  final annulations = <VoidCallback>[];
  for (final e in ecrs) {
    annulations.add(m.collection('ecritures').inserer(e, prefixe: 'ECR').annuler);
  }
  final patch = <String, Object?>{'validee': true, 'valideePar': m.utilisateur, 'valideeLe': maintenant.toIso8601String(), if (ecrs.isNotEmpty) 'ecritureNumero': ecrs.first['numero']};
  if (env['type'] == d.dotTypeFinanciere) {
    annulations.addAll(_assurerTypeVersement(m, comptes));
    final compte = d.dotCompteImputation(env, comptes);
    final mod = m.collection(d.colModalitesVersement).inserer({
      'type': d.dotCodeTypeVersement,
      'libelle': '${env['numero']} — ${env['donateur']}',
      'compteTresorerie': compte,
      'actif': true,
      'enveloppeId': env['id'],
      'aConfirmer': false,
    }, prefixe: 'MVD');
    annulations.add(mod.annuler);
    patch['modaliteId'] = mod.fiche['id'];
    patch['compteImputation'] = compte;
  }
  if (env['type'] == d.dotTypeEquipement) {
    final eq = (env['equipement'] as Map?)?.cast<String, Object?>() ?? const {};
    final imm = m.collection('immobilisations').inserer({
      // La référence de la fiche est celle de la pièce d'origine (le numéro du don) : aucun préfixe écrit ici.
      'reference': env['numero'],
      'designation': eq['designation'] ?? env['libelle'],
      'categorie': 'Matériel médical',
      'dateAcquisition': env['dateReception'],
      'valeurAcquisition': env['valeurEstimee'] ?? 0,
      'dureeAmortissement': '5',
      'etat': 'En service',
      'compte': comptes.immobilisation,
      if ('${eq['service'] ?? ''}'.isNotEmpty) 'service': eq['service'],
      if ('${eq['numeroSerie'] ?? ''}'.isNotEmpty) 'numeroSerie': eq['numeroSerie'],
      'mention': 'Don de ${env['donateur']} — inaliénable',
      'origine': 'don',
      'enveloppeId': env['id'],
    }, prefixe: 'IMM');
    annulations.add(imm.annuler);
    patch['immobilisationId'] = imm.fiche['id'];
  }
  annulations.add(col.mettreAJour(id, patch, journaliser: false));
  m.journaliser('Dotation : enveloppe validée', 'M8', 'Dotation', '${env['numero']}', {'validee': false}, {
    'validee': true,
    if (ecrs.isNotEmpty) 'écriture': ecrs.first['numero'],
    if (patch['modaliteId'] != null) 'caisse': 'versement « ${d.dotLibelleTypeVersement} »',
    if (patch['immobilisationId'] != null) 'immobilisation': patch['immobilisationId'],
  });
  return ResultatDotation(fiche: col.parId(id), annuler: _tout(annulations));
}

/// CLÔTURER une enveloppe : plus rien ne s'y impute ; sa modalité de caisse est retirée (désactivée, jamais supprimée). Le reliquat reste lisible ; son sort comptable
/// (restitution au donateur ou reprise en produit) attend la décision du comptable : rien n'est écrit.
ResultatDotation cloturerEnveloppe(Magasin m, String id, {required String motif, required String role, required DateTime maintenant}) {
  if (!peutGeste(m, role, d.gesteDotationGerer)) return _non(_sansGeste('Gérer les dotations'));
  if (motif.trim().isEmpty) return _non(const d.DotRefus('DOT_MOTIF_CLOTURE_ABSENT', 'Une clôture porte son motif.', 'Écrire pourquoi l’enveloppe est clôturée.'));
  final col = m.collection(d.dotColEnveloppes);
  final env = col.parId(id);
  if (env == null || env['statutEnveloppe'] == d.dotEnvCloturee) return _non(const d.DotRefus('DOT_ENVELOPPE_CLOTUREE', 'L’enveloppe est déjà clôturée.', 'Rien à faire.'));
  final reliquat = env['type'] == d.dotTypeFinanciere ? d.dotSolde(env, m.collection(d.colVersements).toutes) : 0.0;
  final annulations = <VoidCallback>[
    col.mettreAJour(id, {'statutEnveloppe': d.dotEnvCloturee, 'motifCloture': motif.trim(), 'clotureePar': m.utilisateur, 'clotureeLe': maintenant.toIso8601String(), 'reliquatCloture': reliquat}, journaliser: false),
  ];
  final mod = '${env['modaliteId'] ?? ''}';
  if (mod.isNotEmpty && m.collection(d.colModalitesVersement).parId(mod) != null) annulations.add(m.collection(d.colModalitesVersement).mettreAJour(mod, {'actif': false}));
  m.journaliser('Dotation : enveloppe clôturée', 'M8', 'Dotation', '${env['numero']}', null, {'motif': motif.trim(), 'reliquat': reliquat});
  return ResultatDotation(fiche: col.parId(id), annuler: _tout(annulations));
}

/// INTÉGRER un don en nature au stock de la pharmacie (UC 1, étape 2) : lots « don », coût d'achat 0, mouvements d'entrée ; écriture seulement si la valorisation est « valeur estimée ».
ResultatDotation integrerDonEnStock(Magasin m, String id, {required List<Map<String, Object?>> lignes, required String role, required DateTime maintenant}) {
  if (!peutGeste(m, role, d.gesteDotationStock)) return _non(_sansGeste('Intégrer un don en stock et remettre un médicament donné'));
  final col = m.collection(d.dotColEnveloppes);
  final env = col.parId(id);
  if (env == null) return _non(const d.DotRefus('DOT_ENVELOPPE_INTROUVABLE', 'Don introuvable.', 'Rafraîchir la liste.'));
  if (env['validee'] != true) return _non(d.DotRefus('DOT_ENVELOPPE_NON_VALIDEE', 'Le don ${env['numero']} attend sa validation : rien n’entre au stock avant.', 'Faire valider le don (geste « Gérer les dotations »).'));
  final d.DotStock r;
  try {
    r = d.dotEntreeDonStock(
        enveloppe: env, lignes: lignes, produits: m.collection('produits').actives, mouvementsExistants: m.collection('mouvements').toutes, instant: maintenant.toIso8601String(), utilisateur: m.utilisateur);
  } on d.DotRefus catch (e) {
    return _non(e);
  }
  final annulations = <VoidCallback>[];
  for (final l in r.lots) {
    annulations.add(m.collection('lots').inserer(l, prefixe: 'LOT').annuler);
  }
  for (final p in r.produits.entries) {
    annulations.add(m.collection('produits').mettreAJour(p.key, p.value, journaliser: false));
  }
  for (final mv in r.mouvements) {
    annulations.add(m.collection('mouvements').inserer(mv, prefixe: 'MVT').annuler);
  }
  annulations.add(col.mettreAJour(id, {'integreAuStock': true, 'integreLe': maintenant.toIso8601String(), 'integrePar': m.utilisateur, 'lignesNature': lignes, if (r.valeurEstimee != null) 'valeurEstimee': r.valeurEstimee}, journaliser: false));
  m.journaliser('Dotation : don en nature entré au stock', 'M6', 'Lot', '${env['numero']}', null, {'lots': r.lots.length, 'valeurEstimee': r.valeurEstimee ?? 'non calculable', 'valorisation': valorisationDonsNature(m, maintenant)});
  return ResultatDotation(fiche: col.parId(id), annuler: _tout(annulations), message: '${r.lots.length} lot(s) « don » entré(s) au stock de la pharmacie.');
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Prises en charge sociales, campagnes, remise gratuite (dotations sortantes)
// ---------------------------------------------------------------------------------------------------------------------------------------------

ResultatDotation demanderPriseEnCharge(Magasin m, Map<String, Object?> saisie, {required DateTime maintenant}) {
  final jour = _iso(maintenant);
  final env = m.collection(d.dotColEnveloppes).parId(saisie['enveloppeId']);
  final pat = m.collection('patients').parId(saisie['patientId']);
  final v = {
    ...saisie,
    if (pat != null) 'patient': pat['nomComplet'] ?? '${pat['nom'] ?? ''} ${pat['prenom'] ?? pat['prenoms'] ?? ''}'.trim(),
    if (pat != null) 'patientCode': pat['code'] ?? pat['codePatient'] ?? saisie['patientCode'],
  };
  try {
    d.dotControlerDemande(v, enveloppe: env, jour: jour, versements: m.collection(d.colVersements).toutes);
  } on d.DotRefus catch (e) {
    return _non(e);
  }
  final col = m.collection(d.dotColPrisesEnCharge);
  final numero = d.dotNumeroSuivant('PCS', jour, col.toutes);
  final x = col.inserer({
    ...v,
    'numero': numero,
    'date': jour,
    'enveloppeNumero': env?['numero'],
    'donateur': env?['donateur'],
    'statutPec': d.dotPecDemandee,
    'demandeur': m.utilisateur,
    'statut': 'actif',
  }, prefixe: 'PCS');
  m.journaliser('Prise en charge sociale : demande', 'M8', 'PriseEnChargeSociale', numero, null, {'patient': v['patient'], 'motif': d.dotLibelle(d.dotMotifs, v['motif']), 'montant': v['montantEstime'], 'taux': v['taux']});
  return ResultatDotation(fiche: x.fiche, annuler: x.annuler);
}

ResultatDotation deciderPriseEnCharge(Magasin m, String id, {required bool approuver, String motif = '', required String role, required DateTime maintenant}) {
  final col = m.collection(d.dotColPrisesEnCharge);
  final pec = col.parId(id);
  if (pec == null) return _non(const d.DotRefus('DOT_PEC_INTROUVABLE', 'Prise en charge introuvable.', 'Rafraîchir la liste.'));
  final Map<String, Object?> patch;
  try {
    patch = approuver
        ? d.dotApprouver(pec, peutAccorder: peutGeste(m, role, d.gesteDotationAccorder), seuil: seuilValidationDotation(m, maintenant), auteur: m.utilisateur, date: _iso(maintenant))
        : d.dotRejeter(pec, motif: motif, auteur: m.utilisateur, date: _iso(maintenant));
  } on d.DotRefus catch (e) {
    return _non(e);
  }
  final annuler = col.mettreAJour(id, patch, journaliser: false);
  m.journaliser(approuver ? 'Prise en charge sociale : approuvée' : 'Prise en charge sociale : rejetée', 'M8', 'PriseEnChargeSociale', '${pec['numero']}', {'statut': pec['statutPec']}, patch);
  return ResultatDotation(fiche: col.parId(id), annuler: annuler);
}

ResultatDotation cloturerPriseEnCharge(Magasin m, String id, {required DateTime maintenant}) {
  final col = m.collection(d.dotColPrisesEnCharge);
  final pec = col.parId(id);
  if (pec == null || pec['statutPec'] != d.dotPecApprouvee) {
    return _non(const d.DotRefus('DOT_PEC_NON_APPROUVEE', 'Seule une prise en charge approuvée se clôture.', 'Rejeter une demande non approuvée.'));
  }
  final annuler = col.mettreAJour(id, {'statutPec': d.dotPecCloturee, 'clotureePar': m.utilisateur, 'clotureeLe': _iso(maintenant)}, journaliser: false);
  m.journaliser('Prise en charge sociale : clôturée', 'M8', 'PriseEnChargeSociale', '${pec['numero']}', null, null);
  return ResultatDotation(fiche: col.parId(id), annuler: annuler);
}

ResultatDotation ouvrirCampagne(Magasin m, {required String libelle, required String enveloppeId, required String dateDebut, required String dateFin, List<String> perimetre = const [], required DateTime maintenant}) {
  if (libelle.trim().isEmpty) return _non(const d.DotRefus('DOT_CAMPAGNE_SANS_LIBELLE', 'Une campagne porte son intitulé.', 'Saisir l’intitulé (par exemple « Journée de dépistage »).'));
  if (dateFin.compareTo(dateDebut) < 0) return _non(const d.DotRefus('DOT_CAMPAGNE_DATES', 'La fin de la campagne précède son début.', 'Corriger les dates.'));
  final env = m.collection(d.dotColEnveloppes).parId(enveloppeId);
  final r = d.dotRefusImputation(env == null || env['type'] == d.dotTypeFinanciere ? env : {...env, 'type': d.dotTypeFinanciere, 'montant': 1}, 1,
      jour: dateDebut, versements: env?['type'] == d.dotTypeFinanciere ? m.collection(d.colVersements).toutes : const []);
  if (r != null) return _non(r);
  final col = m.collection(d.dotColCampagnes);
  final numero = d.dotNumeroSuivant('CAMP', dateDebut, col.toutes);
  final x = col.inserer({
    'numero': numero,
    'libelle': libelle.trim(),
    'enveloppeId': enveloppeId,
    'enveloppeNumero': env!['numero'],
    'donateur': env['donateur'],
    'dateDebut': dateDebut,
    'dateFin': dateFin,
    'perimetre': perimetre,
    'statutCampagne': 'ouverte',
    'ouvertePar': m.utilisateur,
    'statut': 'actif',
  }, prefixe: 'CMP');
  m.journaliser('Campagne gratuite : ouverte', 'M8', 'Campagne', numero, null, {'intitulé': libelle.trim(), 'du': dateDebut, 'au': dateFin});
  return ResultatDotation(fiche: x.fiche, annuler: x.annuler);
}

ResultatDotation cloturerCampagne(Magasin m, String id, {required String role, required DateTime maintenant}) {
  if (!peutGeste(m, role, d.gesteDotationAccorder)) return _non(_sansGeste('Accorder une prise en charge sociale'));
  final col = m.collection(d.dotColCampagnes);
  final c = col.parId(id);
  if (c == null || c['statutCampagne'] == 'cloturee') return _non(const d.DotRefus('DOT_CAMPAGNE_CLOTUREE', 'La campagne est déjà clôturée.', 'Rien à faire.'));
  final annuler = col.mettreAJour(id, {'statutCampagne': 'cloturee', 'clotureePar': m.utilisateur, 'clotureeLe': _iso(maintenant)}, journaliser: false);
  m.journaliser('Campagne gratuite : clôturée', 'M8', 'Campagne', '${c['numero']}', null, null);
  return ResultatDotation(fiche: col.parId(id), annuler: annuler);
}

/// REMETTRE gratuitement un médicament donné à un bénéficiaire (prise en charge approuvée [pecId], ou campagne ouverte [campagneId]).
ResultatDotation remettreDon(Magasin m, {String? pecId, String? campagneId, required String produitId, required num quantite, String patientCode = '', String beneficiaire = '', required String role, required DateTime maintenant}) {
  if (!peutGeste(m, role, d.gesteDotationStock)) return _non(_sansGeste('Intégrer un don en stock et remettre un médicament donné'));
  final pec = pecId == null ? null : m.collection(d.dotColPrisesEnCharge).parId(pecId);
  final camp = campagneId == null ? null : d.dotCampagneOuverte(m.collection(d.dotColCampagnes).parId(campagneId)?['enveloppeId'], m.collection(d.dotColCampagnes).actives, _iso(maintenant));
  final justif = pec != null && pec['statutPec'] == d.dotPecApprouvee ? '${pec['numero']}' : (camp != null ? '${camp['numero']}' : '');
  final d.DotStock r;
  try {
    r = d.dotSortieDonPatient(
        produitId: produitId,
        quantite: quantite,
        produits: m.collection('produits').actives,
        lots: m.collection('lots').actives,
        mouvementsExistants: m.collection('mouvements').toutes,
        beneficiaire: pec != null ? '${pec['patient']}' : beneficiaire,
        justificatif: justif,
        instant: maintenant.toIso8601String(),
        utilisateur: m.utilisateur,
        patientCode: pec != null ? '${pec['patientCode'] ?? ''}' : patientCode);
  } on d.DotRefus catch (e) {
    return _non(e);
  }
  final annulations = <VoidCallback>[];
  for (final l in r.lotsPatch.entries) {
    annulations.add(m.collection('lots').mettreAJour(l.key, l.value, journaliser: false));
  }
  for (final p in r.produits.entries) {
    annulations.add(m.collection('produits').mettreAJour(p.key, p.value, journaliser: false));
  }
  for (final mv in r.mouvements) {
    annulations.add(m.collection('mouvements').inserer(mv, prefixe: 'MVT').annuler);
  }
  m.journaliser('Don remis gratuitement à un bénéficiaire', 'M6', 'Mouvement', justif, null, {'produit': r.mouvements.first['produit'], 'quantité': quantite, 'bénéficiaire': r.mouvements.first['destination']});
  return ResultatDotation(annuler: _tout(annulations), message: '${r.mouvements.length} lot(s) donné(s) servi(s).');
}

/// La case « indigent / bénéficiaire d'un don » de la fiche patient (badge du dossier), avec le numéro du bon social ou le code de campagne.
ResultatDotation marquerIndigent(Magasin m, String patientId, {required bool indigent, String reference = '', required DateTime maintenant}) {
  final col = m.collection('patients');
  final p = col.parId(patientId);
  if (p == null) return _non(const d.DotRefus('DOT_PATIENT_ABSENT', 'Patient introuvable.', 'Choisir le patient.'));
  final annuler = col.mettreAJour(patientId, {'indigent': indigent, 'bonSocial': reference.trim(), 'indigentDepuis': indigent ? _iso(maintenant) : null});
  return ResultatDotation(fiche: col.parId(patientId), annuler: annuler);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Passerelles : caisse et comptoir
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// LE CONTRÔLE DE CAISSE : appelé par l'encaissement AVANT toute écriture quand un versement « Dotation / Fonds social » est saisi. `null` : rien à redire.
d.DotRefus? refusDotationCaisse(Magasin m, Map<String, Object?> facture, List<d.VersementSaisi> saisis, String jour) {
  if (!saisis.any((s) => s.type == d.dotCodeTypeVersement)) return null;
  return d.dotControlerVersementsCaisse(
    facture: facture,
    saisis: [for (final s in saisis) (type: s.type, montant: s.montant, modalite: s.modalite)],
    enveloppes: m.collection(d.dotColEnveloppes).toutes,
    versements: m.collection(d.colVersements).toutes,
    pecs: m.collection(d.dotColPrisesEnCharge).actives,
    campagnes: m.collection(d.dotColCampagnes).actives,
    jour: jour,
  );
}
