import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../donnees/magasin.dart';
import '../modules/cfg/cfb_systeme.dart' show cfbSauvegardeChiffreeAvantSuppression;
import '../core/service_installation.dart';
import '../shell/contexte_ecran.dart';
import '../shell/gestes_ecran.dart' show gestePeutEcran;
import 'archivage_lot.dart' show RefusArchivage;
import 'bouton.dart';
import 'modale.dart';
import 'toast.dart';

/// LA SUPPRESSION DÉFINITIVE D'UNE FICHE ARCHIVÉE (Direction, 29/11/2026) : l'option de l'onglet « Archivés » de chaque registre. Réservée à l'administrateur (geste `systeme_administrer`), sur une ou
/// plusieurs fiches ARCHIVÉES (jamais une fiche active), avec un MOTIF obligatoire, une SAUVEGARDE chiffrée écrite et relue AVANT, et seulement sur la mère ou un poste autonome (un fileul rattaché ne
/// supprime pas chez lui : la mère diffuse). La fiche devient une pierre tombale (voir [CollectionMagasin.supprimerDefinitivement]) : ses données sont effacées partout, par la synchronisation habituelle.
/// Une fiche encore UTILISÉE par une autre (une facture pour son patient, un mouvement pour son produit) ne se supprime pas : le refus dit qui s'en sert.

/// La sauvegarde qui précède la suppression : par défaut celle du poste ([cfbSauvegardeChiffreeAvantSuppression]) ; les essais en posent une de remplacement. Rend le chemin du fichier.
Future<String> Function(Magasin)? sauvegardeAvantSuppressionInjectee;

/// Qui utilise la fiche [f] de [collection] ? Nombre de fiches (actives ou archivées, hors journal d'audit et hors fiches déjà supprimées) des AUTRES collections qui portent son identifiant dans un champ.
/// Générique : aucune table de références écrite dans le code, les identifiants sont uniques.
Map<String, int> usagesDeLaFiche(Magasin m, String collection, Fiche f) {
  final id = '${f['id'] ?? ''}';
  final idSync = '${f['idSync'] ?? ''}';
  final cibles = {id, if (idSync.isNotEmpty) idSync}..remove('');
  final usages = <String, int>{};
  if (cibles.isEmpty) return usages;
  bool porte(Object? v) => v is String ? cibles.contains(v) : (v is List ? v.any(porte) : (v is Map ? v.values.any(porte) : false));
  for (final nom in m.nomsCollections) {
    if (nom == 'audit' || nom == collection) continue;
    var n = 0;
    for (final x in m.collection(nom).toutes) {
      if (CollectionMagasin.estSupprimee(x)) continue;
      if (x.entries.any((e) => e.key != 'id' && e.key != 'idSync' && porte(e.value))) n++;
    }
    if (n > 0) usages[nom] = n;
  }
  return usages;
}

/// Le refus GLOBAL, avant toute écriture, ou `null` : aucune fiche, droit de l'administrateur, poste non rattaché. Il vaut pour tout le lot.
String? refusGlobalSuppressionDefinitive(ContexteEcran c, List<Fiche> fiches) {
  if (fiches.isEmpty) return 'Aucune fiche sélectionnée.';
  if (!gestePeutEcran(c, gesteSystemeAdministrer)) return 'La suppression définitive est réservée à l’administrateur.';
  if (ServiceInstallation.de(c.magasin).rattache) {
    return 'Ce poste est rattaché à une mère : la suppression définitive se fait depuis la mère, qui la transmet aux postes.';
  }
  return null;
}

String _nomFiche(Fiche f) => '${f['numero'] ?? f['code'] ?? f['libelle'] ?? f['nom'] ?? f['id']}';

