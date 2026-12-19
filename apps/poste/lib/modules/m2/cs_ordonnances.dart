import '../fiches/blocs_fiche.dart' show ouvrirFiche;
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/donnees_navigation.dart';
import '../../core/jetons_shell.dart';
import '../../impression/apercu.dart' show afficherApercu, telechargerPdf;
import '../../donnees/magasin.dart';
import '../../donnees/tarifs_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'cs_commun.dart';
import 'cs_dossiers.dart' show chaineParcours;
import 'cs_fiche.dart' show EditeurMedicamentsCs, EditeurMedicamentsCsState;
import 'cs_modale.dart';

const _plein = ColChamp.plein;

List<Fiche> _lignes(Object? v) => [
      for (final x in (v as List? ?? const [])) (x as Map).cast<String, Object?>()
    ];

/// `m2-ordonnances` — « Ordonnances » : les prescriptions émises, le suivi de leur dispensation en pharmacie et leur réédition. Prescrire engage
/// quatre services d'un seul geste : la demande d'analyse part au laboratoire, les médicaments sont annoncés à la pharmacie, la facture attend à
/// la caisse. Rien n'est délivré ni prélevé avant l'encaissement. RG-02 — médicaments au prix d'achat, sans marge.
class EcranOrdonnances extends StatelessWidget with EcranMaquette {
  const EcranOrdonnances({super.key});

  @override
  String get titre => 'Ordonnances';

  @override
  String get description =>
      'Prescriptions émises, suivi de leur dispensation en pharmacie et réédition.';

  @override
  String get regle =>
      'Prescrire engage quatre services d’un seul geste : la demande d’analyse part au laboratoire, les médicaments sont annoncés à la pharmacie, la facture attend à la caisse. Rien n’est délivré ni prélevé avant l’encaissement. Médicaments au prix d’achat, sans marge.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.maybeOf(context);
    if (c == null) return const [];
    return [
      BoutonSigh(
          libelle: 'File d’attente caisse',
          icone: LucideIcons.coins,
          taille: TailleBouton.sm,
          variante: VarianteBouton.secondaire,
          onPressed: () => c.aller('m8-caisse')),
      BoutonSigh(
          libelle: 'Demandes d’analyses',
          icone: LucideIcons.flaskConical,
          taille: TailleBouton.sm,
          variante: VarianteBouton.secondaire,
          onPressed: () => c.aller('m5-demandes')),
      if (c.droit.editer)
        BoutonSigh(
            libelle: 'Nouvelle ordonnance',
            icone: LucideIcons.filePlus,
            taille: TailleBouton.sm,
            onPressed: () => _nouvelle(c)),
    ];
  }

  static void _nouvelle(ContexteEcran c) {
    CsNav.retour = 'm2-ordonnances';
    c.aller('m2-ordonnance-nouvelle');
  }

  @override
  Widget build(BuildContext context) => GardeSensible(categorie: 'notes_consultation', enfant: Builder(builder: _corps));

  Widget _corps(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('ordonnances');
    // L'état de DÉLIVRANCE est LU des lignes servies par la pharmacie (`etatDispensation`, la règle de la dispensation), jamais saisi ici.
    return ListenableBuilder(
        listenable: col,
        builder: (ctx, _) => _Registre(c: c, ecran: ctx, rows: [for (final r in col.actives) {...r, 'etatDelivrance': etatDispensation(r)}]));
  }
}

/// E1559 : les prescriptions reçues d'un téléphone que le poste n'a PAS pu transcrire. Elles ne se perdent pas en silence : chacune est nommée (code, motif,
/// geste) jusqu'à ce qu'on la reprenne depuis un poste. Le bloc n'existe que s'il y en a. Texte PROPOSÉ, à valider (docs/architecture/TEXTES-A-VALIDER-MOBILE.md).
class _PiecesMobileRefusees extends StatelessWidget {
  const _PiecesMobileRefusees(this.col);
  final CollectionMagasin col;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: col,
      builder: (_, __) {
        final refusees = [for (final p in col.actives) if (p['etat'] == 'refusee') p];
        if (refusees.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: NoteSigh(
              '${refusees.length} prescription(s) reçue(s) d’un téléphone n’ont pas pu être transcrites :\n'
              '${[for (final p in refusees.take(5)) '${p['patient'] ?? p['patientCode']} (${p['prescripteur'] ?? ''}) : ${p['motif']} À faire : ${p['geste']} [${p['code']}]'].join('\n')}'
              '${refusees.length > 5 ? '\net ${refusees.length - 5} autre(s).' : ''}\n(Texte proposé, à valider.)',
              ton: TonSigh.attention,
              icone: LucideIcons.triangleAlert),
        );
      });
}

class _Registre extends StatelessWidget {
  const _Registre({required this.c, required this.ecran, required this.rows});
  final ContexteEcran c;
  final BuildContext ecran;
  final List<Fiche> rows;

