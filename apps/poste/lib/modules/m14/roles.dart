import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../donnees/service_droits.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../sync/service_demandes_import.dart';
import 'commun_m14.dart';

/// `m14-roles` — « Rôles & permissions (RBAC) » : la matrice des droits ADMINISTRABLE (vague 15) : voir, éditer, annuler par rôle et par module, réglage
/// écran par écran, création, renommage, archivage (RG-14 : un rôle s'archive, il ne se supprime jamais) et tentatives de connexion refusées.
///
/// COMMENT CET ÉCRAN S'ARTICULE AVEC LE MOTEUR DE DROITS DU POSTE (il ne le réécrit pas) :
///  * `MatriceDroits` (packages/domaine) est ENGENDRÉE depuis `packages/rbac/data/rbac.json` et reste la seule autorité de ce que le poste AFFICHE et
///    AUTORISE : ruban, accès aux écrans, commandes d'écriture ;
///  * cet écran part de la MÊME matrice (la collection `rolesBase`, dérivée de ce JSON par `gen-jeu-securite.js`, lue sans jamais être écrite) et y pose les
///    décisions de l'administrateur, collection `rbac` (une fiche par rôle, calquée sur la maquette), que `packages/domaine/src/securite/sec_roles.dart`
///    applique comme `N.droits()` de la maquette ;
///  * ces décisions sont consignées et journalisées (RG-12) ET EFFECTIVES AUSSITÔT : la coque recalcule sa matrice à chaud (`superposerDroits`, domaine) à
///    chaque écriture de la collection `rbac` ou de `modulesActifs`. Fermer un module ici retire ses écrans du ruban, des accès rapides et de leurs adresses.
/// La connexion refusée d'un rôle archivé (et sa tentative journalisée dans `tentativesConnexion`) est celle du serveur d'authentification : le poste n'ouvre
/// pas de session par compte, il n'écrit donc jamais de tentative — l'onglet lit celles que la collection porte.
class EcranRoles extends StatelessWidget with EcranMaquette {
  const EcranRoles({super.key});

  @override
  String get description =>
      'Matrice des droits d’accès par rôle et par module : voir, éditer, annuler. Renommage et archivage des rôles.';

  @override
  String get regle =>
      'L’accès aux données médicales est réservé au personnel soignant habilité ; l’accès aux données financières et RH aux profils comptables et RH. Un rôle ne se supprime pas, il s’archive : ses comptes cessent alors d’ouvrir une session et chaque tentative est journalisée.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    if (!c.droit.editer) return const [];
    return [
      BoutonSigh(
          libelle: 'Nouveau rôle',
          icone: LucideIcons.userPlus,
          onPressed: () => _creerRole(context, c)),
    ];
  }

  @override
  Widget build(BuildContext context) => const _VueRoles();
}

// --- Lecture du magasin --------------------------------------------------------------------------------------------------------------------------

class _Ctx {
  _Ctx(this.c)
      : m = c.magasin,
        base = c.magasin.collection('rolesBase').toutes,
        sur = surchargesRbac(c.magasin) {
    bases = {for (final b in base) '${b['id']}': b};
    roles = secRoles(base, sur);
    modules = rangeesManifeste(c.magasin);
    universels = {
      for (final r in modules)
        for (final u in ((r['universels'] as List?) ?? const [])) '$u'
    };
  }
  final ContexteEcran c;
  final Magasin m;
  final List<Fiche> base;
  final Map<String, Fiche> sur;
  late final Map<String, Fiche> bases;
  late final List<RoleSec> roles;
  late final List<Fiche> modules;
  late final Set<String> universels;

  List<RoleSec> get actifs => [
        for (final r in roles)
          if (!r.archive) r
      ];
  List<RoleSec> get archives => [
        for (final r in roles)
          if (r.archive) r
      ];
  RoleSec? role(String id) => roles.where((r) => r.id == id).firstOrNull;
  String libelle(String id) => role(id)?.label ?? id;

  DroitSec droit(String role, String code) =>
      secDroitModule(role, code, bases: bases, sur: sur, rolesBase: base);

  DroitSec droitEcran(String role, String ecran, String code) =>
      secDroitEcran(role, ecran, code,
          bases: bases, sur: sur, rolesBase: base, universels: universels);

  List<Fiche> comptes(String role) => [
        for (final u in m.collection('utilisateurs').actives)
          if (u['role'] == role) u
      ];

  /// `ficheRole(roleId)` : la PREMIÈRE fiche du rôle (les doublons se fusionnent à la lecture, l'écriture va à la première).
  Fiche? fiche(String role) =>
      m.collection('rbac').toutes.where((f) => f['role'] == role).firstOrNull;

  /// `enregistrer(roleId, valeurs, journal)` : décide des droits du rôle (10/11/2026). La décision porte son motif, son auteur, son horodatage ; elle s'applique
  /// aussitôt ici (mère, poste isolé) ou part à la mère (fileul rattaché), puis se diffuse à tous les postes sans redémarrage. Journalisée (RG-12) avec l'ancien et
  /// le nouveau droit. Rend l'annulation, qui est une décision de plus.
  VoidCallback enregistrer(String role, Map<String, Object?> valeurs, String journal, {String? motif}) {
    final service = ServiceDroits.de(m);
    final neuf = service.ficheDuRole(role) == null;
    final r = service.decider(
        role: role,
        valeurs: {if (neuf) 'libelleOrigine': this.role(role)?.labelOrigine ?? role, ...valeurs},
        journal: journal,
        motif: (motif ?? '').trim().isEmpty ? journal : motif!.trim(),
        auteurRole: c.role);
    derniere = r;
    return r.annuler;
  }

  /// La dernière décision posée par cet écran (pour annoncer qu'elle est partie à la mère, ou qu'une décision plus récente l'a devancée).
  ResultatPoseDroits? derniere;

  /// Ce que la modification fait des AUTRES postes, en toutes lettres : elle s'applique à tous les postes appairés, sans redémarrage ni réinstallation.
  String get diffusion {
    final s = ServiceDroits.de(m);
    final n = s.postesDeLaClinique();
    final portee = n == null
        ? 'à tous les postes appairés de la clinique (ce poste ne connaît pas leur nombre)'
        : 'à ${nombre(n)} poste(s) de la clinique, la mère comprise';
    return s.estFileul
        ? 'Ce poste est rattaché à la mère : la décision part chez elle, qui la juge, l\'applique $portee et la diffuse, sans redémarrage ni réinstallation.'
        : 'La modification s\'applique $portee, tout de suite et sans redémarrage ni réinstallation : le ruban, les accès rapides et les boutons d\'écriture des postes ouverts se recalculent.';
  }
}

/// Après une décision : annonce ce que l'agent doit savoir (partie à la mère, écartée par une décision plus récente, concurrente d'une autre).
void _annoncerDecision(BuildContext ctx, _Ctx x) {
  final d = x.derniere;
  if (d == null || !ctx.mounted) return;
  if (d.transmise) {
    ToastsSigh.afficher(ctx, 'Décision transmise à la mère.',
        type: TypeToast.info, detail: 'Elle s\'appliquera à tous les postes dès qu\'elle l\'aura jugée.');
    return;
  }
  final r = d.resultat;
  if (r == null) return;
  if (r.issue == 'ecartee') {
    ToastsSigh.afficher(ctx, 'Décision écartée : une décision plus récente tient déjà ces droits.',
        type: TypeToast.attention,
        detail: [for (final l in r.ecartees) '${drLibelleCle(l.cle)} — ${l.remplaceeParAuteur ?? ''} : « ${l.remplaceeParMotif ?? ''} »'].join(' · '));
  } else if (r.issue == 'partielle') {
    ToastsSigh.afficher(ctx, 'Décision appliquée en partie.',
        type: TypeToast.attention, detail: 'Écartés, car une décision plus récente les tient : ${[for (final l in r.ecartees) drLibelleCle(l.cle)].join(', ')}.');
  } else if (r.concurrentes.isNotEmpty) {
    ToastsSigh.afficher(ctx, 'Décision concurrente : elle remplace celle d\'un autre poste.',
        type: TypeToast.attention,
        detail: [for (final l in r.concurrentes) '${drLibelleCle(l.cle)} — remplace la décision de ${l.remplaceeParAuteur ?? 'un autre poste'} (« ${l.remplaceeParMotif ?? ''} »)'].join(' · '));
  }
}

String _dateHeureIso(Object? v) {
  final d = secHorodatage(v);
  return d == null ? '—' : dateHeure(d);
}

// --- La vue ---------------------------------------------------------------------------------------------------------------------------------------

class _VueRoles extends StatefulWidget {
  const _VueRoles();
  @override
  State<_VueRoles> createState() => _VueRolesState();
}

