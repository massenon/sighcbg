import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/filtres_tableau_bord.dart' show tbFiltrePeriode;
import 'res_commun.dart';

/// LABORATOIRE & BANQUE DE SANG AU POSTE (Spécification Laboratoire & Banque de sang, Direction, 08/12/2026 ; analyse `docs/prd/ANALYSE-LABORATOIRE-2026-12-08.md`).
///
/// Ce fichier ne porte AUCUNE règle : il lit les collections et appelle le domaine (`labo_securite.dart`, `cfg_finitions.dart`, `hos_securite.dart`). Il rassemble :
///  * les bornes AU PATIENT (sexe, âge, grossesse en cours) et les VALEURS CRITIQUES d'une demande ;
///  * la notification « valeur critique » au prescripteur (mécanisme existant des notifications de poste, priorité critique, sans nom de patient) ;
///  * les FILTRES AVANCÉS des écrans du laboratoire (une fonction par écran, des options lues sur les données ou sur les listes du domaine).

/// Le jour (`AAAA-MM-JJ`) de la demande, à défaut aujourd'hui.
String jourDemandeLabo(ContexteEcran c, Fiche r) {
  final s = '${r['dateHeure'] ?? ''}';
  return s.length >= 10 ? s.substring(0, 10) : iso(c.aujourdhui);
}

/// La patiente de la demande est-elle enceinte au jour de la demande ? (Dossier de grossesse, accouchement ; une demande qui déclare la grossesse l'emporte.)
bool enceintePourDemande(ContexteEcran c, Fiche r) => laboEnceinte(r['patientId'],
    grossesses: c.magasin.collection('grossesses').actives,
    accouchements: c.magasin.collection('accouchements').actives,
    jour: jourDemandeLabo(c, r),
    declaration: r['grossesse']);

/// La variable [v] AU PATIENT de la demande [r] : lot en service à la date, puis ligne de la fiche analyse pour son sexe, son âge et sa grossesse (seuils critiques compris).
({Fiche variable, bool ajustee, bool aValider}) variablePatientLabo(ContexteEcran c, Fiche v, Fiche r) {
  final auDate = variableALaDate(v, plagesLabo(c), r['dateHeure'], aujourdhui: c.aujourdhui);
  final p = patientDe(c, r['patientId']);
  final s = '${p?['sexe'] ?? ''}';
  return variableAuPatient(auDate,
      caracteristiques: c.magasin.collection(colCaracteristiquesCatalogue).toutes,
      analyseCode: r['analyseCode'],
      sexe: s == 'M' || s == 'F' ? s : null,
      ageAnnees: agePatient(p, c.aujourdhui),
      jour: jourDemandeLabo(c, r),
      enceinte: s == 'F' && enceintePourDemande(c, r));
}

/// Les valeurs CRITIQUES d'une demande (seuils saisis par le biologiste sur la fiche analyse) : « Hémoglobine 6,5 g/dl (critique bas) ». Vide sans seuil saisi.
List<String> valeursCritiquesLabo(ContexteEcran c, Fiche r, [Map<String, Object?>? valeurs]) {
  final vals = valeurs ?? ((r['valeurs'] as Map?) ?? const {}).cast<String, Object?>();
  if (vals.isEmpty) return const [];
  final out = <String>[];
  for (final v in variablesExamen(codeExamenSaisie(r, examensLabo(c)), variablesLabo(c))) {
    final val = vals['${v['code']}'];
    if (val == null || val == '') continue;
    final d = laboDrapeau(variablePatientLabo(c, v, r).variable, val);
    if (!laboDrapeauCritique(d)) continue;
    final u = symbole(c, v['unite']);
    out.add('${v['libelle']} ${chaineJs(val)}${u == '—' ? '' : ' $u'} (${laboLibelleDrapeau(d).toLowerCase()})');
  }
  return out;
}

