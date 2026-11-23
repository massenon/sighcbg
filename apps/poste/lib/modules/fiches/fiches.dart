import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../donnees/tarifs_poste.dart';
import '../../impression/apercu.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m1/pieces.dart' show EcranPieces;
import '../m5/res_commun.dart' show detailDemande, imprimerResultat;
import '../m6/stock_commun.dart' show detailProduit;
import '../m7/pv_fournisseurs.dart' show detailFournisseur;
import '../m8/commun.dart' show dateDe, m;
import '../m8/factures.dart' show detailFacture;
import '../m8/impression.dart' show imprimerFacture;
import '../m9/compagnies.dart' show detailCompagnie;
import '../m9/commun.dart' show monoTexte;
import 'ecran_fiche.dart';

// LES FICHES REPRÉSENTATIVES OUVERTES PAR LA RECHERCHE GLOBALE (Direction, 23/11/2026). Le patient (`m1-patient-profil`) et l'agent (`m10-employe-profil`) ont déjà la leur et ne sont pas
// dupliqués : la recherche les ouvre par identifiant. Les sept autres sont ajoutées ici ; leurs droits sont DÉRIVÉS d'un écran voisin du même module (`DonneesNavigation.ecransAjoutes`),
// jamais saisis dans `rbac.json`. Les corps réutilisent les détails des tiroirs existants et y ajoutent les historiques et le journal d'audit filtré sur l'élément.

String _t(Object? v, [String vide = '—']) => v == null || '$v'.trim().isEmpty ? vide : '$v';
num _n(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;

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

String _quand(Object? v) {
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
            ColonneMini('Date', (a) => _quand(a['dateHeure'])),
            ColonneMini('Action', (a) => _t(a['action'])),
            ColonneMini('Par', (a) => _t(a['utilisateur'])),
            ColonneMini('Module', (a) => _t(a['module'])),
          ],
          lignes: entrees.take(30).toList(),
          vide: 'Aucune entrée du journal pour cet élément.'),
      tableau: true);
}

Widget _vide(String t) => Padding(padding: const EdgeInsets.all(16), child: Text(t, style: const TextStyle(color: JetonsShell.slate500, fontSize: 14)));

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Facture (patient)
// ---------------------------------------------------------------------------------------------------------------------------------------------

Widget corpsFacture(BuildContext ctx, ContexteEcran c, Fiche f) {
  final lignes = [for (final l in (f['lignes'] as List? ?? const [])) (l as Map).cast<String, Object?>()];
  final reglees = [for (final l in lignes) if (_n(l['montantRegle']) > 0) l];
  final avoirs = [for (final a in c.magasin.collection('avoirs').actives) if ('${a['factureId']}' == '${f['id']}' || '${a['factureNumero']}' == '${f['numero']}') a];
  final pieces = [for (final p in c.magasin.collection('pieces').actives) if ('${p['factureId']}' == '${f['id']}') p];
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    barreActions(c, [
      (libelle: 'Imprimer la facture', icone: LucideIcons.printer, ecran: null, action: () => imprimerFacture(ctx, f)),
      if (f['patientId'] != null) (libelle: 'Fiche du patient', icone: LucideIcons.user, ecran: 'm1-patient-profil', action: null),
      (libelle: 'Registre des factures', icone: LucideIcons.receipt, ecran: 'm8-factures', action: null),
      (libelle: 'Avoirs', icone: LucideIcons.fileMinus, ecran: 'm8-facture-avoir', action: null),
    ]),
    carteFiche('En-tête', detailFacture(f)),
    carteFiche(
        'Lignes de la facture (${lignes.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Désignation', (l) => _t(l['designation'])),
              ColonneMini('Qté', (l) => '${l['quantite'] ?? ''}', droite: true),
              ColonneMini('Prix unitaire', (l) => m(l['prixUnitaire']), droite: true),
              ColonneMini('Montant', (l) => m(l['montant']), droite: true),
              ColonneMini('Part assureur', (l) => m(l['partAssureur']), droite: true),
              ColonneMini('Part patient', (l) => m(l['partPatient']), droite: true),
              ColonneMini('Règlement', (l) => '', rendu: (l) => statutBadge(l['statutPaiement'])),
            ],
            lignes: lignes,
            vide: 'Aucune ligne.'),
        tableau: true),
    carteFiche(
        'Versements (${reglees.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Date', (l) => _quand(l['payeLe'])),
              ColonneMini('Ligne', (l) => _t(l['designation'])),
              ColonneMini('Montant réglé', (l) => m(l['montantRegle']), droite: true),
              ColonneMini('Encaissé par', (l) => _t(l['payePar'])),
            ],
            lignes: reglees,
            vide: 'Aucun versement enregistré.'),
        tableau: true),
    carteFiche(
        'Avoirs (${avoirs.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Référence', (a) => _t(a['reference'])),
              ColonneMini('Date', (a) => dateDe(a['date'])),
              ColonneMini('Motif', (a) => _t(a['motif'])),
              ColonneMini('Montant', (a) => m(a['montant']), droite: true),
            ],
            lignes: avoirs,
            vide: 'Aucun avoir sur cette facture.'),
        tableau: true),
    carteFiche(
        'Pièces liées',
        pieces.isEmpty && f['ordonnanceNumero'] == null
            ? _vide('Aucune pièce liée.')
            : DescListeSigh([
                if (f['ordonnanceNumero'] != null) ('Ordonnance', _t(f['ordonnanceNumero'])),
                for (final p in pieces) (_t(p['libelle']), '${_t(p['reference'])} — ${dateDe(p['dateDelivrance'])}'),
              ])),
    journalFiche(c, [f['numero'], f['id'], f['numeroMecef']]),
  ]);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Facture fournisseur