class _VueRolesState extends State<_VueRoles> {
  final List<CollectionMagasin> _cols = [];
  String? _ancre;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final m = ContexteEcran.of(context).magasin;
    final voulues = [
      m.collection('rbac'),
      m.collection('tentativesConnexion'),
      m.collection('utilisateurs'),
    ];
    if (_cols.length != voulues.length ||
        [
          for (var i = 0; i < voulues.length; i++)
            identical(_cols[i], voulues[i])
        ].contains(false)) {
      for (final c in _cols) {
        c.removeListener(_maj);
      }
      _cols
        ..clear()
        ..addAll(voulues);
      for (final c in _cols) {
        c.addListener(_maj);
      }
    }
  }

  @override
  void dispose() {
    for (final c in _cols) {
      c.removeListener(_maj);
    }
    super.dispose();
  }

  void _maj() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final x = _Ctx(c);
    final tentatives = c.magasin.collection('tentativesConnexion').actives;
    final nonTraitees = [
      for (final t in tentatives)
        if (secTentativeAExaminer(t)) t
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (nonTraitees.isNotEmpty) ...[
        _AlerteTentatives(
            liste: nonTraitees,
            surExaminer: () => setState(() => _ancre = 'tentatives')),
        const SizedBox(height: 16),
      ],
      NoteSigh(x.diffusion,
          key: const Key('m14:diffusion'),
          ton: TonSigh.info,
          icone: LucideIcons.radio),
      const SizedBox(height: 16),
      KpiGrilleSigh(kpis: [
        KpiSigh(
            libelle: 'Rôles actifs',
            valeur: nombre(x.actifs.length),
            icone: LucideIcons.shield,
            ton: TonSigh.navy),
        KpiSigh(
            libelle: 'Rôles archivés',
            valeur: nombre(x.archives.length),
            icone: LucideIcons.archive,
            ton: x.archives.isNotEmpty ? TonSigh.attention : TonSigh.neutre,
            indice: x.archives.isNotEmpty
                ? 'Leurs comptes ne peuvent plus se connecter'
                : 'Aucun rôle retiré'),
        KpiSigh(
            libelle: 'Modules protégés',
            valeur: nombre(x.modules.length),
            icone: LucideIcons.lock,
            ton: TonSigh.info),
        KpiSigh(
            libelle: 'Tentatives refusées',
            valeur: nombre(nonTraitees.length),
            icone: LucideIcons.shieldAlert,
            ton: nonTraitees.isNotEmpty ? TonSigh.danger : TonSigh.succes,
            indice: nonTraitees.isNotEmpty
                ? 'À examiner'
                : 'Aucune tentative en attente'),
      ]),
      const SizedBox(height: 16),
      OngletsSigh(
        key: ValueKey(_ancre),
        ancre: _ancre,
        onglets: [
          OngletDef(
              id: 'matrice',
              libelle: 'Matrice des droits',
              compte: x.actifs.length,
              construire: (ctx) => _OngletMatrice(x: x)),
          OngletDef(
              id: 'detail',
              libelle: 'Détail par rôle',
              construire: (ctx) => _OngletDetail(x: x)),
          OngletDef(
              id: 'metier',
              libelle: 'Habilitations métier',
              construire: (ctx) => const _OngletMetier()),
          OngletDef(
              id: 'sensibles',
              libelle: 'Données sensibles',
              construire: (ctx) => _OngletSensibles(x: x)),
          OngletDef(
              id: 'gestes',
              libelle: 'Gestes réservés',
              construire: (ctx) => _OngletGestes(x: x)),
          OngletDef(
              id: 'import',
              libelle: 'Droit d’import',
              construire: (ctx) => _OngletImport(x: x)),
          OngletDef(
              id: 'decisions',
              libelle: 'Décisions de droits',
              compte: x.m.collection(drCollectionDecisions).actives.length,
              construire: (ctx) => _OngletDecisions(x: x)),
          OngletDef(
              id: 'tentatives',
              libelle: 'Tentatives refusées',
              compte: tentatives.length,
              construire: (ctx) => _OngletTentatives(x: x)),
          OngletDef(
              id: 'archives',
              libelle: 'Rôles archivés',
              compte: x.archives.length,
              construire: (ctx) => _OngletArchives(x: x)),
        ],
      ),
      const SizedBox(height: 16),
      const NoteSigh(
          'Articulation avec le moteur de droits du poste : les décisions saisies ici sont consignées dans la collection « rbac » et journalisées. Elles sont effectives aussitôt : le poste recalcule sa matrice à chaud en superposant ces fiches et les activités fermées à la matrice engendrée (rbac.json), de sorte que le ruban, les accès rapides et les adresses des écrans suivent.',
          ton: TonSigh.info,
          icone: LucideIcons.info),
    ]);
  }
}

// --- Barre de notification ---------------------------------------------------------------------------------------------------------------------

class _AlerteTentatives extends StatelessWidget {
  const _AlerteTentatives({required this.liste, required this.surExaminer});
  final List<Fiche> liste;
  final VoidCallback surExaminer;

  @override
  Widget build(BuildContext context) {
    final t = liste.first;
    return Container(
      key: const Key('m14:alerte-tentatives'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
          color: JetonsShell.danger50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: JetonsShell.danger200)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(LucideIcons.shieldAlert,
            size: 20, color: JetonsShell.danger600),
        const SizedBox(width: 12),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${nombre(liste.length)} tentative(s) de connexion refusée(s)',
              style: const TextStyle(
                  color: JetonsShell.danger900,
                  fontSize: 14,
                  height: 20 / 14,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(
              'Comptes rattachés à un rôle archivé. Dernière : ${secVrai(t['nom']) ? t['nom'] : t['identifiant']} — ${_dateHeureIso(t['horodatage'])}',
              style: const TextStyle(
                  color: JetonsShell.danger800, fontSize: 12, height: 16 / 12)),
        ])),
        const SizedBox(width: 12),
        BoutonSigh(
            libelle: 'Examiner',
            icone: LucideIcons.eye,
            taille: TailleBouton.sm,
            variante: VarianteBouton.danger,
            onPressed: surExaminer),
      ]),
    );
  }
}

// --- Onglet 1 : la matrice ----------------------------------------------------------------------------------------------------------------------

class _OngletMatrice extends StatelessWidget {
  const _OngletMatrice({required this.x});
  final _Ctx x;

  Widget _pastille(DroitSec d) {
    final etat = secEtatCase(d);
    final (fond, texte, icone) = switch (etat) {
      EtatCaseSec.ferme => (
          JetonsShell.slate100,
          JetonsShell.slate300,
          LucideIcons.x
        ),
      EtatCaseSec.lectureSeule => (
          JetonsShell.info100,
          JetonsShell.info700,
          LucideIcons.eye
        ),
      EtatCaseSec.partiel => (
          JetonsShell.warning100,
          JetonsShell.warning700,
          LucideIcons.pencil
        ),
      EtatCaseSec.plein => (
          JetonsShell.success100,
          JetonsShell.success700,
          LucideIcons.check
        ),
    };
    return Tooltip(
        message: secInfobulleCase(d),
        child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
                color: fond, borderRadius: BorderRadius.circular(4)),
            child: Icon(icone, size: 12, color: texte)));
  }

  @override
  Widget build(BuildContext context) {
    final c = x.c;
    const largeRole = 240.0;
    const largeCase = 44.0;
    const largeActions = 206.0;
    final entete = const TextStyle(
        color: JetonsShell.slate500,
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6);
    Widget cel(Widget w, {Alignment a = Alignment.center}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Align(alignment: a, child: w));
    final table = Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      columnWidths: {
        0: const FixedColumnWidth(largeRole),
        for (var i = 0; i < x.modules.length; i++)
          i + 1: const FixedColumnWidth(largeCase),
        x.modules.length + 1: const FixedColumnWidth(largeActions),
      },
      children: [
        TableRow(
            decoration: const BoxDecoration(
                color: JetonsShell.slate50,
                border:
                    Border(bottom: BorderSide(color: JetonsShell.slate200))),
            children: [
              cel(Text('RÔLE', style: entete), a: Alignment.centerLeft),
              for (final mo in x.modules)
                Tooltip(
                    message: '${mo['label']}',
                    child: cel(Text('${mo['code']}',
                        style: entete.copyWith(
                            fontFamily: 'LiberationMono', letterSpacing: 0)))),
              cel(Text('ACTIONS', style: entete), a: Alignment.centerRight),
            ]),
        for (final r in x.actifs)
          TableRow(
              decoration: const BoxDecoration(
                  border:
                      Border(bottom: BorderSide(color: JetonsShell.slate100))),
              children: [
                cel(
                    Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(r.label,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: JetonsShell.slate800,
                                  fontSize: 14,
                                  height: 20 / 14,
                                  fontWeight: FontWeight.w500)),
                          Text(
                              '${nombre(x.comptes(r.id).length)} compte(s)${r.labelOrigine != r.label ? ' · ex-${r.labelOrigine}' : ''}',
                              style: const TextStyle(
                                  color: JetonsShell.slate400,
                                  fontSize: 12,
                                  height: 16 / 12)),
                        ]),
                    a: Alignment.centerLeft),
                for (final mo in x.modules)
                  cel(_pastille(x.droit(r.id, '${mo['code']}'))),
                cel(
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      if (c.droit.editer) ...[
                        BoutonIcone(
                            icone: LucideIcons.slidersHorizontal,
                            libelle: 'Modifier les droits de ce rôle',
                            onPressed: () => _editerRole(context, x, r)),
                        BoutonIcone(
                            icone: LucideIcons.listTree,
                            libelle: 'Régler écran par écran',
                            onPressed: () => _editerEcrans(context, x, r)),
                        // Rôle nommé par le réglage des libellés (point E, 09/12/2026) : il se renomme dans les Paramètres système, la commande d'ici est absente.
                        if (LibellesRoles.de(r.id) == null)
                          BoutonIcone(
                              icone: LucideIcons.pencil,
                              libelle: 'Renommer ce rôle',
                              onPressed: () => _renommer(context, x, r)),
                        if (ServiceDroits.de(x.m).graineDuRole(r.id) != null)
                          BoutonIcone(
                              icone: LucideIcons.rotateCcw,
                              libelle: 'Revenir au défaut d’origine',
                              onPressed: () => _revenirAuDefaut(context, x, r)),
                      ],
                      if (c.droit.annuler)
                        BoutonIcone(
                            icone: LucideIcons.archive,
                            libelle: 'Archiver ce rôle',
                            onPressed: () => _archiver(context, x, r)),
                    ]),
                    a: Alignment.centerRight),
              ]),
      ],
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const NoteSigh(
          'Chaque case résume les trois droits du rôle sur le module : vert plein accès, bleu lecture seule, gris module fermé. Le détail se règle case par case avec le bouton « Modifier les droits ».'),
      const SizedBox(height: 16),
      CarteSigh(
          titre: 'Matrice des droits d’accès',
          actions: [
            BoutonSigh(
                libelle: 'Imprimer la matrice',
                icone: LucideIcons.printer,
                taille: TailleBouton.sm,
                onPressed: () => _imprimerMatrice(context, x)),
          ],
          sansRemplissage: true,
          child: SingleChildScrollView(
              scrollDirection: Axis.horizontal, child: table)),
    ]);
  }
}

// --- Onglet 2 : le détail lisible par rôle ---------------------------------------------------------------------------------------------------------

class _OngletDetail extends StatelessWidget {
  const _OngletDetail({required this.x});
  final _Ctx x;

