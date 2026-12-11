import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/parcours_caisse.dart';
import '../../donnees/session_caisse_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'commun.dart';

/// `m8-credits-patients` — « Crédits patients (avoirs à rendre) » (Direction de Baguidi, réponses du 23/11/2026, nuit) : le reliquat DU PATIENT, c'est-à-dire ce que la clinique lui doit (trop-perçu,
/// avoir non remboursé, utilisable plus tard). Il est rattaché au DOSSIER du patient, jamais au caissier. Pour chaque patient : le solde, l'historique (avoir, bon, remboursement, imputation), le
/// remboursement (un bon, qui se valide, puis se paie en espèces dans la session) et l'IMPUTATION sur une pièce du patient, y compris une sortie d'hospitalisation (aucun mouvement d'espèces ; débit du
/// crédit patient 4191, crédit de la créance 411, jamais le 706 déjà constaté). Le TROP-PERÇU se rend ou se laisse au crédit, au choix tracé du caissier. Un crédit ne périme pas : un état de vieillissement
/// l'âge du plus ancien crédit de chaque patient. L'ACOMPTE non affecté (lié à sa pièce) et le crédit patient (fiche au dossier, sans pièce) sont deux concepts distincts.
///
/// À ne pas confondre avec « Reliquats » (`m8-reliquats`), le RESTE DÛ d'une facture : là, c'est le patient qui doit à la clinique ; ici, c'est la clinique qui doit au patient.
class EcranCreditsPatients extends StatelessWidget with EcranMaquette {
  const EcranCreditsPatients({super.key});

  @override
  String get titre => 'Crédits patients (avoirs à rendre)';

