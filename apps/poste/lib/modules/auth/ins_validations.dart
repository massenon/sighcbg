import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../cfg/cfg_regles_versionnees.dart' show clesReglesToujoursMontrees;
import '../m13/qual_validations.dart' show ecranDeFamille;

/// LA SECTION « VALIDATIONS » DE LA MODALE « CONFIGURATIONS À FAIRE AVANT L'UTILISATION » (Direction, 08/12/2026) : elle RENVOIE vers chaque écran où quelque chose se
/// valide (ou se contresigne). Elle ne valide rien : chaque entrée ouvre l'écran par la navigation de la coque. Une entrée dont l'écran n'est pas ouvert au profil
/// connecté est ABSENTE (jamais grisée).
///
/// LE COMPTEUR est LU dans le magasin à chaque affichage, par les mêmes fonctions du domaine que les écrans visés (moteur des familles à valider, statut des
/// paramètres versionnés, état de la configuration fiscale, versions de l'AIB, visa des PV). Quand rien ne permet de le calculer (file non amorcée sur ce poste, écran
/// sans état « en attente »), il n'y a PAS de compteur : jamais un chiffre inventé.
///
/// « À CONTRESIGNER » (validations du 08/12/2026) : une valeur adoptée par la Direction dont la contresignature du professionnel nommé reste à recueillir. Elle se
/// reconnaît à sa SOURCE (définition du paramètre, ou fiche marquée) qui le dit ; pour un paramètre, elle tombe dès qu'une validation vise la version en vigueur.

/// Le compte d'un écran : [attente] (à valider ; `null` : non calculable) et [contresigner] (valeurs adoptées, contresignature à recueillir).
class CompteValidations {
  const CompteValidations({this.attente, this.contresigner = 0});
  final int? attente;
  final int contresigner;

  CompteValidations operator +(CompteValidations o) =>
      CompteValidations(attente: attente == null && o.attente == null ? null : (attente ?? 0) + (o.attente ?? 0), contresigner: contresigner + o.contresigner);
}

/// Une entrée de la section : l'écran visé, son libellé, ce qui s'y valide et par qui, et son compteur (`null` : aucun compteur).
class EntreeValidation {
  const EntreeValidation(this.ecran, this.libelle, this.role, [this.compter]);
  final String ecran;
  final String libelle;
  final String role;
  final CompteValidations Function(Magasin m, DateTime jour)? compter;
}

bool _ditContresigner(Object? texte) => '${texte ?? ''}'.toLowerCase().contains('contresign');

/// Les familles du moteur des validations (`valFamilles`) dont l'écran est [ecran] : à valider, et parmi elles celles dont la fiche dit « à contresigner ».
/// Une famille non amorcée (aucune fiche, collections vides sur ce poste) n'a pas de compte.
CompteValidations _familles(Magasin m, String ecran) {
  List<Map<String, Object?>> lire(String n) => m.collection(n).toutes;
  var total = const CompteValidations();
  for (final f in valFamilles) {
    if (ecranDeFamille(f.ecran) != ecran) continue;
    final arts = valArtefactsDe(f, lire);
    if (f.mode != 'fiche' && arts.isEmpty && f.collections.every((n) => lire(n).isEmpty)) continue;
    var attente = 0, contresigner = 0;
    for (final a in arts) {
      if (!a.enAttente) continue;
      if (_ditContresigner(a.rec?['motifAValider']) || _ditContresigner(a.rec?['source'])) {
        contresigner++;
      } else {
        attente++;
      }
    }
    total = total + CompteValidations(attente: attente, contresigner: contresigner);
  }
  return total;
}