  @override
  Widget build(BuildContext context) {
    final c = x.c;
    return CarteSigh(
        titre: 'Niveaux d’accès par rôle',
        child: LayoutBuilder(builder: (_, k) {
          final n = k.maxWidth >= 1024 ? 3 : (k.maxWidth >= 768 ? 2 : 1);
          final l = (k.maxWidth - 12 * (n - 1)) / n;
          return Wrap(spacing: 12, runSpacing: 12, children: [
            for (final r in x.actifs)
              SizedBox(
                  width: l,
                  child: Builder(builder: (context) {
                    final ouverts = [
                      for (final mo in x.modules)
                        if (x.droit(r.id, '${mo['code']}').voir) mo
                    ];
                    final lecture = [
                      for (final mo in ouverts)
                        if (x.droit(r.id, '${mo['code']}').lectureSeule) mo
                    ];
                    return CarteSigh(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Row(children: [
                            Expanded(
                                child: Text(r.label,
                                    style: const TextStyle(
                                        color: JetonsShell.slate800,
                                        fontSize: 14,
                                        height: 20 / 14,
                                        fontWeight: FontWeight.w600))),
                            BadgeSigh(nombre(x.comptes(r.id).length),
                                ton: TonSigh.navy),
                          ]),
                          const SizedBox(height: 8),
                          Wrap(spacing: 4, runSpacing: 4, children: [
                            for (final mo in ouverts)
                              () {
                                final d = x.droit(r.id, '${mo['code']}');
                                return BadgeSigh('${mo['code']}',
                                    ton: d.lectureSeule
                                        ? TonSigh.info
                                        : (d.origine
                                            ? TonSigh.neutre
                                            : TonSigh.succes));
                              }()
                          ]),
                          const SizedBox(height: 8),
                          Text(
                              '${nombre(ouverts.length)} module(s) ouvert(s)${lecture.isNotEmpty ? ' — dont ${nombre(lecture.length)} en lecture seule' : ''}',
                              style: const TextStyle(
                                  color: JetonsShell.slate500,
                                  fontSize: 12,
                                  height: 16 / 12)),
                          if (c.droit.editer) ...[
                            const SizedBox(height: 8),
                            Row(children: [
                              BoutonSigh(
                                  libelle: 'Droits',
                                  icone: LucideIcons.slidersHorizontal,
                                  taille: TailleBouton.sm,
                                  variante: VarianteBouton.secondaire,
                                  onPressed: () => _editerRole(context, x, r)),
                              // Un rôle nommé par le réglage « Libellés affichés des rôles » (Paramètres système, point E du 09/12/2026) se renomme par une version datée de ce réglage :
                              // la commande d'ici est absente pour lui.
                              if (LibellesRoles.de(r.id) == null) ...[
                              const SizedBox(width: 4),
                              BoutonSigh(
                                  libelle: 'Renommer',
                                  icone: LucideIcons.pencil,
                                  taille: TailleBouton.sm,
                                  variante: VarianteBouton.secondaire,
                                  onPressed: () => _renommer(context, x, r)),
                              ],
                            ]),
                          ],
                        ]));
                  })),
          ]);
        }));
  }
}

// --- Onglet 3 : habilitations métier --------------------------------------------------------------------------------------------------------

class _OngletMetier extends StatelessWidget {
  const _OngletMetier();

  @override
  Widget build(BuildContext context) {
    final rows = secHabilitationsMetier();
    BadgeSigh badge(
        Map<String, (String, TonSigh)> m, Object? v, (String, TonSigh) defaut) {
      final x = m['$v'] ?? defaut;
      return BadgeSigh(x.$1, ton: x.$2);
    }

    const resultats = {
      'tous': ('Tous', TonSigh.succes),
      'secteur': ('Son secteur', TonSigh.info),
      'produits': ('Ceux qu’il produit', TonSigh.info),
      'aucun': ('Aucun', TonSigh.neutre),
    };
    const echo = {
      'tous': ('Toutes', TonSigh.succes),
      'secteur': ('Son secteur', TonSigh.info),
      'aucun': ('Aucune', TonSigh.neutre),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TableauSigh(
        titre: 'Habilitations métier par fonction',
        lignes: rows,
        taillePage: 20,
        nomExport: 'habilitations-metier',
        colonnes: [
          ColonneTableau(
              cle: 'label',
              libelle: 'Fonction',
              rendu: (_, r) => Text('${r['label']}',
                  style: const TextStyle(
                      color: JetonsShell.slate800,
                      fontSize: 14,
                      height: 20 / 14,
                      fontWeight: FontWeight.w500))),
          ColonneTableau(
              cle: 'resultats',
              libelle: 'Résultats d’analyses',
              texte: (r) =>
                  (resultats['${r['resultats']}'] ?? resultats['aucun']!).$1,
              rendu: (_, r) =>
                  badge(resultats, r['resultats'], resultats['aucun']!)),
          ColonneTableau(
              cle: 'echographie',
              libelle: 'Échographies',
              texte: (r) => (echo['${r['echographie']}'] ?? echo['aucun']!).$1,
              rendu: (_, r) => badge(echo, r['echographie'], echo['aucun']!)),
          ColonneTableau(
              cle: 'prescrire',
              libelle: 'Peut prescrire',
              texte: (r) => '${r['natures']}',
              rendu: (_, r) => (r['prescrire'] as int) > 0
                  ? Text('${r['natures']}',
                      style: const TextStyle(
                          color: JetonsShell.slate600,
                          fontSize: 12,
                          height: 16 / 12))
                  : const Text('non',
                      style: TextStyle(
                          color: JetonsShell.slate300,
                          fontSize: 12,
                          height: 16 / 12))),
          ColonneTableau(
              cle: 'soins',
              libelle: 'Exécute les soins',
              texte: (r) => r['soins'] == true ? 'oui' : 'non',
              rendu: (_, r) => r['soins'] == true
                  ? const BadgeSigh('Oui', ton: TonSigh.succes)
                  : const BadgeSigh('Non')),
          ColonneTableau(
              cle: 'note',
              libelle: 'Règle appliquée',
              rendu: (_, r) => Text('${r['note']}',
                  style: const TextStyle(
                      color: JetonsShell.slate500,
                      fontSize: 12,
                      height: 16 / 12))),
        ],
      ),
      const SizedBox(height: 12),
      const NoteSigh(
          'Le rôle ouvre les écrans, la fonction décide des données, le secteur en fixe le périmètre. Ces habilitations-ci s’appliquent aux données, indépendamment de l’écran ouvert.',
          ton: TonSigh.info,
          icone: LucideIcons.quote),
    ]);
  }
}

// --- Données sensibles du patient : un droit par catégorie ------------------------------------------------------------------------------------

/// Le droit de lire chaque CATÉGORIE de données sensibles du patient, par rôle. Même mécanisme que les droits de module et d'écran : une décision de la fiche
/// `rbac` du rôle (`donneesSensibles`), motivée, journalisée, diffusée aux postes, modifiable à tout moment. Sans décision, le défaut suit la matrice (le droit
/// de voir l'écran dont la catégorie dépend) : l'écran le dit, et « Revenir au défaut » retire la décision.
class _OngletSensibles extends StatefulWidget {
  const _OngletSensibles({required this.x});
  final _Ctx x;
  @override
  State<_OngletSensibles> createState() => _OngletSensiblesState();
}

class _OngletSensiblesState extends State<_OngletSensibles> {
  String? _role;

  Future<void> _decider(BuildContext ctx, RoleSec r, CategorieSensible cat, bool? valeur) async {
    final x = widget.x;
    final intitule = valeur == null ? 'Revenir au défaut' : (valeur ? 'Autoriser' : 'Masquer');
    final motif = await confirmerAvecMotif(ctx,
        titre: '$intitule : « ${cat.libelle} » pour « ${r.label} » ?',
        message: x.diffusion,
        libelleOk: intitule);
    if (motif == null || !ctx.mounted) return;
    final annuler = x.enregistrer(
        r.id,
        {
          'donneesSensibles': {cat.code: valeur},
        },
        'Droit sur les données sensibles du patient',
        motif: motif);
    _annoncerDecision(ctx, x);
    ToastsSigh.afficher(ctx, 'Droit enregistré : ${cat.libelle}.',
        type: TypeToast.succes,
        detail: valeur == null ? 'Le défaut de la matrice s’applique de nouveau.' : (valeur ? 'Visible pour « ${r.label} ».' : 'Masqué pour « ${r.label} ».'),
        annuler: annuler);
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.x;
    final c = x.c;
    final roles = x.actifs;
    if (roles.isEmpty) return const CorpsVideSigh('Aucun rôle actif.', icone: LucideIcons.shield);
    final role = roles.where((r) => r.id == _role).firstOrNull ?? roles.first;
    final droits = DroitsSensibles(fiches: x.m.collection('rbac').actives, peutVoirEcran: c.donnees?.matrice.peutVoir);
    final modifiable = c.droit.editer;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const NoteSigh(
          'Un droit par catégorie de données sensibles du patient, par rôle. Une catégorie masquée le dit (« Information restreinte ») dans la fiche patient, le tiroir du répertoire, la consultation, les impressions, la recherche globale et l’application mobile. Sans décision, le droit suit celui de l’écran indiqué ; la décision de la clinique l’emporte, à tout moment, sans redémarrage.',
          key: Key('m14:sensibles:note'),
          ton: TonSigh.info,
          icone: LucideIcons.eyeOff),
      const SizedBox(height: 12),
      CarteSigh(
          titre: 'Données sensibles du patient',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: SelecteurSigh(
                        key: const Key('m14:sensibles:role'),
                        libelle: 'Rôle',
                        indicatif: 'Rôle',
                        valeur: role.id,
                        options: [for (final r in roles) OptionChamp(r.id, r.label)],
                        surChange: (v) => setState(() => _role = v)))),
            const SizedBox(height: 12),
            for (final cat in categoriesSensibles)
              Builder(builder: (ctx) {
                final visible = droits.peut(role.id, cat.code);
                final decide = droits.origine(role.id, cat.code) == 'decide';
                final ref = cat.ecranRef;
                return Container(
                    key: Key('m14:sensibles:${cat.code}'),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: JetonsShell.slate200))),
                    child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      SizedBox(
                          width: 420,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(cat.libelle, style: const TextStyle(color: JetonsShell.slate800, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600)),
                            Text(cat.couvre, style: const TextStyle(color: JetonsShell.slate500, fontSize: 12, height: 16 / 12)),
                            Text(
                                decide
                                    ? 'Décision de la clinique.'
                                    : (ref == null ? 'Défaut : ouvert tant qu’aucune décision n’est prise.' : 'Défaut : suit le droit de voir « $ref ».'),
                                style: const TextStyle(color: JetonsShell.slate400, fontSize: 12, height: 16 / 12)),
                          ])),
                      BadgeSigh('Zone ${cat.zone == 0 ? '—' : cat.zone}', ton: TonSigh.neutre),
                      BadgeSigh(visible ? 'Visible' : 'Masqué', key: Key('m14:sensibles:etat:${cat.code}'), ton: visible ? TonSigh.succes : TonSigh.attention),
                      if (modifiable) ...[
                        BoutonSigh(
                            libelle: visible ? 'Masquer' : 'Autoriser',
                            key: Key('m14:sensibles:basculer:${cat.code}'),
                            icone: visible ? LucideIcons.eyeOff : LucideIcons.eye,
                            taille: TailleBouton.sm,
                            variante: VarianteBouton.secondaire,
                            onPressed: () => _decider(ctx, role, cat, !visible)),
                        if (decide)
                          BoutonSigh(
                              libelle: 'Revenir au défaut',
                              key: Key('m14:sensibles:defaut:${cat.code}'),
                              icone: LucideIcons.rotateCcw,
                              taille: TailleBouton.sm,
                              variante: VarianteBouton.fantome,
                              onPressed: () => _decider(ctx, role, cat, null)),
                      ],
                    ]));
              }),
          ])),
    ]);
  }
}

