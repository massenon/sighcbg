import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/certificats_poste.dart' show CertificatsPoste;
import '../../donnees/lecture_factures_poste.dart' show lecteurFactures;
import '../../donnees/magasin.dart';
import '../../donnees/tarifs_poste.dart';
import '../../impression/apercu.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../cfg/cfg_groupe_taxe.dart' show groupeTaxeDuCode, modaleGroupeTaxe, texteGroupeTaxe;
import '../cfg/cfg_fiches_catalogue.dart' show gestesFicheActe, cartesFicheActe, gestesFicheAnalyse, cartesFicheAnalyse;
import '../m1/pieces.dart' show EcranPieces;
import '../m5/res_commun.dart' show detailDemande, imprimerResultat;
import '../m6/stock_commun.dart' show detailProduit;
import '../m7/pv_fournisseurs.dart' show detailFournisseur;
import '../m8/commun.dart' show dateDe, m;
import '../m8/factures.dart' show detailFacture;
import '../m8/impression.dart' show imprimerFacture, imprimerTicketFacture, telechargerTicketFacture;
import '../m9/compagnies.dart' show detailCompagnie;
import '../m9/commun.dart' show monoTexte;
import '../m12/cpa_commun.dart' show ecrituresExercice;
import '../m1/elements_medicaux.dart' show enrichirElementsMedicaux;
import 'blocs_fiche.dart';
import 'documents_fournisseur.dart';
import 'ecran_fiche.dart';
import 'fiche_prescripteur.dart' show corpsPrescripteur;

// LES FICHES REPRÉSENTATIVES OUVERTES PAR LA RECHERCHE GLOBALE (Direction, 23/11/2026). Le patient (`m1-patient-profil`) et l'agent (`m10-employe-profil`) ont déjà la leur et ne sont pas
// dupliqués : la recherche les ouvre par identifiant. Les sept autres sont ajoutées ici ; leurs droits sont DÉRIVÉS d'un écran voisin du même module (`DonneesNavigation.ecransAjoutes`),
// jamais saisis dans `rbac.json`. Les corps réutilisent les détails des tiroirs existants et y ajoutent les historiques et le journal d'audit filtré sur l'élément.

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Facture (patient)
// ---------------------------------------------------------------------------------------------------------------------------------------------

