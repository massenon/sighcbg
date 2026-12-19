import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_parametres.dart';
import '../../donnees/lecture_factures_poste.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/filtres_tableau_bord.dart';
import 'commun.dart';
import 'engagement.dart';
import 'factures.dart';
import 'filtres_caisse.dart';
import 'impression.dart';
import 'paiements.dart' show ouvrirEncaissementFacture;

/// `m8-reliquats` — suivi des règlements différés. Le patient qui ne peut pas payer prend un ENGAGEMENT écrit ; faute de règlement, il bascule en
/// CLIENT INSOLVABLE : la créance reste due et tracée, elle n'est jamais effacée (RG-14).
class EcranReliquats extends StatelessWidget with EcranMaquette {
  const EcranReliquats({super.key});

  /// Le titre dit CE QUE C'EST : le reste dû d'une facture (la clinique est créancière). Le crédit d'un patient (la clinique lui doit de l'argent) est à « Crédits patients ».
  @override
  String get titre => 'Reliquats de factures (restes dus)';

  @override
  String get description =>
      'Suivi des règlements différés et des écarts à régulariser, y compris par Mobile Money.';

  @override
  String get regle =>
      'Reste dû d’une facture : le patient doit à la clinique (le crédit d’un patient, ce que la clinique lui doit, est à « Crédits patients »). Le reliquat est enregistré à l’ouverture puis régularisé au règlement différé. Le patient qui ne peut pas payer prend un engagement écrit chez le comptable, avec une date ou un échéancier. Faute de règlement, il bascule en client insolvable : la créance reste due et tracée, elle n’est jamais effacée.';

  static int _jours(Fiche f, DateTime auj) {
    final d = DateTime.tryParse('${f['date']}');
    return d == null
        ? 0
        : DateTime(auj.year, auj.month, auj.day)
            .difference(DateTime(d.year, d.month, d.day))
            .inDays;
  }

  /// L'ÉCHÉANCE d'un reliquat : `echue` (date promise dépassée, ou une échéance de l'échéancier en retard), `a_venir`, `sans` (aucun engagement), `insolvable`.
  static String _echeance(Fiche f, DateTime auj) {
    if (f['insolvable'] == true) return 'insolvable';
    final e = f['engagement'];
    if (e is! Map) return 'sans';
    final ech = echeancesDeFacture(f);
    if (ech.isNotEmpty) {
      return etatEcheancier(ech, regleDepuis: regleDepuisEngagement(f), aujourdhui: iso(auj)).any((x) => x.etat == 'en_retard') ? 'echue' : 'a_venir';
    }
    final d = '${e['date'] ?? ''}';
    return d.isNotEmpty && d.compareTo(iso(auj)) < 0 ? 'echue' : 'a_venir';
  }

  static const _libellesEcheance = {'echue': 'Échéance dépassée', 'a_venir': 'Échéance à venir', 'sans': 'Sans engagement', 'insolvable': 'Client insolvable'};

