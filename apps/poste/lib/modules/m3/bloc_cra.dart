import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m1/commun_m1.dart' show bandeauLectureSeule, imprimerM1;
import 'bloc_commun.dart';
import 'bloc_registre.dart';

/// `m3-cr-anesthesie` — « Comptes rendus d'anesthésie » : le déroulé anesthésique de l'intervention (technique, agents, incidents, réveil et décision
/// de sortie).
///
/// Le compte rendu d'anesthésie complète le compte rendu opératoire : deux pièces, deux responsabilités. Il couvre l'induction, l'entretien et le
/// RÉVEIL — la surveillance d'étage reste sur la fiche de surveillance (`m3-surveillance`). Un incident per-opératoire SE NOMME ; « aucun incident »
/// s'écrit aussi (un champ vide ne distingue pas l'absence d'incident de l'oubli).
class EcranCra extends StatelessWidget with EcranMaquette {
  const EcranCra({super.key});

  @override
  String get titre => 'Comptes rendus d’anesthésie';

  @override
  String get description =>
      'Le déroulé anesthésique de l’intervention : technique, agents, incidents, réveil et décision de sortie.';

  @override
  String get regle =>
      'Le compte rendu d’anesthésie complète le compte rendu opératoire : deux pièces, deux responsabilités. Il couvre l’induction, l’entretien et le réveil — la surveillance d’étage, elle, reste sur la fiche de surveillance (m3-surveillance). Un incident per-opératoire se nomme ; « aucun incident » s’écrit aussi.';

  static List<ChampDef> champs(Magasin m) => [
        ChampDef(
            nom: 'patientCode',
            libelle: 'Patient',
            type: TypeChamp.select,
            requis: true,
            options: optionsPatientsBloc(m)),
        const ChampDef(nom: 'dateOperation', libelle: 'Date de l’intervention', type: TypeChamp.date, requis: true),
        ChampDef(nom: 'croReference', libelle: 'Compte rendu opératoire lié', type: TypeChamp.select, options: [
          const OptionChamp('', '— aucun (acte sans CRO) —'),
          for (final c in m.collection('crOperatoires').actives)
            OptionChamp('${c['reference']}', '${c['reference']} — ${c['patient']}'),
        ]),
        ChampDef(
            nom: 'technique',
            libelle: 'Technique employée',
            type: TypeChamp.select,
            requis: true,
            options: [for (final x in blocTechniques) OptionChamp(x)]),
        const ChampDef(
            nom: 'agents',
            libelle: 'Agents et produits employés',
            type: TypeChamp.texteRiche, stockageTexte: true,
            lignes: 2,
            requis: true),
        champHeure('heureInduction', 'Heure d’induction', requis: true),
        champHeure('heureFin', 'Heure de fin d’anesthésie', requis: true),
        const ChampDef(
            nom: 'incidents',
            libelle: 'Incidents per-opératoires',
            type: TypeChamp.texteRiche, stockageTexte: true,
            lignes: 2,
            requis: true,
            aide: '« Aucun incident » s’écrit : un champ vide ne distingue pas l’absence d’incident de l’oubli.'),
        const ChampDef(
            nom: 'surveillancePerop',
            libelle: 'Surveillance per-opératoire (constantes, remplissage)',
            type: TypeChamp.texteRiche, stockageTexte: true,
            lignes: 3),
        champHeure('heureArriveeReveil', 'Arrivée en salle de réveil', requis: true),
        const ChampDef(
            nom: 'etatReveil', libelle: 'État au réveil', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, requis: true),
        ChampDef(
            nom: 'decisionSortie',
            libelle: 'Décision de sortie de salle de réveil',
            type: TypeChamp.select,
            requis: true,
            options: [for (final x in blocDecisionsReveil) OptionChamp(x)]),
        const ChampDef(nom: 'anesthesiste', libelle: 'Anesthésiste', requis: true),
        // LE SCORE D'ALDRETE (Direction, 07/12/2026) : cinq items cotés 0, 1 ou 2 ; la sortie de SSPI se VALIDE quand le total atteint le seuil (paramètre daté, à valider).
        const ChampDef.section('Salle de réveil — score d’Aldrete (0, 1 ou 2 par item)'),
        for (final it in blocItemsAldrete)
          ChampDef(nom: it.code, libelle: it.libelle, type: TypeChamp.select, options: const [OptionChamp('', '—'), OptionChamp('0', '0'), OptionChamp('1', '1'), OptionChamp('2', '2')]),
      ];

