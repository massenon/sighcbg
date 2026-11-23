import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart'
    show
        MobCarteIndicateur,
        MobTableauDirection,
        mobCartesPilotage,
        mobCartesTableau,
        mobFormaterIndicateur,
        mobFraicheurTableau,
        mobLireIndicateur,
        mobLibellesEcransDirection,
        mobPhraseFraicheur,
        mobRefusTableauAbsent,
        mobRefusValidationAuPoste,
        mobVariationIndicateur;

import '../core/theme.dart';
import '../moteur/moteur_mobile.dart';
import 'commun.dart';
import 'garde_droit.dart';

/// LE TÉLÉPHONE DE LA DIRECTION (23/11/2026) : tableau de bord, « Pilotage & analyse » et validations en LECTURE. Ce que ces écrans montrent est ce que la mère a diffusé par le canal
/// chiffré (agrégats non nominatifs, jamais recalculés ici) ; chaque écran dit QUAND la mère l'a établi, et « non disponible » n'est jamais un zéro. Les droits viennent de la matrice,
/// relus à chaque affichage : un écran dont le droit est retiré se ferme en le disant.

/// Le tableau reçu, ou le refus nommé « rien reçu ». [maintenant] : l'horloge (les tests la fixent).
class _ParTableau extends StatelessWidget {
  const _ParTableau({required this.moteur, required this.maintenant, required this.construire});
  final MoteurMobile moteur;
  final DateTime Function() maintenant;
  final Widget Function(BuildContext, TableauRecu) construire;

  @override
  Widget build(BuildContext context) {
    final m = moteur;
    if (m is! ExtensionsDirection) return const SizedBox.shrink();
    return ValueListenableBuilder<TableauRecu?>(
      valueListenable: (m as ExtensionsDirection).tableauDirection,
      builder: (c, recu, _) {
        if (recu == null) {
          return ListView(padding: const EdgeInsets.all(12), children: [
            Container(key: const Key('tableau-absent'), child: CarteRefus(mobRefusTableauAbsent)),
          ]);
        }
        return construire(c, recu);
      },
    );
  }
}

/// La date d'établissement, en toutes lettres : la donnée la plus fraîche que le téléphone détienne, qu'il soit en ligne ou non.
class BandeauFraicheur extends StatelessWidget {
  const BandeauFraicheur({super.key, required this.tableau, required this.maintenant});
  final MobTableauDirection tableau;
  final DateTime maintenant;

  @override
  Widget build(BuildContext context) {
    final ancien = mobFraicheurTableau(tableau.genereLe, maintenant).ancien;
    return Container(
      key: const Key('fraicheur'),
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      color: ancien ? Theme.of(context).colorScheme.errorContainer : Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Text(mobPhraseFraicheur(tableau.genereLe, maintenant), style: Theme.of(context).textTheme.bodySmall),
    );
  }
}

class _CarteIndicateur extends StatelessWidget {
  const _CarteIndicateur({required this.carte, required this.valeur, this.avant, required this.avecVariation});
  final MobCarteIndicateur carte;
  final int? valeur, avant;
  final bool avecVariation;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final v = avecVariation ? mobVariationIndicateur(valeur, avant, carte.sens) : null;
    final couleur = v?.bon == null ? null : (v!.bon! ? Colors.green.shade700 : ThemeSigh.danger);
    return Card(
      key: Key('indicateur-${carte.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(carte.libelle, style: t.bodySmall),
          const SizedBox(height: 4),
          Text(mobFormaterIndicateur(valeur, carte.format), key: Key('valeur-${carte.id}'), style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          if (avecVariation)
            Text(
              v == null ? 'Variation : non disponible' : (v.delta == 0 ? 'Inchangé depuis le message précédent' : 'Depuis le message précédent : ${v.delta > 0 ? '+' : '−'}${mobFormaterIndicateur(v.delta.abs(), carte.format)}'),
              key: Key('variation-${carte.id}'),
              style: t.bodySmall?.copyWith(color: couleur),
            ),
        ]),
      ),
    );
  }
}

String _etatJeu(MobTableauDirection t) => t.instantane['etat_jeu'] == 'demonstration' ? 'Données de démonstration : ce ne sont pas celles de la clinique.' : '';

/// « Tableau de bord décisionnel » : l'activité du mois, la facturation, le stock, la comptabilité.
class TableauDeBord extends StatelessWidget {
  const TableauDeBord({super.key, required this.moteur, this.horloge});
  final MoteurMobile moteur;

  /// L'horloge (les tests la fixent) ; absente, l'heure du téléphone.
  final DateTime Function()? horloge;
  DateTime Function() get maintenant => horloge ?? DateTime.now;

  @override
  Widget build(BuildContext context) => GardeDroit(
        droits: moteur.droits,
        ecran: 'tableau-de-bord',
        construire: (_) => _ParTableau(
          moteur: moteur,
          maintenant: maintenant,
          construire: (c, r) {
            final i = r.tableau.instantane;
            final code = i['comptabilite'] is Map ? (i['comptabilite'] as Map)['prochaine_echeance_code'] : null;
            final date = i['comptabilite'] is Map ? (i['comptabilite'] as Map)['prochaine_echeance_date'] : null;
            return Column(children: [
              BandeauFraicheur(tableau: r.tableau, maintenant: maintenant()),
              Expanded(
                child: ListView(key: const Key('tableau-de-bord'), padding: const EdgeInsets.all(12), children: [
                  if (_etatJeu(r.tableau).isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_etatJeu(r.tableau), key: const Key('etat-jeu'), style: const TextStyle(fontStyle: FontStyle.italic))),
                  for (final carte in mobCartesTableau) _CarteIndicateur(carte: carte, valeur: mobLireIndicateur(i, carte.chemin), avecVariation: false),
                  Card(
                    key: const Key('indicateur-prochaine-echeance'),
                    child: ListTile(title: const Text('Prochaine échéance fiscale'), subtitle: Text(code == null || date == null ? 'non disponible' : '$code · ${_dateFr('$date')}')),
                  ),
                ]),
              ),
            ]);
          },
        ),
      );
}