Widget corpsFacture(BuildContext ctx, ContexteEcran c, Fiche f) {
  final lignes = [for (final l in (f['lignes'] as List? ?? const [])) (l as Map).cast<String, Object?>()];
  final reglees = [for (final l in lignes) if (nombreFiche(l['montantRegle']) > 0) l];
  final avoirs = [for (final a in c.magasin.collection('avoirs').actives) if ('${a['factureId']}' == '${f['id']}' || '${a['factureNumero']}' == '${f['numero']}') a];
  final pieces = [for (final p in c.magasin.collection('pieces').actives) if ('${p['factureId']}' == '${f['id']}') p];
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    barreActions(c, [
      (libelle: 'Imprimer la facture', icone: LucideIcons.printer, ecran: null, action: () => imprimerFacture(ctx, f)),
      // Le ticket de caisse d'une pièce émise : imprimable et téléchargeable à tout moment (Direction, 06/12/2026).
      (libelle: 'Imprimer le ticket', icone: LucideIcons.receiptText, ecran: null, action: () => imprimerTicketFacture(ctx, f)),
      (libelle: 'Télécharger le ticket (PDF)', icone: LucideIcons.fileDown, ecran: null, action: () => telechargerTicketFacture(ctx, f)),
      if (f['patientId'] != null) (libelle: 'Fiche du patient', icone: LucideIcons.user, ecran: 'm1-patient-profil', action: () => ouvrirFiche(c, TypeFiche.patient, f['patientId'], 'm1-patient-profil')),
      (libelle: 'Registre des factures', icone: LucideIcons.receipt, ecran: 'm8-factures', action: null),
      (libelle: 'Avoirs', icone: LucideIcons.fileMinus, ecran: 'm8-facture-avoir', action: null),
    ]),
    carteFiche('En-tête', detailFacture(f, lecteur: lecteurFactures(c.magasin))),
    carteFiche(
        'Lignes de la facture (${lignes.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Désignation', (l) => texteFiche(l['designation'])),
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
              ColonneMini('Date', (l) => dateHeureFiche(l['payeLe'])),
              ColonneMini('Ligne', (l) => texteFiche(l['designation'])),
              ColonneMini('Montant réglé', (l) => m(l['montantRegle']), droite: true),
              ColonneMini('Encaissé par', (l) => texteFiche(l['payePar'])),
            ],
            lignes: reglees,
            vide: 'Aucun versement enregistré.'),
        tableau: true),
    carteFiche(
        'Avoirs (${avoirs.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Référence', (a) => texteFiche(a['reference'])),
              ColonneMini('Date', (a) => dateDe(a['date'])),
              ColonneMini('Motif', (a) => texteFiche(a['motif'])),
              ColonneMini('Montant', (a) => m(a['montant']), droite: true),
            ],
            lignes: avoirs,
            vide: 'Aucun avoir sur cette facture.'),
        tableau: true),
    carteFiche(
        'Pièces liées',
        pieces.isEmpty && f['ordonnanceNumero'] == null
            ? videFiche('Aucune pièce liée.')
            : DescListeSigh([
                if (f['ordonnanceNumero'] != null) ('Ordonnance', texteFiche(f['ordonnanceNumero'])),
                for (final p in pieces) (texteFiche(p['libelle']), '${texteFiche(p['reference'])} — ${dateDe(p['dateDelivrance'])}'),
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
      (libelle: 'Fiche du fournisseur', icone: LucideIcons.truck, ecran: 'm7-fournisseur-fiche', action: () {
        final four = c.magasin.collection('fournisseurs').toutes.where((x) => '${x['code']}' == '${f['fournisseur']}').firstOrNull;
        ouvrirFiche(c, TypeFiche.fournisseur, four?['id'], 'm7-fournisseur-fiche');
      }),
    ]),
    carteFiche(
        'En-tête',
        DescListeSigh([
          ('Référence', monoTexte(f['reference'])),
          ('N° du fournisseur', texteFiche(f['numeroFournisseur'])),
          ('Date', dateDe(f['date'])),
          ('Fournisseur', texteFiche(f['fournisseurNom'] ?? f['fournisseur'])),
          ('Bon de livraison', texteFiche(f['blRef'])),
          ('Bon de commande', texteFiche(f['commandeRef'])),
          ('Montant livré', m(f['montantLivraison'])),
          ('Montant facturé', m(f['montantFacture'])),
          ('Écart', m(f['ecart'])),
          ('Rapprochement', texteFiche(f['statutRappro'])),
          ('Règlement', statutBadge(f['statutPaiement'] == 'payee' ? 'soldee' : 'impayee')),
          ('Échéance', dateDe(f['echeance'])),
          ('Payée le', dateDe(f['datePaiement'])),
        ])),
    carteFiche(
        'Lignes de la commande',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Produit', (l) => texteFiche(l['produit'])),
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
              ColonneMini('Pièce', (e) => texteFiche(e['reference'] ?? e['id'])),
              ColonneMini('Date', (e) => dateDe(e['date'])),
              ColonneMini('Libellé', (e) => texteFiche(e['libelle'])),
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
  final dettes = factures.where((x) => x['statutPaiement'] != 'payee').fold<num>(0, (a, x) => a + nombreFiche(x['montantFacture']));
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    barreActions(c, [
      (libelle: 'Répertoire des fournisseurs', icone: LucideIcons.truck, ecran: 'm7-fournisseurs', action: null),
      (libelle: 'Factures fournisseurs', icone: LucideIcons.receipt, ecran: 'm7-factures-fournisseurs', action: null),
    ]),
    carteFiche('Identité, coordonnées, conditions et commandes', detailFournisseur(f, c.magasin.collection('commandes').actives)),
    if (c.ouvre?.call('ged-bibliotheque') ?? true) DocumentsFournisseur(c: c, fournisseur: f),
    carteFiche(
        'Factures et paiements (${factures.length}) — reste dû ${m(dettes)}',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Référence', (x) => texteFiche(x['reference']), rendu: (x) => monoTexte(x['reference'])),
              ColonneMini('Date', (x) => dateDe(x['date'])),
              ColonneMini('Montant', (x) => m(x['montantFacture']), droite: true),
              ColonneMini('Rapprochement', (x) => texteFiche(x['statutRappro'])),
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
              ColonneMini('Souscripteur', (s) => texteFiche(s['nom'])),
              ColonneMini('Police', (s) => texteFiche(s['police'])),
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
              ColonneMini('Garantie', (g) => texteFiche(g['libelle'])),
              ColonneMini('Catégorie', (g) => texteFiche(g['categorie'])),
              ColonneMini('Taux', (g) => '${g['taux']} %', droite: true),
            ],
            lignes: garanties,
            vide: 'Aucune garantie enregistrée.'),
        tableau: true),
    carteFiche(
        'Factures mères émises (${mere.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('N°', (x) => texteFiche(x['numero']), rendu: (x) => monoTexte(x['numero'])),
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
        'Substances / allergènes concernés',
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(patListe(p['allergenes']).isEmpty ? 'Aucune substance déclarée : la délivrance ne vérifie aucune allergie pour ce produit.' : patListe(p['allergenes']).join(', '),
              key: const Key('fiche-produit-allergenes'), style: const TextStyle(color: JetonsShell.slate700, fontSize: 14, height: 20 / 14)),
          const SizedBox(height: 4),
          const Text('La délivrance en pharmacie est refusée (ALLERGIE_PATIENT) quand le patient porte l’une de ces allergies.', style: TextStyle(color: JetonsShell.slate500, fontSize: 12)),
          // L'écriture n'existe que pour le profil qui modifie le référentiel des produits (commande absente sinon).
          if (c.droit.editer) ...[
            const SizedBox(height: 12),
            BoutonSigh(key: const Key('fiche-produit-modifier-allergenes'), libelle: 'Modifier les allergènes', icone: LucideIcons.pencil, variante: VarianteBouton.secondaire, onPressed: () => _modifierAllergenes(ctx, c, p)),
          ],
        ])),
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
              ColonneMini('Référence', (x) => texteFiche(x['reference'])),
              ColonneMini('Date', (x) => dateDe(x['date'])),
              ColonneMini('Fournisseur', (x) => texteFiche(x['fournisseurNom'] ?? x['fournisseur'])),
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
// Allergènes du produit (lien produit - allergie)
// ---------------------------------------------------------------------------------------------------------------------------------------------