/// LA NOTIFICATION « VALEUR CRITIQUE » au prescripteur (poste `prescripteur`, mécanisme existant), priorité critique, à la validation biologique. Le texte ne nomme pas le
/// patient (règle des notifications du 08/12/2026) : il donne la référence de la demande et le code patient. Rien n'est écrit sans valeur critique.
void notifierValeursCritiques(ContexteEcran c, Fiche r, List<String> critiques) {
  if (critiques.isEmpty) return;
  c.magasin.collection('notifications').inserer({
    ...notificationResultat(
        type: 'valeur_critique',
        priorite: 'critique',
        libelle: 'VALEUR CRITIQUE — ${r['analyse'] ?? ''}',
        detail: 'Demande ${r['reference'] ?? ''}, patient ${r['patientCode'] ?? ''} : ${critiques.join(' ; ')}. Prévenir le prescripteur et le service sans attendre.',
        demande: r),
    'creeLe': c.aujourdhui.toUtc().toIso8601String(),
  }, prefixe: 'NOT');
  c.magasin.journaliser('Valeur critique notifiée', 'M5', 'ResultatAnalyse', '${r['reference']}', null, {'critiques': critiques.length});
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// FILTRES AVANCÉS
// ---------------------------------------------------------------------------------------------------------------------------------------------

FiltreTableau _calc(String nom, String libelle, List<(String, String)> paires, String Function(Fiche) valeur) =>
    FiltreTableau(nom: nom, libelle: libelle, options: [for (final p in paires) OptionChamp(p.$1, p.$2)], correspond: (r, v) => valeur(r) == v);

FiltreTableau _ouiNon(String nom, String libelle, bool Function(Fiche) vrai) => FiltreTableau(
    nom: nom, libelle: libelle, options: const [OptionChamp('oui', 'Oui'), OptionChamp('non', 'Non')], correspond: (r, v) => vrai(r) == (v == 'oui'));

/// Les valeurs distinctes d'un champ (ou d'une lecture) ; rien n'est inventé : sans valeur, le filtre n'est pas offert.
FiltreTableau? _distinct(String nom, String libelle, Iterable<Fiche> lignes, String Function(Fiche) lire) {
  final v = {for (final r in lignes) if (lire(r).trim().isNotEmpty) lire(r).trim()}.toList()..sort();
  if (v.isEmpty) return null;
  return FiltreTableau(nom: nom, libelle: libelle, options: [for (final x in v) OptionChamp(x)], correspond: (r, x) => lire(r).trim() == x);
}

FiltreTableau _periode(ContexteEcran c, String champ) => tbFiltrePeriode(champ, () => c.aujourdhui);

String _service(Fiche r) => '${r['serviceDemandeur'] ?? r['secteurDemandeur'] ?? ''}';

/// « Demandes d'analyses » : statut, origine, urgence, période.
List<FiltreTableau> filtresRegistreLabo(ContexteEcran c) => [
      _calc('statutLabo', 'Statut', laboStatutsDemande, laboStatutDemande),
      _calc('origineLabo', 'Origine', laboOrigines, laboOrigineDemande),
      _ouiNon('urgenceLabo', 'Urgence', laboUrgente),
      _periode(c, 'dateHeure'),
    ];

/// « Demandes — maternité » : statut du résultat, sage-femme ou gynécologue prescripteur, urgence, période.
List<FiltreTableau> filtresMaterniteLabo(ContexteEcran c, List<Fiche> lignes) => [
      _calc('statutSaisie', 'Statut du résultat', laboStatutsSaisie, laboStatutSaisie),
      if (_distinct('prescripteur', 'Prescripteur', lignes, (r) => '${r['prescripteur'] ?? ''}') case final f?) f,
      _ouiNon('urgenceLabo', 'Urgence', laboUrgente),
      _periode(c, 'dateHeure'),
    ];

/// Le lit de la demande d'un patient hospitalisé : celui du séjour lié, à défaut du séjour en cours du patient.
String litDemandeLabo(Magasin m, Fiche r) {
  final adm = m.collection('admissions').actives;
  Fiche? a = adm.where((x) => x['id'] == r['admissionId']).firstOrNull;
  a ??= hosEnCours(adm).where((x) => '${x['patientId']}' == '${r['patientId']}').firstOrNull;
  if (a == null) return '';
  final ch = '${a['chambre'] ?? ''}', lit = '${a['lit'] ?? ''}';
  return [if (ch.isNotEmpty) ch, if (lit.isNotEmpty && lit != ch) lit].join(' — ');
}

/// « Demandes — hospitalisation » : service, chambre / lit, statut du tube, urgence vitale, période.
List<FiltreTableau> filtresHospitalisationLabo(ContexteEcran c, List<Fiche> lignes) => [
      if (_distinct('serviceLabo', 'Service hospitalier', lignes, _service) case final f?) f,
      if (_distinct('litLabo', 'Chambre / lit', lignes, (r) => litDemandeLabo(c.magasin, r)) case final f?) f,
      _calc('statutTube', 'Statut du tube', laboStatutsTube, laboStatutTube),
      _ouiNon('urgenceLabo', 'Urgence vitale', laboUrgente),
      _periode(c, 'dateHeure'),
    ];

/// « Salle de prélèvement » : statut de la file, type de prélèvement, préleveur, urgence.
List<FiltreTableau> filtresPrelevementLabo(ContexteEcran c, List<Fiche> lignes) => [
      _calc('statutFile', 'Statut de la file', laboStatutsFile, laboStatutFile),
      _calc('typePrelevement', 'Type de prélèvement', laboTypesPrelevement, (r) => laboTypePrelevement(r['echantillon'])),
      if (_distinct('preleveur', 'Préleveur', lignes, (r) => '${r['prelevePar'] ?? ''}') case final f?) f,
      _ouiNon('urgenceLabo', 'Urgence', laboUrgente),
    ];

/// « Saisie des résultats » : paillasse, statut de saisie, valeur critique, date, prescripteur.
/// Les options de paillasse et de prescripteur se lisent sur TOUT le registre (un onglet vide garde ses filtres).
List<FiltreTableau> filtresResultatsLabo(ContexteEcran c, List<Fiche> lignes) {
  final registre = c.magasin.collection('demandesAnalyses').actives;
  return [
    if (_distinct('paillasse', 'Paillasse', registre, (r) => '${r['categorie'] ?? ''}') case final f?) f,
    _calc('statutSaisie', 'Statut de saisie', laboStatutsSaisie, laboStatutSaisie),
    _ouiNon('valeurCritique', 'Valeur critique', (r) => valeursCritiquesLabo(c, r).isNotEmpty),
    _periode(c, 'dateHeure'),
    if (_distinct('prescripteur', 'Prescripteur', registre, (r) => '${r['prescripteur'] ?? ''}') case final f?) f,
  ];
}

/// « Impression des résultats » : statut de remise, service demandeur, date de validation, paillasse.
List<FiltreTableau> filtresImpressionLabo(ContexteEcran c, List<Fiche> lignes) => [
      _calc('statutRemise', 'Statut de remise', laboStatutsRemise, laboStatutRemise),
      if (_distinct('serviceLabo', 'Service demandeur', lignes, _service) case final f?) f,
      _periode(c, 'valideLe'),
      if (_distinct('paillasse', 'Paillasse', lignes, (r) => '${r['categorie'] ?? ''}') case final f?) f,
    ];

/// Les modes de réalisation d'une analyse (catalogue) et sa disponibilité (suspension pour rupture de réactif).
const List<(String, String)> laboRealisations = [('sur_place', 'Sur place'), ('sous_traitee', 'Sous-traitée à un laboratoire externe')];
const List<(String, String)> laboDisponibilites = [('active', 'Active'), ('suspendue', 'Suspendue (rupture de réactif)')];

bool analyseSuspendue(Fiche a) => a['suspendue'] == true || a['suspendue'] == 'oui';

/// Les analyses PRESCRIPTIBLES : actives et non suspendues. Une analyse suspendue pour rupture de réactif est ABSENTE des listes de prescription et de l'accueil (règle
/// « une commande interdite est absente, pas grisée »).
Iterable<Fiche> analysesPrescriptibles(Iterable<Fiche> analyses) => analyses.where((a) => !analyseSuspendue(a));

/// « Catalogue des analyses » : réalisation (sous-traitée ou non), disponibilité.
List<FiltreTableau> filtresCatalogueLabo() => [
      _calc('realisation', 'Sous-traitance', laboRealisations, (a) => a['realisation'] == 'sous_traitee' ? 'sous_traitee' : 'sur_place'),
      _calc('disponibilite', 'Statut', laboDisponibilites, (a) => analyseSuspendue(a) ? 'suspendue' : 'active'),
    ];

/// Le système d'une unité (conventionnel ou international) : saisi sur la fiche, jamais déduit du symbole.
const List<(String, String)> laboSystemesUnite = [('conventionnel', 'Conventionnel'), ('si', 'Système international (SI)'), ('', 'Non précisé')];

/// « Unités de mesure » : système, statut.
List<FiltreTableau> filtresUnitesLabo(List<Fiche> lignes) => [
      _calc('systeme', 'Système', [for (final s in laboSystemesUnite) (s.$1.isEmpty ? 'np' : s.$1, s.$2)], (u) => '${u['systeme'] ?? ''}'.isEmpty ? 'np' : '${u['systeme']}'),
      if (_distinct('statut', 'Statut', lignes, (u) => '${u['statut'] ?? ''}') case final f?) f,
    ];

/// Les lignes de valeurs de référence EN VIGUEUR (fiches analyse), par code de variable.
Map<String, List<Map<String, Object?>>> lignesReferenceParVariable(ContexteEcran c) {
  final fiches = c.magasin.collection(colCaracteristiquesCatalogue).toutes;
  final codes = {for (final f in fiches) if (f['cible'] == cibleCatalogueAnalyse && f['statut'] != 'archive') '${f['code']}'};
  final out = <String, List<Map<String, Object?>>>{};
  for (final code in codes) {
    final lignes = champsEnVigueur(fiches, cibleCatalogueAnalyse, code, iso(c.aujourdhui))['valeursReference'];
    if (lignes is! List) continue;
    for (final l in lignes) {
      if (l is! Map) continue;
      final n = ligneValeurReference(l.cast<String, Object?>());
      (out['${n['variable']}'] ??= []).add(n);
    }
  }
  return out;
}

/// « Valeurs de référence » : sexe et tranche d'âge des lignes réglées sur les fiches analyse (la variable correspond si une de ses lignes porte ce sexe / cette tranche).
List<FiltreTableau> filtresValeursReferenceLabo(ContexteEcran c) {
  final idx = lignesReferenceParVariable(c);
  final tranches = {for (final ls in idx.values) for (final l in ls) texteTrancheAge(l['ageMin'], l['ageMax'])}.toList()..sort();
  return [
    FiltreTableau(
        nom: 'sexeReference',
        libelle: 'Sexe (lignes réglées)',
        options: [for (final s in sexesValeursReference) OptionChamp(s.$1, s.$2)],
        correspond: (v, x) => (idx['${v['code']}'] ?? const []).any((l) => l['sexe'] == x)),
    if (tranches.isNotEmpty)
      FiltreTableau(
          nom: 'trancheReference',
          libelle: 'Tranche d’âge (lignes réglées)',
          options: [for (final t in tranches) OptionChamp(t)],
          correspond: (v, x) => (idx['${v['code']}'] ?? const []).any((l) => texteTrancheAge(l['ageMin'], l['ageMax']) == x)),
    _ouiNon('seuilCritique', 'Seuil critique saisi', (v) => (idx['${v['code']}'] ?? const []).any((l) => l['critiqueBasse'] != null || l['critiqueHaute'] != null)),
  ];
}

/// « Réactifs & consommables » : statut du flacon (stabilité après ouverture).
List<FiltreTableau> filtresReactifsLabo(ContexteEcran c) => [
      _calc('statutFlacon', 'Statut du flacon', laboStatutsFlacon, (p) => laboStatutFlacon(p, iso(c.aujourdhui))),
    ];

/// « Banque de sang » : type de produit, statut de la poche, péremption proche (paramètre daté).
List<FiltreTableau> filtresBanqueSang(ContexteEcran c) {
  final jours = laboPeremptionPocheJours(reglageTexteA(c.magasin.collection(parCollectionParametres).toutes, cleLaboPeremptionPocheJours, iso(c.aujourdhui)));
  return [
    _calc('produit', 'Type de produit', [...sangProduits, ('', 'Non renseigné')], (p) => '${p['produit'] ?? ''}'),
    _calc('statutPoche', 'Statut de la poche', sangStatutsPoche, sangStatutPoche),
    _ouiNon('peremptionProche', 'Péremption sous $jours jours', (p) => sangPeremptionProche(p, iso(c.aujourdhui), jours)),
  ];
}

/// « Donneurs » : éligibilité (délai entre dons), statut sérologique.
List<FiltreTableau> filtresDonneurs(ContexteEcran c) => [
      _calc('eligibilite', 'Éligibilité', const [('eligible', 'Éligible'), ('delai', 'Délai non écoulé'), ('non', 'Non éligible')], (d) {
        final e = sangEligibilite(c.aujourdhui, d);
        return e.ton == 'success' ? 'eligible' : (e.ton == 'danger' ? 'non' : 'delai');
      }),
      _calc('statutSerologique', 'Statut sérologique', sangStatutsSerologiques, sangStatutSerologique),
    ];

/// « Transfusions » (registre de la surveillance transfusionnelle, lu sans second circuit) : service, incident, période.
List<FiltreTableau> filtresTransfusionsLabo(ContexteEcran c, List<Fiche> lignes) => [
      if (_distinct('serviceLabo', 'Service', lignes, (r) => '${r['service'] ?? ''}') case final f?) f,
      _ouiNon('incident', 'Incident transfusionnel', (r) => r['incident'] == true),
      _periode(c, 'date'),
    ];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// GESTES (une fenêtre, un refus nommé, une opération journalisée)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Une fenêtre de geste : les champs, puis [appliquer] qui ÉCRIT et rend `null`, ou rend le refus nommé (rien n'est écrit). Le refus s'affiche « CODE : motif », geste en détail.
void gesteLabo(BuildContext ctx,
    {required String titre,
    String? sousTitre,
    required List<ChampDef> champs,
    Map<String, Object?> initiales = const {},
    required String libelleOk,
    IconData icone = LucideIcons.check,
    String? note,
    required RefusHosMat? Function(Map<String, Object?> v) appliquer,
    required String succes}) {
  final ctl = ControleurFormulaire(champs, initiales);
  afficherModale<void>(ctx,
      titre: titre,
      sousTitre: sousTitre,
      taille: TailleModale.lg,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        if (note != null) ...[NoteSigh(note, icone: LucideIcons.info), const SizedBox(height: 12)],
        FormulaireSigh(controleur: ctl),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                libelle: libelleOk,
                icone: icone,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) {
                    ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                    return;
                  }
                  final refus = appliquer(v);
                  if (refus != null) {
                    ToastsSigh.afficher(ctx, '${refus.code} : ${refus.motif}', type: TypeToast.erreur, detail: refus.geste, duree: const Duration(seconds: 10));
                    return;
                  }
                  fermer();
                  ToastsSigh.afficher(ctx, succes, type: TypeToast.succes);
                }),
          ]);
}