// ---------------------------------------------------------------------------------------------------------------------------------------------

Widget corpsFactureFournisseur(BuildContext ctx, ContexteEcran c, Fiche f) {
  final cmd = c.magasin.collection('commandes').actives.where((x) => '${x['reference']}' == '${f['commandeRef']}').firstOrNull;
  final ecritures = [for (final e in c.magasin.collection('ecritures').toutes) if (((f['ecritureIds'] as List?) ?? const []).contains(e['id']) || ((f['ecritureReglementIds'] as List?) ?? const []).contains(e['id'])) e];
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    barreActions(c, [
      (libelle: 'Factures fournisseurs', icone: LucideIcons.receipt, ecran: 'm7-factures-fournisseurs', action: null),
      (libelle: 'Fiche du fournisseur', icone: LucideIcons.truck, ecran: 'm7-fournisseur-fiche', action: null),
    ]),
    carteFiche(
        'En-tête',
        DescListeSigh([
          ('Référence', monoTexte(f['reference'])),
          ('N° du fournisseur', _t(f['numeroFournisseur'])),
          ('Date', dateDe(f['date'])),
          ('Fournisseur', _t(f['fournisseurNom'] ?? f['fournisseur'])),
          ('Bon de livraison', _t(f['blRef'])),
          ('Bon de commande', _t(f['commandeRef'])),
          ('Montant livré', m(f['montantLivraison'])),
          ('Montant facturé', m(f['montantFacture'])),
          ('Écart', m(f['ecart'])),
          ('Rapprochement', _t(f['statutRappro'])),
          ('Règlement', statutBadge(f['statutPaiement'] == 'payee' ? 'soldee' : 'impayee')),
          ('Échéance', dateDe(f['echeance'])),
          ('Payée le', dateDe(f['datePaiement'])),
        ])),
    carteFiche(
        'Lignes de la commande',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Produit', (l) => _t(l['produit'])),
              ColonneMini('Qté', (l) => '${l['quantite'] ?? ''}', droite: true),
              ColonneMini('Prix unitaire', (l) => m(l['prixUnitaire']), droite: true),
              ColonneMini('Montant', (l) => m(l['montant']), droite: true),
            ],
            lignes: [for (final l in (cmd?['lignes'] as List? ?? const [])) (l as Map).cast<String, Object?>()],
            vide: 'Commande non retrouvée.'),
        tableau: true),
    carteFiche(
        'Écritures comptables (${ecritures.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Pièce', (e) => _t(e['reference'] ?? e['id'])),
              ColonneMini('Date', (e) => dateDe(e['date'])),
              ColonneMini('Libellé', (e) => _t(e['libelle'])),
            ],
            lignes: ecritures,
            vide: 'Aucune écriture.'),
        tableau: true),
    journalFiche(c, [f['reference'], f['id']]),
  ]);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Fournisseur
// ---------------------------------------------------------------------------------------------------------------------------------------------