void _modifierAllergenes(BuildContext ctx, ContexteEcran c, Fiche p) {
  final ctl = ControleurFormulaire([
    ChampDef(
        nom: 'allergenes',
        libelle: 'Substances / allergènes concernés',
        type: TypeChamp.multiselect,
        col: ColChamp.plein,
        options: [for (final a in patAllergies) if (a != patAucuneAllergie) OptionChamp(a)],
        saisieLibre: true),
  ], {'allergenes': patListe(p['allergenes'])});
  afficherModale<void>(ctx,
      titre: 'Allergènes du produit',
      sousTitre: '${p['designation']}',
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                libelle: 'Enregistrer',
                icone: LucideIcons.save,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final liste = patListe(v['allergenes']);
                  enrichirElementsMedicaux(c.magasin, allergies: liste);
                  final annuler = c.magasin.collection('produits').mettreAJour(p['id'], {'allergenes': liste});
                  fermer();
                  ToastsSigh.afficher(ctx, 'Allergènes enregistrés.', type: TypeToast.succes, annuler: annuler);
                }),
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
      // Le groupe de taxe DGI (Configuration v2, 07/12/2026) : commande absente sans le droit d'éditer.
      if (c.droit.editer) (libelle: 'Groupe de taxe DGI', icone: LucideIcons.receipt, ecran: null, action: () => modaleGroupeTaxe(ctx, c, code)),
      // Finitions du 07/12/2026 : durée, catégorie de la cascade, « Dupliquer » (nouvelle version datée ; commandes absentes sans le droit d'éditer).
      ...gestesFicheActe(ctx, c, a, code),
    ]),
    carteFiche(
        'Identité et tarif en vigueur',
        DescListeSigh([
          ('Code de l’acte', monoTexte(a['code'])),
          ('Groupe de taxe DGI', texteGroupeTaxe(groupeTaxeDuCode(c.magasin, code))),
          ('Code de la prestation', monoTexte(code)),
          ('Libellé', a['libelle']),
          ('Secteur', texteFiche(a['secteur'])),
          ('Famille', texteFiche(a['famille'])),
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
              ColonneMini('Statut', (v) => texteFiche(v['statut'])),
            ],
            lignes: versions,
            vide: 'Aucune version de prix : le tarif est à valider.'),
        tableau: true),
    carteFiche(
        'Utilisation en facturation (${factures.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Facture', (f) => texteFiche(f['numero']), rendu: (f) => monoTexte(f['numero'])),
              ColonneMini('Date', (f) => dateDe(f['date'])),
              ColonneMini('Patient', (f) => texteFiche(f['patient'])),
              ColonneMini('Total', (f) => m(f['montantTTC']), droite: true),
            ],
            lignes: factures.take(25).toList(),
            vide: 'Cet acte n’a jamais été facturé.'),
        tableau: true),
    ...cartesFicheActe(c, a, code),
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
      (libelle: 'Fiche du patient', icone: LucideIcons.user, ecran: 'm1-patient-profil', action: () => ouvrirFiche(c, TypeFiche.patient, p['patientId'], 'm1-patient-profil')),
      (libelle: 'Registre des pièces', icone: LucideIcons.fileText, ecran: 'm1-pieces', action: null),
    ]),
    // L'ANNULATION MOTIVÉE (même geste que le registre : archivage logique, motif obligatoire, annulable). Commande ABSENTE sans le droit d'annuler de cet écran, ou si la pièce est déjà annulée.
    if (p['statut'] == 'archive')
      Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: NoteSigh('Pièce annulée${p['_motifArchivage'] == null ? '' : ' — motif : ${p['_motifArchivage']}'}. Elle reste consultable.', ton: TonSigh.attention, icone: LucideIcons.fileX))
    else if (c.droit.annuler)
      Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Align(
              alignment: Alignment.centerLeft,
              child: BoutonSigh(
                  key: const Key('fiche-piece-annuler'),
                  libelle: 'Annuler la pièce (motif obligatoire)',
                  icone: LucideIcons.fileX,
                  variante: VarianteBouton.secondaire,
                  onPressed: () => annulerAvecMotif(ctx, c.magasin.collection('pieces'), p,
                      titre: 'Annuler cette pièce ?', libelleOk: 'Annuler la pièce', message: 'Annulation logique : la pièce reste consultable et l’opération est annulable.')))),
    carteFiche(
        'La pièce',
        DescListeSigh([
          ('Référence', monoTexte(p['reference'])),
          ('Type', texteFiche(p['libelle'])),
          ('Sigle', texteFiche(p['sigle'])),
          ('Patient', '${texteFiche(p['patient'])} — ${texteFiche(p['patientCode'])}'),
          ('Délivrée le', dateDe(p['dateDelivrance'])),
          ('Praticien signataire', texteFiche(p['medecin'])),
          ('Remise à', texteFiche(p['remisA'], 'L’intéressé(e)')),
          ('Direction émettrice', texteFiche(CertificatsPoste.libelleDirection(p['direction']))),
          ('Montant', p['montant'] == null ? 'non tarifé' : m(p['montant'])),
          ('Couverture', acces.masquerSi('couverture_assurance', texteFiche(p['couverture']))),
          ('Pièce de caisse', texteFiche(p['factureNumero'], 'aucune')),
        ])),
    carteFiche('Mentions portées', acces.peut('notes_consultation') ? Text(texteFiche(p['contenu']), style: const TextStyle(color: JetonsShell.slate700, fontSize: 14, height: 20 / 14)) : const MentionReservee('notes_consultation')),
    carteFiche(
        'Autres pièces de ce patient (${autres.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Référence', (x) => texteFiche(x['reference'])),
              ColonneMini('Pièce', (x) => texteFiche(x['libelle'])),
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
      (libelle: 'Fiche du patient', icone: LucideIcons.user, ecran: 'm1-patient-profil', action: () => ouvrirFiche(c, TypeFiche.patient, r['patientId'], 'm1-patient-profil')),
      (libelle: 'Résultats', icone: LucideIcons.flaskConical, ecran: 'm5-resultats', action: null),
      (libelle: 'Comparatif des antériorités', icone: LucideIcons.chartLine, ecran: 'm5-resultats-comparatif', action: null),
    ]),
    carteFiche(
        'Résultat, valeurs, unités et références',
        peut
            ? detailDemande(r)
            : DescListeSigh([
                ('Référence', monoTexte(r['reference'])),
                ('Analyse', texteFiche(r['analyse'])),
                ('Patient', '${texteFiche(r['patient'])} — ${texteFiche(r['patientCode'])}'),
                ('Résultat', const MentionReservee('resultats_analyses')),
              ])),
    carteFiche(
        'Validation',
        DescListeSigh([
          ('État', statutBadge(r['etatAnalyse'])),
          ('Saisi par', texteFiche(r['saisiPar'])),
          ('Validation technique', '${texteFiche(r['valideTechniquePar'])}${r['valideTechniqueLe'] == null ? '' : ' — ${dateHeureFiche(r['valideTechniqueLe'])}'}'),
          ('Validation biologique', '${texteFiche(r['valideBiologiquePar'])}${r['valideLe'] == null ? '' : ' — ${dateHeureFiche(r['valideLe'])}'}'),
          ('Prescripteur', texteFiche(r['prescripteur'])),
        ])),
    carteFiche(
        'Comparatif : même analyse, même patient (${anterieurs.length})',
        peut
            ? MiniTableauSigh(
                colonnes: [
                  ColonneMini('Date', (x) => dateHeureFiche(x['dateHeure'])),
                  ColonneMini('Référence', (x) => texteFiche(x['reference'])),
                  ColonneMini('Résultat', (x) => texteFiche(x['resultat'])),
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
// Prescripteur / exécutant, analyse du catalogue, compte comptable
// ---------------------------------------------------------------------------------------------------------------------------------------------

Widget corpsAnalyse(BuildContext ctx, ContexteEcran c, Fiche a) {
  final code = '${a['code']}';
  final h = TarifsPoste.lire(c.magasin);
  final prestation = h.tarifs.where((p) => '${p['codeAnalyse']}' == code).firstOrNull;
  final versions = prestation == null ? <Fiche>[] : h.versionsDe('${prestation['code']}').reversed.toList();
  final demandes = trierPar<Fiche>([for (final d in c.magasin.collection('demandesAnalyses').actives) if ('${d['analyseCode']}' == code) d], (d) => d['dateHeure'], descendant: true);
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    barreActions(c, [
      (libelle: 'Tarifs et prix', icone: LucideIcons.tag, ecran: 'cfg-tarifs', action: null),
      (libelle: 'Catalogue des analyses', icone: LucideIcons.flaskConical, ecran: 'm5-catalogue', action: null),
      // Le groupe de taxe DGI (Configuration v2, 07/12/2026), sur la fiche tarifée de l'analyse : commande absente sans le droit d'éditer ou sans fiche tarifée.
      if (c.droit.editer && prestation != null)
        (libelle: 'Groupe de taxe DGI', icone: LucideIcons.receipt, ecran: null, action: () => modaleGroupeTaxe(ctx, c, '${prestation['code']}')),
      // Finitions du 07/12/2026 : paillasse, réactif par test, valeurs de référence par sexe et par âge (nouvelle version datée).
      ...gestesFicheAnalyse(ctx, c, a),
    ]),
    carteFiche(
        'Identité et tarif en vigueur',
        DescListeSigh([
          ('Code', monoTexte(code)),
          ('Groupe de taxe DGI', texteGroupeTaxe(mecefGroupeTaxeDePrestation(prestation))),
          ('Désignation', a['designation']),
          ('Catégorie', texteFiche(a['categorie'])),
          ('Échantillon', texteFiche(a['echantillon'])),
          ('Délai de rendu', texteFiche(a['delai'])),
          ('Tarif en vigueur', a['prix'] == null ? 'à valider' : m(a['prix'])),
        ])),
    carteFiche(
        'Versions du tarif (${versions.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Version', (v) => '${v['version'] ?? ''}', droite: true),
              ColonneMini('En vigueur le', (v) => dateDe(v['dateEffet'])),
              ColonneMini('Non assuré', (v) => v['etatNonAssure'] == 'manquant' ? 'à valider' : m(v['prixNonAssure']), droite: true),
              ColonneMini('Statut', (v) => texteFiche(v['statut'])),
            ],
            lignes: versions,
            vide: 'Aucune version de prix : le tarif est à valider.'),
        tableau: true),
    carteFiche(
        'Demandes de cette analyse (${demandes.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Référence', (d) => texteFiche(d['reference'])),
              ColonneMini('Date', (d) => dateHeureFiche(d['dateHeure'])),
              ColonneMini('Patient', (d) => texteFiche(d['patient'])),
              ColonneMini('État', (d) => '', rendu: (d) => statutBadge(d['etatAnalyse'])),
            ],
            lignes: demandes.take(25).toList(),
            vide: 'Aucune demande.'),
        tableau: true),
    ...cartesFicheAnalyse(ctx, c, a),
    journalFiche(c, [code, a['id'], a['designation']]),
  ]);
}

