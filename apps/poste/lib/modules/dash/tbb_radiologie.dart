import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/service_parametres.dart' show seuilClinique;
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'tba_commun.dart' show tbaDateHeure, tbaHeure, tbaMiniTableau;
import 'tbb_commun.dart';

/// `dash-responsable-radiologie` — « Tableau de bord — Responsable Radiologie » (demande de la Direction du 25/11/2026) : il EXÉCUTE l'imagerie, il ne prescrit pas ;
/// aucun montant. Premier regard (examens payés à exécuter), accès rapides (écrans ouverts au profil SEULEMENT), parcours, huit indicateurs, alertes (urgentes ; demandes
/// sans compte rendu rendu depuis N jours, N = réglage daté `imagerie.alerteSansCompteRenduJours`, à valider), demandes du jour, demandes du mois par modalité.
/// Les règles de lecture sont au domaine (`tbbRadiologie`).
class EcranDashResponsableRadiologie extends StatelessWidget with EcranMaquette {
  const EcranDashResponsableRadiologie({super.key});

  @override
  String get titre => 'Tableau de bord — Responsable Radiologie';

  @override
  String get description =>
      'Demandes d’imagerie à exécuter, comptes rendus à rédiger et à rendre, délai de rendu, activité par modalité et alertes — sans prescription ni accès financier.';

  @override
  Widget build(BuildContext context) => TableauTbb(
        collections: const ['demandesImagerie', 'resultatsImagerie', 'examensImagerie', parCollectionParametres],
        construire: (c) {
          final r = tbbRadiologie(
              demandes: lire(c, 'demandesImagerie'),
              comptesRendus: lire(c, 'resultatsImagerie'),
              catalogue: lire(c, 'examensImagerie'),
              auj: c.aujourdhui,
              seuilSansCompteRenduJours: seuilClinique(c.magasin, tbbCleAlerteSansCompteRenduJours, c.aujourdhui),
              delaiAberrationJours: seuilClinique(c.magasin, pilCleDelaiAberrationImagerie, c.aujourdhui));
          bool ouvert(String id) => c.ouvre?.call(id) ?? true;
          return TbbDisposition(
            releve: r.releve,
            raccourcis: [
              for (final x in const [
                ('m2-dashboard-imagerie', 'scan-line', 'Poste d’imagerie', 'Payés à exécuter, file d’attente'),
                ('m2-imagerie-demandes', 'clipboard-list', 'Demandes d’imagerie', 'Registre des demandes'),
                ('m2-echographie-galerie', 'images', 'Galerie des clichés', 'Rattachés au patient et au compte rendu'),
                ('m2-stats-echographie', 'chart-column', 'Statistiques de l’imagerie', 'Activité par modalité'),
              ])
                if (ouvert(x.$1)) raccourci(x.$1, x.$2, x.$3, x.$4),
            ],
            parcours: const [
              ParcoursDef('Exécuter un examen d’imagerie', 'scan-line', action: 'Poste d’imagerie', detail: 'Une demande est payée.', [
                EtapeDef('Prendre la demande payée', ecran: 'm2-dashboard-imagerie', detail: 'Une demande encore à la caisse reste verrouillée.'),
                EtapeDef('Réaliser l’examen et saisir le compte rendu', ecran: 'm2-imagerie-demandes'),
                EtapeDef('Rédiger la conclusion', ecran: 'm2-imagerie-demandes', detail: 'Obligatoire avant de rendre : le prescripteur lit celle-là.'),
                EtapeDef('Rendre au prescripteur', ecran: 'm2-imagerie-demandes'),
                EtapeDef('Le clinicien décide', poste: 'Consultation'),
              ]),
            ],
            sections: [
              _Alertes(r: r, ouvert: ouvert),
              deuxColonnes([
                CarteSigh(
                    key: const Key('tbb-radio:jour'),
                    titre: 'Demandes du jour',
                    sansRemplissage: true,
                    child: tbaMiniTableau([
                      ColonneMini('Heure', (d) => tbaHeure(d['dateHeure'])),
                      ColonneMini('Patient', (d) => '${d['patient'] ?? '—'}'),
                      ColonneMini('Examen', (d) => '${d['examen'] ?? d['examenCode'] ?? '—'}'),
                      ColonneMini('État', (d) => etatImagerie(d['statut']).libelle,
                          rendu: (d) => BadgeSigh(etatImagerie(d['statut']).libelle, ton: tonDe(etatImagerie(d['statut']).ton))),
                    ], r.duJour, vide: 'Aucune demande d’imagerie aujourd’hui.')),
                CarteSigh(
                    key: const Key('tbb-radio:modalites'),
                    titre: 'Demandes du mois par modalité',
                    child: r.parModalite.isEmpty
                        ? videCarte('Aucune demande d’imagerie ce mois-ci.', 'chart-column')
                        : ClassementSigh(r.parModalite)),
              ]),
            ],
          );
        },
      );
}

/// Les alertes : urgentes en cours et demandes sans compte rendu rendu depuis le seuil du réglage ; le détail en tableau. Un lien n'existe que si l'écran est ouvert au profil.
class _Alertes extends StatelessWidget {
  const _Alertes({required this.r, required this.ouvert});
  final TbbRadiologie r;
  final bool Function(String) ouvert;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final aSurveiller = <Map<String, Object?>>[
      for (final d in r.urgentes) {...d, '_motif': 'Urgente'},
      for (final d in r.sansCompteRendu)
        if (!r.urgentes.contains(d)) {...d, '_motif': 'Sans compte rendu rendu'},
    ];
    final lignes = <(String, TonSigh)>[
      if (r.urgentes.isNotEmpty) ('${nombre(r.urgentes.length)} demande(s) urgente(s) dont le compte rendu n’est pas rendu.', TonSigh.danger),
      if (r.sansCompteRendu.isNotEmpty)
        ('${nombre(r.sansCompteRendu.length)} demande(s) payée(s) ou exécutée(s) sans compte rendu rendu depuis ${nombre(r.seuilSansCompteRenduJours)} jours ou plus (seuil à valider).',
            TonSigh.attention),
    ];
    return CarteSigh(
      key: const Key('tbb-radio:alertes'),
      titre: 'Alertes',
      actions: [
        if (aSurveiller.isNotEmpty && ouvert('m2-imagerie-demandes')) lienIcone('Demandes d’imagerie', 'arrow-right', () => c.aller('m2-imagerie-demandes')),
      ],
      child: lignes.isEmpty
          ? videCarte('Aucune alerte : aucune demande urgente en cours, aucune demande sans compte rendu depuis ${nombre(r.seuilSansCompteRenduJours)} jours.', 'check-circle-2')
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (texte, ton) in lignes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    Icon(LucideIcons.triangleAlert, size: 16, color: ton.icone600),
                    const SizedBox(width: 8),
                    Expanded(child: Text(texte, style: TextStyle(color: ton.texte900, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500))),
                  ]),
                ),
              const SizedBox(height: 4),
              tbaMiniTableau([
                ColonneMini('Demandée le', (d) => tbaDateHeure(d['dateHeure'])),
                ColonneMini('Patient', (d) => '${d['patient'] ?? '—'}'),
                ColonneMini('Examen', (d) => '${d['examen'] ?? d['examenCode'] ?? '—'}'),
                ColonneMini('État', (d) => etatImagerie(d['statut']).libelle),
                ColonneMini('Alerte', (d) => '${d['_motif']}',
                    rendu: (d) => BadgeSigh('${d['_motif']}', ton: d['_motif'] == 'Urgente' ? TonSigh.danger : TonSigh.attention)),
              ], aSurveiller),
            ]),
    );
  }
}