  @override
  String get description => 'Ce que la clinique doit aux patients (trop-perçu, avoir utilisable plus tard) : solde, historique, remboursement, imputation sur une pièce.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final mg = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([mg.collection('avoirs'), mg.collection(colBonsRetour), mg.collection(colMouvementsCaisse), mg.collection(colVersements), mg.collection(colSessionsCaisse), mg.collection('factures')]),
        builder: (ctx, _) {
          final avoirs = mg.collection('avoirs').actives;
          final mvts = mg.collection(colMouvementsCaisse).toutes;
          final age = {for (final v in vieillissementCredits(avoirs: avoirs, mouvements: mvts, jour: iso(c.aujourdhui), bons: mg.collection(colBonsRetour).toutes, versements: mg.collection(colVersements).toutes)) v.patientId: v};
          final lignes = <Map<String, Object?>>[];
          for (final id in patientsAvecCredit(avoirs, mouvements: mvts)) {
            final a = avoirs.where((x) => '${x['patientId']}' == id).firstOrNull ?? mvts.firstWhere((x) => '${x['patientId']}' == id);
            final solde = SessionCaissePoste.creditDuPatient(mg, id);
            lignes.add({
              'id': id,
              'patientId': id,
              'patient': a['patient'] ?? '—',
              'patientCode': a['patientCode'] ?? '',
              'solde': solde,
              'avoirs': avoirs.where((x) => '${x['patientId']}' == id && montantCreditDeLAvoir(x) > 0).length,
              'age': age[id]?.plusAncienJours,
            });
          }
          final total = lignes.fold<num>(0, (a, l) => a + n(l['solde']));
          final g = gestesEcran(c);
          final peutTenir = g.peut(c.role, gesteCaisseSession);
          final ouverte = SessionCaissePoste.ouverte(mg);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const NoteSigh('Crédits patients : ce que la clinique DOIT aux patients. Le reste dû d’une facture (ce que le patient doit) est à « Reliquats de factures ».', key: Key('credits:note'), ton: TonSigh.info, icone: LucideIcons.info),
            const SizedBox(height: 12),
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'Patients avec un crédit', valeur: nombre(lignes.where((l) => n(l['solde']) > 0).length), icone: LucideIcons.wallet),
              KpiSigh(libelle: 'Crédit total à rendre', valeur: money(total < 0 ? 0 : total), icone: LucideIcons.coins, ton: total > 0 ? TonSigh.attention : TonSigh.succes),
              // Indicateurs du 11/12/2026 (`kpi_ecrans.dart` du domaine), sur le mois en cours : les remboursements en caisse (mouvements « remboursement ») et le crédit
              // imputé sur une pièce (versements vivants de type « Crédit patient ») ; « — » sans mouvement.
              KpiSigh(
                  libelle: 'Remboursés ce mois',
                  valeur: kpiTexteMontant(kpiSomme(mvts, champMontant: 'montant', champDate: 'date', periode: kpiMois(c.aujourdhui), champ: 'sens', valeurs: const [sensRemboursement])),
                  icone: LucideIcons.handCoins,
                  ton: TonSigh.info),
              KpiSigh(
                  libelle: 'Imputés sur une pièce',
                  valeur: kpiTexteMontant(kpiEncaisse(mg.collection(colVersements).toutes, periode: kpiMois(c.aujourdhui), types: const [codeTypeCreditPatient])),
                  icone: LucideIcons.receipt,
                  ton: TonSigh.succes,
                  indice: 'ce mois'),
            ]),
            const SizedBox(height: 12),
            if (peutTenir && ouverte != null)
              Align(
                  alignment: Alignment.centerLeft,
                  child: BoutonSigh(key: const Key('credits:trop-percu'), libelle: 'Traiter un trop-perçu (rendre ou laisser au crédit)', icone: LucideIcons.coins, onPressed: () => _tropPercu(context, c))),
            const SizedBox(height: 16),
            TableauSigh(
              titre: 'Crédits par patient',
              lignes: lignes,
              taillePage: 15,
              triInitial: 'solde',
              sensInitial: 'desc',
              nomExport: 'credits-patients',
              messageVide: 'Aucun crédit patient.',
              selectionnable: false,
              actionsLigne: (context, l) => [
                BoutonSigh(key: Key('credits:historique:${l['id']}'), libelle: 'Historique', icone: LucideIcons.history, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _historique(context, c, l)),
                if (c.droit.editer && n(l['solde']) > 0)
                  BoutonSigh(key: Key('credits:rembourser:${l['id']}'), libelle: 'Proposer un remboursement', icone: LucideIcons.handCoins, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _proposer(context, c, l)),
                if (peutTenir && ouverte != null && n(l['solde']) > 0)
                  BoutonSigh(key: Key('credits:imputer:${l['id']}'), libelle: 'Imputer sur une pièce', icone: LucideIcons.receipt, taille: TailleBouton.sm, onPressed: () => _imputer(context, c, l)),
              ],
              colonnes: [
                ColonneTableau(cle: 'patientCode', libelle: 'Dossier', sansCoupure: true),
                ColonneTableau(cle: 'patient', libelle: 'Patient'),
                ColonneTableau(cle: 'avoirs', libelle: 'Avoirs', droite: true, texte: (l) => nombre(l['avoirs'])),
                ColonneTableau(cle: 'solde', libelle: 'Solde du crédit', droite: true, texte: (l) => m(l['solde'])),
                ColonneTableau(cle: 'age', libelle: 'Âge du plus ancien crédit (jours)', droite: true, texte: (l) => l['age'] == null ? '—' : nombre(l['age'])),
              ],
            ),
          ]);
        });
  }

  void _historique(BuildContext ctx, ContexteEcran c, Map<String, Object?> l) {
    final mg = c.magasin;
    final h = historiqueCredit('${l['patientId']}',
        avoirs: mg.collection('avoirs').actives, bons: mg.collection(colBonsRetour).toutes, mouvements: mg.collection(colMouvementsCaisse).toutes, versements: mg.collection(colVersements).toutes);
    afficherModale<void>(ctx,
        titre: 'Historique du crédit',
        sousTitre: '${l['patient']} — solde ${money(l['solde'])}',
        corps: Column(key: const Key('credits:historique'), crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (h.isEmpty) const Text('Aucun mouvement.'),
          for (final e in h)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Text('${e.date} — ${e.libelle}${e.montant == 0 ? '' : ' : ${e.montant > 0 ? '+' : '−'}${money(e.montant.abs())}'}', style: const TextStyle(fontSize: 14))),
        ]),
        pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);
  }

  /// LE TROP-PERÇU : le caissier CHOISIT, de façon tracée, de le RENDRE en espèces (aucun crédit) ou de le LAISSER AU CRÉDIT du patient (débit 571, crédit 4191).
  void _tropPercu(BuildContext ctx, ContexteEcran c) {
    final patients = c.magasin.collection('patients').actives;
    final form = ControleurFormulaire([
      ChampDef(
          nom: 'choix',
          libelle: 'Choix du caissier',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.plein,
          options: const [OptionChamp(choixLaisserAuCredit, 'Laisser au crédit du patient'), OptionChamp(choixRendre, 'Rendre en espèces')]),
      ChampDef(
          nom: 'patient',
          libelle: 'Patient (dossier) — obligatoire pour laisser au crédit',
          type: TypeChamp.select,
          col: ColChamp.plein,
          sansPreselection: true,
          indicatif: 'Client libre (rendre seulement)',
          options: [for (final p in patients) OptionChamp('${p['id']}', '${p['nom']} ${p['prenom']} — ${p['code'] ?? ''}')]),
      const ChampDef(nom: 'montant', libelle: 'Montant du trop-perçu (FCFA)', type: TypeChamp.nombre, requis: true),
      const ChampDef(nom: 'motif', libelle: 'Motif (facultatif)', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
    ], {'choix': choixLaisserAuCredit});
    afficherModale<void>(ctx,
        titre: 'Traiter un trop-perçu',
        sousTitre: 'Un trop-perçu n’est pas un produit : rendu, il ne laisse aucune trace comptable ; laissé au crédit, il est dû au patient',
        corps: FormulaireSigh(controleur: form),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('credits:trop-percu:valider'),
                  libelle: 'Enregistrer',
                  icone: LucideIcons.save,
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) return;
                    final montant = n(num.tryParse('${v['montant']}'.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.')));
                    final rendre = '${v['choix']}' == choixRendre;
                    // RL-CL-06 (Direction, 06/12/2026) : sans dossier nominatif, aucun crédit patient : refus nommé, rien n'est écrit.
                    if (!rendre && '${v['patient'] ?? ''}'.isEmpty) {
                      final refus = refusCreditClientLibre(const {})!;
                      ToastsSigh.afficher(ctx, '${refus.code} : ${refus.motif}', type: TypeToast.erreur, detail: refus.geste, duree: const Duration(seconds: 10));
                      return;
                    }
                    final r = rendre
                        ? SessionCaissePoste.rendreTropPercu(c.magasin, role: c.role, montant: montant, maintenant: c.magasin.horloge(), motif: '${v['motif'] ?? ''}')
                        : SessionCaissePoste.conserverTropPercu(c.magasin, '${v['patient'] ?? ''}', role: c.role, montant: montant, maintenant: c.magasin.horloge(), motif: '${v['motif'] ?? ''}');
                    if (!r.ok) {
                      ToastsSigh.afficher(ctx, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 10));
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, rendre ? 'Trop-perçu de ${money(montant)} rendu (choix tracé).' : 'Trop-perçu de ${money(montant)} laissé au crédit du patient.', type: TypeToast.succes,
                        detail: rendre ? 'Aucun crédit, aucune écriture.' : 'Écriture équilibrée posée en brouillon : débit de la caisse, crédit du crédit patient.');
                  }),
            ]);
  }

  /// Le remboursement d'un crédit : un BON de retour sur l'un des avoirs du patient (le bon se valide, puis se paie à « Bons de retour et remboursements »).
  void _proposer(BuildContext ctx, ContexteEcran c, Map<String, Object?> l) {
    final avoirs = c.magasin.collection('avoirs').actives.where((a) => '${a['patientId']}' == '${l['patientId']}' && montantCreditDeLAvoir(a) > 0).toList();
    final tropPercus = c.magasin.collection(colMouvementsCaisse).actives.where((x) => x['sens'] == sensTropPercu && '${x['patientId']}' == '${l['patientId']}').toList();
    final form = ControleurFormulaire([
      ChampDef(
          nom: 'avoir',
          libelle: 'Source du crédit (avoir ou trop-perçu conservé)',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.plein,
          options: [
            for (final a in avoirs) OptionChamp('avoir:${a['id']}', 'Avoir ${a['reference']} — ${a['factureNumero']} — ${money(montantCreditDeLAvoir(a))}'),
            for (final x in tropPercus) OptionChamp('tp:${x['id']}', 'Trop-perçu ${x['numero']} — reçu ${x['factureNumero'] ?? '—'} — ${money(x['montant'])}'),
          ]),
      ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.select, requis: true, options: [for (final e in motifsRemboursement.entries) OptionChamp(e.key, e.value)]),
      const ChampDef(nom: 'montant', libelle: 'Montant à rembourser (FCFA)', type: TypeChamp.nombre, requis: true),
    ], {'montant': '${l['solde']}'});
    afficherModale<void>(ctx,
        titre: 'Proposer un remboursement du crédit',
        sousTitre: '${l['patient']} — solde ${money(l['solde'])}',
        corps: FormulaireSigh(controleur: form),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('credits:proposer:valider'),
                  libelle: 'Proposer le bon',
                  icone: LucideIcons.send,
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) return;
                    final source = '${v['avoir']}';
                    final montantBon = n(num.tryParse('${v['montant']}'.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.')));
                    final r = source.startsWith('tp:')
                        ? SessionCaissePoste.proposerBonCredit(c.magasin, source.substring(3), montant: montantBon, motifCode: '${v['motif']}', maintenant: c.magasin.horloge())
                        : SessionCaissePoste.proposerBon(c.magasin, source.replaceFirst('avoir:', ''), montant: montantBon, motifCode: '${v['motif']}', maintenant: c.magasin.horloge());
                    if (!r.ok) {
                      ToastsSigh.afficher(ctx, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 10));
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Bon ${r.fiche!['numero']} proposé : en attente de validation.', type: TypeToast.succes);
                  }),
            ]);
  }

  /// L'IMPUTATION du crédit sur une pièce du patient (la prochaine) : un versement « Crédit patient », sans mouvement d'espèces, dans la session ouverte.
  void _imputer(BuildContext ctx, ContexteEcran c, Map<String, Object?> l) {
    final factures = [
      for (final f in c.magasin.collection('factures').actives)
        if ('${f['patientId']}' == '${l['patientId']}' && f['type'] != 'Avoir' && n(f['reliquat']) > 0 && f['proforma'] != true) f
    ];
    if (factures.isEmpty) {
      ToastsSigh.afficher(ctx, 'Aucune pièce à régler pour ce patient.', type: TypeToast.info, detail: 'Le crédit s’imputera sur sa prochaine pièce, à l’encaissement (type de versement « Crédit patient »).');
      return;
    }
    final form = ControleurFormulaire([
      ChampDef(
          nom: 'facture',
          libelle: 'Pièce à régler',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.plein,
          options: [for (final f in factures) OptionChamp('${f['id']}', '${f['numero']} — reste ${money(f['reliquat'])}')]),
      const ChampDef(nom: 'montant', libelle: 'Montant imputé (FCFA)', type: TypeChamp.nombre, requis: true, aide: 'Au plus le solde du crédit et le reste de la pièce ; une prestation ne se règle qu’en entier.'),
    ], {'facture': '${factures.first['id']}', 'montant': '${[n(l['solde']), n(factures.first['reliquat'])].reduce((a, b) => a < b ? a : b)}'});
    afficherModale<void>(ctx,
        titre: 'Imputer le crédit sur une pièce',
        sousTitre: '${l['patient']} — solde ${money(l['solde'])}',
        corps: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const NoteSigh('Aucun mouvement d’espèces : le crédit patient (4191) est consommé et la créance sur le patient (411) est soldée ; le chiffre d’affaires n’est jamais touché. Sortie d’hospitalisation : seul le solde change, les signatures et le constat du gardien restent exigés.', ton: TonSigh.info),
          const SizedBox(height: 8),
          FormulaireSigh(controleur: form),
        ]),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('credits:imputer:valider'),
                  libelle: 'Imputer',
                  icone: LucideIcons.receipt,
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) return;
                    final montant = n(num.tryParse('${v['montant']}'.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.')));
                    try {
                      final r = encaisserFacture(c.magasin, '${v['facture']}',
                          montant: montant, versements: [VersementSaisi(montant: montant, type: codeTypeCreditPatient)], maintenant: c.aujourdhui);
                      c.magasin.journaliser('Imputation d’un crédit patient', 'M8', 'Crédit patient', '${l['patientCode'] ?? l['patientId']}', null, {'facture': '${v['facture']}', 'montant': montant});
                      fermer();
                      ToastsSigh.afficher(ctx, 'Crédit imputé : ${money(r.montantRegle)} sur la pièce.', type: TypeToast.succes, detail: 'Aucun mouvement d’espèces ; écriture équilibrée posée en brouillon.');
                    } on RefusCaisse catch (e) {
                      ToastsSigh.afficher(ctx, '${e.code} : ${e.motif}', type: TypeToast.erreur, duree: const Duration(seconds: 10));
                    }
                  }),
            ]);
  }
}
