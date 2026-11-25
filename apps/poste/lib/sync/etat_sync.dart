import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/jetons_shell.dart';
import '../core/theme.dart';

/// Ce que l'agent doit pouvoir lire à tout instant (spec §5.8, EF-SYNC-14) : jamais un voyant muet.
/// [premierEchange] (décision de la Direction du 24/11/2026) : un poste FILEUL appairé qui n'a encore réussi aucun échange avec la mère ; il ne dit pas « Synchronisé » tant que ce premier échange n'est pas daté.
enum NiveauSync { synchronise, enCours, enRetard, horsLigne, suspendu, autonome, premierEchange }

/// À QUOI CE POSTE EST RELIÉ (24/11/2026) : la mère se juge sur sa liaison au RELAIS, un fileul sur sa liaison à la MÈRE, un poste autonome n'a aucune liaison à juger.
enum LiaisonPoste { autonome, fileul, mere }

/// Un échec récent de la liaison, NOMMÉ : un code stable, un motif en français courant, le geste qui le corrige. Jamais un message technique brut.
class EchecSync {
  const EchecSync({required this.code, required this.motif, this.geste = '', this.quand});
  final String code, motif, geste;
  final DateTime? quand;
}

class EtatSync {
  const EtatSync(
      {required this.niveau,
      this.enAttente = 0,
      this.aTraiter = 0,
      this.depuis,
      this.liaison,
      this.dernierSucces,
      this.echecs = const [],
      this.detail = '',
      this.chemin});
  final NiveauSync niveau;

  /// Le CHEMIN du dernier échange d'un poste fileul (décision de la Direction du 24/11/2026 : réseau local d'abord, relais en secours) : `local` ou `relais` ; `null` : sans objet.
  final String? chemin;

  /// Ce que ce poste juge ; `null` : source sans notion de liaison (essais, ancien câblage).
  final LiaisonPoste? liaison;

  /// L'instant du dernier échange RÉUSSI (battement vers le relais pour la mère, cycle vers la mère pour un fileul) ; `null` : aucun connu.
  final DateTime? dernierSucces;

  /// Les échecs récents nommés (refus de la mère, relais qui ne répond pas, poste suspendu…).
  final List<EchecSync> echecs;

  /// Une phrase de français courant qui dit la situation (le jugement du domaine), pour la fenêtre « Synchronisation ».
  final String detail;

  /// Opérations saisies localement qui n'ont pas encore été acceptées par la mère.
  final int enAttente;

  /// Refus de la mère : cause nommée et geste de correction à l'écran « À traiter ».
  final int aTraiter;

  /// Début de la situation courante (hors ligne depuis…, retard depuis…).
  final DateTime? depuis;

  String get libelle {
    switch (niveau) {
      case NiveauSync.synchronise:
        return 'Synchronisé';
      case NiveauSync.enCours:
        return 'Synchronisation…';
      case NiveauSync.enRetard:
        return 'En retard';
      case NiveauSync.horsLigne:
        return 'Hors ligne';
      case NiveauSync.suspendu:
        return 'Poste suspendu';
      case NiveauSync.autonome:
        return 'Autonome';
      case NiveauSync.premierEchange:
        return 'En attente du premier échange';
    }
  }
}

/// Les quatre états que la barre supérieure dit en un coup d'œil (plus « En retard », « Autonome » et « En attente du premier échange » quand ils sont vrais).
enum VoyantSync { aJour, envoi, echec, retard, horsLigne, autonome, premierEchange }

/// L'état global lu pour l'icône et pour la fenêtre : [enAction] vaut vrai pendant un « Envoyer » ou un « Recevoir » demandé à la main.
/// Ordre : autonome > hors ligne (la liaison est coupée, c'est la cause) > envoi en cours > échec (refus nommé, poste suspendu) > en retard > à jour.
VoyantSync voyantDe(EtatSync e, {bool enAction = false}) {
  if (e.niveau == NiveauSync.autonome) return VoyantSync.autonome;
  if (e.niveau == NiveauSync.horsLigne) return VoyantSync.horsLigne;
  if (enAction || e.niveau == NiveauSync.enCours) return VoyantSync.envoi;
  if (e.niveau == NiveauSync.suspendu || e.echecs.isNotEmpty || e.aTraiter > 0) return VoyantSync.echec;
  if (e.niveau == NiveauSync.enRetard) return VoyantSync.retard;
  if (e.niveau == NiveauSync.premierEchange) return VoyantSync.premierEchange;
  return VoyantSync.aJour;
}