  /// FILTRES AVANCÉS (Direction, 08/12/2026) : les axes du registre des factures (période, patient, assureur, type de vente, statut, statut fiscal, mode de règlement,
  /// agent qui a encaissé, service, type de prestation) lus sur les factures à reliquat, l'échéance de l'engagement et la fourchette du RESTE DÛ.
  List<ChampDef?> _axes(ContexteEcran c) {
    final mg = c.magasin;
    final dues = [for (final f in mg.collection('factures').actives) if (n(f['reliquat']) > 0) f];
    return [
      ...axesFiltreFactures(mg, dues, lecteurFactures(mg)),
      tbChoix('echeance', 'Échéance', 'Toutes les échéances', [for (final f in dues) _echeance(f, c.aujourdhui)], etiquette: (v) => _libellesEcheance[v] ?? v),
      tbTexte('montantMin', 'Reste dû minimum (FCFA)'),
      tbTexte('montantMax', 'Reste dû maximum (FCFA)'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('factures');
    return FiltresTableauBord(
      nom: 'reliquats',
      titre: 'Reliquats de factures',
      ecoute: col,
      axes: _axes,
      construire: (context, fl, sortie) => ListenableBuilder(
      listenable: col,
      builder: (context, _) {
        final lecteur = lecteurFactures(c.magasin);
        final filtre = filtreFacturesDe(fl);
        final rows = [
          for (final f in col.actives)
            if (n(f['reliquat']) > 0 && lecteur.retient(f, filtre) && fl.egal('echeance', _echeance(f, c.aujourdhui)) && dansFourchetteMontant(fl, f['reliquat'])) f
        ];
        final total = rows.fold<num>(0, (a, r) => a + n(r['reliquat']));
        final patients = {for (final r in rows) r['patientId']}.length;
        final bornes = bornesBalanceAgeePatient(c.magasin, c.aujourdhui);
        final milieu = ((bornes.borne1 + bornes.borne2) / 2).round();
        final tranches = [
          ('Moins de ${bornes.borne1} jours', 0, bornes.borne1),
          ('${bornes.borne1} à $milieu jours', bornes.borne1, milieu),
          ('$milieu à ${bornes.borne2} jours', milieu, bornes.borne2),
          ('Plus de ${bornes.borne2} jours', bornes.borne2, 99999)
        ];
        final parNature = <String, num>{};
        for (final r in rows) {
          parNature['${r['type']}'] =
              (parNature['${r['type']}'] ?? 0) + n(r['reliquat']);
        }
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KpiGrilleSigh(kpis: sortie.kpis([
                KpiSigh(
                    libelle: 'Factures avec reliquat',
                    valeur: nombre(rows.length),
                    icone: LucideIcons.handCoins,
                    ton: TonSigh.attention),
                KpiSigh(
                    libelle: 'Montant total des reliquats',
                    valeur: money(total),
                    icone: LucideIcons.wallet,
                    ton: TonSigh.danger),
                KpiSigh(
                    libelle: 'Reliquat moyen',
                    valeur: money(rows.isEmpty ? 0 : total / rows.length),
                    icone: LucideIcons.calculator,
                    ton: TonSigh.neutre),
                KpiSigh(
                    libelle: 'Patients concernés',
                    valeur: nombre(patients),
                    icone: LucideIcons.users,
                    ton: TonSigh.info),
              ])),
              const SizedBox(height: 16),
              TableauSigh(
                titre: 'Reliquats en cours',
                colonnes: [
                  colNumero,
                  colDate,
                  colPatient,
                  ColonneTableau(cle: 'type', libelle: 'Nature'),
                  colMontant,
                  ColonneTableau(
                      cle: 'montantPaye',
                      libelle: 'Réglé',
                      droite: true,
                      texte: (f) => m(f['montantPaye'])),
                  colReliquat,
                  ColonneTableau(
                    cle: 'anciennete',
                    libelle: 'Ancienneté',
                    droite: true,
                    valeur: (f) => _jours(f, c.aujourdhui),
                    rendu: (_, f) {
                      final j = _jours(f, c.aujourdhui);
                      return Text('$j j',
                          style: TextStyle(
                              fontSize: 14,
                              height: 20 / 14,
                              fontWeight:
                                  j > milieu ? FontWeight.w600 : FontWeight.w400,
                              color: j > milieu
                                  ? JetonsShell.danger600
                                  : (j > bornes.borne1
                                      ? JetonsShell.warning600
                                      : JetonsShell.slate600),
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ]));
                    },
                  ),
                  // Le règlement différé accordé à l'émission (Direction, 01/12/2026) : la ligne reprend l'engagement, sa date promise ; le suivi se fait ici.
                  ColonneTableau(
                      cle: 'engagement',
                      libelle: 'Engagement',
                      texte: (f) {
                        if (f['engagement'] is! Map) return '—';
                        // L'ÉCHÉANCIER À PLUSIEURS ÉCHÉANCES (06/12/2026) : le nombre d'échéances, celles déjà couvertes par les règlements, celles en retard.
                        final ech = echeancesDeFacture(f);
                        if (ech.isEmpty) return 'avant le ${dateDe((f['engagement'] as Map)['date'])}';
                        final etat = etatEcheancier(ech, regleDepuis: regleDepuisEngagement(f), aujourdhui: iso(c.aujourdhui));
                        final retard = etat.where((e) => e.etat == 'en_retard').length;
                        final prochaine = etat.where((e) => e.etat != 'soldee').firstOrNull;
                        return '${nombre(ech.length)} échéance(s)${prochaine == null ? '' : ' — prochaine le ${dateDe(prochaine.date)} (${money(prochaine.montant - prochaine.regle)})'}${retard == 0 ? '' : ' — ${nombre(retard)} en retard'}';
                      }),
                ],
                lignes: rows,
                taillePage: 15,
                triInitial: 'reliquat',
                sensInitial: 'desc',
                nomExport: 'reliquats',
                messageVide:
                    'Aucun reliquat en cours : toutes les factures sont soldées.',
                filtres: [
                  FiltreTableau(nom: 'type', libelle: 'Nature', options: [
                    for (final x in naturesFactureListe) OptionChamp(x)
                  ])
                ],
                alClicLigne: (f) => afficherTiroir<void>(context,
                    titre: '${f['numero']}',
                    sousTitre: '${f['patient'] ?? ''}',
                    corps: detailFacture(f)),
                actions: [
                  if (c.droit.editer)
                    BoutonSigh(
                        libelle: 'Encaisser un reliquat',
                        icone: LucideIcons.banknote,
                        taille: TailleBouton.sm,
                        onPressed: () => c.aller('m8-paiements')),
                ],
                actionsLigne: (ctx, f) => [
                  // ENCAISSER LE SOLDE (06/12/2026) : la porte de « Paiements », en un ou plusieurs versements de modes différents ; une écriture, donc absente sans le droit.
                  if (c.droit.editer)
                    BoutonSigh(
                        key: Key('reliquats:encaisser:${f['id']}'),
                        libelle: 'Encaisser',
                        icone: LucideIcons.banknote,
                        taille: TailleBouton.sm,
                        onPressed: () => ouvrirEncaissementFacture(ctx, f)),
                  // Un engagement ENGAGE le patient et « insolvable » change le statut de la créance : ce sont des écritures.
                  if (c.droit.editer && !aEngagementALEmission(f))
                    BoutonIcone(
                        icone: LucideIcons.handshake,
                        libelle: 'Engagement de paiement',
                        onPressed: () => _engagement(ctx, col, f)),
                  if (c.droit.editer)
                    BoutonIcone(
                        icone: LucideIcons.userRoundX,
                        libelle: 'Déclarer insolvable',
                        onPressed: () => _insolvable(ctx, col, f)),
                  BoutonIcone(
                      icone: LucideIcons.printer,
                      libelle: 'Imprimer la facture',
                      onPressed: () => imprimerFacture(ctx, f)),
                ],
              ),
              const SizedBox(height: 16),
              LayoutBuilder(builder: (context, k) {
                final deux = k.maxWidth >= 1024;
                final l = deux ? (k.maxWidth - 16) / 2 : k.maxWidth;
                return Wrap(spacing: 16, runSpacing: 16, children: [
                  SizedBox(
                      width: l,
                      child: CarteSigh(
                          titre: 'Reliquats par ancienneté',
                          child: GraphiqueBarres(
                              horizontal: true,
                              hauteur: 240,
                              etiquettes: [
                                for (final t in tranches) t.$1
                              ],
                              series: [
                                SerieGraphique(
                                    'Montant',
                                    [
                                      for (final t in tranches)
                                        rows.where((f) {
                                          final j = _jours(f, c.aujourdhui);
                                          return j >= t.$2 && j < t.$3;
                                        }).fold<num>(
                                            0, (a, r) => a + n(r['reliquat']))
                                    ],
                                    couleur: JetonsShell.warning500)
                              ]))),
                  SizedBox(
                      width: l,
                      child: CarteSigh(
                          titre: 'Reliquats par nature de prestation',
                          child: GraphiqueAnneau(
                              etiquettes: parNature.keys.toList(),
                              valeurs: parNature.values.toList()))),
                ]);
              }),
            ]);
      },
    ),
    );
  }

  /// Engagement de paiement : écrit et signé, vaut reconnaissance de dette ; la créance reste inscrite jusqu'à son règlement effectif.
  void _engagement(BuildContext ctx, CollectionMagasin col, Fiche f) {
    final c = ContexteEcran.of(ctx);
    final dans30 = c.aujourdhui.add(Duration(days: seuilClinique(c.magasin, 'caisse.delaiEngagementPaiementJours', c.aujourdhui)));
    final form = ControleurFormulaire([
      champModaliteEngagement(),
      champDateEngagement(libelle: 'Date de règlement promise'),
      champTranchesEngagement(condition: (controle: 'modalite', quand: ['echeancier'])),
      // L'ÉCHÉANCIER (06/12/2026) : une échéance par ligne « date ; montant ». Proposé d'après le nombre de tranches et le pas réglé, il se CORRIGE échéance par échéance ;
      // son total doit égaler le reste dû.
      const ChampDef(
          nom: 'echeances',
          libelle: 'Échéances (une par ligne : date ; montant)',
          type: TypeChamp.textarea,
          lignes: 4,
          col: ColChamp.plein,
          condition: (controle: 'modalite', quand: ['echeancier']),
          aide: 'Proposées à parts égales ; modifiables. Leur total doit égaler le reste dû.'),
      const ChampDef(nom: 'recuPar', libelle: 'Engagement reçu par', requis: true),
      ChampDef(
          nom: 'observation',
          libelle: 'Observation',
          type: TypeChamp.textarea,
          lignes: 2,
          col: ColChamp.plein),
    ], {
      'dateEngagement': iso(dans30),
      'tranches': '1',
      'recuPar': acteur(c).nom
    });
    final pas = seuilClinique(c.magasin, 'caisse.pasEcheancierReliquatJours', c.aujourdhui);
    String proposition() => [
          for (final e in proposerEcheancier(montant: n(f['reliquat']), nombre: int.tryParse('${form['tranches']}'.trim()) ?? 1, premiere: '${form['dateEngagement'] ?? ''}', pasJours: pas))
            '${dateDe(e.date)} ; ${e.montant.round()}'
        ].join('\n');
    var derniere = '';
    form.addListener(() {
      if (form['modalite'] != 'echeancier') return;
      final actuelle = '${form['echeances'] ?? ''}';
      final p = proposition();
      // La proposition suit le nombre de tranches et la première date TANT QUE le comptable n'a pas corrigé les échéances à la main.
      if (p != derniere && (actuelle.trim().isEmpty || actuelle == derniere)) {
        derniere = p;
        form.poser('echeances', p);
      }
    });
    afficherModale<void>(ctx,
        titre: 'Engagement de paiement',
        sousTitre: '${f['patient']} — ${money(f['reliquat'])} dus',
        taille: TailleModale.lg,
        corps: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              DescListeSigh([
                ('Facture', f['numero']),
                ('Patient', f['patient']),
                ('Montant dû', money(f['reliquat'])),
                ('Ancienneté', '${_jours(f, c.aujourdhui)} jours')
              ]),
              const SizedBox(height: 12),
              FormulaireSigh(controleur: form),
              const SizedBox(height: 12),
              const NoteSigh(
                  'L’engagement est écrit et signé : il vaut reconnaissance de dette. La créance reste inscrite jusqu’à son règlement effectif.'),
            ]),
        pied: (fermer) => [
              BoutonSigh(
                  libelle: 'Annuler',
                  variante: VarianteBouton.secondaire,
                  onPressed: fermer),
              BoutonSigh(
                  libelle: 'Enregistrer et éditer',
                  icone: LucideIcons.handshake,
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) return;
                    final echeancier = v['modalite'] == 'echeancier';
                    final echeances = echeancier ? lireEcheancier('${v['echeances'] ?? ''}') : const <Echeance>[];
                    if (echeancier) {
                      final refus = refusEcheancier(echeances, reliquat: n(f['reliquat']));
                      if (refus != null) {
                        ToastsSigh.afficher(ctx, '${refus.code} : ${refus.motif}', type: TypeToast.erreur, detail: refus.geste, duree: const Duration(seconds: 10));
                        return;
                      }
                    }
                    final annuler = col.mettreAJour(f['id'], {
                      'engagement': {
                        ...engagementDeSaisie(echeancier ? {...v, 'tranches': '${echeances.length}', 'dateEngagement': echeances.first.date} : v,
                            montant: n(f['reliquat']), recuPar: '${v['recuPar']}', prisLe: iso(c.aujourdhui)),
                        if (echeancier) 'echeances': [for (final e in echeances) {'date': e.date, 'montant': e.montant}],
                      },
                      'insolvable': false,
                    });
                    fermer();
                    ToastsSigh.afficher(ctx,
                        'Engagement enregistré pour le ${dateDe(v['dateEngagement'])}.',
                        type: TypeToast.succes, annuler: annuler);
                    imprimerEngagement(ctx, col.parId(f['id'])!);
                  }),
            ]);
  }

  /// Faute de règlement, la créance bascule en client insolvable : elle reste due et tracée (RG-14), le motif est obligatoire et journalisé.
  Future<void> _insolvable(
      BuildContext ctx, CollectionMagasin col, Fiche f) async {
    final c = ContexteEcran.of(ctx);
    final motif = await confirmerAvecMotif(ctx,
        titre: 'Déclarer ${f['patient']} insolvable ?',
        message:
            'La créance de ${money(f['reliquat'])} reste inscrite et due : la déclaration ne l’efface pas. Elle signale que le recouvrement amiable a échoué et que le dossier passe au traitement contentieux. L’opération est journalisée.',
        libelleOk: 'Déclarer insolvable',
        dangereux: true);
    if (motif == null || !ctx.mounted) return;
    final annuler = col.mettreAJour(f['id'], {
      'insolvable': true,
      'motifInsolvabilite': motif,
      'declareLe': iso(c.aujourdhui),
      'declarePar': acteur(c).nom
    });
    ToastsSigh.afficher(ctx, '${f['patient']} déclaré(e) client insolvable.',
        type: TypeToast.attention,
        detail: 'La créance de ${money(f['reliquat'])} reste due.',
        annuler: annuler);
  }
}