/// « Marquer comme remis » (Impression des résultats) : un résultat validé, remis à une personne nommée, tracé (qui, quand, à qui).
void marquerRemisLabo(BuildContext ctx, ContexteEcran c, Fiche r) => gesteLabo(ctx,
    titre: 'Marquer comme remis',
    sousTitre: '${r['reference'] ?? ''} — ${r['analyse'] ?? ''}',
    champs: const [ChampDef(nom: 'remisA', libelle: 'Remis à', requis: true, aide: 'Le patient, son accompagnant (nom), ou le service destinataire.', col: ColChamp.plein)],
    libelleOk: 'Marquer comme remis',
    appliquer: (v) {
      final p = laboPatchRemise(r, remisA: '${v['remisA'] ?? ''}', utilisateur: acteur(c).nom, maintenant: c.aujourdhui);
      if (p.refus != null) return p.refus;
      c.magasin.collection('demandesAnalyses').mettreAJour(r['id'], p.patch!);
      c.magasin.journaliser('Résultat remis', 'M5', 'ResultatAnalyse', '${r['reference']}', null, {'remisA': p.patch!['remisA']});
      return null;
    },
    succes: 'Remise tracée.');

/// « Appeler le patient » (Salle de prélèvement) : l'heure de l'appel et l'agent, sans rien changer d'autre.
void appelerPatientLabo(BuildContext ctx, ContexteEcran c, Fiche r) {
  c.magasin.collection('demandesAnalyses').mettreAJour(r['id'], {'appeleLe': c.aujourdhui.toUtc().toIso8601String(), 'appelePar': acteur(c).nom});
  c.magasin.journaliser('Patient appelé en salle de prélèvement', 'M5', 'DemandeAnalyse', '${r['reference']}', null, {'appele': true});
  ToastsSigh.afficher(ctx, 'Patient appelé : ${r['patientCode'] ?? r['reference']}.', type: TypeToast.succes);
}

