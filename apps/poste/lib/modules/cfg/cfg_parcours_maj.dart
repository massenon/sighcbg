import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/maj_parcours_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../mere/mrc_commun.dart' show Mrc;
import '../mere/mrd_cle_restauration.dart' show EcranCleRestauration;

String _dateHeure(DateTime d) {
  final l = d.toLocal();
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(l.day)}/${p(l.month)}/${l.year} ${p(l.hour)}:${p(l.minute)}';
}

IconData _iconeStatut(StatutEtapeMaj s) => switch (s) {
      StatutEtapeMaj.fait => LucideIcons.circleCheck,
      StatutEtapeMaj.refuse => LucideIcons.circleX,
      StatutEtapeMaj.sansObjet => LucideIcons.minus,
      StatutEtapeMaj.aFaire => LucideIcons.circle,
    };

String _texteStatut(StatutEtapeMaj s) => switch (s) {
      StatutEtapeMaj.fait => 'fait',
      StatutEtapeMaj.refuse => 'à refaire',
      StatutEtapeMaj.sansObjet => 'sans objet',
      StatutEtapeMaj.aFaire => 'à faire',
    };

/// LA CARTE « MISE À JOUR DU LOGICIEL » (Système ; Direction de Baguidi, 23/11/2026, BG 1 à BG 16) : l'état du parcours, ses étapes, le journal, et les boutons. UN SEUL droit
/// (`lancer_mise_a_jour`) : sans lui, les boutons sont ABSENTS. Posée sur `cfg-base-portable` et sur l'écran de la mère « Mises à jour et compatibilité ».
///
/// La migration de format ne se lance PAS d'ici : le démarrage refuse un magasin d'un format plus ancien (`MIGRATION_A_LANCER`) et l'écran de démarrage ([EcranMigrationDemarrage]) la lance, avec
/// la copie vérifiée récente exigée.
class CarteParcoursMaj extends StatefulWidget {
  const CarteParcoursMaj({super.key});
  @override
  State<CarteParcoursMaj> createState() => _EtatCarteParcours();
}

class _EtatCarteParcours extends State<CarteParcoursMaj> {
  final _motif = TextEditingController();
  bool _occupe = false, _cleOuverte = false;
  ErreurExport? _erreur;
  String? _info;
  RapportRetourArriere? _retour;
  Map<String, Object?>? _mere;

  @override
  void initState() {
    super.initState();
    _lireMere();
  }

  @override
  void dispose() {
    _motif.dispose();
    super.dispose();
  }

  Future<void> _lireMere() async {
    final cl = Mrc.client;
    if (cl == null) return;
    try {
      final e = await cl.brut('GET', '/admin/maj/etat');
      if (mounted) setState(() => _mere = e);
    } catch (_) {
      // La mère ne répond pas ou ce poste n'est pas une mère : la carte n'affiche pas l'état de déploiement.
    }
  }