/// Le refus NOMMÉ d'UNE fiche (code, motif, geste), ou `null` : jamais une fiche non archivée, jamais une fiche encore utilisée par une autre. Le même pour l'unitaire et pour le lot.
RefusArchivage? refusFicheSuppressionDefinitive(ContexteEcran c, CollectionMagasin col, Fiche f) {
  if (!CollectionMagasin.estArchivee(f)) {
    return const RefusArchivage(
        code: 'FICHE_NON_ARCHIVEE', motif: 'Seule une fiche archivée peut être supprimée définitivement : archivez-la d’abord.', geste: 'Archiver la fiche, puis la supprimer depuis l’onglet « Archivés ».');
  }
  final usages = usagesDeLaFiche(c.magasin, col.nom, f);
  if (usages.isNotEmpty) {
    final qui = usages.entries.map((e) => '${e.key} (${e.value})').join(', ');
    return RefusArchivage(
        code: 'FICHE_UTILISEE',
        motif: 'La fiche « ${_nomFiche(f)} » est encore utilisée par : $qui. Elle ne peut pas être supprimée définitivement.',
        geste: 'La conserver archivée : une pièce émise qui la cite doit pouvoir la relire.');
  }
  return null;
}

/// Le premier refus (global ou d'une fiche) d'une liste, en texte, ou `null`.
String? refusSuppressionDefinitive(ContexteEcran c, CollectionMagasin col, List<Fiche> fiches) {
  final g = refusGlobalSuppressionDefinitive(c, fiches);
  if (g != null) return g;
  for (final f in fiches) {
    final r = refusFicheSuppressionDefinitive(c, col, f);
    if (r != null) return r.motif;
  }
  return null;
}

/// Le texte d'avertissement de la fenêtre de confirmation.
String avertissementSuppressionDefinitive(int n) =>
    'ATTENTION : cette suppression est DÉFINITIVE et IRRÉVERSIBLE. ${n == 1 ? 'La fiche sera effacée' : 'Les $n fiches seront effacées'} de ce poste et, par la synchronisation, de tous les postes de la clinique : '
    'elle ne pourra plus être restaurée depuis les archives. Une sauvegarde chiffrée du poste est écrite avant la suppression. Le motif, l’auteur et la date sont inscrits au journal.';