Widget corpsFournisseur(BuildContext ctx, ContexteEcran c, Fiche f) {
  final factures = trierPar<Fiche>([for (final x in c.magasin.collection('facturesFournisseurs').actives) if ('${x['fournisseur']}' == '${f['code']}') x], (x) => x['date'], descendant: true);
  final dettes = factures.where((x) => x['statutPaiement'] != 'payee').fold<num>(0, (a, x) => a + _n(x['montantFacture']));
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    barreActions(c, [
      (libelle: 'Répertoire des fournisseurs', icone: LucideIcons.truck, ecran: 'm7-fournisseurs', action: null),
      (libelle: 'Factures fournisseurs', icone: LucideIcons.receipt, ecran: 'm7-factures-fournisseurs', action: null),
    ]),
    carteFiche('Identité, coordonnées, conditions et commandes', detailFournisseur(f, c.magasin.collection('commandes').actives)),
    carteFiche(
        'Factures et paiements (${factures.length}) — reste dû ${m(dettes)}',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Référence', (x) => _t(x['reference']), rendu: (x) => monoTexte(x['reference'])),
              ColonneMini('Date', (x) => dateDe(x['date'])),
              ColonneMini('Montant', (x) => m(x['montantFacture']), droite: true),
              ColonneMini('Rapprochement', (x) => _t(x['statutRappro'])),
              ColonneMini('Règlement', (x) => '', rendu: (x) => statutBadge(x['statutPaiement'] == 'payee' ? 'soldee' : 'impayee')),
              ColonneMini('Échéance', (x) => dateDe(x['echeance'])),
            ],
            lignes: factures,
            vide: 'Aucune facture de ce fournisseur.'),
        tableau: true),
    journalFiche(c, [f['code'], f['id'], f['nom']]),
  ]);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Compagnie d'assurance
// ---------------------------------------------------------------------------------------------------------------------------------------------

Widget corpsCompagnie(BuildContext ctx, ContexteEcran c, Fiche a) {
  final code = '${a['code']}';
  final souscripteurs = [for (final s in c.magasin.collection('souscripteurs').actives) if ('${s['assureur']}' == code) s];
  final garanties = [for (final g in c.magasin.collection('garanties').actives) if ('${g['assureur']}' == code) g];
  final mere = [for (final x in c.magasin.collection('facturesMere').toutes) if ('${x['compagnieCode']}' == code) x];
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    barreActions(c, [
      (libelle: 'Compagnies partenaires', icone: LucideIcons.building2, ecran: 'm9-compagnies', action: null),
      (libelle: 'Créances', icone: LucideIcons.handCoins, ecran: 'm9-creances', action: null),
    ]),
    carteFiche('Identité, convention, assurés et créances', detailCompagnie(c, a)),
    carteFiche(
        'Souscripteurs (${souscripteurs.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Souscripteur', (s) => _t(s['nom'])),
              ColonneMini('Police', (s) => _t(s['police'])),
              ColonneMini('Effectif', (s) => '${s['effectif'] ?? '—'}', droite: true),
              ColonneMini('Depuis', (s) => dateDe(s['dateDebut'])),
            ],
            lignes: souscripteurs,
            vide: 'Aucun souscripteur.'),
        tableau: true),
    carteFiche(
        'Taux de couverture (${garanties.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Garantie', (g) => _t(g['libelle'])),
              ColonneMini('Catégorie', (g) => _t(g['categorie'])),
              ColonneMini('Taux', (g) => '${g['taux']} %', droite: true),
            ],
            lignes: garanties,
            vide: 'Aucune garantie enregistrée.'),
        tableau: true),
    carteFiche(
        'Factures mères émises (${mere.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('N°', (x) => _t(x['numero']), rendu: (x) => monoTexte(x['numero'])),
              ColonneMini('Période', (x) => '${dateDe(x['debut'])} au ${dateDe(x['fin'])}'),
              ColonneMini('Émise le', (x) => dateDe(x['dateEmission'])),
              ColonneMini('Montant réclamé', (x) => m(x['montantReclame']), droite: true),
            ],
            lignes: mere,
            vide: 'Aucune facture mère.'),
        tableau: true),
    journalFiche(c, [a['code'], a['id'], a['nom']]),
  ]);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Médicament / produit
// ---------------------------------------------------------------------------------------------------------------------------------------------

