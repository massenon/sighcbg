import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/service_parametres.dart' show bornesBalanceAgeeAssureur;
import '../../documents/panneau_scan.dart';
import '../../documents/service_fichiers.dart';
import '../../donnees/facture_compagnie_poste.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../pil/filtres_tableau_bord.dart';
import '../pil/liste_filtree.dart' show notifierSansNom;
import 'commun.dart';

/// LE SUIVI DES ASSURANCES (Direction, 06/12/2026) : les briques d'écran partagées par le tableau de bord, la fiche d'une compagnie, les prises en charge, l'historique, les créances, le
/// recouvrement et les relances. Aucune règle ici : tout se décide dans `packages/domaine/lib/src/assurances/ass_suivi.dart` et s'écrit par `donnees/facture_compagnie_poste.dart`.

/// Les LIGNES OUVERTES de toutes les compagnies (`assLignesOuvertes`) : la base de la balance âgée, des alertes et de l'encours.
List<Fiche> lignesOuvertes(ContexteEcran c) => assLignesOuvertes(
    factures: actives(c, 'factures'),
    meres: actives(c, 'facturesMere'),
    assureurs: actives(c, 'assureurs'),
    auj: c.aujourdhui,
    bornes: bornesBalanceAgeeAssureur(c.magasin, c.aujourdhui));

void _refuse(BuildContext ctx, String titre, String? code, String? motif, String? geste) =>
    ToastsSigh.afficher(ctx, '$titre (${code ?? ''}).', type: TypeToast.erreur, detail: '${motif ?? ''} ${geste ?? ''}', duree: const Duration(seconds: 12));

// --- la pièce numérisée (recours, bon) -------------------------------------------------------------------------------------------------------

/// Le type de document sous lequel les pièces des assurances sont rangées au registre des documents comptables numérisés.
const String typeDocumentRecours = 'Pièce de recours d’assurance';
const String typeDocumentBon = 'Bon de prise en charge';

/// La collection des documents numérisés de la clinique (hors dossier patient) : le FICHIER vit dans le dossier des scans de l'installation (chez la mère), la fiche n'en porte que les
/// métadonnées. C'est le mécanisme de numérisation existant du poste (`PanneauScan`, famille des documents comptables).
const String _colDocuments = 'documentsComptables';

/// L'intitulé lisible d'une pièce numérisée.
String intitulePiece(Fiche d) => '${d['type'] ?? 'Document'} — ${d['numeroPiece'] ?? d['id']}';

/// Enregistre la FICHE d'une pièce à numériser (le fichier se dépose ensuite par le panneau de scan). Rend la fiche créée.
Fiche creerPieceNumerisee(ContexteEcran c, {required String type, required String numero, required String tiers, num? montant, String observations = ''}) => c.magasin
    .collection(_colDocuments)
    .inserer({'type': type, 'date': iso(c.aujourdhui), 'numeroPiece': numero, 'natureTiers': 'assureur', 'tiers': tiers, 'montant': montant, 'observations': observations, 'statut': 'actif'}, prefixe: 'DCN')
    .fiche;

/// Le panneau de scan d'une pièce des assurances : déposer / remplacer le fichier (PDF, JPG, PNG), l'APERCEVOIR, le télécharger. Les commandes d'écriture suivent les droits de l'écran.
Widget panneauPiece(ContexteEcran c, Object? documentId, {bool lectureSeule = false, VoidCallback? surChangement}) =>
    PanneauScan(famille: docFamilleComptable, ficheId: documentId, peutDeposer: !lectureSeule && c.droit.editer, peutRetirer: !lectureSeule && c.droit.annuler, surChangement: surChangement);

/// La pièce numérisée [id] porte-t-elle son fichier ?
bool pieceNumerisee(ContexteEcran c, Object? id) {
  final f = id == null ? null : c.magasin.collection(_colDocuments).parId(id);
  return f != null && docNumerise(f);
}

/// Ouvre la pièce numérisée [id] (aperçu du fichier, dépôt s'il manque).
void ouvrirPiece(BuildContext ctx, ContexteEcran c, Object? id, {bool lectureSeule = false}) {
  final f = id == null ? null : c.magasin.collection(_colDocuments).parId(id);
  if (f == null) {
    ToastsSigh.afficher(ctx, 'Cette pièce n’est plus au registre des documents numérisés.', type: TypeToast.attention);
    return;
  }
  afficherTiroir<void>(ctx, titre: intitulePiece(f), sousTitre: '${f['tiers'] ?? ''}', largeurMax: 672, corps: panneauPiece(c, id, lectureSeule: lectureSeule));
}

// --- le règlement global ---------------------------------------------------------------------------------------------------------------------

