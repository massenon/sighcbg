import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../../sync/alerte_cartes_a_verifier.dart';
import '../m8/commun.dart' show dateDe;
import 'assures_regularisation.dart' show couvertureEnCoursDe, ouvrirRegularisation;

/// LA GRILLE PROPRE D'UN ASSURÉ (décisions de l'utilisateur du 11/12/2026, `docs/prd/PRD-M8-M9-grilles-par-patient.md`). Les règles sont au domaine
/// (`ass_grille_assure.dart`, `grilleApplicable`) ; ici : les champs des familles de garanties (partagés avec « Conventions & garanties »), la saisie et la nouvelle version
/// de la grille depuis la caisse ou « Assurés et cartes », la confirmation par l'Assurance et le bloc « Grille applicable » du récapitulatif de la caisse.
///
/// - La grille est rangée SUR LA COUVERTURE (collection `garantiesAssure`, une ligne par version, `couvertureId`) ; elle ne s'applique QUE s'il n'existe aucune autre grille
///   (convention du souscripteur, grille de la compagnie) à la date, et alors entière (Q2).
/// - Saisie à la caisse, elle s'applique AUSSITÔT et la couverture porte la marque « grille à vérifier par l'Assurance » (Q3), comptée avec les cartes à vérifier (Q4).
/// - Une pièce émise ne se réécrit jamais : la régularisation est PROPOSÉE (« Factures émises à régulariser »), jamais automatique (Q5).
/// - La confirmation est un geste réservé (`confirmer_grille_assure`) ; son auteur ne confirme pas sa propre saisie (Q8).

/// Les champs d'une famille de garanties (taux, plafond, unité) : un taux vide laisse la famille hors de la grille. Aucun taux n'est proposé : il se lit sur le contrat.
List<ChampDef> champsFamillesGrille(List<(String, String)> familles) => [
      for (final f in familles) ...[
        ChampDef(nom: 'fam_taux_${f.$1}', libelle: '${f.$2} — taux (%)', type: TypeChamp.nombre, col: ColChamp.tiers),
        ChampDef(nom: 'fam_plafond_${f.$1}', libelle: 'Plafond (FCFA)', type: TypeChamp.nombre, col: ColChamp.tiers),
        ChampDef(
            nom: 'fam_unite_${f.$1}',
            libelle: 'Unité du plafond',
            type: TypeChamp.select,
            col: ColChamp.tiers,
            indicatif: '— Sans plafond —',
            options: [for (final u in assUnitesPlafond.entries) OptionChamp(u.key, u.value)]),
      ]
    ];

/// Les valeurs de départ des champs des familles : vides, ou celles de la grille en vigueur ([enVigueur], une ligne par catégorie).
Map<String, Object?> valeursFamillesGrille(List<(String, String)> familles, {List<Fiche> enVigueur = const []}) => {
      for (final f in familles) ...() {
        final g = enVigueur.where((x) => x['categorie'] == f.$1).firstOrNull;
        return {
          'fam_taux_${f.$1}': g == null ? '' : '${g['taux']}',
          'fam_plafond_${f.$1}': g?['plafond'] == null ? '' : '${g!['plafond']}',
          'fam_unite_${f.$1}': g?['unitePlafond'] == null ? '' : '${g!['unitePlafond']}',
        };
      }(),
    };

/// Les familles saisies (taux renseigné) : `{categorie, libelle, taux, plafond, unitePlafond}` ; `null` quand une famille est refusée (le refus est dit, rien n'est écrit).
List<Map<String, Object?>>? lireFamillesGrille(BuildContext ctx, List<(String, String)> familles, Map<String, Object?> v) {
  final out = <Map<String, Object?>>[];
  for (final f in familles) {
    final t = '${v['fam_taux_${f.$1}'] ?? ''}'.trim();
    final p = '${v['fam_plafond_${f.$1}'] ?? ''}'.trim();
    final u = '${v['fam_unite_${f.$1}'] ?? ''}'.trim();
    if (t.isEmpty) {
      if (p.isNotEmpty) {
        ToastsSigh.afficher(ctx, '« ${f.$2} » : un plafond est saisi sans taux.', type: TypeToast.erreur, detail: 'Saisir le taux de la famille, ou vider son plafond. Rien n’a été écrit.');
        return null;
      }
      continue;
    }
    final taux = num.tryParse(t.replaceAll(',', '.'));
    if (taux == null || taux < 0 || taux > 100) {
      ToastsSigh.afficher(ctx, '« ${f.$2} » : le taux doit être compris entre 0 et 100 %.', type: TypeToast.erreur, detail: 'Rien n’a été écrit.');
      return null;
    }
    out.add({
      'categorie': f.$1,
      'libelle': f.$2,
      'taux': taux,
      'plafond': p.isEmpty ? null : num.tryParse(p.replaceAll(',', '.')),
      'unitePlafond': p.isEmpty ? null : (u.isEmpty ? null : u),
    });
  }
  return out;
}

