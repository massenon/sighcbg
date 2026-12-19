import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/service_installation.dart';
import '../../donnees/installation_poste.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m8/commun.dart' show dateDe;
import '../m14/commun_m14.dart' show libelleRole;
import 'cfa_commun.dart';
import 'cfb_configuration_fiscale.dart' show ConfigurationFiscalePoste, cfbModalePortee;

/// `cfg-validations-aib` — « Validations de l’AIB » : TROIS FORMULAIRES DE VALIDATION aux Paramètres (Direction, 09/11/2026, décisions D4, D7 et D8), plus l'échéance.
///
/// 1. « Comptes de l’AIB » : les quatre comptes (AIB subi, AIB retenu ou collecté, imputation, fournisseur) lus par la retenue et par l'AIB subi à la date de la pièce ;
///    marqués « à confirmer par l'expert-comptable » tant qu'aucun décideur n'a validé ; une version de plus ne réécrit pas les pièces déjà passées.
/// 2. « Validation de la base de l’AIB des factures fournisseurs » : le choix de la base (hors taxes, montant facturé), appliqué par le moteur de retenue à
///    partir de la version en vigueur à la date de la facture ;
///
/// LE TAUX N'EST PLUS VALIDÉ ICI (décision du 01/12/2026) : deux taux GÉNÉRAUX (salaires, prestations de service) se SAISISSENT à l'écran « Acompte sur impôt (AIB) »
/// et se modifient à chaque opération ; pour un assureur, le taux se saisit à chaque facture. Retirés : le formulaire « Validation du barème AIB » (1 %, 3 %, 5 %) et
/// l'onglet « Branchement IFU » (situation présumée d'après l'IFU, taux de repli) — l'IFU ne choisit plus rien, et un patient n'a ni IFU ni AIB.
///
/// Chaque validation est une VERSION DATÉE de la collection `parametresAib` : décideur, date de la décision, date d'effet et motif obligatoires, journalisée
/// (RG-12), jamais d'écrasement (une version de plus). Les commandes d'écriture sont ABSENTES sans le droit (matrice des droits des Paramètres) et sur un
/// poste fileul (la configuration est tenue par la mère, puis reprise ici par la synchronisation).
class EcranValidationsAib extends StatelessWidget with EcranMaquette {
  const EcranValidationsAib({super.key});

  @override
  String get titre => 'Validations de l’AIB';

  @override
  String get description =>
      'Deux formulaires de validation : la base de la retenue sur les factures fournisseurs et les comptes de l’AIB. Les taux se saisissent à l’écran « Acompte sur impôt (AIB) ».';

  @override
  String get regle =>
      'Rien n’est écrasé : chaque validation ajoute une version datée (décideur, date de la décision, date d’effet, motif), journalisée. Les taux de l’AIB se saisissent à l’écran « Acompte sur impôt (AIB) ». Les comptes se lisent à la date de la pièce : les pièces déjà passées gardent les leurs.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection(cpaCollection);
    final ancre = ongletValidationsAibDemande;
    ongletValidationsAibDemande = null;
    return ListenableBuilder(
      listenable: Listenable.merge([col, c.magasin.collection('baremeAib'), c.magasin.collection('situationsAib')]),
      builder: (context, _) => cfaPile([
        if (!_peutEcrire(c))
          NoteSigh(_messageSansEcriture(c), key: const Key('aib:ecriture:reserve'), ton: TonSigh.info, icone: LucideIcons.lock),
        _Synthese(c: c),
        OngletsSigh(ancre: ancre, onglets: [
          OngletDef(id: 'base', libelle: 'Base des factures fournisseurs', construire: (_) => _OngletBase(c: c)),
          OngletDef(id: 'comptes', libelle: 'Comptes de l’AIB', construire: (_) => _OngletComptes(c: c)),
          // Direction, 21/11/2026 : l'échéance de l'AIB se règle ici ; elle met à jour la liste, le calendrier et les notifications (règle tenue dans les obligations fiscales).
          OngletDef(id: 'echeance', libelle: 'Échéance de l’AIB', construire: (_) => _OngletEcheance(c: c)),
        ]),
      ]),
    );
  }
}

