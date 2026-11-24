import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_installation.dart';
import '../../core/service_parametres.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../../sync/configuration_sync.dart' show ApplicateurConfiguration;
import '../../donnees/facture_tiers_poste.dart' show transmettreFactureTiers;
import '../../donnees/session_caisse_poste.dart' show SessionCaissePoste;
import '../../donnees/mecef_poste.dart';
import '../../donnees/boitier_usb_poste.dart';
import '../../donnees/normalisation_mecef.dart';
import '../m8/commun.dart' show ecrireAvoirEmis, idAvoirSuivant, naturesFactureListe;
import 'commun.dart';

// =====================================================================================================================
// mecef-dashboard
// =====================================================================================================================

/// `mecef-dashboard` — « Tableau de bord fiscal — MECeF » : supervision de l'émission et de la transmission des factures normalisées. SIMULATION :
/// les échanges avec le dispositif fiscal sont ceux de la maquette ; le boîtier physique attend le protocole de la Direction.
class EcranMecefTableauDeBord extends StatelessWidget with EcranMaquette {
  const EcranMecefTableauDeBord({super.key});

  /// L'ÉTAT DE LA CAISSE (décision AX, 23/11/2026) : les ventes encaissées pas encore normalisées, les avoirs en attente À PART ; un montant inconnu rend « Non calculable », jamais zéro.
  Widget _carteEtatCaisse(ContexteEcran c) {
    final e = etatCaisseMecef([
      for (final f in c.magasin.collection('factures').actives) PieceCaisseMecef.depuisJson(f),
    ], [
      for (final a in c.magasin.collection('avoirs').actives) AvoirCaisseMecef.depuisJson(a),
    ]);
    String montant(num? v, int nb) => nb == 0 ? money(0) : (v == null ? 'Non calculable' : money(v));
    return CarteSigh(
        key: const Key('mecef:etat-caisse'),
        titre: 'État de la caisse',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DescListeSigh([
            ('Ventes encaissées non normalisées', '${e.ventes}'),
            ('Montant encaissé non normalisé', montant(e.ventesMontant, e.ventes)),
            ('Avoirs en attente de certification (à part)', '${e.avoirs}'),
            ('Montant des avoirs en attente', montant(e.avoirsMontant, e.avoirs)),
          ]),
          if ((e.ventes > 0 && e.ventesMontant == null) || (e.avoirs > 0 && e.avoirsMontant == null)) ...[
            const SizedBox(height: 12),
            const NoteSigh('Non calculable : au moins une pièce n’a pas de montant connu. Le total n’est pas zéro, il n’est pas affirmé.', ton: TonSigh.attention, icone: LucideIcons.circleHelp),
          ],
        ]));
  }

  @override
  String get titre => 'Tableau de bord fiscal — MECeF';

  @override
  String get description =>
      'Supervision de l’émission et de la transmission des factures normalisées à l’administration fiscale.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('factures');
    final p = paramFiscal(c.magasin);
    final auj = c.aujourdhui;
    return ListenableBuilder(
      listenable: col,
      builder: (context, _) {
        final nn = normalisees(c.magasin);
        int nb(String s) => nn.where((f) => f['statutMecef'] == s).length;
        final validees = nn.where((f) => f['statutMecef'] == 'valide').toList();
        final jour = iso(auj);
        final emisAujourdhui =
            nn.where((f) => '${f['date']}'.startsWith(jour)).length;
        final tva = validees.fold<num>(
            0, (a, f) => a + tvaRegistre(n(f['montantTTC']), p));
        // L'AIB collecté est celui que CHAQUE pièce porte (le taux appliqué à sa date : barème arrêté ou repli), jamais un taux unique lu à la configuration.
        num aibPiece(Fiche f) {
          final porte = f['aibMontant'];
          if (porte is num) return porte;
          final t = f['aibTaux'];
          return t is num ? arrondiJs(decomposer(n(f['montantTTC']), p).ht * t / 100) : 0;
        }

        final aib = validees.fold<num>(0, (a, f) => a + aibPiece(f));
        final parNature = <String, int>{};
        for (final f in nn) {
          parNature['${f['type']}'] = (parNature['${f['type']}'] ?? 0) + 1;
        }
        final serie = parMois(nn, 'date', ref: auj);
        final declare = parMois(validees, 'date', champValeur: 'montantTTC', ref: auj);
        final tvaMois = [
          for (final v in declare.valeurs) arrondiJs(v * p.tauxTva / (100 + p.tauxTva))
        ];

        Widget deux(Widget a, Widget b) => LayoutBuilder(builder: (_, k) {
              final l = k.maxWidth >= 1024 ? (k.maxWidth - 16) / 2 : k.maxWidth;
              return Wrap(spacing: 16, runSpacing: 16, children: [
                SizedBox(width: l, child: a),
                SizedBox(width: l, child: b)
              ]);
            });

        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (nb('rejete') > 0 || nb('en_attente') > 0) ...[
                LayoutBuilder(builder: (_, k) {
                  final l = k.maxWidth >= 640 ? (k.maxWidth - 8) / 2 : k.maxWidth;
                  return Wrap(spacing: 8, runSpacing: 8, children: [
                    if (nb('rejete') > 0)
                      SizedBox(
                          width: l,
                          child: NoteSigh(
                              '${nb('rejete')} facture(s) rejetée(s) par le dispositif fiscal — correction et réémission requises.',
                              ton: TonSigh.danger,
                              icone: LucideIcons.fileX)),
                    if (nb('en_attente') > 0)
                      SizedBox(
                          width: l,
                          child: NoteSigh(
                              '${nb('en_attente')} facture(s) en attente de transmission.',
                              ton: TonSigh.attention,
                              icone: LucideIcons.clock)),
                  ]);
                }),
                const SizedBox(height: 16),
              ],
              KpiGrilleSigh(kpis: [
                KpiSigh(
                    libelle: 'Factures émises aujourd’hui',
                    valeur: nombre(emisAujourdhui),
                    icone: LucideIcons.filePlus),
                KpiSigh(
                    libelle: 'Factures validées',
                    valeur: nombre(validees.length),
                    icone: LucideIcons.fileCheck2,
                    ton: TonSigh.succes),
                KpiSigh(
                    libelle: 'En attente de transmission',
                    valeur: nombre(nb('en_attente')),
                    icone: LucideIcons.clock,
                    ton: TonSigh.attention),
                KpiSigh(
                    libelle: 'Factures refusées',
                    valeur: nombre(nb('rejete')),
                    icone: LucideIcons.fileX,
                    ton: TonSigh.danger),
                KpiSigh(
                    libelle: 'Montant total déclaré',
                    valeur: money(validees.fold<num>(0, (a, f) => a + n(f['montantTTC']))),
                    icone: LucideIcons.trendingUp,
                    ton: TonSigh.info),
                KpiSigh(
                    libelle: p.tauxTva != 0 ? 'TVA collectée' : 'AIB collecté',
                    valeur: money(p.tauxTva != 0 ? tva : aib),
                    icone: LucideIcons.landmark,
                    indice: p.tauxTva != 0
                        ? 'Taux ${p.tauxTva} %'
                        // Facture d'un patient : sans AIB (Direction de Baguidi, 16/11/2026, E3773) ; le montant est celui que les pièces portent (aucune après la décision).
                        : 'Facture patient sans AIB — TVA exonérée'),
                KpiSigh(
                    libelle: 'Taux de validation',
                    valeur: pourcent(nn.isEmpty ? 0 : validees.length / nn.length * 100),
                    icone: LucideIcons.percent,
                    ton: TonSigh.succes),
                KpiSigh(
                    libelle: 'Dernière synchronisation',
                    valeur: 'Aujourd’hui',
                    icone: LucideIcons.refreshCw,
                    ton: TonSigh.neutre,
                    indice: heure(auj)),
              ]),
              const SizedBox(height: 16),
              _carteEtatCaisse(c),
              const SizedBox(height: 16),
              deux(
                CarteSigh(
                    titre: 'Évolution des factures normalisées (12 mois)',
                    child: GraphiqueLigne(etiquettes: serie.etiquettes, series: [
                      SerieGraphique('Factures émises', serie.valeurs,
                          couleur: JetonsShell.navy900),
                    ])),
                CarteSigh(
                    titre: 'Statut des transmissions',
                    child: GraphiqueAnneau(
                        etiquettes: const ['Validées', 'En attente', 'Rejetées'],
                        valeurs: [nb('valide'), nb('en_attente'), nb('rejete')],
                        couleurs: const [
                          JetonsShell.success500,
                          JetonsShell.warning500,
                          JetonsShell.danger500
                        ])),
              ),
              const SizedBox(height: 16),
              deux(
                CarteSigh(
                    titre: 'Recettes déclarées et TVA (12 mois)',
                    child: GraphiqueBarres(etiquettes: declare.etiquettes, series: [
                      SerieGraphique('Montant déclaré', declare.valeurs,
                          couleur: JetonsShell.navy900),
                      SerieGraphique('TVA collectée', tvaMois,
                          couleur: JetonsShell.warning500),
                    ])),
                CarteSigh(
                    titre: 'Répartition par nature de facture',
                    child: GraphiqueAnneau(
                        etiquettes: parNature.keys.toList(),
                        valeurs: parNature.values.toList())),
              ),
              const SizedBox(height: 16),
              SectionSigh(
                titre: 'Accès rapides',
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: RaccourcisSigh(aller: c.aller, items: const [
                    RaccourciDef(
                        id: 'mecef-factures',
                        icone: LucideIcons.fileBadge,
                        libelle: 'Factures normalisées',
                        detail: 'Registre fiscal'),
                    RaccourciDef(
                        id: 'mecef-transmission',
                        icone: LucideIcons.send,
                        libelle: 'Transmission',
                        detail: 'File d’envoi et réponses'),
                    RaccourciDef(
                        id: 'mecef-avoirs',
                        icone: LucideIcons.undo2,
                        libelle: 'Avoirs & annulations',
                        detail: 'Rectifications'),
                    RaccourciDef(
                        id: 'mecef-config',
                        icone: LucideIcons.settings,
                        libelle: 'Configuration fiscale',
                        detail: 'IFU, RCCM, numérotation'),
                  ]),
                ),
              ),
            ]);
      },
    );
  }
}

// =====================================================================================================================
// mecef-factures
// =====================================================================================================================

/// `mecef-factures` — « Factures normalisées » : écran CALCULÉ. Une facture se corrige par un avoir, jamais par retouche.
class EcranMecefFactures extends StatelessWidget with EcranMaquette {
  const EcranMecefFactures({super.key});

