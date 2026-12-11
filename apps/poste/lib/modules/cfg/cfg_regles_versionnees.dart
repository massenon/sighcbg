import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_installation.dart';
import '../../core/service_parametres.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../m14/commun_m14.dart' show libelleRole;
import 'cfb_commun.dart' show cfbLien;

/// LES RÈGLES VERSIONNÉES À L'ÉCRAN (Configuration v2, 07/12/2026) : chaque paramètre du registre avec sa valeur en vigueur, sa date d'effet, son auteur, son STATUT
/// (« Validé » ou « À valider ») et son historique. Remplace le tableau figé des deux notes de service : tout se LIT dans la base (`parametres`, `validationsParametres`).
///
/// « Valider » ajoute une fiche à `validationsParametres` pour la VERSION en vigueur (jamais une réécriture) ; la commande est ABSENTE sans le droit de régler le paramètre
/// (son geste réservé s'il en déclare un, sinon le droit d'éditer l'écran) et sur un poste rattaché (la configuration est tenue par la mère).

/// Les paramètres que l'écran « Règles de gestion » montre TOUJOURS (spécification du module Configuration) ; s'y ajoutent ceux qui ont au moins une version enregistrée.
const List<String> clesReglesToujoursMontrees = [
  clePlafondAvanceMois,
  cleCotisationEvenements,
  'recouvrement.seuilAutorisationPerte',
  'rh.validiteBadgeMois',
];

/// Le droit de VALIDER le paramètre [d] sur ce poste.
bool peutValiderParametre(ContexteEcran c, DefinitionParametre d, {bool aContresigner = false}) {
  final rattache = ServiceInstallation.de(c.magasin).rattache;
  if (rattache) return false;
  // I (Direction, 09/12/2026) : l'ADMINISTRATEUR et le PROFESSIONNEL NOMMÉ par la mention valident toujours, geste réservé compris (règle du domaine).
  if (refusValidationMention(posteRattache: rattache, role: c.role, libelleRole: libelleRole(c.magasin, c.role), professionnels: professionnelsDeLaDefinition(d)) == null) return true;
  // Une contresignature n'appartient qu'à eux ; une valeur « à valider » garde aussi le chemin d'avant (droit d'éditer et geste réservé du paramètre).
  if (aContresigner) return false;
  if (!c.droit.editer) return false;
  return d.geste == null || gestePeutEcran(c, d.geste!);
}

/// Les professionnels que nomme la mention d'une définition (sa source, à défaut son aide).
List<String> professionnelsDeLaDefinition(DefinitionParametre d) {
  final s = professionnelsNommes(d.source);
  return s.isNotEmpty ? s : professionnelsNommes(d.aide);
}

String _jourFr(String? iso) {
  if (iso == null || iso.length < 10) return 'Depuis l’origine';
  return '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';
}

/// Le badge du statut.
Widget badgeStatutParametre(StatutParametre s, {Key? key}) =>
    BadgeSigh(s.statut, key: key, ton: s.valide ? TonSigh.succes : TonSigh.attention);

/// VALIDE la version en vigueur du paramètre [cle] (fiche ajoutée) ; refus nommé en toast.
Future<void> validerParametre(BuildContext ctx, ContexteEcran c, String cle) async {
  final d = definitionDeParametre(cle);
  if (d == null) return;
  final versions = [for (final f in c.magasin.collection(parCollectionParametres).actives) if (f['cle'] == cle) Parametre.fromJson(f)];
  final validations = c.magasin.collection(colValidationsParametres).toutes;
  final s = statutParametre(cle, versions, validations, parametreDateIso(c.aujourdhui), definition: d);
  if (!peutValiderParametre(c, d, aContresigner: s.aContresigner)) {
    final refus = refusValidationMention(
        posteRattache: ServiceInstallation.de(c.magasin).rattache, role: c.role, libelleRole: libelleRole(c.magasin, c.role), professionnels: professionnelsDeLaDefinition(d));
    if (refus != null) ToastsSigh.afficher(ctx, '${refus.code} : ${refus.motif}', type: TypeToast.erreur, detail: refus.geste);
    return;
  }
  // I (09/12/2026) : un motif FACULTATIF accompagne la validation (qui, quel rôle, quand, motif) ; elle se retire en l'archivant.
  final motif = await confirmerAvecMotif(ctx,
      titre: s.aContresigner ? 'Contresigner « ${d.libelle} » ?' : 'Valider « ${d.libelle} » ?',
      message: 'La validation est tracée (nom, rôle et date) ; la mention à l’écran devient « Validé par ${acteur(c).nom} (${libelleRole(c.magasin, c.role)}) le … ». Motif facultatif.',
      libelleOk: 'Valider',
      motifObligatoire: false,
      motifFacultatif: true);
  if (motif == null || !ctx.mounted) return;
  final r = ficheValidationParametre(
      cle: cle,
      versionId: s.versionId,
      validations: validations,
      par: acteur(c).nom,
      role: c.role,
      roleLibelle: libelleRole(c.magasin, c.role),
      motif: motif,
      le: c.aujourdhui.toUtc().toIso8601String());
  if (r.fiche == null) {
    ToastsSigh.afficher(ctx, 'Cette version est déjà validée.', type: TypeToast.info);
    return;
  }
  c.magasin.collection(colValidationsParametres).inserer(r.fiche!, prefixe: 'VPA');
  ToastsSigh.afficher(ctx, 'Paramètre validé.', type: TypeToast.succes, detail: '« ${d.libelle} » : version en vigueur validée par ${acteur(c).nom}.');
}

