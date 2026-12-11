import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_parametres.dart' show seuilClinique;
import '../../documents/panneau_scan.dart';
import '../../documents/service_fichiers.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'rhb_commun.dart';
import 'rhc_assurance_service.dart';
import 'rhc_badge_carte.dart';
import 'rhe_commun.dart';
import 'rhe_complements.dart' show rheCleBadges, rheColPieces, rheRefusCleBadgesAbsente, rheTypesPieces;

/// SECOND LOT DE COMPLÉMENTS RH (Direction, 06/12/2026) : dossier de l'agent (photographie, pièces numérisées, contrat en cours, couverture M10), fiches de poste (profil de
/// droits lu de la matrice, duplication), badges (perte déclarée, planche préparée, lot imprimé enregistré, badge de prestataire). Règles : `rh2_complements.dart`.

// =====================================================================================================================
// PERSONNEL : contrat en cours, couverture M10, photographie
// =====================================================================================================================

/// Le statut du contrat EN COURS de l'agent (« Sans contrat en cours » sinon), calculé au domaine.
String rhfStatutContratAgent(ContexteEcran c, Fiche agent) {
  final auj = rheAujourdhui(c);
  final k = rh2ContratEnCours(agent['id'], c.magasin.collection('contrats').actives, date: auj);
  if (k == null) return 'Sans contrat en cours';
  return '${k['nature'] ?? ''} — ${rh2Libelle(rh2StatutsContrat, rh2StatutContrat(k, aujourdhui: auj, horizonJours: rheHorizonsContrat(c).last))}';
}

/// La COUVERTURE M10 de chaque agent (droits ouverts ou clos à la date), lue par la fonction de l'assurance du personnel (jamais recalculée ici).
Map<String, String> rhfCouverturesM10(ContexteEcran c) => {for (final l in AssurancePersonnelPoste(c.magasin).repertoire(c.aujourdhui)) '${l['agentId']}': '${l['droits']}'};

String rhfLibelleM10(String? droits) => droits == apDroitsOuverts ? 'Couvert' : (droits == apDroitsClos ? 'Droits clos' : 'Non inscrit');

/// Les filtres ajoutés au registre du personnel : type de contrat, statut du contrat, couverture M10.
List<FiltreTableau> rhfFiltresPersonnel(ContexteEcran c) {
  final contrats = c.magasin.collection('contrats').actives;
  final auj = rheAujourdhui(c);
  final m10 = rhfCouverturesM10(c);
  final natures = {for (final k in contrats) if ('${k['nature'] ?? ''}'.isNotEmpty) '${k['nature']}'}.toList()..sort();
  return [
    FiltreTableau(
        nom: 'typeContrat',
        libelle: 'Type de contrat',
        options: [for (final n in natures) OptionChamp(n), const OptionChamp(rh2SansContrat, 'Sans contrat en cours')],
        correspond: (r, v) => rh2TypeContratEnCours(r['id'], contrats, date: auj) == v),
    FiltreTableau(
        nom: 'statutContrat',
        libelle: 'Statut du contrat',
        options: [for (final s in rh2StatutsContrat) OptionChamp(s.id, s.label)],
        correspond: (r, v) {
          final k = rh2ContratEnCours(r['id'], contrats, date: auj);
          return k != null && rh2StatutContrat(k, aujourdhui: auj, horizonJours: rheHorizonsContrat(c).last) == v;
        }),
    FiltreTableau(
        nom: 'couvertureM10',
        libelle: 'Couverture M10',
        options: const [OptionChamp(apDroitsOuverts, 'Couvert'), OptionChamp(apDroitsClos, 'Droits clos')],
        correspond: (r, v) => (m10['${r['id']}'] ?? apDroitsClos) == v),
  ];
}