  @override
  String get titre => 'Factures normalisées';

  @override
  String get description =>
      'Registre fiscal des factures normalisées, avec identifiant MECeF, montant déclaré et TVA collectée.';

  @override
  String get regle =>
      'Écran calculé : le registre reflète les factures émises et leur état de transmission. Une facture se corrige par un avoir, jamais par retouche — une pièce normalisée transmise à la DGI est définitive.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final p = paramFiscal(c.magasin);
    return ListenableBuilder(
      listenable: c.magasin.collection('factures'),
      builder: (context, _) {
        final rows = normalisees(c.magasin);
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KpiGrilleSigh(kpis: [
                KpiSigh(
                    libelle: 'Factures normalisées',
                    valeur: nombre(rows.length),
                    icone: LucideIcons.fileBadge),
                KpiSigh(
                    libelle: 'Montant déclaré',
                    valeur: money(rows.fold<num>(0, (a, f) => a + n(f['montantTTC']))),
                    icone: LucideIcons.trendingUp,
                    ton: TonSigh.info),
                KpiSigh(
                    libelle: 'TVA collectée',
                    valeur: money(rows.fold<num>(
                        0, (a, f) => a + tvaRegistre(n(f['montantTTC']), p))),
                    icone: LucideIcons.landmark,
                    ton: TonSigh.attention),
                KpiSigh(
                    libelle: 'Normalisées',
                    valeur: nombre(
                        rows.where((f) => f['statutMecef'] == 'valide').length),
                    icone: LucideIcons.fileCheck2,
                    ton: TonSigh.succes),
              ]),
              const SizedBox(height: 16),
              TableauSigh(
                titre: 'Registre des factures normalisées',
                taillePage: 15,
                triInitial: 'date',
                sensInitial: 'desc',
                nomExport: 'factures-normalisees',
                lignes: rows,
                filtres: [
                  FiltreTableau(
                      nom: 'statutMecef',
                      libelle: 'Statut fiscal',
                      options: optionsStatutMecef),
                  FiltreTableau(nom: 'type', libelle: 'Nature', options: [
                    for (final n in naturesFactureListe) OptionChamp(n),
                  ]),
                ],
                colonnes: [
                  colFacture(),
                  colDate(),
                  ColonneTableau(
                      cle: 'patient',
                      libelle: 'Client',
                      texte: (f) => '${f['patient'] ?? ''}',
                      rendu: (_, f) => Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('${f['patient'] ?? ''}',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: JetonsShell.slate800, fontSize: 14)),
                                Text('${f['patientCode'] ?? ''}',
                                    style: const TextStyle(
                                        fontFamily: 'LiberationMono',
                                        color: JetonsShell.slate400,
                                        fontSize: 12)),
                              ])),
                  ColonneTableau(
                      cle: 'type',
                      libelle: 'Nature',
                      texte: (f) => '${f['type'] ?? ''}',
                      rendu: (_, f) => BadgeSigh('${f['type'] ?? ''}', ton: TonSigh.navy)),
                  ColonneTableau(
                      cle: 'montantHT',
                      libelle: 'Montant HT',
                      droite: true,
                      valeur: (f) => htRegistre(n(f['montantTTC']), p),
                      texte: (f) => m(htRegistre(n(f['montantTTC']), p))),
                  colTva(p),
                  colMontantTtc(),
                  colStatut(),
                ],
                alClicLigne: (f) => _consulter(context, f, p),
                actionsLigne: (ctx, f) => [
                  BoutonIcone(
                      icone: LucideIcons.eye,
                      libelle: 'Consulter',
                      onPressed: () => _consulter(ctx, f, p)),
                  BoutonIcone(
                      icone: LucideIcons.printer,
                      libelle: 'Imprimer la facture normalisée',
                      onPressed: () => imprimerFactureNormalisee(ctx, f)),
                ],
              ),
            ]);
      },
    );
  }

  void _consulter(BuildContext ctx, Fiche f, ParamFiscal p) {
    final ttc = n(f['montantTTC']);
    final ht = htRegistre(ttc, p);
    final tva = ttc - ht;
    afficherTiroir<void>(ctx,
        titre: '${f['numero']}',
        sousTitre: '${numeroMecefAffiche(f, 'Non transmise')} — ${dateDe(f['date'])}',
        largeurMax: 672,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          KpiGrilleSigh(colonnes: 2, kpis: [
            KpiSigh(
                libelle: 'Montant TTC',
                valeur: money(ttc),
                icone: LucideIcons.receipt),
            KpiSigh(
                libelle: 'TVA collectée',
                valeur: money(tva),
                icone: LucideIcons.landmark,
                ton: TonSigh.attention),
          ]),
          const SizedBox(height: 16),
          DescListeSigh([
            ('N° facture', '${f['numero']}'),
            (
              'Identifiant MECeF',
              f['numeroMecef'] != null
                  ? numeroMecefAffiche(f)
                  : const BadgeSigh('Non attribué', ton: TonSigh.attention)
            ),
            ('Date d’émission', dateDe(f['date'])),
            ('Client', f['patient']),
            ('Dossier', f['patientCode']),
            ('Nature', f['type']),
            ('Montant HT', money(ht)),
            ('TVA (${p.tauxTva} %)', money(tva)),
            ('Montant TTC', money(ttc)),
            ('Statut de transmission', badgeStatut(f['statutMecef'])),
            ('IFU émetteur', IdentiteClinique.ifu),
            ('RCCM', IdentiteClinique.rccm),
          ]),
          if (f['statutMecef'] == 'rejete') ...[
            const SizedBox(height: 16),
            NoteSigh(
                'Facture refusée${f['codeRetour'] != null ? ' (${f['codeRetour']})' : ''}${f['motifRefusMecef'] != null ? ' : ${f['motifRefusMecef']}' : ''}. Une correction puis une retransmission sont nécessaires avant archivage définitif.',
                ton: TonSigh.danger,
                icone: LucideIcons.fileX),
          ],
          if (f['statutMecef'] == 'a_verifier') ...[
            const SizedBox(height: 16),
            const NoteSigh(
                'Réponse perdue : la vente a peut-être été émise. « Reprendre sans doubler » lit l’appareil et ne rejoue jamais l’émission.',
                ton: TonSigh.attention,
                icone: LucideIcons.circleHelp),
          ],
          if (f['statutMecef'] == 'expiree') ...[
            const SizedBox(height: 16),
            const NoteSigh(
                'Facture expirée avant confirmation : la vente se renormalise.',
                ton: TonSigh.danger,
                icone: LucideIcons.clock),
          ],
        ]),
        pied: (_) => [
              BoutonSigh(
                  libelle: 'Imprimer',
                  icone: LucideIcons.printer,
                  onPressed: () => imprimerFactureNormalisee(ctx, f))
            ]);
  }
}

// =====================================================================================================================
// mecef-transmission
// =====================================================================================================================

/// `mecef-transmission` — « Transmission & réponses » : le journal de transmission est une PREUVE ; un rejet se traite en corrigeant puis en retransmettant.
class EcranMecefTransmission extends StatefulWidget with EcranMaquette {
  const EcranMecefTransmission({super.key});

  @override
  String get titre => 'Transmission & réponses';

  @override
  String get description =>
      'File d’envoi vers le dispositif fiscal, suivi des réponses, codes de retour et nouvelles tentatives.';

  @override
  String get regle =>
      'Écran calculé : le journal de transmission est une preuve. Il s’alimente des envois effectués et ne se modifie pas ; un rejet se traite en corrigeant la facture puis en retransmettant.';

  @override
  State<EcranMecefTransmission> createState() => _EtatTransmission();
}

class _EtatTransmission extends State<EcranMecefTransmission> {
  /// La file de supervision : les ventes de la caisse ET les factures à une entreprise (17/11/2026), qui suivent le MÊME circuit (en attente → certifiée / rejetée). Une facture à une
  /// entreprise porte le nom de l'acheteur à la place du patient : la colonne « Client » le lit.
  List<Fiche> _par(Magasin mag, String s) => [
        ...normalisees(mag),
        for (final f in mag.collection(colFacturesTiers).actives)
          if (f['statutMecef'] != null) {...f, 'patient': f['acheteurNom']}
      ].where((f) => f['statutMecef'] == s).toList();

  /// « Synchroniser maintenant » : tant qu'aucun adaptateur n'est configuré (lot L3), refuse en nommant et n'écrit rien (aucun numéro fabriqué).
  Future<void> _synchroniser(ContexteEcran c) async {
    final mag = c.magasin;
    final att = _par(mag, 'en_attente');
    if (att.isEmpty) {
      ToastsSigh.afficher(context, 'Aucune facture en attente de transmission.');
      return;
    }
    // Lot L3 : sans adaptateur configuré, AUCUN tirage et aucun numéro fabriqué ; les ventes restent en attente de certification. L'envoi d'un lot par un
    // adaptateur configuré (boîtier ou e-MECeF) est asynchrone et reste à écrire (lot M3).
    final ad = adaptateurDuPoste(mag, c.aujourdhui);
    final refus = ad.refus;
    if (refus != null) {
      ToastsSigh.afficher(context, '${refus.code} : ${refus.motif}',
          type: TypeToast.attention,
          detail: refus.geste,
          duree: const Duration(seconds: 9));
    }
  }

