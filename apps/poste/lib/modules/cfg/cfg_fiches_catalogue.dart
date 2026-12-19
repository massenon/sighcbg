import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../donnees/tarifs_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../fiches/blocs_fiche.dart' show carteFiche, texteFiche, dateHeureFiche;
import 'cft_tarifs.dart' show ouvrirPrixPrestation;

/// LES FICHES ACTE ET ANALYSE MODIFIABLES (Configuration, finitions du 07/12/2026). Ce que la fiche règle, hors prix (le prix a son propre circuit, « Tarifs et prix ») :
///  - l'ACTE : la durée estimée et la catégorie de la cascade des taux d'assurance (une catégorie de garantie EXISTANTE), et « Dupliquer » (nouvelle prestation, même circuit de
///    prix, caractéristiques reprises) ;
///  - l'ANALYSE : la paillasse, le réactif consommé par test, les valeurs de référence par sexe et par tranche d'âge (aucune borne inventée : une borne absente reste VIDE et se dit
///    « à valider par le biologiste »).
/// Toute modification est une NOUVELLE VERSION DATÉE (`caracteristiquesCatalogue`, la mère écrit, ajout seul) : les versions précédentes restent lisibles, rien n'est réécrit.
/// Les règles sont dans le domaine (`configuration/cfg_finitions.dart`). Les commandes sont ABSENTES sans le droit d'éditer.

const _petit = TextStyle(fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic, color: JetonsShell.slate500);

/// Une valeur suivie, en petit, de ce qui manque (« à valider », « non disponible ») : jamais un bandeau.
Widget valeurAvecMention(String valeur, String? mention) => mention == null
    ? Text(valeur)
    : Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [if (valeur.isNotEmpty) Text(valeur), Text(mention, style: _petit)]);

String _jour(ContexteEcran c) => iso(c.aujourdhui);
List<Fiche> _versions(ContexteEcran c) => c.magasin.collection(colCaracteristiquesCatalogue).toutes;

/// Écrit une nouvelle version (refus nommé à l'écran). Rend vrai si la version est écrite.
bool _ecrire(BuildContext ctx, ContexteEcran c, String cible, String code, Map<String, Object?> champs, {required String dateEffet, required String motif, String? libelle}) {
  final r = nouvelleVersionCaracteristiques(
      fiches: _versions(c), cible: cible, code: code, champs: champs, dateEffet: dateEffet, auteur: c.utilisateur, motif: motif, aujourdhui: c.aujourdhui, libelle: libelle);
  if (r.refus != null) {
    ToastsSigh.afficher(ctx, r.refus!.motif, type: TypeToast.erreur, detail: '${r.refus!.code} — ${r.refus!.geste}');
    return false;
  }
  try {
    c.magasin.collection(colCaracteristiquesCatalogue).inserer(r.fiche!);
  } on EcritureRefusee catch (e) {
    ToastsSigh.afficher(ctx, e.motif, type: TypeToast.erreur, detail: 'Les caractéristiques du catalogue s’écrivent au poste mère.');
    return false;
  }
  return true;
}

List<ChampDef> _champsVersion() => const [
      ChampDef(nom: 'dateEffet', libelle: 'Date d’effet de la nouvelle version', type: TypeChamp.date, requis: true, col: ColChamp.demi),
      ChampDef(nom: 'motif', libelle: 'Motif de la modification', type: TypeChamp.textarea, requis: true, col: ColChamp.plein),
    ];

/// La modale commune : un formulaire, une note, « Enregistrer la nouvelle version ».
void _modale(BuildContext ctx, {required String titre, required String sousTitre, required ControleurFormulaire ctl, required bool Function(BuildContext modale, Map<String, Object?> v) enregistrer}) {
  afficherModale<void>(ctx,
      titre: titre,
      sousTitre: sousTitre,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const NoteSigh('Une nouvelle version datée est ajoutée : la version précédente reste lisible et les pièces déjà émises gardent leurs caractéristiques.', icone: LucideIcons.history),
        const SizedBox(height: 12),
        FormulaireSigh(controleur: ctl),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            Builder(
                builder: (modale) => BoutonSigh(
                    key: const Key('cfg-fiche:enregistrer'),
                    libelle: 'Enregistrer la nouvelle version',
                    icone: LucideIcons.save,
                    onPressed: () {
                      final v = ctl.valider();
                      if (v == null) {
                        ToastsSigh.afficher(modale, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                        return;
                      }
                      if (!enregistrer(modale, v)) return;
                      fermer();
                      ToastsSigh.afficher(ctx, 'Nouvelle version enregistrée.', type: TypeToast.succes, detail: 'Elle prend effet le ${dateFR(DateTime.parse('${v['dateEffet']}'))}.');
                    })),
          ]);
}