  /// Le seuil de sortie de SSPI EN VIGUEUR (paramètre daté `bloc.aldreteSeuilSortie`, valeur d'attente : proposition à valider).
  static int seuilAldrete(Magasin m, DateTime jour) => blocSeuilAldrete(reglageTexteA(m.collection(parCollectionParametres).toutes, cleSeuilAldreteSortie, iso(jour)));

  /// VALIDER LA SORTIE DE SSPI : refusée sans score complet ou sous le seuil (refus nommés de `blocValiderSortieSspi`).
  static void validerSortieSspi(BuildContext ctx, ContexteEcran c, Fiche r) {
    final seuil = seuilAldrete(c.magasin, c.aujourdhui);
    final v = blocValiderSortieSspi(r, seuil: seuil, agent: acteur(c).nom, maintenant: c.aujourdhui);
    if (v.refus != null) {
      ToastsSigh.afficher(ctx, v.refus!.motif, type: TypeToast.erreur, detail: '${v.refus!.geste} (${v.refus!.code})');
      return;
    }
    final annuler = c.magasin.collection('crAnesthesie').mettreAJour(r['id'], v.patch!);
    c.magasin.journaliser('Sortie de salle de réveil validée', 'M3', 'CRA', '${r['reference']}', null, {'aldrete': v.patch!['aldreteScore'], 'seuil': seuil});
    ToastsSigh.afficher(ctx, 'Sortie de SSPI validée : Aldrete ${v.patch!['aldreteScore']}/10.', type: TypeToast.succes, detail: '${r['reference']}', annuler: annuler);
  }

  static Fiche construire(ContexteEcran c, Map<String, Object?> v, Fiche? existante) =>
      blocConstruirePatientCode(v,
          patient: patientParCodeBloc(c.magasin, v['patientCode']),
          serieReference: existante == null ? 'bloc.cra' : null,
          toutes: c.magasin.collection('crAnesthesie').toutes);

  static String _ou(Object? v) => '${v ?? ''}'.isEmpty ? '—' : '$v';

