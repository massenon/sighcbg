import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../fiches/blocs_fiche.dart' show ouvrirFiche;
import '../m2/praticiens_commun.dart' show praticiens, qualitePraticien;

/// `m14-soignants` — « Prescripteurs & exécutants de soins » (Personnel de soins, Direction 06/12/2026, S18).
///
/// LA LISTE CONSOLIDÉE : le personnel RH dont la fonction prescrit ou exécute (capacités LUES de la table par fonction) ∪ les soignants habilités ∪ les intervenants
/// EXTERNES (radiologue, échographiste, biologiste vacataire, prescripteur extérieur), SANS DOUBLON. Une seule source : `praticiens()` de `m2/praticiens_commun.dart`, la
/// même lecture que les listes « Prescripteur », « Exécutant », « Réalisé par » du parcours ; cet écran n'en recopie aucune règle. Le personnel d'abord, les externes en
/// dernier (`paiOrdonnerIntervenants`).
///
/// La fiche de soignant ne porte que ce que le dossier RH ne dit pas : habilitations, secteurs, spécialité, N° d'inscription à l'Ordre (imprimé par `numeroOrdreDe`).
/// Un agent RH sans fiche de soignant reçoit la sienne au premier réglage de ses habilitations. RG-14 : une fiche s'archive (motif journalisé), jamais supprimée ; un
/// agent RH ne s'archive pas d'ici (son dossier appartient aux Ressources humaines).
class EcranSoignants extends StatelessWidget with EcranMaquette {
  const EcranSoignants({super.key});

  @override
  String get description => 'Qui prescrit, qui exécute les soins, et dans quels secteurs.';

  @override
  String get regle =>
      'Les capacités d’un agent du personnel sont lues de sa fonction (table des habilitations métier) ; une fiche de soignant les précise ou les coupe. Le contrôle est appliqué par le moteur de parcours et non par l’écran : une prescription venue d’ailleurs serait refusée de la même façon.';

  @override
  Widget build(BuildContext context) => const _VueSoignants();
}

class _VueSoignants extends StatefulWidget {
  const _VueSoignants();
  @override
  State<_VueSoignants> createState() => _VueSoignantsState();
}

/// Une ligne de la liste consolidée : la fiche de [praticiens] enrichie de ce que l'écran affiche (matricule, service, catégorie, origine, rôle).
Fiche ligneIntervenant(Magasin m, Fiche f) {
  final pid = '${f['personnelId'] ?? ''}';
  final agent = pid.isEmpty ? null : m.collection('personnel').toutes.where((p) => '${p['id']}' == pid).firstOrNull;
  final code = qualitePraticien(f);
  final q = secQualite(code);
  return {
    ...f,
    'matricule': '${agent?['matricule'] ?? ''}'.isEmpty ? '—' : '${agent?['matricule']}',
    'service': '${agent?['service'] ?? f['structure'] ?? ''}',
    'categorie': code,
    'categorieLibelle': q != null ? '${q['label']}' : FonctionsClinique.libelle(code),
    'specialite': '${f['specialite'] ?? agent?['specialite'] ?? ''}',
    'origineCode': paiOrigineIntervenant(f),
    'role': paiRoleClinique(f),
    'aFiche': f['origine'] != 'personnel',
  };
}

/// La liste consolidée, ordonnée : personnel d'abord, externes en dernier.
List<Fiche> intervenantsConsolides(Magasin m) => paiOrdonnerIntervenants([for (final f in praticiens(m)) ligneIntervenant(m, f)]);

