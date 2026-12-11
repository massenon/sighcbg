import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_parametres.dart' show bornesBalanceAgeeAssureur;
import '../../donnees/lecture_factures_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/filtres_tableau_bord.dart';
import 'commun.dart';
import 'suivi.dart';

/// `m9-dashboard` — « Tableau de bord — Assurances » : tout est CALCULÉ (assurés, validité des cartes, créances), rien n'est fourni.
/// La validité de la carte se lit au moteur (couverture datée, RG-09) ; les créances sont la part assureur des factures prises en charge.
class EcranDashboardAssurances extends StatelessWidget with EcranMaquette {
  const EcranDashboardAssurances({super.key});

  @override
  String get titre => 'Tableau de bord — Assurances';

  @override
  String get description =>
      'Assurés, validité des cartes, prises en charge, créances par compagnie et relances.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    // Filtres avancés et export (Direction, 06/12/2026) : la période et le statut portent sur les factures prises en charge, la compagnie sur tout l'écran.
    // Filtre vide = les registres entiers, donc les chiffres d'avant.
    return FiltresTableauBord(
      nom: 'tableau-bord-assurances',
      titre: 'Tableau de bord — Assurances',
      ecoute: ecoute(c, [
        'assureurs',
        'patients',
        'factures',
        'couverturesAssurance',
        'facturesMere',
        assColBons,
        'parametres'
      ]),
      axes: (c) {
        final fa = assFacturesAssurance(actives(c, 'factures'));
        final tous = actives(c, 'assureurs');
        return [
          tbChoix('compagnie', 'Compagnie d’assurance', 'Toutes les compagnies', tbDistincts(tous, 'code'), etiquette: (v) => assNomAssureur(v, tous)),
          tbChoix('type', 'Nature de la facture', 'Toutes les natures', tbDistincts(fa, 'type')),
          tbChoix('statutPaiement', 'Statut de la pièce', 'Tous les statuts', tbDistincts(fa, 'statutPaiement'), etiquette: (v) => statutsMetier[v]?.$1 ?? tbLibelleCode(v)),
          tbTexte('patient', 'Patient (nom ou dossier)'),
        ];
      },
      construire: (context, fl, x) {
        final assureurs = [
          for (final a in actives(c, 'assureurs'))
            if (fl.egal('compagnie', a['code'])) a
        ];
        final patients = [
          for (final p in actives(c, 'patients'))
            if (fl.egal('compagnie', p['assureur']) && fl.contient('patient', [p['nomComplet'], p['nom'], p['prenom'], p['code']])) p
        ];
        final factures = [
          for (final r in actives(c, 'factures'))
            if (fl.dansPeriode(r['date']) &&
                fl.egal('compagnie', r['assureur']) &&
                fl.egal('type', r['type']) &&
                fl.egal('statutPaiement', r['statutPaiement']) &&
                fl.contient('patient', [r['patient'], r['patientCode']]))
              r
        ];
        final fa = assFacturesAssurance(factures);
        final assures = assAssures(patients);
        final k = assKpisDashboard(
            assureurs: assureurs,
            patients: patients,
            factures: factures,
            carteValide: (p) => carteValideLe(c, p));
        final creances = [
          for (final a in assureurs)
            (libelle: '${a['code']}', valeur: assCreance(fa, '${a['code']}'))
        ].where((x) => x.valeur > 0).toList()
          ..sort((a, b) => b.valeur.compareTo(a.valeur));
        final parCompagnie = <String, int>{};
        for (final p in assures) {
          parCompagnie['${p['assureur']}'] =
              (parCompagnie['${p['assureur']}'] ?? 0) + 1;
        }
        final prises =
            parMois(fa, 'date', champValeur: 'partAssurance', ref: c.aujourdhui);
        for (final l in creances) {
          x.ligne('Créances par compagnie', l.libelle, money(l.valeur));
        }
        // LE SUIVI DU TIERS-PAYANT (Direction, 06/12/2026) : chiffre d'affaires, parts, créances échues et taux de rejet ; créances ouvertes par compagnie, encaissements et rejets par mois,
        // chiffre d'affaires par service ; alertes (accords en attente, relevés à générer, créances au-delà des bornes réglées). Tout est calculé, en lecture seule.
        final bornes = bornesBalanceAgeeAssureur(c.magasin, c.aujourdhui);
        final meres = [
          for (final mm in actives(c, 'facturesMere'))
            if (fl.egal('compagnie', mm['compagnieCode'])) mm
        ];
        final ouvertes = [
          for (final l in lignesOuvertes(c))
            if (fl.egal('compagnie', l['compagnieCode'])) l
        ];
        final echues = ouvertes.fold<double>(0, (a, l) => a + (l['tranche'] == assTrancheNonEchu ? 0 : n(l['montant'])));
        final tauxRejet = assTauxRejetGlobal(assRecouvrement(meres: meres, factures: actives(c, 'factures')));
        final encoursParCompagnie = <String, double>{};
        for (final l in ouvertes) {
          encoursParCompagnie['${l['compagnieCode']}'] = (encoursParCompagnie['${l['compagnieCode']}'] ?? 0) + n(l['montant']);
        }
        final encours = [for (final e in encoursParCompagnie.entries) (libelle: e.key, valeur: e.value)]..sort((a, b) => b.valeur.compareTo(a.valeur));
        final parMoisRec = assEncaissementsRejetsParMois(meres, c.aujourdhui, nb: prises.etiquettes.length);
        final etiquettesMois = [for (final k in parMoisRec.mois) '${k.substring(5)}/${k.substring(2, 4)}'];
        final lecteur = lecteurFactures(c.magasin);
        final caService = <String, double>{};
        for (final f in fa) {
          final s = lecteur.servicesDeFacture(f);
          final cle = s.isEmpty ? ('${f['type'] ?? ''}'.isEmpty ? 'Non renseigné' : '${f['type']}') : s.first;
          caService[cle] = (caService[cle] ?? 0) + n(f['montantTTC']);
        }
        final parService = [for (final e in caService.entries) (libelle: e.key, valeur: e.value)]..sort((a, b) => b.valeur.compareTo(a.valeur));
        final bonsEnAttente = [
          for (final b in actives(c, assColBons))
            if (assStatutBon(b, const []) == 'en_attente' && fl.egal('compagnie', b['assureur'])) b
        ];
        final aGenerer = assRelevesAGenerer(ouvertes, actives(c, 'facturesMere'));
        final auDela = assCreancesAuDela(ouvertes, bornes: bornes);
        for (final l in encours) {
          x.ligne('Créances ouvertes par compagnie', l.libelle, money(l.valeur));
        }
        x.serie('Encaissements et rejets par mois', etiquettesMois, 'Encaissé', parMoisRec.encaisse);
        x.serie('Encaissements et rejets par mois', etiquettesMois, 'Rejeté', parMoisRec.rejete);
        for (final l in parService) {
          x.ligne('Chiffre d’affaires tiers-payant par service', l.libelle, money(l.valeur));
        }
        x.serie('Répartition des assurés par compagnie', parCompagnie.keys.toList(), 'Assurés', parCompagnie.values.toList());
        x.serie('Prises en charge (12 mois)', prises.etiquettes, 'Part assurance', prises.valeurs);

        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (k.expirees > 0) ...[
                NoteSigh(
                    '${k.expirees} carte(s) d’assurance expirée(s). La facturation de ces patients doit être intégrale tant que la carte n’est pas renouvelée.',
                    ton: TonSigh.danger,
                    icone: LucideIcons.shieldAlert),
                const SizedBox(height: 16),
              ],
              // LES ALERTES : chacune ne paraît que si elle a quelque chose à dire.
              if (bonsEnAttente.isNotEmpty) ...[
                NoteSigh('${bonsEnAttente.length} prise(s) en charge en attente de l’accord de la compagnie. Enregistrer la réponse à « Prises en charge ».',
                    key: const Key('alerte:bons'), ton: TonSigh.attention, icone: LucideIcons.hourglass),
                const SizedBox(height: 12),
              ],
              if (aGenerer.isNotEmpty) ...[
                NoteSigh(
                    'Factures mensuelles prêtes à générer : ${[for (final g in aGenerer) '${g.nom} (${g.nb} facture(s), ${money(g.montant)})'].join(' ; ')}. Ces factures d’assurés ne sont encore sur aucun relevé.',
                    key: const Key('alerte:releves'),
                    ton: TonSigh.info,
                    icone: LucideIcons.fileText),
                const SizedBox(height: 12),
              ],
              if (auDela.any((a) => a.montant > 0)) ...[
                NoteSigh('Créances échues : ${[for (final a in auDela) if (a.montant > 0) '${money(a.montant)} de plus de ${a.jours} jours'].join(', dont ')}. Voir « Créances » et « Relances ».',
                    key: const Key('alerte:creances'), ton: TonSigh.danger, icone: LucideIcons.clockAlert),
                const SizedBox(height: 12),
              ],
              SectionSigh(
                titre: 'Accès rapides',
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: RaccourcisSigh(aller: c.aller, items: const [
                    RaccourciDef(
                        id: 'm9-compagnies',
                        icone: LucideIcons.building2,
                        libelle: 'Compagnies',
                        detail: 'Référentiel et conventions'),
                    RaccourciDef(
                        id: 'm9-assures',
                        icone: LucideIcons.idCard,
                        libelle: 'Assurés & cartes',
                        detail: 'Vérification de validité'),
                    RaccourciDef(
                        id: 'm9-factures-assureur',
                        icone: LucideIcons.fileText,
                        libelle: 'Facture mensuelle',
                        detail: 'Par assureur'),
                    RaccourciDef(
                        id: 'm9-relances',
                        icone: LucideIcons.send,
                        libelle: 'Relances',
                        detail: 'Créances en souffrance'),
                  ]),
                ),
              ),
              const SizedBox(height: 16),
              KpiGrilleSigh(kpis: x.kpis([
                KpiSigh(
                    libelle: 'Compagnies partenaires',
                    valeur: nombre(k.compagnies),
                    indice: 'Référentiel de la clinique',
                    icone: LucideIcons.building2),
                KpiSigh(
                    libelle: 'Patients assurés',
                    valeur: nombre(k.assures),
                    icone: LucideIcons.users,
                    ton: TonSigh.info),
                KpiSigh(
                    libelle: 'Cartes valides',
                    valeur: nombre(k.valides),
                    icone: LucideIcons.shieldCheck,
                    ton: TonSigh.succes),
                KpiSigh(
                    libelle: 'Cartes expirées',
                    valeur: nombre(k.expirees),
                    icone: LucideIcons.shieldAlert,
                    ton: TonSigh.danger),
                KpiSigh(
                    libelle: 'Factures avec prise en charge',
                    valeur: nombre(k.facturesAssurance),
                    icone: LucideIcons.receipt),
                KpiSigh(
                    libelle: 'Créances assureurs',
                    valeur: money(k.creances),
                    icone: LucideIcons.handCoins,
                    ton: TonSigh.attention),
                KpiSigh(
                    libelle: 'Montant total pris en charge',
                    valeur: money(k.creances),
                    icone: LucideIcons.wallet,
                    ton: TonSigh.info),
                KpiSigh(
                    libelle: 'Taux moyen de prise en charge',
                    valeur: pourcent(k.tauxMoyen),
                    icone: LucideIcons.percent,
                    ton: TonSigh.neutre),
              ])),
              const SizedBox(height: 16),
              // Quatre cartes au plus par écran (Direction, 07/12/2026) : le tiers-payant se lit en synthèse (export inchangé).
              SyntheseKpisSigh(key: const Key('tb:tiers-payant'), kpis: x.kpis([
                KpiSigh(libelle: 'Chiffre d’affaires tiers-payant', valeur: money(assSomme(fa, 'montantTTC')), indice: 'factures des assurés', icone: LucideIcons.receipt, ton: TonSigh.navy),
                KpiSigh(libelle: 'Part assureur', valeur: money(assSomme(fa, 'partAssurance')), icone: LucideIcons.building2, ton: TonSigh.attention),
                KpiSigh(libelle: 'Part assuré encaissée', valeur: money(assPartAssureEncaissee(fa)), indice: 'sur ${money(assSomme(fa, 'partPatient'))} à leur charge', icone: LucideIcons.wallet, ton: TonSigh.succes),
                KpiSigh(libelle: 'Créances échues', valeur: money(echues), indice: 'lignes ouvertes, hors non échu', icone: LucideIcons.clockAlert, ton: TonSigh.danger),
              ])),
              // Quatre cartes au plus (Direction, 07/12/2026) : le taux de rejet se lit dans la ligne de synthèse et sort à l'export comme avant.
              SyntheseSigh(elements: [
                () {
                  final v = tauxRejet == null ? 'Non calculable' : pourcent(tauxRejet);
                  x.ligne('Indicateur', 'Taux de rejet', v);
                  return ('Taux de rejet', v);
                }(),
              ]),
              const SizedBox(height: 16),
              deuxCartes(
                CarteSigh(
                    titre: 'Créances par compagnie',
                    child: ClassementSigh(creances,
                        ton: JetonsShell.warning500)),
                CarteSigh(
                    titre: 'Répartition des assurés par compagnie',
                    child: GraphiqueAnneau(
                        etiquettes: parCompagnie.keys.toList(),
                        valeurs: parCompagnie.values.toList())),
              ),
              const SizedBox(height: 16),
              deuxCartes(
                CarteSigh(
                    titre: 'Prises en charge (12 mois)',
                    child: GraphiqueBarres(
                        etiquettes: prises.etiquettes,
                        series: [
                          SerieGraphique('Part assurance', prises.valeurs,
                              couleur: JetonsShell.info600)
                        ])),
                CarteSigh(
                    titre: 'Validité des cartes',
                    child: GraphiqueAnneau(
                        etiquettes: const ['Cartes valides', 'Cartes expirées'],
                        valeurs: [k.valides, k.expirees],
                        couleurs: const [
                          JetonsShell.success500,
                          JetonsShell.danger600
                        ])),
              ),
              const SizedBox(height: 16),
              deuxCartes(
                CarteSigh(titre: 'Créances ouvertes par compagnie', child: ClassementSigh(encours, ton: JetonsShell.warning500)),
                CarteSigh(
                    titre: 'Encaissements et rejets par mois',
                    child: GraphiqueBarres(etiquettes: etiquettesMois, series: [
                      SerieGraphique('Encaissé', parMoisRec.encaisse, couleur: JetonsShell.success500),
                      SerieGraphique('Rejeté', parMoisRec.rejete, couleur: JetonsShell.danger600),
                    ])),
              ),
              const SizedBox(height: 16),
              CarteSigh(titre: 'Chiffre d’affaires tiers-payant par service', child: ClassementSigh(parService)),
            ]);
      },
    );
  }
}