  /// « Normaliser » et « Corriger et retransmettre » : la NORMALISATION de la vente (E2299). Refus nommés du domaine (déjà normalisée, droit de
  /// retransmettre, acheteur, montants) ; aucun appareil n'est branché (lot L3) : la vente reste en attente de certification, sans numéro, et le refus
  /// `MECEF_NON_CONFIGURE` se dit.
  void _normaliser(ContexteEcran c, Fiche f, {required bool reemission}) {
    final mag = c.magasin;
    // Une facture à une entreprise suit le même circuit par SA fonction (acheteur et AIB portés par la pièce, aucun encaissement exigé, collection `facturesTiers`).
    if (f['type'] == typeFactureTiersPayeur) {
      transmettreFactureTiers(mag, '${f['id']}', role: c.role, maintenant: c.aujourdhui, fileul: ServiceInstallation.de(mag).rattache, gestes: gestesEcran(c)).then((r) {
        if (!mounted) return;
        if (!r.ecrit) {
          ToastsSigh.afficher(context, '${r.refus?.code} : ${r.refus?.motif}', type: TypeToast.erreur, detail: r.refus?.geste, duree: const Duration(seconds: 9));
        } else if (r.certifiee) {
          ToastsSigh.afficher(context, 'Facture à une entreprise certifiée.', type: TypeToast.succes, detail: '${r.fiche?['numeroMecef']}', annuler: r.annuler);
        } else {
          ToastsSigh.afficher(context, '${r.refus?.code} : ${r.refus?.motif}', type: r.enAttente ? TypeToast.attention : TypeToast.erreur, detail: r.refus?.geste, duree: const Duration(seconds: 9));
        }
        setState(() {});
      });
      return;
    }
    final refus = refusRetransmission(f, c.role, gestes: gestesEcran(c));
    if (refus != null) {
      ToastsSigh.afficher(context, '${refus.code} : ${refus.motif}',
          type: TypeToast.erreur,
          detail: refus.geste,
          duree: const Duration(seconds: 9));
      return;
    }
    final col = mag.collection('factures');
    final annulations = <VoidCallback>[];
    if (f['statutMecef'] != 'en_attente') {
      annulations.add(col.mettreAJour(
          f['id'], {'retransmissions': (n(f['retransmissions']).toInt()) + 1}));
    }
    final r = normaliserVente(mag, '${f['id']}', maintenant: c.aujourdhui);
    if (!r.ok) {
      for (final u in annulations.reversed) {
        u();
      }
      // Un refus des montants a écrit la pièce « refusée » : la retransmission compte, le refus se dit.
      ToastsSigh.afficher(context, '${r.code} : ${r.motif}',
          type: TypeToast.erreur,
          detail: r.geste,
          duree: const Duration(seconds: 9));
      setState(() {});
      return;
    }
    annulations.add(r.annuler);
    if (reemission) annulations.add(col.mettreAJour(f['id'], {'reemise': true}));
    setState(() {});
    ToastsSigh.afficher(
        context,
        reemission ? 'Facture retransmise et normalisée.' : 'Facture normalisée.',
        type: TypeToast.succes,
        detail: r.numero,
        annuler: () {
          for (final u in annulations.reversed) {
            u();
          }
          setState(() {});
        });
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final mag = c.magasin;
    final p = paramFiscal(mag);
    final att = _par(mag, 'en_attente'),
        rej = _par(mag, 'rejete'),
        ver = [..._par(mag, 'a_verifier'), ..._par(mag, 'expiree')],
        val = _par(mag, 'valide');
    final total = normalisees(mag).length + mag.collection(colFacturesTiers).actives.where((f) => f['statutMecef'] != null).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      KpiGrilleSigh(kpis: [
        KpiSigh(
            libelle: 'En attente d’envoi',
            valeur: nombre(att.length),
            icone: LucideIcons.clock,
            ton: TonSigh.attention),
        KpiSigh(
            libelle: 'À vérifier',
            valeur: nombre(_par(mag, 'a_verifier').length),
            icone: LucideIcons.circleHelp,
            ton: TonSigh.attention),
        KpiSigh(
            libelle: 'Transmissions réussies',
            valeur: nombre(val.length),
            icone: LucideIcons.circleCheck,
            ton: TonSigh.succes),
        KpiSigh(
            libelle: 'Refusées à corriger',
            valeur: nombre(rej.length),
            icone: LucideIcons.fileX,
            ton: TonSigh.danger),
        KpiSigh(
            libelle: 'Taux de réussite',
            valeur: pourcent(total == 0 ? 0 : val.length / total * 100),
            icone: LucideIcons.percent,
            ton: TonSigh.info),
      ]),
      const SizedBox(height: 16),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (c.droit.editer)
          BoutonSigh(
              libelle: 'Synchroniser maintenant',
              icone: LucideIcons.refreshCw,
              onPressed: () => _synchroniser(c)),
        lienVers('Journal des transactions', () => c.aller('mecef-journal')),
      ]),
      const SizedBox(height: 16),
      OngletsSigh(onglets: [
        OngletDef(
            id: 'attente',
            libelle: 'En attente',
            compte: att.length,
            construire: (ctx) => TableauSigh(
                  lignes: att,
                  taillePage: 12,
                  triInitial: 'date',
                  sensInitial: 'desc',
                  nomExport: 'mecef-en-attente',
                  messageVide: 'Aucune facture en attente de transmission.',
                  colonnes: [
                    colFacture(),
                    colDate(),
                    const ColonneTableau(cle: 'patient', libelle: 'Client'),
                    colMontantTtc(),
                    colTva(p),
                    colStatut(),
                  ],
                  actionsLigne: (_, f) => [
                    if (c.droit.editer)
                      BoutonSigh(
                          libelle: 'Normaliser',
                          icone: LucideIcons.send,
                          taille: TailleBouton.sm,
                          onPressed: () => _normaliser(c, f, reemission: false))
                  ],
                )),
        OngletDef(
            id: 'rejets',
            libelle: 'Rejets',
            compte: rej.length,
            construire: (ctx) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (rej.isNotEmpty) ...[
                        const NoteSigh(
                            'Chaque rejet doit être corrigé puis réémis. Le code de retour du dispositif fiscal précise la nature de l’anomalie.',
                            ton: TonSigh.danger,
                            icone: LucideIcons.fileX),
                        const SizedBox(height: 12),
                      ],
                      TableauSigh(
                        lignes: rej,
                        taillePage: 12,
                        triInitial: 'date',
                        sensInitial: 'desc',
                        nomExport: 'mecef-refusees',
                        messageVide: 'Aucune facture refusée à traiter.',
                        colonnes: [
                          colFacture(),
                          colDate(),
                          const ColonneTableau(cle: 'patient', libelle: 'Client'),
                          colMontantTtc(),
                          ColonneTableau(
                              cle: 'codeRetour',
                              libelle: 'Code de retour',
                              texte: (f) => '${f['codeRetour'] ?? 'E-000'}',
                              rendu: (_, f) {
                                final code = codesRejet
                                    .where((x) => x.$1 == f['codeRetour'])
                                    .firstOrNull;
                                return Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text('${f['codeRetour'] ?? 'E-000'}',
                                          style: const TextStyle(
                                              fontFamily: 'LiberationMono',
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: JetonsShell.danger700)),
                                      Text(code?.$2 ?? 'Anomalie non qualifiée',
                                          style: const TextStyle(
                                              fontSize: 12,
                                              color: JetonsShell.slate500)),
                                    ]);
                              }),
                        ],
                        actionsLigne: (_, f) => [
                          if (c.droit.editer)
                            BoutonSigh(
                                libelle: 'Corriger et retransmettre',
                                icone: LucideIcons.repeat,
                                taille: TailleBouton.sm,
                                variante: VarianteBouton.secondaire,
                                onPressed: () =>
                                    _normaliser(c, f, reemission: true))
                        ],
                      ),
                    ])),
        OngletDef(
            id: 'averifier',
            libelle: 'À vérifier',
            compte: ver.length,
            construire: (ctx) => TableauSigh(
                  lignes: ver,
                  taillePage: 12,
                  triInitial: 'date',
                  sensInitial: 'desc',
                  nomExport: 'mecef-a-verifier',
                  messageVide: 'Aucune vente à vérifier ni expirée.',
                  colonnes: [
                    colFacture(),
                    colDate(),
                    const ColonneTableau(cle: 'patient', libelle: 'Client'),
                    colMontantTtc(),
                    colStatut(),
                    ColonneTableau(
                        cle: 'codeRetour',
                        libelle: 'Motif',
                        texte: (f) =>
                            '${f['codeRetour'] ?? ''}${f['motifRefusMecef'] != null ? ' : ${f['motifRefusMecef']}' : ''}',
                        rendu: (_, f) => Text(
                            '${f['codeRetour'] ?? ''}${f['motifRefusMecef'] != null ? ' : ${f['motifRefusMecef']}' : ''}',
                            style: const TextStyle(
                                fontSize: 12, color: JetonsShell.slate600))),
                  ],
                  // Une vente EXPIRÉE se renormalise ; une vente À VÉRIFIER se reprend sans doubler : la reprise lit l'appareil, et ce poste n'a
                  // aucun appareil branché (journal des émissions de la maquette non porté). La commande est ABSENTE, pas grisée.
                  actionsLigne: (_, f) => [
                    if (c.droit.editer && f['statutMecef'] == 'expiree')
                      BoutonSigh(
                          libelle: 'Renormaliser',
                          icone: LucideIcons.repeat,
                          taille: TailleBouton.sm,
                          variante: VarianteBouton.secondaire,
                          onPressed: () => _normaliser(c, f, reemission: false))
                  ],
                )),
        OngletDef(
            id: 'validees',
            libelle: 'Transmissions réussies',
            compte: val.length,
            construire: (ctx) => TableauSigh(
                  lignes: val,
                  taillePage: 12,
                  triInitial: 'date',
                  sensInitial: 'desc',
                  nomExport: 'mecef-validees',
                  colonnes: [
                    colFacture(),
                    colDate(),
                    const ColonneTableau(cle: 'patient', libelle: 'Client'),
                    colMontantTtc(),
                    colTva(p),
                    ColonneTableau(
                        cle: 'codeRetour',
                        libelle: 'Réponse',
                        texte: (f) => '${f['codeRetour'] ?? 'OK-200'}',
                        rendu: (_, f) => BadgeSigh('${f['codeRetour'] ?? 'OK-200'}',
                            ton: TonSigh.succes)),
                  ],
                )),
      ]),
    ]);
  }
}

// =====================================================================================================================
// mecef-avoirs
// =====================================================================================================================

/// `mecef-avoirs` — « Avoirs & annulations » : une facture normalisée transmise ne se supprime pas, sa rectification passe par un avoir. Troisième canal d'avoir de
/// la maquette (écart E12/E15) : transmis et validé d'office, sans contrôle du cumul.
class EcranMecefAvoirs extends StatelessWidget with EcranMaquette {
  const EcranMecefAvoirs({super.key});

  @override
  String get titre => 'Avoirs & annulations';

  @override
  String get description =>
      'Émission des avoirs rectificatifs et suivi des factures annulées auprès de l’administration fiscale.';