Widget corpsProduit(BuildContext ctx, ContexteEcran c, Fiche p) {
  final cmds = [
    for (final x in c.magasin.collection('commandes').actives)
      if (((x['lignes'] as List?) ?? const []).any((l) => (l as Map)['produitId'] == p['id'])) x
  ];
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    barreActions(c, [
      (libelle: 'Référentiel produits', icone: LucideIcons.pill, ecran: 'm6-produits', action: null),
      (libelle: 'Lots et péremptions', icone: LucideIcons.calendarClock, ecran: 'm6-lots', action: null),
      (libelle: 'Mouvements', icone: LucideIcons.arrowLeftRight, ecran: 'm6-mouvements', action: null),
    ]),
    carteFiche('Référentiel, stock, lots (péremptions) et mouvements', detailProduit(ctx, p)),
    carteFiche(
        'Prix',
        DescListeSigh([
          ('Prix d’achat', m(p['prixAchat'])),
          ('Coût moyen pondéré', m(p['cump'])),
          ('Prix de vente', m(p['prixVente'])),
          ('Valorisation', p['valorisationProvisoire'] == true ? const BadgeSigh('Provisoire — à valider', ton: TonSigh.attention) : 'Arrêtée'),
        ])),
    carteFiche(
        'Commandes aux fournisseurs (${cmds.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Référence', (x) => _t(x['reference'])),
              ColonneMini('Date', (x) => dateDe(x['date'])),
              ColonneMini('Fournisseur', (x) => _t(x['fournisseurNom'] ?? x['fournisseur'])),
              ColonneMini('Quantité', (x) {
                final l = ((x['lignes'] as List?) ?? const []).cast<Map>().where((l) => l['produitId'] == p['id']).firstOrNull;
                return '${l?['quantite'] ?? ''}';
              }, droite: true),
            ],
            lignes: cmds,
            vide: 'Aucune commande.'),
        tableau: true),
    journalFiche(c, [p['code'], p['id']]),
  ]);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Acte / prestation
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les actes ouvrables : ceux du catalogue tarifaire (`TarifsPoste.actes`), avec le prix EN VIGUEUR aujourd'hui.
List<Fiche> actesDeLaFiche(ContexteEcran c) => TarifsPoste.actes(c.magasin, aujourdhui: c.aujourdhui);

Widget corpsActe(BuildContext ctx, ContexteEcran c, Fiche a) {
  final code = '${a['id']}'.replaceFirst('ACT-', '');
  final versions = TarifsPoste.lire(c.magasin).versionsDe(code).reversed.toList();
  final libelle = '${a['libelle']}';
  final factures = trierPar<Fiche>([
    for (final f in c.magasin.collection('factures').actives)
      if (((f['lignes'] as List?) ?? const []).any((l) => '${(l as Map)['designation']}' == libelle)) f
  ], (f) => f['date'], descendant: true);
  String prix(Object? v) => v == null ? 'à valider' : m(v);
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    barreActions(c, [
      (libelle: 'Tarifs et prix', icone: LucideIcons.tag, ecran: 'cfg-tarifs', action: null),
    ]),
    carteFiche(
        'Identité et tarif en vigueur',
        DescListeSigh([
          ('Code de l’acte', monoTexte(a['code'])),
          ('Code de la prestation', monoTexte(code)),
          ('Libellé', a['libelle']),
          ('Secteur', _t(a['secteur'])),
          ('Famille', _t(a['famille'])),
          ('Tarif en vigueur', a['tarifProvisoire'] == true ? '${prix(a['prix'])} (valeur d’attente)' : prix(a['prix'])),
          ('Tarif assuré', a['nonCouvert'] == true ? 'non couvert' : prix(a['prixAssure'] ?? a['prix'])),
          ('Assurable', a['assurable'] == false ? 'non' : 'oui'),
        ])),
    carteFiche(
        'Versions du tarif (${versions.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Version', (v) => '${v['version'] ?? ''}', droite: true),
              ColonneMini('En vigueur le', (v) => dateDe(v['dateEffet'])),
              ColonneMini('Non assuré', (v) => v['etatNonAssure'] == 'manquant' ? 'à valider' : m(v['prixNonAssure']), droite: true),
              ColonneMini('Assuré', (v) => v['etatAssure'] == 'nc' ? 'non couvert' : (v['etatAssure'] == 'montant' ? m(v['prixAssure']) : 'comme le non assuré'), droite: true),
              ColonneMini('Statut', (v) => _t(v['statut'])),
            ],
            lignes: versions,
            vide: 'Aucune version de prix : le tarif est à valider.'),
        tableau: true),
    carteFiche(
        'Utilisation en facturation (${factures.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Facture', (f) => _t(f['numero']), rendu: (f) => monoTexte(f['numero'])),
              ColonneMini('Date', (f) => dateDe(f['date'])),
              ColonneMini('Patient', (f) => _t(f['patient'])),
              ColonneMini('Total', (f) => m(f['montantTTC']), droite: true),
            ],
            lignes: factures.take(25).toList(),
            vide: 'Cet acte n’a jamais été facturé.'),
        tableau: true),
    journalFiche(c, [code, a['code'], a['libelle']]),
  ]);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Certificat / attestation (pièce délivrée)
