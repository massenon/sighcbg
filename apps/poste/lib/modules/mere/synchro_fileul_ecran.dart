import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../sync/synchro_fileul.dart';
import 'mrb_commun.dart';

/// Cadence d'actualisation de l'écran d'un fileul ; un test la rallonge pour ne laisser aucun minuteur actif.
Duration synchroFileulIntervalle = const Duration(seconds: 5);

/// `cfg-synchronisation` : l'écran « Synchronisation » d'un poste FILEUL (décision U 12 du 23/11/2026) — le lien avec la mère, le dernier échange, la file d'attente et les refus à traiter.
///
/// Il ne montre que les compteurs du moteur de ce poste ; le jugement (« à jour », « en retard », « silencieux ») et ses seuils sont ceux du domaine, lus aux réglages synchronisés de la
/// clinique. Un poste qui travaille seul (aucune mère) le dit : il n'a rien à synchroniser, ce n'est pas une panne.
class EcranSynchronisationFileul extends StatefulWidget with EcranMaquette {
  const EcranSynchronisationFileul({super.key, this.lecture, this.maintenant});

  /// Injectable (essais) ; par défaut la lecture posée par `main.dart`.
  final LireSynchroFileul? lecture;
  final DateTime Function()? maintenant;

  @override
  String get titre => 'Synchronisation';
  @override
  String get description => 'Lien avec la mère, dernier échange, file d’attente et refus à traiter.';
  @override
  String get regle =>
      'Ce poste écrit d’abord chez lui : la synchronisation se fait en arrière-plan. Une saisie en attente n’est pas perdue ; un refus de la mère se dit avec sa cause et le geste qui le corrige.';

  @override
  State<EcranSynchronisationFileul> createState() => _EtatSynchroFileul();
}

class _EtatSynchroFileul extends State<EcranSynchronisationFileul> {
  InstantaneSynchroFileul? _i;
  String? _panne;
  bool _enCours = true;
  Timer? _minuterie;

  LireSynchroFileul? get _lecture => widget.lecture ?? lireSynchroFileul;

  @override
  void initState() {
    super.initState();
    _actualiser();
    _minuterie = Timer.periodic(synchroFileulIntervalle, (_) => _actualiser());
  }

  @override
  void dispose() {
    _minuterie?.cancel();
    super.dispose();
  }

  Future<void> _actualiser() async {
    final l = _lecture;
    if (l == null) {
      if (mounted) setState(() => _enCours = false);
      return;
    }
    try {
      final i = await l();
      if (!mounted) return;
      setState(() {
        _i = i;
        _panne = null;
        _enCours = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _panne = '$e';
        _enCours = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final maintenant = (widget.maintenant ?? DateTime.now)();
    final seuils = seuilsSynchroA(c.magasin.collection(parCollectionParametres).toutes, parametreDateIso(maintenant));
    final i = _i;
    if (_lecture == null) {
      return const NoteSigh('Ce poste n’est rattaché à aucune mère : il travaille seul, rien n’est à synchroniser. Pour rejoindre une clinique, ouvrir l’assistant « Rejoindre une clinique ».', ton: TonSigh.info);
    }
    final j = i == null
        ? null
        : synchroJugerLiaisonFileul(
            dernierEchangeMs: i.dernierEchange?.millisecondsSinceEpoch,
            horsLigne: i.horsLigne,
            suspendu: i.suspendu,
            enAttente: i.enAttente,
            refus: i.refus.length,
            maintenantMs: maintenant.millisecondsSinceEpoch,
            seuils: seuils);
    final niveau = j?.niveau ?? 'inconnu';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      mrbBandeauPanne(_panne == null ? null : 'la lecture du moteur de synchronisation a échoué (${_panne!})'),
      mrbGrilleKpi([
        mrbKpi('Lien avec la mère', j == null ? null : synchroLibelleEtat(j.etat), indice: j?.detail, ton: mrbTon(niveau), icone: LucideIcons.link),
        mrbKpi('Dernier échange', i == null ? null : (i.dernierEchange == null ? 'aucun depuis le démarrage' : mrbDateHeure(i.dernierEchange!)),
            indice: i?.derniereErreur == null ? null : 'Dernière erreur : ${i!.derniereErreur}', icone: LucideIcons.clock),
        mrbKpi('File d’attente', i == null ? null : '${i.enAttente}',
            indice: i == null ? null : 'saisie(s) en attente de la mère',
            ton: i == null || i.enAttente == 0 ? TonSigh.succes : (i.enAttente > seuils.fileulRetardOperations ? TonSigh.attention : TonSigh.navy),
            icone: LucideIcons.listOrdered),
        mrbKpi('Refus à traiter', i == null ? null : '${i.refus.length}', ton: i == null || i.refus.isEmpty ? TonSigh.succes : TonSigh.attention, icone: LucideIcons.triangleAlert),
      ]),
      const SizedBox(height: 12),
      if (i != null && i.curseur != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text('Rang du journal de la mère repris par ce poste : ${i.curseur}.', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
        ),
      CarteSigh(
        titre: 'Opérations refusées par la mère',
        sansRemplissage: true,
        child: MrbTableau(
          recherche: false,
          messageVide: i == null ? (_enCours ? 'Lecture en cours.' : 'Refus non lus : le moteur ne répond pas.') : 'Aucun refus : tout ce qui est parti a été accepté.',
          colonnes: const [
            ColonneTableau(cle: 'code', libelle: 'Code'),
            ColonneTableau(cle: 'motif', libelle: 'Motif'),
            ColonneTableau(cle: 'geste', libelle: 'Geste pour corriger'),
          ],
          lignes: [
            for (final r in i?.refus ?? const <RefusDeLaMere>[]) {'code': r.code, 'motif': r.motif, 'geste': r.geste}
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(
            'Seuils en vigueur (réglés en base) : en retard après ${seuils.fileulEnRetardMin} min, silencieux après ${seuils.fileulSilencieuxMin} min, ou plus de ${seuils.fileulRetardOperations} saisies en attente.',
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
      ),
    ]);
  }
}