/// L'agent de la session (RG-12 ; la confirmation compare ce nom à celui de l'auteur de la saisie).
String _auteur(ContexteEcran c) => acteur(c).nom.isEmpty ? c.utilisateur : acteur(c).nom;

/// Les lignes EN VIGUEUR de la grille propre de la couverture [couvertureId] à la date du jour.
List<Fiche> grilleAssureEnVigueur(ContexteEcran c, Object? couvertureId) =>
    assGrilleAssureEnVigueur(c.magasin.collection(colGarantiesAssure).actives, couvertureId, iso(c.aujourdhui));

/// LA GRILLE APPLICABLE au patient à la date du jour (convention, compagnie, grille propre ou aucune, avec le motif), lue par le moteur de la caisse.
GrilleApplicable grilleApplicableDuJour(ContexteEcran c, Fiche p) {
  final m = c.magasin;
  return grilleApplicable(
      patient: p,
      date: iso(c.aujourdhui),
      couvertures: m.collection('couverturesAssurance').actives,
      souscripteurs: m.collection('souscripteurs').actives,
      garanties: m.garantiesRepartition,
      assureurs: m.collection('assureurs').actives);
}

/// La grille qui s'appliquerait si la carte était valide : sert à décider si « Saisir la grille » a lieu d'être (aucune convention ni grille de la compagnie).
String provenanceSousJacente(ContexteEcran c, Fiche p) {
  final m = c.magasin;
  final jour = iso(c.aujourdhui);
  final couvertures = m.collection('couverturesAssurance').actives;
  final sous = souscripteurDe(p, couvertures, m.collection('souscripteurs').actives, jour);
  return grilleAppliqueeDe(sous, couvertureALaDate(p, couvertures, jour), m.garantiesRepartition, jour: jour).provenance;
}