/// L'historique des versions d'une fiche.
Widget _historique(ContexteEcran c, String cible, String code, String Function(Map<String, Object?> champs) resume) {
  final vs = versionsCaracteristiques(_versions(c), cible, code).reversed.toList();
  return carteFiche(
      'Versions des caractéristiques (${vs.length})',
      MiniTableauSigh(
          colonnes: [
            ColonneMini('Version', (v) => '${v['version'] ?? ''}', droite: true),
            ColonneMini('En vigueur le', (v) => dateFR(DateTime.parse('${v['dateEffet']}'))),
            ColonneMini('Caractéristiques', (v) => resume(v['champs'] is Map ? (v['champs'] as Map).cast<String, Object?>() : const {})),
            ColonneMini('Motif', (v) => texteFiche(v['motif'])),
            ColonneMini('Par', (v) => texteFiche(v['auteur'])),
            ColonneMini('Le', (v) => dateHeureFiche(v['creeLe'])),
          ],
          lignes: vs,
          vide: 'Aucune version : rien n’est encore réglé pour cette fiche.'),
      tableau: true);
}

// =============================================================================================================================================
// L'acte
// =============================================================================================================================================

String _resumeActe(Map<String, Object?> ch) => [
      ch['dureeMinutes'] == null ? 'durée non réglée' : '${ch['dureeMinutes']} min',
      ch['categorieCascade'] == null ? 'catégorie selon le secteur' : libelleCategorieCascade(ch['categorieCascade']),
    ].join(' · ');

/// Les commandes de la fiche acte : « Modifier la durée et la catégorie », « Dupliquer ». Absentes sans le droit d'éditer.
List<({String libelle, IconData icone, String? ecran, VoidCallback? action})> gestesFicheActe(BuildContext ctx, ContexteEcran c, Fiche a, String code) => [
      if (c.droit.editer) (libelle: 'Modifier la durée et la catégorie', icone: LucideIcons.pencil, ecran: null, action: () => modaleCaracteristiquesActe(ctx, c, a, code)),
      if (c.droit.editer) (libelle: 'Dupliquer', icone: LucideIcons.copy, ecran: null, action: () => dupliquerActe(ctx, c, a, code)),
    ];

/// La carte « Durée et catégorie de la cascade » et l'historique des versions.
List<Widget> cartesFicheActe(ContexteEcran c, Fiche a, String code) {
  final v = caracteristiquesEnVigueur(_versions(c), cibleCatalogueActe, code, _jour(c));
  final ch = v?['champs'] is Map ? (v!['champs'] as Map).cast<String, Object?>() : const <String, Object?>{};
  // Ce que la caisse retient AUJOURD'HUI : la catégorie déduite de la nature, du libellé et du secteur (`categorieLigne`).
  final deduite = categorieLigne('acte', '${a['libelle'] ?? ''}', secteur: '${a['secteur'] ?? ''}');
  return [
    carteFiche(
        'Durée et catégorie de la cascade',
        DescListeSigh([
          ('Durée estimée', valeurAvecMention(ch['dureeMinutes'] == null ? '' : '${ch['dureeMinutes']} minutes', ch['dureeMinutes'] == null ? 'non réglée' : null)),
          (
            'Catégorie de la cascade',
            valeurAvecMention(ch['categorieCascade'] == null ? libelleCategorieCascade(deduite) : libelleCategorieCascade(ch['categorieCascade']),
                ch['categorieCascade'] == null ? 'déduite du secteur' : 'réglée, lue par la caisse (sans réglage : ${libelleCategorieCascade(deduite)})')
          ),
          ('Version en vigueur', v == null ? 'aucune' : 'version ${v['version']} du ${dateFR(DateTime.parse('${v['dateEffet']}'))}'),
        ])),
    _historique(c, cibleCatalogueActe, code, _resumeActe),
  ];
}