/// Le geste complet : refus nommés AVANT tout, confirmation avec motif obligatoire, sauvegarde chiffrée relue, suppression, journal. Rend le nombre de fiches supprimées. Un lot est jugé fiche par fiche :
/// les fiches refusées (non archivée, encore utilisée) ne sont pas touchées et sont DITES (code, motif, geste) ; les autres sont supprimées après UNE confirmation. Les refus globaux (droit, poste rattaché) valent pour tout le lot.
Future<int> supprimerDefinitivement(BuildContext context, CollectionMagasin col, List<Fiche> fiches) async {
  final c = ContexteEcran.of(context);
  final global = refusGlobalSuppressionDefinitive(c, fiches);
  if (global != null) {
    ToastsSigh.afficher(context, global, type: TypeToast.erreur);
    return 0;
  }
  final acceptees = <Fiche>[];
  final refusees = <({String ligne, RefusArchivage refus})>[];
  for (final f in fiches) {
    final r = refusFicheSuppressionDefinitive(c, col, f);
    if (r == null) {
      acceptees.add(f);
    } else {
      refusees.add((ligne: _nomFiche(f), refus: r));
    }
  }
  String detailRefus() => refusees.map((r) => '« ${r.ligne} » : ${r.refus.code} — ${r.refus.geste}').join('\n');
  if (acceptees.isEmpty) {
    if (refusees.length == 1) {
      ToastsSigh.afficher(context, refusees.first.refus.motif, type: TypeToast.erreur, detail: '${refusees.first.refus.code} — ${refusees.first.refus.geste}');
    } else {
      ToastsSigh.afficher(context, '${refusees.length} fiches refusées, rien n’est supprimé.', type: TypeToast.erreur, detail: refusees.map((r) => '« ${r.ligne} » : ${r.refus.motif} (${r.refus.code}) — ${r.refus.geste}').join('\n'));
    }
    return 0;
  }
  final n = acceptees.length;
  final motif = await confirmerAvecMotif(context,
      titre: n == 1 ? 'Supprimer définitivement cette fiche ?' : 'Supprimer définitivement $n fiches ?',
      message: avertissementSuppressionDefinitive(n) + (refusees.isEmpty ? '' : ' ${refusees.length} fiche(s) du lot ne seront pas supprimées (refus nommés après la confirmation).'),
      libelleOk: 'Supprimer définitivement',
      dangereux: true);
  if (motif == null || !context.mounted) return 0;
  if (motif.trim().isEmpty) {
    ToastsSigh.afficher(context, 'Motif obligatoire : dire pourquoi la suppression est définitive.', type: TypeToast.erreur);
    return 0;
  }
  String sauvegarde;
  try {
    sauvegarde = await (sauvegardeAvantSuppressionInjectee ?? cfbSauvegardeChiffreeAvantSuppression)(c.magasin);
  } catch (e) {
    if (context.mounted) ToastsSigh.afficher(context, 'Rien n’est supprimé : la sauvegarde chiffrée préalable a échoué (${e.toString()}).', type: TypeToast.erreur);
    return 0;
  }
  final supprimees = col.supprimerDefinitivement([for (final f in acceptees) f['id']], motif: motif, par: c.magasin.utilisateur, quand: c.aujourdhui);
  c.magasin.journaliser('Suppression définitive (sauvegarde)', '—', col.nom, '$supprimees fiche(s)', null,
      {'sauvegarde': sauvegarde.split(RegExp(r'[\\/]')).last, 'motif': motif.trim(), if (refusees.isNotEmpty) 'refusees': refusees.length});
  if (context.mounted) {
    ToastsSigh.afficher(context, supprimees == 1 ? 'Fiche supprimée définitivement.' : '$supprimees fiches supprimées définitivement.', type: TypeToast.succes);
    if (refusees.isNotEmpty) {
      ToastsSigh.afficher(context, refusees.length == 1 ? '1 fiche n’a pas été supprimée.' : '${refusees.length} fiches n’ont pas été supprimées.', type: TypeToast.attention, detail: detailRefus());
    }
  }
  return supprimees;
}

/// Le droit de la commande : l'administrateur seul (la commande est ABSENTE sans lui, jamais grisée), sur un écran où le profil peut archiver.
bool peutSuppressionDefinitive(ContexteEcran c) => c.droit.annuler && gestePeutEcran(c, gesteSystemeAdministrer);

/// L'icône « Suppression définitive » d'une ligne de l'onglet « Archivés » (à poser après « Restaurer »).
Widget boutonLigneSuppressionDefinitive(BuildContext ctx, CollectionMagasin col, Fiche f) => BoutonIcone(
    key: const Key('archives:suppression-definitive'),
    icone: LucideIcons.trash2,
    libelle: 'Suppression définitive',
    onPressed: () => supprimerDefinitivement(ctx, col, [f]));

/// L'action de groupe « Suppression définitive » de l'onglet « Archivés » (une ou plusieurs fiches cochées), ou `null` sans le droit.
List<Widget> Function(BuildContext, List<Fiche>, VoidCallback)? actionsGroupeSuppressionDefinitive(BuildContext ctx, ContexteEcran c, CollectionMagasin col) {
  if (!peutSuppressionDefinitive(c)) return null;
  return (context, sel, effacer) => [
        BoutonSigh(
            key: const Key('archives:suppression-definitive-groupe'),
            libelle: 'Supprimer définitivement',
            icone: LucideIcons.trash2,
            taille: TailleBouton.sm,
            variante: VarianteBouton.danger,
            onPressed: () async {
              final n = await supprimerDefinitivement(ctx, col, sel);
              if (n > 0) effacer();
            }),
      ];
}