/// L'avatar d'un agent : sa photographie (URL de données) si elle est enregistrée, sinon ses initiales.
Widget rhfAvatarAgent(Fiche agent, {double taille = 28}) {
  final photo = rhcPhoto(agent['photo']);
  if (photo != null) {
    return ClipOval(child: Image.memory(photo, width: taille, height: taille, fit: BoxFit.cover, errorBuilder: (_, __, ___) => SizedBox(width: taille, height: taille)));
  }
  return Container(
      width: taille,
      height: taille,
      alignment: Alignment.center,
      decoration: const BoxDecoration(color: JetonsShell.slate100, shape: BoxShape.circle),
      child: Text(rhaInitiales(agent['nomComplet']), style: const TextStyle(color: JetonsShell.slate600, fontSize: 10, fontWeight: FontWeight.w600)));
}

/// La taille maximale d'une photographie d'agent rangée dans sa fiche (contrainte TECHNIQUE de la base et du badge, pas une règle de la clinique).
const int rhfPhotoOctetsMax = 300 * 1024;

/// La carte « Photographie » de la fiche d'un agent : choisir une image (JPEG ou PNG, sélecteur du poste), la retirer. La photographie est reprise sur le badge à son émission.
class RhfPhotoAgent extends StatelessWidget {
  const RhfPhotoAgent({super.key, required this.agent, required this.c});
  final Fiche agent;
  final ContexteEcran c;

  @override
  Widget build(BuildContext context) => CarteSigh(
      key: const Key('rhf:photo-agent'),
      titre: 'Photographie',
      actions: [
        if (c.droit.editer)
          BoutonSigh(key: const Key('rhf:photo-choisir'), libelle: 'Choisir une photographie', icone: LucideIcons.image, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _choisir(context)),
        if (c.droit.editer && '${agent['photo'] ?? ''}'.isNotEmpty)
          BoutonIcone(icone: LucideIcons.imageOff, libelle: 'Retirer la photographie', onPressed: () {
            final annuler = c.magasin.collection('personnel').mettreAJour(agent['id'], {'photo': null});
            ToastsSigh.afficher(context, 'Photographie retirée.', type: TypeToast.succes, annuler: annuler);
          }),
      ],
      child: Row(children: [
        rhfAvatarAgent(agent, taille: 72),
        const SizedBox(width: 16),
        const Expanded(child: Text('JPEG ou PNG. La photographie est reprise sur le badge émis ensuite ; un badge déjà émis garde la sienne (le rééditer).', style: rhbPetit)),
      ]));

  Future<void> _choisir(BuildContext ctx) async {
    final f = await SelecteursScan.choisir(docFamillePersonnel);
    if (f == null || !ctx.mounted) return;
    final fmt = docFormatDesOctets(f.octets);
    if (fmt == null || (fmt.id != 'jpeg' && fmt.id != 'png')) {
      return rheRefus(ctx, const RefusRh2('PHOTO_FORMAT_REFUSE', 'La photographie doit être une image JPEG ou PNG.', 'Choisir une image JPEG ou PNG.'));
    }
    if (f.octets.length > rhfPhotoOctetsMax) {
      return rheRefus(ctx, RefusRh2('PHOTO_TROP_LOURDE', 'L’image pèse ${docPoids(f.octets.length)} ; une photographie d’agent ne dépasse pas ${docPoids(rhfPhotoOctetsMax)}.', 'Réduire l’image (recadrage, résolution plus basse).'));
    }
    final annuler = c.magasin.collection('personnel').mettreAJour(agent['id'], {'photo': 'data:${fmt.mime};base64,${base64.encode(f.octets)}'});
    if (ctx.mounted) ToastsSigh.afficher(ctx, 'Photographie enregistrée.', type: TypeToast.succes, annuler: annuler);
  }
}

// =====================================================================================================================
// PIÈCES DU DOSSIER : vrais fichiers numérisés (numérisation du poste, famille « personnel »)
// =====================================================================================================================

