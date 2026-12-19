import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';

/// Aides communes des écrans de PHARMACIE & STOCKS ajoutés le 06/12/2026 (fichiers `v2_*`). Les règles sont au domaine (`stock_v2.dart`) : ici on écrit ce qu'elles
/// rendent, on dit leurs refus, on imprime leurs pièces.

/// Un correctif de stock rendu par le domaine : la fiche, ce qui change, ce qu'elle portait.
typedef CorrectifStock = ({Object? id, Map<String, Object?> patch, Map<String, Object?> avant});

/// UN REFUS SE NOMME : son code et son motif dans le message, le geste de correction en détail.
void direRefus(BuildContext ecran, StkRefus e) =>
    ToastsSigh.afficher(ecran, '${e.code} : ${e.motif}', type: TypeToast.erreur, detail: e.geste, duree: const Duration(seconds: 12));

/// Applique des correctifs à une collection ; rend la fonction qui RESTITUE ce que les fiches portaient.
VoidCallback ecrireCorrectifs(CollectionMagasin col, Iterable<CorrectifStock> correctifs) {
  final l = correctifs.toList();
  for (final x in l) {
    col.mettreAJour(x.id, x.patch);
  }
  return () {
    for (final x in l) {
      col.mettreAJour(x.id, x.avant);
    }
  };
}

/// Insère des mouvements de stock ; rend la fonction qui les ARCHIVE (RG-14 : un mouvement ne se supprime pas).
VoidCallback ecrireMouvements(Magasin m, Iterable<Map<String, Object?>> mouvements) {
  final annulations = [for (final mv in mouvements) m.collection('mouvements').inserer(mv, prefixe: 'MVT').annuler];
  return () {
    for (final a in annulations) {
      a();
    }
  };
}

String dateV2(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  return d == null ? '' : dateFR(d.toLocal());
}

String montantV2(Object? v) => v is num ? money(v, avecDevise: false) : 'à valoriser';

/// Les valeurs distinctes et triées d'un champ : les options d'un filtre (un axe sans valeur n'offre rien).
List<OptionChamp> optionsDistinctes(Iterable<Map<String, Object?>> fiches, String champ, {String Function(String)? libelle}) {
  final v = {
    for (final f in fiches)
      if ('${f[champ] ?? ''}'.trim().isNotEmpty) '${f[champ]}'.trim()
  }.toList()
    ..sort();
  return [for (final x in v) OptionChamp(x, libelle?.call(x) ?? x)];
}

/// LES LIGNES d'une dotation ou d'une vente en cours de saisie : un article, une quantité, et (au comptoir) la posologie et la durée. L'éditeur ne contrôle que la
/// forme (un article choisi, une quantité positive) ; RG-03 est contrôlé par le domaine AU MOMENT de la sortie, sur le stock de ce moment-là.
class EditeurLignesStock extends ChangeNotifier {
  EditeurLignesStock(this.ecran, List<Fiche> produits, {this.posologie = false, List<Fiche> initiales = const []})
      : _produits = trierPar(produits, (p) => p['designation']),
        lignes = [for (final l in initiales) {...l}] {
    article = ControleurFormulaire([
      ChampDef(nom: 'article', libelle: 'Article', type: TypeChamp.select, col: ColChamp.plein, recherche: true, indicatif: 'Choisir un article…', options: [
        for (final p in _produits)
          OptionChamp('${p['id']}', '${p['designation']}${'${p['dci'] ?? ''}'.isEmpty ? '' : ' — ${p['dci']}'} (pharmacie : ${nombre(p['stockDetail'] ?? 0)} ${p['unite'] ?? ''})')
      ])
    ]);
    // Un contrôleur par champ : la ligne de saisie tient sur UNE rangée (Article large, Qté étroite, Posologie, Durée, « Ajouter la ligne ») (Direction, 08/12/2026).
    saisie = ControleurFormulaire([
      const ChampDef(nom: 'quantite', libelle: 'Quantité', type: TypeChamp.nombre, indicatif: 'Qté', col: ColChamp.plein),
    ]);
    if (posologie) {
      saisiePosologie = ControleurFormulaire([const ChampDef(nom: 'posologie', libelle: 'Posologie', indicatif: '1 comprimé matin et soir', col: ColChamp.plein)]);
      saisieDuree = ControleurFormulaire([const ChampDef(nom: 'duree', libelle: 'Durée', indicatif: '5 jours', col: ColChamp.plein)]);
    }
  }