  @override
  String get regle =>
      'Une facture normalisée transmise ne peut être supprimée : sa rectification passe obligatoirement par l’émission d’un avoir.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('avoirs');
    final colTiers = c.magasin.collection(colAvoirsTiersAncienne);
    final p = paramFiscal(c.magasin);
    return ListenableBuilder(
      listenable: Listenable.merge([col, colTiers]),
      builder: (context, _) {
        // Le registre fiscal des avoirs : ceux de la caisse ET ceux des factures à une entreprise (même série de numéros, même circuit de régularisation).
        final rows = [...col.actives, ...colTiers.actives];
        final annulees = c.magasin
            .collection('factures')
            .actives
            .where((f) => f['annulee'] == true)
            .length;
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KpiGrilleSigh(kpis: [
                KpiSigh(
                    libelle: 'Avoirs émis',
                    valeur: nombre(rows.length),
                    icone: LucideIcons.undo2),
                KpiSigh(
                    libelle: 'Montant des avoirs',
                    valeur: money(rows.fold<num>(0, (a, r) => a + n(r['montant']))),
                    icone: LucideIcons.wallet,
                    ton: TonSigh.attention),
                KpiSigh(
                    libelle: 'TVA régularisée',
                    valeur: money(rows.fold<num>(
                        0, (a, r) => a + tvaRegistre(n(r['montant']), p))),
                    icone: LucideIcons.landmark,
                    ton: TonSigh.info),
                KpiSigh(
                    libelle: 'Factures annulées',
                    valeur: nombre(annulees),
                    icone: LucideIcons.fileX,
                    ton: TonSigh.danger),
              ]),
              const SizedBox(height: 16),
              TableauSigh(
                titre: 'Registre des avoirs',
                taillePage: 12,
                triInitial: 'date',
                sensInitial: 'desc',
                nomExport: 'avoirs-mecef',
                messageVide: 'Aucun avoir émis.',
                indiceVide: 'Un avoir rectifie une facture normalisée déjà transmise.',
                lignes: rows,
                colonnes: [
                  ColonneTableau(
                      cle: 'reference',
                      libelle: 'N° avoir',
                      sansCoupure: true,
                      texte: (a) => '${a['reference']}',
                      rendu: (_, a) => Text('${a['reference']}',
                          style: const TextStyle(
                              fontFamily: 'LiberationMono',
                              fontSize: 12,
                              fontWeight: FontWeight.w600))),
                  ColonneTableau(
                      cle: 'numeroMecef',
                      libelle: 'Identifiant MECeF',
                      sansCoupure: true,
                      texte: (a) => numeroMecefAffiche(a),
                      rendu: (_, a) => Text(numeroMecefAffiche(a),
                          style: const TextStyle(
                              fontFamily: 'LiberationMono',
                              fontSize: 12,
                              color: JetonsShell.slate500))),
                  ColonneTableau(
                      cle: 'date',
                      libelle: 'Date',
                      sansCoupure: true,
                      texte: (a) => dateDe(a['date'])),
                  ColonneTableau(
                      cle: 'factureNumero',
                      libelle: 'Facture rectifiée',
                      sansCoupure: true,
                      texte: (a) => '${a['factureNumero'] ?? ''}',
                      rendu: (_, a) => Text('${a['factureNumero'] ?? ''}',
                          style: const TextStyle(
                              fontFamily: 'LiberationMono', fontSize: 12))),
                  const ColonneTableau(cle: 'patient', libelle: 'Client'),
                  ColonneTableau(
                      cle: 'montant',
                      libelle: 'Montant',
                      droite: true,
                      texte: (a) => m(a['montant']),
                      rendu: (_, a) => Text('− ${m(a['montant'])}',
                          style: const TextStyle(
                              color: JetonsShell.danger600,
                              fontSize: 14,
                              fontWeight: FontWeight.w600))),
                  const ColonneTableau(cle: 'motif', libelle: 'Motif'),
                  ColonneTableau(
                      cle: 'statutMecef',
                      libelle: 'Statut',
                      texte: (a) => statutsMecef['${a['statutMecef']}']?.$1 ?? '—',
                      rendu: (_, a) => badgeStatut(a['statutMecef'])),
                ],
                actionsLigne: (ctx, a) => [
                  BoutonIcone(
                      icone: LucideIcons.printer,
                      libelle: 'Imprimer l’avoir',
                      onPressed: () => _imprimer(ctx, a, p)),
                ],
                actions: [
                  if (c.droit.editer)
                    BoutonSigh(
                        libelle: 'Émettre un avoir',
                        icone: LucideIcons.plus,
                        taille: TailleBouton.sm,
                        onPressed: () => _ouvrir(context, c)),
                ],
              ),
            ]);
      },
    );
  }

  void _imprimer(BuildContext ctx, Fiche a, ParamFiscal p) {
    final c = ContexteEcran.of(ctx);
    final ttc = n(a['montant']);
    final ht = htRegistre(ttc, p);
    final tva = ttc - ht;
    afficherApercu(
        ctx,
        PieceA4(
          titre: 'Avoir sur facture normalisée',
          sousTitre: '${a['reference']} — rectifie la facture ${a['factureNumero']}',
          reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
          utilisateur: acteur(c).nom,
          edite: c.aujourdhui,
          cartouche: [
            ('N° avoir', '${a['reference']}'),
            ('Identifiant MECeF', numeroMecefAffiche(a)),
            ('Date', dateDe(a['date'])),
            ('Facture rectifiée', '${a['factureNumero']}'),
            ('Client', '${a['patient'] ?? ''}'),
            ('Motif', '${a['motif'] ?? ''}'),
          ],
          blocs: [
            BlocTableau(TableauEtat(colonnes: [
              ColonneEtat(libelle: 'Rubrique', valeur: (r) => r['k']),
              ColonneEtat(libelle: 'Montant', valeur: (r) => r['v'], droite: true),
            ], lignes: [
              {'k': 'Montant hors taxes de l’avoir', 'v': '− ${m(ht)}'},
              {'k': 'TVA (${p.tauxTva} %)', 'v': '− ${m(tva)}'},
              {'k': 'TOTAL DE L’AVOIR (TTC)', 'v': '− ${m(ttc)}'},
            ])),
            BlocTexte(
                'Motif de la rectification : ${a['motif']}${'${a['observations'] ?? ''}'.isNotEmpty ? ' — ${a['observations']}' : ''}'),
            BlocTexte(
                'Le présent avoir rectifie la facture normalisée ${a['factureNumero']} et a été transmis au dispositif de facturation électronique. Il vaut régularisation de la TVA correspondante.',
                italique: true),
          ],
          signatures: const [
            Signature('Le Comptable', qualite: PaiQualite.comptable),
            Signature('La Directrice Administrative', qualite: PaiQualite.daf),
          ],
        ));
  }

  void _ouvrir(BuildContext ctx, ContexteEcran c) {
    final mag = c.magasin;
    final valides = trierPar(
            normalisees(mag).where((f) => f['statutMecef'] == 'valide').toList(),
            (f) => f['date'],
            descendant: true)
        .take(200)
        .toList();
    if (valides.isEmpty) {
      ToastsSigh.afficher(ctx, 'Aucune facture validée à rectifier.',
          type: TypeToast.attention);
      return;
    }
    final f = ControleurFormulaire([
      ChampDef(
          nom: 'factureId',
          libelle: 'Facture à rectifier',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.plein,
          recherche: true,
          options: [
            for (final x in valides)
              OptionChamp('${x['id']}',
                  '${x['numero']} — ${x['patient']} — ${money(x['montantTTC'])}')
          ]),
      const ChampDef(
          nom: 'date',
          libelle: 'Date de l’avoir',
          type: TypeChamp.date,
          requis: true),
      const ChampDef(
          nom: 'montant',
          libelle: 'Montant de l’avoir (FCFA)',
          type: TypeChamp.nombre,
          requis: true),
      ChampDef(
          nom: 'motif',
          libelle: 'Motif de la rectification',
          type: TypeChamp.select,
          requis: true,
          options: [for (final x in motifsAvoirMecef) OptionChamp(x)]),
      const ChampDef(
          nom: 'observations',
          libelle: 'Observations',
          type: TypeChamp.textarea,
          col: ColChamp.plein,
          lignes: 2),
    ], {
      'date': iso(c.aujourdhui)
    });
    afficherModale<void>(ctx,
        titre: 'Émettre un avoir',
        sousTitre: 'Rectification d’une facture normalisée transmise',
        taille: TailleModale.lg,
        corps: FormulaireSigh(controleur: f),
        pied: (fermer) => [
              BoutonSigh(
                  libelle: 'Annuler',
                  variante: VarianteBouton.secondaire,
                  onPressed: fermer),
              BoutonSigh(
                  libelle: 'Émettre l’avoir',
                  icone: LucideIcons.undo2,
                  onPressed: () {
                    final v = f.valider();
                    if (v == null) {
                      ToastsSigh.afficher(
                          ctx, 'Le formulaire comporte des erreurs.',
                          type: TypeToast.erreur);
                      return;
                    }
                    final fac = valides
                        .where((x) => '${x['id']}' == '${v['factureId']}')
                        .firstOrNull;
                    // B10 : l'avoir MECeF APPELLE le moteur unique (plafond cumulé, montant > 0, ligne nommée, contre-passation) ;
                    // la transmission (simulation) en est la SUITE : le moteur écrit la pièce, ce geste lui pose l'identifiant MECeF.
                    final AvoirMecefEmis a;
                    final idAvoir = idAvoirSuivant(mag);
                    try {
                      a = avoirMecef(
                          facture: fac,
                          saisie: v,
                          avoirs: mag.collection('avoirs').actives,
                          facturesMere: mag.collection('facturesMere').actives,
                          idAvoir: idAvoir,
                          jour: iso(c.aujourdhui),
                          utilisateur: acteur(c).nom,
                          compteCreance: SessionCaissePoste.comptes(mag, c.aujourdhui).creditPatient);
                    } on RefusAvoirMecef catch (e) {
                      ToastsSigh.afficher(ctx, 'Avoir refusé.',
                          type: TypeToast.erreur,
                          detail: e.motif,
                          duree: const Duration(seconds: 9));
                      return;
                    }
                    // Lot L3 : sans adaptateur configuré, l'avoir est ÉMIS (la pièce existe, la contre-passation est écrite) mais n'a AUCUN numéro fiscal.
                    final ad = adaptateurDuPoste(mag, c.aujourdhui);
                    final refus = ad.refus;
                    final ecrit = ecrireAvoirEmis(mag, fac!, a.emission, idAvoir);
                    fermer();
                    if (refus == null) {
                      ToastsSigh.afficher(ctx,
                          'Avoir ${a.fiche['reference']} émis.',
                          type: TypeToast.succes, annuler: () {
                        for (final u in ecrit.annulations.reversed) {
                          u();
                        }
                      });
                    } else {
                      ToastsSigh.afficher(ctx,
                          'Avoir ${a.fiche['reference']} émis, en attente de certification.',
                          type: TypeToast.attention,
                          detail: '${refus.code} : ${refus.motif} ${refus.geste}',
                          duree: const Duration(seconds: 9),
                          annuler: () {
                        for (final u in ecrit.annulations.reversed) {
                          u();
                        }
                      });
                    }
                    _imprimer(ctx, ecrit.fiche, paramFiscal(mag));
                  }),
            ]);
  }
}