  static Widget detail(BuildContext ctx, Fiche r) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DescListeSigh([
          ('Référence', r['reference']),
          ('Date', dateBloc(r['dateOperation'])),
          ('Patient', r['patient']),
          ('CRO lié', _ou(r['croReference'])),
          ('Technique', r['technique']),
          ('Induction', _ou(r['heureInduction'])),
          ('Fin', _ou(r['heureFin'])),
          ('Arrivée en réveil', _ou(r['heureArriveeReveil'])),
          ('Décision de sortie', r['decisionSortie']),
          ('Anesthésiste', r['anesthesiste']),
          ('Score d’Aldrete', blocScoreAldrete(r) == null ? 'non calculable (item manquant)' : '${blocScoreAldrete(r)}/10'),
          ('Sortie de SSPI', r['sortieSspiValidee'] == true ? 'Validée le ${dateBloc(r['sortieSspiLe'])} par ${r['sortieSspiPar'] ?? '—'}' : 'Non validée'),
        ]),
        sectionBloc('Agents et produits', texteBloc(_ou(r['agents']))),
        sectionBloc('Incidents per-opératoires', texteBloc(_ou(r['incidents']))),
        if ('${r['surveillancePerop'] ?? ''}'.isNotEmpty)
          sectionBloc('Surveillance per-opératoire', texteBloc('${r['surveillancePerop']}')),
        sectionBloc('État au réveil', texteBloc(_ou(r['etatReveil']))),
      ]);

  static void imprimer(BuildContext ctx, Fiche r) => imprimerM1(ctx,
      titre: 'COMPTE RENDU D’ANESTHÉSIE',
      sousTitre: '${r['reference']} — ${r['patient']}',
      cartouche: [
        ('Patient', '${r['patient']}'),
        ('Dossier', _ou(r['patientCode'])),
        ('Date de l’intervention', dateBloc(r['dateOperation'])),
        ('CRO lié', _ou(r['croReference'])),
        ('Technique', '${r['technique']}'),
        ('Induction — fin', '${_ou(r['heureInduction'])} — ${_ou(r['heureFin'])}'),
      ],
      blocs: [
        // Les rubriques rédigées (éditeur riche, 25/11/2026) s'impriment avec leur mise en forme ; une fiche d'avant garde son texte brut.
        const BlocTexte('Agents et produits :', gras: true),
        blocTexteOuRiche(r, 'agents'),
        const BlocTexte('Incidents per-opératoires :', gras: true),
        blocTexteOuRiche(r, 'incidents'),
        if ('${r['surveillancePerop'] ?? ''}'.isNotEmpty)
          ...[const BlocTexte('Surveillance per-opératoire :', gras: true), blocTexteOuRiche(r, 'surveillancePerop')],
        BlocTexte('Arrivée en salle de réveil : ${_ou(r['heureArriveeReveil'])}'),
        const BlocTexte('État au réveil :', gras: true),
        blocTexteOuRiche(r, 'etatReveil'),
        BlocTexte('Décision de sortie : ${r['decisionSortie']}', gras: true),
        BlocTexte('Score d’Aldrete : ${blocScoreAldrete(r) == null ? 'non calculable' : '${blocScoreAldrete(r)}/10'}'
            '${r['sortieSspiValidee'] == true ? ' — sortie de SSPI validée par ${r['sortieSspiPar'] ?? '—'}' : ''}'),
      ],
      signatures: [
        Signature('L’anesthésiste', nom: '${r['anesthesiste']}'),
        const Signature('L’opérateur', mention: 'Pour information'),
      ]);

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('crAnesthesie');
    return ListenableBuilder(
      listenable: col,
      builder: (context, _) {
        final k = blocKpisCra(col.actives);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          bandeauLectureSeule(c),
          kpisBloc([
            KpiSigh(libelle: 'Comptes rendus', valeur: nombre(k.total), icone: LucideIcons.syringe),
            KpiSigh(
                libelle: 'Avec incident nommé',
                valeur: nombre(k.incidents),
                icone: LucideIcons.triangleAlert,
                ton: k.incidents > 0 ? TonSigh.attention : TonSigh.neutre),
            KpiSigh(
                libelle: 'Surveillances prolongées',
                valeur: nombre(k.prolonges),
                icone: LucideIcons.clock,
                ton: TonSigh.info),
            KpiSigh(
                libelle: 'CRO liés', valeur: nombre(k.cro), icone: LucideIcons.scissors, ton: TonSigh.neutre),
          ]),
          RegistreBloc(
            collection: col,
            entite: 'Compte rendu d’anesthésie',
            prefixeId: 'CRA',
            libelleNouveau: 'Nouveau compte rendu',
            titreNouveau: 'Compte rendu d’anesthésie',
            messageVide: 'Aucun compte rendu d’anesthésie enregistré.',
            lignes: (a) => trierPar([...a], (r) => r['dateOperation']).reversed.toList(),
            champs: (c, _) => champs(c.magasin),
            transformer: construire,
            // Une feuille dont la sortie de SSPI est validée est verrouillée.
            modifiablePour: (r) => r['sortieSspiValidee'] != true,
            detail: detail,
            actionsSup: (ctx, r) => [
              BoutonIcone(
                  icone: LucideIcons.printer,
                  libelle: 'Imprimer le compte rendu',
                  onPressed: () => imprimer(ctx, r)),
              if (c.droit.editer && r['sortieSspiValidee'] != true)
                BoutonIcone(key: Key('cra:sspi:${r['id']}'), icone: LucideIcons.logOut, libelle: 'Valider la sortie de SSPI (Aldrete)', onPressed: () => validerSortieSspi(ctx, c, r)),
            ],
            colonnes: [
              const ColonneTableau(cle: 'reference', libelle: 'Référence'),
              ColonneTableau(
                  cle: 'dateOperation',
                  libelle: 'Date',
                  texte: (r) => dateBloc(r['dateOperation']),
                  valeur: (r) => '${r['dateOperation'] ?? ''}'),
              const ColonneTableau(cle: 'patient', libelle: 'Patient'),
              const ColonneTableau(cle: 'technique', libelle: 'Technique'),
              ColonneTableau(
                  cle: 'incidents',
                  libelle: 'Incidents',
                  texte: (r) => blocIncidentNomme(r['incidents']) ? 'Incident nommé' : 'Aucun',
                  rendu: (_, r) => blocIncidentNomme(r['incidents'])
                      ? const BadgeSigh('Incident nommé', ton: TonSigh.attention)
                      : const Text('Aucun',
                          style: TextStyle(color: JetonsShell.slate400, fontSize: 12, height: 16 / 12))),
              const ColonneTableau(cle: 'decisionSortie', libelle: 'Sortie de réveil'),
              const ColonneTableau(cle: 'anesthesiste', libelle: 'Anesthésiste'),
            ],
          ),
        ]);
      },
    );
  }
}