/// Les paramètres versionnés : à valider (statut « À valider » de la version en vigueur) et à contresigner (défaut adopté par la Direction, dont la source dit la
/// contresignature, sans validation de la version en vigueur). [cles] : restreint à ces clés ; [famille] : à cette famille.
CompteValidations _parametres(Magasin m, DateTime jour, {Set<String>? cles, String? famille}) {
  final versions = <String, List<Parametre>>{};
  for (final f in m.collection(parCollectionParametres).actives) {
    versions.putIfAbsent('${f['cle']}', () => []).add(Parametre.fromJson(f));
  }
  final validations = m.collection(colValidationsParametres).toutes;
  final date = parametreDateIso(jour);
  var attente = 0, contresigner = 0;
  for (final d in definitionsParametres) {
    if (parFamillesReglageDedie.contains(d.famille)) continue;
    if (famille != null && d.famille != famille) continue;
    if (cles != null && !cles.contains(d.cle)) continue;
    final s = statutParametre(d.cle, versions[d.cle] ?? const [], validations, date, definition: d);
    if (!s.valide) {
      attente++;
    } else if (s.validePar == null && (_ditContresigner(d.source) || _ditContresigner(d.aide))) {
      contresigner++;
    }
  }
  return CompteValidations(attente: attente, contresigner: contresigner);
}

/// Les règles que montre l'écran « Règles métier versionnées » : les règles toujours montrées, plus celles qui ont au moins une version enregistrée.
CompteValidations _regles(Magasin m, DateTime jour) =>
    _parametres(m, jour, cles: {...clesReglesToujoursMontrees, for (final f in m.collection(parCollectionParametres).actives) '${f['cle']}'});

CompteValidations _identite(Magasin m, DateTime jour) =>
    CompteValidations(attente: cfbEtatIdentite(m.collection('identiteLegale').toutes, jour).etat == 'valide' ? 0 : 1);

CompteValidations _comptabilite(Magasin m, DateTime jour) =>
    CompteValidations(
        attente: cfbEtatObligations(m.collection('obligationsFiscales').toutes, m.collection('historiqueObligations').toutes).etat == 'valide' ? 0 : 1) +
    _familles(m, 'cfg-comptabilite');

/// Les deux validations de l'AIB (comptes, base de la retenue) : une version en vigueur sans décideur (la graine) est à valider.
CompteValidations _aib(Magasin m, DateTime jour) {
  final fiches = m.collection(cpaCollection).actives;
  var n = 0;
  for (final r in const [cpaRubriqueComptes, cpaRubriqueBase]) {
    final f = cpaFicheALaDate(fiches, r, jour);
    if (f == null || '${f['decideur'] ?? ''}'.trim().isEmpty) n++;
  }
  return CompteValidations(attente: n);
}

/// Le catalogue de l'imagerie : la famille du moteur, plus les catégories BI-RADS à contresigner par le radiologue (fiches marquées ; une modalité sans catégorie
/// tenue propose la graine ACR, à contresigner elle aussi).
CompteValidations _imagerie(Magasin m, DateTime jour) {
  final cats = m.collection(colCategoriesBirads).actives;
  var contresigner = cats.where((x) => x['aValider'] == true || '${x['aValider']}' == 'true').length;
  for (final mod in biradsModalites.keys) {
    if (!cats.any((x) => x['modalite'] == mod)) contresigner += biradsGraineAcr.length;
  }
  return _familles(m, 'cfg-imagerie-catalogue') + CompteValidations(attente: 0, contresigner: contresigner);
}

/// Les PV de réception des réactifs qui attendent le visa du biologiste.
CompteValidations _pvReactifs(Magasin m, DateTime jour) => CompteValidations(
    attente: m.collection('pvReceptions').actives.where((r) => r['nature'] == natureReactifs && r['visaBiologiste'] is! Map).length);

/// Une file de gestes du centre des validations (`qualFilesValidation`) : son compte, `null` tant qu'elle n'est pas amorcée.
CompteValidations Function(Magasin, DateTime) _file(String ecran) => (m, jour) {
      final files = qualFilesValidation(
          demandesAnalyses: m.collection('demandesAnalyses').toutes,
          ecritures: m.collection('ecritures').toutes,
          besoinsToutes: m.collection('besoins').toutes,
          commandesToutes: m.collection('commandes').toutes,
          factures: const [],
          resultatsImagerie: const [],
          echeancesFiscales: const [],
          aujourdhui: parametreDateIso(jour));
      return CompteValidations(attente: files.where((f) => f.ecran == ecran).firstOrNull?.compte);
    };