void modaleCaracteristiquesActe(BuildContext ctx, ContexteEcran c, Fiche a, String code) {
  final ch = champsEnVigueur(_versions(c), cibleCatalogueActe, code, _jour(c));
  final ctl = ControleurFormulaire([
    const ChampDef(nom: 'dureeMinutes', libelle: 'Durée estimée (minutes)', type: TypeChamp.nombre, col: ColChamp.demi, aide: 'Vide : non réglée.'),
    ChampDef(
        nom: 'categorieCascade',
        libelle: 'Catégorie de la cascade des taux',
        type: TypeChamp.select,
        col: ColChamp.demi,
        options: [
          const OptionChamp('', '— Selon le secteur (déduite) —'),
          for (final (k, l) in assCategoriesGarantie) OptionChamp(k, l),
        ],
        aide: 'Les catégories de garantie existantes (Paramètres, « Catégories de garantie d’assurance »).'),
    ..._champsVersion(),
  ], {
    if (ch['dureeMinutes'] != null) 'dureeMinutes': '${ch['dureeMinutes']}',
    'categorieCascade': '${ch['categorieCascade'] ?? ''}',
    'dateEffet': _jour(c),
  });
  _modale(ctx,
      titre: 'Modifier l’acte',
      sousTitre: '${a['libelle'] ?? code} ($code)',
      ctl: ctl,
      enregistrer: (m, v) => _ecrire(m, c, cibleCatalogueActe, code, {...ch, 'dureeMinutes': v['dureeMinutes'], 'categorieCascade': v['categorieCascade']},
          dateEffet: '${v['dateEffet']}', motif: '${v['motif'] ?? ''}', libelle: '${a['libelle'] ?? ''}'));
}

/// « Dupliquer » : une NOUVELLE prestation par le circuit ordinaire du prix (code, libellé, prix : la modale de « Tarifs et prix »), puis les caractéristiques en vigueur reprises
/// en version 1 de la copie. Rien de l'original n'est touché.
void dupliquerActe(BuildContext ctx, ContexteEcran c, Fiche a, String code) {
  final p = TarifsPoste.lire(c.magasin).parCode[code];
  final reprises = champsADupliquer(_versions(c), cibleCatalogueActe, code, _jour(c));
  ouvrirPrixPrestation(ctx, c,
      titre: 'Dupliquer l’acte',
      creation: {
        'libelle': '${a['libelle'] ?? ''} (copie)',
        if (p?['famille'] != null) 'famille': p!['famille'],
        if ('${p?['secteur'] ?? a['secteur'] ?? ''}'.isNotEmpty) 'secteur': '${p?['secteur'] ?? a['secteur']}',
      },
      apres: (nouveau) {
        if (reprises.isEmpty || nouveau == code) return;
        _ecrire(ctx, c, cibleCatalogueActe, nouveau, reprises, dateEffet: _jour(c), motif: 'Dupliqué de l’acte $code');
      });
}

// =============================================================================================================================================
// L'analyse
// =============================================================================================================================================

/// Les variables de résultat de l'analyse (examen du catalogue du laboratoire relié par son code ou sa désignation) : (code, libellé, unité).
List<(String, String, String)> variablesDeLAnalyse(Magasin m, Fiche a) {
  final examens = m.collection('examensLabo').actives;
  final ex = codeExamenDe({'analyse': a['designation'], 'analyseCode': a['code']}, examens);
  if (ex == null) return const [];
  return [
    for (final v in m.collection('variablesLabo').actives)
      if ('${v['examen']}' == ex && v['accompagnement'] != true && v['type'] != 'texte') ('${v['code']}', '${v['libelle'] ?? v['code']}', '${v['unite'] ?? ''}'),
  ];
}

String _resumeAnalyse(Map<String, Object?> ch) {
  final refs = ch['valeursReference'] is List ? (ch['valeursReference'] as List).length : 0;
  final rea = ch['reactifs'] is List ? (ch['reactifs'] as List).length : 0;
  return [
    ch['paillasse'] == null ? 'paillasse non réglée' : 'paillasse ${ch['paillasse']}',
    '$rea réactif(s)',
    '$refs ligne(s) de référence',
  ].join(' · ');
}