// --- Gestes réservés : un droit par geste, par rôle ---------------------------------------------------------------------------------------------

/// Les GESTES RÉSERVÉS (lot B, Direction du 13/11/2026) : un geste qui engage un professionnel nommé (valider un seuil de variation brutale du laboratoire) est un droit de
/// la fiche `rbac` du rôle (`droitsGestes`), accordé PAR RÔLE, jamais par agent. Même mécanisme que les données sensibles : une DÉCISION motivée, journalisée (RG-12), jugée par la
/// mère, diffusée sans redémarrage, annulable. Une décision accorde ou retire, dans les deux sens ; « Revenir à l'origine » la retire. Le droit n'ouvre pas l'écran du geste.
class _OngletGestes extends StatefulWidget {
  const _OngletGestes({required this.x});
  final _Ctx x;
  @override
  State<_OngletGestes> createState() => _OngletGestesState();
}

class _OngletGestesState extends State<_OngletGestes> {
  String? _role;

  Future<void> _decider(BuildContext ctx, RoleSec r, GesteReserve g, bool? valeur) async {
    final x = widget.x;
    final intitule = valeur == null ? 'Revenir à l’origine' : (valeur ? 'Accorder' : 'Retirer');
    final motif = await confirmerAvecMotif(ctx, titre: '$intitule : « ${g.libelle} » pour « ${r.label} » ?', message: x.diffusion, libelleOk: intitule);
    if (motif == null || !ctx.mounted) return;
    final annuler = x.enregistrer(
        r.id,
        {
          'droitsGestes': {g.id: valeur},
        },
        'Geste réservé',
        motif: motif);
    _annoncerDecision(ctx, x);
    ToastsSigh.afficher(ctx, 'Droit enregistré : ${g.libelle}.',
        type: TypeToast.succes,
        detail: valeur == null ? 'L’origine du référentiel s’applique de nouveau.' : (valeur ? 'Accordé à « ${r.label} ».' : 'Retiré à « ${r.label} ».'),
        annuler: annuler);
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.x;
    final c = x.c;
    final roles = x.actifs;
    if (roles.isEmpty) return const CorpsVideSigh('Aucun rôle actif.', icone: LucideIcons.shield);
    final role = roles.where((r) => r.id == _role).firstOrNull ?? roles.first;
    final mat = c.donnees?.matrice;
    final droits = DroitsGestes(fiches: x.m.collection('rbac').actives, estArchive: mat?.estArchive, ecranActif: mat?.ecranActif);
    final modifiable = c.droit.editer;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const NoteSigh(
          'Un geste réservé engage un professionnel nommé : il ne se déduit d’aucun droit d’écran. Le droit s’accorde au rôle, jamais à un agent, et l’emporte sur l’origine dans les deux sens (accorder à un rôle qui ne l’a pas, retirer à celui qui l’a). Il n’ouvre pas l’écran du geste : l’écran se règle à part. Un rôle sans fiche n’a pas pour autant tous les gestes : l’administrateur système ne valide pas un seuil tant qu’aucune décision ne le lui accorde.',
          key: Key('m14:gestes:note'),
          ton: TonSigh.info,
          icone: LucideIcons.stamp),
      const SizedBox(height: 12),
      CarteSigh(
          titre: 'Gestes réservés',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: SelecteurSigh(
                        key: const Key('m14:gestes:role'),
                        libelle: 'Rôle',
                        indicatif: 'Rôle',
                        valeur: role.id,
                        options: [for (final r in roles) OptionChamp(r.id, r.label)],
                        surChange: (v) => setState(() => _role = v)))),
            const SizedBox(height: 12),
            for (final g in gestesReserves)
              Builder(builder: (ctx) {
                // Un geste transverse (export) sans décision suit la lecture de chaque écran : ni « accordé » ni « refusé » en bloc.
                final suit = g.suitEcran && droits.decision(role.id, g.id) == null;
                final accorde = droits.peut(role.id, g.id);
                final decide = droits.origine(role.id, g.id) == 'decide';
                return Container(
                    key: Key('m14:gestes:${g.id}'),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: JetonsShell.slate200))),
                    child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      SizedBox(
                          width: 420,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(g.libelle, style: const TextStyle(color: JetonsShell.slate800, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600)),
                            Text(g.aide, style: const TextStyle(color: JetonsShell.slate500, fontSize: 12, height: 16 / 12)),
                            Text(
                                '${decide ? 'Décision de la clinique.' : (g.suitEcran ? 'Origine : les rôles qui lisent l’écran.' : 'Origine : ${g.rolesDefaut.isEmpty ? 'aucun rôle' : g.rolesDefaut.map(x.libelle).join(', ')}.')} ${g.suitEcran ? 'Tous les écrans.' : (g.ecran.isEmpty ? (g.module == '*' ? 'Geste transverse : il ne s’ouvre ni ne se ferme avec un module.' : 'Écrans du module ${g.module}.') : 'Écran du geste : ${g.ecran}.')}',
                                style: const TextStyle(color: JetonsShell.slate400, fontSize: 12, height: 16 / 12)),
                          ])),
                      BadgeSigh(suit ? 'Suit l’écran' : (accorde ? 'Accordé' : 'Non accordé'), key: Key('m14:gestes:etat:${g.id}'), ton: suit ? TonSigh.info : (accorde ? TonSigh.succes : TonSigh.neutre)),
                      if (modifiable) ...[
                        BoutonSigh(
                            libelle: accorde || suit ? 'Retirer' : 'Accorder',
                            key: Key('m14:gestes:basculer:${g.id}'),
                            icone: accorde || suit ? LucideIcons.ban : LucideIcons.stamp,
                            taille: TailleBouton.sm,
                            variante: VarianteBouton.secondaire,
                            onPressed: () => _decider(ctx, role, g, suit ? false : !accorde)),
                        if (decide)
                          BoutonSigh(
                              libelle: 'Revenir à l’origine',
                              key: Key('m14:gestes:origine:${g.id}'),
                              icone: LucideIcons.rotateCcw,
                              taille: TailleBouton.sm,
                              variante: VarianteBouton.fantome,
                              onPressed: () => _decider(ctx, role, g, null)),
                      ],
                    ]));
              }),
          ])),
    ]);
  }
}

// --- Droit d'import : un droit par jeu, par rôle ------------------------------------------------------------------------------------------------

/// Le droit d'IMPORTER chaque jeu de données, par rôle (lot IMP-C, Direction du 12/11/2026). PAS un second système : importer un jeu, c'est VOIR et ÉDITER l'écran du jeu (`imp-*`)
/// dans la matrice, et arbitrer les lots, c'est ANNULER sur `imp-accueil`. Cet onglet n'est donc qu'une lecture dédiée de la même matrice : chaque réglage est une DÉCISION de droits
/// d'écran de la fiche `rbac` du rôle, motivée, journalisée (RG-12), jugée par la mère, diffusée aux postes sans redémarrage, annulable, comme dans les autres onglets. Aucun nom de rôle ici.
///
/// La voie que suivra l'import est dite : un jeu restreint ne passe jamais par une demande à la mère ; un référentiel de configuration s'écrit chez le fileul ET part en demande à la mère,
/// qui reste seule autorité.
class _OngletImport extends StatefulWidget {
  const _OngletImport({required this.x});
  final _Ctx x;
  @override
  State<_OngletImport> createState() => _OngletImportState();
}

class _OngletImportState extends State<_OngletImport> {
  String? _role;