/// « Déclarer l'ouverture du flacon » (Réactifs & consommables) : date du jour et stabilité après ouverture (notice du réactif).
void declarerOuvertureFlacon(BuildContext ctx, ContexteEcran c, Fiche produit) => gesteLabo(ctx,
    titre: 'Déclarer l’ouverture du flacon',
    sousTitre: '${produit['designation'] ?? ''}',
    champs: const [
      ChampDef(nom: 'stabilite', libelle: 'Stabilité après ouverture (jours)', type: TypeChamp.nombre, requis: true, aide: 'Lue sur la notice du réactif (ex. 14). Au-delà, le flacon est dit périmé même si la boîte ne l’est pas.')
    ],
    initiales: {if (produit['stabiliteApresOuvertureJours'] != null) 'stabilite': '${produit['stabiliteApresOuvertureJours']}'},
    libelleOk: 'Déclarer l’ouverture',
    appliquer: (v) {
      final p = laboPatchOuvertureFlacon(stabiliteJours: v['stabilite'], utilisateur: acteur(c).nom, jour: iso(c.aujourdhui));
      if (p.refus != null) return p.refus;
      c.magasin.collection('produits').mettreAJour(produit['id'], p.patch!);
      c.magasin.journaliser('Ouverture de flacon déclarée', 'M5', 'Produit', '${produit['code'] ?? produit['id']}', null, p.patch);
      return null;
    },
    succes: 'Ouverture déclarée.');