/// SAISIR LA GRILLE de l'assuré, ou en poser une NOUVELLE VERSION (date d'effet obligatoire). [depuisCaisse] : la grille s'applique aussitôt, la couverture porte la marque
/// « grille à vérifier », la notification se met à jour et les factures déjà émises sont PROPOSÉES à la régularisation. Tout est contrôlé AVANT la première écriture.
void saisirGrilleAssure(BuildContext ctx, ContexteEcran c, Fiche p, {bool depuisCaisse = true, VoidCallback? apres}) {
  final m = c.magasin;
  final cou = couvertureEnCoursDe(m, p['id']);
  if (cou == null) {
    ToastsSigh.afficher(ctx, 'Aucune couverture en cours pour ce patient.', type: TypeToast.erreur, detail: 'Ajoutez d’abord la couverture (« Ajouter une couverture »).');
    return;
  }
  final enVigueur = grilleAssureEnVigueur(c, cou['id']);
  final nouvelle = enVigueur.isEmpty;
  final familles = assCategoriesGarantie;
  final ctl = ControleurFormulaire([
    if (!nouvelle)
      const ChampDef(
          nom: 'dateEffet',
          libelle: 'Date d’effet de la nouvelle version',
          type: TypeChamp.date,
          requis: true,
          col: ColChamp.plein,
          aide: 'Les pièces antérieures gardent les taux de leur date. Seules les familles modifiées reçoivent une nouvelle version.'),
    ...champsFamillesGrille(familles),
    const ChampDef(nom: 'motif', libelle: 'Motif', col: ColChamp.plein, aide: 'Par exemple : carte ou attestation présentée par le patient.'),
  ], {
    if (!nouvelle) 'dateEffet': iso(c.aujourdhui),
    ...valeursFamillesGrille(familles, enVigueur: enVigueur),
    'motif': '',
  });
  afficherModale<void>(ctx,
      titre: nouvelle ? 'Saisir la grille de l’assuré' : 'Nouvelle version de la grille de l’assuré',
      sousTitre: '${p['nom'] ?? ''} ${p['prenom'] ?? ''} (${p['code'] ?? ''}) — une ligne par famille de garanties',
      taille: TailleModale.xl,
      corps: Column(key: const Key('grille-assure:modale'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const NoteSigh(
            'Saisir les taux et les plafonds lus sur la carte ou l’attestation du patient : aucune valeur n’est proposée. Une famille sans taux n’est pas prise en charge. '
            'La grille de l’assuré ne s’applique que si aucune convention ni grille de la compagnie n’est saisie.',
            ton: TonSigh.attention,
            icone: LucideIcons.circleHelp),
        if (depuisCaisse) ...[
          const SizedBox(height: 8),
          const NoteSigh('Saisie à la caisse : la grille s’applique tout de suite et reste « à vérifier par l’Assurance » jusqu’à sa confirmation.', icone: LucideIcons.shieldAlert),
        ],
        const SizedBox(height: 12),
        FormulaireSigh(controleur: ctl),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('grille-assure:enregistrer'),
                libelle: nouvelle ? 'Enregistrer la grille' : 'Poser la nouvelle version',
                icone: LucideIcons.save,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final lues = lireFamillesGrille(ctx, familles, v);
                  if (lues == null) return;
                  final dateEffet = nouvelle ? null : '${v['dateEffet'] ?? ''}';
                  final motif = '${v['motif'] ?? ''}'.trim();
                  // Une famille de la grille en vigueur ne se vide pas : elle se pose à 0 % (une pièce émise l'a peut-être lue).
                  for (final g in enVigueur) {
                    if (!lues.any((l) => l['categorie'] == g['categorie'])) {
                      ToastsSigh.afficher(ctx, '« ${g['libelle']} » : le taux ne se vide pas.', type: TypeToast.erreur, detail: 'Pour ne plus prendre la famille en charge, poser un taux de 0 %. Rien n’a été écrit.');
                      return;
                    }
                  }
                  final aPoser = <Map<String, Object?>>[];
                  for (final l in lues) {
                    final avant = enVigueur.where((g) => g['categorie'] == l['categorie']).firstOrNull;
                    if (avant != null && avant['taux'] == l['taux'] && avant['plafond'] == l['plafond'] && (l['plafond'] == null || avant['unitePlafond'] == l['unitePlafond'])) continue;
                    aPoser.add({
                      ...l,
                      'couvertureId': cou['id'],
                      if (avant != null) 'libelle': avant['libelle'],
                      // La première grille vaut « depuis l'ouverture » (aucune date inventée) ; une nouvelle version, familles ajoutées comprises, porte sa date d'effet.
                      if (dateEffet == null)
                        'sansDate': true
                      else
                        'dateEffet': dateEffet,
                      if (motif.isNotEmpty) 'motif': motif,
                      'source': depuisCaisse ? 'Saisie à la caisse' : 'Saisie à l’écran « Assurés et cartes »',
                    });
                  }
                  if (aPoser.isEmpty) {
                    ToastsSigh.afficher(ctx, lues.isEmpty ? 'Aucun taux saisi : la grille n’est pas enregistrée.' : 'Aucune ligne n’a changé : aucune version n’est posée.',
                        type: TypeToast.attention, detail: lues.isEmpty ? 'Saisir le taux d’au moins une famille.' : null);
                    return;
                  }
                  final col = m.collection(colGarantiesAssure);
                  AssPoseGarantie poser(Map<String, Object?> spec, {bool essai = false}) => assPoserGrilleAssure(spec,
                      couvertures: m.collection('couverturesAssurance').actives,
                      lignes: col.actives,
                      factures: m.collection('factures').actives,
                      saisiePar: _auteur(c),
                      saisieLe: c.aujourdhui.toIso8601String(),
                      essai: essai);
                  for (final spec in aPoser) {
                    final r = poser(spec, essai: true);
                    if (!r.ok) {
                      ToastsSigh.afficher(ctx, '« ${spec['libelle']} » : ${r.motif}', type: TypeToast.erreur, detail: '${r.geste} Rien n’a été écrit.');
                      return;
                    }
                  }
                  for (final spec in aPoser) {
                    col.inserer(poser(spec).fiche!, prefixe: 'GAS');
                  }
                  if (depuisCaisse) {
                    m.collection('couverturesAssurance').mettreAJour(cou['id'], assMarqueGrilleAVerifier(par: _auteur(c), le: c.aujourdhui.toIso8601String(), nouvelle: nouvelle));
                  }
                  m.journaliser(nouvelle ? 'Grille de l’assuré saisie' : 'Nouvelle version de la grille de l’assuré', 'M9', 'Couverture', '${p['code'] ?? p['id']}', null, {
                    'par': _auteur(c),
                    'couverture': cou['id'],
                    'lignes': aPoser.length,
                    'dateEffet': dateEffet ?? 'depuis l’ouverture',
                    'depuisCaisse': depuisCaisse,
                    if (motif.isNotEmpty) 'motif': motif,
                  });
                  AlerteCartesAVerifier.de(m).verifier();
                  fermer();
                  ToastsSigh.afficher(ctx, nouvelle ? 'Grille de l’assuré enregistrée.' : 'Nouvelle version de la grille posée.',
                      type: TypeToast.succes, detail: '${aPoser.length} ligne(s) posée(s)${depuisCaisse ? ' ; à vérifier par l’Assurance' : ''}.');
                  apres?.call();
                  // Les factures déjà émises avec l'ancienne grille : PROPOSÉES à la régularisation, jamais réécrites (Q5).
                  if (depuisCaisse && ctx.mounted) ouvrirRegularisation(ctx, c, p, silencieux: true, depuis: dateEffet ?? '');
                }),
          ]);
}