/// Les commandes d'une pièce du dossier : joindre (ou remplacer) le fichier numérisé, l'ouvrir, le télécharger. Le fichier part chez la mère sous son nom normalisé.
List<Widget> rhfCommandesPiece(BuildContext ctx, ContexteEcran c, Fiche piece) {
  final scan = docScan(piece);
  return [
    if (c.droit.editer)
      BoutonIcone(icone: LucideIcons.upload, libelle: scan == null ? 'Joindre le fichier numérisé' : 'Remplacer le fichier numérisé', onPressed: () => rhfDeposerPiece(ctx, c, piece)),
    if (scan != null) ...[
      BoutonIcone(icone: LucideIcons.externalLink, libelle: 'Ouvrir le fichier', onPressed: () => _ouvrir(ctx, c, piece)),
      BoutonIcone(icone: LucideIcons.download, libelle: 'Télécharger le fichier', onPressed: () => _telecharger(ctx, c, piece)),
    ],
  ];
}

Future<void> rhfDeposerPiece(BuildContext ctx, ContexteEcran c, Fiche piece, {bool confirmerAilleurs = false}) async {
  final f = await SelecteursScan.choisir(docFamillePersonnel);
  if (f == null || !ctx.mounted) return;
  await _deposer(ctx, c, piece, f, confirmerAilleurs: confirmerAilleurs);
}

Future<void> _deposer(BuildContext ctx, ContexteEcran c, Fiche piece, ScanChoisi f, {bool confirmerAilleurs = false}) async {
  try {
    final r = await ServiceFichiers.de(c.magasin).deposer(famille: docFamillePersonnel, ficheId: piece['id'], nomOrigine: f.nom, octets: f.octets, confirmerAilleurs: confirmerAilleurs);
    if (ctx.mounted) {
      ToastsSigh.afficher(ctx, r.remplacement ? 'Fichier numérisé remplacé.' : 'Fichier numérisé joint.', type: TypeToast.succes, detail: '${r.scan['nomNormalise']}', annuler: r.annuler);
    }
  } on DocAvertissement catch (a) {
    if (!ctx.mounted) return;
    final ok = await confirmerSigh(ctx, titre: 'Fichier déjà rattaché', message: '${a.motif} Le rattacher aussi à cette pièce ?', libelleOk: 'Rattacher');
    if (ok && ctx.mounted) await _deposer(ctx, c, piece, f, confirmerAilleurs: true);
  } catch (e) {
    if (ctx.mounted) annoncerRefus(ctx, e);
  }
}

Future<void> _ouvrir(BuildContext ctx, ContexteEcran c, Fiche piece) async {
  try {
    await ServiceFichiers.de(c.magasin).ouvrir(famille: docFamillePersonnel, fiche: piece);
  } catch (e) {
    if (ctx.mounted) annoncerRefus(ctx, e);
  }
}

Future<void> _telecharger(BuildContext ctx, ContexteEcran c, Fiche piece) async {
  try {
    final chemin = await ServiceFichiers.de(c.magasin).telecharger(famille: docFamillePersonnel, fiche: piece);
    if (ctx.mounted) ToastsSigh.afficher(ctx, 'Fichier téléchargé.', type: TypeToast.succes, detail: chemin);
  } catch (e) {
    if (ctx.mounted) annoncerRefus(ctx, e);
  }
}

/// Le tableau des pièces remises d'un agent, avec leur fichier numérisé.
class RhfPiecesAgent extends StatelessWidget {
  const RhfPiecesAgent({super.key, required this.agent, required this.c});
  final Fiche agent;
  final ContexteEcran c;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: c.magasin.collection(rheColPieces),
      builder: (ctx, _) {
        final pieces = trierPar([for (final p in c.magasin.collection(rheColPieces).actives) if (p['employeId'] == agent['id']) p], (p) => p['date'], descendant: true);
        if (pieces.isEmpty) return const Text('Aucune pièce enregistrée.', style: rhbPetit);
        return MiniTableauSigh(colonnes: [
          ColonneMini('Pièce', (p) => rh2Libelle(rheTypesPieces, p['type'])),
          ColonneMini('Intitulé', (p) => '${p['intitule']}'),
          ColonneMini('Remise le', (p) => rheDate(p['date'])),
          ColonneMini('Fichier', (p) => docScan(p) == null ? 'Non numérisé' : 'Numérisé',
              rendu: (p) => docScan(p) == null ? const BadgeSigh('Non numérisé', ton: TonSigh.attention) : BadgeSigh('Numérisé (${docScan(p)!['nomNormalise']})', ton: TonSigh.succes)),
          ColonneMini('', (p) => '', droite: true, rendu: (p) => Row(mainAxisSize: MainAxisSize.min, children: rhfCommandesPiece(ctx, c, p))),
        ], lignes: pieces);
      });
}