  void _suivre(Fiche r) {
    final m = c.magasin;
    final facture = vrai(r['factureId']) ? m.collection('factures').parId(r['factureId']) : null;
    final demandes = [
      for (final d in m.collection('demandesAnalyses').toutes)
        if (d['ordonnanceId'] == r['id']) d
    ];
    final mouvements = [
      for (final d in m.collection('mouvements').toutes)
        if (d['ordonnanceId'] == r['id']) d
    ];
    final meds = _lignes(r['medicaments']);
    final ana = _lignes(r['analyses']);
    final act = _lignes(r['actes']);
    final etapes = <(String, String, String, TonSigh)>[
      (
        'Prescription établie',
        'Par ${r['medecin']} — ${money(r['montant'], avecDevise: false)}',
        texteDateCs(r['date']),
        TonSigh.succes
      ),
      if (demandes.isNotEmpty)
        (
          '${demandes.length} demande(s) d’analyse créée(s) d’office',
          'Transmises au laboratoire — module M5',
          texteDateCs(r['date']),
          TonSigh.info
        ),
      if (r['statutPaiement'] != 'sans_objet')
      (
        r['statutPaiement'] == 'soldee'
            ? 'Encaissement validé par la caisse'
            : 'En attente d’encaissement',
        facture != null
            ? '${facture['numero']} — ${money(facture['partPatient'], avecDevise: false)} à la charge du patient'
            : '—',
        r['statutPaiement'] == 'soldee' ? texteDateCs(r['date']) : '—',
        r['statutPaiement'] == 'soldee' ? TonSigh.succes : TonSigh.attention
      ),
      if (r['statutDispensation'] != 'sans_objet')
        (
          r['statutDispensation'] == 'servie'
              ? 'Médicaments délivrés'
              : (r['statutDispensation'] == 'partielle' ? 'Médicaments partiellement délivrés' : 'Délivrance en attente'),
          r['statutDispensation'] == 'servie' || r['statutDispensation'] == 'partielle'
              ? '${mouvements.length} sortie(s) de stock — justificatif ${r['numero']}'
                  '${r['statutDispensation'] == 'partielle' ? ' ; chaque ligne réglée se délivre, les autres restent en attente' : ''}'
              : 'La pharmacie ne sert que les lignes réglées à la caisse',
          vrai(r['dispenseLe']) ? texteDateCs(r['dispenseLe']) : '—',
          r['statutDispensation'] == 'servie' ? TonSigh.succes : TonSigh.attention
        ),
    ];
    afficherTiroir<void>(ecran,
        titre: '${r['numero']}',
        sousTitre: '${r['patient']} — ${texteDateCs(r['date'])}',
        largeurMax: 768,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DescListeSigh([
            ('Patient', '${r['patient']}'),
            ('Dossier', '${r['patientCode']}'),
            ('Prescripteur', '${r['medecin']}'),
            ('Diagnostic', vrai(r['diagnostic']) ? r['diagnostic'] : '—'),
            ('Date', texteDateCs(r['date'])),
            ('Facture', facture != null ? facture['numero'] : '—'),
            ('Délivrance', libelleDispensation(etatDispensation(r))),
            if (vrai(r['transmisPharmacieLe'])) ('Transmise à la pharmacie', '${texteDateCs(r['transmisPharmacieLe'])} — ${r['transmisPharmaciePar'] ?? ''}'),
          ]),
          if (meds.isNotEmpty) ...[
            const SizedBox(height: 16),
            CarteSigh(
                titre: 'Médicaments prescrits',
                sansRemplissage: true,
                child: MiniTableauSigh(colonnes: [
                  ColonneMini('Produit', (l) => '${l['produit']}'),
                  ColonneMini('Posologie', (l) => '${l['posologie'] ?? ''}'),
                  ColonneMini('Quantité', (l) => '${l['quantite']} ${l['unite'] ?? ''}'.trim(), droite: true),
                  ColonneMini('Montant', (l) => l['prixAValoriser'] == true && l['total'] == null ? libellePrixAValoriser : money(l['total'], avecDevise: false), droite: true),
                ], lignes: meds)),
          ],
          if (_lignes(r['medicamentsLibres']).isNotEmpty) ...[
            const SizedBox(height: 16),
            CarteSigh(
                titre: 'Lignes libres ($csMentionChargePatient)',
                sansRemplissage: true,
                child: MiniTableauSigh(colonnes: [
                  ColonneMini('Médicament', (l) => csLibelleLigneLibre(l)),
                  ColonneMini('Posologie', (l) => '${l['posologie'] ?? ''}'),
                  ColonneMini('Quantité', (l) => '${l['quantite'] ?? ''}', droite: true),
                ], lignes: _lignes(r['medicamentsLibres']))),
          ],
          if (ana.isNotEmpty) ...[
            const SizedBox(height: 16),
            CarteSigh(
                titre: 'Analyses demandées',
                sansRemplissage: true,
                child: MiniTableauSigh(colonnes: [
                  ColonneMini('Analyse', (l) => '${l['designation']}'),
                  ColonneMini('Échantillon', (l) => '${l['echantillon'] ?? ''}'),
                  ColonneMini('État', (l) {
                    final dem = demandes.where((x) => x['analyseCode'] == l['code']).firstOrNull;
                    if (dem == null) return '—';
                    return vrai(dem['bloqueParPaiement']) ? 'Attente caisse' : '${dem['etatAnalyse']}';
                  }),
                  ColonneMini('Tarif', (l) => money(l['prix'], avecDevise: false), droite: true),
                ], lignes: ana)),
          ],
          if (act.isNotEmpty) ...[
            const SizedBox(height: 16),
            CarteSigh(
                titre: 'Actes prescrits',
                sansRemplissage: true,
                child: MiniTableauSigh(colonnes: [
                  ColonneMini('Acte', (l) => '${l['libelle']}'),
                  ColonneMini('Secteur', (l) => '${l['secteur'] ?? ''}'),
                  ColonneMini('Tarif',
                      (l) => l['prixAssureADefinir'] == true
                          ? libelleLigneSansMontant({...l, 'prixAValoriser': true, 'montant': null}, montant: (v) => money(v, avecDevise: false))
                          : (vrai(l['prix']) ? money(l['prix'], avecDevise: false) : 'à valider'),
                      droite: true),
                ], lignes: act)),
          ],
          const SizedBox(height: 16),
          CarteSigh(titre: 'Suivi inter-modules', child: chaineParcours(etapes)),
        ]),
        pied: (fermer) => [
              if (peutTransmettreOrdonnance(c, r))
                BoutonSigh(
                    libelle: 'Transmettre à la pharmacie',
                    icone: LucideIcons.send,
                    variante: VarianteBouton.secondaire,
                    onPressed: () {
                      fermer();
                      transmettreOrdonnancePharmacie(ecran, c, r);
                    }),
              if (patientPersonnelM10(m, r) && (c.ouvre?.call(DonneesNavigation.ecranAssuranceBons) ?? false))
                BoutonSigh(
                    libelle: 'Bon M10 (personnel)',
                    icone: LucideIcons.idCard,
                    variante: VarianteBouton.secondaire,
                    onPressed: () {
                      fermer();
                      c.aller(DonneesNavigation.ecranAssuranceBons);
                    }),
              BoutonSigh(
                  libelle: 'Enregistrer en PDF',
                  icone: LucideIcons.fileDown,
                  variante: VarianteBouton.secondaire,
                  onPressed: () => telechargerPdf(ecran, pieceOrdonnance(c, r))),
              BoutonSigh(
                  libelle: 'Imprimer l’ordonnance',
                  icone: LucideIcons.printer,
                  onPressed: () => imprimerOrdonnance(ecran, r)),
            ]);
  }

  @override
  Widget build(BuildContext context) {
    final k = csKpisOrdonnances(rows);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _PiecesMobileRefusees(c.magasin.collection('piecesMobile')),
      KpiGrilleSigh(kpis: [
        KpiSigh(
            libelle: 'Ordonnances émises',
            valeur: nombre(k.emises),
            icone: LucideIcons.fileText,
            ton: TonSigh.navy),
        KpiSigh(
            libelle: 'En attente d’encaissement',
            valeur: nombre(k.enAttente),
            icone: LucideIcons.coins,
            ton: TonSigh.attention),
        KpiSigh(
            libelle: 'À délivrer en pharmacie',
            valeur: nombre(k.aDelivrer),
            icone: LucideIcons.pill,
            ton: TonSigh.info),
        KpiSigh(
            libelle: 'Valeur prescrite',
            valeur: money(k.valeur),
            icone: LucideIcons.coins,
            ton: TonSigh.succes,
            indice: 'Au prix d’achat'),
      ]),
      const SizedBox(height: 16),
      TableauSigh(
        titre: 'Ordonnances',
        // « Imprimer la sélection » : l'ordonnance COMPLÈTE de chaque ligne cochée, une par page (la même pièce qu'« Imprimer l'ordonnance »).
        documentLigne: (ctx, r) => pieceOrdonnance(ContexteEcran.of(ctx), r),
        lignes: rows,
        taillePage: 12,
        triInitial: 'date',
        sensInitial: 'desc',
        nomExport: 'ordonnances',
        filtres: const [
          FiltreTableau(nom: 'etatDelivrance', libelle: 'Délivrance', options: [
            OptionChamp('en_attente', 'Non délivrée'),
            OptionChamp('partielle', 'Partiellement délivrée'),
            OptionChamp('servie', 'Délivrée'),
            OptionChamp('sans_objet', 'Sans médicament')
          ]),
          FiltreTableau(nom: 'statutPaiement', libelle: 'Règlement', options: [
            OptionChamp('impayee', 'Impayée'),
            OptionChamp('soldee', 'Réglée')
          ]),
        ],
        colonnes: [
          ColonneTableau(
              cle: 'numero',
              libelle: 'N° ordonnance',
              sansCoupure: true,
              texte: (r) => '${r['numero']}${vrai(r['urgent']) ? ' Urgent' : ''}',
              rendu: (_, r) => Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('${r['numero']}', style: styleMonoCs),
                    if (vrai(r['urgent'])) ...[
                      const SizedBox(width: 4),
                      const BadgeSigh('Urgent', ton: TonSigh.danger)
                    ],
                  ])),
          ColonneTableau(
              cle: 'date',
              libelle: 'Date',
              sansCoupure: true,
              texte: (r) => texteDateCs(r['date'])),
          colPatientCs(),
          const ColonneTableau(cle: 'medecin', libelle: 'Prescripteur'),
          ColonneTableau(
              cle: 'lignes',
              libelle: 'Contenu',
              valeur: (r) =>
                  _lignes(r['medicaments']).length +
                  _lignes(r['medicamentsLibres']).length +
                  _lignes(r['analyses']).length +
                  _lignes(r['actes']).length,
              texte: (r) => [
                    if (_lignes(r['medicaments']).isNotEmpty) '${_lignes(r['medicaments']).length} médic.',
                    if (_lignes(r['medicamentsLibres']).isNotEmpty) '${_lignes(r['medicamentsLibres']).length} libre(s)',
                    if (_lignes(r['analyses']).isNotEmpty) '${_lignes(r['analyses']).length} analyse(s)',
                    if (_lignes(r['actes']).isNotEmpty) '${_lignes(r['actes']).length} acte(s)',
                  ].join(' '),
              rendu: (_, r) => Wrap(spacing: 4, runSpacing: 4, children: [
                    if (_lignes(r['medicaments']).isNotEmpty)
                      BadgeSigh('${_lignes(r['medicaments']).length} médic.', ton: TonSigh.info),
                    if (_lignes(r['medicamentsLibres']).isNotEmpty)
                      BadgeSigh('${_lignes(r['medicamentsLibres']).length} libre(s)', ton: TonSigh.neutre),
                    if (_lignes(r['analyses']).isNotEmpty)
                      BadgeSigh('${_lignes(r['analyses']).length} analyse(s)', ton: TonSigh.navy),
                    if (_lignes(r['actes']).isNotEmpty)
                      BadgeSigh('${_lignes(r['actes']).length} acte(s)', ton: TonSigh.neutre),
                  ])),
          ColonneTableau(
              cle: 'montant',
              libelle: 'Montant',
              droite: true,
              texte: (r) => money(r['montant'], avecDevise: false)),
          ColonneTableau(
              cle: 'statutPaiement',
              libelle: 'Caisse',
              // Lignes libres seules (08/12/2026) : rien à encaisser, la caisse dit « — ».
              texte: (r) => r['statutPaiement'] == 'soldee' ? 'Réglée' : (r['statutPaiement'] == 'sans_objet' ? '—' : 'À encaisser'),
              rendu: (_, r) => r['statutPaiement'] == 'soldee'
                  ? const BadgeSigh('Réglée', ton: TonSigh.succes)
                  : (r['statutPaiement'] == 'sans_objet' ? const BadgeSigh('—', ton: TonSigh.neutre) : const BadgeSigh('À encaisser', ton: TonSigh.attention))),
          ColonneTableau(
              cle: 'etatDelivrance',
              libelle: 'Pharmacie',
              texte: (r) => r['etatDelivrance'] == 'sans_objet' ? '—' : libelleDispensation(r['etatDelivrance']),
              rendu: (_, r) => switch (r['etatDelivrance']) {
                    'servie' => BadgeSigh(libelleDispensation('servie'), ton: TonSigh.succes),
                    'partielle' => BadgeSigh(libelleDispensation('partielle'), ton: TonSigh.info),
                    'en_attente' => BadgeSigh(
                        vrai(r['transmisPharmacieLe']) ? '${libelleDispensation('en_attente')} — transmise' : libelleDispensation('en_attente'),
                        ton: TonSigh.attention),
                    _ => const BadgeSigh('—', ton: TonSigh.neutre),
                  }),
        ],
        alClicLigne: _suivre,
        actions: [
          if (c.droit.editer)
            BoutonSigh(
                libelle: 'Nouvelle ordonnance',
                icone: LucideIcons.plus,
                taille: TailleBouton.sm,
                onPressed: () => EcranOrdonnances._nouvelle(c)),
        ],
        actionsLigne: (context, r) => [
          BoutonIcone(
              icone: LucideIcons.printer,
              libelle: 'Imprimer',
              onPressed: () => imprimerOrdonnance(ecran, r)),
          BoutonIcone(
              icone: LucideIcons.fileDown,
              libelle: 'Enregistrer en PDF',
              onPressed: () => telechargerPdf(ecran, pieceOrdonnance(c, r))),
          if (peutTransmettreOrdonnance(c, r))
            BoutonIcone(
                icone: LucideIcons.send,
                libelle: 'Transmettre à la pharmacie',
                onPressed: () => transmettreOrdonnancePharmacie(ecran, c, r)),
          if (vrai(r['factureId']))
            BoutonIcone(
                icone: LucideIcons.receiptText,
                libelle: 'Éditer la facture',
                onPressed: () => ouvrirFiche(c, TypeFiche.facture, r['factureId'], 'm8-facture-fiche')),
          BoutonIcone(
              icone: LucideIcons.eye,
              libelle: 'Suivre le parcours',
              onPressed: () => _suivre(r)),
        ],
      ),
    ]);
  }
}