/// L'onglet demandé à l'ouverture de l'écran par un LIEN PROFOND venu d'un autre écran (le détail du barème de `m12-aib` demande « comptes ») : lu une fois,
/// à l'ouverture, puis vidé — un lien qui resterait collé rouvrirait le mauvais onglet à l'ouverture suivante.
String? ongletValidationsAibDemande;

bool _fileul(ContexteEcran c) => ServiceInstallation.de(c.magasin).rattache;

/// Le droit d'écrire : celui de l'écran (matrice : Direction, DAF, comptable, administrateur ; lecture : aide-comptable, assistant de direction) ET un poste qui tient sa configuration.
bool _peutEcrire(ContexteEcran c) => c.droit.editer && !_fileul(c);

/// POURQUOI les validations (comptes, base, branchement de l'IFU) sont absentes : l'écran le DIT (Direction, 21/11/2026 : « on n'arrive pas à changer le statut », sans message). Le droit est celui de
/// l'écran dans la matrice en force ; aucun nom de rôle n'est écrit ici.
String _messageSansEcriture(ContexteEcran c) => _fileul(c)
    ? 'Réglé sur la mère : ce poste est un fileul rattaché, la configuration de l’AIB est tenue par la mère. Les validations se font sur le poste principal, puis elles sont reprises ici.'
    : 'Lecture seule : valider les comptes ou la base demande le droit d’ÉDITER l’écran « Validations de l’AIB » (matrice des droits). Votre profil le consulte seulement. '
        'Pour l’obtenir : un administrateur règle ce droit depuis Administration › Rôles et permissions, avec un motif.';

/// La version EN VIGUEUR d'une rubrique est-elle VALIDÉE (un décideur, une date de décision) ? La graine semée à l'installation ne l'est pas.
Fiche? _versionValidee(ContexteEcran c, String rubrique) {
  final f = cpaFicheALaDate(c.magasin.collection(cpaCollection).actives, rubrique, c.aujourdhui);
  return f == null || '${f['decideur'] ?? ''}'.trim().isEmpty ? null : f;
}

/// L'en-tête d'un onglet de validation (comptes, base, branchement) : SANS le droit, le message qui dit pourquoi et comment l'obtenir ; AVEC le droit et une version en vigueur qui n'est pas
/// validée (la graine), le bouton qui amène au formulaire. Jamais une commande grisée.
List<Widget> _enteteValidation(ContexteEcran c, String id, String rubrique, GlobalKey cle) => [
      if (!_peutEcrire(c))
        NoteSigh(_messageSansEcriture(c), key: Key('aib:ecriture:reserve:$id'), ton: TonSigh.info, icone: LucideIcons.lock)
      else if (_versionValidee(c, rubrique) == null)
        Align(
            alignment: Alignment.centerLeft,
            child: BoutonSigh(key: Key('aib:aller:$id'), libelle: 'Valider cette version', icone: LucideIcons.gavel, onPressed: () => _defiler(cle))),
    ];

void _defiler(GlobalKey cle) {
  final ctx = cle.currentContext;
  if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 250));
}

/// LA SYNTHÈSE DU PROCESSUS : les trois validations (comptes, base, branchement de l'IFU) et le taux saisi, chacune avec son statut du jour, et ce que le profil connecté peut y
/// faire. Le statut se relit des collections à chaque changement : une validation écrite le fait basculer aussitôt.
class _Synthese extends StatelessWidget {
  const _Synthese({required this.c});
  final ContexteEcran c;