Widget corpsCompte(BuildContext ctx, ContexteEcran c, Fiche k) {
  final num = '${k['num'] ?? k['numero']}';
  final ecritures = ecrituresExercice(c);
  final s = cpaSoldeCompte(ecritures, num);
  final mouvements = trierPar<Fiche>([for (final e in ecritures) if ('${e['compte']}' == num) e], (e) => e['date'], descendant: true);
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    barreActions(c, [
      (libelle: 'Plan comptable', icone: LucideIcons.bookOpen, ecran: 'm12-plan-comptable', action: null),
      (libelle: 'Grand livre', icone: LucideIcons.bookMarked, ecran: 'm12-grand-livre', action: null),
    ]),
    carteFiche(
        'Compte',
        DescListeSigh([
          ('N° de compte', monoTexte(num)),
          ('Intitulé', k['libelle'] ?? k['intitule']),
          ('Classe', texteFiche(k['classe'])),
          ('Journal usuel', texteFiche(k['journal'])),
          ('Écritures', '${s.nb}'),
          ('Total débit', m(s.debit)),
          ('Total crédit', m(s.credit)),
          ('Solde', m(s.solde)),
        ])),
    carteFiche(
        'Mouvements (${mouvements.length})',
        MiniTableauSigh(
            colonnes: [
              ColonneMini('Date', (e) => dateDe(e['date'])),
              ColonneMini('Pièce', (e) => texteFiche(e['numero'])),
              ColonneMini('Libellé', (e) => texteFiche(e['libelle'])),
              ColonneMini('Débit', (e) => m(e['debit']), droite: true),
              ColonneMini('Crédit', (e) => m(e['credit']), droite: true),
            ],
            lignes: mouvements.take(40).toList(),
            vide: 'Aucun mouvement sur l’exercice.'),
        tableau: true),
    journalFiche(c, [num, k['id']]),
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
    videIndice: 'Les fournisseurs se créent dans le répertoire des fournisseurs, ou s’importent par fichier.',
    jeuImport: 'fournisseurs',
    elements: (c) => trierPar<Fiche>([for (final f in _tous(c, 'factures')) if (f['numero'] != null) f], (f) => f['numero'], descendant: true),
    libelle: (f) => '${f['numero']} — ${texteFiche(f['patient'])} — ${m(f['montantTTC'])}',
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
    libelle: (f) => '${f['reference']} — ${texteFiche(f['fournisseurNom'])}',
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
    videIndice: 'Les compagnies d’assurance se créent dans leur registre, ou s’importent par fichier.',
    jeuImport: 'assureurs',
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
    videIndice: 'Les médicaments et produits viennent du référentiel des produits, ou de son import.',
    jeuImport: 'produits',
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
    collections: const ['tarifs', 'versionsTarif', 'factures', 'caracteristiquesCatalogue', 'audit'],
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
    videIndice: 'Les certificats et attestations sont délivrés depuis le dossier d’un patient ; ils apparaissent ici dès leur délivrance.',
    colonnes: [
      ColonneTableau(cle: 'reference', libelle: 'Référence', texte: (r) => '${r['reference']}'),
      ColonneTableau(cle: 'libelle', libelle: 'Type', texte: (r) => texteFiche(r['libelle'])),
      ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (r) => texteFiche(r['patient'])),
      ColonneTableau(cle: 'dateDelivrance', libelle: 'Délivrée le', texte: (r) => dateDe(r['dateDelivrance'])),
      ColonneTableau(cle: 'statut', libelle: 'Statut', texte: (r) => r['statut'] == 'archive' ? 'Archivé' : 'Actif', rendu: (_, r) => statutBadge(r['statut'] == 'archive' ? 'archive' : 'actif')),
    ],
    elements: (c) => trierPar<Fiche>(_tous(c, 'pieces'), (f) => f['reference'], descendant: true),
    libelle: (f) => '${f['reference']} — ${texteFiche(f['patient'])}',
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
    libelle: (f) => '${f['reference']} — ${texteFiche(f['analyse'])} — ${texteFiche(f['patient'])}',
    corps: corpsResultat);