// =====================================================================================================================
// FICHES DE POSTE : profil de droits lu de la matrice, duplication, filtres
// =====================================================================================================================

/// Les profils de droits (rôles de la MATRICE en vigueur, archivés exclus) : aucun nom de rôle écrit ici.
List<OptionChamp> rhfOptionsProfils(ContexteEcran c) {
  final m = c.donnees?.matrice;
  if (m == null) return const [];
  return [
    for (final r in (m.roles.toList()..sort()))
      if (!m.estArchive(r)) OptionChamp(r, m.libelle(r) ?? r)
  ];
}

/// Le résumé du profil de droits d'une fiche de poste : libellé, écrans visibles, écrans en écriture — lu de la matrice EN FORCE.
String rhfResumeProfil(ContexteEcran c, Object? role) {
  final r = '${role ?? ''}';
  if (r.isEmpty) return 'Aucun profil de droits rattaché';
  final m = c.donnees?.matrice;
  if (m == null) return r;
  if (!m.roleConnu(r)) return '$r (profil inconnu de la matrice en vigueur)';
  final d = m.parRoleBrut(r);
  return '${m.libelle(r) ?? r} — ${nombre(d.values.where((x) => x.voir).length)} écran(s) visible(s), ${nombre(d.values.where((x) => x.editer).length)} en écriture';
}

/// La copie d'une fiche de poste : même contenu, intitulé suivi de « (copie) », numéro d'archivage et dates vidés ; elle repart « à rédiger » tant qu'elle n'est pas revue.
Fiche rhfCopieFichePoste(Fiche f) {
  final copie = {...f}..removeWhere((k, _) => k == 'id' || k.startsWith('_') || const ['archivage', 'elaboration', 'miseAJour', 'statut', 'motifArchivage', 'archiveLe'].contains(k));
  return {...copie, 'statut': 'actif', 'intitule': '${f['intitule']} (copie)', 'redigee': false, 'copieDe': f['id']};
}

/// Les filtres ajoutés au registre des fiches de poste : rattachement, état, profil de droits.
List<FiltreTableau> rhfFiltresFichesPoste(ContexteEcran c, List<Fiche> rows) => [
      FiltreTableau(nom: 'rattachement', libelle: 'Rattachement', options: [for (final r in {for (final f in rows) if ('${f['rattachement'] ?? ''}'.isNotEmpty) '${f['rattachement']}'}.toList()..sort()) OptionChamp(r)]),
      FiltreTableau(
          nom: 'redigee', libelle: 'État', options: const [OptionChamp('oui', 'Validée'), OptionChamp('non', 'À rédiger')], correspond: (r, v) => (rhaVrai(r['redigee']) ? 'oui' : 'non') == v),
      FiltreTableau(nom: 'profilRbac', libelle: 'Profil de droits', options: rhfOptionsProfils(c)),
    ];

// =====================================================================================================================
// BADGES : perte déclarée, planche préparée, lot imprimé, badge de prestataire
// =====================================================================================================================