/// Le patient de l'ordonnance relève-t-il de l'assurance du PERSONNEL (M10) ? Son dossier porte un `personnelId` (l'agent) ou il est ayant droit déclaré.
bool patientPersonnelM10(Magasin m, Fiche r) {
  final p = m.collection('patients').actives.where((x) => (vrai(r['patientId']) && x['id'] == r['patientId']) || (vrai(r['patientCode']) && x['code'] == r['patientCode'])).firstOrNull;
  if (p == null) return false;
  if (vrai(p['personnelId'])) return true;
  return m.collection(colAyantsDroitPersonnel).actives.any((a) => a['patientId'] == p['id']);
}

/// « Transmettre à la pharmacie » n'existe que pour qui édite, sur une ordonnance qui porte des médicaments ET n'est pas entièrement délivrée.
bool peutTransmettreOrdonnance(ContexteEcran c, Fiche r) {
  if (!c.droit.editer) return false;
  final e = etatDispensation(r);
  return e == 'en_attente' || e == 'partielle';
}

/// TRANSMETTRE L'ORDONNANCE À LA PHARMACIE : la dispensation elle-même reste le geste de la pharmacie (registre `m6-dispensation`, moteur de délivrance, sortie FEFO,
/// lignes réglées seulement) ; ce geste l'en AVISE (notification aux éditeurs de l'écran de dispensation) et écrit sur l'ordonnance qui l'a transmise et quand (journalisé).
/// Refus nommés : ordonnance déjà délivrée, sans médicament.
void transmettreOrdonnancePharmacie(BuildContext ecran, ContexteEcran c, Fiche r) {
  final e = etatDispensation(r);
  if (e == 'servie' || e == 'sans_objet') {
    final motif = e == 'servie'
        ? 'Ordonnance déjà délivrée : il n’y a plus rien à transmettre. [ORDONNANCE_DELIVREE]'
        : 'Ordonnance sans médicament : la pharmacie n’a rien à servir. [ORDONNANCE_SANS_MEDICAMENT]';
    ToastsSigh.afficher(ecran, motif, type: TypeToast.erreur);
    return;
  }
  final m = c.magasin;
  final maintenant = c.aujourdhui.toIso8601String();
  final par = acteur(c).nom;
  final reglee = r['statutPaiement'] == 'soldee';
  m.collection('ordonnances').mettreAJour(r['id'], {'transmisPharmacieLe': maintenant, 'transmisPharmaciePar': par});
  m.collection('notifications').inserer({
    'type': 'ordonnance_a_dispenser',
    'poste': posteEditeursEcran('m6-dispensation'),
    'destinataire': null,
    // F5 (Direction, 09/12/2026) : le nombre seul, ni patient, ni prescripteur, ni agent ; « Voir » ouvre la dispensation filtrée « À délivrer ».
    'libelle': notifCompte(1, 'ordonnance à servir', 'ordonnances à servir'),
    'detail': 'Ordonnance ${r['numero']} : ${_lignes(r['medicaments']).length} médicament(s). '
        '${reglee ? 'Réglée à la caisse.' : 'Seules les lignes réglées à la caisse se délivrent.'}',
    'filtreLien': {'nom': 'etat', 'valeur': 'a_delivrer'},
    'priorite': vrai(r['urgent']) ? 'haute' : 'normale',
    'reference': '${r['numero']}',
    'ecran': 'm6-dispensation',
    'lue': false,
    'creeLe': maintenant,
    'statut': 'actif',
  }, prefixe: 'NOT');
  m.journaliser('Transmission à la pharmacie', 'M2', 'Ordonnance', '${r['numero']}', null, {'transmisPharmacieLe': maintenant, 'par': par});
  ToastsSigh.afficher(ecran, 'Ordonnance ${r['numero']} transmise à la pharmacie${reglee ? '' : ' (lignes réglées seulement à la délivrance)'}.', type: TypeToast.succes);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m2-ordonnance-nouvelle
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// `m2-ordonnance-nouvelle` — « Nouvelle ordonnance » : médicaments, analyses et actes d'une même ordonnance, transmise d'un seul geste à la caisse,
/// à la pharmacie et au laboratoire. La prescription passe par le MOTEUR du parcours (`csPrescrire`) ; les tâches d'aval naissent BLOQUÉES.
class EcranOrdonnanceNouvelle extends StatefulWidget with EcranMaquette {
  const EcranOrdonnanceNouvelle({super.key});

  @override
  String get titre => 'Nouvelle ordonnance';

  @override
  String get description =>
      'Médicaments, analyses et actes d’une même ordonnance — transmise d’un seul geste à la caisse, à la pharmacie et au laboratoire.';

  @override
  String get regle =>
      // 08/12/2026 (Direction) : la phrase sur les tâches d'aval bloquées n'est plus affichée ; la règle reste appliquée par le moteur (`csPrescrire`).
      'La prescription passe par le moteur du parcours : elle engendre l’ordonnance, les demandes d’analyses, la facture et les files d’attente des postes concernés.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.maybeOf(context);
    if (c == null || !c.droit.editer) return const [];
    return [
      BoutonSigh(
          libelle: 'Prescrire et transmettre',
          icone: LucideIcons.send,
          taille: TailleBouton.sm,
          onPressed: () => _EtatOrdonnanceNouvelle._courant?.valider()),
    ];
  }

  @override
  State<EcranOrdonnanceNouvelle> createState() => _EtatOrdonnanceNouvelle();
}