  Future<void> _decider(BuildContext ctx, RoleSec r, String ecran, String intitule, String libelleJeu, {bool? editer, bool? annuler}) async {
    final x = widget.x;
    final motif = await confirmerAvecMotif(ctx, titre: '$intitule : « $libelleJeu » pour « ${r.label} » ?', message: x.diffusion, libelleOk: intitule);
    if (motif == null || !ctx.mounted) return;
    // `droitsEcrans` s'écrit ENTIER : une clé absente d'une décision est une clé retirée. On repart donc de TOUS les réglages d'écran du rôle et on n'en change qu'un.
    final actuels = <String, Object?>{...((x.fiche(r.id)?['droitsEcrans'] as Map?)?.cast<String, Object?>() ?? const {})};
    final d = x.c.donnees?.matrice.droit(r.id, ecran) ?? Droit.aucun;
    actuels[ecran] = {'voir': editer == true || annuler == true ? true : d.voir, 'editer': editer ?? d.editer, 'annuler': annuler ?? d.annuler};
    final annulerDecision = x.enregistrer(r.id, {'droitsEcrans': actuels}, 'Droit d’import des données', motif: motif);
    _annoncerDecision(ctx, x);
    ToastsSigh.afficher(ctx, 'Droit enregistré : $libelleJeu.', type: TypeToast.succes, detail: '$intitule pour « ${r.label} ».', annuler: annulerDecision);
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.x;
    final c = x.c;
    final roles = x.actifs;
    if (roles.isEmpty) return const CorpsVideSigh('Aucun rôle actif.', icone: LucideIcons.shield);
    final role = roles.where((r) => r.id == _role).firstOrNull ?? roles.first;
    final modifiable = c.droit.editer;
    final regime = ServiceDemandesImport.de(x.m).regime;
    Droit droitDe(String ecran) => c.donnees?.matrice.droit(role.id, ecran) ?? Droit.aucun;
    Widget ligne({required Key cle, required String titre, required String detail, required List<Widget> badges, required List<Widget> actions}) => Container(
        key: cle,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: JetonsShell.slate200))),
        child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
              width: 420,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titre, style: const TextStyle(color: JetonsShell.slate800, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600)),
                Text(detail, style: const TextStyle(color: JetonsShell.slate500, fontSize: 12, height: 16 / 12)),
              ])),
          ...badges,
          ...actions,
        ]));
    final lots = droitDe(ecranLotsImport);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const NoteSigh(
          'Importer un jeu de données, c’est voir ET éditer l’écran du jeu dans la matrice : ce n’est pas le droit d’écrire dans l’écran métier. Le droit se règle ici, rôle par rôle, comme tout droit d’écran '
          '(décision motivée, journalisée, diffusée aux postes sans redémarrage). Un jeu restreint (patients, personnel, soldes, stock vivant, courriers, immobilisations, budgets) ne passe jamais par une demande à la mère ; '
          'un référentiel de configuration importé à un fileul s’écrit chez lui et part en demande à la mère, qui reste la seule autorité.',
          key: Key('m14:import:note'),
          ton: TonSigh.info,
          icone: LucideIcons.upload),
      const SizedBox(height: 12),
      CarteSigh(
          titre: 'Droit d’import des données',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: SelecteurSigh(
                        key: const Key('m14:import:role'),
                        libelle: 'Rôle',
                        indicatif: 'Rôle',
                        valeur: role.id,
                        options: [for (final r in roles) OptionChamp(r.id, r.label)],
                        surChange: (v) => setState(() => _role = v)))),
            const SizedBox(height: 12),
            ligne(
                cle: const Key('m14:import:lots'),
                titre: 'Arbitrer les lots d’importation',
                detail: 'Lire tous les lots de l’historique et annuler un lot : le droit d’annuler sur « $ecranLotsImport ». Sans lui, on ne lit que ses propres lots.',
                badges: [BadgeSigh(lots.voir && lots.annuler ? 'Arbitre' : 'N’arbitre pas', key: const Key('m14:import:etat:lots'), ton: lots.voir && lots.annuler ? TonSigh.succes : TonSigh.neutre)],
                actions: [
                  if (modifiable)
                    BoutonSigh(
                        libelle: lots.voir && lots.annuler ? 'Retirer l’arbitrage' : 'Accorder l’arbitrage',
                        key: const Key('m14:import:basculer:lots'),
                        icone: lots.annuler ? LucideIcons.userMinus : LucideIcons.userCheck,
                        taille: TailleBouton.sm,
                        variante: VarianteBouton.secondaire,
                        onPressed: () => _decider(context, role, ecranLotsImport, lots.voir && lots.annuler ? 'Retirer l’arbitrage' : 'Accorder l’arbitrage', 'Arbitrer les lots', annuler: !(lots.voir && lots.annuler))),
                ]),
            for (final j in jeuxImport)
              Builder(builder: (ctx) {
                final d = droitDe(j.ecran);
                final peut = d.voir && d.editer;
                final voie = j.restreint
                    ? (regime.reserveALaMere(j) ? 'Restreint, réservé à la mère' : (regime.exigeLaMere(j) ? 'Restreint : demande à la mère sous le droit paie' : 'Restreint : jamais par une demande'))
                    : (regime.exigeLaMere(j) ? 'Via la mère (demande)' : 'Local au poste');
                return ligne(
                    cle: Key('m14:import:${j.id}'),
                    titre: j.libelle,
                    detail: 'Écran « ${j.ecran} » · ${j.description}',
                    badges: [
                      BadgeSigh(voie, ton: j.restreint ? TonSigh.attention : TonSigh.neutre),
                      BadgeSigh(peut ? 'Peut importer' : (d.voir ? 'Lecture seule' : 'Fermé'), key: Key('m14:import:etat:${j.id}'), ton: peut ? TonSigh.succes : TonSigh.neutre),
                    ],
                    actions: [
                      if (modifiable)
                        BoutonSigh(
                            libelle: peut ? 'Retirer l’import' : 'Autoriser l’import',
                            key: Key('m14:import:basculer:${j.id}'),
                            icone: peut ? LucideIcons.ban : LucideIcons.upload,
                            taille: TailleBouton.sm,
                            variante: VarianteBouton.secondaire,
                            onPressed: () => _decider(ctx, role, j.ecran, peut ? 'Retirer l’import' : 'Autoriser l’import', j.libelle, editer: !peut)),
                    ]);
              }),
          ])),
    ]);
  }
}

// --- Onglet 4 : tentatives refusées ----------------------------------------------------------------------------------------------------------

class _OngletTentatives extends StatelessWidget {
  const _OngletTentatives({required this.x});
  final _Ctx x;

  @override
  Widget build(BuildContext context) {
    final c = x.c;
    final col = x.m.collection('tentativesConnexion');
    final rows = [
      for (final t in col.actives)
        {
          ...t,
          'quand': _dateHeureIso(t['horodatage']),
          'roleLabel': x.libelle('${t['role']}'),
        }
    ]..sort((a, b) => '${b['horodatage']}'.compareTo('${a['horodatage']}'));
    if (rows.isEmpty) {
      return const CarteSigh(
          titre: 'Tentatives de connexion refusées',
          child: VideSigh('Aucune tentative refusée.',
              icone: LucideIcons.shieldCheck,
              indice:
                  'Les comptes rattachés à un rôle archivé apparaîtraient ici, avec leur horodatage.'));
    }
    return TableauSigh(
      titre: 'Tentatives de connexion refusées',
      lignes: rows,
      taillePage: 15,
      nomExport: 'tentatives-refusees',
      filtres: [
        FiltreTableau(
            nom: 'traitee',
            libelle: 'Suivi',
            options: const [
              OptionChamp('non', 'À examiner'),
              OptionChamp('oui', 'Examinée')
            ],
            correspond: (r, v) =>
                v == 'oui' ? secVrai(r['traitee']) : !secVrai(r['traitee'])),
      ],
      colonnes: [
        const ColonneTableau(
            cle: 'quand', libelle: 'Date et heure', sansCoupure: true),
        ColonneTableau(
            cle: 'nom',
            libelle: 'Compte',
            texte: (r) => '${r['nom'] ?? ''} ${r['identifiant'] ?? ''}',
            rendu: (_, r) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${secVrai(r['nom']) ? r['nom'] : r['identifiant']}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: JetonsShell.slate800,
                              fontSize: 14,
                              height: 20 / 14,
                              fontWeight: FontWeight.w500)),
                      Text('${r['identifiant'] ?? ''}',
                          style: const TextStyle(
                              color: JetonsShell.slate400,
                              fontSize: 12,
                              height: 16 / 12)),
                    ])),
        const ColonneTableau(cle: 'roleLabel', libelle: 'Rôle'),
        ColonneTableau(
            cle: 'motif',
            libelle: 'Motif du refus',
            rendu: (_, r) => Text('${r['motif'] ?? ''}',
                style: const TextStyle(
                    color: JetonsShell.danger700,
                    fontSize: 12,
                    height: 16 / 12))),
        ColonneTableau(
            cle: 'traitee',
            libelle: 'Suivi',
            droite: true,
            texte: (r) => secVrai(r['traitee']) ? 'examinée' : 'à examiner',
            rendu: (_, r) => secVrai(r['traitee'])
                ? const BadgeSigh('Examinée', ton: TonSigh.succes)
                : const BadgeSigh('À examiner', ton: TonSigh.danger)),
      ],
      actionsLigne: (context, r) => [
        if (!secVrai(r['traitee']) && c.droit.editer)
          BoutonIcone(
              icone: LucideIcons.check,
              libelle: 'Marquer comme examinée',
              onPressed: () {
                col.mettreAJour(r['id'], {
                  'traitee': true,
                  'examineePar': acteur(c).nom,
                  'examineeLe': iso(c.aujourdhui),
                });
                ToastsSigh.afficher(
                    context, 'Tentative marquée comme examinée.',
                    type: TypeToast.succes);
              }),
      ],
    );
  }
}

// --- Onglet 5 : rôles archivés ---------------------------------------------------------------------------------------------------------------

class _OngletArchives extends StatelessWidget {
  const _OngletArchives({required this.x});
  final _Ctx x;

  @override
  Widget build(BuildContext context) {
    final c = x.c;
    if (x.archives.isEmpty) {
      return const CarteSigh(
          titre: 'Rôles archivés',
          child: VideSigh('Aucun rôle archivé.',
              icone: LucideIcons.shieldCheck,
              indice:
                  'Un rôle archivé reste dans le manifeste — il cesse simplement d’ouvrir une session.'));
    }
    final rows = [
      for (final r in x.archives)
        () {
          final f = x.fiche(r.id) ?? const <String, Object?>{};
          final d =
              secVrai(f['archiveLe']) ? secHorodatage(f['archiveLe']) : null;
          return <String, Object?>{
            'role': r.id,
            'label': r.label,
            'comptes': x.comptes(r.id).length,
            'archiveLe': d == null ? '—' : dateFR(d),
            'motif': secVrai(f['motifArchivage']) ? f['motifArchivage'] : '—',
          };
        }()
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const NoteSigh(
          'L’archivage est logique : le rôle n’est pas supprimé, ses habilitations sont conservées et la restauration rend immédiatement l’accès à ses comptes.',
          ton: TonSigh.attention),
      const SizedBox(height: 12),
      TableauSigh(
        titre: 'Rôles archivés',
        lignes: rows,
        taillePage: 10,
        nomExport: 'roles-archives',
        colonnes: [
          ColonneTableau(
              cle: 'label',
              libelle: 'Rôle',
              rendu: (_, r) => Text('${r['label']}',
                  style: const TextStyle(
                      color: JetonsShell.slate800,
                      fontSize: 14,
                      height: 20 / 14,
                      fontWeight: FontWeight.w500))),
          ColonneTableau(
              cle: 'comptes',
              libelle: 'Comptes bloqués',
              droite: true,
              texte: (r) => '${r['comptes']}',
              rendu: (_, r) => (r['comptes'] as int) > 0
                  ? BadgeSigh(nombre(r['comptes']), ton: TonSigh.danger)
                  : const Text('—',
                      style: TextStyle(
                          color: JetonsShell.slate300, fontSize: 12))),
          const ColonneTableau(
              cle: 'archiveLe', libelle: 'Archivé le', sansCoupure: true),
          const ColonneTableau(cle: 'motif', libelle: 'Motif'),
        ],
        actionsLigne: (context, r) => [
          if (c.droit.annuler)
            BoutonIcone(
                icone: LucideIcons.archiveRestore,
                libelle: 'Restaurer ce rôle',
                onPressed: () =>
                    _restaurer(context, x, x.role('${r['role']}')!)),
        ],
      ),
    ]);
  }
}

// --- Les gestes ---------------------------------------------------------------------------------------------------------------------------------

/// Une case à cocher du kit (16 × 16, rayon 4, navy-900 cochée), cliquable et lue par les lecteurs d'écran.
class _CaseDroit extends StatelessWidget {
  const _CaseDroit(
      {super.key,
      required this.valeur,
      required this.alChanger,
      required this.libelle});
  final bool valeur;
  final ValueChanged<bool> alChanger;
  final String libelle;