/// Les commandes de la fiche analyse. Absentes sans le droit d'éditer.
List<({String libelle, IconData icone, String? ecran, VoidCallback? action})> gestesFicheAnalyse(BuildContext ctx, ContexteEcran c, Fiche a) => [
      if (c.droit.editer) (libelle: 'Paillasse et réactif', icone: LucideIcons.pencil, ecran: null, action: () => modalePaillasse(ctx, c, a)),
      if (c.droit.editer) (libelle: 'Ajouter une valeur de référence', icone: LucideIcons.plus, ecran: null, action: () => modaleValeurReference(ctx, c, a, null)),
    ];

List<Widget> cartesFicheAnalyse(BuildContext ctx, ContexteEcran c, Fiche a) {
  final code = '${a['code']}';
  final v = caracteristiquesEnVigueur(_versions(c), cibleCatalogueAnalyse, code, _jour(c));
  final ch = v?['champs'] is Map ? (v!['champs'] as Map).cast<String, Object?>() : const <String, Object?>{};
  final produits = c.magasin.collection('produits').toutes;
  final reactifs = [for (final r in (ch['reactifs'] as List? ?? const [])) if (r is Map) r.cast<String, Object?>()];
  final refs = [for (final r in (ch['valeursReference'] as List? ?? const [])) if (r is Map) r.cast<String, Object?>()];
  final vars = {for (final x in variablesDeLAnalyse(c.magasin, a)) x.$1: x};
  String nomProduit(Object? id) {
    final p = produits.where((x) => x['id'] == id).firstOrNull;
    return p == null ? '$id (introuvable au stock)' : '${p['designation']} (${p['code'] ?? ''})';
  }

  return [
    carteFiche(
        'Paillasse et réactif',
        DescListeSigh([
          ('Paillasse', valeurAvecMention('${ch['paillasse'] ?? ''}', ch['paillasse'] == null ? 'non réglée' : null)),
          (
            'Réactif consommé par test',
            reactifs.isEmpty
                ? valeurAvecMention('', 'non réglé')
                : Text([for (final r in reactifs) '${nomProduit(r['produitId'])} : ${texteBorne(r['quantiteParTest'])} ${r['unite'] ?? ''}'.trim()].join(' ; '))
          ),
          ('Version en vigueur', v == null ? 'aucune' : 'version ${v['version']} du ${dateFR(DateTime.parse('${v['dateEffet']}'))}'),
        ])),
    carteFiche(
        'Valeurs de référence par sexe et par âge (${refs.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Variable', (r) => vars[r['variable']]?.$2 ?? '${r['variable']}'),
              ColonneMini('Sexe', (r) => sexesValeursReference.where((s) => s.$1 == r['sexe']).firstOrNull?.$2 ?? 'Tous'),
              ColonneMini('Âge', (r) => texteTrancheAge(r['ageMin'], r['ageMax'])),
              ColonneMini('Borne basse', (r) => texteBorne(r['basse']), rendu: (r) => r['basse'] == null ? const Text(borneAValiderBiologiste, style: _petit) : Text(texteBorne(r['basse']))),
              ColonneMini('Borne haute', (r) => texteBorne(r['haute']), rendu: (r) => r['haute'] == null ? const Text(borneAValiderBiologiste, style: _petit) : Text(texteBorne(r['haute']))),
              ColonneMini('Unité', (r) => texteFiche(r['unite'])),
              ColonneMini('Seuils critiques', (r) => r['critiqueBasse'] == null && r['critiqueHaute'] == null
                  ? '—'
                  : [if (r['critiqueBasse'] != null) '< ${texteBorne(r['critiqueBasse'])}', if (r['critiqueHaute'] != null) '> ${texteBorne(r['critiqueHaute'])}'].join(' · ')),
              if (c.droit.editer)
                ColonneMini('', (r) => '',
                    rendu: (r) => Row(mainAxisSize: MainAxisSize.min, children: [
                          BoutonIcone(icone: LucideIcons.pencil, libelle: 'Modifier la ligne', onPressed: () => modaleValeurReference(ctx, c, a, refs.indexOf(r))),
                          BoutonIcone(icone: LucideIcons.archive, libelle: 'Retirer la ligne (nouvelle version)', onPressed: () => modaleRetirerReference(ctx, c, a, refs.indexOf(r))),
                        ])),
            ],
            lignes: refs,
            vide: 'Aucune valeur de référence par sexe ou par âge : les bornes générales des variables (Laboratoire, « Valeurs de référence ») s’appliquent.'),
        tableau: true),
    _historique(c, cibleCatalogueAnalyse, code, _resumeAnalyse),
  ];
}

