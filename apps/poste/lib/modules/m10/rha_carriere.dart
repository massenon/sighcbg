import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/affectations_poste.dart' show affectationsDuMagasin, intitulePosteDuMagasin;
import '../../donnees/magasin.dart';
import '../../donnees/remunerations_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'rha_remuneration.dart';

/// L'onglet « Carrière » de la fiche du personnel (module RH, lot 4, Direction, 24/11/2026) : la FRISE chronologique du domaine (`friseCarriere`) : affectations, rémunérations validées,
/// promotions, évaluations, retenues et missions. L'onglet n'existe qu'avec le geste `rh_consulter_carriere` ; les montants et les taux y sont masqués sans `rh_consulter_remuneration`.

/// La session lit-elle la carrière des agents ? Hors coque, oui.
bool voitCarriere(ContexteEcran c) => c.donnees == null || gestePeutEcran(c, gesteRhConsulterCarriere);

const Map<String, String> libellesEvenementsCarriere = {
  evtAffectation: 'Affectation',
  evtFinAffectation: 'Fin d’affectation',
  evtRemuneration: 'Rémunération',
  evtPromotion: 'Promotion',
  evtEvaluation: 'Évaluation',
  evtSanction: 'Sanction',
  evtFormation: 'Formation',
  evtMission: 'Mission',
};

TonSigh _ton(String t) => switch (t) {
      evtAffectation || evtPromotion => TonSigh.succes,
      evtFinAffectation => TonSigh.neutre,
      evtRemuneration => TonSigh.navy,
      evtSanction => TonSigh.danger,
      _ => TonSigh.info,
    };

/// Les événements de la frise d'un agent, lus au magasin.
List<EvenementCarriere> friseDuMagasin(Magasin m, String agentId, {required bool voitMontants}) {
  final affectations = [
    for (final a in versionsCourantes(affectationsDuMagasin(m)))
      if (a.agentId == agentId && !a.archivee)
        AffectationCarriere(
            posteLibelle: intitulePosteDuMagasin(m, a.posteId), debut: _iso(a.debut), fin: a.fin == null ? null : _iso(a.fin!), type: libellesTypesAffectation[a.type] ?? a.type.name)
  ];
  return friseCarriere(
    agentId: agentId,
    peutVoirRemuneration: voitMontants,
    affectations: affectations,
    lignes: lignesRemunerationDuMagasin(m),
    evaluations: m.collection('evaluations').actives,
    missions: m.collection('missions').actives,
  );
}

class OngletCarriereAgent extends StatelessWidget {
  const OngletCarriereAgent({super.key, required this.agent, required this.c});
  final Fiche agent;
  final ContexteEcran c;

  @override
  Widget build(BuildContext context) {
    final m = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([m.collection(colAffectations), m.collection(colLignesRemuneration), m.collection('evaluations'), m.collection('missions')]),
        builder: (context, _) {
          final voit = voitMontantsRemuneration(c);
          final ev = friseDuMagasin(m, '${agent['id']}', voitMontants: voit).reversed.toList();
          return Padding(
              padding: const EdgeInsets.only(top: 16),
              child: ev.isEmpty
                  ? const VideSigh('Aucun événement de carrière.', key: Key('carriere:vide'), icone: LucideIcons.route)
                  : MiniTableauSigh(key: const Key('carriere:frise'), colonnes: [
                      ColonneMini('Date', (r) => '${r['date']}'),
                      ColonneMini('Événement', (r) => '${r['type']}', rendu: (r) => BadgeSigh('${r['type']}', ton: _ton('${r['code']}'))),
                      ColonneMini('Libellé', (r) => '${r['libelle']}'),
                      ColonneMini('Détail', (r) => '${r['detail']}'),
                      ColonneMini('Montant', (r) => '${r['montant']}', droite: true),
                    ], lignes: [
                      for (final e in ev)
                        {
                          'date': dateFR(DateTime.parse(e.date)),
                          'code': e.type,
                          'type': libellesEvenementsCarriere[e.type] ?? e.type,
                          'libelle': e.libelle,
                          'detail': e.detail.isEmpty ? '—' : e.detail,
                          'montant': e.montantMasque ? montantMasque : (e.montant == null ? '—' : money(e.montant, avecDevise: false)),
                        }
                    ]));
        });
  }
}

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
