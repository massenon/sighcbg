import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../documents/panneau_scan.dart' show PanneauScan;
import '../../documents/service_fichiers.dart' show docFamilleComptable;
import '../../donnees/gestes_magasin.dart' show gestesDuMagasin;
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'v2_commun.dart';

/// PERTES, CASSES & REBUTS — motif, procès-verbal de destruction, validation (Direction, 06/12/2026). Une perte reste UN mouvement de stock (jamais un registre à
/// part) : elle porte en plus son motif (`motifPerte`), la référence de son procès-verbal (`pvDestruction`) et son état de validation (`statutPerte`). Celui qui
/// déclare ne valide pas. VALIDÉE, la perte passe son ÉCRITURE ÉQUILIBRÉE (Direction, 06/12/2026 ; `stkImpactPerte` puis `stkEcrituresImpact`, comptes lus à
/// l'automatisation « Perte ou casse de stock » du plan). REFUSÉE, le stock décompté REVIENT par un mouvement inverse tracé (journal inaltérable). La PIÈCE SIGNÉE du
/// procès-verbal se joint par la numérisation existante (registre des documents numérisés, famille comptable).

/// Les deux champs ajoutés au formulaire de déclaration. Le motif vide suit la nature choisie (une déclaration d'avant reste possible telle quelle).
const champsPerteV2 = [
  ChampDef(nom: 'motifPerte', libelle: 'Motif', type: TypeChamp.select, options: [
    OptionChamp('', 'Selon la nature'),
    OptionChamp('peremption', 'Péremption'),
    OptionChamp('casse', 'Casse'),
    OptionChamp('chaine_froid', 'Rupture de la chaîne du froid'),
    OptionChamp('autre', 'Autre'),
  ]),
  ChampDef(nom: 'pvDestruction', libelle: 'Procès-verbal de destruction', aide: 'Sa référence. Obligatoire pour une péremption ou une rupture de la chaîne du froid dont le motif est choisi ; la pièce signée se joint au dossier.'),
];

/// Le refus NOMMÉ d'une déclaration dont le motif est choisi ; `null` : rien à redire (ou motif laissé à la nature).
StkRefus? refuserPerteV2(Map<String, Object?> v) => '${v['motifPerte'] ?? ''}'.isEmpty ? null : stkRefuserPerte(v);

/// Ce que la déclaration ajoute au mouvement de perte.
Map<String, Object?> complementPerte(ContexteEcran c, Map<String, Object?> v) => {
      if ('${v['motifPerte'] ?? ''}'.isNotEmpty) 'motifPerte': v['motifPerte'],
      if ('${v['pvDestruction'] ?? ''}'.trim().isNotEmpty) 'pvDestruction': '${v['pvDestruction']}'.trim(),
      'statutPerte': 'a_valider',
      'declareParId': acteur(c).utilisateurId,
    };

final colonnesPerteV2 = [
  ColonneTableau(cle: 'motifPerte', libelle: 'Motif', valeur: (r) => stkMotifDePerte(r), texte: (r) => stkLibelleMotifPerte(stkMotifDePerte(r))),
  ColonneTableau(cle: 'pvDestruction', libelle: 'PV de destruction', texte: (r) => '${r['pvDestruction'] ?? ''}'),
  ColonneTableau(
      cle: 'statutPerte',
      libelle: 'Validation',
      valeur: (r) => stkStatutPerte(r),
      texte: (r) => _libelleStatut(r),
      rendu: (_, r) => BadgeSigh(_libelleStatut(r), ton: tonEtatV2(stkStatutPerte(r)))),
];

String _libelleStatut(Fiche r) => stkStatutsPerte.firstWhere((x) => x.$1 == stkStatutPerte(r)).$2;

final filtresPerteV2 = [
  FiltreTableau(nom: 'motifPerte', libelle: 'Motif', options: [for (final x in stkCodesPerte) OptionChamp(x.$1, x.$2)], correspond: (r, v) => stkMotifDePerte(r) == v),
  FiltreTableau(nom: 'statutPerte', libelle: 'Validation', options: [for (final x in stkStatutsPerte) OptionChamp(x.$1, x.$2)], correspond: (r, v) => stkStatutPerte(r) == v),
];

