import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'commun.dart';

/// `m8-rapprochement-mm` — « Rapprochement Mobile Money » (Direction de Baguidi, 23/11/2026) : la liste des versements Mobile Money PAS ENCORE rapprochés ; le comptable saisit ou colle le relevé
/// de l'opérateur (une ligne par transaction : référence ; montant). Un versement dont la référence ET le montant concordent passe « rapproché » (date, auteur, journal). Un écart (référence
/// inconnue, montant différent, doublon…) est affiché avec son refus NOMMÉ (code, motif, geste) et n'écrit rien.
///
/// Le geste est RÉSERVÉ (`rapprocher_mobile_money` : comptable, DAF, administrateur d'origine ; une fiche de rôle accorde ou retire) : sans lui, la saisie du relevé est ABSENTE (jamais grisée) et
/// l'écran se lit seulement. Aucune lecture d'une API d'opérateur : le relevé est saisi ou collé. Les règles sont celles du domaine ([rapprocherMobileMoney]).
class EcranRapprochementMobileMoney extends StatefulWidget with EcranMaquette {
  const EcranRapprochementMobileMoney({super.key});

  @override
  String get titre => 'Rapprochement Mobile Money';

  @override
  String get description => 'Confronter les versements Mobile Money saisis à la caisse au relevé de l’opérateur, par référence et par montant.';

  @override
  String get regle =>
      'Un versement Mobile Money est rapproché quand la référence ET le montant du relevé de l’opérateur concordent avec ceux du versement : il porte alors la date et l’auteur du rapprochement. Un écart n’écrit rien et se nomme (référence inconnue, montant différent, doublon). Le rapprochement est réservé (comptable, Directrice Administrative, administrateur) ; il ne modifie jamais le versement.';

  @override
  State<EcranRapprochementMobileMoney> createState() => _RapprochementState();
}

class _RapprochementState extends State<EcranRapprochementMobileMoney> {
  late final ControleurFormulaire _f = ControleurFormulaire([
    const ChampDef(
        nom: 'releve',
        libelle: 'Relevé de l’opérateur (une ligne par transaction : référence ; montant)',
        type: TypeChamp.textarea,
        lignes: 6,
        col: ColChamp.plein,
        indicatif: 'MP2611.1234 ; 5000',
        aide: 'Saisi ou collé depuis le relevé : « référence ; montant » (point-virgule, tabulation ou espace). Montants entiers en francs CFA.'),
  ], {'releve': ''});

  List<IssueRapprochement> _issues = const [];
  bool _lance = false;

