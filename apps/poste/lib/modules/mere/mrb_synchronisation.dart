import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'mrb_commun.dart';
import 'mrb_source.dart';

/// Le jeton de ton d'un niveau de supervision (`ok`, `attention`, `alerte`, `inconnu`) : un « inconnu » est neutre, jamais vert.
TonSigh synchroTon(String niveau) => mrbTon(niveau);

/// Une puce d'état : le libellé de l'état, teinté par son niveau.
Widget synchroPuce(String etat, String niveau) => BadgeSigh(synchroLibelleEtat(etat), ton: synchroTon(niveau));

String _duree(int ms) {
  if (ms < 0) ms = 0;
  if (ms >= 86400000) return '${ms ~/ 86400000} j ${(ms % 86400000) ~/ 3600000} h';
  if (ms >= 3600000) return '${ms ~/ 3600000} h ${(ms % 3600000) ~/ 60000} min';
  if (ms >= 60000) return '${ms ~/ 60000} min';
  return '${ms ~/ 1000} s';
}

/// « il y a 12 min » ou « jamais » : une absence de contact se dit, elle n'est pas zéro.
String synchroIlYA(int? ms, int maintenant, {String jamais = 'jamais'}) => ms == null ? jamais : 'il y a ${_duree(maintenant - ms)}';

/// `mere-synchronisation` : la santé de la synchronisation d'un coup d'œil (décision U 12 du 23/11/2026) — fileuls et téléphones appairés, dernier battement, retard de journal, boîte du
/// relais, publication, historique des changements d'état. Aucun calcul ici : l'état vient de la mère, les jugements et les seuils du domaine (réglés en base, jamais en code).
class EcranMrbSynchronisation extends StatefulWidget with EcranMaquette {
  const EcranMrbSynchronisation({super.key});
  @override
  String get titre => 'Synchronisation';
  @override
  String get description => 'Santé de la synchronisation : fileuls et téléphones appairés, dernier battement, retard de journal, boîte du relais, publication.';
  @override
  String get regle =>
      'Un poste jamais vu, un téléphone sans nouvelles ou un battement manquant se disent ici avec leur cause ; un état qui ne se mesure pas s’affiche « non publié » ou « non disponible », jamais zéro. '
      'Les seuils se règlent dans les paramètres de la clinique (famille « mere »).';

  @override
  State<EcranMrbSynchronisation> createState() => _EtatSynchronisation();
}

class _EtatSynchronisation extends MrbEtatEcran<EcranMrbSynchronisation, Map<String, Object?>?> {
  @override
  Future<Map<String, Object?>?> charger(MrbSource s) => s.synchronisation();

  List<Ligne> _lignes(Object? o) => [for (final x in (o as List? ?? const [])) (x as Map).cast<String, Object?>()];