// ---------------------------------------------------------------------------------------------------------------------------------------------

Widget corpsPiece(BuildContext ctx, ContexteEcran c, Fiche p) {
  final acces = AccesSensible.de(c);
  final autres = trierPar<Fiche>([for (final x in c.magasin.collection('pieces').actives) if ('${x['patientId']}' == '${p['patientId']}' && x['id'] != p['id']) x], (x) => x['dateDelivrance'], descendant: true);
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    barreActions(c, [
      (libelle: 'Imprimer la pièce', icone: LucideIcons.printer, ecran: null, action: () => afficherApercu(ctx, EcranPieces.piece(ctx, p))),
      (libelle: 'Fiche du patient', icone: LucideIcons.user, ecran: 'm1-patient-profil', action: null),
      // L'annulation motivée se fait au registre, sous le droit d'archivage de cet écran.
      (libelle: 'Registre des pièces (annulation motivée)', icone: LucideIcons.fileX, ecran: 'm1-pieces', action: null),
    ]),
    carteFiche(
        'La pièce',
        DescListeSigh([
          ('Référence', monoTexte(p['reference'])),
          ('Type', _t(p['libelle'])),
          ('Sigle', _t(p['sigle'])),
          ('Patient', '${_t(p['patient'])} — ${_t(p['patientCode'])}'),
          ('Délivrée le', dateDe(p['dateDelivrance'])),
          ('Praticien signataire', _t(p['medecin'])),
          ('Remise à', _t(p['remisA'], 'L’intéressé(e)')),
          ('Direction émettrice', _t(p['direction'])),
          ('Montant', p['montant'] == null ? 'non tarifé' : m(p['montant'])),
          ('Couverture', acces.masquerSi('couverture_assurance', _t(p['couverture']))),
          ('Pièce de caisse', _t(p['factureNumero'], 'aucune')),
        ])),
    carteFiche('Mentions portées', acces.peut('notes_consultation') ? Text(_t(p['contenu']), style: const TextStyle(color: JetonsShell.slate700, fontSize: 14, height: 20 / 14)) : const MentionReservee('notes_consultation')),
    carteFiche(
        'Autres pièces de ce patient (${autres.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Référence', (x) => _t(x['reference'])),
              ColonneMini('Pièce', (x) => _t(x['libelle'])),
              ColonneMini('Date', (x) => dateDe(x['dateDelivrance'])),
            ],
            lignes: autres,
            vide: 'Aucune autre pièce.'),
        tableau: true),
    journalFiche(c, [p['reference'], p['id']]),
  ]);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Résultat de laboratoire
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les demandes d'analyse qui portent un résultat saisi ou validé : seules ouvrables comme « résultat ».
bool aUnResultat(Fiche d) => '${d['resultat'] ?? ''}'.trim().isNotEmpty || (d['valeurs'] is List && (d['valeurs'] as List).isNotEmpty);