// =====================================================================================================================
// mecef-journal
// =====================================================================================================================

/// `mecef-journal` — « Journal des transactions fiscales » : lecture seule et IMMUABLE ; une facture erronée se corrige par un avoir.
class EcranMecefJournal extends StatelessWidget with EcranMaquette {
  const EcranMecefJournal({super.key});

  @override
  String get titre => 'Journal des transactions fiscales';

  @override
  String get description =>
      'Historique horodaté des transmissions, réponses du dispositif et codes de retour.';

  @override
  String get regle =>
      'Écran en lecture seule. Le journal des transactions fiscales est immuable : chaque ligne est certifiée par la machine électronique. Une facture erronée se corrige par un avoir, jamais par modification.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
      listenable: c.magasin.collection('factures'),
      builder: (context, _) {
        final rows = trierPar([
          for (final f in normalisees(c.magasin))
            <String, Object?>{
              'id': f['id'],
              'date': f['dateTransmission'] ?? f['date'],
              'facture': f['numero'],
              'numeroMecef': f['numeroMecef'],
              'patient': f['patient'],
              'montant': f['montantTTC'],
              'operation': f['reemise'] == true ? 'Réémission' : 'Transmission',
              'code': f['codeRetour'] ??
                  (f['statutMecef'] == 'valide'
                      ? 'OK-200'
                      : (f['statutMecef'] == 'rejete' ? 'E-000' : '—')),
              'statut': f['statutMecef'],
            }
        ], (r) => r['date'], descendant: true);
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KpiGrilleSigh(kpis: [
                KpiSigh(
                    libelle: 'Transactions enregistrées',
                    valeur: nombre(rows.length),
                    icone: LucideIcons.scrollText),
                KpiSigh(
                    libelle: 'Réussies',
                    valeur: nombre(rows.where((r) => r['statut'] == 'valide').length),
                    icone: LucideIcons.circleCheck,
                    ton: TonSigh.succes),
                KpiSigh(
                    libelle: 'Échouées',
                    valeur: nombre(rows.where((r) => r['statut'] == 'rejete').length),
                    icone: LucideIcons.circleX,
                    ton: TonSigh.danger),
                KpiSigh(
                    libelle: 'Réémissions',
                    valeur: nombre(rows.where((r) => r['operation'] == 'Réémission').length),
                    icone: LucideIcons.repeat,
                    ton: TonSigh.attention),
              ]),
              const SizedBox(height: 16),
              TableauSigh(
                titre: 'Journal fiscal',
                taillePage: 20,
                nomExport: 'journal-mecef',
                lignes: rows,
                filtres: [
                  FiltreTableau(
                      nom: 'statut',
                      libelle: 'Statut',
                      options: optionsStatutMecef),
                  FiltreTableau(nom: 'operation', libelle: 'Opération', options: [
                    OptionChamp('Transmission'),
                    OptionChamp('Réémission'),
                  ]),
                ],
                colonnes: [
                  ColonneTableau(
                      cle: 'date',
                      libelle: 'Horodatage',
                      sansCoupure: true,
                      texte: (r) => dateDe(r['date'])),
                  ColonneTableau(
                      cle: 'facture',
                      libelle: 'Facture',
                      sansCoupure: true,
                      texte: (r) => '${r['facture']}',
                      rendu: (_, r) => Text('${r['facture']}',
                          style: const TextStyle(
                              fontFamily: 'LiberationMono', fontSize: 12))),
                  ColonneTableau(
                      cle: 'numeroMecef',
                      libelle: 'Identifiant MECeF',
                      sansCoupure: true,
                      texte: (r) => numeroMecefAffiche(r),
                      rendu: (_, r) => Text(numeroMecefAffiche(r),
                          style: const TextStyle(
                              fontFamily: 'LiberationMono',
                              fontSize: 12,
                              color: JetonsShell.slate500))),
                  const ColonneTableau(cle: 'patient', libelle: 'Client'),
                  ColonneTableau(
                      cle: 'montant',
                      libelle: 'Montant',
                      droite: true,
                      texte: (r) => m(r['montant'])),
                  ColonneTableau(
                      cle: 'operation',
                      libelle: 'Opération',
                      texte: (r) => '${r['operation']}',
                      rendu: (_, r) => BadgeSigh('${r['operation']}',
                          ton: r['operation'] == 'Réémission'
                              ? TonSigh.attention
                              : TonSigh.navy)),
                  ColonneTableau(
                      cle: 'code',
                      libelle: 'Code de retour',
                      texte: (r) => '${r['code']}',
                      rendu: (_, r) => Text('${r['code']}',
                          style: TextStyle(
                              fontFamily: 'LiberationMono',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: r['statut'] == 'valide'
                                  ? JetonsShell.success700
                                  : (r['statut'] == 'rejete'
                                      ? JetonsShell.danger700
                                      : JetonsShell.slate500)))),
                  ColonneTableau(
                      cle: 'statut',
                      libelle: 'Statut',
                      texte: (r) => statutsMecef['${r['statut']}']?.$1 ?? '—',
                      rendu: (_, r) => badgeStatut(r['statut'])),
                ],
              ),
            ]);
      },
    );
  }
}

// =====================================================================================================================
// mecef-config
// =====================================================================================================================

/// `mecef-config` — « Configuration fiscale » : identifiants légaux, numérotation, régime de TVA, transmission. SIMULATION : l'enregistrement est
/// journalisé mais n'est pas relu par les écrans (écart E13) — les taux restent ceux du référentiel.
class EcranMecefConfig extends StatefulWidget with EcranMaquette {
  const EcranMecefConfig({super.key});

  @override
  String get titre => 'Configuration fiscale';

  @override
  String get description =>
      'Paramètres d’émission : identifiants légaux, numérotation, taux de TVA et préfixes.';

  @override
  String get regle =>
      'Ces paramètres alimentent automatiquement toutes les factures normalisées : ils ne doivent jamais être saisis facture par facture.';

  @override
  State<EcranMecefConfig> createState() => _EtatConfig();
}

class _EtatConfig extends State<EcranMecefConfig> {
  ControleurFormulaire? _f;
  ControleurFormulaire? _mode;
  ControleurFormulaire? _imprimante;
  ControleurFormulaire? _liaison;
  ResultatTestBoitier? _dernierTest;
  List<String>? _portsDetectes;
  bool _testEnCours = false;
  bool _pret = false;

  @override
  void dispose() {
    _f?.dispose();
    _mode?.dispose();
    _imprimante?.dispose();
    _liaison?.dispose();
    super.dispose();
  }