  @override
  Widget build(BuildContext context) => Semantics(
        checked: valeur,
        label: libelle,
        excludeSemantics: true,
        onTap: () => alChanger(!valeur),
        child: InkWell(
          onTap: () => alChanger(!valeur),
          child: Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
                color: valeur ? JetonsShell.navy900 : Colors.white,
                border: Border.all(
                    color: valeur ? JetonsShell.navy900 : JetonsShell.slate300),
                borderRadius: BorderRadius.circular(4)),
            child: valeur
                ? const Icon(LucideIcons.check, size: 12, color: Colors.white)
                : null,
          ),
        ),
      );
}

/// « Modifier les droits » : trois cases par module, la lecture seule déduite. L'état est tenu PAR CODE : les modules à plusieurs rangées (M1, M2, M12,
/// M13, CFG) restent synchrones (la maquette les laissait diverger à l'écran, le dernier clic gagnant à l'enregistrement — E595).
void _editerRole(BuildContext ctx, _Ctx x, RoleSec r) {
  final c = x.c;
  final etat = <String, CasesDroitsSec>{
    for (final mo in x.modules)
      '${mo['code']}': CasesDroitsSec.depuis(x.droit(r.id, '${mo['code']}')),
  };
  afficherModale<void>(ctx,
      titre: 'Droits du rôle « ${r.label} »',
      sousTitre:
          'Trois droits par module ; la lecture seule est la combinaison « voir sans agir ».',
      taille: TailleModale.xl,
      corps: StatefulBuilder(builder: (context, majEtat) {
        void maj(VoidCallback f) => majEtat(f);
        const tete = TextStyle(
            color: JetonsShell.slate500,
            fontSize: 12,
            height: 16 / 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6);
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const NoteSigh(
                  'Le médical reste réservé au soignant habilité, le financier et le RH aux profils comptables et RH. Fermer un module le retire du méga-menu, de la recherche globale et de ses adresses : l’écran devient inatteignable, pas seulement invisible.',
                  ton: TonSigh.attention,
                  icone: LucideIcons.shieldAlert),
              const SizedBox(height: 12),
              Container(
                constraints: const BoxConstraints(maxHeight: 416),
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: JetonsShell.slate200)),
                child: SingleChildScrollView(
                  child: Table(
                    defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                    columnWidths: const {
                      0: FlexColumnWidth(3),
                      1: FixedColumnWidth(70),
                      2: FixedColumnWidth(70),
                      3: FixedColumnWidth(70),
                      4: FixedColumnWidth(110),
                    },
                    children: [
                      TableRow(
                          decoration: const BoxDecoration(
                              color: JetonsShell.slate50,
                              border: Border(
                                  bottom:
                                      BorderSide(color: JetonsShell.slate200))),
                          children: [
                            for (final (i, t) in [
                              'MODULE',
                              'VOIR',
                              'ÉDITER',
                              'ANNULER',
                              'LECTURE SEULE'
                            ].indexed)
                              Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 8),
                                  child: Align(
                                      alignment: i == 0
                                          ? Alignment.centerLeft
                                          : Alignment.center,
                                      child: Text(t, style: tete))),
                          ]),
                      for (final (i, mo) in x.modules.indexed)
                        () {
                          final e = etat['${mo['code']}']!;
                          Widget cel(Widget w,
                                  {Alignment a = Alignment.center}) =>
                              Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 8),
                                  child: Align(alignment: a, child: w));
                          return TableRow(
                              decoration: const BoxDecoration(
                                  border: Border(
                                      bottom: BorderSide(
                                          color: JetonsShell.slate100))),
                              children: [
                                cel(
                                    Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text('${mo['label']}',
                                              style: const TextStyle(
                                                  color: JetonsShell.slate800,
                                                  fontSize: 14,
                                                  height: 20 / 14,
                                                  fontWeight: FontWeight.w500)),
                                          Text(
                                              '${mo['domaine']} · ${mo['code']}',
                                              style: const TextStyle(
                                                  color: JetonsShell.slate400,
                                                  fontSize: 12,
                                                  height: 16 / 12)),
                                        ]),
                                    a: Alignment.centerLeft),
                                cel(_CaseDroit(
                                    key: Key('case:$i:voir'),
                                    libelle: 'Voir ${mo['code']}',
                                    valeur: e.voir,
                                    alChanger: (v) =>
                                        maj(() => e.cocherVoir(v)))),
                                cel(_CaseDroit(
                                    key: Key('case:$i:editer'),
                                    libelle: 'Éditer ${mo['code']}',
                                    valeur: e.editer,
                                    alChanger: (v) =>
                                        maj(() => e.cocherEditer(v)))),
                                cel(_CaseDroit(
                                    key: Key('case:$i:annuler'),
                                    libelle: 'Annuler ${mo['code']}',
                                    valeur: e.annuler,
                                    alChanger: (v) =>
                                        maj(() => e.cocherAnnuler(v)))),
                                cel(_CaseDroit(
                                    key: Key('case:$i:lecture'),
                                    libelle: 'Lecture seule ${mo['code']}',
                                    valeur: e.lecture,
                                    alChanger: (v) =>
                                        maj(() => e.cocherLecture(v)))),
                              ]);
                        }(),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                BoutonSigh(
                    libelle: 'Tout ouvrir',
                    icone: LucideIcons.checkCheck,
                    taille: TailleBouton.sm,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => maj(() =>
                        secBasculerTout(etat.values, ModeToutSec.ouvrir))),
                BoutonSigh(
                    libelle: 'Tout en lecture seule',
                    icone: LucideIcons.eye,
                    taille: TailleBouton.sm,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => maj(() => secBasculerTout(
                        etat.values, ModeToutSec.lectureSeule))),
                BoutonSigh(
                    libelle: 'Tout fermer',
                    icone: LucideIcons.x,
                    taille: TailleBouton.sm,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => maj(() =>
                        secBasculerTout(etat.values, ModeToutSec.fermer))),
              ]),
            ]);
      }),
      pied: (fermer) => [
            BoutonSigh(
                libelle: 'Annuler',
                variante: VarianteBouton.secondaire,
                onPressed: fermer),
            BoutonSigh(
                libelle: 'Enregistrer les droits',
                icone: LucideIcons.save,
                onPressed: () async {
                  // Le MOTIF est obligatoire : une décision de droits sans motif ne s'applique pas, et il voyage avec elle jusqu'au journal (RG-12).
                  final motif = await confirmerAvecMotif(ctx,
                      titre: 'Enregistrer les droits de « ${r.label} » ?',
                      message: x.diffusion,
                      libelleOk: 'Enregistrer les droits');
                  if (motif == null || !ctx.mounted) return;
                  // Le détail annoncé compte les RANGÉES du manifeste (`modules.filter`), comme la maquette.
                  final lignes = [
                    for (final mo in x.modules) etat['${mo['code']}']!
                  ];
                  final k = secCompteOuverts(lignes);
                  x.enregistrer(
                      r.id,
                      {
                        'droits': {
                          for (final e in etat.entries)
                            e.key: e.value.versFiche()
                        },
                        'statut': 'actif',
                        'definiLe': iso(c.aujourdhui),
                        'definiPar': acteur(c).nom,
                      },
                      'Modification des droits RBAC',
                      motif: motif);
                  fermer();
                  _annoncerDecision(ctx, x);
                  ToastsSigh.afficher(
                      ctx, 'Droits du rôle « ${r.label} » enregistrés.',
                      type: TypeToast.succes,
                      detail:
                          '${nombre(k.ouverts)} module(s) ouvert(s), dont ${nombre(k.figes)} en lecture seule.');
                }),
          ]);
}