final DefFiche defPrescripteurFiche = DefFiche(
    type: TypeFiche.prescripteur,
    ecran: 'm14-soignant-fiche',
    titre: 'Fiche prescripteur / exécutant',
    description: 'Un prescripteur ou exécutant de soins : habilitations, secteurs, ordonnances, analyses prescrites et journal.',
    retour: 'm14-soignants',
    libelleRetour: 'Retour à la liste',
    collections: const ['soignants', 'ordonnances', 'demandesAnalyses', 'audit'],
    etiquetteSelecteur: 'Prescripteur',
    elements: (c) => trierPar<Fiche>(_tous(c, 'soignants'), (f) => f['nomComplet']),
    libelle: (f) => '${f['nomComplet']} (${texteFiche(f['poste'])})',
    corps: corpsPrescripteur);

final DefFiche defAnalyseFiche = DefFiche(
    type: TypeFiche.analyse,
    ecran: 'cfg-analyse-fiche',
    titre: 'Fiche analyse',
    description: 'Une analyse du catalogue : code, catégorie, échantillon, tarif en vigueur, versions, demandes et journal.',
    retour: 'cfg-tarifs',
    libelleRetour: 'Retour aux tarifs',
    collections: const ['analyses', 'tarifs', 'versionsTarif', 'demandesAnalyses', 'caracteristiquesCatalogue', 'produits', 'audit'],
    etiquetteSelecteur: 'Analyse',
    elements: (c) => trierPar<Fiche>(TarifsPoste.analyses(c.magasin, aujourdhui: c.aujourdhui), (f) => f['designation']),
    libelle: (f) => '${f['designation']} (${f['code']})',
    corps: corpsAnalyse);

