import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/lecture_factures_poste.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/filtres_tableau_bord.dart';
import 'commun.dart';

/// `m8-dashboard` — « Tableau de bord — Facturation & Caisse » : tout est CALCULÉ depuis les factures, rien n'est fourni.
class EcranDashboardFacturation extends StatelessWidget with EcranMaquette {
  const EcranDashboardFacturation({super.key});

  @override
  String get titre => 'Tableau de bord — Facturation & Caisse';

  @override
  String get description =>
      'Chiffre d’affaires, encaissements, reliquats, répartition des règlements et recettes par activité.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('factures');
    final auj = c.aujourdhui;
    Iterable<Fiche> lignesDe(Fiche x) => [
          for (final l in (x['lignes'] as List? ?? const []))
            if (l is Map) l.cast<String, Object?>()
        ];
    // Filtres avancés et export (Direction, 06/12/2026) : la période, la compagnie, la nature, le type de prestation, le statut, le caissier, le patient.
    // Filtre vide = toutes les factures, donc les chiffres d'avant.
    return FiltresTableauBord(
      nom: 'tableau-bord-facturation',
      titre: 'Tableau de bord — Facturation & Caisse',
      ecoute: Listenable.merge([col, c.magasin.collection(colVersements), c.magasin.collection(colSessionsCaisse)]),
      axes: (c) {
        final toutes = col.actives;
        final assureurs = c.magasin.collection('assureurs').toutes;
        String nomAssureur(String code) {
          for (final a in assureurs) {
            if ('${a['code']}' == code) return '${a['nom'] ?? code}';
          }
          return code;
        }

        return [
          tbChoix('assureur', 'Compagnie d’assurance', 'Toutes les compagnies', tbDistincts(toutes, 'assureur'), etiquette: nomAssureur),
          tbChoix('type', 'Nature de la facture', 'Toutes les natures', tbDistincts(toutes, 'type')),
          tbChoix('prestation', 'Type de prestation', 'Toutes les prestations', [for (final x in toutes) ...tbDistincts(lignesDe(x), 'categorie')], etiquette: (v) {
            final l = libelleCategorieLigne(v);
            return l == v ? tbLibelleCode(v) : l;
          }),
          tbChoix('statutPaiement', 'Statut du règlement', 'Tous les statuts', tbDistincts(toutes, 'statutPaiement'), etiquette: (v) => statutsMetier[v]?.$1 ?? tbLibelleCode(v)),
          // L'AXE CAISSIER (06/12/2026) : l'encaisseur lu par le registre ([LecteurFactures.caissiersDeFacture] : `encaissePar`, sinon l'auteur de la pièce de caisse,
          // sinon la session ; une pièce d'avant les versements par ses lignes réglées). Un encaisseur inconnu se dit « Non renseigné ».
          tbChoix('caissier', 'Caissier', 'Tous les caissiers', () {
            final lecteur = lecteurFactures(c.magasin);
            return ({for (final x in toutes) ...lecteur.caissiersDeFacture(x)}.toList()..sort());
          }(), etiquette: (v) => v == cleAxeNonRenseigne ? libelleAxeNonRenseigne : v),
          tbTexte('patient', 'Patient (nom ou dossier)'),
        ];
      },
      construire: (context, fl, x) {
        final lecteur = lecteurFactures(c.magasin);
        final f = [
          for (final r in col.actives)
            if (fl.dansPeriode(r['date']) &&
                fl.egal('assureur', r['assureur']) &&
                fl.egal('type', r['type']) &&
                fl.egal('statutPaiement', r['statutPaiement']) &&
                (fl['prestation'].isEmpty || lignesDe(r).any((l) => '${l['categorie']}' == fl['prestation'])) &&
                (fl['caissier'].isEmpty || lecteur.caissiersDeFacture(r).contains(fl['caissier'])) &&
                fl.contient('patient', [r['patient'], r['patientCode']]))
              r
        ];
        num som(Iterable<Fiche> r, String k) =>
            r.fold<num>(0, (a, x) => a + n(x[k]));
        final jour = iso(auj);
        final fj = [
          for (final x in f)
            if (x['date'] != null && '${x['date']}'.startsWith(jour)) x
        ];
        final fm = [
          for (final x in f)
            if (DateTime.tryParse('${x['date']}') case final d?
                when d.year == auj.year && d.month == auj.month)
              x
        ];
        final fa = parMois(avecMontantImpute(f), 'date', champValeur: champMontantImpute, ref: auj);
        final en = parMois(f, 'date', champValeur: 'montantPaye', ref: auj);
        final parType = <String, num>{};
        // Le graphique par mode lit les VERSEMENTS (Direction, 20/11/2026) ; une facture d'avant les versements compte pour son mode unique.
        final parMode = repartitionParType(f, c.magasin.collection(colVersements).toutes);
        for (final x in f) {
          parType['${x['type']}'] =
              (parType['${x['type']}'] ?? 0) + montantImputeDeLaPiece(x);
        }
        final jours = [for (var d = 1; d <= auj.day; d++) d];
        final parJour = [
          for (final d in jours)
            f
                .where((x) => '${x['date']}'
                    .startsWith(iso(DateTime(auj.year, auj.month, d))))
                .length
        ];
        final derniers = f.take(10).toList();
        // ESPÈCES / DIGITAL, recettes par SERVICE et par CAISSIER (06/12/2026) : lus des TRANSACTIONS des factures retenues (une ligne par versement), période comprise.
        final idsRetenus = {for (final r in f) '${r['id']}'};
        final transactions = [
          for (final t in journalTransactions(
              factures: f,
              versements: c.magasin.collection(colVersements).toutes,
              typesFiches: c.magasin.collection(colTypesVersement).toutes,
              sessionsCaisse: c.magasin.collection(colSessionsCaisse).toutes,
              libelleRepli: modeLabel))
            if (idsRetenus.contains(t.factureId) && fl.dansPeriode(t.date) && (fl['caissier'].isEmpty || (t.encaissePar.isEmpty ? cleAxeNonRenseigne : t.encaissePar) == fl['caissier'])) t
        ];
        final split = repartitionEspecesDigital(transactions, c.magasin.collection(colTypesVersement).toutes);
        final recettes = ventilerRecettes(transactions, factures: f, lecteur: lecteur);
        final normalisees = f.where((r) => statutFiscalDeFacture(r) == 'normalisee').length;
        String axe(String k) => k == cleAxeNonRenseigne ? libelleAxeNonRenseigne : k;

        Widget deux(Widget a, Widget b) => LayoutBuilder(builder: (_, k) {
              final l = k.maxWidth >= 1024 ? (k.maxWidth - 16) / 2 : k.maxWidth;
              return Wrap(spacing: 16, runSpacing: 16, children: [
                SizedBox(width: l, child: a),
                SizedBox(width: l, child: b)
              ]);
            });

        x.serie('Évolution du chiffre d’affaires (12 mois)', fa.etiquettes, 'Facturé', fa.valeurs);
        x.serie('Évolution du chiffre d’affaires (12 mois)', en.etiquettes, 'Encaissé', en.valeurs);
        x.serie('Recettes par activité', parType.keys.toList(), 'Montant', parType.values.toList());
        x.serie('Répartition des modes de paiement', [for (final k in parMode.keys) libelleDeType(c.magasin.collection(colTypesVersement).toutes, k, repli: modeLabel)], 'Montant encaissé', parMode.values.toList());
        x.serie('Recettes par service', [for (final l in recettes.parService) axe(l.cle)], 'Montant encaissé', [for (final l in recettes.parService) l.montant]);
        x.serie('Recettes par caissier', [for (final l in recettes.parCaissier) axe(l.cle)], 'Montant encaissé', [for (final l in recettes.parCaissier) l.montant]);
        for (final r in derniers) {
          x.ligne('Dernières factures', '${r['numero']} — ${dateDe(r['date'])} — ${r['patient'] ?? ''}', m(r['montantTTC']), serie: '${r['type'] ?? ''}');
        }

        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KpiGrilleSigh(kpis: x.kpis([
                // Sous filtre : ce que pèse la sélection, en tête (sans filtre, la grille est celle d'avant).
                if (fl.actif) ...[
                  KpiSigh(
                      libelle: 'Chiffre d’affaires sur le filtre',
                      valeur: money(chiffreAffairesImpute(f)),
                      icone: LucideIcons.listFilter),
                  KpiSigh(
                      libelle: 'Encaissé sur le filtre',
                      valeur: money(som(f, 'montantPaye')),
                      icone: LucideIcons.listFilter,
                      ton: TonSigh.succes),
                ],
                KpiSigh(
                    libelle: 'Chiffre d’affaires du jour',
                    valeur: money(chiffreAffairesImpute(fj)),
                    icone: LucideIcons.trendingUp),
                KpiSigh(
                    libelle: 'Encaissé aujourd’hui',
                    valeur: money(som(fj, 'montantPaye')),
                    icone: LucideIcons.banknote,
                    ton: TonSigh.succes),
                KpiSigh(
                    libelle: 'Chiffre d’affaires du mois',
                    valeur: money(chiffreAffairesImpute(fm)),
                    icone: LucideIcons.calendar,
                    ton: TonSigh.info),
                KpiSigh(
                    libelle: 'Encaissé sur le mois',
                    valeur: money(som(fm, 'montantPaye')),
                    icone: LucideIcons.wallet,
                    ton: TonSigh.succes),
                KpiSigh(
                    libelle: 'Nombre de factures',
                    valeur: nombre(f.length),
                    icone: LucideIcons.receipt,
                    ton: TonSigh.neutre),
                KpiSigh(
                    key: const Key('tb:normalisees'),
                    libelle: 'Factures normalisées',
                    valeur: nombre(normalisees),
                    icone: LucideIcons.fileBadge,
                    ton: TonSigh.info,
                    indice: 'sur ${nombre(f.length)} facture(s)'),
                KpiSigh(
                    key: const Key('tb:especes'),
                    libelle: 'Encaissé en espèces',
                    valeur: money(split.especes),
                    icone: LucideIcons.banknote,
                    ton: TonSigh.succes),
                KpiSigh(
                    key: const Key('tb:digital'),
                    libelle: 'Encaissé en digital (Mobile Money, TPE)',
                    valeur: money(split.digital),
                    icone: LucideIcons.smartphone,
                    ton: TonSigh.succes),
                KpiSigh(
                    libelle: 'Reliquats en cours',
                    valeur: money(som(f, 'reliquat')),
                    icone: LucideIcons.handCoins,
                    ton: TonSigh.attention),
                KpiSigh(
                    libelle: 'Factures impayées',
                    valeur: nombre(f
                        .where((x) => x['statutPaiement'] == 'impayee')
                        .length),
                    icone: LucideIcons.fileX,
                    ton: TonSigh.danger),
                KpiSigh(
                    libelle: 'Part assurance à recouvrer',
                    valeur: money(som(f.where((x) => x['assureur'] != null),
                        'partAssurance')),
                    icone: LucideIcons.shieldCheck,
                    ton: TonSigh.info),
              ])),
              const SizedBox(height: 16),
              deux(
                CarteSigh(
                    titre: 'Évolution du chiffre d’affaires (12 mois)',
                    child: GraphiqueLigne(etiquettes: fa.etiquettes, series: [
                      SerieGraphique('Facturé', fa.valeurs,
                          couleur: JetonsShell.navy900),
                      SerieGraphique('Encaissé', en.valeurs,
                          couleur: JetonsShell.success500),
                    ])),
                CarteSigh(
                    titre: 'Recettes par activité',
                    child: GraphiqueAnneau(
                        etiquettes: parType.keys.toList(),
                        valeurs: parType.values.toList())),
              ),
              const SizedBox(height: 16),
              deux(
                CarteSigh(
                    titre: 'Répartition des modes de paiement',
                    child: GraphiqueBarres(horizontal: true, etiquettes: [
                      for (final k in parMode.keys) libelleDeType(c.magasin.collection(colTypesVersement).toutes, k, repli: modeLabel)
                    ], series: [
                      SerieGraphique(
                          'Montant encaissé', parMode.values.toList())
                    ])),
                CarteSigh(
                    titre: 'Factures par jour (mois en cours)',
                    child: GraphiqueBarres(etiquettes: [
                      for (final d in jours) '$d'
                    ], series: [
                      SerieGraphique('Factures', parJour,
                          couleur: JetonsShell.navy600)
                    ])),
              ),
              const SizedBox(height: 16),
              deux(
                CarteSigh(
                    key: const Key('tb:recettes-service'),
                    titre: 'Recettes par service',
                    sansRemplissage: true,
                    child: MiniTableauSigh(vide: 'Aucun encaissement sur la sélection.', colonnes: [
                      ColonneMini('Service', (r) => '${r['k']}'),
                      ColonneMini('Encaissé', (r) => m(r['v']), droite: true),
                    ], lignes: [
                      for (final l in recettes.parService) {'k': axe(l.cle), 'v': l.montant}
                    ])),
                CarteSigh(
                    key: const Key('tb:recettes-caissier'),
                    titre: 'Recettes par caissier',
                    sansRemplissage: true,
                    child: MiniTableauSigh(vide: 'Aucun encaissement sur la sélection.', colonnes: [
                      ColonneMini('Caissier', (r) => '${r['k']}'),
                      ColonneMini('Transactions', (r) => '${r['nb']}', droite: true),
                      ColonneMini('Encaissé', (r) => m(r['v']), droite: true),
                    ], lignes: [
                      for (final l in recettes.parCaissier) {'k': axe(l.cle), 'nb': l.nombre, 'v': l.montant}
                    ])),
              ),
              const SizedBox(height: 16),
              SectionSigh(
                titre: 'Dernières factures',
                actions: [
                  lienVers('Toutes les factures', () => c.aller('m8-factures'))
                ],
                child: MiniTableauSigh(colonnes: [
                  ColonneMini('N°', (x) => '${x['numero']}',
                      rendu: (x) => Text('${x['numero']}',
                          style: const TextStyle(
                              fontFamily: 'LiberationMono',
                              fontSize: 12,
                              color: JetonsShell.slate700))),
                  ColonneMini('Date', (x) => dateDe(x['date'])),
                  ColonneMini('Patient', (x) => '${x['patient'] ?? ''}'),
                  ColonneMini('Nature', (x) => '${x['type'] ?? ''}'),
                  ColonneMini('Montant', (x) => m(x['montantTTC']),
                      droite: true),
                  ColonneMini('Réglé', (x) => m(x['montantPaye']),
                      droite: true),
                  ColonneMini('Statut', (x) => '',
                      rendu: (x) => statutBadge(x['statutPaiement'])),
                ], lignes: derniers),
              ),
              const SizedBox(height: 16),
              SectionSigh(
                titre: 'Accès rapides',
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: RaccourcisSigh(aller: c.aller, items: const [
                    RaccourciDef(
                        id: 'm8-facturation',
                        icone: LucideIcons.filePlus,
                        libelle: 'Nouvelle facture',
                        detail: 'Actes, analyses, médicaments'),
                    RaccourciDef(
                        id: 'm8-paiements',
                        icone: LucideIcons.banknote,
                        libelle: 'Encaisser',
                        detail: 'Espèces, TPE, Mobile Money'),
                    RaccourciDef(
                        id: 'm8-reliquats',
                        icone: LucideIcons.handCoins,
                        libelle: 'Reliquats',
                        detail: 'Règlements différés'),
                    RaccourciDef(
                        id: 'm8-caisse',
                        icone: LucideIcons.printer,
                        libelle: 'État de caisse',
                        detail: 'Arrêté journalier'),
                  ]),
                ),
              ),
            ]);
      },
    );
  }
}