// ---------------------------------------------------------------------------------------------------------------------------------------------
// BANQUE DE SANG : RÉCEPTION, QUALIFICATION, RÉSERVATION, DÉLIVRANCE, DESTRUCTION
// ---------------------------------------------------------------------------------------------------------------------------------------------

const List<(String, String)> sangOriginesPoche = [('centre', 'Centre de transfusion (poche qualifiée)'), ('donneur', 'Don à la clinique (quarantaine jusqu’à la qualification)')];
const List<(String, String)> _resultatsMarqueur = [('negatif', 'Négatif'), ('positif', 'Positif')];

/// « Réceptionner une poche » : produit, groupe, dates, origine. Issue d'un don à la clinique, la poche entre en QUARANTAINE.
void receptionnerPoche(BuildContext ctx, ContexteEcran c) {
  final col = c.magasin.collection('poches');
  final donneurs = c.magasin.collection('donneurs').actives;
  gesteLabo(ctx,
      titre: 'Réceptionner une poche',
      champs: [
        ChampDef(nom: 'origine', libelle: 'Origine', type: TypeChamp.select, requis: true, options: [for (final o in sangOriginesPoche) OptionChamp(o.$1, o.$2)], col: ColChamp.plein),
        const ChampDef(nom: 'reference', libelle: 'N° de poche', requis: true),
        ChampDef(nom: 'produit', libelle: 'Produit', type: TypeChamp.select, requis: true, options: [for (final p in sangProduits) OptionChamp(p.$1, p.$2)]),
        ChampDef(nom: 'groupe', libelle: 'Groupe sanguin', type: TypeChamp.select, requis: true, options: [for (final g in sangGroupes) OptionChamp(g, g)]),
        const ChampDef(nom: 'volume', libelle: 'Volume (ml)', type: TypeChamp.nombre),
        const ChampDef(nom: 'datePrelevement', libelle: 'Date de prélèvement', type: TypeChamp.date),
        const ChampDef(nom: 'datePeremption', libelle: 'Date de péremption', type: TypeChamp.date, requis: true),
        ChampDef(nom: 'donneurId', libelle: 'Donneur (don à la clinique)', type: TypeChamp.select, options: [
          const OptionChamp('', '—'),
          for (final d in donneurs) OptionChamp('${d['id']}', '${d['reference'] ?? ''} — ${d['groupe'] ?? ''}'),
        ]),
      ],
      libelleOk: 'Réceptionner',
      appliquer: (v) {
        if (col.actives.any((p) => '${p['reference']}' == '${v['reference']}'.trim())) {
          return RefusHosMat('POCHE_EN_DOUBLE', 'La poche ${v['reference']} est déjà enregistrée.', 'Vérifier le numéro porté par l’étiquette.');
        }
        if (v['origine'] == 'donneur' && '${v['donneurId'] ?? ''}'.isEmpty) {
          return const RefusHosMat('DONNEUR_REQUIS', 'Une poche issue d’un don à la clinique se rattache à son donneur (traçabilité poche → donneur).', 'Choisir le donneur.');
        }
        final d = donneurs.where((x) => x['id'] == v['donneurId']).firstOrNull;
        final f = sangFicheReception({...v, 'reference': '${v['reference']}'.trim(), if (d != null) 'donneur': d['reference'], 'etat': 'actif', 'statut': 'actif'});
        col.inserer({...f, 'recueLe': c.aujourdhui.toUtc().toIso8601String(), 'recuePar': acteur(c).nom}, prefixe: 'POC');
        c.magasin.journaliser('Poche réceptionnée', 'M5', 'Poche', '${f['reference']}', null, {'origine': f['origine'], 'statut': f['statutPoche']});
        return null;
      },
      succes: 'Poche réceptionnée.');
}