/// LE RÈGLEMENT GLOBAL d'un virement reçu de [code], réparti sur plusieurs de ses relevés : la répartition est proposée du plus ancien au plus récent, et se corrige relevé par relevé.
void ouvrirReglementGlobal(BuildContext ctx, ContexteEcran c, String code) {
  final releves = assRelevesARegler(actives(c, 'facturesMere'), code);
  final nom = assNomAssureur(code, actives(c, 'assureurs'));
  if (releves.isEmpty) {
    ToastsSigh.afficher(ctx, 'Aucun relevé validé de $nom n’attend de versement.', type: TypeToast.attention);
    return;
  }
  final modes = assModesReglementAssureur;
  final ctl = ControleurFormulaire([
    const ChampDef(nom: 'dateVirement', libelle: 'Date du règlement', type: TypeChamp.date, requis: true),
    ChampDef(nom: 'modeVirement', libelle: 'Mode', type: TypeChamp.select, requis: true, options: [for (final e in modes) OptionChamp(e.code, e.libelle)]),
    const ChampDef(nom: 'referenceVirement', libelle: 'Référence du virement ou du chèque', requis: true),
    const ChampDef(nom: 'montantVirement', libelle: 'Montant reçu, AIB compris (FCFA)', type: TypeChamp.nombre, requis: true),
    const ChampDef(nom: 'aibVirement', libelle: 'Taux d’AIB retenu par la compagnie (%)', type: TypeChamp.nombre, aide: 'Vide : sans retenue. Aucun taux n’est proposé.'),
    const ChampDef.section('Répartition sur les relevés'),
    for (final m in releves)
      ChampDef(nom: 'part_${m['id']}', libelle: '${m['numero']} — reste à recevoir ${money(assResteARecouvrer(m))}', type: TypeChamp.nombre, aide: 'Émis le ${dateDe(m['dateEmission'])}.'),
  ], {
    'dateVirement': iso(c.aujourdhui),
    'modeVirement': modes.isEmpty ? '' : modes.first.code,
  });
  num lu(Object? v) => num.tryParse('${v ?? ''}'.trim().replaceAll(',', '.').replaceAll(RegExp(r'\s'), '')) ?? 0;
  afficherModale<void>(ctx,
      titre: 'Règlement global — $nom',
      sousTitre: '${releves.length} relevé(s) attendent un versement. La somme des parts doit égaler le montant reçu.',
      taille: TailleModale.lg,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('global:repartir'),
                libelle: 'Répartir du plus ancien au plus récent',
                icone: LucideIcons.listOrdered,
                variante: VarianteBouton.secondaire,
                onPressed: () {
                  final r = assRepartirVirement(actives(c, 'facturesMere'), code, lu(ctl['montantVirement']));
                  for (final p in r.parts) {
                    ctl.poser('part_${p.mere['id']}', p.part > 0 ? '${p.part.round()}' : '');
                  }
                  if (r.nonImpute > 0) {
                    ToastsSigh.afficher(ctx, '${money(r.nonImpute)} ne peuvent pas être imputés : le virement dépasse ce que $nom doit sur ses relevés validés.', type: TypeToast.attention);
                  }
                }),
            BoutonSigh(
                key: const Key('global:enregistrer'),
                libelle: 'Enregistrer le règlement',
                icone: LucideIcons.check,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final res = reglerGlobalCompagnie(c.magasin, code,
                      maintenant: c.aujourdhui,
                      date: '${v['dateVirement']}',
                      montant: lu(v['montantVirement']),
                      parts: {for (final m in releves) '${m['id']}': lu(v['part_${m['id']}'])},
                      mode: v['modeVirement'],
                      reference: '${v['referenceVirement'] ?? ''}',
                      aibTaux: '${v['aibVirement'] ?? ''}'.trim().isEmpty ? null : v['aibVirement'],
                      auteur: acteur(c).nom);
                  if (res.refus != null) {
                    _refuse(ctx, 'Règlement global refusé', res.refus!.code, res.refus!.motif, res.refus!.geste);
                    return;
                  }
                  fermer();
                  ToastsSigh.afficher(ctx, 'Règlement de ${money(lu(v['montantVirement']))} réparti sur ${res.fiches.length} relevé(s).',
                      type: TypeToast.succes, detail: [for (final f in res.fiches) '${f['numero']}'].join(', '), annuler: res.annuler, messageAnnulation: 'Règlement global annulé.');
                }),
          ]);
}

// --- l'extrait de compte ---------------------------------------------------------------------------------------------------------------------