/// La sélection de « Tout valider » parmi [definitions], pour la session de [c] (voir `selectionValidationGlobale`).
({List<String> aValider, List<String> contresigner, List<String> professionnel, List<String> sansDroit}) selectionToutValider(ContexteEcran c, Iterable<DefinitionParametre> definitions) {
  final toutes = c.magasin.collection(parCollectionParametres).actives;
  final parCle = <String, List<Parametre>>{};
  for (final f in toutes) {
    parCle.putIfAbsent('${f['cle']}', () => []).add(Parametre.fromJson(f));
  }
  return selectionValidationGlobale(
      definitions: [for (final d in definitions) if (!parFamillesReglageDedie.contains(d.famille)) d],
      versions: (cle) => parCle[cle] ?? const [],
      validations: c.magasin.collection(colValidationsParametres).toutes,
      date: parametreDateIso(c.aujourdhui),
      libelleRole: libelleRole(c.magasin, c.role),
      peutValider: (d) => peutValiderParametre(c, d));
}

/// « TOUT VALIDER (N) » (demande de l'utilisateur, 11/12/2026) : le geste unitaire RÉPÉTÉ sur chaque paramètre « À valider » que la session peut valider. Une fiche de
/// validation PAR paramètre (qui, quel rôle, quand, motif — obligatoire ici : il dit pourquoi on valide en bloc), toutes marquées du même `lot` ; une ligne de journal de
/// synthèse (RG-12). Ce qui demande un professionnel nommé ou une contresignature n'est jamais emporté : la modale le compte et le laisse au geste unitaire.
/// « Annuler » (dans le message) archive les fiches du lot (RG-14) : les paramètres redeviennent « À valider ».
Future<void> validerParametresEnMasse(BuildContext ctx, ContexteEcran c, Iterable<DefinitionParametre> definitions) async {
  final sel = selectionToutValider(c, definitions);
  if (sel.aValider.isEmpty) {
    ToastsSigh.afficher(ctx, 'Aucun paramètre à valider par votre profil.', type: TypeToast.info);
    return;
  }
  final restes = [
    if (sel.professionnel.isNotEmpty) '${sel.professionnel.length} attendent le professionnel nommé par leur mention',
    if (sel.contresigner.isNotEmpty) '${sel.contresigner.length} attendent une contresignature',
    if (sel.sansDroit.isNotEmpty) '${sel.sansDroit.length} relèvent d’un geste que votre profil ne détient pas',
  ];
  final motif = await confirmerAvecMotif(ctx,
      titre: 'Tout valider (${sel.aValider.length})',
      message: 'Vous validez la version en vigueur de ${sel.aValider.length} paramètre(s) « À valider ». Chaque validation est tracée à votre nom, votre rôle et la date du jour, '
          'comme une validation une par une, et la mention devient « Validé par ${acteur(c).nom} (${libelleRole(c.magasin, c.role)}) le … ».'
          '${restes.isEmpty ? '' : ' Ne sont PAS emportés, et restent à valider un par un : ${restes.join(' ; ')}.'}'
          ' Le motif est obligatoire : il est porté sur chaque validation.',
      libelleOk: 'Tout valider',
      motifObligatoire: true);
  if (motif == null || !ctx.mounted) return;
  final col = c.magasin.collection(colValidationsParametres);
  final lot = 'validation globale du ${c.aujourdhui.toUtc().toIso8601String()}';
  final jour = parametreDateIso(c.aujourdhui);
  final ecrites = <Object?>[];
  for (final cle in sel.aValider) {
    final d = definitionDeParametre(cle);
    if (d == null) continue;
    final versions = [for (final f in c.magasin.collection(parCollectionParametres).actives) if (f['cle'] == cle) Parametre.fromJson(f)];
    final s = statutParametre(cle, versions, col.toutes, jour, definition: d);
    final r = ficheValidationParametre(
        cle: cle,
        versionId: s.versionId,
        validations: col.toutes,
        par: acteur(c).nom,
        role: c.role,
        roleLibelle: libelleRole(c.magasin, c.role),
        motif: 'Validation globale : $motif',
        le: c.aujourdhui.toUtc().toIso8601String());
    if (r.fiche == null) continue;
    ecrites.add(col.inserer({...r.fiche!, 'lot': lot}, prefixe: 'VPA').fiche['id']);
  }
  c.magasin.journaliser('Validation globale des paramètres', 'CFG', 'Paramètre', lot, null, {
    'validés': ecrites.length,
    'professionnel nommé (laissés)': sel.professionnel.length,
    'à contresigner (laissés)': sel.contresigner.length,
    'sans le geste (laissés)': sel.sansDroit.length,
    'rôle': c.role,
    'motif': motif,
  });
  if (!ctx.mounted) return;
  ToastsSigh.afficher(ctx, '${ecrites.length} paramètre(s) validé(s).',
      type: TypeToast.succes,
      detail: restes.isEmpty ? 'Lot $lot.' : 'Lot $lot. Restent à valider un par un : ${restes.join(' ; ')}.',
      messageAnnulation: 'Validation globale annulée : les paramètres redeviennent « À valider ».',
      annuler: () {
        for (final id in ecrites) {
          col.archiver(id);
        }
        c.magasin.journaliser('Validation globale annulée', 'CFG', 'Paramètre', lot, {'validés': ecrites.length}, {'archivées': ecrites.length});
      });
}

