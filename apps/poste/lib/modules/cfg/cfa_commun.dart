import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/donnees_navigation.dart';
import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../impression/fiche_organigramme.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../kit/validation_poste.dart';
import '../../shell/contexte_ecran.dart';
import '../m14/commun_m14.dart' show rolesDe, surchargesRbac;
import '../m4/mat_commun.dart';

/// Ce que partagent les dix écrans de configuration de CFG : indicateurs, tableau adossé à une collection (`K.creer` + `K.actionsLigne` de la maquette),
/// saisie en modale, archivage annulable (RG-14). Les RÈGLES sont dans `packages/domaine/lib/src/configuration/cfa_regles.dart`, rejouées sur les
/// vecteurs de la maquette ; ces fichiers ne font que les mettre en page.

const cfaSignDa = Signature('La Direction', qualite: PaiQualite.daf);
const cfaSignDm = Signature('Le Directeur Médical', qualite: PaiQualite.directeurMedical);

IconData cfaIcone(String nom) => switch (nom) {
      'layers' => LucideIcons.layers,
      'network' => LucideIcons.network,
      'users-round' => LucideIcons.usersRound,
      'shield' => LucideIcons.shield,
      'pill' => LucideIcons.pill,
      'flask-conical' => LucideIcons.flaskConical,
      'stethoscope' => LucideIcons.stethoscope,
      'help-circle' => LucideIcons.circleQuestionMark,
      'list-ordered' => LucideIcons.listOrdered,
      'shield-off' => LucideIcons.shieldOff,
      'shield-alert' => LucideIcons.shieldAlert,
      'triangle-alert' => LucideIcons.triangleAlert,
      'stamp' => LucideIcons.stamp,
      'tag' => LucideIcons.tag,
      'file-check' => LucideIcons.fileCheck,
      'file-badge' => LucideIcons.fileBadge,
      'list' => LucideIcons.list,
      'calendar-check' => LucideIcons.calendarCheck,
      'receipt-text' => LucideIcons.receiptText,
      'archive' => LucideIcons.archive,
      'scan-line' => LucideIcons.scanLine,
      'list-checks' => LucideIcons.listChecks,
      'eye-off' => LucideIcons.eyeOff,
      'chevrons-up-down' => LucideIcons.chevronsUpDown,
      'message-square' => LucideIcons.messageSquare,
      'check-check' => LucideIcons.checkCheck,
      'bell-ring' => LucideIcons.bellRing,
      'send' => LucideIcons.send,
      'hash' => LucideIcons.hash,
      'scale' => LucideIcons.scale,
      'printer' => LucideIcons.printer,
      _ => LucideIcons.info,
    };

TonSigh cfaTon(String t) => matTon(t);

KpiSigh cfaKpi(CfaKpi k) => KpiSigh(libelle: k.libelle, valeur: k.valeur, icone: cfaIcone(k.icone), ton: cfaTon(k.ton), indice: k.indice);

Widget cfaKpis(List<CfaKpi> kpis) => KpiGrilleSigh(kpis: [for (final k in kpis) cfaKpi(k)]);

/// `K.note` : tons du domaine (`succes`, `attention`, `danger`, `info`).
TonSigh cfaTonNote(String t) => switch (t) {
      'succes' => TonSigh.succes,
      'attention' => TonSigh.attention,
      'danger' => TonSigh.danger,
      _ => TonSigh.info,
    };

/// Une pile de composants séparés de 12 px (`space-y-3`) ou 16 px (`space-y-4`).
Widget cfaPile(List<Widget> enfants, {double espace = 16}) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < enfants.length; i++) ...[if (i > 0) SizedBox(height: espace), enfants[i]]
    ]);

/// Le code en police fixe (`font-mono text-xs`).
Widget cfaCode(Object? t) => Text('${t ?? ''}', style: const TextStyle(fontFamily: matPoliceMono, fontSize: 12, height: 16 / 12, color: JetonsShell.slate900));

Widget cfaGras(String t, {Color couleur = JetonsShell.slate800}) =>
    Text(t, style: TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500, color: couleur));

