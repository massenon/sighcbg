import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m9/commun.dart' show carteValideLe;
import 'tba_commun.dart' show tbaMiniTableau, tbaMono;
import 'tbb_commun.dart';

/// `dash-responsable-assurance` — « Tableau de bord — Responsable Assurance » (demande de la Direction du 25/11/2026) : prises en charge du jour, assurés et cartes
/// expirées (RG-09), créances des assureurs par ancienneté (quatre tranches tirées des bornes du réglage de la balance des assureurs), factures à un tiers par tiers
/// payeur (émises, en attente, impayées, échues), relevés mensuels à émettre, règlements du mois, alertes, accès rapides (écrans ouverts au profil SEULEMENT).
/// Ni comptabilité ni dossier médical. Les règles de lecture sont au domaine (`tbbAssurance`).
class EcranDashResponsableAssurance extends StatelessWidget with EcranMaquette {
  const EcranDashResponsableAssurance({super.key});

  @override
  String get titre => 'Tableau de bord — Responsable Assurance';

  @override
  String get description =>
      'Prises en charge du jour, cartes expirées, créances des assureurs par ancienneté, factures à un tiers, relevés à émettre et règlements du mois — sans comptabilité ni dossier médical.';

  @override
  Widget build(BuildContext context) => TableauTbb(
        collections: const [
          'assureurs', 'patients', 'factures', 'relances', 'couverturesAssurance', 'facturesMere', colFacturesTiers, colReglementsTiers, colLettragesTiers, parCollectionParametres
        ],
        construire: (c) {
          final parametres = c.magasin.collection(parCollectionParametres).actives;
          final jour = iso(c.aujourdhui);
          final r = tbbAssurance(
              assureurs: lire(c, 'assureurs'),
              patients: lire(c, 'patients'),
              factures: lire(c, 'factures'),
              relances: lire(c, 'relances'),
              facturesMere: lire(c, 'facturesMere'),
              facturesTiers: lire(c, colFacturesTiers),
              reglementsTiers: lire(c, colReglementsTiers),
              lettragesTiers: c.magasin.collection(colLettragesTiers).actives,
              carteValide: (p) => carteValideLe(c, p),
              bornesAssureurs: bornesBalanceAgeeAssureurA(parametres, jour),
              bornesTiers: bornesBalanceAgeeTiersA(parametres, jour),
              auj: c.aujourdhui);
          bool ouvert(String id) => c.ouvre?.call(id) ?? true;
          final nomAssureur = {for (final a in lire(c, 'assureurs')) '${a['code']}': '${a['nom']}'};
          return TbbDisposition(
            releve: r.releve,
            raccourcis: [
              for (final x in const [
                ('m8-factures-tiers', 'file-text', 'Factures à un tiers', 'Émission, règlements et créances des tiers'),
                ('m9-factures-assureur', 'file-spreadsheet', 'Relevé & facture mensuelle assureur', 'Le relevé et la facture du mois'),
                ('m9-assures', 'id-card', 'Assurés & cartes', 'Validité de la carte à la date'),
                ('m9-creances', 'hand-coins', 'Créances', 'Balance âgée par compagnie'),
                ('m9-relances', 'bell-ring', 'Relances', 'À envoyer aux assureurs'),
                ('m9-prises-en-charge', 'shield-check', 'Prises en charge', 'Accords des compagnies'),
              ])
                if (ouvert(x.$1)) raccourci(x.$1, x.$2, x.$3, x.$4),
            ],
            parcours: const [
              ParcoursDef('Recouvrer la part d’un assureur', 'hand-coins', action: 'Assurés & cartes', detail: 'Une facture assurée est émise.', [
                EtapeDef('Contrôler la carte de l’assuré', ecran: 'm9-assures', detail: 'Carte non valide à la date : facturation intégrale au patient.'),
                EtapeDef('Émettre le relevé et la facture du mois', ecran: 'm9-factures-assureur'),
                EtapeDef('Suivre la créance par ancienneté', ecran: 'm9-creances'),
                EtapeDef('Relancer la compagnie', ecran: 'm9-relances'),
                EtapeDef('L’encaissement est passé en comptabilité', poste: 'Comptable'),
              ]),
            ],
            sections: [
              _Alertes(r: r, ouvert: ouvert),
              deuxColonnes([
                CarteSigh(
                    key: const Key('tbb-assu:pec-jour'),
                    titre: 'Prises en charge du jour',
                    sansRemplissage: true,
                    child: tbaMiniTableau([
                      ColonneMini('N° facture', (f) => '${f['numero'] ?? ''}', rendu: (f) => tbaMono(f['numero'])),
                      ColonneMini('Patient', (f) => '${f['patient'] ?? '—'}'),
                      ColonneMini('Assureur', (f) => nomAssureur['${f['assureur']}'] ?? '${f['assureur']}'),
                      ColonneMini('Part assureur', (f) => money(f['partAssurance']), droite: true),
                    ], r.prisesEnChargeDuJour, vide: 'Aucune prise en charge aujourd’hui.')),
                CarteSigh(
                    key: const Key('tbb-assu:releves'),
                    titre: 'Relevés mensuels à émettre — ${moisAnnee(DateTime.parse('${r.moisReleve}-01'))}',
                    sansRemplissage: true,
                    child: tbaMiniTableau([
                      ColonneMini('Compagnie', (l) => '${l['nom']}'),
                      ColonneMini('Factures', (l) => nombre(l['factures'] as int), droite: true),
                      ColonneMini('Part assureur', (l) => money(l['part']), droite: true),
                    ], [
                      for (final x in r.relevesAEmettre) {'nom': x.nom, 'factures': x.factures, 'part': x.partAssureur}
                    ], vide: 'Aucun relevé à émettre : chaque compagnie servie ce mois-là a sa facture mère.')),
              ]),
              CarteSigh(
                  key: const Key('tbb-assu:creances'),
                  titre: 'Créances des assureurs par ancienneté',
                  sansRemplissage: true,
                  child: tbaMiniTableau([
                    ColonneMini('Compagnie', (l) => '${l['nom']}'),
                    for (var i = 0; i < r.libellesTranches.length; i++) ColonneMini(r.libellesTranches[i], (l) => money((l['tranches'] as List<double>)[i]), droite: true),
                    ColonneMini('Total', (l) => money(l['total']), droite: true),
                  ], [
                    for (final x in r.creancesAssureurs) {'nom': x.nom, 'tranches': x.tranches, 'total': x.total}
                  ], vide: 'Aucune créance sur les assureurs.')),
              CarteSigh(
                  key: const Key('tbb-assu:tiers'),
                  titre: 'Factures à un tiers, par tiers payeur',
                  sansRemplissage: true,
                  child: tbaMiniTableau([
                    ColonneMini('Tiers payeur', (l) => '${l['nom']}'),
                    ColonneMini('Émises', (l) => nombre(l['emises'] as int), droite: true),
                    ColonneMini('En attente', (l) => nombre(l['brouillons'] as int), droite: true),
                    ColonneMini('Impayé', (l) => money(l['du']), droite: true),
                    ColonneMini('Dont échu', (l) => (l['echeanceIncalculable'] as int) > 0 && (l['echu'] as int) == 0 ? 'non calculable' : money(l['echu']), droite: true),
                  ], [
                    for (final x in r.tiers) {'nom': x.nom, 'emises': x.emises, 'brouillons': x.brouillons, 'du': x.du, 'echu': x.echu, 'echeanceIncalculable': x.echeanceIncalculable}
                  ], vide: 'Aucune facture à un tiers.')),
            ],
          );
        },
      );
}