String libelleVoyant(VoyantSync v) => switch (v) {
      VoyantSync.aJour => 'À jour',
      VoyantSync.envoi => 'Envoi en cours',
      VoyantSync.echec => 'Échec',
      VoyantSync.retard => 'En retard',
      VoyantSync.horsLigne => 'Hors ligne',
      VoyantSync.autonome => 'Autonome',
      VoyantSync.premierEchange => 'En attente du premier échange',
    };

/// Source d'état : l'interface ne connaît pas le moteur (`sigh_sync`), elle écoute une valeur.
typedef SourceEtatSync = ValueListenable<EtatSync>;

/// La largeur maximale de la pastille de la barre (essai du 25/11/2026) : au-delà, le texte s'abrège et l'infobulle le dit en entier.
const double largeurMaxPastilleSync = 230;

class PastilleSync extends StatelessWidget {
  const PastilleSync({super.key, required this.source, this.maintenant});
  final SourceEtatSync source;

  /// Injectable pour les tests.
  final DateTime Function()? maintenant;

  (Color, Color) _couleurs(NiveauSync n) => switch (n) {
        NiveauSync.synchronise => (ThemeSigh.succes, ThemeSigh.succesFond),
        NiveauSync.enCours => (ThemeSigh.navy, ThemeSigh.navyDoux),
        NiveauSync.enRetard => (ThemeSigh.attention, ThemeSigh.attentionFond),
        NiveauSync.horsLigne => (ThemeSigh.attention, ThemeSigh.attentionFond),
        NiveauSync.suspendu => (ThemeSigh.danger, ThemeSigh.dangerFond),
        NiveauSync.autonome => (ThemeSigh.navy, ThemeSigh.navyDoux),
        // Teinte neutre : ce n'est ni une réussite ni une panne, le poste attend.
        NiveauSync.premierEchange => (JetonsShell.slate600, JetonsShell.slate100),
      };

  String _duree(Duration d) {
    if (d.inMinutes >= 60) return '${d.inHours} h ${d.inMinutes % 60} min';
    if (d.inMinutes >= 1) return '${d.inMinutes} min';
    return '${d.inSeconds} s';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<EtatSync>(
      valueListenable: source,
      builder: (context, e, _) {
        final (texte, fond) = _couleurs(e.niveau);
        final maintenantFn = maintenant ?? DateTime.now;
        final depuis = e.depuis != null && e.niveau != NiveauSync.synchronise ? 'depuis ${_duree(maintenantFn().difference(e.depuis!))}' : null;
        final compteurs = <String>[
          if (e.enAttente > 0) '${e.enAttente} en attente',
          if (e.aTraiter > 0) '${e.aTraiter} à traiter',
        ];
        // ESSAI PILOTÉ DU 25/11/2026 : la pastille s'allongeait (« Synchronisation… · depuis 42 s · 543 en attente ») et tronquait la recherche et le profil de la barre.
        // Elle reste COMPACTE (l'état et les compteurs) ; la durée va dans l'infobulle et la fenêtre « Synchronisation ». Le libellé complet reste dit aux lecteurs d'écran.
        final label = [e.libelle, ...compteurs].join(' · ');
        final complet = [e.libelle, if (depuis != null) depuis, ...compteurs].join(' · ');
        return Tooltip(
          message: complet,
          child: Semantics(
            label: 'État de la synchronisation : $complet',
            excludeSemantics: true,
            child: Container(
              key: const Key('pastille-sync'),
              constraints: const BoxConstraints(maxWidth: largeurMaxPastilleSync),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                  color: fond, borderRadius: BorderRadius.circular(999)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.circle, size: 10, color: texte),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: TextStyle(
                          color: texte, fontWeight: FontWeight.w600, fontSize: 12)),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// Le chemin affiché dans la fenêtre « Synchronisation » d'un poste fileul : « Réseau local », « Relais » ou « Hors ligne » (aucun des deux ne répond). `null` : sans objet (mère, poste autonome).
String? libelleCheminSync(EtatSync e) {
  if (e.liaison != LiaisonPoste.fileul) return null;
  if (e.niveau == NiveauSync.horsLigne) return 'Hors ligne';
  return switch (e.chemin) {
    'local' => 'Réseau local',
    'relais' => 'Relais',
    _ => null,
  };
}