  @override
  Widget build(BuildContext context) {
    final fichesPar = c.magasin.collection(parCollectionParametres).toutes;
    final jour = isoJour(c.aujourdhui);
    final tauxSalaires = aibTauxGeneralA(fichesPar, aibCleTauxSalaires, jour);
    final tauxPrestations = aibTauxGeneralA(fichesPar, aibCleTauxPrestations, jour);
    Widget statut(String rubrique, String libelleOk) {
      final f = _versionValidee(c, rubrique);
      return f == null
          ? const BadgeSigh('À valider (graine)', ton: TonSigh.attention, icone: LucideIcons.triangleAlert)
          : BadgeSigh(_mentionAib(f, libelleOk), ton: TonSigh.succes, icone: LucideIcons.circleCheck);
    }

    final lignes = <Fiche>[
      {'etape': '1', 'objet': 'Les quatre comptes (AIB subi, retenu, imputation, fournisseur)', 'statut': statut(cpaRubriqueComptes, 'Validés')},
      {'etape': '2', 'objet': 'Base de la retenue sur les factures fournisseurs', 'statut': statut(cpaRubriqueBase, 'Validée')},
      {
        'etape': '3',
        'objet': 'Taux généraux de l’AIB (réglés à l’écran « Acompte sur impôt (AIB) », modifiables à chaque opération)',
        'statut': BadgeSigh('Salaires ${aibLibelleTaux(tauxSalaires)} · prestations ${aibLibelleTaux(tauxPrestations)}', ton: TonSigh.info, icone: LucideIcons.percent)
      },
    ];
    return CarteSigh(
        titre: 'Où en est la validation de l’AIB',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          KeyedSubtree(
              key: const Key('aib:synthese'),
              child: MiniTableauSigh(colonnes: [
                ColonneMini('Étape', (x) => '${x['etape']}'),
                ColonneMini('Validation', (x) => '${x['objet']}'),
                ColonneMini('Statut', (x) => '', rendu: (x) => x['statut'] as Widget),
              ], lignes: lignes)),
          const SizedBox(height: 12),
          NoteSigh(
              _peutEcrire(c)
                  ? 'Vous pouvez valider les comptes et la base (onglets ci-dessous, motif obligatoire).'
                  : 'Vous ne pouvez pas valider les comptes ni la base : ${_messageSansEcriture(c)}',
              key: const Key('aib:droits'),
              ton: _peutEcrire(c) ? TonSigh.succes : TonSigh.info,
              icone: _peutEcrire(c) ? LucideIcons.badgeCheck : LucideIcons.lock),
          if (c.ouvre?.call('m12-aib') ?? false) ...[
            const SizedBox(height: 8),
            Align(
                alignment: Alignment.centerLeft,
                child: BoutonSigh(
                    key: const Key('aib:vers-taux'),
                    libelle: 'Saisir le taux de l’AIB',
                    icone: LucideIcons.percent,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => c.aller('m12-aib'))),
          ],
        ]));
  }
}

String _d(Object? v) => v == null || '$v'.isEmpty ? '—' : dateDe(v);

/// K4 (Direction, 09/12/2026) : la mention unique « Validé par <nom> (<rôle>) le JJ/MM/AAAA » — qui a écrit la validation au logiciel (son rôle, la date de saisie) —,
/// suivie de la décision qu'elle porte (décideur, date). Une version d'avant le 09/12/2026 (sans auteur ni rôle gardés) nomme son décideur à la date de la décision.
String _mentionAib(Fiche f, String libelleOk) {
  final auteur = '${f['saisiPar'] ?? ''}'.trim();
  final mention = auteur.isEmpty
      ? mentionValideePar(nom: f['decideur'], le: f['dateDecision'])
      : mentionValideePar(nom: auteur, role: f['saisiRoleLibelle'] ?? f['saisiRole'], le: f['saisiLe'] ?? f['dateDecision']);
  return '$libelleOk — $mention Décision : ${f['decideur'] ?? '—'} du ${_d(f['dateDecision'])}.';
}

/// Les deux champs de la décision, communs aux quatre formulaires : le décideur et la date de la décision sont OBLIGATOIRES.
List<ChampDef> _champsDecision() => const [
      ChampDef.section('La décision'),
      ChampDef(nom: 'decideur', libelle: 'Décideur', requis: true, col: ColChamp.tiers, aide: 'La personne ou l’instance qui décide (la Direction).'),
      ChampDef(nom: 'dateDecision', libelle: 'Date de la décision', type: TypeChamp.date, requis: true, col: ColChamp.tiers),
    ];

const ChampDef _champMotif = ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein, requis: true, aide: 'Pourquoi cette décision : texte, communiqué, avis de l’expert-comptable.');