/// « Régler écran par écran » : un écran l'emporte sur son module ; un écran non réglé le suit.
void _editerEcrans(BuildContext ctx, _Ctx x, RoleSec r) {
  final f = x.fiche(r.id);
  final codes = <String>[];
  final ecransParModule =
      <String, ({String label, List<List<String>> items})>{};
  for (final mo in x.modules) {
    final code = '${mo['code']}';
    if (!codes.contains(code)) {
      codes.add(code);
      ecransParModule[code] = (label: '${mo['label']}', items: []);
    }
    for (final e in (mo['ecrans'] as List)) {
      ecransParModule[code]!.items.add([for (final s in (e as List)) '$s']);
    }
  }
  final etat = <String, CasesDroitsSec>{};
  // Seuls les écrans dont une case a été touchée sont écrits : un écran non réglé suit son module.
  final modifies = <String>{};
  final choix = ControleurFormulaire([
    ChampDef(
        nom: 'module',
        libelle: 'Module',
        type: TypeChamp.select,
        col: ColChamp.plein,
        options: [
          for (final k in codes)
            OptionChamp(k, '$k — ${ecransParModule[k]!.label}')
        ]),
  ], {
    'module': codes.first
  });
  afficherModale<void>(ctx,
      titre: 'Droits par écran — « ${r.label} »',
      sousTitre: 'Un écran l’emporte sur son module',
      taille: TailleModale.xl,
      corps: ListenableBuilder(
          listenable: choix,
          builder: (context, _) => StatefulBuilder(builder: (context, majEtat) {
                final code = '${choix['module']}';
                final mod = ecransParModule[code]!;
                const tete = TextStyle(
                    color: JetonsShell.slate500,
                    fontSize: 12,
                    height: 16 / 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6);
                return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const NoteSigh(
                          'Un écran non réglé suit son module — il ne faut pas déclarer cent quatre-vingts écrans pour en fermer quatre. Une case décochée ici l’emporte sur le module : c’est ce qui permet d’ouvrir M1 en lecture tout en fermant le dossier médical.',
                          ton: TonSigh.info,
                          icone: LucideIcons.listTree),
                      const SizedBox(height: 12),
                      FormulaireSigh(controleur: choix),
                      const SizedBox(height: 12),
                      Container(
                        constraints: const BoxConstraints(maxHeight: 352),
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: JetonsShell.slate200)),
                        child: SingleChildScrollView(
                          child: Table(
                            defaultVerticalAlignment:
                                TableCellVerticalAlignment.middle,
                            columnWidths: const {
                              0: FlexColumnWidth(3),
                              1: FixedColumnWidth(70),
                              2: FixedColumnWidth(70),
                              3: FixedColumnWidth(70),
                              4: FixedColumnWidth(130),
                            },
                            children: [
                              TableRow(
                                  decoration: const BoxDecoration(
                                      color: JetonsShell.slate50,
                                      border: Border(
                                          bottom: BorderSide(
                                              color: JetonsShell.slate200))),
                                  children: [
                                    for (final (i, t) in [
                                      'ÉCRAN',
                                      'VOIR',
                                      'ÉDITER',
                                      'ANNULER',
                                      'ORIGINE'
                                    ].indexed)
                                      Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 12, vertical: 8),
                                          child: Align(
                                              alignment: i == 0
                                                  ? Alignment.centerLeft
                                                  : (i == 4
                                                      ? Alignment.centerRight
                                                      : Alignment.center),
                                              child: Text(t, style: tete))),
                                  ]),
                              for (final (i, it) in mod.items.indexed)
                                () {
                                  final id = it[0];
                                  final cases = etat.putIfAbsent(
                                      id,
                                      () => CasesDroitsSec.depuis(
                                          x.droitEcran(r.id, id, code)));
                                  final regle = (f?['droitsEcrans'] as Map?)
                                          ?.containsKey(id) ==
                                      true;
                                  Widget cel(Widget w,
                                          {Alignment a = Alignment.center}) =>
                                      Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 12, vertical: 8),
                                          child: Align(alignment: a, child: w));
                                  return TableRow(
                                      decoration: const BoxDecoration(
                                          border: Border(
                                              bottom: BorderSide(
                                                  color:
                                                      JetonsShell.slate100))),
                                      children: [
                                        cel(
                                            Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(it[1],
                                                      style: const TextStyle(
                                                          color: JetonsShell
                                                              .slate800,
                                                          fontSize: 14,
                                                          height: 20 / 14)),
                                                  Text(id,
                                                      style: styleMono.copyWith(
                                                          color: JetonsShell
                                                              .slate400)),
                                                ]),
                                            a: Alignment.centerLeft),
                                        cel(_CaseDroit(
                                            key: Key('ecran:$i:voir'),
                                            libelle: 'Voir $id',
                                            valeur: cases.voir,
                                            alChanger: (v) => majEtat(() {
                                                  cases.cocherVoir(v);
                                                  modifies.add(id);
                                                }))),
                                        cel(_CaseDroit(
                                            key: Key('ecran:$i:editer'),
                                            libelle: 'Éditer $id',
                                            valeur: cases.editer,
                                            alChanger: (v) => majEtat(() {
                                                  cases.cocherEditer(v);
                                                  modifies.add(id);
                                                }))),
                                        cel(_CaseDroit(
                                            key: Key('ecran:$i:annuler'),
                                            libelle: 'Annuler $id',
                                            valeur: cases.annuler,
                                            alChanger: (v) => majEtat(() {
                                                  cases.cocherAnnuler(v);
                                                  modifies.add(id);
                                                }))),
                                        cel(
                                            regle
                                                ? const BadgeSigh('Réglé',
                                                    ton: TonSigh.navy)
                                                : const Text('suit le module',
                                                    style: TextStyle(
                                                        color: JetonsShell
                                                            .slate400,
                                                        fontSize: 12,
                                                        height: 16 / 12)),
                                            a: Alignment.centerRight),
                                      ]);
                                }(),
                            ],
                          ),
                        ),
                      ),
                    ]);
              })),
      pied: (fermer) => [
            BoutonSigh(
                libelle: 'Annuler',
                variante: VarianteBouton.secondaire,
                onPressed: fermer),
            BoutonSigh(
                libelle: 'Retirer tous les réglages d’écran',
                icone: LucideIcons.rotateCcw,
                variante: VarianteBouton.secondaire,
                onPressed: () async {
                  final motif = await confirmerAvecMotif(ctx,
                      titre: 'Retirer tous les réglages d’écran de « ${r.label} » ?',
                      message: x.diffusion,
                      libelleOk: 'Retirer les réglages');
                  if (motif == null || !ctx.mounted) return;
                  x.enregistrer(r.id, {'droitsEcrans': <String, Object?>{}},
                      'Retrait des réglages d’écran', motif: motif);
                  fermer();
                  _annoncerDecision(ctx, x);
                  ToastsSigh.afficher(ctx, 'Réglages d’écran retirés.',
                      type: TypeToast.succes,
                      detail:
                          'Tous les écrans suivent de nouveau leur module.');
                }),
            BoutonSigh(
                libelle: 'Enregistrer',
                icone: LucideIcons.save,
                onPressed: () async {
                  final motif = await confirmerAvecMotif(ctx,
                      titre: 'Enregistrer les droits par écran de « ${r.label} » ?',
                      message: x.diffusion,
                      libelleOk: 'Enregistrer');
                  if (motif == null || !ctx.mounted) return;
                  final existants = <String, Object?>{
                    ...((x.fiche(r.id)?['droitsEcrans'] as Map?)?.cast<String, Object?>() ??
                        const {}),
                  };
                  for (final id in modifies) {
                    existants[id] = etat[id]!.versFiche();
                  }
                  x.enregistrer(
                      r.id,
                      {'droitsEcrans': existants, 'statut': 'actif'},
                      'Réglage des droits par écran',
                      motif: motif);
                  fermer();
                  _annoncerDecision(ctx, x);
                  final fermes = existants.values
                      .where((v) => (v as Map)['voir'] != true)
                      .length;
                  ToastsSigh.afficher(ctx, 'Droits par écran enregistrés.',
                      type: TypeToast.succes,
                      detail:
                          '${nombre(existants.length)} écran(s) réglé(s), dont ${nombre(fermes)} fermé(s).');
                }),
          ]);
}

/// Création d'un rôle : il part de ZÉRO, tous les modules fermés nommément (les modules « tous les rôles » du manifeste s'ouvriraient sinon à un rôle
/// qu'on vient d'inventer), l'écran universel fermé lui aussi.
void _creerRole(BuildContext ctx, ContexteEcran c) {
  final x = _Ctx(c);
  final accueils = <List<String>>[
    for (final r in x.modules)
      for (final a in ((r['accueils'] as List?) ?? const []))
        [for (final s in (a as List)) '$s']
  ];
  final ctl = ControleurFormulaire([
    const ChampDef(
        nom: 'libelle',
        libelle: 'Intitulé du rôle',
        requis: true,
        col: ColChamp.plein),
    const ChampDef(
        nom: 'libelleCourt',
        libelle: 'Intitulé abrégé',
        aide: 'Affiché au bandeau, quand la place manque.'),
    const ChampDef(
        nom: 'id',
        libelle: 'Identifiant technique',
        requis: true,
        aide: 'Sans espace ni accent — il sert de clé dans les habilitations.'),
    ChampDef(
        nom: 'couleur',
        libelle: 'Couleur',
        type: TypeChamp.select,
        options: [
          for (final k in secCouleursRole) OptionChamp(k.valeur, k.libelle)
        ]),
    ChampDef(
        nom: 'accueil',
        libelle: 'Écran d’accueil',
        type: TypeChamp.select,
        requis: true,
        options: [for (final a in accueils) OptionChamp(a[0], a[1])]),
    const ChampDef(
        nom: 'motif',
        libelle: 'Raison d’être de ce rôle',
        type: TypeChamp.textarea,
        lignes: 2,
        col: ColChamp.plein),
  ], {
    'couleur': 'neutral',
    'accueil': 'dash-admin'
  });
  afficherModale<void>(ctx,
      titre: 'Nouveau rôle',
      taille: TailleModale.lg,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const NoteSigh(
            'Le rôle est créé tous modules fermés. C’est délibéré : certains modules sont ouverts « à tous les rôles » au manifeste, ce qui a été écrit pour les rôles existants et non pour ceux qu’on inventera ensuite. Ouvrez-lui explicitement ce qu’il doit voir — module par module, puis écran par écran pour les exceptions.',
            ton: TonSigh.attention,
            icone: LucideIcons.shieldAlert),
        const SizedBox(height: 12),
        FormulaireSigh(controleur: ctl),
      ]),
      pied: (fermer) => [
            BoutonSigh(
                libelle: 'Annuler',
                variante: VarianteBouton.secondaire,
                onPressed: fermer),
            BoutonSigh(
                libelle: 'Créer le rôle',
                icone: LucideIcons.userPlus,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) {
                    ToastsSigh.afficher(
                        ctx, 'Le formulaire comporte des erreurs.',
                        type: TypeToast.erreur);
                    return;
                  }
                  final nx = _Ctx(c);
                  final id = secIdentifiantRole('${v['id']}');
                  if (id.isEmpty) {
                    ToastsSigh.afficher(ctx, 'Identifiant technique invalide.',
                        type: TypeToast.erreur);
                    return;
                  }
                  if (nx.role(id) != null) {
                    ToastsSigh.afficher(ctx, 'Ce rôle existe déjà.',
                        type: TypeToast.erreur,
                        detail:
                            '${nx.role(id)!.label} porte déjà l’identifiant « $id ».');
                    return;
                  }
                  final z =
                      secZeroDroits(secCodesModules(nx.modules), nx.universels);
                  final libelle = '${v['libelle']}';
                  final fiche = {
                    'nouveau': true,
                    'statut': 'actif',
                    'libelle': libelle,
                    'libelleCourt': secVrai(v['libelleCourt'])
                        ? v['libelleCourt']
                        : libelle,
                    'libelleOrigine': libelle,
                    'couleur': v['couleur'],
                    'accueil': v['accueil'],
                    'motif': v['motif'],
                    'droits': z.droits,
                    'droitsEcrans': z.droitsEcrans,
                  };
                  // Upsert : un rôle archivé qu'on recrée reprend sa fiche plutôt que d'en poser une seconde. Dans les deux cas c'est une DÉCISION de droits :
                  // motif, auteur, horodatage, diffusion à tous les postes.
                  final deja = nx.fiche(id);
                  if (deja != null) {
                    nx.enregistrer(id, fiche, 'Rétablissement d’un rôle', motif: '${v['motif'] ?? ''}');
                    fermer();
                    ToastsSigh.afficher(ctx, 'Rôle « $libelle » rétabli.',
                        type: TypeToast.succes);
                    _annoncerDecision(ctx, nx);
                    return;
                  }
                  nx.enregistrer(
                      id,
                      {
                        ...fiche,
                        'definiLe': iso(c.aujourdhui),
                        'definiPar': acteur(c).nom,
                      },
                      'Création d’un rôle',
                      motif: '${v['motif'] ?? ''}');
                  fermer();
                  _annoncerDecision(ctx, nx);
                  ToastsSigh.afficher(ctx, 'Rôle « $libelle » créé.',
                      type: TypeToast.succes,
                      duree: const Duration(seconds: 9),
                      detail: secDetailCreationRole(nx.modules.length));
                }),
          ]);
}