/// Les alertes : cartes expirées, créances échues des tiers, créances des assureurs dans la dernière tranche, relevés à émettre. Un lien n'existe que si l'écran est ouvert.
class _Alertes extends StatelessWidget {
  const _Alertes({required this.r, required this.ouvert});
  final TbbAssurance r;
  final bool Function(String) ouvert;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final echuTiers = r.tiers.where((l) => l.echu > 0).toList();
    final vieilles = r.creancesAssureurs.where((x) => x.tranches.last > 0).toList();
    final alertes = <(String, TonSigh, String)>[
      if (r.cartesExpirees > 0) ('${nombre(r.cartesExpirees)} assuré(s) dont la carte n’est pas valide à la date : facturation intégrale au patient.', TonSigh.danger, 'm9-assures'),
      if (echuTiers.isNotEmpty)
        ('Créances échues sur ${nombre(echuTiers.length)} tiers payeur(s) : ${money(echuTiers.fold<int>(0, (n, l) => n + l.echu))} (échéance dépassée).', TonSigh.danger, 'm8-factures-tiers'),
      if (vieilles.isNotEmpty)
        ('${nombre(vieilles.length)} compagnie(s) avec des créances de ${r.libellesTranches.last} : ${money(vieilles.fold<double>(0, (n, x) => n + x.tranches.last))}.', TonSigh.attention, 'm9-creances'),
      if (r.relevesAEmettre.isNotEmpty)
        ('${nombre(r.relevesAEmettre.length)} relevé(s) mensuel(s) de ${moisAnnee(DateTime.parse('${r.moisReleve}-01'))} à émettre.', TonSigh.attention, 'm9-factures-assureur'),
    ];
    return CarteSigh(
      key: const Key('tbb-assu:alertes'),
      titre: 'Alertes',
      child: alertes.isEmpty
          ? videCarte('Aucune alerte : aucune carte expirée, aucune créance échue, aucun relevé en retard.', 'check-circle-2')
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (texte, ton, ecran) in alertes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    Icon(LucideIcons.triangleAlert, size: 16, color: ton.icone600),
                    const SizedBox(width: 8),
                    Expanded(child: Text(texte, style: TextStyle(color: ton.texte900, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500))),
                    if (ouvert(ecran)) ...[const SizedBox(width: 8), lienIcone('Ouvrir', 'arrow-right', () => c.aller(ecran))],
                  ]),
                ),
            ]),
    );
  }
}