  /// Le contexte de l'ÉCRAN (une modale vit hors de la coque : les messages passent par lui).
  final BuildContext ecran;
  final bool posologie;
  final List<Fiche> _produits;
  late final ControleurFormulaire article, saisie;
  ControleurFormulaire? saisiePosologie, saisieDuree;
  List<Fiche> lignes;

  void ajouter() {
    final p = _produits.where((x) => '${x['id']}' == '${article['article'] ?? ''}').firstOrNull;
    if (p == null) {
      ToastsSigh.afficher(ecran, 'Choisir un article.', type: TypeToast.attention);
      return;
    }
    final q = nombreOuZero('${saisie['quantite'] ?? ''}'.replaceAll(',', '.'));
    if (q <= 0) {
      ToastsSigh.afficher(ecran, '« ${p['designation']} » : la quantité doit être strictement positive.', type: TypeToast.attention);
      return;
    }
    lignes = [
      ...lignes,
      {
        'produitId': p['id'],
        'produit': p['designation'],
        if ('${p['dci'] ?? ''}'.isNotEmpty) 'dci': p['dci'],
        'unite': p['unite'],
        'quantite': q == q.truncateToDouble() ? q.toInt() : q,
        if (posologie && '${saisiePosologie?['posologie'] ?? ''}'.trim().isNotEmpty) 'posologie': '${saisiePosologie!['posologie']}'.trim(),
        if (posologie && '${saisieDuree?['duree'] ?? ''}'.trim().isNotEmpty) 'duree': '${saisieDuree!['duree']}'.trim(),
      }
    ];
    article.poser('article', '');
    saisie.poser('quantite', '');
    saisiePosologie?.poser('posologie', '');
    saisieDuree?.poser('duree', '');
    notifyListeners();
  }

  void retirer(int k) {
    lignes = [...lignes]..removeAt(k);
    notifyListeners();
  }

  void liberer() {
    article.dispose();
    saisie.dispose();
    saisiePosologie?.dispose();
    saisieDuree?.dispose();
    dispose();
  }
}

/// Le corps de saisie des lignes : la ligne de saisie, puis les lignes posées et leur total AU PRIX D'ACHAT (RG-02 : aucune marge, aucun prix de vente distinct).
class CorpsEditeurLignes extends StatelessWidget {
  const CorpsEditeurLignes({super.key, required this.editeur, required this.titre, required this.produits});
  final EditeurLignesStock editeur;
  final String titre;
  final List<Fiche> produits;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: editeur,
      builder: (context, _) {
        final lg = editeur.lignes;
        final total = stkTotalVente({'lignes': lg}, produits);
        return CarteSigh(
            titre: titre,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // UNE rangée : Article (le plus large), Qté (étroite), puis Posologie et Durée au comptoir, et « Ajouter la ligne » (Direction, 08/12/2026).
              Row(key: const Key('lignes:saisie'), crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(flex: 5, child: FormulaireSigh(controleur: editeur.article)),
                const SizedBox(width: 8),
                SizedBox(width: 96, child: FormulaireSigh(controleur: editeur.saisie)),
                if (editeur.saisiePosologie != null) ...[
                  const SizedBox(width: 8),
                  Expanded(flex: 3, child: FormulaireSigh(controleur: editeur.saisiePosologie!)),
                ],
                if (editeur.saisieDuree != null) ...[
                  const SizedBox(width: 8),
                  SizedBox(width: 120, child: FormulaireSigh(controleur: editeur.saisieDuree!)),
                ],
                const SizedBox(width: 8),
                BoutonSigh(libelle: 'Ajouter la ligne', icone: LucideIcons.plus, variante: VarianteBouton.secondaire, onPressed: editeur.ajouter),
              ]),
              const SizedBox(height: 12),
              if (lg.isEmpty)
                const Text('Aucune ligne. Choisir un article et une quantité, puis « Ajouter la ligne ».', style: TextStyle(color: JetonsShell.slate400, fontSize: 14))
              else ...[
                for (final (k, l) in lg.indexed)
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Expanded(
                            child: Text(
                                '${l['produit']} — ${nombre(l['quantite'])} ${l['unite'] ?? ''}'
                                '${l['posologie'] == null ? '' : ' · ${l['posologie']}'}${l['duree'] == null ? '' : ' · ${l['duree']}'}',
                                style: const TextStyle(color: JetonsShell.slate700, fontSize: 14, height: 20 / 14))),
                        Text(montantV2(stkValeurVente(produits.where((p) => p['id'] == l['produitId']).firstOrNull, l['quantite'])),
                            style: const TextStyle(color: JetonsShell.slate700, fontSize: 14, fontFeatures: [FontFeature.tabularFigures()])),
                        BoutonIcone(icone: LucideIcons.trash2, libelle: 'Retirer la ligne', onPressed: () => editeur.retirer(k)),
                      ])),
                Align(
                    alignment: Alignment.centerRight,
                    child: Text('${nombre(lg.length)} ligne(s) — total au prix d’achat : ${total == null ? 'à valoriser' : money(total)}',
                        style: const TextStyle(color: JetonsShell.slate700, fontSize: 14, fontWeight: FontWeight.w600))),
              ],
            ]));
      });
}