/// Le bouton « Tout valider (N) » : ABSENT quand rien n'est à valider par la session (poste rattaché compris : la configuration est tenue par la mère).
Widget? boutonToutValiderParametres(ContexteEcran c, Iterable<DefinitionParametre> definitions, {Key? key}) {
  if (ServiceInstallation.de(c.magasin).rattache) return null;
  final n = selectionToutValider(c, definitions).aValider.length;
  if (n == 0) return null;
  return Builder(
      builder: (ctx) => BoutonSigh(
          key: key ?? const Key('param:tout-valider'),
          libelle: 'Tout valider ($n)',
          icone: LucideIcons.badgeCheck,
          variante: VarianteBouton.secondaire,
          onPressed: () => validerParametresEnMasse(ctx, c, definitions)));
}

/// L'HISTORIQUE d'un paramètre : versions, auteurs, dates d'effet, motifs et validations.
void historiqueParametreModale(BuildContext ctx, ContexteEcran c, String cle) {
  final d = definitionDeParametre(cle);
  final versions = [for (final f in c.magasin.collection(parCollectionParametres).actives) if (f['cle'] == cle) Parametre.fromJson(f)];
  final h = historiqueParametre(cle, versions, c.magasin.collection(colValidationsParametres).toutes);
  afficherModale<void>(ctx,
      titre: 'Historique : ${d?.libelle ?? cle}',
      sousTitre: cle,
      taille: TailleModale.lg,
      corps: h.isEmpty
          ? Text('Aucune version enregistrée : le défaut semé s’applique (${d?.defaut == null || '${d?.defaut}'.isEmpty ? 'vide' : d!.defaut}).',
              style: const TextStyle(color: JetonsShell.slate600, fontSize: 14))
          : MiniTableauSigh(colonnes: [
              ColonneMini('Version', (x) => 'v${(x['v'] as Parametre).version}'),
              ColonneMini('Valeur', (x) => '${(x['v'] as Parametre).valeur ?? '—'}'),
              ColonneMini('Date d’effet', (x) => _jourFr((x['v'] as Parametre).dateEffet)),
              ColonneMini('Auteur', (x) => (x['v'] as Parametre).auteur),
              ColonneMini('Motif', (x) => (x['v'] as Parametre).motif ?? '—'),
              // K4 (Direction, 09/12/2026) : « Validé par <nom> (<rôle>) le JJ/MM/AAAA ».
              ColonneMini('Validation', (x) => x['val'] == null ? 'À valider' : mentionValidation((x['val'] as Map).cast<String, Object?>())),
            ], lignes: [
              for (final e in h) {'v': e.version, 'val': e.validation}
            ]),
      pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);
}