void modalePaillasse(BuildContext ctx, ContexteEcran c, Fiche a) {
  final code = '${a['code']}';
  final ch = champsEnVigueur(_versions(c), cibleCatalogueAnalyse, code, _jour(c));
  final reactifs = catReactifs(c.magasin.collection('produits').actives);
  final actuel = (ch['reactifs'] as List?)?.whereType<Map>().firstOrNull;
  // Les paillasses déjà saisies et les sections du bulletin : des suggestions, la saisie reste libre (aucune liste inventée).
  final deja = <String>{
    for (final f in _versions(c))
      if (f['champs'] is Map && '${(f['champs'] as Map)['paillasse'] ?? ''}'.isNotEmpty) '${(f['champs'] as Map)['paillasse']}',
    for (final s in catSections) s.libelle,
  }.toList()
    ..sort();
  final ctl = ControleurFormulaire([
    ChampDef(nom: 'paillasse', libelle: 'Paillasse', col: ColChamp.plein, suggestions: deja, aide: 'Vide : non réglée.'),
    ChampDef(
        nom: 'produitId',
        libelle: 'Réactif consommé',
        type: TypeChamp.select,
        col: ColChamp.demi,
        options: [const OptionChamp('', '— Aucun —'), for (final p in reactifs) OptionChamp('${p['id']}', '${p['designation']} (${p['code'] ?? ''})')]),
    const ChampDef(nom: 'quantiteParTest', libelle: 'Quantité par test', type: TypeChamp.nombre, col: ColChamp.demi, aide: 'Dans l’unité de détail du réactif.'),
    ..._champsVersion(),
  ], {
    'paillasse': '${ch['paillasse'] ?? ''}',
    'produitId': '${actuel?['produitId'] ?? ''}',
    if (actuel?['quantiteParTest'] != null) 'quantiteParTest': '${actuel!['quantiteParTest']}',
    'dateEffet': _jour(c),
  });
  _modale(ctx, titre: 'Paillasse et réactif', sousTitre: '${a['designation']} ($code)', ctl: ctl, enregistrer: (m, v) {
    final pid = '${v['produitId'] ?? ''}';
    final p = reactifs.where((x) => '${x['id']}' == pid).firstOrNull;
    return _ecrire(m, c, cibleCatalogueAnalyse, code,
        {...ch, 'paillasse': v['paillasse'], 'reactifs': pid.isEmpty ? null : [{'produitId': pid, 'quantiteParTest': v['quantiteParTest'], if (p?['unite'] != null) 'unite': p!['unite']}]},
        dateEffet: '${v['dateEffet']}', motif: '${v['motif'] ?? ''}', libelle: '${a['designation'] ?? ''}');
  });
}