CompteValidations Function(Magasin, DateTime) _famillesDe(String ecran) => (m, _) => _familles(m, ecran);

/// L'INVENTAIRE des écrans de validation (08/12/2026), dans l'ordre de la mise en service : la configuration fiscale et comptable d'abord, puis les paramètres, les
/// référentiels des professionnels, enfin les gestes du quotidien. Toute famille du moteur des validations y a son écran (garde : `ins_validations_test`).
final List<EntreeValidation> entreesValidations = [
  const EntreeValidation('cfg-fiscalite', 'Paramètres fiscaux (identité légale)',
      'La Direction ou l’administrateur valide l’identité légale (IFU, RCCM, régime de TVA) imprimée sur toutes les pièces.', _identite),
  const EntreeValidation('cfg-comptabilite', 'Paramètres comptables & obligations',
      'Obligations fiscales et sociales, redevances ORTB et barème de l’ITS : validés par la Direction.', _comptabilite),
  const EntreeValidation('cfg-validations-aib', 'Validations de l’AIB',
      'Comptes de l’AIB et base de la retenue sur les factures fournisseurs : une décision datée (décideur, motif).', _aib),
  EntreeValidation('m12-aib', 'Acompte sur impôt (AIB)', 'Barème de l’AIB tenu en base : à valider par la Direction.', _famillesDe('m12-aib')),
  const EntreeValidation('mecef-config', 'Configuration fiscale (MECeF, e-MECeF)',
      'Réglages du boîtier, de l’e-MECeF et de l’imprimante de caisse : valeurs d’attente à valider avec le pilote livré.', _mecef),
  const EntreeValidation('cfg-regles', 'Règles métier versionnées',
      'Chaque règle porte son statut « Validé » ou « À valider » ; la validation vise la version en vigueur.', _regles),
  const EntreeValidation('cfg-systeme', 'Paramètres système (onglet Paramètres)',
      'Tous les paramètres datés, dont les bornes vitales et les comptes adoptés par la Direction : à valider, ou à contresigner par le professionnel nommé.',
      _tousParametres),
  EntreeValidation('cfg-tarifs', 'Tarifs et prix (valeurs d’attente)', 'Tarifs des actes et des analyses à confirmer par la Direction.', _famillesDe('cfg-tarifs')),
  const EntreeValidation('m5-valeurs-reference', 'Valeurs de référence du laboratoire',
      'Bornes suppléées et seuils de variation : arrêtés par le biologiste, un à la fois, avec leur motif.', _labo),
  const EntreeValidation('cfg-imagerie-catalogue', 'Catalogue de l’imagerie et BI-RADS',
      'Examens et variables de l’imagerie ; catégories BI-RADS à contresigner par le radiologue.', _imagerie),
  EntreeValidation('m2-pathologies', 'Pathologies (tableau de morbidité)', 'Référentiel des pathologies : validé par le médecin désigné.', _famillesDe('m2-pathologies')),
  EntreeValidation('m3-bloc-checklist', 'Check-listes du bloc', 'Check-listes d’entrée et de sortie, échelles ASA et Mallampati : validées par l’équipe du bloc.',
      _famillesDe('m3-bloc-checklist')),
  EntreeValidation('m6-produits', 'Valorisation des références reprises', 'Prix de revient des références reprises : validés par la Direction.', _famillesDe('m6-produits')),
  EntreeValidation('m12-tableau-decisionnel', 'Objectifs de pilotage', 'Cibles du tableau de bord décisionnel : validées par la Direction.',
      _famillesDe('m12-tableau-decisionnel')),
  EntreeValidation('m12-seuil-rentabilite', 'Répartition fixe et variable des charges', 'Répartition proposée des comptes de charge : validée par la Direction.',
      _famillesDe('m12-seuil-rentabilite')),
  EntreeValidation('m10-badges-modeles', 'Modèles de badge', 'Modèles de badge du personnel : validés par la Direction.', _famillesDe('m10-badges-modeles')),
  EntreeValidation('cfg-notifications', 'Modèles de messages', 'Modèles des messages envoyés : validés par la Direction.', _famillesDe('cfg-notifications')),
  EntreeValidation('adm-enquetes', 'Modèles d’enquête', 'Questionnaires et enquêtes : validés par la Direction.', _famillesDe('adm-enquetes')),
  const EntreeValidation('m7-pv-reception-reactifs', 'PV de réception — réactifs',
      'Visa du biologiste : un réactif ne s’utilise pas au laboratoire avant le visa.', _pvReactifs),
  EntreeValidation('m7-besoins', 'Bons d’expression de besoins', 'Visa du chef de service, puis validation de la Direction.', _file('m7-besoins')),
  EntreeValidation('m7-commandes', 'Bons de commande', 'Commandes fournisseur à valider par la Direction.', _file('m7-commandes')),
  const EntreeValidation('m7-factures-fournisseurs', 'Factures fournisseurs',
      'Rapprochement, puis validation et comptabilisation d’une facture avant son règlement.'),
  const EntreeValidation('m8-recettes', 'Remises au-delà du plafond',
      'État des remises accordées (bouton « Remises accordées ») : au-delà du plafond, la remise porte la validation de la Direction.'),
  EntreeValidation('m12-ecritures', 'Écritures comptables', 'Écritures en brouillon à valider par le comptable.', _file('m12-ecritures')),
  EntreeValidation('m5-resultats', 'Résultats du laboratoire', 'Résultats à valider biologiquement par le biologiste.', _file('m5-resultats')),
  const EntreeValidation('m11-validation', 'Validation de la paie', 'La paie soumise par les ressources humaines : validée par la Direction avant diffusion.'),
  const EntreeValidation('ged-workflow', 'Workflow de validation des documents', 'Circuit de validation des documents de la gestion documentaire.'),
  const EntreeValidation('adm-validations', 'Validations en attente', 'Le centre qui classe tout ce qui attend une validation, par poste et par responsable.'),
];

