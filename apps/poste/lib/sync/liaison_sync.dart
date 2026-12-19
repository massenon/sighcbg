import 'dart:async';

import '../mere/client_mere.dart';
import 'etat_sync.dart';
import 'source_sync.dart';

/// LA LIAISON DU POSTE, vue par la barre supérieure (Direction, 24/11/2026) : l'état (la pastille et l'icône) et les gestes de la fenêtre « Synchronisation ».
///
/// Ce que chaque poste juge, et rien d'autre :
///  - la MÈRE : sa liaison au RELAIS (dernier échange réussi, daté) ; « Hors ligne » seulement si le relais ne répond pas, ou si la mère n'est pas activée sur ce poste ;
///  - un FILEUL : sa liaison à la MÈRE ;
///  - un poste AUTONOME (aucune mère rejointe, ou mère sans relais) : « Autonome », qui n'est pas une panne.
/// L'interface n'importe jamais le moteur : elle écoute [etat] et appelle [actions].
class LiaisonSynchro {
  const LiaisonSynchro({required this.etat, this.actions});
  final SourceEtatSync etat;

  /// Les gestes manuels ; `null` : ce poste n'a rien à envoyer ni à recevoir.
  final ActionsSynchro? actions;
}

/// Un refus nommé d'un geste de synchronisation : un code stable, un motif en français courant, le geste qui le corrige.
class RefusSync implements Exception {
  const RefusSync({required this.code, required this.motif, this.geste = ''});
  final String code, motif, geste;
  @override
  String toString() => '$code : $motif';
}

/// Le résultat d'un poste fileul à « Envoi sur tous les postes fileuls ».
class ResultatPosteSync {
  const ResultatPosteSync({required this.poste, required this.repondu, this.dernierContact, this.code = '', this.motif = '', this.geste = ''});
  final String poste;
  final bool repondu;
  final DateTime? dernierContact;
  final String code, motif, geste;
}

/// Les gestes de la fenêtre. Chacun est asynchrone ; aucun ne bloque l'écran ; un refus lève [RefusSync].
abstract class ActionsSynchro {
  /// Relit l'état maintenant (sans attendre le prochain sondage).
  Future<void> actualiser();

  /// Pousse maintenant ce qui attend.
  Future<void> envoyer();

  /// Tire maintenant ce qui est disponible.
  Future<void> recevoir();

  /// Vrai sur la MÈRE seule : « Envoi sur tous les postes fileuls » existe ; absent d'un fileul.
  bool get peutDemanderAuxFileuls;