/// Ajoute ([index] nul) ou modifie une ligne de valeurs de référence : une nouvelle version porte toutes les lignes.
void modaleValeurReference(BuildContext ctx, ContexteEcran c, Fiche a, int? index) {
  final code = '${a['code']}';
  final ch = champsEnVigueur(_versions(c), cibleCatalogueAnalyse, code, _jour(c));
  final refs = [for (final r in (ch['valeursReference'] as List? ?? const [])) if (r is Map) r.cast<String, Object?>()];
  final ligne = index == null || index < 0 || index >= refs.length ? null : refs[index];
  final vars = variablesDeLAnalyse(c.magasin, a);
  final ctl = ControleurFormulaire([
    vars.isEmpty
        ? const ChampDef(nom: 'variable', libelle: 'Variable (code)', requis: true, col: ColChamp.demi, aide: 'Aucune variable de résultat n’est reliée à cette analyse au laboratoire.')
        : ChampDef(nom: 'variable', libelle: 'Variable', type: TypeChamp.select, requis: true, col: ColChamp.demi, options: [for (final v in vars) OptionChamp(v.$1, v.$2)]),
    ChampDef(nom: 'sexe', libelle: 'Sexe', type: TypeChamp.select, requis: true, col: ColChamp.demi, options: [for (final (k, l) in sexesValeursReference) OptionChamp(k, l)]),
    const ChampDef(nom: 'ageMin', libelle: 'Âge minimal (ans)', type: TypeChamp.nombre, col: ColChamp.demi, aide: 'Vide : dès la naissance.'),
    const ChampDef(nom: 'ageMax', libelle: 'Âge maximal (ans, exclu)', type: TypeChamp.nombre, col: ColChamp.demi, aide: 'Vide : sans limite.'),
    const ChampDef(nom: 'basse', libelle: 'Borne basse', type: TypeChamp.nombre, col: ColChamp.demi, aide: 'Vide : à valider par le biologiste.'),
    const ChampDef(nom: 'haute', libelle: 'Borne haute', type: TypeChamp.nombre, col: ColChamp.demi, aide: 'Vide : à valider par le biologiste.'),
    const ChampDef(nom: 'unite', libelle: 'Unité', col: ColChamp.demi),
    // Les SEUILS CRITIQUES (valeurs paniques, Spécification Laboratoire 08/12/2026) : facultatifs, jamais proposés ; vides, aucune alerte critique.
    const ChampDef(nom: 'critiqueBasse', libelle: 'Seuil critique bas', type: TypeChamp.nombre, col: ColChamp.demi, aide: 'Vide : aucune alerte critique. Saisi par le biologiste.'),
    const ChampDef(nom: 'critiqueHaute', libelle: 'Seuil critique haut', type: TypeChamp.nombre, col: ColChamp.demi, aide: 'Vide : aucune alerte critique. Saisi par le biologiste.'),
    ..._champsVersion(),
  ], {
    'variable': '${ligne?['variable'] ?? (vars.isEmpty ? '' : vars.first.$1)}',
    'sexe': '${ligne?['sexe'] ?? 'tous'}',
    for (final k in ['ageMin', 'ageMax', 'basse', 'haute', 'critiqueBasse', 'critiqueHaute']) if (ligne?[k] != null) k: '${ligne![k]}',
    'unite': '${ligne?['unite'] ?? (vars.isEmpty ? '' : vars.first.$3)}',
    'dateEffet': _jour(c),
  });
  _modale(ctx,
      titre: ligne == null ? 'Ajouter une valeur de référence' : 'Modifier une valeur de référence',
      sousTitre: '${a['designation']} ($code) — aucune borne n’est proposée d’office',
      ctl: ctl, enregistrer: (m, v) {
    final nouvelle = {for (final k in ['variable', 'sexe', 'ageMin', 'ageMax', 'basse', 'haute', 'unite', 'critiqueBasse', 'critiqueHaute']) k: v[k]};
    final lignes = [...refs];
    if (ligne == null) {
      lignes.add(nouvelle);
    } else {
      lignes[index!] = nouvelle;
    }
    return _ecrire(m, c, cibleCatalogueAnalyse, code, {...ch, 'valeursReference': lignes}, dateEffet: '${v['dateEffet']}', motif: '${v['motif'] ?? ''}', libelle: '${a['designation'] ?? ''}');
  });
}

/// Retire une ligne : une NOUVELLE version sans elle (les versions précédentes la gardent ; rien n'est supprimé).
void modaleRetirerReference(BuildContext ctx, ContexteEcran c, Fiche a, int index) {
  final code = '${a['code']}';
  final ch = champsEnVigueur(_versions(c), cibleCatalogueAnalyse, code, _jour(c));
  final refs = [for (final r in (ch['valeursReference'] as List? ?? const [])) if (r is Map) r.cast<String, Object?>()];
  if (index < 0 || index >= refs.length) return;
  final ctl = ControleurFormulaire(_champsVersion(), {'dateEffet': _jour(c)});
  _modale(ctx,
      titre: 'Retirer une valeur de référence',
      sousTitre: '${refs[index]['variable']} — ${texteTrancheAge(refs[index]['ageMin'], refs[index]['ageMax'])}',
      ctl: ctl,
      enregistrer: (m, v) =>
          _ecrire(m, c, cibleCatalogueAnalyse, code, {...ch, 'valeursReference': [...refs]..removeAt(index)}, dateEffet: '${v['dateEffet']}', motif: '${v['motif'] ?? ''}'));
}