CompteValidations _mecef(Magasin m, DateTime jour) => _parametres(m, jour, famille: 'mecef');
CompteValidations _tousParametres(Magasin m, DateTime jour) => _parametres(m, jour);
CompteValidations _labo(Magasin m, DateTime jour) =>
    _familles(m, 'm5-valeurs-reference') + CompteValidations(attente: seuilsEnAttente(m.collection('seuilsDelta').actives).total);

/// La section « Validations » : une entrée par écran OUVERT au profil ; aucune entrée ouverte, aucune section.
///
/// REPLIABLE (décision de l'utilisateur du 10/12/2026) : TOUJOURS repliée par défaut (décision du 11/12/2026 : elle ne s'ouvre plus d'elle-même quand il reste quelque chose à
/// contresigner), son titre garde les compteurs (« Validations : 3 à contresigner ») ; le choix replié / déplié de l'agent est mémorisé sur le poste ([depliee], [surBascule] :
/// préférence locale, jamais synchronisée) et l'emporte ensuite. Son comportement ne change pas : mêmes entrées, mêmes compteurs, même navigation.
class SectionValidations extends StatefulWidget {
  const SectionValidations({super.key, required this.magasin, required this.ouvert, required this.aller, this.dansEtape = false, this.depliee, this.surBascule});
  final Magasin magasin;
  final bool Function(String ecran) ouvert;
  final void Function(String ecran) aller;

  /// Rangé DANS l'étape « 2. Configurer la clinique » (Direction, 09/12/2026) : un bloc intérieur (fond atténué, sans marge basse) plutôt qu'une section à part.
  final bool dansEtape;

  /// Le choix mémorisé sur le poste (`null` : aucun ; replié).
  final bool? depliee;

  /// Appelé à chaque bascule, pour mémoriser le choix.
  final ValueChanged<bool>? surBascule;

  @override
  State<SectionValidations> createState() => _EtatSectionValidations();
}

/// Le titre du bloc, avec ses compteurs : « Validations : 2 à valider · 3 à contresigner », « Validations : rien en attente », ou « Validations » quand aucun compte n'est calculable.
String titreValidations(Iterable<CompteValidations?> comptes) {
  final lus = comptes.whereType<CompteValidations>().toList();
  if (lus.isEmpty) return 'Validations';
  final attente = lus.fold<int>(0, (a, n) => a + (n.attente ?? 0));
  final contresigner = lus.fold<int>(0, (a, n) => a + n.contresigner);
  final parts = [if (attente > 0) '${nombre(attente)} à valider', if (contresigner > 0) '${nombre(contresigner)} à contresigner'];
  return 'Validations : ${parts.isEmpty ? 'rien en attente' : parts.join(' · ')}';
}