/// L'EXTRAIT DE COMPTE d'une compagnie, à la manière d'un grand livre : date, type de pièce, référence, débit, crédit, solde progressif. Exportable (kit) et imprimable.
class ExtraitCompteAssureur extends StatelessWidget {
  const ExtraitCompteAssureur({super.key, required this.code, this.du = '', this.au = ''});
  final String code, du, au;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final nom = assNomAssureur(code, actives(c, 'assureurs'));
    final x = assExtraitCompte(code: code, nom: nom, meres: actives(c, 'facturesMere'), factures: actives(c, 'factures'), du: du, au: au);
    final lignes = [
      if (du.isNotEmpty) {'id': 'initial', 'date': du, 'typeLibelle': 'Solde antérieur', 'reference': '', 'libelle': 'Solde au ${dateDe(du)}', 'debit': 0.0, 'credit': 0.0, 'solde': x.soldeInitial},
      for (var i = 0; i < x.lignes.length; i++) {...x.lignes[i], 'id': 'L$i'},
    ];
    void imprimer() => afficherApercu(
        context,
        pieceM9(c,
            titre: 'Extrait de compte — compagnie d’assurance',
            sousTitre: nom,
            cartouche: [
              ('Compagnie', nom),
              ('Période', '${du.isEmpty ? 'Origine' : dateDe(du)} → ${au.isEmpty ? dateFR(c.aujourdhui) : dateDe(au)}'),
              ('Solde antérieur', money(x.soldeInitial)),
              ('Total débit', money(x.totalDebit)),
              ('Total crédit', money(x.totalCredit)),
              ('Solde', money(x.soldeFinal)),
            ],
            tableaux: [
              TableauEtat(colonnes: [
                ColonneEtat(libelle: 'Date', valeur: (r) => dateDe(r['date'])),
                ColonneEtat(libelle: 'Pièce', valeur: (r) => r['typeLibelle']),
                ColonneEtat(libelle: 'Référence', valeur: (r) => r['reference']),
                ColonneEtat(libelle: 'Libellé', valeur: (r) => r['libelle']),
                ColonneEtat(libelle: 'Débit', droite: true, valeur: (r) => n(r['debit']) != 0 ? m(r['debit']) : '', somme: (r) => n(r['debit'])),
                ColonneEtat(libelle: 'Crédit', droite: true, valeur: (r) => n(r['credit']) != 0 ? m(r['credit']) : '', somme: (r) => n(r['credit'])),
                ColonneEtat(libelle: 'Solde', droite: true, valeur: (r) => m(r['solde'])),
              ], lignes: lignes)
            ],
            signatures: const [Signature('Le Comptable', qualite: PaiQualite.comptable), signDaf]));
    return Column(key: const Key('extrait:compte'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      KpiGrilleSigh(kpis: [
        KpiSigh(libelle: 'Solde antérieur', valeur: money(x.soldeInitial), icone: LucideIcons.history, ton: TonSigh.neutre),
        KpiSigh(libelle: 'Total débit', valeur: money(x.totalDebit), indice: 'relevés et factures', icone: LucideIcons.arrowUpRight, ton: TonSigh.info),
        KpiSigh(libelle: 'Total crédit', valeur: money(x.totalCredit), indice: 'règlements, avoirs, rejets clôturés', icone: LucideIcons.arrowDownLeft, ton: TonSigh.succes),
        KpiSigh(libelle: 'Solde du compte', valeur: money(x.soldeFinal), indice: 'dû par la compagnie', icone: LucideIcons.scale, ton: TonSigh.attention),
      ]),
      const SizedBox(height: 16),
      TableauSigh(
        titre: 'Extrait de compte — $nom',
        lignes: lignes,
        taillePage: 25,
        nomExport: 'extrait-compte-$code',
        messageVide: 'Aucun mouvement sur cette période.',
        actions: [BoutonSigh(libelle: 'Imprimer l’extrait', icone: LucideIcons.printer, taille: TailleBouton.sm, onPressed: imprimer)],
        colonnes: [
          ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, valeur: (r) => r['date'], texte: (r) => dateDe(r['date'])),
          ColonneTableau(cle: 'typeLibelle', libelle: 'Pièce', texte: (r) => '${r['typeLibelle']}', rendu: (_, r) => BadgeSigh('${r['typeLibelle']}', ton: switch ('${r['type']}') { 'reglement' => TonSigh.succes, 'rejet' => TonSigh.danger, 'avoir' => TonSigh.attention, 'releve' => TonSigh.navy, _ => TonSigh.neutre })),
          ColonneTableau(cle: 'reference', libelle: 'Référence', sansCoupure: true, texte: (r) => '${r['reference']}', rendu: (_, r) => monoTexte(r['reference'])),
          const ColonneTableau(cle: 'libelle', libelle: 'Libellé'),
          ColonneTableau(cle: 'debit', libelle: 'Débit', droite: true, texte: (r) => n(r['debit']) != 0 ? m(r['debit']) : ''),
          ColonneTableau(cle: 'credit', libelle: 'Crédit', droite: true, texte: (r) => n(r['credit']) != 0 ? m(r['credit']) : ''),
          ColonneTableau(cle: 'solde', libelle: 'Solde', droite: true, texte: (r) => m(r['solde']), rendu: (_, r) => montantFort(n(r['solde']))),
        ],
      ),
    ]);
  }
}

/// Un tableau de ventilation (par service ou par mois) des prestations assurées.
Widget tableauVentilation(String titre, String axe, String nomExport, List<AssVentilationLigne> lignes) => TableauSigh(
      titre: titre,
      nomExport: nomExport,
      taillePage: 12,
      recherche: false,
      lignes: [for (final l in lignes) {'id': l.cle, 'axe': l.libelle, 'nb': l.nb, 'montant': l.montant, 'partAssurance': l.partAssurance, 'partPatient': l.partPatient}],
      colonnes: [
        ColonneTableau(cle: 'axe', libelle: axe),
        const ColonneTableau(cle: 'nb', libelle: 'Factures', droite: true),
        ColonneTableau(cle: 'montant', libelle: 'Total facturé', droite: true, texte: (r) => m(r['montant'])),
        ColonneTableau(cle: 'partAssurance', libelle: 'Part assureur', droite: true, texte: (r) => m(r['partAssurance']), rendu: (_, r) => montantFort(n(r['partAssurance']))),
        ColonneTableau(cle: 'partPatient', libelle: 'Part assuré', droite: true, texte: (r) => m(r['partPatient'])),
      ],
    );

// --- les bons de prise en charge -------------------------------------------------------------------------------------------------------------

TonSigh _tonBon(String s) => switch (s) { 'validee' => TonSigh.succes, 'refusee' => TonSigh.danger, 'facturee' => TonSigh.navy, _ => TonSigh.attention };

/// LES BONS ET ACCORDS PRÉALABLES : le registre des bons (n° de bon, patient, passage ou séjour, validité, montant estimé, taux validé, scan, statut), leur saisie et la réponse de la compagnie.
class SectionBons extends StatelessWidget {
  const SectionBons({super.key});