class _EtatOrdonnanceNouvelle extends State<EcranOrdonnanceNouvelle> {
  static _EtatOrdonnanceNouvelle? _courant;
  bool _pret = false;

  /// Les alertes d'allergie LEVÉES par le prescripteur pour l'ordonnance en cours (motif tracé) ; `null` : aucune levée.
  List<Fiche>? _allergiesLevees;
  late ControleurFormulaire _entete, _complements;
  final _editeur = GlobalKey<EditeurMedicamentsCsState>();
  String _retour = 'm2-ordonnances';

  @override
  void initState() {
    super.initState();
    _courant = this;
  }

  @override
  void dispose() {
    if (_courant == this) _courant = null;
    if (_pret) {
      _entete.dispose();
      _complements.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_pret) return;
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    _retour = CsNav.retour == 'm2-dossiers-consultation' ? 'm2-ordonnances' : CsNav.retour;
    final d = c.aujourdhui;
    _entete = ControleurFormulaire([
      ChampDef(
          nom: 'patientCode',
          libelle: 'Dossier patient',
          type: TypeChamp.select,
          requis: true,
          col: _plein,
          options: optionsPatientsCs(m)),
      ChampDef(
          nom: 'medecin',
          libelle: 'Médecin prescripteur',
          type: TypeChamp.select,
          requis: true,
          options: optionsMedecinsCs(m)),
      const ChampDef(
          nom: 'date',
          libelle: 'Date et heure',
          type: TypeChamp.dateHeure,
          requis: true),
      const ChampDef(nom: 'diagnostic', libelle: 'Diagnostic', col: _plein),
      const ChampDef(
          nom: 'urgent', libelle: 'Prescription urgente', type: TypeChamp.case_),
    ], {
      'date':
          '${iso(d)}T${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}',
      // Le patient de l'écran d'origine, présélectionné s'il est au répertoire (`CsNav.patientCode`, lu une seule fois).
      if (CsNav.patientCode != null && optionsPatientsCs(m).any((o) => o.valeur == CsNav.patientCode)) 'patientCode': CsNav.patientCode,
    });
    CsNav.patientCode = null;
    _complements = ControleurFormulaire([
      ChampDef(
          nom: 'analyses',
          libelle: 'Analyses de laboratoire',
          type: TypeChamp.multiselect,
          col: _plein,
          options: optionsAnalysesCs(m),
          aide: 'Chaque analyse cochée engendre sa demande au laboratoire, sans ressaisie.'),
      ChampDef(
          nom: 'actes',
          libelle: 'Actes et soins',
          type: TypeChamp.multiselect,
          col: _plein,
          options: optionsActesCs(m),
          aide: 'Catalogue des activités par secteur — document « Répartition des activités » de la clinique.'),
    ]);
    _pret = true;
  }