final DefFiche defCompteFiche = DefFiche(
    type: TypeFiche.compte,
    ecran: 'm12-compte-fiche',
    titre: 'Fiche compte comptable',
    description: 'Un compte du plan comptable : intitulé, classe, solde, mouvements de l’exercice et journal.',
    retour: 'm12-plan-comptable',
    libelleRetour: 'Retour au plan comptable',
    collections: const ['comptes', 'ecritures', 'audit'],
    etiquetteSelecteur: 'Compte',
    videIndice: 'Les comptes viennent du plan comptable, ou de son import.',
    jeuImport: 'plan-comptable',
    elements: (c) => trierPar<Fiche>(_tous(c, 'comptes'), (f) => f['num'] ?? f['numero']),
    libelle: (f) => '${f['num'] ?? f['numero']} : ${f['libelle'] ?? f['intitule']}',
    corps: corpsCompte);

/// Les fiches ajoutées : écran → définition.
final Map<String, DefFiche> defsFiches = {
  for (final d in [defFactureFiche, defFactureFournisseurFiche, defFournisseurFiche, defCompagnieFiche, defProduitFiche, defActeFiche, defPieceFiche, defResultatFiche, defPrescripteurFiche, defAnalyseFiche, defCompteFiche]) d.ecran: d,
};
