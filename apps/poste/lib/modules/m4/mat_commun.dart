import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m5/dem_commun.dart' show dateDe, dateHeureDe, vrai;
import '../m2/praticiens_commun.dart' show praticiens, qualitePraticien, praticienEstMedecin, libelleDePraticien;
import '../../core/plages_codes.dart';
import '../m10/rhc_assurance_service.dart' show AssurancePersonnelPoste;
import '../m3/hos_etat_lits_vue.dart' show refusLitNonDisponible;
import '../m1/patients.dart' show creerDossierPatientVolee;
import '../../core/donnees_navigation.dart' show DonneesNavigation;
import '../m6/v2_commun.dart' show ecrireCorrectifs, ecrireMouvements;

/// Éléments communs aux écrans de la maternité (M4) — la copie des fonctions d'aide de `m4-maternite.js` : patientes, sages-femmes, rattachement d'une
/// fiche à son dossier patient, cellules de tableau, impression d'un état.

const String matPoliceMono = 'LiberationMono';

List<Fiche> matPatients(Magasin m) => m.collection('patients').actives;

/// `femmes()` : les patientes de sexe féminin, triées par code (`C.sortBy(…, 'code')`, tri français numérique).
List<Fiche> matFemmes(Magasin m) =>
    trierPar([for (final p in matPatients(m)) if (p['sexe'] == 'F') p], (p) => p['code']);

List<OptionChamp> matOptionsFemmes(Magasin m) => [
      for (final p in matFemmes(m)) OptionChamp('${p['code']}', '${p['code']} — ${p['nom']} ${p['prenom']}')
    ];

/// « CRÉER SON DOSSIER » (Direction, 08/12/2026) : au bas de toute liste de la maternité où l'on choisit la parturiente, la mère ou la patiente, quand elle n'y est pas.
/// Ouvre la création du dossier patient (mêmes règles que « Ouvrir un dossier patient », sexe féminin prérempli, doublons probables refusés) puis la CHOISIT dans le
/// formulaire en cours, sans perdre la saisie. Présente pour l'agent qui écrit à l'écran de la maternité (le formulaire n'existe que pour lui), absente sinon.
final CreationVolee matCreationPatiente = CreationVolee(
    libelle: 'Créer son dossier',
    // Décision du 09/12/2026 : le droit vient de la surcouche des droits (`DonneesNavigation.droitCreationPatientMaternite`, matrice en force) ; sans matrice branchée (essai nu),
    // le droit d'écrire sur l'écran courant.
    visible: (ctx) {
      final c = ContexteEcran.maybeOf(ctx);
      if (c == null) return false;
      final mat = c.donnees?.matrice;
      return mat == null ? c.droit.editer : mat.peutEditer(c.role, DonneesNavigation.droitCreationPatientMaternite);
    },
    creer: (ctx) async {
      final p = await creerDossierPatientVolee(ctx, sexe: 'F');
      return p == null ? null : OptionChamp('${p['code']}', '${p['code']} — ${p['nom']} ${p['prenom']}');
    });

List<OptionChamp> matOptionsPatients(Magasin m) => [
      for (final p in trierPar(matPatients(m), (p) => p['code']))
        OptionChamp('${p['code']}', '${p['code']} — ${p['nom']} ${p['prenom']}')
    ];

/// LES PRATICIENS DE LA MATERNITÉ (Direction, 07/12/2026) : la lecture UNIQUE du parcours patient (`praticiens()` : soignants habilités et agents actifs du personnel, sans
/// doublon), d'où sont retirés les agents SORTIS (départ clôturé : `statutEmploi` « sorti » ou date de sortie écrite) — un agent sorti n'est jamais proposé. [personnelDabord] :
/// la fiche d'agent l'emporte (listes qui écrivent le NOM du praticien).
List<Fiche> matPraticiens(Magasin m, {bool personnelDabord = true}) {
  final personnel = m.collection('personnel');
  bool sorti(Fiche p) {
    final id = '${p['personnelId'] ?? (p['origine'] == 'personnel' ? p['id'] : '')}';
    final a = id.isEmpty ? null : personnel.parId(id);
    return a != null && (a['statutEmploi'] == 'sorti' || '${a['dateSortie'] ?? ''}'.trim().isNotEmpty);
  }

  return [for (final p in praticiens(m, personnelDabord: personnelDabord)) if (!sorti(p)) p];
}