/// « Déclarer perdu » : le badge passe « perdu / volé », reste au registre et sera refusé à la vérification.
void rhfDeclarerPerdu(BuildContext ctx, ContexteEcran c, Fiche b) => rheSaisir(ctx,
    titre: 'Déclarer le badge ${b['numero']} perdu',
    sousTitre: '${b['agent']}',
    note: 'Le badge reste au registre (rien n’est supprimé) ; il sera REFUSÉ à la vérification. Émettre ensuite un remplacement.',
    cle: const Key('rhf:perdu-ok'),
    champs: const [
      ChampDef(nom: 'date', libelle: 'Date de la perte ou de son constat', type: TypeChamp.date, requis: true),
      ChampDef(nom: 'circonstances', libelle: 'Circonstances', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
    ],
    initial: {'date': rheAujourdhui(c), 'circonstances': ''},
    libelle: 'Déclarer perdu',
    icone: LucideIcons.searchX,
    succes: 'Badge déclaré perdu.',
    enregistrer: (v) {
      final r = rh2DeclarerBadgePerdu(b, date: v['date'], circonstances: v['circonstances'], auteur: rheAuteur(c));
      if (r.refus != null) return r.refus;
      c.magasin.collection('badges').mettreAJour(b['id'], r.patch!);
      return null;
    });

/// La planche EN PRÉPARATION (lot `en_preparation` de `lotsBadges`), créée au premier ajout.
Fiche? rhfPlancheEnPreparation(Magasin m) => m.collection(rh2ColLotsBadges).actives.where((l) => l['etat'] == 'en_preparation').firstOrNull;

/// « Ajouter à la planche » : le badge entre dans la planche en préparation (une seule fois).
void rhfAjouterALaPlanche(BuildContext ctx, ContexteEcran c, Fiche b) {
  final col = c.magasin.collection(rh2ColLotsBadges);
  final p = rhfPlancheEnPreparation(c.magasin);
  final ids = [for (final x in (p?['badgeIds'] as List? ?? const [])) '$x'];
  if (ids.contains('${b['id']}')) {
    ToastsSigh.afficher(ctx, 'Le badge ${b['numero']} est déjà sur la planche.', type: TypeToast.info);
    return;
  }
  if (p == null) {
    col.inserer({'statut': 'actif', 'etat': 'en_preparation', 'badgeIds': ['${b['id']}'], '_creePar': rheAuteur(c), '_creeLe': rheInstant(c)}, prefixe: 'LBD');
  } else {
    col.mettreAJour(p['id'], {'badgeIds': [...ids, '${b['id']}']});
  }
  ToastsSigh.afficher(ctx, 'Badge ${b['numero']} ajouté à la planche (${ids.length + 1}).', type: TypeToast.succes);
}

/// ENREGISTRER LE LOT IMPRIMÉ : les badges imprimés ensemble (planche), la date et l'auteur ; la planche préparée, si c'est elle, est close.
RefusRh2? rhfEnregistrerLotImprime(ContexteEcran c, List<Fiche> badges) {
  final r = rh2ControlerLotBadges(badges, actif: (e) => rhcEtatBadge(e).actif);
  if (r != null) return r;
  final col = c.magasin.collection(rh2ColLotsBadges);
  final ids = [for (final b in badges) '${b['id']}'];
  final p = rhfPlancheEnPreparation(c.magasin);
  final lot = {
    'etat': 'imprime', 'badgeIds': ids, 'numeros': [for (final b in badges) '${b['numero']}'], 'nombre': ids.length, 'imprimeLe': rheInstant(c), 'imprimePar': rheAuteur(c),
  };
  if (p != null && {for (final x in (p['badgeIds'] as List? ?? const [])) '$x'}.containsAll(ids)) {
    col.mettreAJour(p['id'], lot);
  } else {
    col.inserer({'statut': 'actif', ...lot, '_creePar': rheAuteur(c), '_creeLe': rheInstant(c)}, prefixe: 'LBD');
  }
  c.magasin.journaliser('Lot de badges imprimé', 'M10', 'Badges', '${ids.length} badge(s)', null, {'numeros': lot['numeros']});
  return null;
}

/// Le registre des LOTS imprimés (et la planche en préparation).
class RhfLotsBadges extends StatelessWidget {
  const RhfLotsBadges({super.key, required this.imprimerPlanche});
  final void Function(BuildContext ctx, List<Fiche> badges) imprimerPlanche;

  @override
  Widget build(BuildContext context) => RhbEcoute(
      collections: const [rh2ColLotsBadges, 'badges'],
      construire: (ctx, c) {
        final p = rhfPlancheEnPreparation(c.magasin);
        final enPrep = [for (final id in (p?['badgeIds'] as List? ?? const [])) c.magasin.collection('badges').parId(id)].whereType<Fiche>().toList();
        final lots = trierPar([for (final l in rhbActives(c, rh2ColLotsBadges)) if (l['etat'] == 'imprime') l], (l) => l['imprimeLe'], descendant: true);
        return CarteSigh(
            key: const Key('rhf:lots-badges'),
            titre: 'Planche préparée et lots imprimés',
            actions: [
              if (c.droit.editer && enPrep.isNotEmpty)
                BoutonSigh(key: const Key('rhf:imprimer-planche-preparee'), libelle: 'Imprimer la planche préparée', icone: LucideIcons.printer, taille: TailleBouton.sm, onPressed: () => imprimerPlanche(ctx, enPrep)),
            ],
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(enPrep.isEmpty ? 'Aucune planche en préparation : « Ajouter à la planche » depuis le registre des badges.' : 'Planche en préparation : ${enPrep.map((b) => b['numero']).join(', ')}.', style: rhbPetit),
              const SizedBox(height: 12),
              if (lots.isEmpty)
                const Text('Aucun lot imprimé enregistré.', style: rhbPetit)
              else
                MiniTableauSigh(colonnes: [
                  ColonneMini('Lot', (l) => '${l['id']}'),
                  ColonneMini('Imprimé le', (l) => rheDate(l['imprimeLe'])),
                  ColonneMini('Par', (l) => '${l['imprimePar'] ?? '—'}'),
                  ColonneMini('Badges', (l) => '${nombre(rhaNum(l['nombre']))} — ${(l['numeros'] as List? ?? const []).join(', ')}'),
                ], lignes: lots.take(20).toList()),
            ]));
      });
}

