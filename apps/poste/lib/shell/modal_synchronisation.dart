import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/jetons_shell.dart';
import '../kit/badge.dart';
import '../kit/bouton.dart';
import '../kit/carte.dart';
import '../kit/modale.dart';
import '../kit/ton.dart';
import '../modules/mere/mrb_commun.dart' show mrbDateHeure;
import '../sync/etat_sync.dart';
import '../sync/liaison_sync.dart';

TonSigh tonVoyant(VoyantSync v) => switch (v) {
      VoyantSync.aJour => TonSigh.succes,
      VoyantSync.envoi => TonSigh.info,
      VoyantSync.echec => TonSigh.danger,
      VoyantSync.retard => TonSigh.attention,
      VoyantSync.horsLigne => TonSigh.attention,
      VoyantSync.autonome => TonSigh.navy,
      VoyantSync.premierEchange => TonSigh.neutre,
    };

IconData iconeVoyant(VoyantSync v) => switch (v) {
      VoyantSync.aJour => LucideIcons.refreshCwOff,
      VoyantSync.envoi => LucideIcons.refreshCw,
      VoyantSync.echec => LucideIcons.triangleAlert,
      VoyantSync.retard => LucideIcons.clock,
      VoyantSync.horsLigne => LucideIcons.wifiOff,
      VoyantSync.autonome => LucideIcons.refreshCwOff,
      VoyantSync.premierEchange => LucideIcons.hourglass,
    };

/// LA FENÊTRE « SYNCHRONISATION » de la barre supérieure (Direction, 24/11/2026) : l'état global (À jour, Envoi en cours, Échec, Hors ligne), la dernière synchronisation réussie datée, ce qui attend d'être envoyé,
/// les échecs récents nommés en français courant, et les gestes.
///
/// Elle AFFICHE ce que la liaison dit ; elle ne décide de rien. Les boutons d'action (« Envoyer », « Recevoir », « Envoi sur tous les postes fileuls ») sont ABSENTS sans le geste réservé de synchronisation ;
/// « Envoi sur tous les postes fileuls » n'existe que sur la mère. Un clic ne bloque jamais l'écran : le geste part, la fenêtre dit « en cours », puis le résultat ou le refus nommé.
Future<void> ouvrirModaleSynchronisation(
  BuildContext context, {
  required LiaisonSynchro liaison,
  required bool peutDeclencher,
  VoidCallback? ouvrirDetails,
  DateTime Function()? maintenant,
}) =>
    afficherModale<void>(context,
        titre: 'Synchronisation',
        sousTitre: 'Où en est l’échange de ce poste, et ce qu’on peut lancer à la main.',
        corps: CorpsSynchronisation(
            liaison: liaison,
            peutDeclencher: peutDeclencher,
            maintenant: maintenant,
            ouvrirDetails: ouvrirDetails == null
                ? null
                : () {
                    Navigator.of(context, rootNavigator: true).pop();
                    ouvrirDetails();
                  }),
        pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);

class CorpsSynchronisation extends StatefulWidget {
  const CorpsSynchronisation({super.key, required this.liaison, required this.peutDeclencher, this.ouvrirDetails, this.maintenant});
  final LiaisonSynchro liaison;
  final bool peutDeclencher;
  final VoidCallback? ouvrirDetails;
  final DateTime Function()? maintenant;

  @override
  State<CorpsSynchronisation> createState() => _EtatCorps();
}

class _EtatCorps extends State<CorpsSynchronisation> {
  /// Le geste en cours (`actualiser`, `envoyer`, `recevoir`, `fileuls`) ; `null` : aucun. Pendant ce temps l'écran reste utilisable.
  String? _action;
  RefusSync? _refus;
  String? _reussi;
  List<ResultatPosteSync>? _fileuls;

  Future<void> _lancer(String nom, Future<void> Function() geste, {String? succes}) async {
    if (_action != null) return;
    setState(() {
      _action = nom;
      _refus = null;
      _reussi = null;
      if (nom != 'fileuls') _fileuls = null;
    });
    RefusSync? refus;
    try {
      await geste();
    } on RefusSync catch (e) {
      refus = e;
    } catch (_) {
      refus = const RefusSync(code: 'erreur_inattendue', motif: 'Le geste n’a pas pu aboutir.', geste: 'Actualiser puis réessayer ; si cela continue, prévenir l’administrateur');
    }
    if (!mounted) return;
    setState(() {
      _action = null;
      _refus = refus;
      _reussi = refus == null ? succes : null;
    });
  }