/// La qualité « sage-femme » d'un praticien (fonction de l'agent ou qualité du soignant).
bool matEstSageFemme(Fiche p) => normaliser(qualitePraticien(p)).replaceAll(RegExp(r'[\s_-]'), '').contains('sagefemme');

/// `sagesFemmes()` : sages-femmes et médecins (lecture unique des praticiens, sans agent sorti), dans l'ordre de la lecture. La valeur est le NOM (les fiches l'écrivent).
List<OptionChamp> matSagesFemmes(Magasin m) => [
      for (final p in matPraticiens(m))
        if (matEstSageFemme(p) || praticienEstMedecin(p)) OptionChamp('${p['nomComplet']}', libelleDePraticien(p))
    ];

/// Les MÉDECINS seulement (médecin constatant d'un décès, signataire d'un certificat) : la sage-femme et l'infirmier n'y figurent pas.
List<OptionChamp> matMedecins(Magasin m) => [
      for (final p in matPraticiens(m))
        if (praticienEstMedecin(p)) OptionChamp('${p['nomComplet']}', libelleDePraticien(p))
    ];

/// Le praticien nommé [nom] est-il médecin ? (lecture unique, agents sortis compris : la règle juge la qualité, l'option ne propose déjà que les actifs).
bool matEstMedecinNomme(Magasin m, Object? nom) =>
    praticiens(m, personnelDabord: true).any((p) => '${p['nomComplet']}' == '$nom' && '$nom'.isNotEmpty && praticienEstMedecin(p));

/// `rattacher(v, source)` : le code patient devient identifiant et nom.
Fiche matRattacher(Fiche v, Iterable<Fiche> source, {String code = 'patientCode', String id = 'patientId', String nom = 'patient'}) {
  for (final p in source) {
    if (p['code'] == v[code]) {
      v[id] = p['id'];
      v[nom] = '${p['nom']} ${p['prenom']}';
      break;
    }
  }
  return v;
}

Fiche? matPatientDe(Magasin m, Object? code) {
  for (final p in matPatients(m)) {
    if (p['code'] == code) return p;
  }
  return null;
}

// ---- Cellules ------------------------------------------------------------------------------------------------------------------------------

TonSigh matTon(String t) => switch (t) {
      'danger' => TonSigh.danger,
      'warning' => TonSigh.attention,
      'success' => TonSigh.succes,
      'info' => TonSigh.info,
      'navy' => TonSigh.navy,
      _ => TonSigh.neutre,
    };

Widget matRef(Object? ref) => Text('${ref ?? ''}', style: const TextStyle(fontFamily: matPoliceMono, fontSize: 12, color: JetonsShell.slate900));

/// Nom en gras léger et code en police fixe dessous (`el('p.truncate.text-sm.font-medium')` + `el('p.font-mono.text-xs.text-slate-400')`).
Widget matCelPatient(String nom, String sous, {bool mono = true}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(nom,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: JetonsShell.slate800, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500)),
          Text(sous,
              style: TextStyle(
                  fontFamily: mono ? matPoliceMono : null, color: JetonsShell.slate400, fontSize: 12, height: 16 / 12)),
        ]);

Widget matMuet(String t) => Text(t, style: const TextStyle(color: JetonsShell.slate400, fontSize: 12, height: 16 / 12));

Widget matBadges(List<(String, TonSigh)> l) =>
    Wrap(spacing: 4, runSpacing: 4, children: [for (final b in l) BadgeSigh(b.$1, ton: b.$2)]);

/// `C.dateFR(r.dateHeure)` en heure LOCALE du poste.
String matDateFR(Object? v) {
  final d = dateDe(v);
  return d == null ? '' : dateFR(d);
}

String matDateHeure(Object? v) => dateHeureDe(v);

int matMs(Object? v) => dateDe(v)?.millisecondsSinceEpoch ?? 0;

/// `C.pct(x)` : un pourcentage à une décimale, 0 si le dénominateur est vide.
String matPct(int n, int total) => pourcent(total > 0 ? n / total * 100 : 0);