/// Le numéro et l'identifiant de la prochaine version d'une rubrique : `PAA-BASE-2`.
String _idVersion(String rubrique, int n) =>
    'PAA-${switch (rubrique) { cpaRubriqueBase => 'BASE', cpaRubriqueBranchement => 'IFU', cpaRubriqueComptes => 'COMPTES', _ => 'BAR' }}-$n';

/// Écrit UNE version datée (jamais d'écrasement), puis UNE ligne de journal nommée (RG-12). Rend la fiche écrite.
Fiche _ecrireVersion(ContexteEcran c, String rubrique, String actionJournal, Map<String, Object?> contenu, Map<String, Object?> v) {
  final col = c.magasin.collection(cpaCollection);
  final n = cpaVersionSuivante(col.toutes, rubrique);
  final fiche = <String, Object?>{
    'id': _idVersion(rubrique, n),
    'statut': 'actif',
    'rubrique': rubrique,
    'version': n,
    ...contenu,
    'decideur': '${v['decideur']}'.trim(),
    'dateDecision': isoJour(v['dateDecision']),
    if ('${v['dateEffet'] ?? ''}'.isNotEmpty) 'dateEffet': isoJour(v['dateEffet']),
    'motif': '${v['motif']}'.trim(),
    'saisiPar': acteur(c).nom,
    // K4 (09/12/2026) : le rôle de qui valide, pour la mention « Validé par <nom> (<rôle>) le … ».
    'saisiRole': c.role,
    'saisiRoleLibelle': libelleRole(c.magasin, c.role),
    'saisiLe': isoJour(c.aujourdhui),
  };
  col.ajouterSansJournal(fiche, enTete: true);
  c.magasin.journaliser(actionJournal, 'CFG', cpaCollection, '${fiche['id']}', null, {
    'rubrique': rubrique,
    'version': n,
    ...contenu,
    'decideur': fiche['decideur'],
    'dateDecision': fiche['dateDecision'],
    if (fiche['dateEffet'] != null) 'dateEffet': fiche['dateEffet'],
  });
  return fiche;
}