/// Les commandes de ligne : valider, refuser (ABSENTES sans le droit ou hors « à valider »), imprimer le procès-verbal de destruction.
List<Widget> actionsPerteV2(BuildContext ecran, ContexteEcran c, Fiche r) => [
      // F9 (VD-29, 09/12/2026) : une perte « À valider par la Direction » ne se valide (ou ne se refuse) que par un rôle qui détient le geste de validation de la Direction.
      if ((stkStatutPerte(r) == 'a_valider' && c.droit.editer) || (stkStatutPerte(r) == 'a_valider_direction' && perteParDirection(c))) ...[
        // J2 (Direction, 09/12/2026) : au-delà du seuil, la Direction ne fait PAS la première validation (refus nommé PERTE_PREMIERE_VALIDATION_DIRECTION) : la commande est absente.
        if (!(stkStatutPerte(r) == 'a_valider' &&
            perteParDirection(c) &&
            stkPerteExigeDirection(stkValeurPerte(r, c.magasin.collection('produits').toutes), seuilSecondeValidationPerte(c))))
          BoutonSigh(libelle: 'Valider la perte', icone: LucideIcons.check, taille: TailleBouton.sm, onPressed: () => _valider(ecran, c, r, refuser: false)),
        BoutonIcone(icone: LucideIcons.x, libelle: 'Refuser la perte', onPressed: () => _valider(ecran, c, r, refuser: true)),
      ]
      // K1 (Direction, 09/12/2026) : la Direction peut REFUSER une perte à toute étape (motif obligatoire), même sans le droit d'écrire l'écran.
      else if (stkStatutPerte(r) == 'a_valider' && perteParDirection(c))
        BoutonIcone(icone: LucideIcons.x, libelle: 'Refuser la perte', onPressed: () => _valider(ecran, c, r, refuser: true)),
      BoutonIcone(icone: LucideIcons.fileText, libelle: 'Procès-verbal de destruction', onPressed: () => afficherApercu(ecran, piecePvDestruction(c, r))),
      if ('${r['pvDocumentId'] ?? ''}'.isNotEmpty || c.droit.editer)
        BoutonIcone(icone: LucideIcons.scanLine, libelle: 'Pièce signée du procès-verbal', onPressed: () => _pieceSignee(ecran, c, r)),
    ];

/// LA PIÈCE SIGNÉE du procès-verbal : la fiche du document numérisé (créée au premier geste, rattachée à la perte par une annotation), puis le panneau de scan existant.
void _pieceSignee(BuildContext ecran, ContexteEcran c, Fiche r) {
  final m = c.magasin;
  final docs = m.collection('documentsComptables');
  var id = m.collection('mouvements').parId(r['id'])?['pvDocumentId'] ?? r['pvDocumentId'];
  if (id == null || docs.parId(id) == null) {
    if (!c.droit.editer) return;
    final d = docs.inserer({
      'type': 'Procès-verbal de destruction',
      'date': iso(c.aujourdhui),
      'numeroPiece': '${r['pvDestruction'] ?? r['reference'] ?? ''}',
      'natureTiers': 'interne',
      'tiers': 'Pharmacie & stocks',
      'observations': 'Perte ${r['reference'] ?? ''} — ${r['produit'] ?? ''}',
      'statut': 'actif',
    }, prefixe: 'DCN').fiche;
    id = d['id'];
    m.collection('mouvements').mettreAJour(r['id'], {'pvDocumentId': id});
  }
  afficherTiroir<void>(ecran,
      titre: 'Pièce signée du procès-verbal',
      sousTitre: '${r['pvDestruction'] ?? r['reference'] ?? ''}',
      largeurMax: 672,
      corps: PanneauScan(famille: docFamilleComptable, ficheId: id, peutDeposer: c.droit.editer, peutRetirer: c.droit.annuler));
}

/// Le valideur détient-il le geste de validation de la Direction (matrice des gestes réservés) ?
bool perteParDirection(ContexteEcran c) => gestesDuMagasin(c.magasin).peut(c.role, gesteValiderRefDirection);

/// Le seuil de seconde validation EN VIGUEUR (paramètre daté `stock.pertes.seuilSecondeValidation`, 50 000 FCFA semés).
num seuilSecondeValidationPerte(ContexteEcran c) =>
    seuilEntierA(c.magasin.collection(parCollectionParametres).actives, stkCleSeuilSecondeValidationPerte, parametreDateIso(c.aujourdhui));