/// « Saisir la qualification biologique du don » puis libérer : quatre marqueurs ; la poche n'est disponible que s'ils sont tous négatifs (refus nommé sinon).
void qualifierPoche(BuildContext ctx, ContexteEcran c, Fiche p) => gesteLabo(ctx,
    titre: 'Qualification biologique du don',
    sousTitre: '${p['reference'] ?? ''}',
    champs: [
      for (final m in sangMarqueurs)
        ChampDef(
            nom: 'marqueur_${m.$1}',
            libelle: m.$2,
            type: TypeChamp.select,
            aide: m.$1 == 'syphilis' ? 'Disponible seulement si les quatre marqueurs sont « Négatif ».' : null,
            options: [const OptionChamp('', '—'), for (final r in _resultatsMarqueur) OptionChamp(r.$1, r.$2)])
    ],
    initiales: {for (final m in sangMarqueurs) 'marqueur_${m.$1}': p['marqueur_${m.$1}'] ?? ''},
    libelleOk: 'Enregistrer et libérer',
    appliquer: (v) {
      final saisie = {for (final m in sangMarqueurs) 'marqueur_${m.$1}': v['marqueur_${m.$1}'] ?? ''};
      final refus = sangRefusLiberation({...p, ...saisie}, jour: iso(c.aujourdhui));
      final col = c.magasin.collection('poches');
      // La qualification saisie est toujours conservée (traçabilité), même quand la libération est refusée.
      col.mettreAJour(p['id'], {...saisie, 'qualifieeLe': c.aujourdhui.toUtc().toIso8601String(), 'qualifieePar': acteur(c).nom});
      if (refus != null) return refus;
      col.mettreAJour(p['id'], {'statutPoche': 'disponible', 'libereeLe': c.aujourdhui.toUtc().toIso8601String(), 'libereePar': acteur(c).nom});
      c.magasin.journaliser('Poche libérée', 'M5', 'Poche', '${p['reference']}', {'statut': 'quarantaine'}, {'statut': 'disponible'});
      return null;
    },
    succes: 'Poche disponible.');