/// ÉMETTRE LE BADGE D'UN PRESTATAIRE : un badge d'identification (pas de pointage de paie), sur le modèle par défaut, numéroté et signé comme celui d'un agent, validité lue du
/// paramètre daté `rh.validiteBadgeMois`. Un seul badge en cours par prestataire.
RefusRh2? rhfEmettreBadgePrestataire(ContexteEcran c, Fiche prestataire) {
  final col = c.magasin.collection('badges');
  final deja = col.actives.where((b) => b['prestataireId'] == prestataire['id'] && rhcEtatBadge(b['etat']).actif).firstOrNull;
  if (deja != null) return RefusRh2('BADGE_DEJA_EMIS', 'Le prestataire porte déjà le badge ${deja['numero']}.', 'Le retirer d’abord au registre des badges.');
  final modeles = rhbActives(c, 'modelesBadge');
  if (modeles.isEmpty) return const RefusRh2('BADGE_SANS_MODELE', 'Aucun modèle de badge n’est enregistré.', 'En créer un aux « Modèles de badge ».');
  if (rheCleBadges(c.magasin) == null) return rheRefusCleBadgesAbsente;
  final dureeMois = seuilClinique(c.magasin, 'rh.validiteBadgeMois', c.aujourdhui);
  final emis = rheAujourdhui(c);
  final r = col.inserer({
    'statut': 'actif',
    'numero': rhcNumeroBadge(col.toutes, emis, c.aujourdhui),
    'prestataireId': prestataire['id'],
    'titulaire': 'prestataire',
    'matricule': prestataire['reference'],
    'agent': prestataire['nom'],
    'poste': prestataire['specialite'],
    'service': 'Prestataire externe',
    'modeleId': rhcModeleParDefaut(modeles)?['id'],
    'emisLe': emis,
    'expireLe': rhcExpirationDepuis(c.aujourdhui, dureeMois: dureeMois),
    'etat': 'a_editer',
    'emisPar': rheAuteur(c),
    '_creePar': rheAuteur(c),
    '_creeLe': rheInstant(c),
  }, prefixe: 'BDG');
  col.mettreAJour(r.fiche['id'], {'jeton': rh2JetonBadge(rheCleBadges(c.magasin)!, rhcBadgeQR(r.fiche))}, journaliser: false);
  return null;
}