/// La carte « Règles métier versionnées » : les paramètres réels, leur statut et leur historique.
class CarteReglesVersionnees extends StatelessWidget {
  const CarteReglesVersionnees({super.key});

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
        listenable: Listenable.merge([c.magasin.collection(parCollectionParametres), c.magasin.collection(colValidationsParametres)]),
        builder: (ctx, _) {
          final service = serviceParametres(c.magasin, auteur: () => 'lecture');
          final jour = parametreDateIso(c.aujourdhui);
          final toutes = c.magasin.collection(parCollectionParametres).actives;
          final validations = c.magasin.collection(colValidationsParametres).toutes;
          final cles = <String>{...clesReglesToujoursMontrees, for (final f in toutes) '${f['cle']}'};
          final lignes = <Map<String, Object?>>[
            for (final cle in cles)
              if (definitionDeParametre(cle) case final d?)
                if (!parFamillesReglageDedie.contains(d.famille))
                  () {
                    final versions = [for (final f in toutes) if (f['cle'] == cle) Parametre.fromJson(f)];
                    final s = statutParametre(cle, versions, validations, jour, definition: d);
                    final v = service.valeur(cle, jour);
                    return <String, Object?>{
                      'id': cle,
                      'cle': cle,
                      'libelle': d.libelle.isEmpty ? cle : d.libelle,
                      'valeur': v == null || '$v'.isEmpty ? 'Non fixée (à valider)' : '${d.libellesChoix['$v'] ?? v}',
                      'dateEffet': _jourFr(s.dateEffet),
                      'auteur': s.auteur,
                      'statut': s.statut,
                      'motif': s.motif,
                      'def': d,
                      'etat': s,
                    };
                  }()
          ]..sort((a, b) => '${a['libelle']}'.compareTo('${b['libelle']}'));
          return CarteSigh(
              key: const Key('cfg:regles-versionnees'),
              titre: 'Règles métier versionnées',
              actions: [
                if (boutonToutValiderParametres(c, [for (final l in lignes) l['def'] as DefinitionParametre], key: const Key('regle:tout-valider')) case final b?) b,
                cfbLien(c, 'm13-notes-service', 'Consulter les notes'),
              ],
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const NoteSigh(
                    'Chaque règle est un paramètre en base, versionné par date : la valeur en vigueur, sa date d’effet, son auteur et son statut se lisent ici. Une valeur sans source arrêtée reste « À valider » jusqu’à sa validation. Les valeurs se règlent à « Paramètres système > Paramètres ».',
                    icone: LucideIcons.history),
                const SizedBox(height: 12),
                TableauSigh(
                  lignes: lignes,
                  taillePage: 15,
                  nomExport: 'regles-versionnees',
                  filtres: const [FiltreTableau(nom: 'statut', libelle: 'Statut', options: [OptionChamp(statutParametreValide), OptionChamp(statutParametreAValider)])],
                  colonnes: [
                    const ColonneTableau(cle: 'libelle', libelle: 'Règle (paramètre)'),
                    const ColonneTableau(cle: 'valeur', libelle: 'Valeur en vigueur'),
                    const ColonneTableau(cle: 'dateEffet', libelle: 'Date d’effet', sansCoupure: true),
                    const ColonneTableau(cle: 'auteur', libelle: 'Auteur'),
                    ColonneTableau(
                        cle: 'statut',
                        libelle: 'Statut',
                        texte: (r) => '${r['statut']} — ${r['motif']}',
                        rendu: (_, r) => badgeStatutParametre(r['etat'] as StatutParametre, key: Key('regle:statut:${r['cle']}'))),
                  ],
                  actionsLigne: (lctx, r) => [
                    BoutonIcone(icone: LucideIcons.history, libelle: 'Historique', onPressed: () => historiqueParametreModale(lctx, c, '${r['cle']}')),
                    if ((!(r['etat'] as StatutParametre).valide || (r['etat'] as StatutParametre).aContresigner) &&
                        peutValiderParametre(c, r['def'] as DefinitionParametre, aContresigner: (r['etat'] as StatutParametre).aContresigner))
                      BoutonIcone(
                          key: Key('regle:valider:${r['cle']}'), icone: LucideIcons.badgeCheck, libelle: 'Valider', onPressed: () => validerParametre(lctx, c, '${r['cle']}')),
                  ],
                ),
              ]));
        });
  }
}