Future<void> _valider(BuildContext ecran, ContexteEcran c, Fiche r, {required bool refuser}) async {
  String? motif;
  if (refuser) {
    motif = await demanderMotif(ecran, titre: 'Refuser la perte ${r['reference']} ?', message: 'La perte est marquée « refusée » : elle n’a pas d’impact comptable, et le stock décompté revient par un mouvement inverse tracé.', libelleOk: 'Refuser la perte', dangereux: true);
    if (motif == null || !ecran.mounted) return;
  }
  final col = c.magasin.collection('mouvements');
  try {
    final courante = col.parId(r['id']) ?? r;
    final patch = stkValiderPerte(courante,
        par: acteur(c).nom,
        parId: acteur(c).utilisateurId,
        le: c.aujourdhui.toIso8601String(),
        refuser: refuser,
        motifRefus: motif,
        valeur: stkValeurPerte(courante, c.magasin.collection('produits').toutes),
        seuilDirection: seuilSecondeValidationPerte(c),
        parDirection: perteParDirection(c));
    if (patch['statutPerte'] == 'a_valider_direction') {
      // Première validation au-delà du seuil : la perte attend la Direction, sans impact comptable ni stock rendu.
      final annulerPatch = col.mettreAJour(r['id'], patch);
      // Relecture des manuels (09/12/2026) : la Direction est PRÉVENUE par une notification anonyme (le nombre seul) ; « Voir » ouvre les pertes « À valider par la Direction ».
      final annulerNotif = c.magasin.collection('notifications').inserer(stkNotificationPerteDirection({...courante, ...patch}, le: c.aujourdhui.toIso8601String()), prefixe: 'NOT').annuler;
      void annuler() {
        annulerNotif();
        annulerPatch();
      }
      ToastsSigh.afficher(ecran, 'Perte validée une première fois.', type: TypeToast.succes, detail: '${r['reference']} — au-delà de ${money(seuilSecondeValidationPerte(c))}, elle attend la validation de la Direction.', annuler: annuler);
      return;
    }
    // Une perte REFUSÉE n'a pas eu lieu : le stock décompté revient, par un mouvement inverse tracé (le mouvement de perte reste au journal). Calculé AVANT toute écriture (RG-03).
    final produits = c.magasin.collection('produits');
    final corr = !refuser
        ? null
        : stkCorrigerMouvement(
            mouvement: {...(col.parId(r['id']) ?? r)},
            produit: produits.parId(r['produitId']),
            mouvementsExistants: col.toutes,
            motif: 'Perte refusée : $motif',
            instant: c.aujourdhui.toIso8601String(),
            utilisateur: acteur(c).nom);
    final annulations = <VoidCallback>[col.mettreAJour(r['id'], patch)];
    final impact = refuser ? null : stkImpactPerte({...r, ...patch}, c.magasin.collection('produits').actives);
    var detail = '${r['reference']}';
    if (impact != null) {
      final e = ecrireImpactComptable(ecran, c, impact, pieceId: r['id']);
      if (e != null) {
        annulations.add(e.annuler);
        detail = '${r['reference']} — écriture de perte passée (${money(impact.montant)}, pièce équilibrée, brouillon). $stkEcritureAValider';
      }
    }
    if (corr != null) {
      if (corr.produit != null) annulations.add(ecrireCorrectifs(produits, [corr.produit!]));
      annulations.add(col.inserer(corr.mouvement, prefixe: 'MVT').annuler);
      annulations.add(col.mettreAJour(r['id'], corr.marque));
      detail = '${r['reference']} — le stock est restitué par ${corr.mouvement['reference']}.';
    }
    ToastsSigh.afficher(ecran, refuser ? 'Perte refusée.' : 'Perte validée.', type: TypeToast.succes, detail: detail, annuler: () {
      for (final a in annulations.reversed) {
        a();
      }
    });
  } on StkRefus catch (e) {
    direRefus(ecran, e);
  }
}

/// LE PROCÈS-VERBAL DE DESTRUCTION d'une perte : ce qui est détruit, pourquoi, par qui c'est constaté ; trois signatures.
PieceA4 piecePvDestruction(ContexteEcran c, Fiche r) {
  final p = c.magasin.collection('produits').parId(r['produitId']);
  final valeur = r['valeur'] is num ? r['valeur'] as num : nombreOuZero(r['quantite']) * nombreOuZero(p?['cump']);
  return PieceA4(
    titre: 'Procès-verbal de destruction',
    sousTitre: '${r['pvDestruction'] ?? r['reference'] ?? ''}',
    reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
    utilisateur: acteur(c).nom,
    edite: c.aujourdhui,
    cartouche: [
      ('Référence du procès-verbal', '${r['pvDestruction'] ?? ''}'.isEmpty ? 'À porter à la main' : '${r['pvDestruction']}'),
      ('Mouvement de perte', '${r['reference'] ?? ''}'),
      ('Date du constat', dateV2(r['date'])),
      ('Motif', stkLibelleMotifPerte(stkMotifDePerte(r))),
      ('Constaté par', '${r['constatePar'] ?? r['utilisateur'] ?? ''}'),
      ('Validation', _libelleStatut(r)),
    ],
    tableaux: [
      TableauEtat(colonnes: [
        ColonneEtat(libelle: 'Code', valeur: (x) => p?['code'] ?? ''),
        ColonneEtat(libelle: 'Article', valeur: (x) => x['produit']),
        ColonneEtat(libelle: 'Lot', valeur: (x) => x['lot'] ?? ''),
        ColonneEtat(libelle: 'Quantité détruite', valeur: (x) => '${nombre(x['quantite'])} ${p?['unite'] ?? ''}', droite: true),
        ColonneEtat(libelle: 'Valeur (coût moyen)', valeur: (x) => money(valeur, avecDevise: false), droite: true),
      ], lignes: [r]),
    ],
    blocs: [
      if ('${r['observation'] ?? ''}'.isNotEmpty) BlocTexte('Circonstances : ${r['observation']}'),
      const BlocTexte('Les soussignés certifient que les produits ci-dessus ont été retirés du stock et détruits en leur présence.', solidaire: true),
    ],
    signatures: const [
      Signature('Le Gestionnaire de Stock', mention: 'Constat', qualite: PaiQualite.gestionnaireStock),
      Signature('Le Pharmacien', mention: 'Destruction'),
      Signature('La Direction', mention: 'Validation', qualite: PaiQualite.daf),
    ],
  );
}
