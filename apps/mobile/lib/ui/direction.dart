import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart'
    show
        DecisionMobile,
        EtatDecisionMobile,
        MobCarteIndicateur,
        MobElementAValider,
        MobFamilleAValider,
        MobTableauDirection,
        RefusMobile,
        gesteValiderADistance,
        mobCartesPilotage,
        mobCartesTableau,
        mobFormaterIndicateur,
        mobFraicheurTableau,
        mobLireIndicateur,
        mobLibellesEcransDirection,
        mobPhraseFraicheur,
        mobRefusPublicationSuspendue,
        mobRefusTableauAbsent,
        mobRefusValidationAuPoste,
        mobVariationIndicateur;

import '../core/theme.dart';
import '../moteur/moteur_mobile.dart';
import 'commun.dart';
import 'garde_droit.dart';
import 'ventilations.dart';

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
    // Publication suspendue par la clinique : ni indicateur, ni ventilation, ni validation ; le téléphone le DIT (le canal chiffré suit l'interrupteur de publication).
    return ValueListenableBuilder<DateTime?>(
      valueListenable: (m as ExtensionsDirection).publicationSuspendue,
      builder: (c, suspendue, _) {
        if (suspendue != null) {
          return ListView(padding: const EdgeInsets.all(12), children: [
            Container(key: const Key('publication-suspendue'), child: CarteRefus(mobRefusPublicationSuspendue)),
            Text('Suspendue depuis le ${_dateHeureFr(suspendue)}.', key: const Key('publication-suspendue-depuis'), style: Theme.of(c).textTheme.bodySmall),
          ]);
        }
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
      },
    );
  }
}

String _dateHeureFr(DateTime d) {
  final l = d.toLocal();
  String d2(int n) => n.toString().padLeft(2, '0');
  return '${d2(l.day)}/${d2(l.month)}/${l.year} à ${d2(l.hour)}h${d2(l.minute)}';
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
                  VentilationsFinance(ventilations: r.tableau.ventilations),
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
                  VentilationsActivite(ventilations: r.tableau.ventilations),
                ]),
              ),
            ]);
          },
        ),
      );
}