/// CONFIRMER LA GRILLE de l'assuré (geste réservé `confirmer_grille_assure`) : la marque tombe, qui et quand restent sur la couverture et au journal. Son auteur ne la confirme pas.
Future<void> confirmerGrilleAssure(BuildContext ctx, ContexteEcran c, Fiche p) async {
  final m = c.magasin;
  final cou = couvertureEnCoursDe(m, p['id']);
  if (cou == null) return;
  if (!gestePeutEcran(c, gesteConfirmerGrilleAssure)) {
    ToastsSigh.afficher(ctx, 'Confirmer la grille d’un assuré est un geste réservé.', type: TypeToast.erreur, detail: 'Le droit « $gesteConfirmerGrilleAssure » se règle sur la fiche de rôle.');
    return;
  }
  final refus = assRefusConfirmerGrille(cou, _auteur(c));
  if (refus != null) {
    ToastsSigh.afficher(ctx, refus.motif, type: TypeToast.erreur, detail: refus.geste);
    return;
  }
  final ok = await confirmerSigh(ctx,
      titre: 'Confirmer la grille de l’assuré',
      message: 'La grille de ${p['nom'] ?? ''} ${p['prenom'] ?? ''} (${p['code'] ?? ''}), saisie par ${cou['grilleAVerifierPar'] ?? '—'}, a été vérifiée : la marque « à vérifier par l’Assurance » tombe. '
          'Une grille fausse se corrige par « Nouvelle version de la grille ».',
      libelleOk: 'Confirmer la grille');
  if (!ok || !ctx.mounted) return;
  final conf = assConfirmationGrille(par: _auteur(c), le: c.aujourdhui.toIso8601String());
  m.collection('couverturesAssurance').mettreAJour(cou['id'], conf);
  m.journaliser('Grille de l’assuré confirmée', 'M9', 'Couverture', '${p['code'] ?? p['id']}', {'grilleAVerifier': true}, {'grilleAVerifier': false, 'par': conf['grilleVerifieePar']});
  AlerteCartesAVerifier.de(m).verifier();
  if (ctx.mounted) ToastsSigh.afficher(ctx, 'Grille confirmée.', type: TypeToast.succes);
}

/// Le libellé de la provenance d'une grille, pour l'écran.
String libelleProvenanceGrille(String provenance, {Object? souscripteur}) => switch (provenance) {
      provenanceGrilleConvention => 'Convention${'${souscripteur ?? ''}'.isEmpty ? '' : ' de $souscripteur'}',
      provenanceGrilleCompagnie => 'Grille de la compagnie',
      provenanceGrilleAssure => 'Grille propre de l’assuré',
      _ => 'Aucune grille',
    };

/// LE BLOC « GRILLE APPLICABLE » DU RÉCAPITULATIF DE LA CAISSE (Q1 à Q6, 11/12/2026) : la provenance (convention, compagnie, grille de l'assuré ou aucune, avec le motif), les
/// lignes en vigueur à la date du jour (taux, plafond), la grille de l'assuré ÉCARTÉE par une convention (dite), la marque « à vérifier ». Les commandes « Saisir la grille »
/// (seulement quand aucune convention ni grille de la compagnie n'existe) et « Nouvelle version de la grille » n'existent qu'avec le droit d'écrire de l'écran ; « Confirmer la
/// grille » qu'avec le geste réservé. Absentes sinon, jamais grisées.
class GrilleApplicableCaisse extends StatelessWidget {
  const GrilleApplicableCaisse({super.key, required this.patient, this.depuisCaisse = true});