  Future<void> _faire(Future<void> Function() f, {String? ok}) async {
    setState(() {
      _occupe = true;
      _erreur = null;
      _info = null;
    });
    try {
      await f();
      _info = ok;
    } on ErreurExport catch (e) {
      _erreur = e;
    } finally {
      if (mounted) setState(() => _occupe = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final parcours = ParcoursMiseAJour.de(c.magasin);
    if (parcours == null) return const SizedBox.shrink();
    final e = parcours.etat();
    final peut = gestePeutEcran(c, gesteLancerMiseAJour);
    final deploiement = _mere?['deploiement'] == true;
    return CarteSigh(
      titre: 'Mise à jour du logiciel',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text(
            'Parcours guidé : une copie vérifiée récente, l’export portable chiffré, la migration de format (lancée explicitement, jamais au démarrage), le contrôle, puis le retour arrière si besoin. La mère se met à jour d’abord.',
            style: TextStyle(fontSize: 13, color: JetonsShell.slate600)),
        const SizedBox(height: 8),
        const NoteSigh(majIndicationFenetre, key: Key('maj2:fenetre'), ton: TonSigh.info, icone: LucideIcons.moon),
        const SizedBox(height: 8),
        NoteSigh(majTexteArretPrevu(e.arretMaxMinutes), key: const Key('maj2:arret'), ton: TonSigh.attention, icone: LucideIcons.timer),
        const SizedBox(height: 8),
        Text('Format des données de ce poste : ${e.schemaMagasin} (le logiciel écrit le format ${e.schemaCible}). Copie et export de moins de ${e.ageMaxHeures} heure(s) exigés (réglage « Ancienneté maximale de la copie vérifiée »).',
            key: const Key('maj2:formats'), style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 8),
        for (final et in e.etapes)
          Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(_iconeStatut(et.statut), size: 16, color: et.statut == StatutEtapeMaj.refuse ? JetonsShell.danger500 : JetonsShell.slate600),
                const SizedBox(width: 8),
                Expanded(
                    child: Text('${et.libelle} : ${_texteStatut(et.statut)}${et.refus == null ? '' : ' — ${et.refus!.code} (${et.refus!.motif})'}',
                        key: Key('maj2:etape:${et.id}'), style: TextStyle(fontSize: 13, color: et.statut == StatutEtapeMaj.refuse ? JetonsShell.danger500 : JetonsShell.slate700))),
              ])),
        if (e.copie != null) Text('Dernière copie : ${_dateHeure(e.copie!.date)}, ${e.copie!.verifiee ? 'vérifiée' : 'NON vérifiée'}', style: const TextStyle(fontSize: 12, color: JetonsShell.slate600)),
        if (e.export != null) Text('Dernier export : ${_dateHeure(e.export!.date)}, ${e.export!.verifiee ? 'vérifié' : 'NON vérifié'}', style: const TextStyle(fontSize: 12, color: JetonsShell.slate600)),
        if (_mere != null) ...[
          const SizedBox(height: 8),
          NoteSigh('${_mere!['texte']}', key: const Key('maj2:deploiement'), ton: deploiement ? TonSigh.attention : TonSigh.neutre, icone: LucideIcons.rocket),
          for (final f in ((_mere!['fileuls'] ?? const []) as List).cast<Map>())
            Text('${f['etiquette']} : format ${f['schema'] ?? 'inconnu'}${f['code'] == null ? '' : ' — ${f['code']} (erreur 426, la file est gardée)'}', style: const TextStyle(fontSize: 12, color: JetonsShell.slate600)),
        ],
        if (peut) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            BoutonSigh(
                key: const Key('maj2:copie'),
                libelle: majBoutonFaireCopie,
                icone: LucideIcons.copy,
                onPressed: _occupe ? null : () => _faire(parcours.faireCopie, ok: 'Copie faite et relue.')),
            BoutonSigh(
                key: const Key('maj2:export'),
                libelle: 'Exporter la base (chiffré)',
                icone: LucideIcons.archive,
                variante: VarianteBouton.secondaire,
                onPressed: _occupe ? null : () => _faire(() async => await parcours.exporter(), ok: 'Export fait, chiffré par la clé de la clinique, relu.')),
            BoutonSigh(
                key: const Key('maj2:retour'),
                libelle: 'Restaurer la copie vérifiée (retour arrière)',
                icone: LucideIcons.rotateCcw,
                variante: VarianteBouton.secondaire,
                onPressed: _occupe
                    ? null
                    : () => _faire(() async {
                          _retour = await parcours.preparerRetourArriere();
                        })),
            if (Mrc.client != null)
              BoutonSigh(
                  key: const Key('maj2:basculer-deploiement'),
                  libelle: deploiement ? 'Déclarer le déploiement terminé' : 'Déclarer un déploiement en cours',
                  icone: LucideIcons.rocket,
                  variante: VarianteBouton.fantome,
                  onPressed: _occupe
                      ? null
                      : () => _faire(() async {
                            final r = await Mrc.client!.brut('POST', '/admin/maj/deploiement', {'actif': !deploiement});
                            _mere = r;
                          })),
            BoutonSigh(
                key: const Key('maj2:cle'),
                libelle: _cleOuverte ? 'Fermer la restauration de la clé' : 'Restaurer la clé de la clinique',
                icone: LucideIcons.keyRound,
                variante: VarianteBouton.fantome,
                onPressed: () => setState(() => _cleOuverte = !_cleOuverte)),
          ]),
        ] else
          const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Les commandes du parcours sont réservées au droit « Lancer la mise à jour du logiciel » (administrateur et Directrice Administrative d’origine).',
                  key: Key('maj2:sans-droit'), style: TextStyle(fontSize: 12, color: JetonsShell.slate600))),
        if (_info != null) Padding(padding: const EdgeInsets.only(top: 8), child: NoteSigh(_info!, key: const Key('maj2:ok'), ton: TonSigh.succes, icone: LucideIcons.circleCheck)),
        if (_retour != null || e.retourEnAttente != null) ...[
          const SizedBox(height: 8),
          NoteSigh(
              _retour == null
                  ? 'Une restauration attend la bascule (dossier neuf : ${e.retourEnAttente}).'
                  : 'Copie restaurée dans un dossier neuf en ${_retour!.verdict.minutes} minute(s) (visé : moins de ${_retour!.verdict.minutesVisees}). ${_retour!.verdict.alerte?.motif ?? ''} ${_retour!.alerteArret == null ? '' : '${_retour!.alerteArret!.code} : ${_retour!.alerteArret!.motif}.'}',
              key: const Key('maj2:retour-fait'),
              ton: _retour?.verdict.dansLeDelai == false ? TonSigh.attention : TonSigh.info,
              icone: LucideIcons.rotateCcw),
          if (peut) ...[
            const SizedBox(height: 8),
            TextField(key: const Key('maj2:motif'), controller: _motif, decoration: decorationChamp(indicatif: 'Motif de la bascule (au journal d’audit)')),
            const SizedBox(height: 8),
            BoutonSigh(
                key: const Key('maj2:basculer'),
                libelle: 'Basculer sur la copie restaurée (au prochain démarrage)',
                icone: LucideIcons.arrowRightLeft,
                variante: VarianteBouton.danger,
                onPressed: _occupe
                    ? null
                    : () => _faire(() async {
                          await parcours.basculerRetourArriere(motif: _motif.text);
                          _retour = null;
                        }, ok: 'Bascule programmée : l’ancien magasin sera renommé (jamais supprimé) au prochain démarrage. Réinstaller ensuite la version d’avant du logiciel.')),
          ],
        ],
        if (_erreur != null)
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: NoteSigh('${_erreur!.refus.code} : ${_erreur!.refus.motif}. ${_erreur!.refus.geste}', key: const Key('maj2:erreur'), ton: TonSigh.danger, icone: LucideIcons.ban)),
        if (_cleOuverte && peut) const Padding(padding: EdgeInsets.only(top: 12), child: EcranCleRestauration()),
        const SizedBox(height: 12),
        const Text('Journal de la mise à jour (aucune donnée de santé : dates, noms de copie, comptes)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: JetonsShell.slate600)),
        const SizedBox(height: 4),
        if (e.journal.isEmpty)
          const Text('Aucun événement.', key: Key('maj2:journal-vide'), style: TextStyle(fontSize: 12, color: JetonsShell.slate600))
        else
          for (final l in e.journal.reversed.take(12))
            Text('${l['le']} · ${l['etape']} · ${l['evenement']}${l['copie'] == null ? '' : ' · ${l['copie']}'}${l['code'] == null ? '' : ' · ${l['code']}'}',
                style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: JetonsShell.slate600)),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// L'écran de démarrage de la migration explicite
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// L'ÉCRAN QUE LE DÉMARRAGE AFFICHE quand le magasin est d'un format plus ancien que le logiciel (`MIGRATION_A_LANCER`) : le démarrage ne migre jamais seul. Il montre l'état de la copie et de
/// l'export, offre « Faire une copie maintenant », et lance la migration (pas à pas, journalisée) sur confirmation du secret d'administration du poste (aucune session n'est ouverte à ce stade : le
/// droit de la fiche de rôle ne peut pas être lu avant l'ouverture du magasin). Le résultat dit s'il faut redémarrer.
class EcranMigrationDemarrage extends StatefulWidget {
  const EcranMigrationDemarrage({super.key, required this.migration, required this.refus, required this.secretAttendu, required this.dossierMagasin, this.cleStockage, this.surMere});