  String _total(ContexteEcran c) {
    final m = c.magasin;
    double mMed = 0, mAna = 0, mAct = 0;
    // Un médicament SANS prix d'achat se prescrit (Direction, 16/11/2026) mais ne compte pour RIEN dans l'estimation (jamais pour 0) : il est NOMMÉ « prix à valoriser ».
    final aValoriser = <String>[];
    for (final l in _editeur.currentState?.collecter() ?? const <Map<String, Object?>>[]) {
      final pr = m.collection('produits').parId(l['produitId']);
      if (pr != null && nombreOuZero(pr['prixAchat']) <= 0) aValoriser.add('${pr['designation'] ?? pr['code']}');
      mMed += nombreOuZero(pr?['prixAchat']) * nombreOuZero(l['quantite']);
    }
    final aDefinir = <String>[];
    for (final code in (_complements['analyses'] as List? ?? const [])) {
      final p = TarifsPoste.prixAnalyse(m, code, aujourdhui: c.aujourdhui);
      if (p == null || p <= 0) aDefinir.add('$code');
      mAna += nombreOuZero(p);
    }
    for (final code in (_complements['actes'] as List? ?? const [])) {
      final p = TarifsPoste.prixActe(m, code, aujourdhui: c.aujourdhui);
      if (p == null || p <= 0) aDefinir.add('$code');
      mAct += nombreOuZero(p);
    }
    // Un code sans prix n'est jamais compté pour zéro en silence : il est NOMMÉ « prix à définir » et sera refusé à la prescription (« tarif à valider »).
    return '${money(mMed + mAna + mAct)}  (médicaments ${money(mMed, avecDevise: false)} · analyses ${money(mAna, avecDevise: false)} · actes ${money(mAct, avecDevise: false)})${aDefinir.isEmpty ? '' : ' — prix à définir : ${aDefinir.join(', ')}'}${aValoriser.isEmpty ? '' : ' — prix à valoriser (prescrit, réglé quand le prix d’achat sera fixé) : ${aValoriser.join(', ')}'}';
  }