/// Le tableau des versions d'une rubrique, la plus récente en tête ; la version EN VIGUEUR à la date du jour porte son badge.
Widget _tableVersions(ContexteEcran c, String rubrique, List<ColonneMini> colonnesPropres) {
  final fiches = c.magasin.collection(cpaCollection).actives;
  final versions = cpaVersionsDe(fiches, rubrique).reversed.toList();
  final enVigueur = cpaFicheALaDate(fiches, rubrique, c.aujourdhui);
  return MiniTableauSigh(
      vide: 'Aucune version enregistrée : la graine du moteur s’applique tant qu’une validation n’est pas écrite.',
      colonnes: [
        ColonneMini('Version', (f) => 'v${f['version']}', rendu: (f) => cfaCode('v${f['version']}')),
        ColonneMini('Statut', (f) => '', rendu: (f) {
          if (f['graine'] == true && '${f['decideur'] ?? ''}'.isEmpty) return const BadgeSigh('Graine, à valider', ton: TonSigh.attention, icone: LucideIcons.triangleAlert);
          if (enVigueur != null && f['id'] == enVigueur['id']) return const BadgeSigh('En vigueur', ton: TonSigh.succes, icone: LucideIcons.circleCheck);
          final effet = '${f['dateEffet'] ?? ''}';
          return effet.isNotEmpty && isoJour(effet).compareTo(isoJour(c.aujourdhui)) > 0
              ? const BadgeSigh('À venir', ton: TonSigh.info)
              : const BadgeSigh('Remplacée');
        }),
        ColonneMini('Depuis le', (f) => f['dateEffet'] == null ? 'l’ouverture' : _d(f['dateEffet'])),
        ...colonnesPropres,
        ColonneMini('Décideur', (f) => '${f['decideur'] ?? '—'}'),
        ColonneMini('Décision du', (f) => _d(f['dateDecision'])),
        ColonneMini('Motif', (f) => '${f['motif'] ?? '—'}'),
      ],
      lignes: versions);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 2. Validation de la base de l'AIB des factures fournisseurs
// ---------------------------------------------------------------------------------------------------------------------------------------------

class _OngletBase extends StatefulWidget {
  const _OngletBase({required this.c});
  final ContexteEcran c;
  @override
  State<_OngletBase> createState() => _EtatBase();
}

class _EtatBase extends State<_OngletBase> {
  ControleurFormulaire? _ctl;
  final GlobalKey _cle = GlobalKey();
  ContexteEcran get c => widget.c;

  @override
  void dispose() {
    _ctl?.dispose();
    super.dispose();
  }

  ControleurFormulaire _formulaire() => _ctl ??= ControleurFormulaire([
        const ChampDef.section('La base de la retenue'),
        ChampDef(
            nom: 'base',
            libelle: 'Base de l’AIB retenu sur une facture fournisseur',
            type: TypeChamp.select,
            requis: true,
            col: ColChamp.plein,
            options: [for (final b in cpaBases) OptionChamp(b.$1, b.$2)],
            aide: 'Hors taxes : la base est le montant hors taxes de la facture quand il est renseigné ; sinon le montant facturé, et la fenêtre de retenue le dit.'),
        const ChampDef(
            nom: 'dateEffet',
            libelle: 'Date d’effet',
            type: TypeChamp.date,
            requis: true,
            aide: 'Le moteur applique à chaque facture la version en vigueur à SA date : une version de plus ne change pas une retenue déjà constatée.'),
        ..._champsDecision(),
        _champMotif,
      ], {
        'base': cpaParametresALaDate(c.magasin.collection(cpaCollection).actives, c.aujourdhui).base,
      });

  void _enregistrer() {
    final ctl = _ctl!;
    final v = ctl.valider();
    if (v == null) {
      ToastsSigh.afficher(context, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
      return;
    }
    final col = c.magasin.collection(cpaCollection);
    final refus = cpaControlerVersion(cpaRubriqueBase, v, col.toutes, c.aujourdhui);
    if (refus != null) {
      ToastsSigh.afficher(context, 'Validation refusée.', type: TypeToast.erreur, detail: refus, duree: const Duration(seconds: 9));
      return;
    }
    final f = _ecrireVersion(c, cpaRubriqueBase, 'Validation de la base de l’AIB des factures fournisseurs', {'base': '${v['base']}'}, v);
    ToastsSigh.afficher(context, 'Base de l’AIB validée.',
        type: TypeToast.succes, detail: 'Version ${f['version']} : ${[for (final b in cpaBases) if (b.$1 == f['base']) b.$2].first}, à compter du ${_d(f['dateEffet'])}.');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = cpaParametresALaDate(c.magasin.collection(cpaCollection).actives, c.aujourdhui);
    final libelleBase = [for (final b in cpaBases) if (b.$1 == p.base) b.$2].first;
    return cfaPile([
      NoteSigh(
          'Base en vigueur au ${dateFR(c.aujourdhui)} : $libelleBase — ${p.provenance}. Sur une facture dont le hors-taxes n’est pas renseigné, la retenue se calcule sur le montant facturé et la fenêtre de retenue le dit.',
          ton: p.deLaGraine ? TonSigh.attention : TonSigh.info,
          icone: LucideIcons.info),
      ..._enteteValidation(c, 'base', cpaRubriqueBase, _cle),
      if (_peutEcrire(c))
        KeyedSubtree(
            key: _cle,
            child: CarteSigh(
            titre: 'Validation de la base de l’AIB des factures fournisseurs',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              FormulaireSigh(controleur: _formulaire()),
              const SizedBox(height: 16),
              BoutonSigh(key: const Key('aib:valider:base'), libelle: 'Enregistrer la validation', icone: LucideIcons.gavel, onPressed: _enregistrer),
            ]))),
      CarteSigh(
          titre: 'Versions de la base (la plus récente en tête)',
          child: _tableVersions(c, cpaRubriqueBase, [
            ColonneMini('Base', (x) => [for (final b in cpaBases) if (b.$1 == '${x['base']}') b.$2].firstOrNull ?? '—'),
          ])),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 4. Comptes de l'AIB
// ---------------------------------------------------------------------------------------------------------------------------------------------

class _OngletComptes extends StatefulWidget {
  const _OngletComptes({required this.c});
  final ContexteEcran c;
  @override
  State<_OngletComptes> createState() => _EtatComptes();
}

class _EtatComptes extends State<_OngletComptes> {
  ControleurFormulaire? _ctl;
  final GlobalKey _cle = GlobalKey();
  ContexteEcran get c => widget.c;

  @override
  void dispose() {
    _ctl?.dispose();
    super.dispose();
  }

  ControleurFormulaire _formulaire() {
    final p = cpaComptesALaDate(c.magasin.collection(cpaCollection).actives, c.aujourdhui);
    return _ctl ??= ControleurFormulaire([
      const ChampDef.section('Les comptes de l’AIB'),
      const ChampDef(nom: 'compteAibSubi', libelle: 'Compte de l’AIB subi (créance sur l’État)', requis: true, col: ColChamp.tiers, aide: 'Débité quand un fournisseur facture un AIB à la clinique.'),
      const ChampDef(nom: 'compteAibRetenu', libelle: 'Compte de l’AIB retenu ou collecté (dette)', requis: true, col: ColChamp.tiers, aide: 'Crédité par la retenue d’AIB sur une facture fournisseur.'),
      const ChampDef(nom: 'compteImputation', libelle: 'Compte d’imputation', requis: true, col: ColChamp.tiers, aide: 'Impôt sur les bénéfices : indiqué en lecture au registre de l’AIB, jamais écrit.'),
      const ChampDef(nom: 'compteFournisseur', libelle: 'Compte fournisseur', requis: true, col: ColChamp.tiers, aide: 'Débité par la retenue, crédité par l’AIB subi.'),
      const ChampDef(
          nom: 'dateEffet',
          libelle: 'Date d’effet',
          type: TypeChamp.date,
          requis: true,
          col: ColChamp.tiers,
          aide: 'Le moteur lit, pour chaque pièce, la version en vigueur à SA date : une version de plus ne réécrit pas les pièces déjà passées.'),
      ..._champsDecision(),
      _champMotif,
    ], {
      'compteAibSubi': p.subi,
      'compteAibRetenu': p.retenu,
      'compteImputation': p.imputation,
      'compteFournisseur': p.fournisseur,
    });
  }

  void _enregistrer() {
    final ctl = _ctl!;
    final v = ctl.valider();
    if (v == null) {
      ToastsSigh.afficher(context, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
      return;
    }
    final col = c.magasin.collection(cpaCollection);
    final refus = cpaControlerVersion(cpaRubriqueComptes, v, col.toutes, c.aujourdhui);
    if (refus != null) {
      ToastsSigh.afficher(context, 'Validation refusée.', type: TypeToast.erreur, detail: refus, duree: const Duration(seconds: 9));
      return;
    }
    final f = _ecrireVersion(c, cpaRubriqueComptes, 'Validation des comptes de l’AIB', {
      'compteAibSubi': '${v['compteAibSubi']}'.trim(),
      'compteAibRetenu': '${v['compteAibRetenu']}'.trim(),
      'compteImputation': '${v['compteImputation']}'.trim(),
      'compteFournisseur': '${v['compteFournisseur']}'.trim(),
    }, v);
    ToastsSigh.afficher(context, 'Comptes de l’AIB validés.',
        type: TypeToast.succes, detail: 'Version ${f['version']} à compter du ${_d(f['dateEffet'])} : les pièces antérieures gardent leurs comptes.');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = cpaComptesALaDate(c.magasin.collection(cpaCollection).actives, c.aujourdhui);
    return cfaPile([
      NoteSigh(
          'Comptes en vigueur au ${dateFR(c.aujourdhui)} : AIB subi ${p.subi}, AIB retenu ${p.retenu}, imputation ${p.imputation}, fournisseur ${p.fournisseur} — ${p.provenance}. '
          '${p.deLaGraine ? 'Aucune version n’est enregistrée : la graine du code répond (repli) jusqu’à la première validation. ' : ''}'
          'La retenue et l’AIB subi lisent la version en vigueur à la date de la pièce ; une pièce déjà passée garde ses comptes d’origine.',
          ton: p.aConfirmer ? TonSigh.attention : TonSigh.info,
          icone: p.aConfirmer ? LucideIcons.triangleAlert : LucideIcons.info),
      if (p.aConfirmer)
        KeyedSubtree(
            key: const Key('aib:comptes-a-confirmer'),
            child: NoteSigh(
                'À VALIDER : le compte de l’AIB subi validé est $cpdCompteAibSubiDecide (« État, avances et acomptes versés sur impôts », validation du 10/12/2026) ; les comptes de l’AIB retenu, d’imputation et du fournisseur restent à valider. Le marquage tombe à la validation (décideur et date de la décision).',
                ton: TonSigh.attention,
                icone: LucideIcons.triangleAlert)),
      ..._enteteValidation(c, 'comptes', cpaRubriqueComptes, _cle),
      if (_peutEcrire(c))
        KeyedSubtree(
            key: _cle,
            child: CarteSigh(
            titre: 'Validation des comptes de l’AIB',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              FormulaireSigh(controleur: _formulaire()),
              const SizedBox(height: 16),
              BoutonSigh(key: const Key('aib:valider:comptes'), libelle: 'Enregistrer la validation', icone: LucideIcons.gavel, onPressed: _enregistrer),
            ]))),
      CarteSigh(
          titre: 'Versions des comptes (la plus récente en tête)',
          child: _tableVersions(c, cpaRubriqueComptes, [
            ColonneMini('AIB subi', (x) => '${x['compteAibSubi'] ?? '—'}'),
            ColonneMini('AIB retenu', (x) => '${x['compteAibRetenu'] ?? '—'}'),
            ColonneMini('Imputation', (x) => '${x['compteImputation'] ?? '—'}'),
            ColonneMini('Fournisseur', (x) => '${x['compteFournisseur'] ?? '—'}'),
            ColonneMini('Confirmation', (x) => '${x['decideur'] ?? ''}'.isEmpty ? 'À valider' : 'Validée'),
          ])),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 5. Échéance de l'AIB (Direction, 21/11/2026)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// L'ÉCHÉANCE DE L'AIB : la règle de périodicité de l'obligation (jour du mois) et les prochaines dates qui en découlent. Ce n'est PAS une seconde source : la règle vit dans
/// `obligationsFiscales` (versions datées, historique, journal RG-12) ; modifier le jour ici est le MÊME geste que « Obligations et règles » (`modifierObligation`), qui régénère les
/// échéances non payées à partir de la date d'effet. La liste, le calendrier et les notifications portent donc aussitôt la nouvelle date ; une échéance payée ne bouge jamais.
/// Un fileul ne modifie rien (la mère décide) ; sans le droit d'écrire, la commande est absente.
class _OngletEcheance extends StatelessWidget {
  const _OngletEcheance({required this.c});
  final ContexteEcran c;

  @override
  Widget build(BuildContext context) {
    final cf = ConfigurationFiscalePoste(c);
    return ListenableBuilder(
      listenable: Listenable.merge([cf.obligations, cf.historique, cf.echeances]),
      builder: (ctx, _) {
        final regles = [for (final o in cf.obligationsALaDate()) if (o['type'] == 'obligation' && '${o['famille']}' == cfbFamilleAib) o];
        if (regles.isEmpty) {
          return const NoteSigh('Aucune obligation de cette famille n’est en vigueur : rien à régler ici.', ton: TonSigh.info, icone: LucideIcons.info);
        }
        final peut = _peutEcrire(c) && c.droit.editer;
        final visibles = [for (final e in echeancesVisibles(c.magasin)) if (e['paye'] != true) e];
        return cfaPile([
          NoteSigh(
              'La règle de l’échéance est tenue dans « Obligations et règles » (versions datées, journalisées). Modifier le jour ici est le même geste : les échéances non payées sont '
              'régénérées à partir de la date d’effet ; la liste, le calendrier et les notifications portent aussitôt la nouvelle date.',
              ton: TonSigh.info,
              icone: LucideIcons.calendarClock),
          for (final o in regles)
            CarteSigh(
                titre: '${o['libelle']} (${o['code']})',
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(
                      o['periodicite'] == 'mensuelle'
                          ? 'Échéance le ${o['jour']} de chaque mois${o['declaration'] == null ? '' : ' · ${o['declaration']}'}.'
                          : 'Échéance annuelle, le ${o['jour']} du mois ${nombreOuZero(o['mois']).toInt() + 1}.',
                      key: Key('aib:echeance:regle:${o['code']}')),
                  const SizedBox(height: 8),
                  Builder(builder: (_) {
                    final prochaines = [for (final e in visibles) if ('${e['code']}' == '${o['code']}') e]..sort((a, b) => '${a['echeance']}'.compareTo('${b['echeance']}'));
                    if (prochaines.isEmpty) return const Text('Aucune échéance à venir pour cette obligation.');
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Prochaines échéances'),
                      for (final e in prochaines.take(3)) Text('${e['periode']} : ${_d(e['echeance'])}', key: Key('aib:echeance:prochaine:${e['id']}')),
                    ]);
                  }),
                  if (peut) ...[
                    const SizedBox(height: 12),
                    Align(
                        alignment: Alignment.centerLeft,
                        child: BoutonSigh(
                            key: Key('aib:echeance:modifier:${o['code']}'),
                            libelle: 'Modifier l’échéance',
                            icone: LucideIcons.pencil,
                            variante: VarianteBouton.secondaire,
                            onPressed: () => _modifier(ctx, cf, o))),
                  ],
                ])),
          for (final v in cf.obligationsAVenir().where((v) => regles.any((o) => '${o['code']}' == v.code)))
            NoteSigh('Version à venir : ${v.code} à compter du ${_d(v.dateEffet)}.', ton: TonSigh.attention, icone: LucideIcons.calendarClock),
        ]);
      },
    );
  }

  /// Le jour, puis la modale de portée (date d'effet et motif obligatoires) : le geste est celui de `cfb_fiscal.dart`.
  void _modifier(BuildContext ctx, ConfigurationFiscalePoste cf, Fiche o) {
    final f = ControleurFormulaire(const [
      ChampDef(nom: 'jour', libelle: 'Jour de l’échéance', type: TypeChamp.nombre, requis: true, col: ColChamp.tiers, aide: 'Jour du mois, de 1 à 31 ; reporté au jour ouvrable suivant s’il tombe un week-end.'),
    ], {'jour': '${o['jour']}'});
    afficherModale<void>(ctx,
        titre: 'Modifier l’échéance ${o['code']}',
        sousTitre: '${o['libelle']}',
        taille: TailleModale.lg,
        corps: FormulaireSigh(controleur: f),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('aib:echeance:continuer'),
                  libelle: 'Continuer',
                  icone: LucideIcons.arrowRight,
                  onPressed: () {
                    final v = f.valider();
                    if (v == null) {
                      ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                      return;
                    }
                    fermer();
                    final valeurs = <String, Object?>{
                      'libelle': o['libelle'],
                      'periodicite': o['periodicite'],
                      'jour': v['jour'],
                      'mois': o['mois'] == null ? '' : '${o['mois']}',
                      'part': o['part'] == null ? '' : '${o['part']}',
                      'declaration': o['declaration'] ?? '',
                      'note': o['note'] ?? '',
                    };
                    cfbModalePortee(ctx,
                        cf: cf,
                        sousTitre: '${o['code']} : ${o['libelle']}',
                        explication: 'L’échéance change pour l’avenir : à partir de la date d’effet, les échéances non payées sont régénérées ; avant, rien ne bouge.',
                        minimum: o['dateEffet'],
                        impact: (d) => cfbAnnoncePortee(cfbEcheancesImpactees(cf.echeances.toutes, '${o['code']}', d)),
                        appliquer: (dateEffet, motif) {
                          try {
                            final r = cf.modifierObligation(o, valeurs, dateEffet: dateEffet, motif: motif);
                            if (!r.ok) return r.refus;
                          } on EcritureRefusee catch (e) {
                            return CfbRefus('FILEUL_LECTURE_SEULE', e.motif);
                          }
                          final e = cf.derniereRegeneration;
                          ToastsSigh.afficher(ctx, 'Échéance ${o['code']} modifiée.',
                              type: TypeToast.succes,
                              detail: e == null ? null : '${e.conservees} payée(s) conservée(s), ${e.archivees} non payée(s) régénérée(s), ${e.creees} recréée(s) : liste, calendrier et notifications à jour.');
                          return null;
                        });
                  }),
            ]);
  }
}