  @override
  Widget build(BuildContext context) {
    final d = donnees;
    final ouvert = d != null;
    final maintenant = ouvert ? (d['maintenant'] as num).toInt() : DateTime.now().millisecondsSinceEpoch;
    final relais = ouvert ? (d['relais'] as Map).cast<String, Object?>() : const <String, Object?>{};
    final publication = ouvert ? (d['publication'] as Map).cast<String, Object?>() : const <String, Object?>{};
    final seuils = ouvert ? SeuilsSynchro.depuisJson((d['seuils'] as Map).cast<String, Object?>()) : null;
    final fileuls = _lignes(d?['fileuls']);
    final mobiles = _lignes(d?['mobiles']);
    final historique = _lignes(d?['historique']);
    final niveau = '${d?['niveau'] ?? 'inconnu'}';
    final nonConnu = d == null && !enCours;

    String? libelleNiveau() => !ouvert
        ? null
        : switch (niveau) { 'ok' => 'Tout est à jour', 'attention' => 'À surveiller', 'alerte' => 'Alerte', _ => 'Incomplète' };

    final aJour = fileuls.where((f) => f['etat'] == synchroAJour).length;
    final Widget corpsFileuls = MrbTableau(
      recherche: false,
      messageVide: !ouvert ? 'Postes non lus : le service ne répond pas.' : 'Aucun poste fileul appairé.',
      indiceVide: 'Un poste se rattache depuis l’écran « Appareils et appairage ».',
      colonnes: [
        const ColonneTableau(cle: 'poste', libelle: 'Poste'),
        ColonneTableau(
            cle: 'etat',
            libelle: 'État',
            texte: (l) => synchroLibelleEtat('${l['etat']}'),
            rendu: (c, l) => Tooltip(message: '${l['detail']}', child: synchroPuce('${l['etat']}', '${l['niveau']}'))),
        ColonneTableau(cle: 'dernierContact', libelle: 'Dernier contact', sansCoupure: true, texte: (l) => synchroIlYA(l['dernierContact'] as int?, maintenant)),
        ColonneTableau(
            cle: 'retardJournal', libelle: 'Retard de journal', droite: true, texte: (l) => l['retardJournal'] == null ? 'non calculable' : '${l['retardJournal']} op.'),
        ColonneTableau(cle: 'conflitsOuverts', libelle: 'Conflits', droite: true, texte: (l) => '${l['conflitsOuverts']}'),
        ColonneTableau(
            cle: 'boite',
            libelle: 'Boîte au relais',
            droite: true,
            texte: (l) => l['boite'] == null ? 'non mesurée' : '${l['boite']}${l['boiteEtat'] == 'grossit' ? ' (grossit)' : ''}'),
        ColonneTableau(cle: 'detail', libelle: 'Détail', triable: false),
      ],
      lignes: fileuls,
    );
    final Widget corpsMobiles = MrbTableau(
      recherche: false,
      messageVide: !ouvert ? 'Téléphones non lus : le service ne répond pas.' : 'Aucun téléphone appairé.',
      colonnes: [
        const ColonneTableau(cle: 'etiquette', libelle: 'Téléphone'),
        ColonneTableau(
            cle: 'etat',
            libelle: 'État',
            texte: (l) => synchroLibelleEtat('${l['etat']}'),
            rendu: (c, l) => Tooltip(message: '${l['detail']}', child: synchroPuce('${l['etat']}', '${l['niveau']}'))),
        ColonneTableau(cle: 'dernierContact', libelle: 'Dernier signe', sansCoupure: true, texte: (l) => synchroIlYA(l['dernierContact'] as int?, maintenant)),
        ColonneTableau(
            cle: 'boite',
            libelle: 'Boîte au relais',
            droite: true,
            texte: (l) => l['boite'] == null ? 'non mesurée' : '${l['boite']}${l['boiteEtat'] == 'grossit' ? ' (grossit)' : ''}'),
        ColonneTableau(cle: 'detail', libelle: 'Détail', triable: false),
      ],
      lignes: mobiles,
    );

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      mrbBandeauPanne(panne),
      if (nonConnu) const NoteSigh('Le service de la mère ne propose pas cet état : rien n’est affiché plutôt que de présenter un voyant vert sans mesure.', ton: TonSigh.attention),
      mrbGrilleKpi([
        mrbKpi('Santé de la synchronisation', libelleNiveau(), indice: ouvert ? '${fileuls.length} poste(s) fileul, ${mobiles.length} téléphone(s)' : null, ton: mrbTon(niveau), icone: LucideIcons.refreshCw),
        mrbKpi('Mère (battement)', ouvert ? synchroLibelleEtat('${relais['mereEtat']}') : null,
            indice: ouvert ? '${relais['mereDetail']}' : null, ton: mrbTon('${relais['mereNiveau'] ?? 'inconnu'}'), icone: LucideIcons.heartPulse),
        mrbKpi('Postes à jour', ouvert ? '$aJour / ${fileuls.length}' : null, ton: !ouvert || aJour == fileuls.length ? TonSigh.succes : TonSigh.attention, icone: LucideIcons.monitorCheck),
        mrbKpi('Version du protocole', ouvert ? '${d['protocole']}' : null, indice: 'publiée par la mère dans ses indicateurs de battement', icone: LucideIcons.fileCode),
      ]),
      const SizedBox(height: 12),
      CarteSigh(
        titre: 'Liaison avec le relais et publication',
        child: !ouvert
            ? const Text(mrbNonDisponible)
            : Wrap(spacing: 32, runSpacing: 8, children: [
                _Fait('Dernier battement', synchroIlYA(relais['dernierBattement'] as int?, maintenant, jamais: 'aucun connu')),
                _Fait('Retard de réplication', '${relais['retardReplication']} opération(s)'),
                _Fait('Enveloppes déposées', '${relais['enveloppesDeposees']}'),
                _Fait('Boîte du relais (non relevées)', relais['boiteMesuree'] == true ? '${relais['boiteTotale']}' : 'non mesurée'),
                _Fait('Publication des fileuls', publication['publiee'] == true ? '${publication['fileulsPublies']} poste(s) publié(s)' : 'non publiée'),
                _Fait('Rang du journal', '${d['seqMax']}'),
              ]),
      ),
      const SizedBox(height: 12),
      CarteSigh(titre: 'Postes fileuls', sansRemplissage: true, child: corpsFileuls),
      const SizedBox(height: 12),
      CarteSigh(titre: 'Téléphones', sansRemplissage: true, child: corpsMobiles),
      const SizedBox(height: 12),
      CarteSigh(
        titre: 'Historique des changements d’état',
        sansRemplissage: true,
        child: MrbTableau(
          recherche: false,
          messageVide: !ouvert ? 'Historique non lu : le service ne répond pas.' : 'Aucun changement d’état inscrit.',
          indiceVide: ouvert && seuils != null
              ? 'La mère relève l’état toutes les ${seuils.intervalleReleveMin} min et garde l’historique ${seuils.historiqueJours} jours (réglages).'
              : null,
          colonnes: [
            ColonneTableau(cle: 'quand', libelle: 'Quand', sansCoupure: true, texte: (l) => mrbDateHeureMs(l['quand']! as int)),
            const ColonneTableau(cle: 'message', libelle: 'Changement'),
          ],
          lignes: historique,
        ),
      ),
      if (seuils != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
              'Seuils en vigueur (réglés en base) : poste en retard après ${seuils.fileulEnRetardMin} min, silencieux après ${seuils.fileulSilencieuxMin} min, ou plus de ${seuils.fileulRetardOperations} opérations de retard ; '
              'jamais vu : alerte après ${seuils.fileulJamaisVuJours} jour(s) ; mère en retard après ${seuils.mereEnRetardMin} min, silencieuse après ${seuils.mereSilencieuseMin} min ; '
              'téléphone en retard après ${seuils.mobileEnRetardHeures} h, silencieux après ${seuils.mobileSilencieuxHeures} h ; boîte qui grossit au-delà de ${seuils.boiteEnveloppesMax} enveloppes.',
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
        ),
    ]);
  }
}

class _Fait extends StatelessWidget {
  const _Fait(this.libelle, this.valeur);
  final String libelle, valeur;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(libelle, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
        Text(valeur, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      ]);
}