  void valider() {
    if (!mounted || !_pret) return;
    final c = ContexteEcran.of(context);
    if (!c.droit.editer) return;
    final v = _entete.valider();
    if (v == null) return;
    final comp = _complements.valider() ?? const <String, Object?>{};
    final med = _editeur.currentState?.collecter() ?? const <Map<String, Object?>>[];
    final libres = csLignesLibres(_editeur.currentState?.collecterLibres() ?? const <Map<String, Object?>>[]);
    final analyses = [for (final x in (comp['analyses'] as List? ?? const [])) '$x'];
    final actes = [for (final x in (comp['actes'] as List? ?? const [])) '$x'];
    if (med.isEmpty && libres.isEmpty && analyses.isEmpty && actes.isEmpty) {
      ToastsSigh.afficher(context, 'Une ordonnance doit porter au moins un médicament, une analyse ou un acte.',
          type: TypeToast.attention);
      return;
    }
    final date = DateTime.tryParse('${v['date']}'.replaceFirst(' ', 'T'));
    if (date == null) {
      ToastsSigh.afficher(context, 'Date et heure invalides : saisir AAAA-MM-JJThh:mm.',
          type: TypeToast.erreur);
      return;
    }
    // CONTRÔLE D'ALLERGIE (Direction, 06/12/2026) : un médicament qui correspond à une allergie du dossier BLOQUE l'ordonnance. La levée appartient au prescripteur seul,
    // avec un motif, et s'écrit sur l'ordonnance (`patControleAllergie` / `patLeverAlerteAllergie`).
    final patient = c.magasin.collection('patients').actives.where((p) => p['code'] == v['patientCode']).firstOrNull;
    final alertes = patControleAllergies(patient, [
      for (final l in med)
        if (c.magasin.collection('produits').parId(l['produitId']) case final pr?) pr,
      // Une LIGNE LIBRE n'a pas de fiche produit : le contrôle porte sur le texte saisi (nom, forme, dosage), sans DCI ni classe connues.
      for (final l in libres) {'designation': csLibelleLigneLibre(l)},
    ]);
    if (alertes.isNotEmpty && _allergiesLevees == null) {
      _alerteAllergie(c, '${v['medecin'] ?? ''}', alertes);
      return;
    }
    final levees = alertes.isEmpty ? null : _allergiesLevees;
    _allergiesLevees = null;
    // LE RÉCAPITULATIF AVANT TRANSMISSION (Direction, 08/12/2026) : rien ne part tant que le prescripteur n'a pas confirmé dans la fenêtre.
    _recapitulatif(c, v, date, med, libres, analyses, actes, levees);
  }