  final Fiche patient;
  final bool depuisCaisse;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([m.collection(colGarantiesAssure), m.collection('garanties'), m.collection('souscripteurs'), m.collection('couverturesAssurance')]),
        builder: (context, _) {
          final p = patient;
          final ga = grilleApplicableDuJour(c, p);
          final cou = couvertureEnCoursDe(m, p['id']);
          final sousJacente = provenanceSousJacente(c, p);
          final aVerifier = assGrilleAVerifier(cou) && grilleAssureEnVigueur(c, cou?['id']).isNotEmpty;
          final peutSaisir = c.droit.editer && cou != null && sousJacente == provenanceGrilleAucune;
          final peutVersionner = c.droit.editer && cou != null && sousJacente == provenanceGrilleAssure;
          final peutConfirmer = aVerifier && gestePeutEcran(c, gesteConfirmerGrilleAssure);
          return Column(key: const Key('caisse:grille-applicable'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              const Text('Grille applicable', style: TextStyle(color: JetonsShell.slate800, fontSize: 13, fontWeight: FontWeight.w600)),
              BadgeSigh(libelleProvenanceGrille(ga.provenance, souscripteur: ga.souscripteur?['nom']),
                  key: const Key('caisse:grille-provenance'), ton: ga.existe ? TonSigh.info : TonSigh.neutre),
              if (ga.existe && ga.depuis != null) Text('depuis le ${dateDe(ga.depuis)}', style: const TextStyle(color: JetonsShell.slate500, fontSize: 12)),
              if (aVerifier) const BadgeSigh('Grille à vérifier par l’Assurance', ton: TonSigh.attention, key: Key('caisse:grille-a-verifier')),
              if (peutSaisir)
                BoutonSigh(
                    key: const Key('caisse:grille-saisir'),
                    libelle: 'Saisir la grille',
                    icone: LucideIcons.filePlus,
                    taille: TailleBouton.sm,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => saisirGrilleAssure(context, c, p, depuisCaisse: depuisCaisse)),
              if (peutVersionner)
                BoutonSigh(
                    key: const Key('caisse:grille-version'),
                    libelle: 'Nouvelle version de la grille',
                    icone: LucideIcons.history,
                    taille: TailleBouton.sm,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => saisirGrilleAssure(context, c, p, depuisCaisse: depuisCaisse)),
              if (peutConfirmer)
                BoutonSigh(
                    key: const Key('caisse:grille-confirmer'),
                    libelle: 'Confirmer la grille',
                    icone: LucideIcons.badgeCheck,
                    taille: TailleBouton.sm,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => confirmerGrilleAssure(context, c, p)),
            ]),
            if (ga.motif != null && ga.motif!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(ga.motif!, key: const Key('caisse:grille-motif'), style: const TextStyle(color: JetonsShell.slate500, fontSize: 12)),
            ],
            if (ga.existe) ...[
              const SizedBox(height: 6),
              MiniTableauSigh(key: const Key('caisse:grille-lignes'), colonnes: [
                ColonneMini('Garantie', (g) => '${g['libelle'] ?? g['categorie'] ?? '—'}'),
                ColonneMini('Taux', (g) => '${nombre(nombreOuZero(g['taux']))} %', droite: true),
                ColonneMini('Plafond',
                    (g) => g['plafond'] == null ? 'Sans plafond' : '${money(g['plafond'])} ${(assUnitesPlafond['${g['unitePlafond'] ?? ''}'] ?? '').toLowerCase()}'.trim(),
                    droite: true),
                ColonneMini('Effet', (g) => '${g['dateEffet'] ?? ''}'.isEmpty ? 'Depuis l’ouverture' : dateDe(g['dateEffet'])),
              ], lignes: ga.lignes),
            ],
            if (ga.grilleAssureEcartee.isNotEmpty) ...[
              const SizedBox(height: 6),
              NoteSigh(
                  'La grille propre de l’assuré (${ga.grilleAssureEcartee.length} ligne(s)) n’est pas appliquée : '
                  '${ga.provenance == provenanceGrilleCompagnie ? 'la grille de la compagnie' : 'la convention'} la remplace à cette date. Elle reste écrite.',
                  key: const Key('caisse:grille-ecartee'),
                  ton: TonSigh.neutre),
            ],
          ]);
        });
  }
}