Widget corpsResultat(BuildContext ctx, ContexteEcran c, Fiche r) {
  final acces = AccesSensible.de(c);
  final peut = acces.peut('resultats_analyses');
  final anterieurs = trierPar<Fiche>([
    for (final x in c.magasin.collection('demandesAnalyses').actives)
      if ('${x['patientId']}' == '${r['patientId']}' && '${x['analyseCode']}' == '${r['analyseCode']}' && x['id'] != r['id'] && aUnResultat(x)) x
  ], (x) => x['dateHeure'], descendant: true);
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    barreActions(c, [
      if (peut) (libelle: 'Imprimer le résultat', icone: LucideIcons.printer, ecran: null, action: () => imprimerResultat(ctx, r)),
      (libelle: 'Fiche du patient', icone: LucideIcons.user, ecran: 'm1-patient-profil', action: null),
      (libelle: 'Résultats', icone: LucideIcons.flaskConical, ecran: 'm5-resultats', action: null),
      (libelle: 'Comparatif des antériorités', icone: LucideIcons.chartLine, ecran: 'm5-resultats-comparatif', action: null),
    ]),
    carteFiche(
        'Résultat, valeurs, unités et références',
        peut
            ? detailDemande(r)
            : DescListeSigh([
                ('Référence', monoTexte(r['reference'])),
                ('Analyse', _t(r['analyse'])),
                ('Patient', '${_t(r['patient'])} — ${_t(r['patientCode'])}'),
                ('Résultat', const MentionReservee('resultats_analyses')),
              ])),
    carteFiche(
        'Validation',
        DescListeSigh([
          ('État', statutBadge(r['etatAnalyse'])),
          ('Saisi par', _t(r['saisiPar'])),
          ('Validation technique', '${_t(r['valideTechniquePar'])}${r['valideTechniqueLe'] == null ? '' : ' — ${_quand(r['valideTechniqueLe'])}'}'),
          ('Validation biologique', '${_t(r['valideBiologiquePar'])}${r['valideLe'] == null ? '' : ' — ${_quand(r['valideLe'])}'}'),
          ('Prescripteur', _t(r['prescripteur'])),
        ])),
    carteFiche(
        'Comparatif : même analyse, même patient (${anterieurs.length})',
        peut
            ? MiniTableauSigh(
                colonnes: [
                  ColonneMini('Date', (x) => _quand(x['dateHeure'])),
                  ColonneMini('Référence', (x) => _t(x['reference'])),
                  ColonneMini('Résultat', (x) => _t(x['resultat'])),
                  ColonneMini('État', (x) => '', rendu: (x) => statutBadge(x['etatAnalyse'])),
                ],
                lignes: anterieurs,
                vide: 'Aucun résultat antérieur pour cette analyse.')
            : const MentionReservee('resultats_analyses'),
        tableau: peut),
    journalFiche(c, [r['reference'], r['id'], r['codeAnalyse']]),
  ]);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Les définitions
// ---------------------------------------------------------------------------------------------------------------------------------------------

List<Fiche> _tous(ContexteEcran c, String col) => c.magasin.collection(col).toutes;

final DefFiche defFactureFiche = DefFiche(
    type: TypeFiche.facture,
    ecran: 'm8-facture-fiche',
    titre: 'Fiche facture',
    description: 'Une facture : en-tête, lignes, versements, avoirs, pièces liées et journal.',
    retour: 'm8-factures',
    libelleRetour: 'Retour au registre',
    collections: const ['factures', 'avoirs', 'pieces', 'audit'],
    etiquetteSelecteur: 'Facture',
    elements: (c) => trierPar<Fiche>([for (final f in _tous(c, 'factures')) if (f['numero'] != null) f], (f) => f['numero'], descendant: true),
    libelle: (f) => '${f['numero']} — ${_t(f['patient'])} — ${m(f['montantTTC'])}',
    corps: corpsFacture);

final DefFiche defFactureFournisseurFiche = DefFiche(
    type: TypeFiche.facture,
    ecran: 'm7-facture-fournisseur-fiche',
    titre: 'Fiche facture fournisseur',
    description: 'Une facture de fournisseur : en-tête, lignes de la commande, écritures et journal.',
    retour: 'm7-factures-fournisseurs',
    libelleRetour: 'Retour aux factures fournisseurs',
    collections: const ['facturesFournisseurs', 'commandes', 'ecritures', 'audit'],
    etiquetteSelecteur: 'Facture fournisseur',
    elements: (c) => trierPar<Fiche>(_tous(c, 'facturesFournisseurs'), (f) => f['reference'], descendant: true),
    libelle: (f) => '${f['reference']} — ${_t(f['fournisseurNom'])}',
    corps: corpsFactureFournisseur);

final DefFiche defFournisseurFiche = DefFiche(
    type: TypeFiche.fournisseur,
    ecran: 'm7-fournisseur-fiche',
    titre: 'Fiche fournisseur',
    description: 'Un fournisseur : identité, coordonnées, conditions, commandes, factures et paiements, journal.',
    retour: 'm7-fournisseurs',
    libelleRetour: 'Retour au répertoire',
    collections: const ['fournisseurs', 'commandes', 'facturesFournisseurs', 'audit'],
    etiquetteSelecteur: 'Fournisseur',
    elements: (c) => trierPar<Fiche>(_tous(c, 'fournisseurs'), (f) => f['nom']),
    libelle: (f) => '${f['nom']} (${f['code']})',
    corps: corpsFournisseur);

