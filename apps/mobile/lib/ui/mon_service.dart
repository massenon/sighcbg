import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart'
    show
        DepotServiceLu,
        EtatDepotService,
        MobPatientService,
        MobTraitementService,
        RefusMobile,
        gesteExecuterServiceMobile,
        mobAlertesAffichees,
        mobCibleAdministration,
        mobEcranMonService,
        mobGenreServiceAdministrer,
        mobGenreServiceFait,
        mobLibelleMonService,
        mobPhraseFraicheurService,
        mobRefusMonServiceNonRecu,
        mobRefusPublicationSuspendue,
        mobRefusServiceNonAffecte,
        mobServiceAncienneApres;

import '../core/theme.dart';
import '../moteur/moteur_mobile.dart';
import 'commun.dart';
import 'garde_droit.dart';

/// Une cible tactile : au moins 48 px (mise en page tablette, le téléphone se tient aussi au lit du patient).
const double cibleTactile = 48;

/// « MON SERVICE » (23/11/2026) : le poste de soins du SERVICE du soignant, sur son téléphone ou sa tablette. Ce que l'écran montre est ce que la mère a diffusé par le canal chiffré (les seuls patients du
/// service fixé à l'appairage, rien d'un autre service, jamais recalculé ici), avec la DATE à laquelle la mère l'a établi. « Fait » et « Administrer » sont des dépôts signés que la mère applique par les gestes
/// existants : l'écran dit « transmis, en attente » puis l'acquittement de la mère, ou son refus nommé ; jamais « fait » avant elle. Les commandes sont ABSENTES sans le droit (matrice et geste réservé, relus à
/// chaque affichage). Le canal suit l'interrupteur de publication : suspendue, l'écran le dit et ne montre rien du service.
class MonService extends StatelessWidget {
  const MonService({super.key, required this.moteur, this.maintenant});
  final MoteurMobile moteur;

  /// L'horloge (les tests la fixent).
  final DateTime Function()? maintenant;

  DateTime _now() => (maintenant ?? DateTime.now)().toUtc();

  @override
  Widget build(BuildContext context) {
    final m = moteur;
    if (m is! ExtensionsService) return const SizedBox.shrink();
    final ext = m as ExtensionsService;
    // L'écran suit la matrice à chaque décision de la mère : le droit de voir retiré, il se ferme en le disant ; celui d'écrire retiré, les commandes disparaissent.
    return GardeDroit(
      droits: moteur.droits,
      ecran: mobEcranMonService,
      construire: (c) => ValueListenableBuilder<DateTime?>(
        valueListenable: ext.publicationSuspendue,
        builder: (c, suspendue, _) {
          if (suspendue != null) {
            return ListView(padding: const EdgeInsets.all(12), children: [
              Container(key: const Key('service-publication-suspendue'), child: CarteRefus(mobRefusPublicationSuspendue)),
            ]);
          }
          return ValueListenableBuilder<VueServiceRecue?>(
            valueListenable: ext.monService,
            builder: (c, recu, _) {
              if (recu == null) {
                final r = ext.serviceAffecte.isEmpty ? mobRefusServiceNonAffecte : mobRefusMonServiceNonRecu;
                return ListView(padding: const EdgeInsets.all(12), children: [Container(key: const Key('service-absent'), child: CarteRefus(r))]);
              }
              return ValueListenableBuilder<Map<String, DepotServiceLu>>(
                valueListenable: ext.depotsService,
                builder: (c, depots, _) => _Vue(moteur: moteur, ext: ext, recu: recu, depots: depots, maintenant: _now),
              );
            },
          );
        },
      ),
    );
  }
}

class _Vue extends StatelessWidget {
  const _Vue({required this.moteur, required this.ext, required this.recu, required this.depots, required this.maintenant});
  final MoteurMobile moteur;
  final ExtensionsService ext;
  final VueServiceRecue recu;
  final Map<String, DepotServiceLu> depots;
  final DateTime Function() maintenant;