  void _lancer(ContexteEcran c) {
    final res = rapprocherMobileMoney(
        releve: lireReleve('${_f['releve']}'),
        versements: c.magasin.collection(colVersements).toutes,
        rapprochements: c.magasin.collection(colRapprochementsVersement).toutes,
        gestes: gestesEcran(c),
        role: c.role,
        auteur: acteur(c).nom,
        maintenant: c.magasin.horloge().toIso8601String());
    final col = c.magasin.collection(colRapprochementsVersement);
    for (final fiche in res.fiches) {
      col.inserer(fiche, prefixe: 'RMM');
      // RG-12 : une ligne de journal NOMMÉE (qui, quand, quel versement, quelle référence).
      c.magasin.journaliser('Rapprochement Mobile Money', 'M8', 'Versement', '${fiche['versementNumero'] ?? fiche['versementId']}', null,
          {'reference': fiche['reference'], 'montant': fiche['montant'], 'auteur': fiche['auteur'], 'role': fiche['role']});
    }
    setState(() {
      _issues = res.issues;
      _lance = true;
    });
    if (res.fiches.isNotEmpty) {
      ToastsSigh.afficher(context, '${res.nombreRapproches} versement(s) rapproché(s).', type: TypeToast.succes, detail: res.nombreEcarts > 0 ? '${res.nombreEcarts} écart(s) à examiner ci-dessous.' : null);
    } else if (res.issues.isNotEmpty) {
      ToastsSigh.afficher(context, 'Aucun rapprochement.', type: TypeToast.erreur, detail: '${res.nombreEcarts} écart(s) : voir le détail sous le relevé.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final vers = c.magasin.collection(colVersements);
    final rap = c.magasin.collection(colRapprochementsVersement);
    return ListenableBuilder(
        listenable: Listenable.merge([vers, rap]),
        builder: (context, _) {
          final peut = gestesEcran(c).peut(c.role, gesteRapprocherMobileMoney);
          final aRapprocher = versementsARapprocher(vers.toutes, rap.toutes);
          final montant = aRapprocher.fold<num>(0, (a, v) => a + n(v['montant']));
          final faits = rap.actives;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!peut) ...[
              const NoteSigh('Lecture seule : rapprocher le Mobile Money est le geste réservé « Rapprocher le Mobile Money » (comptable, Directrice Administrative et administrateur d’origine).',
                  key: Key('rapprochement:lecture-seule'), icone: LucideIcons.lock),
              const SizedBox(height: 12),
            ],
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'À rapprocher', valeur: nombre(aRapprocher.length), icone: LucideIcons.hourglass, ton: aRapprocher.isEmpty ? TonSigh.succes : TonSigh.attention, indice: money(montant)),
              KpiSigh(libelle: 'Rapprochés', valeur: nombre(faits.length), icone: LucideIcons.circleCheck, ton: TonSigh.succes),
            ]),
            const SizedBox(height: 16),
            if (peut) ...[
              CarteSigh(
                  titre: 'Relevé de l’opérateur',
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    FormulaireSigh(controleur: _f),
                    const SizedBox(height: 8),
                    Align(alignment: Alignment.centerLeft, child: BoutonSigh(key: const Key('rapprochement:lancer'), libelle: 'Rapprocher', icone: LucideIcons.clipboardCheck, onPressed: () => _lancer(c))),
                  ])),
              const SizedBox(height: 16),
            ],
            if (_lance) ...[
              CarteSigh(
                  titre: 'Résultat du relevé',
                  child: _issues.isEmpty
                      ? const Text('Aucune ligne lue : coller le relevé (une ligne par transaction).', key: Key('rapprochement:aucune-ligne'), style: TextStyle(fontSize: 14, color: JetonsShell.slate500))
                      : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          for (final (i, r) in _issues.indexed)
                            Padding(
                                key: Key('rapprochement:issue:$i'),
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: r.ok
                                    ? Text('Ligne ${r.ligne.numeroLigne} — « ${r.ligne.reference} » : rapproché (${money(r.ligne.montant)}).', style: const TextStyle(fontSize: 14, color: JetonsShell.slate800))
                                    : Text('Ligne ${r.ligne.numeroLigne} — ${r.refus!.code} : ${r.refus!.motif} (geste : ${r.refus!.geste})', style: const TextStyle(fontSize: 14, color: JetonsShell.slate800, fontWeight: FontWeight.w600))),
                        ])),
              const SizedBox(height: 16),
            ],
            TableauSigh(
              titre: 'Versements Mobile Money à rapprocher',
              lignes: aRapprocher,
              taillePage: 15,
              triInitial: 'date',
              sensInitial: 'desc',
              nomExport: 'versements-mobile-money-a-rapprocher',
              messageVide: 'Aucun versement Mobile Money à rapprocher.',
              selectionnable: false,
              colonnes: [
                ColonneTableau(cle: 'numero', libelle: 'Versement', sansCoupure: true),
                ColonneTableau(cle: 'date', libelle: 'Date', texte: (v) => '${v['date'] ?? ''}'),
                ColonneTableau(cle: 'factureNumero', libelle: 'Facture', sansCoupure: true),
                ColonneTableau(cle: 'modaliteLibelle', libelle: 'Opérateur', texte: (v) => '${v['modaliteLibelle'] ?? '—'}'),
                ColonneTableau(cle: 'reference', libelle: 'Référence', sansCoupure: true),
                ColonneTableau(cle: 'montant', libelle: 'Montant', droite: true, texte: (v) => m(v['montant']), valeurExport: (v) => n(v['montant'])),
              ],
            ),
            const SizedBox(height: 16),
            TableauSigh(
              titre: 'Versements rapprochés',
              lignes: faits,
              taillePage: 15,
              triInitial: 'dateHeure',
              sensInitial: 'desc',
              nomExport: 'versements-rapproches',
              messageVide: 'Aucun versement rapproché.',
              selectionnable: false,
              colonnes: [
                ColonneTableau(cle: 'versementNumero', libelle: 'Versement', sansCoupure: true),
                ColonneTableau(cle: 'operateur', libelle: 'Opérateur', texte: (v) => '${v['operateur'] ?? '—'}'),
                ColonneTableau(cle: 'reference', libelle: 'Référence', sansCoupure: true),
                ColonneTableau(cle: 'montant', libelle: 'Montant', droite: true, texte: (v) => m(v['montant']), valeurExport: (v) => n(v['montant'])),
                ColonneTableau(cle: 'date', libelle: 'Rapproché le', texte: (v) => '${v['date'] ?? ''}'),
                ColonneTableau(cle: 'auteur', libelle: 'Par', texte: (v) => '${v['auteur'] ?? '—'}'),
              ],
            ),
          ]);
        });
  }
}