String matNombre(num n) => nombre(n);

bool matVrai(Object? v) => vrai(v);

// ---- Date et heure : le champ `datetime-local` de la maquette devient une date et une heure ----------------------------------------------

/// `datetime-local` n'existe pas dans le kit du poste : la date et l'heure se saisissent dans deux champs voisins et s'enregistrent ensemble
/// (« AAAA-MM-JJThh:mm », heure locale, comme le champ HTML — écart E405).
List<ChampDef> matChampsDateHeure(String nom, String libelle, {bool requis = true}) => [
      ChampDef(nom: '${nom}Date', libelle: libelle, type: TypeChamp.date, requis: requis),
      ChampDef(
          nom: '${nom}Heure',
          libelle: 'Heure',
          indicatif: 'hh:mm',
          requis: requis,
          valider: (v, _) => RegExp(r'^([01]?\d|2[0-3]):[0-5]\d$').hasMatch('$v'.trim()) ? null : 'Heure attendue : hh:mm.'),
    ];

/// Valeurs du formulaire d'une fiche existante : la date-heure stockée est scindée en date et heure locales.
Map<String, Object?> matValeursEdition(Fiche f, List<String> champsDateHeure) {
  final v = <String, Object?>{for (final e in f.entries) e.key: e.value is num ? '${e.value}' : e.value};
  for (final n in champsDateHeure) {
    final d = dateDe(f[n]);
    v['${n}Date'] = d == null ? '' : iso(d);
    v['${n}Heure'] = d == null ? '' : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }
  return v;
}

/// Recompose « AAAA-MM-JJThh:mm » depuis les deux champs (et retire les deux champs de la fiche).
void matRecomposerDateHeure(Map<String, Object?> v, String nom) {
  final d = '${v.remove('${nom}Date') ?? ''}';
  final h = '${v.remove('${nom}Heure') ?? ''}'.trim().padLeft(5, '0');
  v[nom] = d.isEmpty ? null : '${d}T$h';
}

/// Retire les valeurs `null` (les champs nuls ne sont pas écrits au magasin, comme le jeu de la maquette).
Fiche matSansNuls(Fiche f) => {
      for (final e in f.entries)
        if (e.value != null) e.key: e.value
    };

// ---- Impression ------------------------------------------------------------------------------------------------------------------------------

/// `P.etat({titre, sousTitre, filigrane, cartouche, contenu, signatures})` : l'état A4 à en-tête officiel.
void matImprimer(BuildContext ctx,
    {required String titre,
    String? sousTitre,
    String? filigrane,
    List<(String, String)> cartouche = const [],
    List<BlocPiece> blocs = const [],
    List<Signature> signatures = const [],
    bool paysage = false,
    bool lieuDate = true}) {
  final c = ContexteEcran.of(ctx);
  afficherApercu(
      ctx,
      PieceA4(
          titre: titre,
          sousTitre: sousTitre,
          filigrane: filigrane,
          cartouche: cartouche,
          blocs: blocs,
          signatures: signatures,
          paysage: paysage,
          lieuDate: lieuDate,
          reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
          utilisateur: acteur(c).nom,
          edite: c.aujourdhui));
}

/// Tableau « Rubrique / Information » des états de la maternité (`P.tableau([{label:'Rubrique',key:'k'},{label:'Information',key:'v'}], …)`).
BlocPiece matBlocRubriques(List<(String, String)> lignes, {String libelleValeur = 'Information'}) => BlocTableau(TableauEtat(colonnes: [
      ColonneEtat(libelle: 'Rubrique', valeur: (l) => l['k']),
      ColonneEtat(libelle: libelleValeur, valeur: (l) => l['v']),
    ], lignes: [
      for (final l in lignes) {'k': l.$1, 'v': l.$2}
    ]));

String matOuiNon(Object? v) => matVrai(v) ? 'Oui' : 'Non';

String matOuTiret(Object? v) => v == null || v == '' ? '—' : '$v';

/// Une note de la maquette (`K.note`) : balises retirées.
Widget matNote(String texte, {TonSigh ton = TonSigh.info, IconData? icone}) =>
    NoteSigh(sansBalises(texte), ton: ton, icone: icone ?? Icons.info_outline);