  List<ChampDef> _champs(ContexteEcran c) {
    final assureurs = actives(c, 'assureurs');
    final assures = assAssures(actives(c, 'patients'));
    return [
      const ChampDef(nom: 'numeroBon', libelle: 'N° de bon / d’accord préalable', requis: true),
      ChampDef(nom: 'assureurBon', libelle: 'Compagnie', type: TypeChamp.select, requis: true, sansPreselection: true, options: [for (final a in assureurs) OptionChamp('${a['code']}', '${a['nom']}')]),
      ChampDef(
          nom: 'patientBon',
          libelle: 'Patient pris en charge',
          type: TypeChamp.select,
          requis: true,
          sansPreselection: true,
          col: ColChamp.plein,
          options: [for (final p in assures) OptionChamp('${p['id']}', '${p['nom']} ${p['prenom']} — ${p['code']}')]),
      const ChampDef(nom: 'objetBon', libelle: 'Passage ou séjour concerné', col: ColChamp.plein, indicatif: 'ex. hospitalisation du 12 au 15, consultation spécialisée'),
      const ChampDef(nom: 'validiteDu', libelle: 'Valide du', type: TypeChamp.date),
      const ChampDef(nom: 'validiteAu', libelle: 'Valide jusqu’au', type: TypeChamp.date),
      const ChampDef(nom: 'montantEstime', libelle: 'Montant estimé (FCFA)', type: TypeChamp.nombre, aide: 'Facultatif. Aucun montant n’est proposé.'),
      const ChampDef(nom: 'tauxValide', libelle: 'Taux validé par la compagnie (%)', type: TypeChamp.nombre, aide: 'Vide tant que la compagnie n’a pas répondu.'),
      const ChampDef(nom: 'observationsBon', libelle: 'Observations', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
    ];
  }

  /// Enregistrer (ou corriger : [avant]) un bon ; aussi « Nouvelle demande » et « Renouveler » de l'écran « Accords préalables » (lot 2 des écrans, 08/12/2026 : même registre,
  /// même règle). [proposition] : la saisie proposée d'un renouvellement (`apSaisieRenouvellement`), qui garde `renouvelleDe`.
  void saisir(BuildContext ctx, ContexteEcran c, [Fiche? avant, Fiche? proposition]) {
    final col = c.magasin.collection(assColBons);
    final base = avant ?? proposition;
    final ctl = ControleurFormulaire(_champs(c), {
      'numeroBon': '${avant?['numeroBon'] ?? ''}',
      'assureurBon': '${base?['assureur'] ?? ''}',
      'patientBon': '${base?['patientId'] ?? ''}',
      'objetBon': '${base?['objet'] ?? ''}',
      'validiteDu': '${avant?['validiteDu'] ?? ''}',
      'validiteAu': '${avant?['validiteAu'] ?? ''}',
      'montantEstime': avant?['montantEstime'] == null ? '' : '${avant!['montantEstime']}',
      'tauxValide': avant?['tauxValide'] == null ? '' : '${avant!['tauxValide']}',
      'observationsBon': '${avant?['observations'] ?? ''}',
    });
    afficherModale<void>(ctx,
        titre: avant == null ? 'Nouveau bon de prise en charge' : 'Corriger le bon ${avant['numeroBon']}',
        sousTitre: 'Le bon naît « en attente d’accord » ; la réponse de la compagnie se saisit ensuite. Le scan du bon se dépose depuis sa fiche.',
        taille: TailleModale.lg,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('bon:enregistrer'),
                  libelle: 'Enregistrer le bon',
                  icone: LucideIcons.save,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final p = actives(c, 'patients').where((x) => '${x['id']}' == '${v['patientBon']}').firstOrNull;
                    final r = assBonEnregistrer({
                      'numeroBon': v['numeroBon'],
                      'assureur': v['assureurBon'],
                      'assureurNom': assNomAssureur('${v['assureurBon']}', actives(c, 'assureurs')),
                      'patientId': p?['id'],
                      'patient': p == null ? '' : '${p['nom']} ${p['prenom']}',
                      'patientCode': p?['code'],
                      'objet': v['objetBon'],
                      'validiteDu': v['validiteDu'],
                      'validiteAu': v['validiteAu'],
                      'montantEstime': v['montantEstime'],
                      'tauxValide': v['tauxValide'],
                      'documentId': avant?['documentId'],
                      'observations': v['observationsBon'],
                    }, existants: col.toutes, avant: avant, auteur: acteur(c).nom, date: iso(c.aujourdhui));
                    if (r.refus != null) {
                      _refuse(ctx, 'Bon refusé', r.refus!.code, r.refus!.motif, r.refus!.geste);
                      return;
                    }
                    final donnees = {...r.donnees!, if ('${proposition?['renouvelleDe'] ?? ''}'.isNotEmpty) 'renouvelleDe': proposition!['renouvelleDe']};
                    final ins = avant == null ? col.inserer(donnees, prefixe: 'BPC') : null;
                    final annuler = ins != null ? ins.annuler : col.mettreAJour(avant!['id'], donnees);
                    // E8 (lot 2 des écrans) : une demande d'accord en attente avise le Responsable Assurance par le NOMBRE seul.
                    if (ins != null) {
                      notifierSansNom(c,
                          type: 'accord_prealable_en_attente',
                          poste: 'geste:$gesteAccordPrealableDecider',
                          singulier: 'accord préalable en attente',
                          pluriel: 'accords préalables en attente',
                          reference: '${ins.fiche['id']}',
                          ecran: 'm9-accords-prealables',
                          fiche: ins.fiche);
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Bon ${r.donnees!['numeroBon']} enregistré.', type: TypeToast.succes, annuler: annuler);
                  }),
            ]);
  }

  /// Enregistrer la réponse de la compagnie (geste réservé « accorder ou refuser un accord préalable », lot 2 des écrans, 08/12/2026).
  void decider(BuildContext ctx, ContexteEcran c, Fiche b, String decision) {
    final ctl = ControleurFormulaire([
      if (decision == 'validee') const ChampDef(nom: 'tauxDecide', libelle: 'Taux validé par la compagnie (%)', type: TypeChamp.nombre, aide: 'Facultatif : le taux que la compagnie confirme sur ce bon.'),
      ChampDef(nom: 'motifDecision', libelle: decision == 'refusee' ? 'Motif du refus' : 'Référence ou précision de l’accord', requis: decision == 'refusee', col: ColChamp.plein),
    ], {
      'tauxDecide': b['tauxValide'] == null ? '' : '${b['tauxValide']}'
    });
    afficherModale<void>(ctx,
        titre: decision == 'validee' ? 'Bon ${b['numeroBon']} : accord de la compagnie' : 'Bon ${b['numeroBon']} : refus de la compagnie',
        sousTitre: '${b['patient']} — ${b['assureurNom'] ?? b['assureur']}. Une décision ne se prend qu’une fois.',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('bon:decider'),
                  libelle: decision == 'validee' ? 'Marquer validée' : 'Marquer refusée',
                  icone: decision == 'validee' ? LucideIcons.check : LucideIcons.x,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final r = assBonDecider(b, decision, auteur: acteur(c).nom, date: iso(c.aujourdhui), motif: '${v['motifDecision'] ?? ''}', tauxValide: v['tauxDecide']);
                    if (r.refus != null) {
                      _refuse(ctx, 'Décision refusée', r.refus!.code, r.refus!.motif, r.refus!.geste);
                      return;
                    }
                    final annuler = c.magasin.collection(assColBons).mettreAJour(b['id'], r.donnees!);
                    fermer();
                    ToastsSigh.afficher(ctx, 'Bon ${b['numeroBon']} : ${assLibelleStatutBon(decision).toLowerCase()}.', type: TypeToast.succes, annuler: annuler);
                  }),
            ]);
  }

  void fiche(BuildContext ctx, ContexteEcran c, Fiche b) {
    final col = c.magasin.collection(assColBons);
    afficherTiroir<void>(ctx,
        titre: 'Bon ${b['numeroBon']}',
        sousTitre: '${b['patient']} — ${b['assureurNom'] ?? b['assureur']}',
        largeurMax: 672,
        corps: ListenableBuilder(
            listenable: Listenable.merge([col, c.magasin.collection('factures')]),
            builder: (cx, _) {
              final f = col.parId(b['id']) ?? b;
              final factures = assFacturesDuBon(f, actives(c, 'factures'));
              final statut = assStatutBon(f, actives(c, 'factures'));
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DescListeSigh([
                  ('N° de bon', monoTexte(f['numeroBon'], poids: FontWeight.w600)),
                  ('Statut', BadgeSigh(assLibelleStatutBon(statut), ton: _tonBon(statut))),
                  ('Compagnie', '${f['assureurNom'] ?? f['assureur']}'),
                  ('Patient', '${f['patient']}${'${f['patientCode'] ?? ''}'.isEmpty ? '' : ' (${f['patientCode']})'}'),
                  ('Passage ou séjour', '${f['objet'] ?? ''}'.isEmpty ? '—' : '${f['objet']}'),
                  ('Validité', '${f['validiteDu'] == null ? '—' : dateDe(f['validiteDu'])} → ${f['validiteAu'] == null ? '—' : dateDe(f['validiteAu'])}'),
                  ('Montant estimé', f['montantEstime'] == null ? 'Non renseigné' : money(f['montantEstime'])),
                  ('Taux validé', f['tauxValide'] == null ? 'Non renseigné' : '${f['tauxValide']} %'),
                  if ('${f['decideLe'] ?? ''}'.isNotEmpty) ('Décision', '${dateDe(f['decideLe'])} par ${f['decidePar']}${'${f['motifDecision'] ?? ''}'.isEmpty ? '' : ' — ${f['motifDecision']}'}'),
                  ('Enregistré', '${f['creeLe'] == null ? '—' : dateDe(f['creeLe'])} par ${f['creePar'] ?? '—'}'),
                  ('Observations', '${f['observations'] ?? ''}'.isEmpty ? '—' : '${f['observations']}'),
                ]),
                const SizedBox(height: 16),
                CarteSigh(
                    titre: 'Factures qui portent ce bon',
                    child: factures.isEmpty
                        ? const VideSigh('Aucune facture ne porte encore ce numéro de bon.', icone: LucideIcons.receipt)
                        : MiniTableauSigh(colonnes: [
                            ColonneMini('N°', (x) => '${x['numero']}', rendu: (x) => monoTexte(x['numero'])),
                            ColonneMini('Date', (x) => dateDe(x['date'])),
                            ColonneMini('Total', (x) => m(x['montantTTC']), droite: true),
                            ColonneMini('Part assureur', (x) => m(x['partAssurance']), droite: true),
                          ], lignes: factures)),
                const SizedBox(height: 16),
                CarteSigh(
                    titre: 'Scan du bon',
                    child: f['documentId'] != null
                        ? panneauPiece(c, f['documentId'])
                        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const NoteSigh('Aucun scan n’est rattaché à ce bon.', icone: LucideIcons.scanLine),
                            if (c.droit.editer) ...[
                              const SizedBox(height: 8),
                              BoutonSigh(
                                  key: const Key('bon:numeriser'),
                                  libelle: 'Numériser le bon',
                                  icone: LucideIcons.scanLine,
                                  variante: VarianteBouton.secondaire,
                                  onPressed: () {
                                    final d = creerPieceNumerisee(c, type: typeDocumentBon, numero: '${f['numeroBon']}', tiers: '${f['assureurNom'] ?? f['assureur']}', montant: f['montantEstime'] as num?, observations: '${f['patient']}');
                                    col.mettreAJour(f['id'], {'documentId': d['id']});
                                  }),
                            ],
                          ])),
              ]);
            }));
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection(assColBons);
    return ListenableBuilder(
        listenable: Listenable.merge([col, c.magasin.collection('factures'), c.magasin.collection('assureurs')]),
        builder: (context, _) {
          final factures = actives(c, 'factures');
          final rows = [for (final b in col.actives) {...b, 'statutLu': assStatutBon(b, factures)}];
          return TableauSigh(
            key: const Key('bons:tableau'),
            archivage: ArchivageLot(collection: col, droit: c.droit.annuler, entite: 'bon'),
            titre: 'Bons et accords préalables',
            lignes: rows,
            taillePage: 10,
            nomExport: 'bons-prise-en-charge',
            triInitial: 'creeLe',
            sensInitial: 'desc',
            proposerImport: false,
            messageVide: 'Aucun bon de prise en charge enregistré.',
            indiceVide: 'Enregistrer le bon ou l’accord préalable délivré par la compagnie : il suit ensuite son circuit (en attente, validée, refusée, facturée).',
            alClicLigne: (b) => fiche(context, c, b),
            actions: [
              if (c.droit.editer) BoutonSigh(key: const Key('bon:nouveau'), libelle: 'Nouveau bon', icone: LucideIcons.plus, taille: TailleBouton.sm, onPressed: () => saisir(context, c)),
            ],
            filtres: [
              FiltreTableau(nom: 'statutLu', libelle: 'Statut', options: [for (final s in assStatutsBon) OptionChamp(s.$1, s.$2)]),
              FiltreTableau(nom: 'assureur', libelle: 'Compagnie', options: [for (final a in actives(c, 'assureurs')) OptionChamp('${a['code']}', '${a['nom']}')]),
              tbFiltrePeriode('creeLe', () => c.aujourdhui),
            ],
            colonnes: [
              ColonneTableau(cle: 'numeroBon', libelle: 'N° de bon', sansCoupure: true, texte: (b) => '${b['numeroBon']}', rendu: (_, b) => monoTexte(b['numeroBon'], poids: FontWeight.w600)),
              ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (b) => '${b['patient']} ${b['patientCode'] ?? ''}'),
              ColonneTableau(cle: 'assureur', libelle: 'Compagnie', texte: (b) => '${b['assureurNom'] ?? b['assureur']}', rendu: (_, b) => BadgeSigh('${b['assureur']}', ton: TonSigh.navy)),
              ColonneTableau(cle: 'objet', libelle: 'Passage / séjour', texte: (b) => '${b['objet'] ?? ''}'),
              ColonneTableau(cle: 'validiteAu', libelle: 'Validité', texte: (b) => '${b['validiteDu'] == null ? '—' : dateDe(b['validiteDu'])} → ${b['validiteAu'] == null ? '—' : dateDe(b['validiteAu'])}'),
              ColonneTableau(cle: 'montantEstime', libelle: 'Montant estimé', droite: true, texte: (b) => b['montantEstime'] == null ? '—' : m(b['montantEstime'])),
              ColonneTableau(cle: 'tauxValide', libelle: 'Taux validé', droite: true, texte: (b) => b['tauxValide'] == null ? '—' : '${b['tauxValide']} %'),
              ColonneTableau(cle: 'scan', libelle: 'Scan', texte: (b) => pieceNumerisee(c, b['documentId']) ? 'Oui' : 'Non', rendu: (_, b) => pieceNumerisee(c, b['documentId']) ? const BadgeSigh('Numérisé', ton: TonSigh.succes) : tiret()),
              ColonneTableau(cle: 'statutLu', libelle: 'Statut', texte: (b) => assLibelleStatutBon(b['statutLu']), rendu: (_, b) => BadgeSigh(assLibelleStatutBon(b['statutLu']), ton: _tonBon('${b['statutLu']}'))),
            ],
            actionsLigne: (ctx, b) => [
              BoutonIcone(icone: LucideIcons.eye, libelle: 'Fiche du bon', onPressed: () => fiche(ctx, c, b)),
              // Accorder ou refuser : geste réservé (lot 2 des écrans, 08/12/2026 ; VD-05 : le Responsable Assurance, et l'administrateur) ; absent sans lui.
              if (gestePeutEcran(c, gesteAccordPrealableDecider) && b['statutLu'] == 'en_attente') ...[
                BoutonIcone(icone: LucideIcons.check, libelle: 'Accord de la compagnie', onPressed: () => decider(ctx, c, b, 'validee')),
                BoutonIcone(icone: LucideIcons.x, libelle: 'Refus de la compagnie', onPressed: () => decider(ctx, c, b, 'refusee')),
              ],
              if (c.droit.editer && b['statutLu'] == 'en_attente')
                BoutonIcone(icone: LucideIcons.pencil, libelle: 'Corriger le bon', onPressed: () => saisir(ctx, c, col.parId(b['id']))),
              if (c.droit.annuler)
                BoutonIcone(
                    icone: LucideIcons.archive,
                    libelle: 'Archiver',
                    onPressed: () {
                      final annuler = col.archiver(b['id']);
                      ToastsSigh.afficher(ctx, 'Bon archivé.', type: TypeToast.succes, annuler: annuler);
                    }),
            ],
          );
        });
  }
}