Widget cfaDiscret(String t) => Text(t, style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate400));

/// Le bandeau de lecture seule : le profil consulte sans pouvoir écrire, et le dit.
Widget cfaLectureSeule(ContexteEcran c) => (!c.droit.editer && c.droit.voir)
    ? Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: NoteSigh('Lecture seule : le profil « ${c.role} » consulte cet écran sans pouvoir y écrire. Les droits se règlent dans la matrice des rôles.', ton: TonSigh.attention))
    : const SizedBox.shrink();

/// `K.source` : la mention de provenance au pied d'un tableau.
Widget cfaSource(String t) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(children: [
      const Icon(LucideIcons.fileCheck2, size: 14, color: JetonsShell.slate400),
      const SizedBox(width: 6),
      Flexible(child: Text(t, style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate400))),
    ]));

/// Une valeur de fiche affichée, « — » si vide.
String cfaOuTiret(Object? v) => cfaVrai(v) ? '$v' : '—';

/// LE TITRE PORTÉ PAR L'AGENT (Direction de Baguidi) : un agent peut porter à l'organigramme un titre autre que son poste (un infirmier surveillant général). Le titre vit sur
/// la fiche du PERSONNEL (`titreOrganigramme`, douze caractères au plus), rattaché au poste par le nom du titulaire, comme partout ; sans titre, le nom seul.
String cfaTitulaireAvecTitre(Magasin m, Object? nom) {
  final n = '${nom ?? ''}';
  for (final a in m.collection('personnel').actives) {
    if ('${a['nomComplet']}' != n) continue;
    final t = '${a['titreOrganigramme'] ?? ''}'.trim();
    return t.isEmpty ? n : '$n ($t)';
  }
  return n;
}

/// Le titulaire d'un POSTE tel qu'il s'écrit : son nom (gardé tel quel, « épse X » comprise) suivi du titre qu'il porte ; vide si le poste est vacant.
String cfaTitulaireDuPoste(Magasin m, Map<String, Object?> poste) {
  final nom = '${poste['titulaire'] ?? ''}'.trim();
  if (nom.isEmpty) return '';
  final t = titrePorteDuPoste(m, poste);
  return t.isEmpty ? nom : '$nom ($t)';
}