  /// La fenêtre de récapitulatif : patient, prescripteur, date, lignes, examens, ce qui part en caisse / pharmacie / laboratoire. « Annuler » ferme la fenêtre et revient au
  /// formulaire sans rien perdre (Direction, 08/12/2026 ; il abandonnait l'ordonnance, ce qui devient « Abandonner l'ordonnance » du formulaire) ; « Imprimer » montre
  /// l'ordonnance (PDF « Enregistrer sous ») ; « Confirmer et transmettre » seul transmet.
  void _recapitulatif(ContexteEcran c, Map<String, Object?> v, DateTime date, List<Map<String, Object?>> med, List<Map<String, Object?>> libres, List<String> analyses,
      List<String> actes, List<Fiche>? levees) {
    final m = c.magasin;
    final patient = m.collection('patients').actives.where((p) => p['code'] == v['patientCode']).firstOrNull;
    final lignesMed = [
      for (final l in med)
        () {
          final pr = m.collection('produits').parId(l['produitId']);
          final pu = pr == null ? null : (pr['prixAchat'] is num && (pr['prixAchat'] as num) > 0 ? pr['prixAchat'] as num : null);
          final q = nombreOuZero(l['quantite']);
          return <String, Object?>{
            ...l,
            'produit': pr?['designation'] ?? l['produitId'],
            'unite': pr?['unite'] ?? '',
            'prix': pu,
            'total': pu == null ? null : pu * q,
            if (pu == null) 'prixAValoriser': true,
          };
        }()
    ];
    final lignesAna = [
      for (final code in analyses)
        {
          'code': code,
          'designation': TarifsPoste.analyses(m, aujourdhui: c.aujourdhui).where((a) => a['code'] == code).firstOrNull?['designation'] ?? code,
          'prix': TarifsPoste.prixAnalyse(m, code, aujourdhui: c.aujourdhui),
        }
    ];
    final lignesAct = [
      for (final code in actes)
        {
          'code': code,
          'libelle': optionsActesCs(m, c.aujourdhui).where((o) => o.valeur == code).firstOrNull?.libelle ?? code,
          'prix': TarifsPoste.prixActe(m, code, aujourdhui: c.aujourdhui),
        }
    ];
    final brouillon = <String, Object?>{
      'numero': 'Projet — non transmise',
      'date': date.toUtc().toIso8601String(),
      'patientCode': v['patientCode'],
      'patient': patient == null ? '${v['patientCode']}' : '${patient['nom']} ${patient['prenom']}',
      'medecin': v['medecin'],
      'diagnostic': v['diagnostic'],
      'medicaments': lignesMed,
      'medicamentsLibres': libres,
      'analyses': lignesAna,
      'actes': lignesAct,
      'statutPaiement': (med.isEmpty && analyses.isEmpty && actes.isEmpty) ? 'sans_objet' : 'impayee',
    };
    final envois = [
      if (med.isNotEmpty || analyses.isNotEmpty || actes.isNotEmpty) ('Caisse', 'une facture globale : ${_total(c)}'),
      if (med.isNotEmpty) ('Pharmacie', '${med.length} médicament(s) du catalogue, délivré(s) après encaissement'),
      if (analyses.isNotEmpty) ('Laboratoire', '${analyses.length} analyse(s), prélevée(s) après encaissement'),
      if (actes.isNotEmpty) ('Soins', '${actes.length} acte(s), exécuté(s) après encaissement'),
      if (libres.isNotEmpty) ('Lignes libres', '${libres.length} ligne(s) $csMentionChargePatient : imprimée(s), ni facturée(s), ni délivrée(s)'),
    ];
    const petit = TextStyle(color: JetonsShell.slate500, fontSize: 11);
    afficherModale<void>(context,
        titre: 'Récapitulatif de l’ordonnance',
        sousTitre: 'Vérifier avant de transmettre : rien ne part sans confirmation.',
        taille: TailleModale.lg,
        fermetureParFond: false,
        corps: Column(key: const Key('ord:recap'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DescListeSigh([
            ('Patient', '${brouillon['patient']} — ${v['patientCode']}'),
            ('Prescripteur', '${v['medecin'] ?? '—'}'),
            ('Date', texteDateCs(brouillon['date'])),
            if (vrai(v['diagnostic'])) ('Diagnostic', '${v['diagnostic']}'),
            if (v['urgent'] == true) ('Priorité', 'Urgente'),
          ]),
          if (lignesMed.isNotEmpty) ...[
            const SizedBox(height: 16),
            CarteSigh(
                titre: 'Médicaments du catalogue',
                sansRemplissage: true,
                child: MiniTableauSigh(colonnes: [
                  ColonneMini('Produit', (l) => '${l['produit']}'),
                  ColonneMini('Quantité', (l) => '${l['quantite']} ${l['unite'] ?? ''}'.trim(), droite: true),
                  ColonneMini('Posologie', (l) => '${l['posologie'] ?? ''}'),
                  ColonneMini('Durée', (l) => '${l['duree'] ?? ''}'),
                ], lignes: lignesMed)),
          ],
          if (libres.isNotEmpty) ...[
            const SizedBox(height: 16),
            CarteSigh(
                titre: 'Lignes libres',
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final l in libres)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(key: const Key('ord:recap-libre'), crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(
                            [csLibelleLigneLibre(l), if (vrai(l['quantite'])) 'quantité ${l['quantite']}', if (vrai(l['posologie'])) '${l['posologie']}', if (vrai(l['duree'])) '${l['duree']}']
                                .join(' · '),
                            style: const TextStyle(color: JetonsShell.slate800, fontSize: 14)),
                        const Text(csMentionChargePatient, style: petit),
                      ]),
                    ),
                  const Text('Contrôle d’allergie des lignes libres : sur le nom saisi seulement (DCI et classe inconnues).', style: petit),
                ])),
          ],
          if (lignesAna.isNotEmpty || lignesAct.isNotEmpty) ...[
            const SizedBox(height: 16),
            CarteSigh(
                titre: 'Examens et actes',
                sansRemplissage: true,
                child: MiniTableauSigh(colonnes: [
                  ColonneMini('Prescription', (l) => '${l['designation'] ?? l['libelle']}'),
                  ColonneMini('Nature', (l) => l['designation'] != null ? 'Analyse' : 'Acte'),
                ], lignes: [...lignesAna, ...lignesAct])),
          ],
          const SizedBox(height: 16),
          CarteSigh(titre: 'Ce qui part à la confirmation', child: DescListeSigh(envois)),
          if (levees != null) ...[
            const SizedBox(height: 8),
            const Text('Alerte d’allergie levée par le prescripteur : le motif sera tracé sur l’ordonnance.', style: petit),
          ],
        ]),
        pied: (fermer) => [
              // « Annuler » ramène au formulaire, rien n'est perdu ni transmis (Direction, 08/12/2026) : il remplace « Modifier », qui faisait la même chose.
              BoutonSigh(libelle: 'Annuler', icone: LucideIcons.x, variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Imprimer',
                  icone: LucideIcons.printer,
                  variante: VarianteBouton.secondaire,
                  onPressed: () => afficherApercu(context, pieceOrdonnance(c, brouillon))),
              BoutonSigh(
                  libelle: 'Confirmer et transmettre',
                  icone: LucideIcons.send,
                  onPressed: () {
                    fermer();
                    _transmettre(c, v, date, med, libres, analyses, actes, levees);
                  }),
            ]);
  }

  /// La TRANSMISSION, après confirmation : le moteur du parcours (`csPrescrire`) écrit l'ordonnance, la facture et les tâches d'aval.
  void _transmettre(ContexteEcran c, Map<String, Object?> v, DateTime date, List<Map<String, Object?>> med, List<Map<String, Object?>> libres, List<String> analyses,
      List<String> actes, List<Fiche>? levees) {
    if (!mounted) return;
    final ResultatPrescription res;
    try {
      res = csPrescrire(
          stockDe(c),
          {
            'patientCode': v['patientCode'],
            'medecin': v['medecin'],
            'diagnostic': v['diagnostic'],
            'date': date.toUtc().toIso8601String(),
            'urgent': v['urgent'] == true,
            'medicaments': med,
            'lignesLibres': libres,
            'analyses': analyses,
            'actes': actes,
          },
          sessionDe(c));
    } on RefusCs catch (e) {
      ToastsSigh.afficher(context, 'Prescription impossible : ${e.message}', type: TypeToast.erreur);
      return;
    }
    if (levees != null) c.magasin.collection('ordonnances').mettreAJour(res.ordonnance['id'], {'allergiesLevees': levees});
    final envois = [
      if (levees != null) 'alerte d’allergie levée par le prescripteur (motif tracé)',
      if (res.refus.isNotEmpty)
        // 16/11/2026 : une analyse ou un acte sans prix en vigueur n'est jamais écrit à 0 ; il est refusé en le nommant, le reste de l'ordonnance passe.
        'NON PRESCRIT (tarif à valider) : ${res.refus.map((r) => r['libelle']).join(', ')}',
      if (res.aValoriser.isNotEmpty)
        // Un médicament sans prix d'achat est PRESCRIT ; sa ligne attend son prix à la caisse, la personne qui fixe les prix d'achat est prévenue.
        'prescrit au prix à valoriser : ${res.aValoriser.map((r) => r['produit']).join(', ')}',
      if (res.demandes.isNotEmpty) '${res.demandes.length} demande(s) au laboratoire',
      if (med.isNotEmpty) 'pharmacie informée',
      if (libres.isNotEmpty) '${libres.length} ligne(s) libre(s) $csMentionChargePatient, ni facturée(s) ni délivrée(s)',
      if (res.facture['numero'] != null) 'facture ${res.facture['numero']} en attente à la caisse',
    ];
    ToastsSigh.afficher(context, 'Ordonnance ${res.ordonnance['numero']} transmise.',
        type: res.refus.isEmpty && res.aValoriser.isEmpty ? TypeToast.succes : TypeToast.attention, detail: envois.join(' · '), duree: const Duration(seconds: 12));
    CsNav.vider();
    c.aller(_retour);
  }

  /// L'alerte bloquante : ce qui correspond, et la levée par le prescripteur (refusée à tout autre agent, et sans motif).
  void _alerteAllergie(ContexteEcran c, String prescripteur, List<AlerteAllergie> alertes) {
    modaleFormulaire(context,
        titre: 'Alerte d’allergie — ordonnance bloquée',
        sousTitre: 'Retirer le médicament de l’ordonnance, ou lever l’alerte : seul le prescripteur le peut, avec un motif.',
        taille: TailleModale.md,
        libelleOk: 'Lever l’alerte et prescrire',
        avant: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final a in alertes) ...[
            NoteSigh('${a.motif} (${a.code})', key: const Key('cs:alerte-allergie'), ton: TonSigh.danger, icone: LucideIcons.triangleAlert),
            const SizedBox(height: 8),
          ],
        ]),
        champs: const [ChampDef(nom: 'motif', libelle: 'Motif de la levée (tracé sur l’ordonnance)', requis: true, col: ColChamp.plein)],
        valider: (x) {
          try {
            _allergiesLevees = [
              for (final a in alertes)
                patLeverAlerteAllergie(a, prescripteur: prescripteur, auteur: acteur(c).nom, motif: '${x['motif'] ?? ''}', maintenant: c.aujourdhui)
            ];
          } on RefusLeveeAllergie catch (e) {
            return e.message;
          }
          WidgetsBinding.instance.addPostFrameCallback((_) => valider());
          return null;
        });
  }

  @override
  Widget build(BuildContext context) => GardeSensible(categorie: 'notes_consultation', enfant: Builder(builder: _corps));

  Widget _corps(BuildContext context) {
    final c = ContexteEcran.of(context);
    if (!c.droit.editer) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const NoteSigh(
            'Votre profil consulte les ordonnances sans en établir. La prescription appartient au médecin et à la sage-femme.',
            ton: TonSigh.attention,
            icone: LucideIcons.lock),
        const SizedBox(height: 12),
        BoutonSigh(
            libelle: 'Revenir au registre',
            variante: VarianteBouton.secondaire,
            icone: LucideIcons.arrowLeft,
            onPressed: () => c.aller(_retour)),
      ]);
    }
    return ListenableBuilder(
        listenable: Listenable.merge([_entete, _complements]),
        builder: (ctx, _) {
          final principal = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CarteSigh(titre: 'Patient et prescripteur', child: FormulaireSigh(controleur: _entete)),
            const SizedBox(height: 16),
            CarteSigh(
                titre: 'Médicaments',
                child: EditeurMedicamentsCs(
                    key: _editeur,
                    magasin: c.magasin,
                    peutEditer: true,
                    avecLigneLibre: true,
                    alChangement: () {
                      if (mounted) setState(() {});
                    })),
            const SizedBox(height: 16),
            CarteSigh(titre: 'Analyses et actes', child: FormulaireSigh(controleur: _complements)),
            const SizedBox(height: 16),
            CarteSigh(
                titre: 'Récapitulatif',
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Total de la prescription',
                      style: TextStyle(color: JetonsShell.slate500, fontSize: 12)),
                  Text(_total(c),
                      style: const TextStyle(
                          color: JetonsShell.slate800,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                ])),
          ]);
          final aside = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CarteSigh(titre: 'Enchaînement du parcours', child: chaineParcours(const [
              ('Prescription', 'Médicaments, analyses et actes d’une même ordonnance', 'Étape 1', TonSigh.navy),
              ('Caisse', 'Une facture GLOBALE, part assureur et part patient (M8)', 'Étape 2', TonSigh.attention),
              ('Pharmacie', 'Dispensation débloquée par l’encaissement, sortie de stock (M6)', 'Étape 3', TonSigh.info),
              ('Laboratoire', 'Prélèvement autorisé une fois l’examen réglé (M5)', 'Étape 4', TonSigh.info),
              ('Résultats', 'Rendus au prescripteur après validation biologique', 'Étape 5', TonSigh.neutre),
            ])),
            // La carte « Rappels de facturation » n'est plus affichée (Direction, 08/12/2026) : les règles demeurent.
          ]);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            LayoutBuilder(builder: (_, w) {
              if (w.maxWidth >= 1024) {
                return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(flex: 2, child: principal),
                  const SizedBox(width: 16),
                  Expanded(child: aside),
                ]);
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [principal, const SizedBox(height: 16), aside]);
            }),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.only(top: 16),
              decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: JetonsShell.slate200))),
              child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                // ABANDONNER L'ORDONNANCE (Direction, 08/12/2026) : un bouton à part, confirmé ; rien n'a été transmis, la saisie est perdue.
                BoutonSigh(
                    key: const Key('ord:abandonner'),
                    libelle: 'Abandonner l’ordonnance',
                    icone: LucideIcons.x,
                    variante: VarianteBouton.secondaire,
                    onPressed: () async {
                      final ok = await confirmerSigh(context,
                          titre: 'Abandonner l’ordonnance ?',
                          message: 'Rien n’a été transmis : ni facture, ni demande, ni annonce à la pharmacie. La saisie en cours est perdue.',
                          libelleOk: 'Abandonner',
                          libelleAnnuler: 'Continuer la saisie',
                          dangereux: true);
                      if (!ok || !mounted) return;
                      CsNav.vider();
                      c.aller(_retour);
                    }),
                const SizedBox(width: 8),
                BoutonSigh(
                    libelle: 'Prescrire et transmettre',
                    icone: LucideIcons.send,
                    onPressed: valider),
              ]),
            ),
          ]);
        });
  }
}