class _VueSoignantsState extends State<_VueSoignants> {
  Listenable? _ecoute;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final m = ContexteEcran.of(context).magasin;
    _ecoute?.removeListener(_maj);
    _ecoute = Listenable.merge([m.collection('soignants'), m.collection('personnel')])..addListener(_maj);
  }

  @override
  void dispose() {
    _ecoute?.removeListener(_maj);
    super.dispose();
  }

  void _maj() {
    if (mounted) setState(() {});
  }

  List<OptionChamp> _secteurs(Magasin m) => [for (final s in secSecteursExercice(m.collection('specialites').actives)) OptionChamp('${s['code']}', '${s['label']}')];
  List<OptionChamp> get _qualites => [for (final q in secQualitesSoignant) OptionChamp('${q['code']}', '${q['label']}')];

  List<ChampDef> _champsHabilitations() => [
        for (final (champ, libelle) in paiHabilitations) ChampDef(nom: champ, libelle: libelle, type: TypeChamp.case_),
      ];

  List<ChampDef> _champsComplements(Magasin m) => [
        const ChampDef(nom: 'specialite', libelle: 'Spécialité'),
        const ChampDef(
            nom: paiChampNumeroOrdre,
            libelle: 'N° d’inscription à l’Ordre',
            aide: 'Imprimé sur les ordonnances, certificats et comptes rendus. Vide : aucune ligne n’est imprimée.'),
        ChampDef(
            nom: 'secteurs',
            libelle: 'Secteurs d’exercice',
            type: TypeChamp.multiselect,
            aide: 'Facultatif : sans secteur, le soignant est habilité sans restriction de secteur.',
            options: _secteurs(m)),
      ];

  /// « Nouveau soignant » : habiliter un agent du personnel (la fiche est dérivée du dossier RH, le nom ne se ressaisit pas).
  List<ChampDef> _champsAgent(Magasin m) => [
        ChampDef(
            nom: 'personnelId',
            libelle: 'Agent',
            type: TypeChamp.select,
            requis: true,
            aide: 'La fiche est dérivée du dossier RH : le nom ne se ressaisit pas ici.',
            options: [for (final a in m.collection('personnel').actives) OptionChamp('${a['id']}', '${a['nomComplet']} — ${a['poste'] ?? a['fonction']}')]),
        ChampDef(nom: 'qualite', libelle: 'Qualité', type: TypeChamp.select, requis: true, options: _qualites),
        const ChampDef(nom: 'prescrit', libelle: 'Habilité à prescrire', type: TypeChamp.case_),
        const ChampDef(nom: 'execute', libelle: 'Habilité à exécuter les soins', type: TypeChamp.case_),
        const ChampDef(
            nom: 'supervise',
            libelle: 'Supervise les soins sans les exécuter',
            type: TypeChamp.case_,
            aide: 'C’est le rôle de l’Infirmier Général, tel que sa description de poste le définit.'),
        ChampDef(
            nom: 'secteurs',
            libelle: 'Secteurs d’exercice',
            type: TypeChamp.multiselect,
            aide: 'Facultatif : sans secteur, le soignant est habilité sans restriction de secteur.',
            options: _secteurs(m)),
      ];

  List<ChampDef> _champsExterne(Magasin m) => [
        const ChampDef(nom: 'nomComplet', libelle: 'Nom et prénoms', requis: true, col: ColChamp.plein),
        ChampDef(nom: 'qualite', libelle: 'Qualité', type: TypeChamp.select, requis: true, options: _qualites),
        const ChampDef(nom: 'structure', libelle: 'Structure d’exercice', aide: 'Cabinet, laboratoire ou établissement d’origine.'),
        const ChampDef(nom: 'telephone', libelle: 'Téléphone'),
        ..._champsComplements(m),
        ..._champsHabilitations(),
      ];

  void _formulaire(BuildContext ctx,
      {required String titre, required List<ChampDef> champs, Map<String, Object?> initiales = const {}, required String libelleOk, required String? Function(Map<String, Object?> v) enregistrer}) {
    final ctl = ControleurFormulaire(champs, initiales);
    afficherModale<void>(ctx,
        titre: titre,
        sousTitre: 'Les champs marqués d’un astérisque sont obligatoires.',
        taille: TailleModale.lg,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: libelleOk,
                  icone: LucideIcons.save,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) {
                      ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                      return;
                    }
                    final refus = enregistrer(v);
                    if (refus != null) {
                      ToastsSigh.afficher(ctx, 'Enregistrement refusé.', type: TypeToast.erreur, detail: refus);
                      return;
                    }
                    fermer();
                  }),
            ]);
  }

  Map<String, Object?> _initiales(List<ChampDef> champs, Fiche r) => {
        for (final c in champs)
          if (c.nom.isNotEmpty)
            c.nom: c.type == TypeChamp.case_
                ? r[c.nom] == true
                : (c.type == TypeChamp.multiselect ? [for (final x in (r[c.nom] as List? ?? const [])) '$x'] : '${r[c.nom] ?? ''}'),
      };

  void _creer(BuildContext ctx) {
    final m = ContexteEcran.of(ctx).magasin;
    _formulaire(ctx, titre: 'Habiliter un soignant', champs: _champsAgent(m), libelleOk: 'Créer', enregistrer: (v) {
      final agent = m.collection('personnel').parId(v['personnelId']);
      final r = m.collection('soignants').inserer(secTransformerSoignant(v, agent)..['statut'] = 'actif', prefixe: 'SOI');
      ToastsSigh.afficher(ctx, 'Soignant créé.', type: TypeToast.succes, annuler: r.annuler, messageAnnulation: 'Création annulée — la fiche est archivée.');
      return null;
    });
  }

  void _creerExterne(BuildContext ctx) {
    final m = ContexteEcran.of(ctx).magasin;
    _formulaire(ctx, titre: 'Ajouter un intervenant externe', champs: _champsExterne(m), libelleOk: 'Ajouter', enregistrer: (v) {
      final refus = paiRefusIntervenantExterne(v, soignants: m.collection('soignants').actives, personnel: m.collection('personnel').actives);
      if (refus != null) return '${refus.motif} ${refus.geste}';
      final r = m.collection('soignants').inserer(paiFicheIntervenantExterne(v)..['statut'] = 'actif', prefixe: 'SOI');
      ToastsSigh.afficher(ctx, 'Intervenant externe ajouté.', type: TypeToast.succes, annuler: r.annuler, messageAnnulation: 'Ajout annulé — la fiche est archivée.');
      return null;
    });
  }

  /// `modifier()` : la fiche de soignant (le nom d'un agent RH reste celui de son dossier ; celui d'un externe se corrige ici).
  void _modifier(BuildContext ctx, Fiche r) {
    final m = ContexteEcran.of(ctx).magasin;
    final externe = paiOrigineIntervenant(r) == paiOrigineExterne;
    final champs = externe
        ? _champsExterne(m)
        : [
            ChampDef(nom: 'qualite', libelle: 'Qualité', type: TypeChamp.select, requis: true, options: _qualites),
            ..._champsHabilitations(),
            const ChampDef(
                nom: 'supervise',
                libelle: 'Supervise les soins sans les exécuter',
                type: TypeChamp.case_,
                aide: 'C’est le rôle de l’Infirmier Général, tel que sa description de poste le définit.'),
            ..._champsComplements(m),
          ];
    final fiche = m.collection('soignants').parId(r['id']) ?? r;
    _formulaire(ctx, titre: 'Modifier l’enregistrement', champs: champs, initiales: _initiales(champs, fiche), libelleOk: 'Enregistrer', enregistrer: (v) {
      if (externe) {
        final refus = paiRefusIntervenantExterne(v, soignants: m.collection('soignants').actives, personnel: m.collection('personnel').actives, idModifie: r['id']);
        if (refus != null) return '${refus.motif} ${refus.geste}';
      }
      final annuler = m.collection('soignants').mettreAJour(r['id'], v);
      ToastsSigh.afficher(ctx, 'Modifications enregistrées.', type: TypeToast.succes, annuler: annuler);
      return null;
    });
  }

  /// ACTIVER / DÉSACTIVER UNE HABILITATION : sur la fiche de soignant ; un agent RH sans fiche en reçoit une, rattachée à son dossier (le nom n'est pas ressaisi).
  void _habilitations(BuildContext ctx, Fiche r) {
    final m = ContexteEcran.of(ctx).magasin;
    final champs = _champsHabilitations();
    _formulaire(ctx, titre: 'Habilitations — ${r['nomComplet']}', champs: champs, initiales: _initiales(champs, r), libelleOk: 'Enregistrer', enregistrer: (v) {
      final avant = {for (final (k, _) in paiHabilitations) k: r[k] == true};
      if (r['aFiche'] == true) {
        final annuler = m.collection('soignants').mettreAJour(r['id'], v);
        m.journaliser('Habilitations modifiées', 'M14', 'soignant', '${r['id']}', avant, v);
        ToastsSigh.afficher(ctx, 'Habilitations enregistrées.', type: TypeToast.succes, annuler: annuler);
      } else {
        final agent = m.collection('personnel').parId(r['personnelId'] ?? r['id']);
        final f = secTransformerSoignant({'personnelId': r['personnelId'] ?? r['id'], 'qualite': r['categorie'], 'secteurs': const <String>[], ...v}, agent)..['statut'] = 'actif';
        final ins = m.collection('soignants').inserer(f, prefixe: 'SOI');
        m.journaliser('Habilitations modifiées', 'M14', 'soignant', '${ins.fiche['id']}', avant, v);
        ToastsSigh.afficher(ctx, 'Habilitations enregistrées.', type: TypeToast.succes, annuler: ins.annuler);
      }
      return null;
    });
  }

  Future<void> _archiver(BuildContext ctx, Fiche r) async {
    final m = ContexteEcran.of(ctx).magasin;
    final motif = await confirmerAvecMotif(ctx,
        titre: 'Archiver cet enregistrement ?', message: 'Archivage logique : la donnée reste consultable et l’opération est annulable.', libelleOk: 'Archiver', dangereux: true);
    if (motif == null || !ctx.mounted) return;
    final annuler = m.collection('soignants').archiver(r['id']);
    m.journaliser('Motif d’archivage', 'M14', 'soignant', '${r['id']}', null, {'motif': motif});
    ToastsSigh.afficher(ctx, 'Enregistrement archivé.', type: TypeToast.succes, annuler: annuler, messageAnnulation: 'Archivage annulé.');
  }

  void _detail(BuildContext ctx, Fiche r) {
    final q = secQualite(r['qualite'] ?? r['categorie']);
    afficherTiroir<void>(ctx,
        titre: '${r['nomComplet']}',
        largeurMax: 672,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DescListeSigh([
            ('Nom', r['nomComplet']),
            ('Matricule', r['matricule']),
            ('Poste', '${r['poste'] ?? ''}'.isEmpty ? '—' : r['poste']),
            ('Qualité', r['categorieLibelle']),
            ('Spécialité', '${r['specialite']}'.isEmpty ? '—' : r['specialite']),
            ('N° d’inscription à l’Ordre', '${r[paiChampNumeroOrdre] ?? ''}'.isEmpty ? 'Non renseigné' : r[paiChampNumeroOrdre]),
            ('Origine', paiLibelleOrigine('${r['origineCode']}')),
            ('Rôle clinique', paiLibelleRoleClinique(r['role'])),
            ('Prescrit', secVrai(r['prescrit']) ? 'Oui' : 'Non'),
            ('Exécute les soins', secVrai(r['execute']) ? 'Oui' : 'Non'),
            ('Supervise', secVrai(r['supervise']) ? 'Oui' : 'Non'),
            ('Réalise l’imagerie', secVrai(r['realiseImagerie']) ? 'Oui' : 'Non'),
            ('Valide le laboratoire', secVrai(r['valideLabo']) ? 'Oui' : 'Non'),
            ('Origine de la fiche', r['aFiche'] == true ? (r['source'] ?? '—') : 'Dossier du personnel (capacités lues de la fonction)'),
          ]),
          if (q != null) ...[
            const SizedBox(height: 16),
            NoteSigh('${q['note']}', ton: TonSigh.info),
          ],
        ]));
  }

  List<OptionChamp> _distincts(List<Fiche> rows, String cle, [String Function(Fiche)? libelle]) {
    final vus = <String, String>{};
    for (final r in rows) {
      final v = '${r[cle] ?? ''}';
      if (v.isNotEmpty) vus.putIfAbsent(v, () => libelle?.call(r) ?? v);
    }
    final l = vus.entries.toList()..sort((a, b) => a.value.compareTo(b.value));
    return [for (final e in l) OptionChamp(e.key, e.value)];
  }

  Widget _tableau(BuildContext ctx, List<Fiche> rows, List<Fiche> tous) {
    final c = ContexteEcran.of(ctx);
    Widget oui(Object? v) => secVrai(v) ? const BadgeSigh('Oui', ton: TonSigh.succes) : const BadgeSigh('Non');
    return TableauSigh(
      // L'archivage de la SÉLECTION : seules les lignes qui ont une fiche de soignant s'archivent (un agent du personnel sans fiche n'est pas archivable ici), motif gardé.
      archivage: ArchivageLot(
          collection: c.magasin.collection('soignants'),
          droit: c.droit.annuler,
          archiver: effetArchivageAvecMotif(c.magasin.collection('soignants')),
          entite: 'intervenant',
          fiche: (l) => l['aFiche'] == true ? c.magasin.collection('soignants').parId(l['id']) : null),
      lignes: rows,
      messageVide: 'Aucun intervenant : saisir le personnel soignant en RH, ou ajouter un intervenant externe.',
      nomExport: 'prescripteurs-executants',
      filtres: [
        FiltreTableau(nom: 'role', libelle: 'Rôle clinique', options: const [
          OptionChamp('prescripteur', 'Prescripteur'),
          OptionChamp('executant', 'Exécutant'),
          OptionChamp('les_deux', 'Les deux'),
        ], correspond: (r, v) => paiRoleRetenu(r, v)),
        FiltreTableau(nom: 'categorie', libelle: 'Catégorie', options: _distincts(tous, 'categorie', (r) => '${r['categorieLibelle']}')),
        // Les services de l'organisation (fonction partagée), plus ceux que portent les fiches (« aucune liste de services en dur », 24/11/2026).
        FiltreTableau(nom: 'service', libelle: 'Service', options: optionsServices(existants: [for (final x in tous) x['service']])),
        FiltreTableau(
            nom: 'origineCode',
            libelle: 'Origine',
            options: [OptionChamp(paiOrigineRh, paiLibelleOrigine(paiOrigineRh)), OptionChamp(paiOrigineExterne, paiLibelleOrigine(paiOrigineExterne))]),
        FiltreTableau(
            nom: 'statutHab',
            libelle: 'Statut',
            options: const [OptionChamp('actif', 'Habilité'), OptionChamp('inactif', 'Habilitations coupées')],
            correspond: (r, v) => (r['role'] != 'aucun') == (v == 'actif')),
      ],
      actions: [
        if (c.droit.editer) BoutonSigh(libelle: 'Nouveau soignant', icone: LucideIcons.plus, taille: TailleBouton.sm, onPressed: () => _creer(ctx)),
        if (c.droit.editer)
          BoutonSigh(
              libelle: 'Ajouter un intervenant externe',
              icone: LucideIcons.userPlus,
              taille: TailleBouton.sm,
              variante: VarianteBouton.secondaire,
              onPressed: () => _creerExterne(ctx)),
      ],
      colonnes: [
        const ColonneTableau(cle: 'nomComplet', libelle: 'Nom'),
        const ColonneTableau(cle: 'matricule', libelle: 'Matricule', sansCoupure: true),
        const ColonneTableau(cle: 'categorieLibelle', libelle: 'Qualité'),
        const ColonneTableau(cle: 'specialite', libelle: 'Spécialité'),
        const ColonneTableau(cle: 'service', libelle: 'Service'),
        ColonneTableau(
            cle: 'origineCode',
            libelle: 'Origine',
            texte: (r) => paiLibelleOrigine('${r['origineCode']}'),
            rendu: (_, r) => r['origineCode'] == paiOrigineExterne ? const BadgeSigh('Externe', ton: TonSigh.info) : const BadgeSigh('RH', ton: TonSigh.navy)),
        ColonneTableau(cle: paiChampNumeroOrdre, libelle: 'N° Ordre', texte: (r) => '${r[paiChampNumeroOrdre] ?? ''}'.isEmpty ? '—' : '${r[paiChampNumeroOrdre]}'),
        ColonneTableau(cle: 'prescrit', libelle: 'Prescrit', texte: (r) => secVrai(r['prescrit']) ? 'Oui' : 'Non', rendu: (_, r) => oui(r['prescrit'])),
        ColonneTableau(cle: 'execute', libelle: 'Exécute', texte: (r) => secVrai(r['execute']) ? 'Oui' : 'Non', rendu: (_, r) => oui(r['execute'])),
        ColonneTableau(cle: 'secteurs', libelle: 'Secteurs', texte: (r) => secSecteursEnTexte(r['secteurs'], specialites: c.magasin.collection('specialites').toutes)),
      ],
      actionsLigne: (context, r) => [
        BoutonIcone(icone: LucideIcons.eye, libelle: 'Consulter', onPressed: () => _detail(ctx, r)),
        if (c.ouvre?.call('m14-soignant-fiche') ?? true)
          BoutonIcone(icone: LucideIcons.idCard, libelle: 'Fiche', onPressed: () => ouvrirFiche(c, TypeFiche.prescripteur, r['id'], 'm14-soignant-fiche')),
        if (c.droit.editer) BoutonIcone(icone: LucideIcons.toggleRight, libelle: 'Habilitations', onPressed: () => _habilitations(ctx, r)),
        if (c.droit.editer && r['aFiche'] == true) BoutonIcone(icone: LucideIcons.pencil, libelle: 'Modifier', onPressed: () => _modifier(ctx, r)),
        if (c.droit.annuler && r['aFiche'] == true) BoutonIcone(icone: LucideIcons.archive, libelle: 'Archiver', onPressed: () => _archiver(ctx, r)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = ContexteEcran.of(context).magasin;
    final rows = intervenantsConsolides(m);
    final presc = rows.where((x) => secVrai(x['prescrit'])).toList();
    final exec = rows.where((x) => secVrai(x['execute'])).toList();
    final ext = rows.where((x) => x['origineCode'] == paiOrigineExterne).toList();
    final k = secCompteSoignants(rows);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      KpiGrilleSigh(kpis: [
        KpiSigh(libelle: 'Soignants', valeur: nombre(k.total), icone: LucideIcons.usersRound, ton: TonSigh.navy, indice: 'personnel et externes'),
        KpiSigh(libelle: 'Prescripteurs', valeur: nombre(k.prescripteurs), icone: LucideIcons.clipboardPlus, ton: TonSigh.info),
        KpiSigh(libelle: 'Exécutants de soins', valeur: nombre(k.executants), icone: LucideIcons.syringe, ton: TonSigh.succes),
        KpiSigh(libelle: 'Cumulent les deux', valeur: nombre(k.cumul), icone: LucideIcons.shuffle, ton: TonSigh.neutre),
      ]),
      // Quatre cartes au plus (Direction, 07/12/2026) : le nombre d'intervenants externes se lit ici et à l'onglet « Externes ».
      SyntheseSigh(elements: [('Intervenants externes', nombre(ext.length))]),
      const SizedBox(height: 16),
      OngletsSigh(onglets: [
        OngletDef(id: 'tous', libelle: 'Tous', compte: rows.length, construire: (ctx) => _tableau(ctx, rows, rows)),
        OngletDef(id: 'prescripteurs', libelle: 'Prescripteurs', compte: presc.length, construire: (ctx) => _tableau(ctx, presc, rows)),
        OngletDef(id: 'executants', libelle: 'Exécutants', compte: exec.length, construire: (ctx) => _tableau(ctx, exec, rows)),
        OngletDef(id: 'externes', libelle: 'Externes', compte: ext.length, construire: (ctx) => _tableau(ctx, ext, rows)),
      ]),
    ]);
  }
}