String _dateFr(String iso) {
  final p = iso.split('-');
  return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : iso;
}

/// « Pilotage & analyse » : la population suivie, l'occupation, les utilisateurs et les montants du mois, chacun comparé au message précédent reçu.
class Pilotage extends StatelessWidget {
  const Pilotage({super.key, required this.moteur, this.horloge});
  final MoteurMobile moteur;

  /// L'horloge (les tests la fixent) ; absente, l'heure du téléphone.
  final DateTime Function()? horloge;
  DateTime Function() get maintenant => horloge ?? DateTime.now;

  @override
  Widget build(BuildContext context) => GardeDroit(
        droits: moteur.droits,
        ecran: 'pilotage',
        construire: (_) => _ParTableau(
          moteur: moteur,
          maintenant: maintenant,
          construire: (c, r) {
            final i = r.tableau.instantane;
            final postes = i['postes'] is List ? (i['postes'] as List) : const [];
            final instants = [for (final p in postes) if (p is Map && p['derniere_synchro'] is int && (p['derniere_synchro'] as int) > 0) p['derniere_synchro'] as int];
            final plusAncien = instants.isEmpty ? null : DateTime.fromMillisecondsSinceEpoch(instants.reduce((a, b) => a < b ? a : b), isUtc: true);
            return Column(children: [
              BandeauFraicheur(tableau: r.tableau, maintenant: maintenant()),
              Expanded(
                child: ListView(key: const Key('pilotage'), padding: const EdgeInsets.all(12), children: [
                  if (_etatJeu(r.tableau).isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_etatJeu(r.tableau), key: const Key('etat-jeu'), style: const TextStyle(fontStyle: FontStyle.italic))),
                  for (final carte in mobCartesPilotage)
                    _CarteIndicateur(
                      carte: carte,
                      valeur: mobLireIndicateur(i, carte.chemin),
                      avant: r.avant == null ? null : mobLireIndicateur(r.avant!.instantane, carte.chemin),
                      avecVariation: true,
                    ),
                  Card(
                    key: const Key('indicateur-postes'),
                    child: ListTile(
                      title: const Text('Postes suivis par la mère'),
                      subtitle: Text(postes.isEmpty
                          ? 'non disponible'
                          : '${postes.length} poste${postes.length > 1 ? 's' : ''}${plusAncien == null ? '' : ' · la synchronisation la plus ancienne date de ${mobPhraseFraicheur(plusAncien, maintenant()).replaceFirst('Établi le ', '')}'}'),
                    ),
                  ),
                ]),
              ),
            ]);
          },
        ),
      );
}

/// « Validations en attente » : la liste des éléments à valider que ce profil peut voir, en LECTURE. Valider est un geste réservé qui se pose au poste : la commande est ABSENTE
/// du téléphone, et chaque famille renvoie « à valider au poste » (refus nommé).
class Validations extends StatelessWidget {
  const Validations({super.key, required this.moteur, this.horloge});
  final MoteurMobile moteur;

  /// L'horloge (les tests la fixent) ; absente, l'heure du téléphone.
  final DateTime Function()? horloge;
  DateTime Function() get maintenant => horloge ?? DateTime.now;

  @override
  Widget build(BuildContext context) => GardeDroit(
        droits: moteur.droits,
        ecran: 'validations',
        construire: (_) => _ParTableau(
          moteur: moteur,
          maintenant: maintenant,
          construire: (c, r) {
            final t = r.tableau;
            return Column(children: [
              BandeauFraicheur(tableau: t, maintenant: maintenant()),
              Expanded(
                child: ListView(key: const Key('validations'), padding: const EdgeInsets.all(12), children: [
                  Text(
                    t.totalAValider == 0
                        ? 'Rien à valider pour votre profil.'
                        : '${t.totalAValider} élément${t.totalAValider > 1 ? 's' : ''} à valider, lecture seule : la validation se pose au poste de la clinique.',
                    key: const Key('validations-total'),
                    style: Theme.of(c).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  for (final f in t.validations)
                    Card(
                      key: Key('famille-${f.famille}'),
                      child: ExpansionTile(
                        title: Text(f.libelle),
                        subtitle: Text('${f.enAttente} en attente · ${f.module}'),
                        children: [
                          for (final e in f.elements) ListTile(dense: true, key: Key('element-${f.famille}-${e.id}'), title: Text(e.libelle)),
                          if (f.enAttente > f.elements.length) ListTile(dense: true, title: Text('… et ${f.enAttente - f.elements.length} autre(s), à voir au poste')),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                            child: Container(key: Key('au-poste-${f.famille}'), child: CarteRefus(mobRefusValidationAuPoste(f.libelle))),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text('Écran du poste : « ${mobLibellesEcransDirection['validations']} ».', style: Theme.of(c).textTheme.bodySmall),
                ]),
              ),
            ]);
          },
        ),
      );
}
