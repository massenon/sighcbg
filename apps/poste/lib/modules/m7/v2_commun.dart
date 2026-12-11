import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../documents/panneau_scan.dart';
import '../../documents/service_fichiers.dart';
import '../../donnees/magasin.dart';
import '../../donnees/parametres_aib.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/filtres_tableau_bord.dart' show tbFiltrePeriode;
import 'besoins_commun.dart';

/// ACHATS & FOURNISSEURS, DEUXIÈME VAGUE (Direction, 06/12/2026) : ce que les écrans de M7 partagent. Les règles sont dans `packages/domaine`
/// (`achats/achats_v2.dart`) ; ici, la couche d'écriture au magasin et les gestes communs.

/// Un refus NOMMÉ s'affiche : le motif, puis le geste qui corrige.
void refuserAch(BuildContext ctx, AchRefus e) =>
    ToastsSigh.afficher(ctx, e.motif, type: TypeToast.erreur, detail: 'Geste : ${e.geste} (${e.code}).', duree: const Duration(seconds: 9));

TonSigh tonStatutBL(String s) => switch (s) { 'receptionne' => TonSigh.succes, 'litige' => TonSigh.danger, _ => TonSigh.attention };
TonSigh tonStatutEcart(Object? s) => switch ('$s') { 'cloture' => TonSigh.neutre, 'avoir_recu' => TonSigh.succes, 'relivraison' => TonSigh.info, _ => TonSigh.danger };
TonSigh tonStatutBesoinV2(String s) => switch (s) { 'approuve' => TonSigh.succes, 'rejete' => TonSigh.danger, 'converti' => TonSigh.navy, 'en_attente' => TonSigh.attention, _ => TonSigh.neutre };

/// Le filtre « Période » d'un registre des achats (les périodes prédéfinies des tableaux de bord), joué sur la date de la pièce.
FiltreTableau filtrePeriodeAchats(ContexteEcran c, [String champ = 'date']) => tbFiltrePeriode(champ, () => c.aujourdhui);

/// Un filtre dont la valeur se CALCULE sur la fiche (statut déduit, origine, dépôt…).
FiltreTableau filtreCalcule(String nom, String libelle, List<(String, String)> paires, String Function(Fiche) valeur) =>
    FiltreTableau(nom: nom, libelle: libelle, options: [for (final p in paires) OptionChamp(p.$1, p.$2)], correspond: (r, v) => valeur(r) == v);

/// Un filtre sur les valeurs DISTINCTES d'un champ (demandeur, auteur) : rien n'est offert quand le registre n'en porte aucune.
FiltreTableau filtreDistinct(String nom, String libelle, Iterable<Fiche> fiches, {String? champ}) {
  final valeurs = {
    for (final f in fiches)
      if ('${f[champ ?? nom] ?? ''}'.trim().isNotEmpty) '${f[champ ?? nom]}'
  }.toList()
    ..sort();
  return FiltreTableau(nom: nom, libelle: libelle, options: [for (final v in valeurs) OptionChamp(v)], correspond: (r, v) => '${r[champ ?? nom] ?? ''}' == v);
}

/// Une date SAISIE dans une cellule : `AAAA-MM-JJ` ou `JJ/MM/AAAA` ; vide quand elle est illisible (le moteur refuse alors en le nommant).
String dateSaisie(String t) {
  final s = t.trim();
  final fr = RegExp(r'^(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{4})$').firstMatch(s);
  if (fr != null) return '${fr.group(3)}-${fr.group(2)!.padLeft(2, '0')}-${fr.group(1)!.padLeft(2, '0')}';
  return DateTime.tryParse(s) == null ? '' : s.substring(0, 10);
}

/// Le compte FOURNISSEUR des pièces d'achat : celui des Paramètres de l'AIB (rubrique « comptes », version en vigueur à la date de la pièce), le même que lisent
/// la retenue et l'AIB subi — une facture, sa retenue et son règlement mouvementent le MÊME compte.
String compteFournisseurAchats(ContexteEcran c, Object? date) => comptesAib(c.magasin, DateTime.tryParse('${date ?? ''}') ?? c.aujourdhui).fournisseur;

/// Écrit les lignes d'une pièce au journal (`ecritures`) ; rend leurs identifiants et de quoi les retirer. Une ligne refusée par le magasin retire les précédentes
/// et le refus est DIT : la pièce n'est jamais écrite à moitié (RG-10).
({List<Object?> ids, VoidCallback annuler})? poserEcritures(BuildContext ctx, ContexteEcran c, List<Fiche> lignes) {
  final ecr = c.magasin.collection('ecritures');
  final ids = <Object?>[];
  final annulations = <VoidCallback>[];
  void defaire() {
    for (final a in annulations.reversed) {
      a();
    }
  }

  try {
    for (final l in lignes) {
      final x = ecr.inserer(l, prefixe: 'ECR');
      ids.add(x.fiche['id']);
      annulations.add(x.annuler);
    }
  } on EcritureRefusee catch (e) {
    defaire();
    ToastsSigh.afficher(ctx, 'Écriture refusée.', type: TypeToast.erreur, detail: e.motif);
    return null;
  }
  return (ids: ids, annuler: defaire);
}