/// Titre du tiroir de `K.crud` : `nomComplet || designation || libelle || patient || code || reference || numero || 'Détail'`.
String matTitreDetail(Fiche r) {
  for (final k in const ['nomComplet', 'designation', 'libelle', 'patient', 'code', 'reference', 'numero']) {
    final v = r[k];
    if (v != null && v != '' && v != false && v != 0) return '$v';
  }
  return 'Détail';
}

String matSousTitreDetail(Fiche r) {
  for (final k in const ['code', 'reference', 'numero']) {
    final v = r[k];
    if (v != null && v != '' && v != false && v != 0) return '$v';
  }
  return '';
}

/// `U.alerter(…)` : l'alerte de sécurité clinique suit le message de création (posée une fois la modale refermée, jamais dans la même image).
void matAlerteDiffere(BuildContext ctx, String message) {
  Future<void>.delayed(const Duration(milliseconds: 600), () {
    if (ctx.mounted) ToastsSigh.afficher(ctx, message, type: TypeToast.attention);
  });
}

// ---- Passerelles de la maternité (Direction, 07/12/2026) ------------------------------------------------------------------------------------

/// Les lits LIBRES et DISPONIBLES où admettre une parturiente : ceux d'une chambre de la maternité (lue sur la carte des chambres de la clinique) ; si la carte n'en nomme
/// aucune, tous les lits libres (la clinique n'a pas de chambre dédiée).
List<OptionChamp> matOptionsLitsMaternite(Magasin m) {
  final adm = m.collection('admissions').actives;
  final libres = [for (final l in hosTousLits()) if (hosLitOccupePar(l.label, adm) == null && refusLitNonDisponible(m, l.label) == null) l];
  final mat = [for (final l in libres) if (matLitDeMaternite(aile: l.chambre.aile)) l];
  return [for (final l in (mat.isNotEmpty ? mat : libres)) OptionChamp(l.label, '${l.label} — ${l.chambre.aile}')];
}

/// INT-MAT-01 : ADMETTRE la patiente en maternité sur le lit [lit] : un séjour ordinaire (registre des admissions), au service maternité. Rend l'admission et l'annulation,
/// ou le refus nommé (texte).
({Fiche? admission, String? refus, VoidCallback? annuler}) matAdmettre(ContexteEcran c, Fiche? patiente, String lit, {String motif = 'Parturiente — salle de travail', String medecin = ''}) {
  final m = c.magasin;
  final col = m.collection('admissions');
  final r = matAdmissionParturiente(patiente: patiente, lit: lit, maintenant: c.aujourdhui, admissionsActives: col.actives, motif: motif, medecin: medecin);
  if (r.refus != null) return (admission: null, refus: '${r.refus!.motif} ${r.refus!.geste} (${r.refus!.code})', annuler: null);
  final refusLit = hosRefusAdmission(lit, null, col.actives) ?? refusLitNonDisponible(m, lit);
  if (refusLit != null) return (admission: null, refus: refusLit, annuler: null);
  final fiche = hosConstruireAdmission(r.saisie!, null, m.collection('patients').actives, col.toutes);
  final ins = col.inserer({'statut': 'actif', ...fiche, '_creePar': acteur(c).nom, '_creeLe': c.aujourdhui.toIso8601String()}, prefixe: 'ADM');
  m.journaliser('Admission en maternité', 'M4', 'Admission', '${ins.fiche['reference'] ?? ins.fiche['id']}', null, {'lit': lit, 'patient': patiente?['code']});
  return (admission: ins.fiche, refus: null, annuler: ins.annuler);
}

