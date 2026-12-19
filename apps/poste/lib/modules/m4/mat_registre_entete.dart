import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show colRangsNonUtilises, gesteSystemeAdministrer;

import '../../donnees/registres_poste.dart';
import '../../kit/kit.dart';
import '../../mere/client_mere.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../mere/mrc_commun.dart' show Mrc;
import 'mat_commun.dart' show matMuet;

/// L'EN-TÊTE COMMUN DES REGISTRES NUMÉROTÉS (décision du 10/12/2026) : les rangs non utilisés des plages de secours (trous justifiés, `rangsNonUtilises`) et les pièces à
/// rééditer, dits en tête du registre (naissances, accouchements, décès, SONU, avortements) ; et, sur la MÈRE seulement, la commande « Clore les plages de l'année », qui appelle
/// la clôture existante du service de la mère (`POST /admin/registres/clore`) pour l'année en cours. Commande ABSENTE hors de la mère ou sans droit d'écriture ni geste réservé.

/// Le client du service local de la mère : posé par `ecransPortes` quand ce poste est la mère, `null` ailleurs (la commande est alors absente). Un test peut le remplacer.
ClientMere? Function() clientMereRegistres = () => Mrc.client;

/// Qui peut clore : la mère seulement, et un rôle qui a le droit d'écriture de l'écran ou le geste réservé d'administration du système.
bool peutClorePlagesRegistres(ContexteEcran c) => clientMereRegistres() != null && (c.droit.editer || gestePeutEcran(c, gesteSystemeAdministrer));

/// L'en-tête d'un registre : la note des trous justifiés (vide : rien) puis [suite] (le texte propre au registre), et la commande de clôture sur la mère.
Widget enteteRegistre(BuildContext ctx, ContexteEcran c, String collection, {Widget? suite}) {
  final note = RegistresPoste.note(c.magasin, collection);
  final clore = peutClorePlagesRegistres(c);
  if (note.isEmpty && suite == null && !clore) return const SizedBox.shrink();
  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 6), child: matMuet(note)),
    if (suite != null) suite,
    if (clore)
      Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Align(
              alignment: Alignment.centerLeft,
              child: BoutonSigh(
                  key: Key('registre:clore:$collection'),
                  libelle: 'Clore les plages de l’année',
                  icone: LucideIcons.lock,
                  variante: VarianteBouton.secondaire,
                  taille: TailleBouton.sm,
                  onPressed: () => clorePlagesRegistres(ctx, c)))),
  ]);
}

/// L'en-tête d'un registre sans texte propre, ou `null` quand il n'a rien à dire ni à offrir (l'écran garde alors sa mise en page).
Widget Function(BuildContext)? introRegistre(ContexteEcran c, String collection) =>
    RegistresPoste.note(c.magasin, collection).isEmpty && !peutClorePlagesRegistres(c) ? null : (ctx) => enteteRegistre(ctx, c, collection);

/// « Clore les plages de l'année » : confirmation, appel de la clôture de la mère pour l'année en cours, compte rendu ; tracé au journal (RG-12). Un refus de la mère se nomme.
Future<void> clorePlagesRegistres(BuildContext ctx, ContexteEcran c) async {
  final client = clientMereRegistres();
  if (client == null || !peutClorePlagesRegistres(c)) return;
  final annee = c.aujourdhui.year;
  final ok = await confirmerSigh(ctx,
      titre: 'Clore les plages de $annee ?',
      message:
          'Chaque rang des plages de secours de $annee qu’aucune pièce ne porte est inscrit au registre comme rang non utilisé, avec son motif (trou justifié). Aucune pièce n’est modifiée ; un rang déjà inscrit ne l’est pas deux fois.',
      libelleOk: 'Clore');
  if (!ok || !ctx.mounted) return;
  try {
    final r = await client.brut('POST', '/admin/registres/clore', {'annee': annee});
    final n = r['inscrits'] is num ? (r['inscrits'] as num).toInt() : 0;
    c.magasin.journaliser('Clôture des plages de l’année des registres', 'M4', colRangsNonUtilises, '$annee', null, {'annee': annee, 'inscrits': n});
    if (!ctx.mounted) return;
    ToastsSigh.afficher(ctx, n == 0 ? 'Plages de $annee closes : aucun rang à inscrire.' : 'Plages de $annee closes : $n rang(s) non utilisé(s) inscrit(s).', type: TypeToast.succes);
  } on ErreurMere catch (e) {
    if (ctx.mounted) ToastsSigh.afficher(ctx, 'Clôture refusée.', type: TypeToast.erreur, detail: '${e.code} — ${e.motif}${e.geste.isEmpty ? '' : ' (${e.geste})'}');
  } on MereSansReponse catch (e) {
    if (ctx.mounted) ToastsSigh.afficher(ctx, 'Clôture impossible.', type: TypeToast.erreur, detail: '${e.code} — ${e.motif} (${e.geste})');
  }
}