/// « Réserver pour un patient » : contrôle ABO / Rh BLOQUANT (table réglée de la transfusion), puis la poche est verrouillée pour ce patient.
void reserverPoche(BuildContext ctx, ContexteEcran c, Fiche p) {
  final patients = c.magasin.collection('patients').actives;
  gesteLabo(ctx,
      titre: 'Réserver pour un patient',
      sousTitre: '${p['reference'] ?? ''} — ${p['groupe'] ?? ''}',
      champs: [
        ChampDef(nom: 'patientId', libelle: 'Patient receveur', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [
          for (final x in patients) OptionChamp('${x['id']}', '${x['code'] ?? ''} — ${x['nom'] ?? ''} ${x['prenom'] ?? ''}'.trim()),
        ]),
        ChampDef(nom: 'aboPatient', libelle: 'Groupe ABO du patient (carte de groupe)', type: TypeChamp.select, requis: true, options: [for (final g in hosGroupesAbo) OptionChamp(g, g)]),
        ChampDef(
            nom: 'rhPatient',
            libelle: 'Rhésus du patient',
            type: TypeChamp.select,
            requis: true,
            aide: 'Compatibilité ABO / Rh bloquante (table de compatibilité : $hosMentionProposeBiologiste).',
            options: [for (final r in hosRhesus) OptionChamp(r.code, r.libelle)]),
      ],
      libelleOk: 'Réserver',
      icone: LucideIcons.lock,
      appliquer: (v) {
        final jour = iso(c.aujourdhui);
        final refus = sangRefusReservation(p,
            patientId: v['patientId'],
            aboPatient: '${v['aboPatient'] ?? ''}',
            rhPatient: '${v['rhPatient'] ?? ''}',
            reglage: reglageTexteA(c.magasin.collection(parCollectionParametres).toutes, cleTransfusionCompatibilite, jour),
            jour: jour);
        if (refus != null) {
          c.magasin.journaliser('Réservation de poche refusée', 'M5', 'Poche', '${p['reference']}', null, {'code': refus.code});
          return refus;
        }
        final pt = patients.where((x) => x['id'] == v['patientId']).firstOrNull;
        final patch = sangPatchReservation(patientId: v['patientId'], patientCode: '${pt?['code'] ?? ''}', utilisateur: acteur(c).nom, maintenant: c.aujourdhui);
        c.magasin.collection('poches').mettreAJour(p['id'], {...patch, 'aboPatient': v['aboPatient'], 'rhPatient': v['rhPatient']});
        c.magasin.journaliser('Poche réservée', 'M5', 'Poche', '${p['reference']}', {'statut': 'disponible'}, {'statut': 'reserve', 'patient': pt?['code']});
        return null;
      },
      succes: 'Poche réservée et verrouillée pour ce patient.');
}

/// « Délivrer au service » : une poche réservée, au service nommé ; le receveur reste celui de la réservation.
void delivrerPoche(BuildContext ctx, ContexteEcran c, Fiche p) => gesteLabo(ctx,
    titre: 'Délivrer au service',
    sousTitre: '${p['reference'] ?? ''} — patient ${p['reserveePourPatientCode'] ?? ''}',
    champs: [ChampDef(nom: 'service', libelle: 'Service destinataire', type: TypeChamp.select, requis: true, options: optionsServices(), col: ColChamp.plein)],
    libelleOk: 'Délivrer',
    appliquer: (v) {
      final d = sangDelivrer(p, service: '${v['service'] ?? ''}', utilisateur: acteur(c).nom, maintenant: c.aujourdhui, jour: iso(c.aujourdhui));
      if (d.refus != null) return d.refus;
      c.magasin.collection('poches').mettreAJour(p['id'], d.patch!);
      c.magasin.journaliser('Poche délivrée', 'M5', 'Poche', '${p['reference']}', {'statut': 'reserve'}, {'statut': 'delivre', 'service': d.patch!['delivreeAuService']});
      return null;
    },
    succes: 'Poche délivrée.');

/// « Déclarer la destruction » : statut motivé, jamais une suppression (RG-14).
void detruirePoche(BuildContext ctx, ContexteEcran c, Fiche p) => gesteLabo(ctx,
    titre: 'Déclarer la destruction de la poche',
    sousTitre: '${p['reference'] ?? ''}',
    champs: const [ChampDef(nom: 'motif', libelle: 'Motif', requis: true, type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein, aide: 'Péremption, dépistage positif, poche abîmée, rupture de la chaîne du froid…')],
    libelleOk: 'Déclarer la destruction',
    icone: LucideIcons.trash2,
    appliquer: (v) {
      final d = sangDetruire(p, motif: '${v['motif'] ?? ''}', utilisateur: acteur(c).nom, maintenant: c.aujourdhui);
      if (d.refus != null) return d.refus;
      c.magasin.collection('poches').mettreAJour(p['id'], {...d.patch!, 'motifDestructionRiche': '${v['motifRiche'] ?? ''}'});
      c.magasin.journaliser('Poche détruite', 'M5', 'Poche', '${p['reference']}', {'statut': sangStatutPoche(p)}, {'statut': 'detruit', 'motif': d.patch!['motifDestruction']});
      return null;
    },
    succes: 'Destruction déclarée (la fiche reste consultable).');