  /// Demande à chaque fileul d'envoyer et de tirer ; le résultat est donné poste par poste.
  Future<List<ResultatPosteSync>> demanderAuxFileuls();
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Lecture : le français courant, jamais le jargon
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Dit une erreur du moteur de fileul en français courant, sous un code stable. [brut] est `derniere_erreur` du moteur : `suspendu`, `epoque`, un code de refus de la mère (`jeton_invalide`…)
/// ou le texte d'une exception réseau.
EchecSync echecDepuisErreurFileul(String brut, {DateTime? quand}) {
  final b = brut.trim();
  if (b == 'suspendu') {
    return EchecSync(code: 'poste_suspendu', motif: 'Ce poste est suspendu par la mère : aucune saisie ne part.', geste: 'Demander à l’administrateur de réactiver ce poste', quand: quand);
  }
  if (b == 'epoque') {
    return EchecSync(code: 'epoque_inconnue', motif: 'La mère a changé d’époque : ce poste doit reprendre son état depuis elle.', geste: 'Laisser le poste se resynchroniser', quand: quand);
  }
  if (b.startsWith('http_') || RegExp(r'^[a-z][a-z0-9_]{2,40}$').hasMatch(b)) {
    final motif = switch (b) {
      'jeton_invalide' || 'jeton_expire' => 'La mère ne reconnaît plus ce poste.',
      'appareil_revoque' => 'La mère a retiré ce poste de la clinique.',
      'ecart_version' => 'La version de ce poste ne correspond plus à celle de la mère.',
      _ => 'La mère a refusé l’échange.'
    };
    return EchecSync(code: b, motif: motif, geste: 'Vérifier l’appairage de ce poste avec la mère', quand: quand);
  }
  return EchecSync(
      code: 'mere_injoignable',
      motif: 'La mère ne répond pas : elle est éteinte, ou ce poste n’est plus relié au réseau de la clinique.',
      geste: 'Vérifier que le poste mère est allumé et que le réseau fonctionne',
      quand: quand);
}

/// L'état de la liaison MÈRE → RELAIS, lu de `GET /admin/synchro/liaison` (le jugement et ses seuils sont ceux du domaine, la mère les a déjà appliqués).
InstantaneSync instantaneDepuisLiaisonMere(Map<String, Object?> j) {
  DateTime? date(Object? ms) => ms is num ? DateTime.fromMillisecondsSinceEpoch(ms.toInt()) : null;
  final dernier = date(j['dernierEchange']);
  final enAttente = ((j['enAttente'] ?? 0) as num).toInt();
  final echecBrut = j['echec'];
  final echecs = <EchecSync>[
    if (echecBrut is Map)
      EchecSync(
          code: '${echecBrut['code'] ?? 'relais_injoignable'}',
          motif: '${echecBrut['motif'] ?? 'Le relais n’a pas répondu.'}',
          geste: 'Vérifier que le relais est démarré et joignable depuis ce poste',
          quand: date(echecBrut['quand'])),
  ];
  if (j['actif'] != true) {
    return InstantaneSync(autonome: true, liaison: LiaisonPoste.mere, detail: 'Aucun relais n’est configuré : la mère travaille seule. Ce n’est pas une panne.');
  }
  final etat = '${j['etat']}';
  final detail = '${j['detail'] ?? ''}';
  return InstantaneSync(
      liaison: LiaisonPoste.mere,
      horsLigne: etat != 'a_jour' && etat != 'en_retard',
      enRetard: etat == 'en_retard',
      enAttente: enAttente,
      dernierSucces: dernier,
      echecs: echecs,
      detail: etat == 'non_publie' ? 'Aucun échange avec le relais depuis le démarrage de la mère.' : detail);
}

/// Quand la mère elle-même ne répond pas sur ce poste (service local non activé ou arrêté).
InstantaneSync instantaneMereNonActivee() => const InstantaneSync(
    liaison: LiaisonPoste.mere,
    horsLigne: true,
    echecs: [
      EchecSync(
          code: 'mere_non_activee',
          motif: 'Le service de la mère n’est pas activé sur ce poste, ou il est arrêté : rien ne peut être envoyé au relais.',
          geste: 'Activer la mère (assistant d’installation), puis actualiser')
    ],
    detail: 'La mère n’est pas activée sur ce poste.');

// ---------------------------------------------------------------------------------------------------------------------------------------------
// La liaison de la MÈRE : par son service local (API d'administration), la même porte que la console
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le client est celui de la console : une mère qui ne répond pas à sa propre porte n'est pas activée, et la barre le dit (hors ligne), jamais un voyant vert.
Future<InstantaneSync> lireLiaisonMere(ClientMere client) async {
  try {
    return instantaneDepuisLiaisonMere(await client.brut('GET', '/admin/synchro/liaison'));
  } on ErreurMere catch (e) {
    return InstantaneSync(
        liaison: LiaisonPoste.mere,
        horsLigne: true,
        echecs: [EchecSync(code: e.code, motif: e.motif.isEmpty ? 'La mère a refusé la lecture de son état.' : e.motif, geste: 'Vérifier le secret d’administration de ce poste')],
        detail: 'La mère a refusé la lecture de son état.');
  } catch (_) {
    return instantaneMereNonActivee();
  }
}

class ActionsSynchroMere implements ActionsSynchro {
  ActionsSynchroMere(this._client, this._source);
  final ClientMere _client;
  final SourceSyncPeriodique _source;

  @override
  bool get peutDemanderAuxFileuls => true;

  @override
  Future<void> actualiser() => _source.actualiser();

  Future<Map<String, Object?>> _appel(String chemin) async {
    try {
      return await _client.brut('POST', chemin);
    } on ErreurMere catch (e) {
      throw RefusSync(code: e.code, motif: e.motif.isEmpty ? 'La mère a refusé la demande.' : e.motif, geste: e.geste);
    } catch (_) {
      final e = instantaneMereNonActivee().echecs.first;
      throw RefusSync(code: e.code, motif: e.motif, geste: e.geste);
    } finally {
      unawaited(_source.actualiser());
    }
  }

  @override
  Future<void> envoyer() => _appel('/admin/synchro/envoyer');

  @override
  Future<void> recevoir() => _appel('/admin/synchro/recevoir');

  @override
  Future<List<ResultatPosteSync>> demanderAuxFileuls() async {
    final r = await _appel('/admin/synchro/fileuls');
    return [
      for (final p in (r['postes'] as List? ?? const []).cast<Map>())
        ResultatPosteSync(
            poste: '${p['poste']}',
            repondu: p['repondu'] == true,
            dernierContact: p['dernierContact'] is num ? DateTime.fromMillisecondsSinceEpoch((p['dernierContact'] as num).toInt()) : null,
            code: '${p['code'] ?? ''}',
            motif: '${p['motif'] ?? ''}',
            geste: '${p['geste'] ?? ''}'),
    ];
  }
}