final DefFiche defCompagnieFiche = DefFiche(
    type: TypeFiche.compagnie,
    ecran: 'm9-compagnie-fiche',
    titre: 'Fiche compagnie d’assurance',
    description: 'Une compagnie : identité, convention, taux de couverture, souscripteurs, assurés, factures et créances, journal.',
    retour: 'm9-compagnies',
    libelleRetour: 'Retour aux compagnies',
    collections: const ['assureurs', 'souscripteurs', 'garanties', 'facturesMere', 'patients', 'factures', 'audit'],
    etiquetteSelecteur: 'Compagnie',
    elements: (c) => trierPar<Fiche>(_tous(c, 'assureurs'), (f) => f['nom']),
    libelle: (f) => '${f['nom']} (${f['code']})',
    corps: corpsCompagnie);

final DefFiche defProduitFiche = DefFiche(
    type: TypeFiche.produit,
    ecran: 'm6-produit-fiche',
    titre: 'Fiche médicament / produit',
    description: 'Un produit : référentiel, stock par lot, péremptions, mouvements, prix, commandes et journal.',
    retour: 'm6-produits',
    libelleRetour: 'Retour au référentiel',
    collections: const ['produits', 'lots', 'mouvements', 'commandes', 'audit'],
    etiquetteSelecteur: 'Produit',
    elements: (c) => trierPar<Fiche>(_tous(c, 'produits'), (f) => f['designation']),
    libelle: (f) => '${f['designation']} (${f['code']})',
    corps: corpsProduit);

final DefFiche defActeFiche = DefFiche(
    type: TypeFiche.acte,
    ecran: 'cfg-acte-fiche',
    titre: 'Fiche acte / prestation',
    description: 'Un acte du catalogue tarifaire : code, famille, tarif en vigueur, versions, utilisation et journal.',
    retour: 'cfg-tarifs',
    libelleRetour: 'Retour aux tarifs',
    collections: const ['tarifs', 'versionsTarif', 'factures', 'audit'],
    etiquetteSelecteur: 'Acte',
    elements: (c) => trierPar<Fiche>(actesDeLaFiche(c), (f) => f['libelle']),
    libelle: (f) => '${f['libelle']} (${f['code']})',
    corps: corpsActe);

final DefFiche defPieceFiche = DefFiche(
    type: TypeFiche.piece,
    ecran: 'm1-piece-fiche',
    titre: 'Fiche certificat / attestation',
    description: 'Une pièce délivrée : type, patient, praticien, impression, pièces du patient et journal.',
    retour: 'm1-pieces',
    libelleRetour: 'Retour au registre',
    collections: const ['pieces', 'audit'],
    etiquetteSelecteur: 'Pièce',
    elements: (c) => trierPar<Fiche>(_tous(c, 'pieces'), (f) => f['reference'], descendant: true),
    libelle: (f) => '${f['reference']} — ${_t(f['patient'])}',
    corps: corpsPiece);

final DefFiche defResultatFiche = DefFiche(
    type: TypeFiche.resultat,
    ecran: 'm5-resultat-fiche',
    titre: 'Fiche résultat de laboratoire',
    description: 'Un résultat : examen, valeurs, unités, références, validation, impression, comparatif et journal.',
    retour: 'm5-resultats',
    libelleRetour: 'Retour aux résultats',
    collections: const ['demandesAnalyses', 'audit'],
    etiquetteSelecteur: 'Résultat',
    elements: (c) => trierPar<Fiche>([for (final d in _tous(c, 'demandesAnalyses')) if (aUnResultat(d)) d], (f) => f['dateHeure'], descendant: true),
    libelle: (f) => '${f['reference']} — ${_t(f['analyse'])} — ${_t(f['patient'])}',
    corps: corpsResultat);

/// Les fiches ajoutées : écran → définition.
final Map<String, DefFiche> defsFiches = {
  for (final d in [defFactureFiche, defFactureFournisseurFiche, defFournisseurFiche, defCompagnieFiche, defProduitFiche, defActeFiche, defPieceFiche, defResultatFiche]) d.ecran: d,
};