/// Les lignes du journal qu'une pièce d'achat a produites (facture, retenue, règlement, avoir), lues par l'identifiant de la pièce.
List<Fiche> ecrituresDeLaPiece(ContexteEcran c, Fiche f) => [
      for (final e in c.magasin.collection('ecritures').actives)
        if (e['pieceId'] == f['id'] || ((f['ecritureIds'] as List?) ?? const []).contains(e['id'])) e
    ];

/// LE SCAN D'UNE PIÈCE D'ACHAT (bon de livraison signé, facture du fournisseur) : la pièce est rangée parmi les documents comptables numérisés (M12, une seule
/// bibliothèque), rattachée à sa pièce d'achat ; le panneau du scan est celui du kit (déposer, remplacer, télécharger, retirer — commandes absentes sans le droit).
class ScanPieceAchat extends StatefulWidget {
  const ScanPieceAchat({super.key, required this.collection, required this.piece, required this.type, required this.numero});

  /// La collection de la pièce (`livraisons`, `facturesFournisseurs`) : elle garde l'identifiant de son document numérisé (`documentId`).
  final String collection;
  final Fiche piece;

  /// Le type du document (« Bon de livraison », « Facture fournisseur »).
  final String type;
  final String numero;

  @override
  State<ScanPieceAchat> createState() => _EtatScanPieceAchat();
}

class _EtatScanPieceAchat extends State<ScanPieceAchat> {
  Object? _documentId;

  @override
  void initState() {
    super.initState();
    _documentId = widget.piece['documentId'];
  }

  void _ouvrir(ContexteEcran c) {
    final docs = c.magasin.collection(famillesDocuments[docFamilleComptable]!.collection);
    final p = widget.piece;
    final r = docs.inserer({
      'type': widget.type,
      'date': p['date'],
      'numeroPiece': widget.numero,
      'natureTiers': 'fournisseur',
      'tiers': p['fournisseurNom'],
      'origine': 'M7',
      'pieceAchat': p['reference'],
      'statut': 'actif',
    }, prefixe: 'DCN');
    c.magasin.collection(widget.collection).mettreAJour(p['id'], {'documentId': r.fiche['id']});
    setState(() => _documentId = r.fiche['id']);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    if (_documentId == null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        VideSigh('Aucun scan rattaché à cette pièce.', icone: LucideIcons.scanLine),
        if (c.droit.editer) ...[
          const SizedBox(height: 8),
          Align(
              alignment: Alignment.centerLeft,
              child: BoutonSigh(
                  key: const Key('scan:rattacher'),
                  libelle: 'Rattacher un scan',
                  icone: LucideIcons.paperclip,
                  variante: VarianteBouton.secondaire,
                  taille: TailleBouton.sm,
                  onPressed: () => _ouvrir(c))),
        ],
      ]);
    }
    return PanneauScan(famille: docFamilleComptable, ficheId: _documentId, peutDeposer: c.droit.editer, peutRetirer: c.droit.annuler);
  }
}

/// Le cartouche d'une ligne de totaux (libellé à gauche, montant à droite).
Widget ligneTotal(String libelle, Object? montant, {bool fort = false, Color? couleur}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(children: [
      Expanded(child: Text(libelle, style: TextStyle(fontSize: 14, fontWeight: fort ? FontWeight.w600 : FontWeight.w400))),
      Text(money(montant), style: TextStyle(fontSize: 14, fontWeight: fort ? FontWeight.w700 : FontWeight.w500, color: couleur)),
    ]));

/// Les dépôts de destination, en options de formulaire.
List<OptionChamp> optionsDepots() => [for (final d in achDepots) OptionChamp(d.$1, d.$2)];

/// La commande d'un bon de livraison ou d'une facture, par sa référence.
Fiche? commandeDeRef(Magasin m, Object? ref) => m.collection('commandes').actives.where((x) => '${x['reference']}' == '${ref ?? ''}').firstOrNull;

/// Remet le statut d'une commande d'après ce qui lui reste à livrer (après le traitement d'un écart) ; rend de quoi l'annuler.
VoidCallback? rafraichirStatutCommande(Magasin m, Object? commandeRef) {
  final cmd = commandeDeRef(m, commandeRef);
  if (cmd == null || !const ['partielle', 'livree'].contains(cmd['statutCommande'])) return null;
  final st = achStatutCommandeApresLivraison(cmd, m.collection('livraisons').actives);
  return st == cmd['statutCommande'] ? null : m.collection('commandes').mettreAJour(cmd['id'], {'statutCommande': st});
}

/// Pour la lisibilité des tiroirs : un intertitre de section.
Widget intertitre(String t) => Padding(padding: const EdgeInsets.only(top: 16, bottom: 8), child: Text(t, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)));

/// Une quantité telle qu'on la lit (« 7 », jamais « 7.0 »).
String qte(Object? v) => nombre(n(v));