/// Une saisie en modale — création ou modification — avec le contrôle métier [avant] de l'appelant (il refuse EN LE DISANT, rien n'est écrit).
/// [fiche] reçoit la saisie et la fiche existante : c'est le `transform` de `K.creer` / `K.actionsLigne`.
void cfaSaisir(BuildContext ctx,
    {required CollectionMagasin col,
    required List<ChampDef> champs,
    required Fiche Function(Map<String, Object?> saisie, Fiche? existante) fiche,
    Fiche? existante,
    required String titreCreation,
    required String entite,
    Map<String, Object?> initiales = const {},
    Map<String, Object?> Function(Fiche)? preparer,
    TailleModale taille = TailleModale.lg,
    String prefixeId = 'ID',
    bool Function(BuildContext ctx, Map<String, Object?> saisie, Fiche? existante)? avant,
    void Function(Fiche creee)? apres,
    void Function(Fiche existante, Fiche modifiee)? apresModification,
    ValidationCrud? validation,
    SigleUnique? sigle}) {
  final c = ContexteEcran.of(ctx);
  final ctl = ControleurFormulaire(champs, existante != null ? {for (final e in (preparer?.call(existante) ?? existante).entries) e.key: e.value is num ? '${e.value}' : e.value} : initiales);
  afficherModale<void>(ctx,
      titre: existante == null ? titreCreation : 'Modifier l’enregistrement',
      sousTitre: existante == null
          ? 'Les champs marqués d’un astérisque sont obligatoires.'
          : '${existante['reference'] ?? existante['numero'] ?? existante['code'] ?? existante['id']}',
      taille: taille,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            // Lot L1 : le choix « Valider » du pied de modale (profil de la famille, élément en attente seulement ; ABSENT sinon).
            if (existante != null && validation != null)
              if (ValidationPoste(c).boutonModale(ctx, validation, existante, fermer) case final b?) b,
            BoutonSigh(
                libelle: existante == null ? 'Créer' : 'Enregistrer',
                icone: existante == null ? LucideIcons.plus : LucideIcons.save,
                onPressed: () async {
                  final saisie = ctl.valider();
                  if (saisie == null) {
                    ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                    return;
                  }
                  if (avant != null && !avant(ctx, saisie, existante)) return;
                  var f = fiche(saisie, existante);
                  // Règle « sigle unique » (domaine) : doublon refusé et nommé, collision signalée et sigle suivant libre attribué.
                  if (sigle != null) {
                    final s = appliquerSigleUnique(ctx, sigle, col, f, existante);
                    if (s == null) return;
                    f = s;
                  }
                  if (validation != null) {
                    // Lot L1 : la famille qui enregistre VALIDE (une ligne de journal, état inclus) ; hors famille l'élément repasse « à valider ».
                    final r = await ValidationPoste(c).enregistrer(ctx, validation, col,
                        avant: existante,
                        valeurs: existante == null ? {'statut': 'actif', ...f, '_creePar': acteur(c).nom, '_creeLe': c.aujourdhui.toIso8601String()} : f,
                        prefixeId: prefixeId);
                    if (r == null || !ctx.mounted) return;
                    fermer();
                    if (existante == null) {
                      ToastsSigh.afficher(ctx, '$entite créé.',
                          type: TypeToast.succes,
                          detail: cfaVrai(r.fiche['libelle']) ? '${r.fiche['libelle']}' : cfaVrai(r.fiche['designation']) ? '${r.fiche['designation']}' : cfaVrai(r.fiche['code']) ? '${r.fiche['code']}' : null,
                          annuler: r.annuler,
                          messageAnnulation: 'Création annulée — la fiche est archivée.');
                      apres?.call(r.fiche);
                    } else {
                      ToastsSigh.afficher(ctx, 'Modifications enregistrées.', type: TypeToast.succes, annuler: r.annuler);
                      apresModification?.call(existante, f);
                    }
                    return;
                  }
                  fermer();
                  if (existante == null) {
                    final r = col.inserer({'statut': 'actif', ...f, '_creePar': acteur(c).nom, '_creeLe': c.aujourdhui.toIso8601String()}, prefixe: prefixeId);
                    ToastsSigh.afficher(ctx, '$entite créé.',
                        type: TypeToast.succes,
                        detail: cfaVrai(r.fiche['libelle']) ? '${r.fiche['libelle']}' : cfaVrai(r.fiche['designation']) ? '${r.fiche['designation']}' : cfaVrai(r.fiche['code']) ? '${r.fiche['code']}' : null,
                        annuler: r.annuler,
                        messageAnnulation: 'Création annulée — la fiche est archivée.');
                    apres?.call(r.fiche);
                  } else {
                    final annuler = col.mettreAJour(existante['id'], f);
                    ToastsSigh.afficher(ctx, 'Modifications enregistrées.', type: TypeToast.succes, annuler: annuler);
                    apresModification?.call(existante, f);
                  }
                }),
          ]);
}

/// Archivage d'une ligne (`K.actionsLigne`) : MOTIF obligatoire, annulable, jamais de suppression (RG-14).
void cfaArchiver(BuildContext ctx, CollectionMagasin col, Fiche f) async {
  final motif = await confirmerAvecMotif(ctx,
      titre: 'Archiver cet enregistrement ?',
      message: 'Archivage logique : la donnée reste consultable et l’opération est annulable.',
      libelleOk: 'Archiver',
      dangereux: true);
  if (motif == null || !ctx.mounted) return;
  final annuler = col.archiver(f['id']);
  ToastsSigh.afficher(ctx, 'Enregistrement archivé.', type: TypeToast.succes, annuler: annuler, messageAnnulation: 'Archivage annulé.');
}