void _renommer(BuildContext ctx, _Ctx x, RoleSec r) {
  final ctl = ControleurFormulaire([
    ChampDef(
        nom: 'libelle',
        libelle: 'Intitulé du rôle',
        requis: true,
        aide: 'Intitulé d’origine : ${r.labelOrigine}'),
  ], {
    'libelle': r.label
  });
  afficherModale<void>(ctx,
      titre: 'Renommer le rôle',
      sousTitre: r.labelOrigine,
      taille: TailleModale.md,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const NoteSigh(
            'Le nouvel intitulé s’applique partout — méga-menu, bandeau de session, états imprimés, journal d’audit. Les habilitations ne changent pas : renommer n’est pas redéfinir.'),
        const SizedBox(height: 12),
        FormulaireSigh(controleur: ctl),
      ]),
      pied: (fermer) => [
            BoutonSigh(
                libelle: 'Annuler',
                variante: VarianteBouton.secondaire,
                onPressed: fermer),
            BoutonSigh(
                libelle: 'Renommer',
                icone: LucideIcons.save,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) {
                    ToastsSigh.afficher(
                        ctx, 'Le formulaire comporte des erreurs.',
                        type: TypeToast.erreur);
                    return;
                  }
                  final annuler = x.enregistrer(
                      r.id,
                      {'libelle': v['libelle'], 'statut': 'actif'},
                      'Renommage de rôle');
                  fermer();
                  _annoncerDecision(ctx, x);
                  ToastsSigh.afficher(ctx, 'Rôle renommé.',
                      type: TypeToast.succes,
                      detail: '${r.label} → ${v['libelle']}',
                      annuler: annuler);
                }),
          ]);
}

/// « Revenir au défaut d'origine » : réapplique la graine du rôle EN NOUVELLE VERSION. Jamais en supprimant l'historique : les décisions passées restent au
/// journal des décisions, et la remise est une décision de plus (motif obligatoire).
Future<void> _revenirAuDefaut(BuildContext ctx, _Ctx x, RoleSec r) async {
  final service = ServiceDroits.de(x.m);
  final motif = await confirmerAvecMotif(ctx,
      titre: 'Revenir au défaut d’origine pour « ${r.label} » ?',
      message:
          'Les droits du rôle retrouvent ceux livrés avec le logiciel. Rien n\'est supprimé : les décisions passées restent au journal des décisions, la remise est une décision de plus (nouvelle version). ${x.diffusion}',
      libelleOk: 'Revenir au défaut');
  if (motif == null || !ctx.mounted) return;
  final res = service.revenirAuDefaut(role: r.id, motif: motif, auteurRole: x.c.role);
  if (res == null) {
    ToastsSigh.afficher(ctx, 'Ce rôle n\'a pas de défaut d\'origine.',
        type: TypeToast.attention, detail: 'Il a été créé en exploitation : aucune graine ne le décrit.');
    return;
  }
  x.derniere = res;
  if (res.issue == 'sans_effet') {
    ToastsSigh.afficher(ctx, 'Les droits de « ${r.label} » sont déjà ceux d\'origine.', type: TypeToast.info);
    return;
  }
  ToastsSigh.afficher(ctx, 'Droits de « ${r.label} » remis au défaut d\'origine.',
      type: TypeToast.succes, detail: 'Nouvelle version ; l\'historique des décisions est conservé.', annuler: res.annuler);
  _annoncerDecision(ctx, x);
}

class _OngletDecisions extends StatelessWidget {
  const _OngletDecisions({required this.x});
  final _Ctx x;

  static const _issues = {
    'en_attente': ('En attente de la mère', TonSigh.attention),
    'appliquee': ('Appliquée', TonSigh.succes),
    'partielle': ('Appliquée en partie', TonSigh.attention),
    'ecartee': ('Écartée (décision plus récente)', TonSigh.attention),
    'sans_effet': ('Sans effet', TonSigh.neutre),
    'refusee': ('Refusée', TonSigh.danger),
  };

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final d in x.m.collection(drCollectionDecisions).actives)
        {
          ...d,
          'quand': _dateHeureIso(d['decideLe']),
          'roleLabel': x.libelle('${d['role']}'),
          'resume': [
            for (final l in ((d['lignes'] as List?) ?? const []))
              if (l is Map)
                '${drLibelleCle('${l['cle']}')} : ${drLibelleValeur('${l['cle']}', l['ancien'])} → ${drLibelleValeur('${l['cle']}', l['nouveau'])}'
                    '${l['statut'] == 'ecartee' ? ' (écarté)' : ''}${l['concurrent'] == true ? ' (concurrente)' : ''}'
          ].join(' ; '),
        }
    ]..sort((a, b) => '${b['decideLe']}'.compareTo('${a['decideLe']}'));
    if (rows.isEmpty) {
      return const CarteSigh(
          titre: 'Décisions de droits',
          child: VideSigh('Aucune décision de droits enregistrée.',
              icone: LucideIcons.history,
              indice: 'Chaque modification de droit — de la mère ou d\'un poste habilité — s\'inscrit ici avec son motif, son auteur et son horodatage.'));
    }
    return TableauSigh(
      titre: 'Décisions de droits',
      lignes: rows,
      taillePage: 15,
      nomExport: 'decisions-droits',
      colonnes: [
        const ColonneTableau(cle: 'quand', libelle: 'Décidée le', sansCoupure: true),
        const ColonneTableau(cle: 'roleLabel', libelle: 'Rôle'),
        const ColonneTableau(cle: 'auteur', libelle: 'Auteur'),
        const ColonneTableau(cle: 'motif', libelle: 'Motif'),
        const ColonneTableau(cle: 'resume', libelle: 'Droits changés'),
        ColonneTableau(
            cle: 'statutDemande',
            libelle: 'Issue',
            rendu: (_, r) {
              final i = _issues['${r['statutDemande']}'] ?? ('${r['statutDemande']}', TonSigh.neutre);
              return BadgeSigh(i.$1, ton: i.$2);
            }),
      ],
    );
  }
}

Future<void> _archiver(BuildContext ctx, _Ctx x, RoleSec r) async {
  final c = x.c;
  final comptes = x.comptes(r.id);
  // Le rôle de la session en cours ne s'archive pas : l'administrateur se retirerait la matrice sous les pieds.
  if (c.role == r.id) {
    ToastsSigh.afficher(
        ctx, 'Impossible d’archiver le rôle de la session en cours.',
        type: TypeToast.erreur,
        detail: 'Se connecter avec un autre profil pour procéder.');
    return;
  }
  final motif = await confirmerAvecMotif(ctx,
      titre: 'Archiver le rôle « ${r.label} » ?',
      message: comptes.isNotEmpty
          ? '${nombre(comptes.length)} compte(s) sont rattachés à ce rôle. Ils ne pourront plus ouvrir de session : la connexion sera refusée par une modale d’échec et chaque tentative vous sera signalée sur cet écran.\n\nConformément aux règles de la clinique, le rôle n’est pas supprimé — il reste restaurable, avec ses habilitations.'
          : 'Aucun compte n’est rattaché à ce rôle. L’archivage reste logique et se défait.',
      libelleOk: 'Archiver le rôle',
      dangereux: true);
  if (motif == null || !ctx.mounted) return;
  final annuler = x.enregistrer(
      r.id,
      {
        'statut': 'archive',
        'archiveLe': iso(c.aujourdhui),
        'archivePar': acteur(c).nom,
        'motifArchivage': motif,
      },
      'Archivage de rôle',
      motif: motif);
  _annoncerDecision(ctx, x);
  ToastsSigh.afficher(ctx, 'Rôle archivé.',
      type: TypeToast.succes,
      detail: comptes.isNotEmpty
          ? '${nombre(comptes.length)} compte(s) désormais bloqué(s).'
          : null,
      annuler: annuler,
      messageAnnulation: 'Archivage annulé — le rôle est de nouveau actif.');
}

void _restaurer(BuildContext ctx, _Ctx x, RoleSec r) {
  final c = x.c;
  x.enregistrer(
      r.id,
      {
        'statut': 'actif',
        'restaureLe': iso(c.aujourdhui),
        'restaurePar': acteur(c).nom
      },
      'Restauration de rôle');
  _annoncerDecision(ctx, x);
  ToastsSigh.afficher(ctx, 'Rôle « ${r.label} » restauré.',
      type: TypeToast.succes,
      detail: 'Ses comptes peuvent de nouveau se connecter.');
}

void _imprimerMatrice(BuildContext ctx, _Ctx x) {
  final c = x.c;
  final lignes = <Map<String, Object?>>[
    for (final r in x.actifs)
      () {
        final ouverts = [
          for (final mo in x.modules)
            if (x.droit(r.id, '${mo['code']}').voir) '${mo['code']}'
        ];
        final figes = [
          for (final mo in x.modules)
            if (x.droit(r.id, '${mo['code']}').voir &&
                x.droit(r.id, '${mo['code']}').lectureSeule)
              '${mo['code']}'
        ];
        return {
          'role': r.label,
          'comptes': nombre(x.comptes(r.id).length),
          'modules': ouverts.isEmpty ? '—' : ouverts.join(', '),
          'lecture': figes.isEmpty ? '—' : figes.join(', '),
        };
      }()
  ];
  afficherApercu(
      ctx,
      PieceA4(
        titre: 'Matrice des droits d’accès (RBAC)',
        sousTitre:
            'Politique de sécurité — situation au ${dateFR(c.aujourdhui)}',
        reference: referenceImpression(c),
        utilisateur: acteur(c).nom,
        edite: c.aujourdhui,
        cartouche: [
          ('Rôles actifs', nombre(x.actifs.length)),
          ('Rôles archivés', nombre(x.archives.length)),
          ('Modules protégés', nombre(x.modules.length)),
          (
            'Comptes utilisateurs',
            nombre(x.m.collection('utilisateurs').actives.length)
          ),
          ('Date d’édition', dateFR(c.aujourdhui)),
        ],
        blocs: [
          BlocTableau(TableauEtat(colonnes: [
            ColonneEtat(libelle: 'Rôle', valeur: (r) => '${r['role']}'),
            ColonneEtat(
                libelle: 'Comptes',
                droite: true,
                valeur: (r) => '${r['comptes']}'),
            ColonneEtat(
                libelle: 'Modules accessibles',
                valeur: (r) => '${r['modules']}'),
            ColonneEtat(
                libelle: 'Dont lecture seule',
                valeur: (r) => '${r['lecture']}'),
          ], lignes: lignes)),
          const BlocTexte(
              'L’accès aux données médicales est réservé au personnel soignant habilité, et l’accès aux données financières et de ressources humaines aux profils comptables et RH habilités. Conformément aux règles de la clinique, un rôle retiré est archivé et non supprimé. Toute dérogation doit être motivée et tracée.',
              italique: true),
        ],
        signatures: const [
          Signature('L’Administrateur système'),
          Signature('La Direction', qualite: PaiQualite.daf),
          Signature('Le Directeur Médical', qualite: PaiQualite.directeurMedical),
        ],
      ));
}