// --- les relances : la file et le journal ------------------------------------------------------------------------------------------------------

/// LA FILE DES RELANCES : les relevés échus non soldés, le niveau du prochain courrier, la dernière action. [surCourrier] établit le courrier du niveau proposé (relevé joint) ; [surAction]
/// consigne un appel ou une promesse de paiement.
class FileRelances extends StatelessWidget {
  const FileRelances({super.key, required this.surCourrier, required this.surAction});
  final void Function(BuildContext ctx, Fiche entree) surCourrier;
  final void Function(BuildContext ctx, Fiche entree, String genre) surAction;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    // F7 (VD-11, 09/12/2026) : les délais des relances (30 / 60 / 90 jours après le dépôt) sont des paramètres datés, lus ici.
    final file = assFileRelances(
        meres: actives(c, 'facturesMere'),
        assureurs: actives(c, 'assureurs'),
        relances: actives(c, 'relances'),
        auj: c.aujourdhui,
        bornesRelance: assBornesRelanceA(c.magasin.collection(parCollectionParametres).actives, parametreDateIso(c.aujourdhui)));
    return TableauSigh(
      key: const Key('relances:file'),
      titre: 'File des relances — relevés échus non soldés',
      lignes: file,
      taillePage: 10,
      nomExport: 'file-relances',
      proposerImport: false,
      // LE FILTRE « PÉRIODE » DES RELANCES (Direction, 06/12/2026, raccordé le 07/12/2026) : joué sur l'échéance du relevé ; l'export de la file le suit, comme celui du registre.
      filtres: [tbFiltrePeriode('echeance', () => c.aujourdhui)],
      messageVide: 'Aucun relevé échu ne reste à solder.',
      indiceVide: 'Un relevé entre dans la file quand son échéance est passée (dépôt, à défaut émission, plus le délai de paiement contractuel de la compagnie) et qu’il reste dû.',
      colonnes: [
        ColonneTableau(cle: 'numero', libelle: 'Relevé', sansCoupure: true, texte: (r) => '${r['numero']}', rendu: (_, r) => monoTexte(r['numero'], poids: FontWeight.w600)),
        const ColonneTableau(cle: 'compagnie', libelle: 'Compagnie'),
        ColonneTableau(cle: 'echeance', libelle: 'Échéance', sansCoupure: true, valeur: (r) => r['echeance'], texte: (r) => dateDe(r['echeance'])),
        ColonneTableau(cle: 'retard', libelle: 'Retard', droite: true, texte: (r) => '${r['retard']} j'),
        ColonneTableau(cle: 'reste', libelle: 'Reste dû', droite: true, texte: (r) => m(r['reste']), rendu: (_, r) => montantFort(n(r['reste']))),
        ColonneTableau(cle: 'nbCourriers', libelle: 'Courriers envoyés', droite: true, texte: (r) => '${r['nbCourriers']}'),
        // F7 : la relance DUE à ce jour selon les délais réglés (30 / 60 / 90 jours après le dépôt), signalée quand le courrier manque.
        ColonneTableau(
            cle: 'niveauDu',
            libelle: 'Relance due',
            texte: (r) => '${r['niveauDu']}'.isEmpty ? '—' : '${r['niveauDu']}',
            rendu: (_, r) => '${r['niveauDu']}'.isEmpty
                ? const Text('—')
                : BadgeSigh('${r['niveauDu']}', ton: r['relanceDue'] == true ? TonSigh.danger : TonSigh.neutre)),
        ColonneTableau(cle: 'niveauProchain', libelle: 'Prochain courrier', texte: (r) => '${r['niveauProchain']}', rendu: (_, r) => BadgeSigh('${r['niveauProchain']}', ton: (r['rangProchain'] as int) >= 3 ? TonSigh.danger : ((r['rangProchain'] as int) == 2 ? TonSigh.attention : TonSigh.info))),
        ColonneTableau(cle: 'derniereAction', libelle: 'Dernière action', texte: (r) => '${r['derniereAction']}'.isEmpty ? '—' : '${r['derniereAction']}'),
        ColonneTableau(cle: 'promesse', libelle: 'Promesse en cours', texte: (r) => '${r['promesse']}'.isEmpty ? '—' : '${r['promesse']}'),
        ColonneTableau(cle: 'dateSuivi', libelle: 'Suivi prévu', texte: (r) => '${r['dateSuivi']}'.isEmpty ? '—' : dateDe(r['dateSuivi'])),
      ],
      actionsLigne: (ctx, r) => [
        if (c.droit.editer) ...[
          BoutonIcone(icone: LucideIcons.send, libelle: 'Établir le courrier (${r['niveauProchain']})', onPressed: () => surCourrier(ctx, r)),
          BoutonIcone(icone: LucideIcons.phone, libelle: 'Consigner un appel', onPressed: () => surAction(ctx, r, 'appel')),
          BoutonIcone(icone: LucideIcons.handshake, libelle: 'Consigner une promesse de paiement', onPressed: () => surAction(ctx, r, 'promesse')),
        ],
      ],
    );
  }
}

