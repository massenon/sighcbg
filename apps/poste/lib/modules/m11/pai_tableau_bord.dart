import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/filtres_tableau_bord.dart';
import 'pai_commun.dart';

/// `m11-dashboard` — « Tableau de bord — Paie » : tout est CALCULÉ par le moteur de la paie sur le mois de l'horloge du poste. Coût employeur et retenues
/// de l'AGENT sont deux grandeurs distinctes (jamais additionnées). La courbe « Évolution » est RÉELLE (Direction, 06/12/2026) : les bulletins enregistrés de chaque
/// mois de l'exercice, à défaut le calcul du moteur — plus le tirage à graine de la maquette. Le mois se compare au mois précédent (M contre M-1).
class EcranDashboardPaie extends StatelessWidget with EcranMaquette {
  const EcranDashboardPaie({super.key});

  @override
  String get titre => 'Tableau de bord — Paie';

  @override
  String get description => 'Masse salariale, primes, cotisations sociales et fiscales, avances et coût employeur.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    // Filtres avancés et export (Direction, 06/12/2026) : la paie se calcule par MOIS (pas de période libre) ; le mois, le service et la fonction bornent les
    // agents calculés. Filtre vide = le mois en cours et tout le personnel, donc les chiffres d'avant.
    return FiltresTableauBord(
      nom: 'tableau-bord-paie',
      titre: 'Tableau de bord — Paie',
      periode: false,
      ecoute: ecoutePaie(c),
      axes: (c) {
        final tous = c.magasin.collection('personnel').actives;
        return [
          ChampDef(nom: 'mois', libelle: 'Mois de paie', type: TypeChamp.select, options: [
            const OptionChamp('', 'Mois en cours'),
            for (var i = 0; i < 12; i++) OptionChamp('$i', moisAnnee(DateTime(paiAnnee(c), i + 1))),
          ]),
          tbChoix('service', 'Service', 'Tous les services', tbDistincts(tous, 'service')),
          tbChoix('fonction', 'Fonction', 'Toutes les fonctions', tbDistincts(tous, 'fonction'), etiquette: tbLibelleCode),
        ];
      },
      construire: (context, fl, x) {
        final mois = int.tryParse(fl['mois']) ?? c.aujourdhui.month - 1;
        bool retenu(Map<String, Object?> e) => fl.egal('service', e['service']) && fl.egal('fonction', e['fonction']);
        final calc = [
          for (final k in calculerTousPaie(c, mois))
            if (retenu(k.employe)) k
        ];
        // Les taux EN VIGUEUR pour ce mois (paramètres datés, lot 1) : ceux qui calculent les montants affichés.
        final taux = tauxPaieDuMois(c, mois);
        final parService = <String, List<PaiCalcul>>{};
        for (final x in calc) {
          parService.putIfAbsent('${x.employe['service']}', () => []).add(x);
        }
        final classement = [
          for (final e in parService.entries) (libelle: e.key, valeur: paiSomme(e.value, (x) => x.brut))
        ];
        // `Array.prototype.sort` est stable : les ex æquo gardent l'ordre d'apparition.
        final tries = trierPar(classement, (l) => l.valeur, descendant: true);
        // LES DOUZE MOIS DE L'EXERCICE, réels : bulletins enregistrés, sinon le calcul (filtres de service et de fonction appliqués).
        final annee = paiAnnee(c);
        final labels = [for (var i = 0; i < 12; i++) paiPeriodeLibelle(annee, i)];
        List<PaiCalcul> calculDu(int mo) => [for (final k in calculerTousPaie(c, mo)) if (retenu(k.employe)) k];
        final masse = paiEvolutionMasseReelle([for (var i = 0; i < 12; i++) i], annee,
            bulletins: [for (final b in c.magasin.collection('bulletins').actives) if (fl.egal('service', b['service']) && fl.egal('fonction', b['fonction'])) b], calculer: calculDu);
        // M CONTRE M-1 : le mois précédent de l'exercice (janvier n'a pas de précédent dans l'exercice : « — »).
        final ecarts = paiComparerMois(calc, mois == 0 ? const <PaiCalcul>[] : calculDu(mois - 1));
        if (calc.isNotEmpty) {
          x.serie('Décomposition de la masse salariale', const ['Salaires de base', 'Primes', 'Prime d’ancienneté'], 'Montant',
              [paiSomme(calc, (k) => k.salaireBase), paiSomme(calc, (k) => k.totalPrimes), paiSomme(calc, (k) => k.primeAnciennete)]);
          x.serie('Répartition des charges et retenues', const ['CNSS ouvrière', 'CNSS patronale', 'VPS', 'ITS', 'ORTB'], 'Montant',
              [paiSomme(calc, (k) => k.cnssOuvriere), paiSomme(calc, (k) => k.cnssPatronale), paiSomme(calc, (k) => k.vps), paiSomme(calc, (k) => k.its), paiSomme(calc, (k) => k.ortb)]);
          x.serie('Évolution de la masse salariale (12 mois)', labels, 'Masse salariale', masse);
        }
        for (final l in tries) {
          x.ligne('Masse salariale par service', l.libelle, money(l.valeur));
        }
        for (final e in ecarts) {
          x.ligne('Mois contre mois précédent', e.libelle, '${money(e.mois)} (M-1 : ${money(e.precedent)} ; ${paiPourcentageEcart(e)})');
        }

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionSigh(
            titre: 'Accès rapides',
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: RaccourcisSigh(aller: c.aller, items: const [
                RaccourciDef(id: 'm11-calcul', icone: LucideIcons.calculator, libelle: 'Calculer la paie', detail: 'Période en cours'),
                RaccourciDef(id: 'm11-bulletins', icone: LucideIcons.fileText, libelle: 'Bulletins de paie', detail: 'Édition et archivage'),
                RaccourciDef(id: 'm11-cotisations', icone: LucideIcons.landmark, libelle: 'Cotisations', detail: 'CNSS, ITS, VPS'),
                RaccourciDef(id: 'm11-validation', icone: LucideIcons.badgeCheck, libelle: 'Validation de la paie', detail: 'Avant diffusion'),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          KpiGrilleSigh(kpis: x.kpis([
            KpiSigh(libelle: 'Masse salariale brute', valeur: paiMontant(calc, (x) => x.brut), icone: LucideIcons.banknote),
            KpiSigh(libelle: 'Net à payer', valeur: paiMontant(calc, (x) => x.net), icone: LucideIcons.wallet, ton: TonSigh.succes),
            KpiSigh(libelle: 'Total des primes', valeur: paiMontant(calc, (x) => x.totalPrimes), icone: LucideIcons.gift, ton: TonSigh.info, indice: 'Grille des primes'),
            KpiSigh(libelle: 'Sanctions', valeur: paiMontant(calc, (x) => x.sanction), icone: LucideIcons.trendingDown, ton: TonSigh.danger),
            KpiSigh(
                libelle: 'CNSS part ouvrière',
                valeur: paiMontant(calc, (x) => x.cnssOuvriere),
                icone: LucideIcons.shield,
                ton: TonSigh.attention,
                indice: '${paiNum(taux.cnssOuvriere)} %'),
            KpiSigh(
                libelle: 'CNSS part patronale',
                valeur: paiMontant(calc, (x) => x.cnssPatronale),
                icone: LucideIcons.building2,
                ton: TonSigh.attention,
                indice: '${paiNum(taux.cnssPatronale)} %'),
            KpiSigh(libelle: 'ITS retenu', valeur: paiMontant(calc, (x) => x.its), icone: LucideIcons.landmark, ton: TonSigh.info),
            KpiSigh(libelle: 'Coût employeur total', valeur: paiMontant(calc, (x) => x.coutEmployeur), icone: LucideIcons.calculator, ton: TonSigh.neutre),
          ])),
          const SizedBox(height: 16),
          if (calc.isEmpty)
            NoteSigh(paiAvisSansSalaire(c.magasin.collection('personnel').actives) ?? 'Aucun agent à calculer.', ton: TonSigh.attention, icone: LucideIcons.wallet)
          else
          deuxCartes(
            CarteSigh(
                titre: 'Décomposition de la masse salariale',
                child: GraphiqueAnneau(
                    etiquettes: const ['Salaires de base', 'Primes', 'Prime d’ancienneté'],
                    valeurs: [paiSomme(calc, (x) => x.salaireBase), paiSomme(calc, (x) => x.totalPrimes), paiSomme(calc, (x) => x.primeAnciennete)])),
            CarteSigh(
                titre: 'Répartition des charges et retenues',
                child: GraphiqueBarres(
                    etiquettes: const ['CNSS ouvrière', 'CNSS patronale', 'VPS', 'ITS', 'ORTB'],
                    horizontal: true,
                    hauteur: 260,
                    series: [
                      SerieGraphique('Montant', [
                        paiSomme(calc, (x) => x.cnssOuvriere),
                        paiSomme(calc, (x) => x.cnssPatronale),
                        paiSomme(calc, (x) => x.vps),
                        paiSomme(calc, (x) => x.its),
                        paiSomme(calc, (x) => x.ortb),
                      ])
                    ])),
          ),
          const SizedBox(height: 16),
          CarteSigh(
              key: const Key('pai:tb:comparaison'),
              titre: 'Mois contre mois précédent',
              child: MiniTableauSigh(colonnes: [
                ColonneMini('Grandeur', (r) => '${r['k']}'),
                ColonneMini('Mois', (r) => '${r['m']}', droite: true),
                ColonneMini('Mois précédent', (r) => '${r['p']}', droite: true),
                ColonneMini('Variation', (r) => '${r['v']}', droite: true),
              ], lignes: [
                for (final e in ecarts) {'k': e.libelle, 'm': money(e.mois), 'p': mois == 0 ? '—' : money(e.precedent), 'v': mois == 0 ? '—' : paiPourcentageEcart(e)}
              ])),
          const SizedBox(height: 16),
          deuxCartes(
            CarteSigh(titre: 'Masse salariale par service', child: ClassementSigh(tries)),
            CarteSigh(
                titre: 'Évolution de la masse salariale (12 mois)',
                child: calc.isEmpty
                    ? const Text('Masse salariale non calculable : aucun salaire de base renseigné.', key: Key('pai:masse:vide'))
                    : GraphiqueLigne(etiquettes: labels, series: [SerieGraphique('Masse salariale', masse, couleur: JetonsShell.navy900)])),
          ),
        ]);
      },
    );
  }
}
