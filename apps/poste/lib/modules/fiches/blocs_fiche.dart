import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'ecran_fiche.dart' show DefFiche;

// LES BLOCS COMMUNS DES FICHES (Direction, 23/11/2026) : carte titrée, barre d'actions (commande ABSENTE sans le droit), journal d'audit filtré sur l'élément, ouverture d'une autre fiche par identifiant.

String texteFiche(Object? v, [String vide = '—']) => v == null || '$v'.trim().isEmpty ? vide : '$v';
num nombreFiche(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;

/// Un bloc titré de la fiche, au même espacement partout.
Widget carteFiche(String titre, Widget corps, {bool tableau = false, List<Widget> actions = const []}) =>
    Padding(padding: const EdgeInsets.only(bottom: 16), child: CarteSigh(titre: titre, sansRemplissage: tableau, actions: actions, child: corps));

/// Les boutons d'action d'une fiche : chacun n'existe que si le rôle voit l'écran visé (une commande interdite est ABSENTE, pas grisée).
Widget barreActions(ContexteEcran c, List<({String libelle, IconData icone, String? ecran, VoidCallback? action})> gestes) {
  final visibles = [
    for (final g in gestes)
      if (g.ecran == null || (c.ouvre?.call(g.ecran!) ?? true)) g
  ];
  if (visibles.isEmpty) return const SizedBox.shrink();
  return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        for (final g in visibles)
          BoutonSigh(
              libelle: g.libelle,
              icone: g.icone,
              variante: VarianteBouton.secondaire,
              onPressed: g.action ?? (g.ecran == null ? null : () => c.aller(g.ecran!))),
      ]));
}

String dateHeureFiche(Object? v) {
  final s = '${v ?? ''}';
  return s.length >= 16 ? '${s.substring(8, 10)}/${s.substring(5, 7)}/${s.substring(0, 4)} ${s.substring(11, 16)}' : s;
}

/// LE JOURNAL D'AUDIT FILTRÉ SUR L'ÉLÉMENT (RG-12) : les entrées dont la référence est l'une des [refs]. Le bloc n'existe que pour un rôle qui voit le journal (`m14-audit`).
Widget journalFiche(ContexteEcran c, Iterable<Object?> refs) {
  if (!(c.ouvre?.call('m14-audit') ?? true)) return const SizedBox.shrink();
  final cles = {for (final r in refs) if (r != null && '$r'.isNotEmpty) '$r'};
  final entrees = trierPar<Fiche>([for (final a in c.magasin.collection('audit').toutes) if (cles.contains('${a['reference']}')) a], (a) => a['dateHeure'], descendant: true);
  return carteFiche(
      'Journal d’audit (${entrees.length})',
      MiniTableauSigh(
          colonnes: [
            ColonneMini('Date', (a) => dateHeureFiche(a['dateHeure'])),
            ColonneMini('Action', (a) => texteFiche(a['action'])),
            ColonneMini('Par', (a) => texteFiche(a['utilisateur'])),
            ColonneMini('Module', (a) => texteFiche(a['module'])),
          ],
          lignes: entrees.take(30).toList(),
          vide: 'Aucune entrée du journal pour cet élément.'),
      tableau: true);
}

Widget videFiche(String t) => Padding(padding: const EdgeInsets.all(16), child: Text(t, style: const TextStyle(color: JetonsShell.slate500, fontSize: 14)));


/// Ouvre la FICHE d'un autre élément par identifiant (le patient d'une facture, l'agent d'un prescripteur…) : la cible est déposée, l'écran de la fiche la prend. La coque refuse l'écran fermé au rôle.
void ouvrirFiche(ContexteEcran c, TypeFiche type, Object? id, String ecran) {
  if (id == null || '$id'.isEmpty) return;
  CiblesFiches.deposer(CibleFiche(type, '$id', ecran: ecran));
  c.aller(ecran);
}

/// L'ANNULATION MOTIVÉE d'un élément (RG-14 : archivage logique, annulable) : le même geste que le registre, un motif obligatoire, `_motifArchivage` écrit sur la fiche.
Future<void> annulerAvecMotif(BuildContext ctx, CollectionMagasin col, Fiche f, {required String titre, required String libelleOk, required String message}) async {
  final motif = await confirmerAvecMotif(ctx, titre: titre, message: message, libelleOk: libelleOk, dangereux: true);
  if (motif == null || !ctx.mounted) return;
  final annuler = col.archiver(f['id']);
  col.mettreAJour(f['id'], {'_motifArchivage': motif});
  ToastsSigh.afficher(ctx, 'Annulation enregistrée.', type: TypeToast.succes, annuler: annuler, messageAnnulation: 'Annulation retirée.');
}

/// Les commandes de l'état vide d'une fiche sans élément ([FicheSansSelectionSigh]) : la liste dont la fiche est issue et l'import du jeu, chacune ABSENTE sans le droit.
List<Widget> actionsVideFiche(BuildContext context, ContexteEcran c, DefFiche d) => [
      if (c.ouvre?.call(d.retour) ?? true)
        BoutonSigh(key: const Key('fiche-selecteur-vide-liste'), libelle: d.libelleRetour.replaceFirst('Retour', 'Ouvrir'), icone: LucideIcons.list, onPressed: () => c.aller(d.retour)),
      if (d.jeuImport != null) ...actionsImporter(context, d.jeuImport!),
    ];