/// INT-MAT-03 : LE DOSSIER PATIENT du nouveau-né de la naissance [naissance] (code de la SÉQUENCE de la clinique), lié à la mère et à la naissance. Rend le dossier créé et
/// l'annulation ; `null` si la naissance a déjà un dossier, n'est pas un enfant né vivant, ou si la mère est introuvable (refus dit par [message]).
({Fiche? patient, VoidCallback? annuler, String? message}) matCreerDossierNouveauNe(ContexteEcran c, Fiche naissance, {int rang = 1}) {
  final m = c.magasin;
  if ('${naissance['patientId'] ?? ''}'.isNotEmpty || !matVrai(naissance['vivant'])) return (patient: null, annuler: null, message: null);
  final mere = matPatientDe(m, naissance['mereCode']) ?? m.collection('patients').parId(naissance['mereId']);
  final code = PlagesCodes.de(m).prochainCode(m.collection('patients').toutes, c.aujourdhui);
  final d = matDossierNouveauNe(
      mere: mere,
      sexe: naissance['sexe'],
      dateHeure: naissance['dateHeure'],
      code: code,
      naissanceId: naissance['id'],
      accouchementId: naissance['accouchementId'],
      rang: rang,
      agent: acteur(c).nom,
      maintenant: c.aujourdhui);
  if (d.refus != null) return (patient: null, annuler: null, message: '${d.refus!.motif} (${d.refus!.code})');
  final ins = m.collection('patients').inserer({'statut': 'actif', ...d.patient!}, prefixe: 'PAT');
  final annulerLien = m.collection('naissances').mettreAJour(naissance['id'], {'patientId': ins.fiche['id'], 'patientCode': code, 'bebe': '${ins.fiche['nom']} ${ins.fiche['prenom']}'});
  m.journaliser('Dossier du nouveau-né créé', 'M4', 'Patient', code, null, {'naissance': naissance['reference'], 'mere': mere?['code']});
  return (
    patient: ins.fiche,
    annuler: () {
      annulerLien();
      ins.annuler();
    },
    message: 'Dossier du nouveau-né $code créé.'
  );
}

/// L'agent de la clinique dont la mère [merePatientId] est l'agent ou l'ayant droit (assurance du personnel), ou `null`.
String? matAgentDeLaMere(Magasin m, Object? merePatientId) =>
    m.collection(colAyantsDroitPersonnel).actives.where((x) => '${x['patientId']}' == '$merePatientId' && '$merePatientId'.isNotEmpty).map((x) => '${x['agentId']}').firstOrNull;

/// INT-MAT-03 : RATTACHER le nouveau-né à l'ASSURANCE DE LA MÈRE (M9) en un clic : une couverture d'ayant droit ouverte à la naissance, construite par la fonction du domaine des
/// assurances (`assRattacherAyantDroit` : ses contrôles et ses refus). Rend le refus (texte) ou `null`.
String? matRattacherM9(ContexteEcran c, Fiche bebe, Fiche mere) {
  final m = c.magasin;
  final couvertures = m.collection('couverturesAssurance');
  final cm = couvertureALaDate(mere, couvertures.actives.toList(), iso(c.aujourdhui));
  if (cm == null) return 'ADHERENT_NON_ASSURE : la mère n’a aucune assurance en force à la date. Enregistrer d’abord l’assurance de la mère.';
  if (assCouvertureEnCours(bebe['id'], couvertures.actives) != null) return 'COUVERTURE_DEJA_OUVERTE : le nouveau-né a déjà une couverture en cours.';
  final lien = assLiensParente.where((l) => normaliser(l.$2).contains('enfant')).map((l) => l.$1).firstOrNull;
  final base = <String, Object?>{'patientId': bebe['id'], 'debut': '${bebe['dateNaissance'] ?? iso(c.aujourdhui)}', 'rang': 1};
  final r = assRattacherAyantDroit(base, adherent: mere, couvertureAdherent: cm['origine'] == 'fiche' ? null : cm, lien: lien, auteur: acteur(c).nom, date: iso(c.aujourdhui));
  if (r.refus != null) return '${r.refus!.code} : ${r.refus!.motif} ${r.refus!.geste}';
  couvertures.inserer({
    'statut': 'actif',
    ...base,
    for (final k in const ['tauxPriseEnCharge', 'categorieAssurance']) if (cm[k] != null) k: cm[k],
    ...r.donnees!,
  }, prefixe: 'COU');
  m.collection('patients').mettreAJour(bebe['id'], {
    for (final k in const ['assureur', 'assureurNom', 'numeroPolice', 'souscripteurId', 'carteExpiration']) if (r.donnees!.containsKey(k)) k: r.donnees![k],
    if (cm['tauxPriseEnCharge'] != null) 'tauxPriseEnCharge': cm['tauxPriseEnCharge'],
  });
  m.journaliser('Nouveau-né rattaché à l’assurance de la mère', 'M4', 'Patient', '${bebe['code']}', null, {'adherent': mere['code']});
  return null;
}