  final MigrationExplicite migration;
  final RefusSauvegarde refus;
  final String secretAttendu;
  final String dossierMagasin;
  final List<int>? cleStockage;

  /// Non nul sur une mère : pose le format de sa base (route `/admin/maj/schema`).
  final Future<void> Function(int schema)? surMere;

  @override
  State<EcranMigrationDemarrage> createState() => _EtatMigrationDemarrage();
}

class _EtatMigrationDemarrage extends State<EcranMigrationDemarrage> {
  final _secret = TextEditingController();
  bool _occupe = false;
  String? _message;
  bool _fini = false;

  @override
  void dispose() {
    _secret.dispose();
    super.dispose();
  }

  bool get _autorise => _secret.text.trim() == widget.secretAttendu.trim();

  Future<void> _faire(Future<void> Function() f) async {
    setState(() {
      _occupe = true;
      _message = null;
    });
    try {
      await f();
    } on ErreurExport catch (e) {
      _message = '${e.refus.code} : ${e.refus.motif}. ${e.refus.geste}';
    } on ErreurSchemaDonnees catch (e) {
      _message = '${e.code} : ${e.refus.motif}. ${e.refus.geste}';
    } catch (e) {
      _message = 'ECHEC_MIGRATION : $e. La migration est reprenable : relancer ; rien n’est perdu (la forme d’origine est rangée).';
    } finally {
      if (mounted) setState(() => _occupe = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final refus = widget.migration.refusAvant();
    return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
            body: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('Mise à jour du format des données', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 12),
                          SelectableText('${widget.refus.code} : ${widget.refus.motif}\n\n${widget.refus.geste}', key: const Key('migration:refus')),
                          const SizedBox(height: 8),
                          const Text(majIndicationFenetre, style: TextStyle(fontSize: 13)),
                          Text(majTexteArretPrevu(widget.migration.arretMaxMinutes?.call() ?? majArretMaxDefaut), key: const Key('migration:arret'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 12),
                          if (widget.migration.interrompue)
                            const Text('Une migration a été interrompue : elle reprend au dernier pas terminé, sans rejouer les pas faits.', key: Key('migration:reprise')),
                          for (final r in refus) Text('${r.code} : ${r.motif}. ${r.geste}', key: Key('migration:avant:${r.code}'), style: const TextStyle(color: Colors.red)),
                          if (refus.isEmpty) const Text('Copie vérifiée et export récents : la migration peut être lancée.', key: Key('migration:pret')),
                          const SizedBox(height: 12),
                          TextField(key: const Key('migration:secret'), controller: _secret, obscureText: true, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Secret d’administration du poste')),
                          const SizedBox(height: 12),
                          Wrap(spacing: 8, children: [
                            if (refus.any((r) => r.code.startsWith('COPIE_')))
                              ElevatedButton(
                                  key: const Key('migration:copie'),
                                  onPressed: _occupe || !_autorise
                                      ? null
                                      : () => _faire(() async {
                                            await widget.migration.copierMagasin(aLeDroit: _autorise, dossierMagasin: widget.dossierMagasin, cleStockage: widget.cleStockage);
                                            _message = 'Copie faite et relue.';
                                          }),
                                  child: const Text(majBoutonFaireCopie)),
                            ElevatedButton(
                                key: const Key('migration:lancer'),
                                onPressed: _occupe || !_autorise || refus.isNotEmpty
                                    ? null
                                    : () => _faire(() async {
                                          final r = await widget.migration.migrer(aLeDroit: _autorise);
                                          await widget.surMere?.call(r.schemaApres);
                                          _fini = r.controleOk;
                                          final alerte = r.alerteArret == null ? '' : ' ${r.alerteArret!.code} : ${r.alerteArret!.motif}.';
                                          final aAffecter = r.agentsAAffecter.isEmpty
                                              ? ''
                                              : ' ${r.agentsAAffecter.length} agent(s) à affecter à la main (poste du dossier non reconnu à l’organigramme, aucune affectation créée) : ${r.agentsAAffecter.join(', ')}. Écran « Affectation de poste », une fois le logiciel relancé.';
                                          _message = r.controleOk
                                              ? 'Migration terminée en ${r.duree.inSeconds} s : format ${r.schemaApres}, contrôle conforme (aucune fiche perdue).$alerte$aAffecter Fermer puis relancer le logiciel.'
                                              : 'Contrôle EN ÉCART : ${r.ecarts}. Ne pas continuer : utiliser le retour arrière (restaurer la copie vérifiée).$alerte';
                                        }),
                                child: const Text('Lancer la migration')),
                          ]),
                          if (_message != null) Padding(padding: const EdgeInsets.only(top: 12), child: SelectableText(_message!, key: Key(_fini ? 'migration:fini' : 'migration:message'))),
                          const SizedBox(height: 16),
                          const Text('Restauration de la clé de la clinique : Paramètres système › Export, import et mise à jour, une fois le logiciel relancé. Sans la clé, ni la copie ni l’export ne se rouvrent.',
                              style: TextStyle(fontSize: 12)),
                        ]))))));
  }
}