/// Un tableau adossé à une collection construit à la main : les commandes de `K.creer` et `K.actionsLigne`. Une commande dont le droit manque est
/// ABSENTE (et non grisée), et le bandeau de lecture seule le dit.
class CfaTableau extends StatelessWidget {
  const CfaTableau({
    super.key,
    required this.collection,
    required this.colonnes,
    required this.champs,
    required this.entite,
    this.libelleNouveau = 'Nouveau',
    this.titreCreation = 'Nouvel enregistrement',
    this.prefixeId = 'ID',
    this.titre,
    this.lignes,
    this.fiche,
    this.avant,
    this.preparer,
    this.actionsLigneApres,
    this.detail,
    this.titreDetail,
    this.sousTitreDetail,
    this.valeursInitiales,
    this.filtres = const [],
    this.actions = const [],
    this.actionsLigneSup,
    this.taillePage = 12,
    this.triInitial,
    this.sensInitial = 'asc',
    this.nomExport = 'export',
    this.messageVide = 'Aucun enregistrement.',
    this.archivable = true,
    this.modifiable = true,
    this.taille = TailleModale.lg,
    this.creer = true,
    this.apres,
    this.apresModification,
    this.largeurTiroir = 672,
    this.validation,
    this.archivage,
    this.refusArchivage,
    this.effetArchivage,
    this.peutEcrire,
    this.sigle,
  });

  /// Un GESTE RÉSERVÉ plutôt que le droit d'éditer l'écran (types et modalités de versement : `versement_regler`) : quand il est fourni, il décide seul de la création, de la modification et de l'archivage ; refusé, ces commandes sont ABSENTES.
  final bool Function(ContexteEcran)? peutEcrire;

  /// Le champ qui porte un sigle ou un code court UNIQUE : la règle [sigleUnique] du domaine s'applique à l'enregistrement.
  final SigleUnique? sigle;

  final String collection;
  final List<ColonneTableau> colonnes;
  final List<ChampDef> Function(Fiche? existante) champs;
  final String entite;
  final String libelleNouveau;
  final String titreCreation;
  final String prefixeId;
  final String? titre;

  /// Les lignes affichées (par défaut les fiches actives de la collection).
  final List<Fiche> Function(List<Fiche> actives)? lignes;
  final Fiche Function(Map<String, Object?> saisie, Fiche? existante)? fiche;
  final bool Function(BuildContext, Map<String, Object?>, Fiche?)? avant;

  /// Les valeurs du formulaire d'ÉDITION quand elles ne sont pas celles de la fiche (les choix d'une liste relus dans un champ texte).
  final Map<String, Object?> Function(Fiche)? preparer;
  final List<Widget> Function(BuildContext, Fiche)? actionsLigneApres;
  final Widget Function(BuildContext, Fiche)? detail;
  final String Function(Fiche)? titreDetail;
  final String? Function(Fiche)? sousTitreDetail;
  final Map<String, Object?> Function()? valeursInitiales;
  final List<FiltreTableau> filtres;
  final List<Widget> actions;
  final List<Widget> Function(BuildContext, Fiche)? actionsLigneSup;
  final int taillePage;
  final String? triInitial;
  final String sensInitial;
  final String nomExport;
  final String messageVide;
  final bool archivable;

  /// La GARDE de l'archivage d'une ligne (un type déjà utilisé, un poste porteur…) : le refus nommé (code, motif, geste) ou `null`. La même garde vaut pour la commande de ligne ET pour l'archivage de la sélection.
  final RefusArchivage? Function(Fiche)? refusArchivage;

  /// L'écriture d'archivage d'UNE fiche quand elle fait plus que [CollectionMagasin.archiver] (réaffecter les sous-postes) : elle rend l'annulation. Partagée avec l'archivage de la sélection.
  final VoidCallback Function(CollectionMagasin, Fiche)? effetArchivage;

  /// `false` : la commande « Modifier » générique est absente (l'appelant fournit la sienne par [actionsLigneSup] : les postes de l'organigramme passent par le moteur du domaine).
  final bool modifiable;
  final TailleModale taille;
  final bool creer;
  final void Function(Fiche)? apres;