/// INT-MAT-03 : RATTACHER le nouveau-né au FOYER de l'assurance du personnel (M10), par la fonction M10 (`AssurancePersonnelPoste.ajouterMembre` : quotas, âge, doublon).
/// Rend le refus (texte) ou `null`.
String? matRattacherM10(ContexteEcran c, Fiche bebe, Fiche mere) {
  final agentId = matAgentDeLaMere(c.magasin, mere['id']);
  if (agentId == null) return 'M10_AGENT_INCONNU : la mère n’est ni agent ni ayant droit de l’assurance du personnel.';
  final r = AssurancePersonnelPoste(c.magasin)
      .ajouterMembre(agentId, {'patientId': bebe['id'], 'lien': apLienEnfant, 'justificatifIntitule': 'Attestation de naissance'}, date: c.aujourdhui, auteur: acteur(c).nom);
  if (r.refus != null) return '${r.refus!.code} : ${r.refus!.motif} ${r.refus!.geste}';
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LA SORTIE DE STOCK D'UN SOIN DE LA MATERNITÉ (décision de l'utilisateur du 10/12/2026) : vaccin du nouveau-né, méthode de planification familiale
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les articles du stock qu'un soin peut consommer (le référentiel des produits actifs) : ceux dont la désignation répond à [motif] d'abord (vaccins, contraceptifs), puis les
/// autres ; la liste est celle du référentiel, rien n'est ajouté.
List<OptionChamp> matOptionsArticlesSoin(Magasin m, RegExp motif) {
  final p = [for (final x in m.collection('produits').actives) x];
  final d = [for (final x in p) if (motif.hasMatch('${x['designation'] ?? ''}')) x];
  final reste = [for (final x in p) if (!d.contains(x)) x];
  return [
    const OptionChamp('', '— aucun déstockage (saisie du lot à la main) —'),
    for (final x in [...d, ...reste]) OptionChamp('${x['id']}', '${x['designation']} — ${nombre(x['stockDetail'] ?? 0)} en rayon'),
  ];
}

/// LA SORTIE FEFO d'un soin (une dose, par défaut) : le domaine choisit le lot (premier à périmer, non périmé, non bloqué : RG-05) et refuse si le rayon ne couvre pas la
/// quantité (RG-03 : RIEN ne sort). Rend le refus nommé (texte), ou les lots servis et l'annulation des écritures (stock, lots, mouvements).
({String? refus, String? lots, List<String> mouvements, VoidCallback? annuler}) matSortieStockSoin(ContexteEcran c,
    {required Object? produitId, num quantite = 1, required String destination, required String justificatif, required String circuit, required String libelle}) {
  final m = c.magasin;
  try {
    final s = stkSortieSoinFefo(
        produitId: produitId,
        quantite: quantite,
        produits: m.collection('produits').actives,
        lots: m.collection('lots').actives,
        mouvementsExistants: m.collection('mouvements').toutes,
        destination: destination,
        justificatif: justificatif,
        circuit: circuit,
        libelle: libelle,
        instant: c.aujourdhui.toUtc().toIso8601String(),
        utilisateur: acteur(c).nom.isEmpty ? c.utilisateur : acteur(c).nom);
    final a1 = ecrireCorrectifs(m.collection('produits'), s.produits);
    final a2 = ecrireCorrectifs(m.collection('lots'), s.lots);
    final a3 = ecrireMouvements(m, s.mouvements);
    return (
      refus: null,
      lots: stkLotsServis(s.lignes),
      mouvements: [for (final mv in s.mouvements) '${mv['reference']}'],
      annuler: () {
        a3();
        a2();
        a1();
      }
    );
  } on StkRefus catch (e) {
    return (refus: '${e.code} : ${e.motif} ${e.geste}', lots: null, mouvements: const <String>[], annuler: null);
  }
}
