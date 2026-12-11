import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m6/flux_commun.dart' show modaleSaisie;
import 'rap_commun.dart';

/// BIBLIOTHÈQUE DES ÉTATS — VAGUE 3 (Direction, 06/12/2026, écran 15) : favoris PAR UTILISATEUR (collection `favorisEtats`, une fiche par couple
/// utilisateur × état, retirer un favori l'archive : RG-14), périodicité recommandée et format RÉGLÉS par qui écrit sur l'écran (collection `reglagesEtats`) :
/// aucune périodicité n'est inventée, un état non réglé se dit « À régler ». Exécuter ouvre l'écran producteur, où l'état se prévisualise, s'imprime en PDF et
/// s'exporte en Excel ; la liste des favoris s'exporte elle-même (PDF, Excel) par le tableau commun.
const String rapColFavoris = 'favorisEtats';
const String rapColReglages = 'reglagesEtats';

/// Les formats proposés au réglage d'un état.
const List<String> rapFormatsEtat = ['PDF', 'Excel', 'PDF et Excel'];

CollectionMagasin colFavorisEtats(Magasin m) => m.collection(rapColFavoris);
CollectionMagasin colReglagesEtats(Magasin m) => m.collection(rapColReglages);

/// Ajoute ou retire (archive) un favori de l'utilisateur courant.
void rapBasculerFavori(BuildContext ctx, String etat) {
  final c = ContexteEcran.of(ctx);
  final col = colFavorisEtats(c.magasin);
  final moi = acteurNom(c);
  final f = rapFicheFavori(col.actives, moi, etat);
  if (f == null) {
    final r = col.inserer({'utilisateur': moi, 'etat': etat, 'ajouteLe': c.aujourdhui.toIso8601String()}, prefixe: 'FAV');
    ToastsSigh.afficher(ctx, '« $etat » ajouté à vos favoris.', type: TypeToast.succes, annuler: r.annuler);
  } else {
    final annuler = col.archiver(f['id']);
    ToastsSigh.afficher(ctx, '« $etat » retiré de vos favoris.', type: TypeToast.info, annuler: annuler);
  }
}

/// Règle la périodicité recommandée et le format d'un état (réservé à qui écrit sur l'écran ; la commande est absente sinon).
Future<void> rapReglerEtat(BuildContext ctx, String etat) async {
  final c = ContexteEcran.of(ctx);
  final col = colReglagesEtats(c.magasin);
  final existant = col.actives.where((r) => r['etat'] == etat).firstOrNull;
  final actuel = rapReglageEtat(col.actives, etat);
  await modaleSaisie(ctx,
      titre: 'Régler l’état — $etat',
      sousTitre: 'La périodicité recommandée est une décision de la Direction : rien n’est proposé par défaut.',
      libelleOk: 'Enregistrer',
      icone: LucideIcons.save,
      taille: TailleModale.sm,
      initial: {'periodicite': actuel.regle ? actuel.periodicite : '', 'format': actuel.format},
      champs: [
        ChampDef(nom: 'periodicite', libelle: 'Périodicité recommandée', type: TypeChamp.select, requis: true, options: [for (final p in rapPeriodesRapport) OptionChamp(p)]),
        ChampDef(nom: 'format', libelle: 'Format', type: TypeChamp.select, requis: true, options: [for (final f in rapFormatsEtat) OptionChamp(f)]),
      ],
      surValider: (v) {
        final patch = {'etat': etat, 'periodicite': '${v['periodicite']}', 'format': '${v['format']}', 'reglePar': acteurNom(c), 'regleLe': c.aujourdhui.toIso8601String()};
        final annuler = existant == null ? col.inserer(patch, prefixe: 'RGE').annuler : col.mettreAJour(existant['id'], patch);
        ToastsSigh.afficher(ctx, 'Réglage de « $etat » enregistré.', type: TypeToast.succes, annuler: annuler);
        return true;
      });
}

/// La ligne « périodicité — format » d'un état.
String rapLigneReglage(Magasin m, String etat) {
  final r = rapReglageEtat(colReglagesEtats(m).actives, etat);
  return 'Périodicité : ${r.periodicite} — Format : ${r.format}';
}

/// La carte « Mes états favoris » : un tableau (exportable) des favoris de l'utilisateur courant, avec « Exécuter » et le réglage.
class CarteFavorisEtats extends StatelessWidget {
  const CarteFavorisEtats({super.key});

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final fav = colFavorisEtats(c.magasin), reg = colReglagesEtats(c.magasin);
    return ListenableBuilder(
        listenable: Listenable.merge([fav, reg]),
        builder: (context, _) {
          final mes = rapFavorisDe(fav.actives, acteurNom(c));
          final lignes = [
            for (final e in rapCatalogue())
              if (mes.contains(e.etat))
                () {
                  final r = rapReglageEtat(reg.actives, e.etat);
                  return <String, Object?>{'id': e.etat, 'etat': e.etat, 'domaine': e.domaine, 'periodicite': r.periodicite, 'format': r.format, 'ecran': e.ecran};
                }()
          ];
          if (lignes.isEmpty) {
            return const CarteSigh(
                titre: 'Mes états favoris',
                child: Text('Aucun favori : l’étoile d’un état du catalogue l’ajoute ici.', style: TextStyle(color: JetonsShell.slate500, fontSize: 12, height: 16 / 12)));
          }
          return TableauSigh(
            titre: 'Mes états favoris',
            lignes: lignes,
            taillePage: 10,
            nomExport: 'etats-favoris',
            colonnes: const [
              ColonneTableau(cle: 'etat', libelle: 'État'),
              ColonneTableau(cle: 'domaine', libelle: 'Domaine'),
              ColonneTableau(cle: 'periodicite', libelle: 'Périodicité recommandée'),
              ColonneTableau(cle: 'format', libelle: 'Format'),
            ],
            actionsLigne: (ctx, l) => [
              if (l['ecran'] != null)
                BoutonSigh(
                    libelle: 'Exécuter',
                    icone: LucideIcons.play,
                    taille: TailleBouton.sm,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => rapOuvrir(context, '${l['ecran']}', libelle: '${l['etat']}')),
              if (c.droit.editer) BoutonIcone(icone: LucideIcons.slidersHorizontal, libelle: 'Régler la périodicité', onPressed: () => rapReglerEtat(context, '${l['etat']}')),
              BoutonIcone(icone: LucideIcons.starOff, libelle: 'Retirer des favoris', onPressed: () => rapBasculerFavori(context, '${l['etat']}')),
            ],
          );
        });
  }
}