/// Le ton du badge d'un état.
TonSigh tonEtatV2(String code) => switch (code) {
      'en_attente' || 'brouillon' || 'a_valider' || 'a_delivrer' => TonSigh.attention,
      'servi' || 'impute' || 'envoye_caisse' || 'en_transit' || 'partiel' => TonSigh.info,
      'facture' || 'paye_delivre' || 'receptionne' || 'validee' || 'total' => TonSigh.succes,
      'annule' || 'refusee' => TonSigh.danger,
      _ => TonSigh.neutre,
    };

/// Demande un MOTIF (obligatoire pour le domaine : un motif vide y est refusé en le nommant). Rend `null` si l'agent renonce, sinon le texte saisi.
Future<String?> demanderMotif(BuildContext ecran, {required String titre, required String message, required String libelleOk, bool dangereux = false, String cle = 'v2:motif'}) async {
  final t = TextEditingController();
  final r = await afficherModale<String?>(ecran,
      titre: titre,
      taille: TailleModale.sm,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(message, style: const TextStyle(color: JetonsShell.slate600, fontSize: 14, height: 20 / 14)),
        const SizedBox(height: 12),
        const LibelleChamp('Motif (consigné au journal)'),
        TextField(key: Key(cle), controller: t, minLines: 2, maxLines: 4, style: styleSaisie, decoration: decorationChamp(indicatif: 'Préciser le motif…')),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Renoncer', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(libelle: libelleOk, variante: dangereux ? VarianteBouton.danger : VarianteBouton.primaire, onPressed: () => Navigator.of(ecran, rootNavigator: true).pop(t.text)),
          ]);
  // La modale se referme en s'animant : son champ se construit encore quelques images. Le contrôleur se libère après l'animation, jamais pendant.
  Future<void>.delayed(const Duration(seconds: 1), t.dispose);
  return r;
}

/// L'ÉCRITURE COMPTABLE D'UN IMPACT DU STOCK (écart d'inventaire, perte validée ; Direction, 06/12/2026) : la pièce équilibrée que rend le domaine (`stkEcrituresImpact`,
/// comptes LUS à l'automatisation et vérifiés au plan), posée au journal en brouillon. Rend les écritures posées et la fonction qui les ARCHIVE (annulation du geste), ou
/// `null` si le domaine (ou la garde de l'exercice) refuse : le refus est DIT, le geste de stock reste écrit et le Comptable passera l'écriture.
({List<Fiche> ecritures, VoidCallback annuler})? ecrireImpactComptable(BuildContext ecran, ContexteEcran c, StkImpactComptable impact, {Object? pieceId}) {
  final m = c.magasin;
  final ecr = m.collection('ecritures');
  final List<Fiche> lignes;
  try {
    lignes = stkEcrituresImpact(
        impact: impact, comptes: m.collection('comptes').actives, ecritures: ecr.toutes, exercices: m.collection('exercices').toutes, pieceId: pieceId, saisiPar: acteur(c).nom);
  } on StkRefus catch (e) {
    direRefus(ecran, e);
    return null;
  }
  final posees = <Fiche>[];
  final annulations = <VoidCallback>[];
  try {
    for (final l in lignes) {
      final x = ecr.inserer(l, prefixe: 'ECR');
      posees.add(x.fiche);
      annulations.add(x.annuler);
    }
  } on EcritureRefusee catch (e) {
    for (final a in annulations.reversed) {
      a();
    }
    ToastsSigh.afficher(ecran, 'ECRITURE_REFUSEE : ${e.motif}', type: TypeToast.erreur, detail: 'Le stock est écrit ; l’écriture « ${impact.libelle} » reste à passer par le Comptable.', duree: const Duration(seconds: 12));
    return null;
  }
  return (
    ecritures: posees,
    annuler: () {
      for (final a in annulations.reversed) {
        a();
      }
    }
  );
}
