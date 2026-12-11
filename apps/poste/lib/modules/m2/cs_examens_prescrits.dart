import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../impression/apercu.dart' show telechargerPdf;
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m5/res_commun.dart' show imprimerResultat;
import 'cr_commun.dart' show colCR, imprimerCR, telechargerCR;
import 'cs_commun.dart';

/// Le ton du kit d'un statut lu du domaine.
TonSigh tonStatutLu(String ton) => switch (ton) {
      'succes' => TonSigh.succes,
      'info' => TonSigh.info,
      'attention' => TonSigh.attention,
      'danger' => TonSigh.danger,
      'navy' => TonSigh.navy,
      _ => TonSigh.neutre,
    };

/// PRESCRIPTIONS LABO + IMAGERIE (Direction, 06/12/2026) : la vue TRANSVERSALE des examens prescrits — une ligne par demande d'analyse et par demande d'imagerie,
/// statut prescrit / facturé (MECeF ou M10) / en cours / résultat validé, LU par `csExamensPrescrits` (domaine) sur les demandes, les factures et les comptes rendus.
/// Le résultat validé se consulte (pièce du laboratoire, compte rendu d'imagerie) ; le bulletin d'analyses de l'ordonnance s'enregistre en PDF.
class ExamensPrescrits extends StatelessWidget {
  const ExamensPrescrits({super.key, required this.c, required this.ecran});
  final ContexteEcran c;
  final BuildContext ecran;

  static const collections = ['demandesAnalyses', 'demandesImagerie', 'ordonnances', 'factures', 'resultatsImagerie'];

  List<Fiche> _lignes() {
    final m = c.magasin;
    return csExamensPrescrits(
        analyses: m.collection('demandesAnalyses').actives,
        imagerie: m.collection('demandesImagerie').actives,
        ordonnances: m.collection('ordonnances').actives,
        factures: m.collection('factures').actives,
        comptesRendusImagerie: colCR(m).actives);
  }

  void _resultat(Fiche l) {
    final m = c.magasin;
    if (l['source'] == 'labo') {
      final d = m.collection('demandesAnalyses').parId(l['refId']);
      if (d != null) imprimerResultat(ecran, d);
      return;
    }
    final cr = colCR(m).actives.where((x) => x['demandeImagerieId'] == l['refId']).firstOrNull;
    if (cr == null) {
      ToastsSigh.afficher(ecran, 'Aucun compte rendu rédigé pour cette demande : le résultat se lit au poste d’imagerie.', type: TypeToast.attention);
      return;
    }
    imprimerCR(ecran, cr);
  }

  Future<void> _bulletinPdf(Fiche l) async {
    final m = c.magasin;
    if (l['source'] == 'imagerie') {
      final cr = colCR(m).actives.where((x) => x['demandeImagerieId'] == l['refId']).firstOrNull;
      if (cr != null) await telechargerCR(ecran, cr);
      return;
    }
    final d = m.collection('demandesAnalyses').parId(l['refId']);
    final o = d == null ? null : m.collection('ordonnances').parId(d['ordonnanceId']);
    if (o == null) {
      ToastsSigh.afficher(ecran, 'Demande sans ordonnance : le bulletin se tire de l’écran des demandes d’analyses.', type: TypeToast.attention);
      return;
    }
    await telechargerPdf(ecran, pieceBulletin(c, o));
  }

  @override
  Widget build(BuildContext context) {
    final lignes = _lignes();
    return TableauSigh(
      titre: 'Examens prescrits — laboratoire et imagerie',
      lignes: lignes,
      taillePage: 15,
      triInitial: 'dateHeure',
      sensInitial: 'desc',
      nomExport: 'examens-prescrits',
      proposerImport: false,
      messageVide: 'Aucun examen prescrit.',
      filtres: [
        const FiltreTableau(nom: 'source', libelle: 'Type', options: [OptionChamp('labo', 'Laboratoire'), OptionChamp('imagerie', 'Imagerie')]),
        FiltreTableau(nom: 'statutExamen', libelle: 'Statut', options: [for (final s in csStatutsExamen) OptionChamp(s.code, s.libelle)]),
        FiltreTableau(nom: 'urgent', libelle: 'Urgence', options: const [OptionChamp('oui', 'Urgent'), OptionChamp('non', 'Courant')], correspond: (r, v) => (r['urgent'] == true) == (v == 'oui')),
      ],
      colonnes: [
        ColonneTableau(cle: 'reference', libelle: 'Référence', texte: (r) => '${r['reference'] ?? ''}'),
        ColonneTableau(cle: 'dateHeure', libelle: 'Date', texte: (r) => texteDateCs(r['dateHeure'])),
        ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (r) => '${r['patient'] ?? ''} — ${r['patientCode'] ?? ''}'),
        ColonneTableau(
            cle: 'source',
            libelle: 'Type',
            texte: (r) => r['source'] == 'labo' ? 'Laboratoire' : 'Imagerie',
            rendu: (_, r) => BadgeSigh(r['source'] == 'labo' ? 'Laboratoire' : 'Imagerie', ton: r['source'] == 'labo' ? TonSigh.navy : TonSigh.info)),
        ColonneTableau(
            cle: 'examen',
            libelle: 'Examen',
            texte: (r) => '${r['examen'] ?? ''}${r['urgent'] == true ? ' (urgent)' : ''}',
            rendu: (_, r) => Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(child: Text('${r['examen'] ?? ''}')),
                  if (r['urgent'] == true) ...[const SizedBox(width: 4), const BadgeSigh('Urgent', ton: TonSigh.danger)],
                ])),
        ColonneTableau(cle: 'prescripteur', libelle: 'Prescripteur', texte: (r) => '${r['prescripteur'] ?? '—'}'),
        ColonneTableau(
            cle: 'financier',
            libelle: 'Facturation',
            texte: (r) => csStatutFinancier('${r['financier']}').libelle,
            rendu: (_, r) {
              final s = csStatutFinancier('${r['financier']}');
              return BadgeSigh(s.libelle, ton: tonStatutLu(s.ton));
            }),
        ColonneTableau(
            cle: 'statutExamen',
            libelle: 'Statut',
            texte: (r) => csStatutExamen('${r['statutExamen']}').libelle,
            rendu: (_, r) {
              final s = csStatutExamen('${r['statutExamen']}');
              return BadgeSigh(s.libelle, ton: tonStatutLu(s.ton));
            }),
      ],
      actionsLigne: (ctx, r) => [
        if (r['resultatConsultable'] == true)
          BoutonIcone(icone: LucideIcons.fileSearch, libelle: 'Consulter le résultat', onPressed: () => _resultat(r)),
        if (r['source'] == 'labo' || r['resultatConsultable'] == true)
          BoutonIcone(
              icone: LucideIcons.fileDown,
              libelle: r['source'] == 'labo' ? 'Bulletin d’analyses (PDF)' : 'Compte rendu (PDF)',
              onPressed: () => _bulletinPdf(r)),
      ],
    );
  }
}