class _EtatSectionValidations extends State<SectionValidations> {
  bool? _choix;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final entrees = [for (final e in entreesValidations) if (w.ouvert(e.ecran)) e];
    if (entrees.isEmpty) return const SizedBox.shrink();
    final jour = w.magasin.horloge();
    final comptes = [for (final e in entrees) e.compter?.call(w.magasin, jour)];
    // TOUJOURS replié par défaut (décision de l'utilisateur du 11/12/2026) : il ne s'ouvre plus de lui-même quand il reste quelque chose à contresigner ; le titre le dit.
    final ouvert = _choix ?? w.depliee ?? false;
    void basculer() {
      setState(() => _choix = !ouvert);
      w.surBascule?.call(!ouvert);
    }

    return Container(
        key: const Key('ins:validations'),
        margin: EdgeInsets.only(bottom: w.dansEtape ? 0 : 12),
        padding: EdgeInsets.all(w.dansEtape ? 12 : 16),
        decoration: BoxDecoration(
            color: w.dansEtape ? JetonsShell.slate50 : Colors.white, border: Border.all(color: JetonsShell.slate200), borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(
              button: true,
              expanded: ouvert,
              child: InkWell(
                  key: const Key('ins:validations-entete'),
                  onTap: basculer,
                  child: Row(children: [
                    Icon(ouvert ? LucideIcons.chevronDown : LucideIcons.chevronRight, size: 16, color: JetonsShell.slate600),
                    const SizedBox(width: 6),
                    Expanded(
                        child: Text(titreValidations(comptes),
                            key: const Key('ins:validations-titre'),
                            style: const TextStyle(color: JetonsShell.slate900, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600))),
                    Text(ouvert ? 'Replier' : 'Déplier', style: const TextStyle(color: JetonsShell.navy700, fontSize: 12, fontWeight: FontWeight.w500)),
                  ]))),
          if (ouvert) ...[
            const SizedBox(height: 4),
            const Text(
                'Les écrans où une valeur se valide ou se contresigne. Rien ne se valide ici : chaque ligne ouvre l’écran, où la personne qui engage sa responsabilité fait le geste. '
                'Le compte est lu dans la base ; une ligne sans compte n’a pas d’état « en attente » calculable sur ce poste.',
                style: TextStyle(color: JetonsShell.slate600, fontSize: 12, height: 16 / 12)),
            const SizedBox(height: 12),
            for (final (i, e) in entrees.indexed) _entree(e, comptes[i]),
          ],
        ]));
  }

  Widget _entree(EntreeValidation e, CompteValidations? n) => Padding(
      key: Key('ins:validation-${e.ecran}'),
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          BoutonSigh(
              key: Key('ins:valider-ouvrir-${e.ecran}'),
              libelle: e.libelle,
              variante: VarianteBouton.secondaire,
              taille: TailleBouton.sm,
              icone: LucideIcons.externalLink,
              onPressed: () => widget.aller(e.ecran)),
          if (n != null) ...[
            if ((n.attente ?? 0) > 0) BadgeSigh('${nombre(n.attente)} à valider', key: Key('ins:validation-attente-${e.ecran}'), ton: TonSigh.attention),
            if (n.contresigner > 0) BadgeSigh('${nombre(n.contresigner)} à contresigner', key: Key('ins:validation-contresigner-${e.ecran}'), ton: TonSigh.attention),
            if (n.attente == 0 && n.contresigner == 0) BadgeSigh('Rien en attente', key: Key('ins:validation-ajour-${e.ecran}'), ton: TonSigh.succes),
          ],
        ]),
        const SizedBox(height: 2),
        Text(e.role, style: const TextStyle(color: JetonsShell.slate600, fontSize: 12, height: 16 / 12)),
      ]));
}