  @override
  Widget build(BuildContext context) {
    final vue = recu.vue;
    final ancien = maintenant().difference(vue.genereLe) > mobServiceAncienneApres;
    // Les commandes d'exécution : le droit d'écrire l'écran ET le geste réservé, relus à chaque affichage ; sinon ABSENTES (jamais grisées).
    final peutExecuter = moteur.droits.peutEditer(mobEcranMonService) && moteur.droits.peutGeste(gesteExecuterServiceMobile);
    return Column(children: [
      Container(
        key: const Key('service-fraicheur'),
        width: double.infinity,
        padding: const EdgeInsets.all(8),
        color: ancien ? Theme.of(context).colorScheme.errorContainer : Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Text('${vue.service} — ${mobPhraseFraicheurService(vue.genereLe, maintenant())}', style: Theme.of(context).textTheme.bodySmall),
      ),
      Expanded(
        child: LayoutBuilder(builder: (context, c) {
          // Tablette : une, deux ou trois colonnes selon la largeur.
          final colonnes = c.maxWidth >= 1000 ? 3 : (c.maxWidth >= 640 ? 2 : 1);
          final largeur = (c.maxWidth - 24 - (colonnes - 1) * 12) / colonnes;
          if (vue.patients.isEmpty) {
            return ListView(padding: const EdgeInsets.all(12), children: [
              Text('Aucun patient hospitalisé dans ce service à cette date.', key: const Key('service-vide'), style: Theme.of(context).textTheme.bodyLarge),
            ]);
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: Wrap(spacing: 12, runSpacing: 12, children: [
              for (final p in vue.patients)
                SizedBox(
                    width: largeur,
                    child: _Patient(key: Key('service-patient-${p.admission}'), p: p, ext: ext, depots: depots, peutExecuter: peutExecuter, perimeeHeures: vue.perimeeHeures, maintenant: maintenant)),
            ]),
          );
        }),
      ),
    ]);
  }
}

class _Patient extends StatelessWidget {
  const _Patient({super.key, required this.p, required this.ext, required this.depots, required this.peutExecuter, required this.perimeeHeures, required this.maintenant});
  final MobPatientService p;
  final ExtensionsService ext;
  final Map<String, DepotServiceLu> depots;
  final bool peutExecuter;
  final int perimeeHeures;
  final DateTime Function() maintenant;