  String _depuis(Duration d) {
    if (d.inMinutes >= 60 * 24) return '${d.inDays} j';
    if (d.inMinutes >= 60) return '${d.inHours} h ${d.inMinutes % 60} min';
    if (d.inMinutes >= 1) return '${d.inMinutes} min';
    return '${d.inSeconds < 0 ? 0 : d.inSeconds} s';
  }

  @override
  Widget build(BuildContext context) {
    final actions = widget.liaison.actions;
    return ValueListenableBuilder<EtatSync>(
      valueListenable: widget.liaison.etat,
      builder: (context, e, _) {
        final now = (widget.maintenant ?? DateTime.now)();
        final v = voyantDe(e, enAction: _action == 'envoyer' || _action == 'recevoir' || _action == 'fileuls');
        final ton = tonVoyant(v);
        final autonome = v == VoyantSync.autonome;
        final lien = switch (e.liaison) {
          LiaisonPoste.mere => 'Mère vers relais',
          LiaisonPoste.fileul => 'Ce poste vers la mère',
          _ => null,
        };
        final succes = e.dernierSucces == null
            ? (autonome
                ? 'Sans objet : ce poste travaille seul.'
                : e.liaison == LiaisonPoste.fileul
                    ? 'Aucun échange réussi depuis l’appairage.'
                    : 'Aucune depuis le démarrage de ce poste.')
            : '${mrbDateHeure(e.dernierSucces!)} (il y a ${_depuis(now.difference(e.dernierSucces!))})';
        final attente = autonome
            ? 'Sans objet'
            : e.enAttente == 0
                ? 'Rien n’attend'
                : '${e.enAttente} élément${e.enAttente > 1 ? 's' : ''}';
        final enAction = _action != null;
        return SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Semantics(
              liveRegion: true,
              label: 'État de la synchronisation : ${libelleVoyant(v)}',
              child: Row(children: [
                Icon(iconeVoyant(v), size: 22, color: ton.icone600),
                const SizedBox(width: 10),
                BadgeSigh(libelleVoyant(v), ton: ton),
                if (enAction) ...[
                  const SizedBox(width: 10),
                  const SizedBox(key: Key('synchro-en-cours'), width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                ],
              ]),
            ),
            const SizedBox(height: 8),
            Text(_phrase(e, v), key: const Key('synchro-phrase'), style: const TextStyle(fontSize: 14, color: JetonsShell.slate700, height: 1.35)),
            const SizedBox(height: 12),
            if (lien != null) _ligne('Liaison', lien),
            // Décision du 24/11/2026 : le chemin du dernier échange (réseau local d'abord, relais en secours).
            if (libelleCheminSync(e) != null) _ligne('Chemin utilisé', libelleCheminSync(e)!, cle: 'synchro-chemin'),
            _ligne('Dernière synchronisation réussie', succes, cle: 'synchro-dernier-succes'),
            // Essai piloté du 25/11/2026 : la durée de la situation n'allonge plus la pastille de la barre ; elle se lit ici (et dans l'infobulle de la pastille).
            if (e.depuis != null && e.niveau != NiveauSync.synchronise)
              _ligne('Dans cet état depuis', '${mrbDateHeure(e.depuis!)} (${_depuis(now.difference(e.depuis!))})', cle: 'synchro-depuis'),
            _ligne('En attente d’envoi', attente, cle: 'synchro-en-attente'),
            if (e.aTraiter > 0) _ligne('Refusés à traiter', '${e.aTraiter}'),
            const SizedBox(height: 12),
            if (_refus != null) ...[
              NoteSigh(_texteRefus(_refus!), ton: TonSigh.danger, icone: LucideIcons.triangleAlert),
              const SizedBox(height: 8),
            ],
            if (_reussi != null) ...[
              NoteSigh(_reussi!, ton: TonSigh.succes, icone: LucideIcons.circleCheck),
              const SizedBox(height: 8),
            ],
            const Text('Échecs récents', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: JetonsShell.slate900)),
            const SizedBox(height: 6),
            if (e.echecs.isEmpty)
              const Text('Aucun échec récent.', key: Key('synchro-aucun-echec'), style: TextStyle(fontSize: 13, color: JetonsShell.slate600))
            else
              for (final x in e.echecs)
                Padding(
                  key: Key('synchro-echec-${x.code}'),
                  padding: const EdgeInsets.only(bottom: 6),
                  child: NoteSigh('${x.motif}${x.geste.isEmpty ? '' : ' À faire : ${x.geste}.'} (code : ${x.code})', ton: TonSigh.danger, icone: LucideIcons.circleAlert),
                ),
            if (_fileuls != null) ...[
              const SizedBox(height: 10),
              const Text('Envoi sur les postes fileuls', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: JetonsShell.slate900)),
              const SizedBox(height: 6),
              if (_fileuls!.isEmpty)
                const Text('Aucun poste fileul n’est appairé à cette mère.', style: TextStyle(fontSize: 13, color: JetonsShell.slate600))
              else
                for (final p in _fileuls!)
                  Padding(
                    key: Key('synchro-fileul-${p.poste}'),
                    padding: const EdgeInsets.only(bottom: 4),
                    child: p.repondu
                        ? NoteSigh('${p.poste} : a répondu${p.dernierContact == null ? '' : ' à ${mrbDateHeure(p.dernierContact!)}'}.', ton: TonSigh.succes, icone: LucideIcons.circleCheck)
                        : NoteSigh('${p.poste} : ${p.motif}${p.geste.isEmpty ? '' : ' À faire : ${p.geste}.'} (code : ${p.code})', ton: TonSigh.danger, icone: LucideIcons.circleAlert),
                  ),
            ],
            const SizedBox(height: 14),
            FocusTraversalGroup(
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                if (actions != null)
                  BoutonSigh(
                      key: const Key('synchro-actualiser'),
                      libelle: 'Actualiser',
                      icone: LucideIcons.refreshCw,
                      variante: VarianteBouton.secondaire,
                      onPressed: enAction ? null : () => _lancer('actualiser', actions.actualiser)),
                // Sans le geste réservé, les boutons d'action sont ABSENTS (pas grisés) ; l'état reste lisible.
                if (actions != null && widget.peutDeclencher && !autonome) ...[
                  BoutonSigh(
                      key: const Key('synchro-envoyer'),
                      libelle: 'Envoyer',
                      icone: LucideIcons.upload,
                      onPressed: enAction ? null : () => _lancer('envoyer', actions.envoyer, succes: 'Envoi terminé : la liaison a répondu.')),
                  BoutonSigh(
                      key: const Key('synchro-recevoir'),
                      libelle: 'Recevoir',
                      icone: LucideIcons.download,
                      onPressed: enAction ? null : () => _lancer('recevoir', actions.recevoir, succes: 'Réception terminée : la liaison a répondu.')),
                  if (actions.peutDemanderAuxFileuls)
                    BoutonSigh(
                        key: const Key('synchro-fileuls'),
                        libelle: 'Envoi sur tous les postes fileuls',
                        icone: LucideIcons.send,
                        variante: VarianteBouton.secondaire,
                        onPressed: enAction
                            ? null
                            : () => _lancer('fileuls', () async {
                                  final r = await actions.demanderAuxFileuls();
                                  if (mounted) setState(() => _fileuls = r);
                                })),
                ],
                if (widget.ouvrirDetails != null)
                  BoutonSigh(key: const Key('synchro-details'), libelle: 'Détails', icone: LucideIcons.panelRight, variante: VarianteBouton.fantome, onPressed: widget.ouvrirDetails),
              ]),
            ),
          ]),
        );
      },
    );
  }

  /// Une phrase de français courant : jamais de jargon (ni « curseur », ni « époque », ni « enveloppe »).
  String _phrase(EtatSync e, VoyantSync v) => switch (v) {
        VoyantSync.aJour => e.detail.isEmpty ? 'Tout ce qui devait partir est parti : ce poste est à jour.' : e.detail,
        VoyantSync.envoi => 'Un échange est en cours. Cette fenêtre reste utilisable.',
        VoyantSync.echec => e.detail.isEmpty ? 'Un échange a échoué ; les saisies restent sur ce poste et ne sont pas perdues.' : e.detail,
        VoyantSync.retard => e.detail.isEmpty ? 'La liaison répond, mais plus lentement que d’habitude.' : e.detail,
        VoyantSync.horsLigne => e.detail.isEmpty ? 'La liaison est coupée ; les saisies restent sur ce poste et partiront au retour.' : e.detail,
        VoyantSync.autonome => e.detail.isEmpty ? 'Ce poste travaille seul : il n’a rien à synchroniser. Ce n’est pas une panne.' : e.detail,
        VoyantSync.premierEchange => e.detail.isEmpty ? 'Aucun échange réussi avec la mère depuis l’appairage : ce poste attend son premier échange.' : e.detail,
      };

  String _texteRefus(RefusSync r) => '${r.motif}${r.geste.isEmpty ? '' : ' À faire : ${r.geste}.'} (code : ${r.code})';

  Widget _ligne(String libelle, String valeur, {String? cle}) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 230, child: Text(libelle, style: const TextStyle(fontSize: 13, color: JetonsShell.slate600))),
          Expanded(child: Text(valeur, key: cle == null ? null : Key(cle), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: JetonsShell.slate900))),
        ]),
      );
}