/// « Validations en attente » : la liste des éléments à valider que ce profil peut voir. Le détenteur du geste réservé « valider à distance » (Direction, selon la fiche de rôle) les VALIDE depuis son
/// téléphone par une DÉCISION SIGNÉE (motif obligatoire) que la mère contrôle puis applique sous son rôle ; l'écran dit « transmise à la mère, en attente » jusqu'à son acquittement, jamais « validé »
/// avant. Sans le geste, la commande est ABSENTE du téléphone et chaque famille renvoie « à valider au poste » (refus nommé). Le droit est relu à chaque affichage : retiré, la commande disparaît à chaud.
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
          construire: (c, r) => ValueListenableBuilder<EtatDroits>(
            valueListenable: moteur.droits,
            builder: (c, _, __) {
              final t = r.tableau;
              final ext = moteur as ExtensionsDirection;
              // La commande n'existe que pour qui détient le geste réservé (matrice en force, évaluée à chaque affichage).
              final peut = moteur.droits.peutGeste(gesteValiderADistance);
              return ValueListenableBuilder<Map<String, DecisionMobile>>(
                valueListenable: ext.decisions,
                builder: (c, decisions, _) => Column(children: [
                  BandeauFraicheur(tableau: t, maintenant: maintenant()),
                  Expanded(
                    child: ListView(key: const Key('validations'), padding: const EdgeInsets.all(12), children: [
                      Text(
                        t.totalAValider == 0
                            ? 'Rien à valider pour votre profil.'
                            : (peut
                                ? '${t.totalAValider} élément${t.totalAValider > 1 ? 's' : ''} à valider : vous pouvez les valider ici par une décision signée (motif obligatoire), que la mère contrôle puis applique sous votre rôle.'
                                : '${t.totalAValider} élément${t.totalAValider > 1 ? 's' : ''} à valider, lecture seule : la validation se pose au poste de la clinique.'),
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
                              for (final e in f.elements) _ElementAValider(ext: ext, famille: f, element: e, peut: peut, decision: decisions['${f.famille}|${e.id}']),
                              if (f.enAttente > f.elements.length) ListTile(dense: true, title: Text('… et ${f.enAttente - f.elements.length} autre(s), à voir au poste')),
                              if (!peut)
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
                ]),
              );
            },
          ),
        ),
      );
}

/// Un élément à valider : son libellé, son état d'acquittement, et (pour le détenteur du geste) la commande « Valider (signé) ».
class _ElementAValider extends StatelessWidget {
  const _ElementAValider({required this.ext, required this.famille, required this.element, required this.peut, this.decision});
  final ExtensionsDirection ext;
  final MobFamilleAValider famille;
  final MobElementAValider element;
  final bool peut;
  final DecisionMobile? decision;

  @override
  Widget build(BuildContext context) {
    final d = decision;
    final refusee = d != null && d.etat == EtatDecisionMobile.refusee;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ListTile(
        dense: true,
        key: Key('element-${famille.famille}-${element.id}'),
        title: Text(element.libelle),
        subtitle: d == null || refusee ? null : Text(d.texte, key: Key('decision-${famille.famille}-${element.id}')),
        trailing: peut && (d == null || refusee)
            ? FilledButton.tonal(
                key: Key('valider-${famille.famille}-${element.id}'),
                onPressed: () => _signer(context),
                child: const Text('Valider (signé)'),
              )
            : null,
      ),
      if (refusee)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Container(key: Key('decision-${famille.famille}-${element.id}'), child: CarteRefus(RefusMobile(d.code ?? 'REFUS', d.texte, (d.geste ?? '').isEmpty ? 'Refaire la validation' : d.geste!))),
        ),
    ]);
  }

  Future<void> _signer(BuildContext context) => showDialog<void>(
        context: context,
        builder: (_) => _DialogueSignature(ext: ext, famille: famille, element: element),
      );
}

/// Le motif (obligatoire) puis « Signer et envoyer » : la décision part sous le nom de l'agent appairé et le rôle fixé par la mère.
class _DialogueSignature extends StatefulWidget {
  const _DialogueSignature({required this.ext, required this.famille, required this.element});
  final ExtensionsDirection ext;
  final MobFamilleAValider famille;
  final MobElementAValider element;

  @override
  State<_DialogueSignature> createState() => _EtatDialogueSignature();
}

class _EtatDialogueSignature extends State<_DialogueSignature> {
  final _motif = TextEditingController();
  RefusMobile? _refus;
  bool _envoi = false;

  @override
  void dispose() {
    _motif.dispose();
    super.dispose();
  }

  Future<void> _envoyer() async {
    setState(() {
      _envoi = true;
      _refus = null;
    });
    try {
      await widget.ext.valider(famille: widget.famille.famille, id: widget.element.id, libelle: widget.element.libelle, motif: _motif.text);
      if (mounted) Navigator.of(context).pop();
    } on RefusMobile catch (r) {
      if (mounted) {
        setState(() {
          _refus = r;
          _envoi = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        key: const Key('dialogue-signature'),
        title: Text('Valider « ${widget.element.libelle} »'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${widget.famille.libelle}. Votre décision est signée (auteur, rôle, date et heure, motif, empreinte) et envoyée à la mère, qui la contrôle chez elle avant de l’appliquer.',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            TextField(key: const Key('motif-validation'), controller: _motif, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Motif de la validation (obligatoire)')),
            if (_refus != null) Container(key: const Key('refus-signature'), child: CarteRefus(_refus!)),
          ]),
        ),
        actions: [
          TextButton(key: const Key('annuler-signature'), onPressed: _envoi ? null : () => Navigator.of(context).pop(), child: const Text('Annuler')),
          FilledButton(key: const Key('signer-envoyer'), onPressed: _envoi ? null : _envoyer, child: const Text('Signer et envoyer')),
        ],
      );
}