  /// LA LIAISON USB DU BOÎTIER (Direction, 24/11/2026 : le CC300 se branche en USB ; l'adresse ou le port se règlent à l'installation, jamais en dur). Cinq
  /// réglages de clinique datés (registre, famille `mecef`), réglés sous le même droit que le mode ; « Tester le boîtier » rend un état NOMMÉ et le garde au
  /// journal. L'émission reste non branchée : aucune commande du boîtier n'est publiée.
  Widget _carteBoitierUsb(ContexteEcran c) {
    final mag = c.magasin;
    final fileul = ServiceInstallation.de(mag).rattache;
    final peutRegler = !fileul && c.droit.editer && gestePeutEcran(c, gesteReglageMecef);
    // Le test ne règle rien (il lit l'adresse ou la liste des ports, puis écrit au journal) : il se fait aussi sur le poste de caisse rattaché.
    final peutTester = c.droit.editer && gestePeutEcran(c, gesteReglageMecef);
    final service = serviceParametres(mag, auteur: () => acteur(c).nom, horloge: () => c.aujourdhui);
    return ListenableBuilder(
        listenable: Listenable.merge([mag.collection(parCollectionParametres), mag.collection('audit')]),
        builder: (ctx, _) {
          final r = reglagesBoitierDuPoste(mag, c.aujourdhui);
          _liaison ??= ControleurFormulaire([
            ChampDef(
                nom: 'voie',
                libelle: 'Liaison USB du boîtier',
                type: TypeChamp.select,
                requis: true,
                col: ColChamp.plein,
                options: [for (final v in boitierVoies) OptionChamp(v, boitierLibellesVoies[v])]),
            const ChampDef(
                nom: 'adresse',
                libelle: 'Adresse locale du pilote',
                col: ColChamp.demi,
                indicatif: 'Adresse et port du pilote',
                aide: 'Valeur d’attente (pilote non officiel), à valider avec le pilote livré.',
                condition: (controle: 'voie', quand: [boitierVoiePiloteLocal])),
            const ChampDef(
                nom: 'chemin',
                libelle: 'Route de contrôle du pilote',
                col: ColChamp.demi,
                aide: 'À valider avec la documentation du pilote.',
                condition: (controle: 'voie', quand: [boitierVoiePiloteLocal])),
            const ChampDef(
                nom: 'port',
                libelle: 'Port série virtuel',
                col: ColChamp.demi,
                indicatif: 'COMn',
                aide: 'Le port créé par le pilote USB du constructeur, relevé à l’installation.',
                condition: (controle: 'voie', quand: [boitierVoiePortSerie])),
            ChampDef(
                nom: 'delai',
                libelle: 'Délai de réponse (secondes)',
                type: TypeChamp.nombre,
                requis: true,
                col: ColChamp.tiers,
                aide: 'Au moins $boitierDelaiMinSecondes s ; la borne haute est celle du registre des paramètres. Valeur d’attente, à valider.'),
          ], {'voie': r.voie, 'adresse': r.adresseLocale, 'chemin': r.cheminTest, 'port': r.portSerie, 'delai': '${r.delaiSecondes}'});
          final essais = essaisBoitier(mag);
          final t = _dernierTest;
          return CarteSigh(
              key: const Key('mecef:boitier-usb'),
              titre: 'Liaison USB du boîtier',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DescListeSigh([
                  ('Liaison', boitierLibellesVoies[r.voie] ?? r.voie),
                  if (r.cible.isNotEmpty) ('Cible', r.cible),
                  ('Délai de réponse', '${r.delaiSecondes} s'),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  const BadgeSigh('À valider : aucune spécification officielle du boîtier n’est publique', ton: TonSigh.attention),
                  if (r.delaiIgnore) const BadgeSigh('Délai réglé illisible : valeur d’attente appliquée', ton: TonSigh.attention),
                ]),
                const SizedBox(height: 8),
                const NoteSigh(
                    'L’émission des factures par le boîtier n’est pas branchée : son jeu de commandes n’est pas publié. Une vente encaissée reste en attente de certification, quel que soit l’état du boîtier.',
                    icone: LucideIcons.info),
                if (t != null) ...[
                  const SizedBox(height: 12),
                  NoteSigh('${t.libelle} (${t.code}) : ${t.motif} ${t.geste}',
                      key: const Key('mecef:boitier-usb:resultat'),
                      ton: t.repond ? TonSigh.succes : TonSigh.attention,
                      icone: t.repond ? LucideIcons.circleCheck : LucideIcons.plugZap),
                ],
                if (_portsDetectes != null) ...[
                  const SizedBox(height: 8),
                  Text(_portsDetectes!.isEmpty ? 'Aucun port série détecté sur ce poste.' : 'Ports détectés : ${_portsDetectes!.join(', ')}',
                      key: const Key('mecef:boitier-usb:ports'), style: const TextStyle(color: JetonsShell.slate700, fontSize: 13)),
                  if (peutRegler)
                    Wrap(spacing: 8, runSpacing: 4, children: [
                      for (final p in _portsDetectes!)
                        BoutonSigh(
                            libelle: 'Choisir $p',
                            variante: VarianteBouton.secondaire,
                            onPressed: () {
                              _liaison!.poser('voie', boitierVoiePortSerie);
                              _liaison!.poser('port', p);
                            }),
                    ]),
                ],
                if (essais.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('Journal des essais : ${essais.length} essai(s) — le dernier :',
                      style: const TextStyle(color: JetonsShell.slate700, fontSize: 12, fontWeight: FontWeight.w600)),
                  for (final e in essais.take(1))
                    Padding(
                        key: const Key('mecef:boitier-usb:dernier-essai'),
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                            '${dateFR(DateTime.parse('${e['dateHeure']}'))} ${'${e['dateHeure']}'.length >= 16 ? '${e['dateHeure']}'.substring(11, 16) : ''} — ${e['poste'] ?? ''} — ${e['utilisateur'] ?? ''} — ${(e['apres'] as Map?)?['libelle'] ?? e['reference']} (${e['reference']})',
                            style: const TextStyle(color: JetonsShell.slate700, fontSize: 13))),
                ],
                const SizedBox(height: 12),
                if (peutRegler) ...[FormulaireSigh(controleur: _liaison!), const SizedBox(height: 8)],
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (peutRegler)
                    BoutonSigh(
                        libelle: 'Enregistrer la liaison',
                        icone: LucideIcons.save,
                        onPressed: () {
                          final v = _liaison!.valider();
                          if (v == null) return;
                          final lu = num.tryParse('${v['delai']}'.trim().replaceAll(',', '.'));
                          final delai = lu != null && lu == lu.roundToDouble() ? lu.toInt() : null;
                          if (delai == null || delai < boitierDelaiMinSecondes) {
                            ToastsSigh.afficher(context, 'Délai de réponse refusé.',
                                type: TypeToast.erreur, detail: 'Un nombre entier de secondes, au moins $boitierDelaiMinSecondes.');
                            return;
                          }
                          final voie = '${v['voie']}';
                          final candidat = ReglagesBoitierUsb.depuisValeurs(
                              voie: voie, adresse: v['adresse'] ?? r.adresseLocale, chemin: v['chemin'] ?? r.cheminTest, port: v['port'] ?? r.portSerie, delai: delai);
                          final refus = candidat.reglee ? candidat.refus : null;
                          if (refus != null) {
                            ToastsSigh.afficher(context, '${refus.code} : ${refus.motif}', type: TypeToast.erreur, detail: refus.geste, duree: const Duration(seconds: 9));
                            return;
                          }
                          final jour = parametreDateIso(c.aujourdhui);
                          final changements = <String, Object>{
                            if (voie != r.voie) cleBoitierVoie: voie,
                            if (candidat.adresseLocale != r.adresseLocale) cleBoitierAdresseLocale: candidat.adresseLocale,
                            if (candidat.cheminTest != r.cheminTest) cleBoitierCheminTest: candidat.cheminTest,
                            if (candidat.portSerie != r.portSerie) cleBoitierPortSerie: candidat.portSerie,
                            if (delai != r.delaiSecondes || r.delaiIgnore) cleBoitierDelaiSecondes: delai,
                          };
                          for (final e in changements.entries) {
                            final rr = service.regler(e.key, e.value, jour, motif: 'Réglé à « Configuration fiscale ».');
                            if (!rr.ok) {
                              ToastsSigh.afficher(context, '${rr.refus!.code} : ${rr.refus!.motif}',
                                  type: TypeToast.erreur, detail: rr.refus!.geste, duree: const Duration(seconds: 9));
                              return;
                            }
                          }
                          ToastsSigh.afficher(context, changements.isEmpty ? 'Liaison inchangée.' : 'Liaison du boîtier enregistrée.',
                              type: changements.isEmpty ? TypeToast.info : TypeToast.succes);
                        }),
                  if (peutTester)
                    BoutonSigh(
                        libelle: 'Tester le boîtier',
                        icone: LucideIcons.plugZap,
                        variante: VarianteBouton.secondaire,
                        onPressed: _testEnCours
                            ? null
                            : () async {
                                setState(() => _testEnCours = true);
                                final res = await essayerBoitier(mag, c.aujourdhui);
                                if (!mounted) return;
                                setState(() {
                                  _testEnCours = false;
                                  _dernierTest = res;
                                });
                              }),
                  if (peutTester)
                    BoutonSigh(
                        libelle: 'Détecter les ports',
                        icone: LucideIcons.usb,
                        variante: VarianteBouton.secondaire,
                        onPressed: () async {
                          List<String> ports;
                          try {
                            ports = await sondeBoitierDuPoste().listerPorts();
                          } catch (_) {
                            ports = const [];
                          }
                          if (!mounted) return;
                          setState(() => _portsDetectes = ports);
                        }),
                ]),
                if (!peutRegler && !fileul)
                  const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: NoteSigh('La liaison se règle par les rôles qui détiennent le droit « configuration MECeF ».', icone: LucideIcons.lock)),
                if (fileul)
                  const Padding(padding: EdgeInsets.only(top: 8), child: NoteSigh(ApplicateurConfiguration.motifGarde, icone: LucideIcons.lock)),
              ]));
        });
  }

  /// CE QUI EST PRÊT ET CE QUI MANQUE, mode par mode (écran des modes MECeF, Direction de Baguidi, 16/11/2026, E3760) : le mode retenu est marqué, et aucun des
  /// deux n'est configuré tant que son adaptateur n'est pas livré (lot M3) — aucun numéro n'est simulé.
  Widget _etatsDesModes(String actuel, String? modele) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in mecefEtatsDesModes(modeleBoitier: modele))
          Container(
              key: Key('mecef:etat-mode:${e.mode}'),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  border: Border.all(color: e.mode == actuel ? JetonsShell.navy800 : JetonsShell.slate200),
                  borderRadius: BorderRadius.circular(8)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(e.libelle, style: const TextStyle(color: JetonsShell.navy900, fontSize: 14, fontWeight: FontWeight.w600)),
                  if (e.mode == actuel) const BadgeSigh('Mode retenu', ton: TonSigh.navy),
                  BadgeSigh(e.configure ? 'Configuré' : 'Non configuré', ton: e.configure ? TonSigh.succes : TonSigh.attention),
                ]),
                const SizedBox(height: 8),
                const Text('Prêt au poste', style: TextStyle(color: JetonsShell.slate700, fontSize: 12, fontWeight: FontWeight.w600)),
                for (final l in e.pret) _puce(l, LucideIcons.circleCheck, JetonsShell.success600),
                const SizedBox(height: 4),
                const Text('Ce qui manque', style: TextStyle(color: JetonsShell.slate700, fontSize: 12, fontWeight: FontWeight.w600)),
                for (final l in e.manque) _puce(l, LucideIcons.plugZap, JetonsShell.warning600),
              ])),
      ]);

  Widget _puce(String texte, IconData icone, Color couleur) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icone, size: 14, color: couleur),
          const SizedBox(width: 6),
          Expanded(child: Text(texte, style: const TextStyle(color: JetonsShell.slate700, fontSize: 13))),
        ]),
      );

  /// LE RÉFÉRENTIEL e-MCF (Direction, 24/11/2026, « rien ne doit rester en dur ») : types de facture, groupes de taxe et d'AIB, modes de paiement lus de la collection `referentielsEmcf`
  /// (versions datées, graine livrée en données, écrite par la mère et diffusée), jamais de constantes du code. LECTURE SEULE : la mise à jour depuis l'API (`taxGroups`, `invoiceTypes`,
  /// `paymentTypes`) est une fonction du contrat (`AdaptateurMecefEmcfRest.lireReferentiel`), non branchée tant que le jeton de la DGI n'est pas fourni ; aucune commande ne la propose d'ici là.
  Widget _carteReferentielEmcf(ContexteEcran c) {
    final col = c.magasin.collection(mecefCollectionReferentiel);
    return ListenableBuilder(
        listenable: col,
        builder: (ctx, _) {
          final jour = parametreDateIso(c.aujourdhui);
          final r = ReferentielEmcf.enVigueur(col.actives, jour);
          final versions = [for (final f in col.actives) ReferentielEmcf.depuisFiche(f)].whereType<ReferentielEmcf>().toList()..sort((a, b) => b.dateEffet.compareTo(a.dateEffet));
          String liste(List<EntreeEmcf> l) => l.map((e) => e.libelle.isEmpty ? e.code : '${e.code} (${e.libelle})').join(' · ');
          return CarteSigh(
              key: const Key('mecef:referentiel-emcf'),
              titre: 'Référentiel e-MCF de la DGI',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (r == null)
                  const NoteSigh('Aucune version du référentiel e-MCF n’est en vigueur : les demandes e-MCF sont refusées tant qu’il n’est pas importé.',
                      key: Key('mecef:referentiel-absent'), ton: TonSigh.attention, icone: LucideIcons.triangleAlert)
                else ...[
                  DescListeSigh([
                    ('En vigueur depuis', dateFR(DateTime.parse(r.dateEffet))),
                    ('Types de facture', liste(r.typesFacture)),
                    ('Groupes de taxe', liste(r.groupesTaxe)),
                    ('Groupes d’AIB', liste(r.groupesAib)),
                    ('Modes de paiement', liste(r.modesPaiement)),
                    ('Source', r.source),
                  ]),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 4, children: [
                    if (r.aValider) const BadgeSigh('À valider', ton: TonSigh.attention),
                    BadgeSigh('${versions.length} version(s) datée(s)', ton: TonSigh.neutre),
                  ]),
                ],
                const SizedBox(height: 8),
                const NoteSigh(
                    'Ce référentiel est une donnée de la clinique, versionnée par date et diffusée par la mère. Sa mise à jour depuis les points d’accès taxGroups, invoiceTypes et paymentTypes de l’e-MCF sera proposée dès que le jeton de la DGI sera fourni.',
                    icone: LucideIcons.info),
              ]));
        });
  }

  /// L'IMPRIMANTE DE CAISSE (Direction de Baguidi, 16/11/2026, E3761) : trois réglages de clinique, réglés sous le même droit que le mode. Aucun modèle n'est
  /// fourni pour Baguidi : modèle et interface « à renseigner », marqués à valider. Seule la largeur sert : l'aperçu et le PDF du ticket la prennent. Aucun
  /// pilote d'impression n'est branché.
  Widget _carteImprimante(ContexteEcran c) {
    final mag = c.magasin;
    final fileul = ServiceInstallation.de(mag).rattache;
    // AX (23/11/2026) : l'imprimante de caisse a son DROIT PROPRE, distinct de la configuration MECeF.
    final peut = !fileul && c.droit.editer && gestePeutEcran(c, gesteReglageImprimanteCaisse);
    final service = serviceParametres(mag, auteur: () => acteur(c).nom, horloge: () => c.aujourdhui);
    return ListenableBuilder(
        listenable: mag.collection(parCollectionParametres),
        builder: (ctx, _) {
          final imp = imprimanteCaisseDuPoste(mag, c.aujourdhui);
          // Les valeurs PROPRES de l'imprimante (celles qui comptent quand elle n'est pas le boîtier), lues telles que réglées : le formulaire ne recopie pas le
          // modèle du boîtier dans le champ de l'imprimante.
          final jourLu = parametreDateIso(c.aujourdhui);
          String propre(String cle) => '${service.valeur(cle, jourLu) ?? ''}'.trim();
          _imprimante ??= ControleurFormulaire([
            const ChampDef(
                nom: 'imprimanteIntegree',
                libelle: 'L’imprimante de caisse est le boîtier MECeF (une machine, deux fonctions)',
                type: TypeChamp.case_,
                col: ColChamp.plein,
                aide: 'Coché : le modèle et l’interface sont ceux du boîtier, les deux champs ci-dessous ne servent pas. Décoché : une imprimante distincte, à décrire ci-dessous.'),
            const ChampDef(nom: 'imprimanteModele', libelle: 'Modèle de l’imprimante (si elle n’est pas le boîtier)', col: ColChamp.tiers, indicatif: 'Marque et référence'),
            const ChampDef(
                nom: 'imprimanteLargeur',
                libelle: 'Largeur du papier (mm)',
                type: TypeChamp.nombre,
                requis: true,
                col: ColChamp.tiers,
                aide: 'De $imprimanteLargeurMinMm à $imprimanteLargeurMaxMm mm.'),
            const ChampDef(nom: 'imprimanteInterface', libelle: 'Interface', col: ColChamp.tiers, indicatif: 'USB, série, réseau… (à renseigner)'),
          ], {'imprimanteIntegree': imp.integree, 'imprimanteModele': propre(cleImprimanteModele), 'imprimanteLargeur': '${imp.largeurMm}', 'imprimanteInterface': propre(cleImprimanteInterface)});
          return CarteSigh(
              key: const Key('mecef:imprimante'),
              titre: 'Imprimante de caisse',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(
                      child: DescListeSigh([
                    ('Modèle', imp.modeleAffiche),
                    ('Largeur du papier', '${imp.largeurMm} mm'),
                    ('Interface', imp.interfaceAffichee),
                  ])),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  if (imp.aRenseigner) const BadgeSigh('À valider : à renseigner par la clinique', ton: TonSigh.attention),
                  const BadgeSigh('Largeur 80 mm : valeur d’attente, à valider', ton: TonSigh.neutre),
                ]),
                const SizedBox(height: 8),
                if (imp.largeurIgnoree)
                  NoteSigh('La largeur réglée (${imp.largeurReglee}) n’est pas lisible (de $imprimanteLargeurMinMm à $imprimanteLargeurMaxMm mm) : le ticket garde $imprimanteLargeurDefautMm mm.',
                      ton: TonSigh.attention, icone: LucideIcons.triangleAlert),
                const SizedBox(height: 12),
                if (fileul)
                  const NoteSigh(ApplicateurConfiguration.motifGarde, icone: LucideIcons.lock)
                else if (!peut)
                  const NoteSigh('L’imprimante se règle par les rôles qui détiennent le droit « Régler l’imprimante de caisse » (d’origine : l’administrateur et la Directrice Administrative).', icone: LucideIcons.lock)
                else ...[
                  FormulaireSigh(controleur: _imprimante!),
                  const SizedBox(height: 8),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: BoutonSigh(
                          libelle: 'Enregistrer l’imprimante',
                          icone: LucideIcons.save,
                          onPressed: () {
                            final v = _imprimante!.valider();
                            if (v == null) return;
                            final lue = num.tryParse('${v['imprimanteLargeur']}'.trim().replaceAll(',', '.'));
                            final largeur = lue != null && lue == lue.roundToDouble() ? lue.toInt() : null;
                            if (largeur == null || largeur < imprimanteLargeurMinMm || largeur > imprimanteLargeurMaxMm) {
                              ToastsSigh.afficher(context, 'Largeur du papier refusée.',
                                  type: TypeToast.erreur, detail: 'Un nombre entier de millimètres, de $imprimanteLargeurMinMm à $imprimanteLargeurMaxMm.');
                              return;
                            }
                            final jour = parametreDateIso(c.aujourdhui);
                            final integree = v['imprimanteIntegree'] == true;
                            final changements = <String, Object>{
                              if (integree != imp.integree) cleImprimanteIntegree: integree,
                              if ('${v['imprimanteModele'] ?? ''}'.trim() != propre(cleImprimanteModele)) cleImprimanteModele: '${v['imprimanteModele'] ?? ''}'.trim(),
                              if (largeur != imp.largeurMm || imp.largeurIgnoree) cleImprimanteLargeurPapier: largeur,
                              if ('${v['imprimanteInterface'] ?? ''}'.trim() != propre(cleImprimanteInterface)) cleImprimanteInterface: '${v['imprimanteInterface'] ?? ''}'.trim(),
                            };
                            for (final e in changements.entries) {
                              final r = service.regler(e.key, e.value, jour, motif: 'Réglé à « Configuration fiscale ».');
                              if (!r.ok) {
                                ToastsSigh.afficher(context, '${r.refus!.code} : ${r.refus!.motif}',
                                    type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 9));
                                return;
                              }
                            }
                            ToastsSigh.afficher(context, changements.isEmpty ? 'Imprimante inchangée.' : 'Imprimante de caisse enregistrée.',
                                type: changements.isEmpty ? TypeToast.info : TypeToast.succes);
                          })),
                ],
              ]));
        });
  }

  /// LE MODE DE CERTIFICATION (lot L3, décision de la Direction du 09/11/2026) : boîtier physique (défaut) ou e-MECeF, paramètre `mecef.mode` du registre du
  /// lot L0 (en base, versionné par date, synchronisé par le journal). Réglé par l'administrateur ou la Directrice Administrative, sur la mère ; un fileul le
  /// reçoit. Aucun adaptateur n'est branché : le mode e-MECeF est « non configuré, dossier d'interface DGI requis » et le boîtier attend son adaptateur (lot M3).
  Widget _carteMode(ContexteEcran c) {
    final mag = c.magasin;
    final fileul = ServiceInstallation.de(mag).rattache;
    // Q5 (17/11/2026) : la configuration MECeF est un DROIT PAR RÉGLAGE de la fiche de rôle (origine : l'administrateur et la Directrice Administrative), jamais une liste de rôles écrite ici.
    final peut = !fileul && c.droit.editer && gestePeutEcran(c, gesteReglageMecef);
    final service = serviceParametres(mag, auteur: () => acteur(c).nom, horloge: () => c.aujourdhui);
    return ListenableBuilder(
        listenable: mag.collection(parCollectionParametres),
        builder: (ctx, _) {
          final actuel = modeMecefDuPoste(mag, c.aujourdhui);
          // Le MODÈLE du boîtier (Direction de Baguidi, 16/11/2026 : un ELTRADE CC300) : réglage de clinique `mecef.modeleBoitier`, réglé sous le même droit.
          final modele = modeleBoitierDuPoste(mag, c.aujourdhui);
          _mode ??= ControleurFormulaire([
            ChampDef(
                nom: 'mode',
                libelle: 'Mode de certification des factures',
                type: TypeChamp.select,
                requis: true,
                col: ColChamp.plein,
                options: [for (final k in mecefModes) OptionChamp(k, mecefLibellesModes[k])]),
            const ChampDef(
                nom: 'modele',
                libelle: 'Modèle du boîtier MECeF',
                col: ColChamp.plein,
                aide: 'Nomme l’appareil (écran, pièce, journal MECeF). Ne branche aucun protocole : l’intégration est à fournir par l’éditeur du boîtier.'),
          ], {'mode': actuel, 'modele': modele ?? ''});
          return CarteSigh(
              titre: 'Mode de certification',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                FormulaireSigh(controleur: _mode!),
                const SizedBox(height: 12),
                if (actuel == 'emecef')
                  const NoteSigh(
                      'e-MECeF : non configuré, dossier d’interface DGI requis. Aucun document remis ne décrit le protocole (adresse, authentification, format des messages) : rien n’est supposé. Une vente est encaissée, reste en attente de certification et ne reçoit aucun numéro ; elle se retransmet quand l’interface sera branchée.',
                      ton: TonSigh.attention,
                      icone: LucideIcons.plugZap),
                const SizedBox(height: 12),
                _etatsDesModes(actuel, modele),
                const SizedBox(height: 8),
                Row(key: const Key('mecef-adaptateur-boitier'), children: [
                  const Icon(LucideIcons.plugZap, size: 16, color: JetonsShell.warning600),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text('${mecefMentionAdaptateurBoitier(modele)[0].toUpperCase()}${mecefMentionAdaptateurBoitier(modele).substring(1)} (adaptateur non configuré).',
                          style: const TextStyle(color: JetonsShell.slate700, fontSize: 14))),
                ]),
                const SizedBox(height: 12),
                if (fileul)
                  const NoteSigh(ApplicateurConfiguration.motifGarde, icone: LucideIcons.lock)
                else if (!peut)
                  const NoteSigh('Le mode se règle par les rôles qui détiennent le droit « configuration MECeF » (d’origine : l’administrateur et la Directrice Administrative).', icone: LucideIcons.lock)
                else
                  Align(
                      alignment: Alignment.centerLeft,
                      child: BoutonSigh(
                          libelle: 'Enregistrer le mode',
                          icone: LucideIcons.save,
                          onPressed: () {
                            final v = _mode!.valider();
                            if (v == null) return;
                            final r = v['mode'] == actuel
                                ? null
                                : service.regler(mecefCleMode, v['mode'], parametreDateIso(c.aujourdhui), motif: 'Réglé à « Configuration fiscale ».');
                            if (r != null && !r.ok) {
                              ToastsSigh.afficher(context, '${r.refus!.code} : ${r.refus!.motif}',
                                  type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 9));
                              return;
                            }
                            final nouveauModele = '${v['modele'] ?? ''}'.trim();
                            if (nouveauModele != (modele ?? '')) {
                              final rm = service.regler(mecefCleModeleBoitier, nouveauModele, parametreDateIso(c.aujourdhui), motif: 'Réglé à « Configuration fiscale ».');
                              if (!rm.ok) {
                                ToastsSigh.afficher(context, '${rm.refus!.code} : ${rm.refus!.motif}',
                                    type: TypeToast.erreur, detail: rm.refus!.geste, duree: const Duration(seconds: 9));
                                return;
                              }
                            }
                            ToastsSigh.afficher(context,
                                'Mode enregistré : ${mecefLibellesModes[v['mode']] ?? v['mode']}${nouveauModele.isEmpty ? '' : ' — boîtier $nouveauModele'}.',
                                type: TypeToast.succes);
                          })),
              ]));
        });
  }

  Widget _controle(String libelle) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          const Icon(LucideIcons.circleCheck, size: 16, color: JetonsShell.success600),
          const SizedBox(width: 8),
          Expanded(
              child: Text(libelle,
                  style: const TextStyle(color: JetonsShell.slate700, fontSize: 14))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final mag = c.magasin;
    final p = paramFiscal(mag);
    // LA FACTURE D'UN PATIENT NE PORTE PAS D'AIB (Direction de Baguidi, 16/11/2026, E3773) : l'écran ne lit plus de taux au barème pour la vente ; il dit que
    // l'AIB est sans objet sur la facture d'un patient et où l'acheteur et l'AIB gardent un sens. Le barème se règle toujours aux Paramètres (achats).
    const aibTexte = 'sans objet sur la facture d’un patient (le patient paie le total)';
    if (!_pret) {
      _pret = true;
      _f = ControleurFormulaire([
        const ChampDef.section('Identification légale de l’émetteur'),
        const ChampDef(
            nom: 'raisonSociale',
            libelle: 'Raison sociale',
            requis: true,
            col: ColChamp.plein),
        const ChampDef(nom: 'ifu', libelle: 'IFU', requis: true),
        const ChampDef(nom: 'rccm', libelle: 'RCCM', requis: true),
        const ChampDef(
            nom: 'autorisation',
            libelle: 'N° d’autorisation d’ouverture',
            col: ColChamp.plein),
        const ChampDef(nom: 'adresse', libelle: 'Adresse', col: ColChamp.plein),
        const ChampDef(nom: 'telephone', libelle: 'Téléphones'),
        const ChampDef(nom: 'email', libelle: 'Adresse électronique'),
        const ChampDef.section('Paramètres d’émission'),
        const ChampDef(
            nom: 'prefixeFacture',
            libelle: 'Préfixe des factures',
            aide: 'La numérotation doit rester strictement séquentielle. Elle se règle à « Fiscalité & identité légale › Numérotation des pièces ».'),
        const ChampDef(nom: 'prefixeAvoir', libelle: 'Préfixe des avoirs'),
        const ChampDef(nom: 'prefixeProforma', libelle: 'Préfixe des pro-forma'),
        const ChampDef(
            nom: 'prochainNumero',
            libelle: 'Prochain numéro',
            type: TypeChamp.nombre),
        ChampDef(
            nom: 'regimeTva',
            libelle: 'Régime de TVA',
            type: TypeChamp.select,
            requis: true,
            options: [for (final r in p.regimes) OptionChamp(r.id, r.libelle)]),
        const ChampDef(nom: 'devise', libelle: 'Devise'),
        const ChampDef.section('Transmission'),
        ChampDef(
            nom: 'modeTransmission',
            libelle: 'Mode de transmission',
            type: TypeChamp.select,
            options: [for (final m in ListesReference.valeurs('listes.mecef.modesTransmission')) OptionChamp(m)]),
        const ChampDef(
            nom: 'delaiRetransmission',
            libelle: 'Délai avant nouvelle tentative (minutes)',
            type: TypeChamp.nombre),
        const ChampDef(
            nom: 'archivageAuto',
            libelle: 'Archivage automatique des factures transmises',
            type: TypeChamp.case_,
            col: ColChamp.plein),
      ], {
        'raisonSociale': IdentiteClinique.nom,
        'ifu': IdentiteClinique.ifu,
        'rccm': IdentiteClinique.rccm,
        'autorisation': IdentiteClinique.autorisation,
        'adresse': IdentiteClinique.bp,
        'telephone': IdentiteClinique.telephones.join(' / '),
        'email': IdentiteClinique.email,
        // Lus au référentiel de numérotation (« Fiscalité & identité légale › Numérotation des pièces ») : la version en vigueur AUJOURD'HUI, l'année du jour.
        'prefixeFacture': racineNumero('caisse.factures', date: c.aujourdhui),
        'prefixeAvoir': racineNumero('caisse.avoirs', date: c.aujourdhui),
        'prefixeProforma': racineNumero('caisse.proformas', date: c.aujourdhui),
        // Le prochain numéro de la SÉRIE, archivées comprises : « actives + 1 » repartirait de 1 après l'archivage du jeu de démonstration (RG-01, D6).
        'prochainNumero': '${rangMaximal('caisse.factures', date: c.aujourdhui, existants: mag.collection('factures').toutes) + 1}',
        'regimeTva': p.regimeTva,
        'devise': 'FCFA',
        'modeTransmission': 'Automatique à l’émission',
        'delaiRetransmission': '15',
        'archivageAuto': true,
      });
    }
    return LayoutBuilder(builder: (context, k) {
      final carteConfig = CarteSigh(
        titre: 'Paramètres fiscaux',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const NoteSigh(
              'Lecture seule. Ces valeurs sont celles des référentiels du logiciel : les modifier ici ne conserverait rien. L’identité légale se règle à « Identité & papier à en-tête ».'),
          const SizedBox(height: 12),
          FormulaireSigh(controleur: _f!),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, children: [
            // La configuration fiscale commande TOUTES les factures normalisées à venir : elle ne se règle pas depuis un profil qui ne fait que consulter.
            if (c.droit.editer)
              BoutonSigh(
                  libelle: 'Enregistrer les paramètres',
                  icone: LucideIcons.save,
                  onPressed: () {
                    final v = _f!.valider();
                    if (v == null) {
                      ToastsSigh.afficher(
                          context, 'Le formulaire comporte des erreurs.',
                          type: TypeToast.erreur);
                      return;
                    }
                    mag.journaliser('Modification', 'MECEF',
                        'ConfigurationFiscale', 'CONFIG', null, v);
                    // Aucune collection n'est écrite (écart E13) : le toast ne promet donc pas d'effet sur les factures à venir.
                    ToastsSigh.afficher(context, 'Saisie journalisée, non appliquée.',
                        type: TypeToast.attention,
                        detail:
                            'Simulation (E13) : les paramètres fiscaux ne sont pas conservés et les factures normalisées continuent d’utiliser les valeurs de référence.');
                  }),
            BoutonSigh(
                libelle: 'Tester la connexion au dispositif',
                icone: LucideIcons.plugZap,
                variante: VarianteBouton.secondaire,
                // Lot L3 : le test n'annonce plus une connexion qu'aucun appareil n'a établie (ni délai de réponse inventé) ; sans adaptateur il refuse en nommant.
                onPressed: () {
                  final refus = adaptateurDuPoste(mag, c.aujourdhui).refus;
                  if (refus != null) {
                    ToastsSigh.afficher(context, '${refus.code} : ${refus.motif}',
                        type: TypeToast.attention, detail: refus.geste, duree: const Duration(seconds: 9));
                  }
                }),
          ]),
        ]),
      );
      final gauche = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _carteMode(c),
        const SizedBox(height: 16),
        _carteBoitierUsb(c),
        const SizedBox(height: 16),
        _carteImprimante(c),
        const SizedBox(height: 16),
        _carteReferentielEmcf(c),
        const SizedBox(height: 16),
        carteConfig,
      ]);
      final droite = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CarteSigh(
                titre: 'Mentions portées sur chaque facture',
                child: DescListeSigh([
                  ('Dénomination', IdentiteClinique.nom),
                  ('Adresse', IdentiteClinique.bp),
                  ('Téléphones', IdentiteClinique.telephones.join(' / ')),
                  ('Adresse électronique', IdentiteClinique.email),
                  ('IFU', IdentiteClinique.ifu),
                  ('RCCM', IdentiteClinique.rccm),
                  ('Autorisation d’ouverture', IdentiteClinique.autorisation),
                  ('Devise', 'FCFA'),
                  ('Régime de TVA', p.regime.libelle),
                  ('Taux de TVA appliqué', '${p.tauxTva} %'),
                  // Le libellé de la maquette (« Taux d’AIB (%) ») est conservé, en lecture : sans objet sur la facture d'un patient (E3773).
                  ('Taux d’AIB (%)', aibTexte),
                ])),
            const SizedBox(height: 16),
            CarteSigh(
                titre: 'Contrôles automatiques à l’émission',
                child: Column(children: [
                  _controle('Numérotation strictement séquentielle'),
                  _controle('IFU émetteur renseigné'),
                  _controle('RCCM renseigné'),
                  _controle('Montant de TVA cohérent avec le montant HT'),
                  _controle('Identification du client renseignée'),
                  _controle('QR code fiscal apposé sur le document'),
                ])),
            const SizedBox(height: 16),
            const NoteSigh(
                'Le prototype simule les échanges avec le dispositif fiscal. L’interfaçage réel s’effectuera avec la machine électronique certifiée de facturation lors de la mise en œuvre.'),
          ]);
      if (k.maxWidth < 1024) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          gauche,
          const SizedBox(height: 16),
          droite,
        ]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: gauche),
        const SizedBox(width: 16),
        Expanded(child: droite),
      ]);
    });
  }
}