/// Consigner un APPEL ou une PROMESSE DE PAIEMENT au journal des relances ([entree] : la ligne de la file, ou `null` pour une action sans relevé).
void ouvrirActionRelance(BuildContext ctx, ContexteEcran c, String genre, {Fiche? entree}) {
  final assureurs = actives(c, 'assureurs');
  final ctl = ControleurFormulaire([
    ChampDef(nom: 'assureurAction', libelle: 'Compagnie', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [for (final a in assureurs) OptionChamp('${a['code']}', '${a['nom']}')]),
    const ChampDef(nom: 'dateAction', libelle: 'Date', type: TypeChamp.date, requis: true),
    if (genre == 'promesse') ...const [
      ChampDef(nom: 'datePromesse', libelle: 'Date de paiement promise', type: TypeChamp.date, requis: true),
      ChampDef(nom: 'montantPromis', libelle: 'Montant promis (FCFA)', type: TypeChamp.nombre, requis: true),
    ],
    const ChampDef(nom: 'dateSuivi', libelle: 'Date de suivi', type: TypeChamp.date, aide: 'Le jour où reprendre ce dossier ; il paraît alors dans « À suivre ».'),
    const ChampDef(nom: 'chargeSuivi', libelle: 'Chargé du suivi'),
    ChampDef(nom: 'compteRendu', libelle: genre == 'appel' ? 'Compte rendu de l’appel' : 'Précisions', type: TypeChamp.textarea, lignes: 3, col: ColChamp.plein, requis: genre == 'appel'),
  ], {
    'assureurAction': '${entree?['compagnieCode'] ?? (assureurs.isEmpty ? '' : assureurs.first['code'])}',
    'dateAction': iso(c.aujourdhui),
    'chargeSuivi': acteur(c).nom,
    if (genre == 'promesse' && entree != null) 'montantPromis': '${n(entree['reste']).round()}',
  });
  afficherModale<void>(ctx,
      titre: genre == 'appel' ? 'Consigner un appel' : 'Consigner une promesse de paiement',
      sousTitre: entree == null ? 'Action de relance sans relevé désigné.' : 'Relevé ${entree['numero']} — ${entree['compagnie']} : ${money(entree['reste'])} restent dus.',
      taille: TailleModale.lg,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('relance:action-enregistrer'),
                libelle: 'Consigner au journal',
                icone: LucideIcons.save,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final col = c.magasin.collection('relances');
                  final r = assActionRelance({
                    'genre': genre,
                    'assureur': v['assureurAction'],
                    'assureurNom': assNomAssureur('${v['assureurAction']}', assureurs),
                    'date': v['dateAction'],
                    'mereId': entree?['mereId'],
                    'mereNumero': entree?['numero'],
                    'periode': entree == null ? '' : 'Relevé ${entree['numero']}',
                    'montant': entree?['reste'],
                    'datePromesse': v['datePromesse'],
                    'montantPromis': v['montantPromis'],
                    'dateSuivi': v['dateSuivi'],
                    'charge': v['chargeSuivi'],
                    'observations': v['compteRendu'],
                  }, auteur: acteur(c).nom);
                  if (r.refus != null) {
                    _refuse(ctx, 'Action refusée', r.refus!.code, r.refus!.motif, r.refus!.geste);
                    return;
                  }
                  final x = col.inserer({...r.donnees!, 'reference': assReferenceRelance(col.toutes)}, prefixe: 'REL');
                  fermer();
                  ToastsSigh.afficher(ctx, '${assLibelleGenreRelance(genre)} consigné(e) au journal des relances.', type: TypeToast.succes, annuler: x.annuler);
                }),
          ]);
}

/// Les lignes du RELEVÉ JOINT à un courrier de relance : le bordereau par patient et par passage, avec ce qui a été accordé et ce qui reste contesté.
TableauEtat tableauReleveJoint(ContexteEcran c, Fiche mere) => TableauEtat(colonnes: [
      ColonneEtat(libelle: 'Date des soins', valeur: (x) => '${x['date'] ?? ''}'.isEmpty ? '' : dateDe(x['date'])),
      ColonneEtat(libelle: 'Patient', valeur: (x) => x['patientNom']),
      ColonneEtat(libelle: 'Facture', valeur: (x) => x['factureNumero']),
      ColonneEtat(libelle: 'Bon', valeur: (x) => x['bonPriseEnCharge'] ?? ''),
      ColonneEtat(libelle: 'Net assurance', droite: true, valeur: (x) => m(x['net']), somme: (x) => n(x['net'])),
      ColonneEtat(libelle: 'Rejeté', droite: true, valeur: (x) => n(x['rejete']) > 0 ? m(x['rejete']) : '', somme: (x) => n(x['rejete'])),
    ], lignes: assLettrageLignes(mere, actives(c, 'factures')), libelleTotal: 'TOTAL DU RELEVÉ');