  /// Après une MODIFICATION acceptée (la fiche d'avant, les valeurs écrites) : le texte en vigueur d'un type de pièce devient une nouvelle version datée.
  final void Function(Fiche existante, Fiche modifiee)? apresModification;
  final double largeurTiroir;

  /// `validation: { famille, cible?, siChange? }` de `K.actionsLigne` : bouton Valider par ligne (moteur commun), et modifier remet « à valider ».
  final ValidationCrud? validation;

  /// Archivage PROPRE à l'écran (les postes réaffectent leurs sous-postes) ; absent : [cfaArchiver].
  final void Function(BuildContext, CollectionMagasin, Fiche)? archivage;

  Fiche _fiche(Map<String, Object?> s, Fiche? e) => fiche != null ? fiche!(s, e) : {...s};

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection(collection);
    final peutEditer = peutEcrire != null ? peutEcrire!(c) : c.droit.editer;
    final peutArchiver = peutEcrire != null ? peutEcrire!(c) : c.droit.annuler;
    return ListenableBuilder(
        listenable: validation == null ? col : Listenable.merge([col, c.magasin.collection(valCollectionValidations)]),
        builder: (ctx, _) {
          final rows = lignes != null ? lignes!(col.actives) : col.actives;
          return TableauSigh(
            titre: titre,
            lignes: rows,
            colonnes: colonnes,
            filtres: filtres,
            taillePage: taillePage,
            triInitial: triInitial,
            sensInitial: sensInitial,
            nomExport: nomExport,
            messageVide: messageVide,
            archivage: archivable && peutArchiver
                ? ArchivageLot(
                    collection: col,
                    droit: true,
                    refuser: refusArchivage,
                    archiver: effetArchivage == null ? null : (f, _) => effetArchivage!(col, f),
                    entite: entite)
                : null,
            actions: [
              if (creer && peutEditer)
                BoutonSigh(
                    libelle: libelleNouveau,
                    icone: LucideIcons.plus,
                    taille: TailleBouton.sm,
                    onPressed: () => cfaSaisir(context,
                        col: col,
                        champs: champs(null),
                        fiche: _fiche,
                        titreCreation: titreCreation,
                        entite: entite,
                        initiales: valeursInitiales?.call() ?? const {},
                        taille: taille,
                        prefixeId: prefixeId,
                        avant: avant,
                        sigle: sigle,
                        apres: apres)),
              // VALIDATION EN MASSE (24/11/2026) : le même geste que le bouton de la ligne, répété ; absent hors des rôles de la famille et sans élément à valider.
              if (validation != null)
                if (ValidationPoste(c).boutonMasse(ctx, validation!, rows) case final b?) b,
              ...actions,
            ],
            actionsLigne: (ctx2, f) => [
              if (detail != null)
                BoutonIcone(
                    icone: LucideIcons.eye,
                    libelle: 'Consulter',
                    onPressed: () => afficherTiroir<void>(ctx2,
                        titre: titreDetail != null ? titreDetail!(f) : '${f['reference'] ?? f['numero'] ?? f['code'] ?? 'Détail'}',
                        sousTitre: sousTitreDetail?.call(f),
                        largeurMax: largeurTiroir,
                        corps: detail!(ctx2, f))),
              if (validation != null) ...ValidationPoste(c).boutonsDeLigne(ctx2, validation!, f),
              ...?actionsLigneSup?.call(ctx2, f),
              if (modifiable && peutEditer)
                BoutonIcone(
                    key: Key('cfa:modifier:${f['id']}'),
                    icone: LucideIcons.pencil,
                    libelle: 'Modifier',
                    onPressed: () => cfaSaisir(ctx2,
                        col: col,
                        champs: champs(f),
                        fiche: _fiche,
                        existante: f,
                        titreCreation: titreCreation,
                        entite: entite,
                        taille: taille,
                        avant: avant,
                        preparer: preparer,
                        validation: validation,
                        sigle: sigle,
                        apresModification: apresModification)),
              if (archivable && peutArchiver) BoutonIcone(icone: LucideIcons.archive, libelle: 'Archiver', onPressed: () {
                if (refusArchivage?.call(f) case final r?) {
                  ToastsSigh.afficher(ctx2, 'Archivage refusé : ${r.motif}', type: TypeToast.erreur, detail: '${r.code} — ${r.geste}', duree: const Duration(seconds: 12));
                  return;
                }
                (archivage ?? cfaArchiver)(ctx2, col, f);
              }),
              ...?actionsLigneApres?.call(ctx2, f),
            ],
          );
        });
  }
}