/// Les gestes d'une poche selon son statut (une commande impossible est ABSENTE) : qualifier (quarantaine), réserver (disponible), délivrer (réservée), détruire.
List<Widget> actionsPoche(BuildContext ctx, ContexteEcran c, Fiche p) {
  final s = sangStatutPoche(p);
  return [
    if (s == 'quarantaine')
      BoutonIcone(key: Key('sang:qualifier:${p['reference']}'), icone: LucideIcons.microscope, libelle: 'Qualification biologique du don', onPressed: () => qualifierPoche(ctx, c, p)),
    if (s == 'disponible' && p['etat'] != 'perime')
      BoutonIcone(key: Key('sang:reserver:${p['reference']}'), icone: LucideIcons.lock, libelle: 'Réserver pour un patient', onPressed: () => reserverPoche(ctx, c, p)),
    if (s == 'reserve')
      BoutonIcone(key: Key('sang:delivrer:${p['reference']}'), icone: LucideIcons.send, libelle: 'Délivrer au service', onPressed: () => delivrerPoche(ctx, c, p)),
    if (s != 'transfuse' && s != 'detruit')
      BoutonIcone(key: Key('sang:detruire:${p['reference']}'), icone: LucideIcons.trash2, libelle: 'Déclarer la destruction', onPressed: () => detruirePoche(ctx, c, p)),
  ];
}

/// La TRAÇABILITÉ d'une poche : donneur → poche → receveur, délivrance, transfusion(s) et incident(s) lus dans la surveillance transfusionnelle (aucun second registre).
Widget tracabilitePoche(ContexteEcran c, Fiche p) {
  final t = sangTransfusionsDe(p, c.magasin.collection('surveillancesTransfusion').actives);
  String j(Object? x) => '${x ?? ''}'.length >= 10 ? dateFR(DateTime.parse('$x'.substring(0, 10))) : '—';
  return DescListeSigh([
    ('Produit', '${p['produit'] ?? ''}'.isEmpty ? 'Non renseigné' : (sangProduits.where((x) => x.$1 == p['produit']).firstOrNull?.$2 ?? '${p['produit']}')),
    ('Groupe', '${p['groupe'] ?? ''}'),
    ('Statut', sangLibelleStatut(sangStatutPoche(p))),
    ('Origine', sangOriginesPoche.where((x) => x.$1 == p['origine']).firstOrNull?.$2 ?? '—'),
    ('Donneur', '${p['donneur'] ?? '—'}'),
    ('Qualification (VIH, VHB, VHC, syphilis)', [for (final m in sangMarqueurs) '${m.$2} : ${p['marqueur_${m.$1}'] ?? '—'}'].join(' · ')),
    ('Péremption', j(p['datePeremption'])),
    ('Réservée pour', '${p['reserveePourPatientCode'] ?? '—'}'),
    ('Délivrée', p['delivreeLe'] == null ? '—' : '${j(p['delivreeLe'])} — ${p['delivreeAuService'] ?? ''}'),
    ('Transfusion(s) tracée(s)', t.isEmpty ? (p['transfuseePatientCode'] != null ? 'Patient ${p['transfuseePatientCode']} le ${j(p['transfuseeLe'])}' : 'Aucune') : [
      for (final x in t) '${x['reference'] ?? ''} — patient ${x['patientCode'] ?? ''} le ${j(x['date'])}${x['incident'] == true ? ' — INCIDENT' : ''}'
    ].join('\n')),
    if (p['motifDestruction'] != null) ('Destruction', '${j(p['detruiteLe'])} — ${p['motifDestruction']}'),
  ]);
}

/// Le registre d'hémovigilance lu au laboratoire : les fiches de la surveillance transfusionnelle (M3), en lecture ; l'incident se déclare sur la fiche de surveillance.
Widget registreTransfusionsLabo(ContexteEcran c) {
  final col = c.magasin.collection('surveillancesTransfusion');
  return ListenableBuilder(
      listenable: col,
      builder: (context, _) {
        final rows = col.actives;
        return TableauSigh(
          titre: 'Transfusions tracées (surveillance transfusionnelle)',
          lignes: rows,
          taillePage: 12,
          triInitial: 'date',
          sensInitial: 'desc',
          nomExport: 'transfusions-laboratoire',
          messageVide: 'Aucune transfusion tracée.',
          filtres: filtresTransfusionsLabo(c, rows),
          colonnes: [
            const ColonneTableau(cle: 'reference', libelle: 'N°', sansCoupure: true),
            ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (r) => '${r['date'] ?? ''}'.length >= 10 ? dateFR(DateTime.parse('${r['date']}'.substring(0, 10))) : '—'),
            const ColonneTableau(cle: 'patientCode', libelle: 'Receveur', sansCoupure: true),
            const ColonneTableau(cle: 'pochePSL', libelle: 'Poche', sansCoupure: true),
            const ColonneTableau(cle: 'service', libelle: 'Service'),
            ColonneTableau(
                cle: 'incident',
                libelle: 'Incident',
                texte: (r) => r['incident'] == true ? 'OUI' : 'Non',
                rendu: (_, r) => r['incident'] == true ? const BadgeSigh('Incident', ton: TonSigh.danger) : const Text('Non')),
          ],
        );
      });
}