  Future<void> _deposer(BuildContext context, {required String genre, required String cible, required String libelle, required String titre}) async {
    final reponse = await showDialog<({bool ok, String observation})>(
        context: context, builder: (c) => _Confirmation(titre: titre, resume: '$libelle — ${p.nom} (${p.lit})', avecObservation: genre == mobGenreServiceAdministrer));
    final ok = reponse?.ok;
    final texte = reponse?.observation ?? '';
    if (ok != true || !context.mounted) return;
    try {
      await ext.deposerService(genre: genre, cible: cible, libelle: libelle, patientCode: p.code, observation: texte);
    } on RefusMobile catch (r) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(key: const Key('service-refus'), content: Text('${r.code} : ${r.motif} À faire : ${r.geste}'), duration: const Duration(seconds: 8)));
      }
    }
  }

  Widget _depot(BuildContext context, String cible) {
    final d = depots[cible];
    if (d == null) return const SizedBox.shrink();
    final couleur = switch (d.etat) {
      EtatDepotService.refuse => ThemeSigh.danger,
      EtatDepotService.applique => Colors.green.shade700,
      _ => null,
    };
    return Padding(
        padding: const EdgeInsets.only(top: 2, bottom: 4),
        child: Text(d.texte, key: Key('service-depot-$cible'), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: couleur)));
  }

  Widget _bouton(Key key, String libelle, IconData icone, VoidCallback onPressed) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: cibleTactile, minWidth: cibleTactile),
      child: OutlinedButton.icon(
          key: key,
          style: OutlinedButton.styleFrom(minimumSize: const Size(cibleTactile, cibleTactile), tapTargetSize: MaterialTapTargetSize.padded),
          onPressed: onPressed,
          icon: Icon(icone, size: 18),
          label: Text(libelle)));

  Widget _titre(BuildContext context, String t, int n) =>
      Padding(padding: const EdgeInsets.only(top: 10, bottom: 2), child: Text(n > 0 ? '$t ($n)' : t, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)));

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final alertes = mobAlertesAffichees(p, maintenant: maintenant(), perimeeHeures: perimeeHeures);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${p.lit} — ${p.nom}', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          Text('${p.code} · chambre ${p.chambre}', style: t.bodySmall),
          _titre(context, 'Dernières constantes', 0),
          if (p.constante == null)
            const Text('Aucune constante enregistrée.')
          else
            Text('${p.constante!.resume} — relevées le ${p.constante!.le.replaceFirst('T', ' à ').substring(0, p.constante!.le.length < 16 ? p.constante!.le.length : 16)}', key: Key('service-constante-${p.admission}')),
          if (alertes.isNotEmpty) ...[
            _titre(context, 'Alertes', alertes.length),
            for (final a in alertes)
              Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.warning_amber_rounded, size: 18),
                    const SizedBox(width: 6),
                    Expanded(child: Text('${a.code} : ${a.motif}', key: Key('service-alerte-${p.admission}-${a.code}'), style: t.bodyMedium)),
                  ])),
          ],
          _titre(context, 'Soins planifiés', p.soins.length),
          if (p.soins.isEmpty) const Text('Aucun.'),
          for (final s in p.soins) Text('${s.date} ${s.heure} — ${s.acte}'),
          _titre(context, 'Ordres médicaux à exécuter', p.ordres.length),
          if (p.ordres.isEmpty) const Text('Aucun.'),
          for (final o in p.ordres) ...[
            Row(children: [
              Expanded(child: Text('${o.urgent ? 'URGENT · ' : ''}${o.libelle}')),
              if (peutExecuter)
                _bouton(Key('service-fait-${o.id}'), 'Fait', Icons.check, () => _deposer(context, genre: mobGenreServiceFait, cible: o.id, libelle: o.libelle, titre: 'Soin fait ?')),
            ]),
            _depot(context, o.id),
          ],
          _titre(context, 'Traitements à administrer', p.traitements.length),
          if (p.traitements.isEmpty) const Text('Aucun.'),
          for (final MobTraitementService d in p.traitements) ...[
            Row(children: [
              Expanded(child: Text('${d.libelle} — passage ${d.rang} sur ${d.total}${d.bloque ? ' · BLOQUÉ : prescription non réglée' : ''}')),
              if (peutExecuter)
                _bouton(Key('service-administrer-${d.cle}'), 'Administrer', Icons.medication_outlined,
                    () => _deposer(context, genre: mobGenreServiceAdministrer, cible: mobCibleAdministration(d.prescription, d.ligne), libelle: d.libelle, titre: 'Administrer ?')),
            ]),
            _depot(context, mobCibleAdministration(d.prescription, d.ligne)),
          ],
        ]),
      ),
    );
  }
}

/// Le libellé de l'onglet.
const String libelleOngletMonService = mobLibelleMonService;

/// La confirmation d'un geste : le résumé, l'avertissement (rien n'est enregistré avant l'acquittement de la mère), l'observation facultative d'une administration. Le champ appartient à l'état du dialogue
/// (libéré avec lui, après sa fermeture).
class _Confirmation extends StatefulWidget {
  const _Confirmation({required this.titre, required this.resume, required this.avecObservation});
  final String titre, resume;
  final bool avecObservation;

  @override
  State<_Confirmation> createState() => _ConfirmationState();
}

class _ConfirmationState extends State<_Confirmation> {
  final _observation = TextEditingController();

  @override
  void dispose() {
    _observation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.titre),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.resume),
          const SizedBox(height: 8),
          const Text('Le geste est signé de votre nom et transmis à la mère, qui l’applique : rien n’est enregistré avant son acquittement.', style: TextStyle(fontSize: 12)),
          if (widget.avecObservation) TextField(key: const Key('service-observation'), controller: _observation, decoration: const InputDecoration(labelText: 'Observation (facultatif)')),
        ]),
        actions: [
          TextButton(style: TextButton.styleFrom(minimumSize: const Size(cibleTactile, cibleTactile)), onPressed: () => Navigator.of(context).pop((ok: false, observation: '')), child: const Text('Annuler')),
          FilledButton(
              key: const Key('service-confirmer'),
              style: FilledButton.styleFrom(minimumSize: const Size(cibleTactile, cibleTactile)),
              onPressed: () => Navigator.of(context).pop((ok: true, observation: _observation.text)),
              child: const Text('Confirmer')),
        ],
      );
}