/// La pièce A4 d'un état de CFG (la mise en page est celle de `P.etat`).
void cfaImprimer(BuildContext ctx,
        {required String titre,
        String? sousTitre,
        List<(String, String)> cartouche = const [],
        required List<BlocPiece> blocs,
        List<Signature> signatures = const []}) =>
    matImprimer(ctx, titre: titre, sousTitre: sousTitre, cartouche: cartouche, blocs: blocs, signatures: signatures);

String cfaMoney(Object? v, {bool devise = false}) => money(v, avecDevise: devise);

/// `K.section(titre, contenu)` : un intertitre en petites capitales suivi de son contenu (fiches détaillées).
Widget cfaSection(String titre, Widget contenu) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(titre.toUpperCase(), style: const TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, letterSpacing: 0.6, color: JetonsShell.slate500)),
      const SizedBox(height: 8),
      contenu,
    ]);

/// `D.SECTEURS_ACTIVITE` : le réglage `listes.cfg.secteursActivite` (daté), lu aussi par l'import des natures de facture et la facturation — une seule source.
List<String> cfaSecteursActivite() => ListesReference.valeurs('listes.cfg.secteursActivite');

/// `modulesRole(role)` : les codes des rangées du manifeste dont le rôle voit au moins un écran — droits d'ÉCRAN, surcharges comprises (l'écran
/// l'emporte sur son module, un écran universel s'ouvre à tous).
List<String> cfaModulesDuRole(Magasin m, DonneesNavigation nav, String role) {
  // Un rôle ARCHIVÉ n'ouvre rien : un écran universel ne le ressuscite pas.
  if (rolesDe(m).any((r) => r.id == role && r.archive)) return const [];
  final base = m.collection('rolesBase').toutes;
  final bases = {for (final b in base) '${b['id']}': b};
  final sur = surchargesRbac(m);
  final rangeesMag = m.collection('modulesManifeste').toutes;
  final universels = {
    for (final r in rangeesMag)
      for (final u in ((r['universels'] as List?) ?? const [])) '$u'
  };
  final rangees = <(String, List<String>, bool)>[
    for (final d in nav.manifeste.domaines)
      for (final r in nav.manifeste.rangees.where((r) => r.domaine == d.nom)) (r.code, r.ecrans, r.alias)
  ];
  return cfaModulesRole(
      rangees,
      (code, ecran, alias) => alias
          ? secDroitEcran(role, ecran, code, bases: bases, sur: sur, rolesBase: base, universels: universels).voir
          : nav.matrice.peutVoir(role, ecran));
}

/// Les données de navigation (manifeste + matrice engendrée), que la coque détient et que les écrans ne reçoivent pas : chargées une fois depuis les
/// assets (les tests les posent par [cfaPoserNavigation]).
DonneesNavigation? _navigation;
Future<DonneesNavigation> cfaNavigation() async => _navigation ??= await DonneesNavigation.chargerAssets();
void cfaPoserNavigation(DonneesNavigation d) => _navigation = d;
DonneesNavigation? get cfaNavigationChargee => _navigation;

/// Les valeurs distinctes d'une colonne, triées (`Object.keys(C.groupBy(rows, k)).sort()`).
List<String> cfaDistincts(Iterable<Fiche> rows, String cle) => ({for (final r in rows) '${r[cle]}'}.toList()..sort((a, b) => comparerNaturel(a, b)));
