import 'dart:convert' show utf8;

import 'package:file_selector/file_selector.dart' as fs;
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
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

  /// Le LIBELLÉ est « Rapprochement Paiements » (06/12/2026) : l'écran croise aussi le relevé du TPE et les espèces. L'identifiant technique `m8-rapprochement-mm` ne change pas.
  @override
  String get titre => 'Rapprochement Paiements';

  @override
  String get description => 'Confronter les versements saisis à la caisse (Mobile Money, TPE) au relevé de l’opérateur ou de la banque, par référence, montant et date ; espèces comptées contre bordereaux de versement.';

  /// Le choix du fichier CSV d'un relevé : INJECTABLE (aucun test ne dépend d'une fenêtre système). Rend son contenu, ou `null` si l'agent annule.
  static Future<String?> Function() choisirReleve = () async {
    final f = await fs.openFile(acceptedTypeGroups: [const fs.XTypeGroup(label: 'Relevé (CSV, texte)', extensions: ['csv', 'txt'])]);
    return f == null ? null : utf8.decode(await f.readAsBytes(), allowMalformed: true);
  };

  @override
  String get regle =>
      'Un versement Mobile Money est rapproché quand la référence ET le montant du relevé de l’opérateur concordent avec ceux du versement : il porte alors la date et l’auteur du rapprochement. Un écart n’écrit rien et se nomme (référence inconnue, montant différent, doublon). Le rapprochement est réservé (comptable, Direction, administrateur) ; il ne modifie jamais le versement. Un relevé CSV (opérateur ou TPE) se croise aussi par référence, montant et date : les anomalies se nomment dans les deux sens et le procès-verbal s’imprime.';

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

  // --- L'IMPORT D'UN RELEVÉ CSV (opérateur ou TPE), colonnes CHOISIES par l'utilisateur -------------------------------------------------------------
  ControleurFormulaire? _imp;
  ResultatRapprochementPaiements? _croisement;
  String _croisementLibelle = '';

  ControleurFormulaire _formImport(ContexteEcran c) => _imp ??= ControleurFormulaire([
        ChampDef(nom: 'type', libelle: 'Mode à rapprocher', type: TypeChamp.select, sansPreselection: true, col: ColChamp.tiers, indicatif: 'Tous les modes hors espèces', options: [
          for (final t in typesVersementEnService(c.magasin.collection(colTypesVersement).toutes))
            if (!codesTypesEspeces(c.magasin.collection(colTypesVersement).toutes).contains(t.code)) OptionChamp(t.code, t.libelle)
        ]),
        // L'opérateur du relevé (MTN, Moov, Celtiis… : les modalités que les versements portent), pour ne confronter au relevé que SES transactions.
        ChampDef(nom: 'operateur', libelle: 'Opérateur', type: TypeChamp.select, sansPreselection: true, col: ColChamp.tiers, indicatif: 'Tous les opérateurs', options: [
          for (final o in {for (final v in c.magasin.collection(colVersements).toutes) '${v['modaliteLibelle'] ?? ''}'}.where((o) => o.isNotEmpty).toList()..sort()) OptionChamp(o)
        ]),
        const ChampDef(nom: 'du', libelle: 'Versements du', type: TypeChamp.date, col: ColChamp.sixieme),
        const ChampDef(nom: 'au', libelle: 'au', type: TypeChamp.date, col: ColChamp.sixieme),
        const ChampDef(
            nom: 'csv',
            libelle: 'Relevé CSV (collé, ou chargé d’un fichier)',
            type: TypeChamp.textarea,
            lignes: 6,
            col: ColChamp.plein,
            aide: 'Une ligne par transaction. Les colonnes se choisissent ci-dessous par leur rang.'),
        const ChampDef(nom: 'separateur', libelle: 'Séparateur', type: TypeChamp.select, col: ColChamp.sixieme, options: [OptionChamp(';', 'Point-virgule'), OptionChamp(',', 'Virgule'), OptionChamp('\t', 'Tabulation')]),
        const ChampDef(nom: 'colReference', libelle: 'Colonne de la référence (rang)', type: TypeChamp.nombre, requis: true, col: ColChamp.sixieme),
        const ChampDef(nom: 'colMontant', libelle: 'Colonne du montant (rang)', type: TypeChamp.nombre, requis: true, col: ColChamp.sixieme),
        const ChampDef(nom: 'colDate', libelle: 'Colonne de la date (rang ; vide : sans date)', type: TypeChamp.nombre, col: ColChamp.sixieme),
        const ChampDef(nom: 'tolerance', libelle: 'Écart de date admis (jours)', type: TypeChamp.nombre, col: ColChamp.sixieme),
        const ChampDef(nom: 'entete', libelle: 'La première ligne porte les intitulés', type: TypeChamp.case_, col: ColChamp.sixieme),
      ], {
        'du': iso(c.aujourdhui),
        'au': iso(c.aujourdhui),
        'csv': '',
        'separateur': ';',
        'colReference': '1',
        'colMontant': '2',
        'colDate': '',
        'tolerance': '0',
        'entete': true,
      })
        ..addListener(() => setState(() {}));

  int _rang(Object? v) => int.tryParse('${v ?? ''}'.trim()) ?? 0;

  List<Map<String, Object?>> _versementsDuCroisement(ContexteEcran c) {
    final f = _formImport(c);
    return versementsARapprocherPaiements(c.magasin.collection(colVersements).toutes,
        typesFiches: c.magasin.collection(colTypesVersement).toutes, type: '${f['type'] ?? ''}', modalite: '${f['operateur'] ?? ''}', du: '${f['du'] ?? ''}'.trim(), au: '${f['au'] ?? ''}'.trim());
  }

  void _croiser(ContexteEcran c) {
    final f = _formImport(c);
    final sep = '${f['separateur'] ?? ';'}';
    if (_rang(f['colReference']) < 1 || _rang(f['colMontant']) < 1) {
      ToastsSigh.afficher(context, 'Choisir la colonne de la référence et celle du montant.', type: TypeToast.erreur, detail: 'Leur rang dans le relevé, à partir de 1.');
      return;
    }
    final releve = lireReleveCsv('${f['csv'] ?? ''}', separateur: sep, colReference: _rang(f['colReference']), colMontant: _rang(f['colMontant']), colDate: _rang(f['colDate']), entete: f['entete'] == true);
    if (releve.isEmpty) {
      ToastsSigh.afficher(context, 'Aucune ligne lue : coller le relevé ou charger son fichier.', type: TypeToast.erreur);
      return;
    }
    final r = rapprocherPaiements(releve: releve, versements: _versementsDuCroisement(c), toleranceJours: _rang(f['tolerance']));
    setState(() {
      _croisement = r;
      _croisementLibelle =
          '${'${f['type'] ?? ''}'.isEmpty ? 'Tous les modes hors espèces' : libelleDeType(c.magasin.collection(colTypesVersement).toutes, f['type'])}${'${f['operateur'] ?? ''}'.isEmpty ? '' : ' ${f['operateur']}'} — ${dateDe(f['du'])} au ${dateDe(f['au'])}';
    });
    // RG-12 : le croisement est tracé (combien de lignes, combien d'anomalies) ; il n'écrit rien d'autre.
    c.magasin.journaliser('Rapprochement des paiements (croisement d’un relevé)', 'M8', 'Relevé', _croisementLibelle, null,
        {'lignes': releve.length, 'concordants': r.concordants.length, 'anomaliesReleve': r.anomaliesReleve.length, 'anomaliesJournal': r.anomaliesJournal.length});
    ToastsSigh.afficher(context, '${nombre(r.concordants.length)} concordance(s), ${nombre(r.anomaliesReleve.length + r.anomaliesJournal.length)} anomalie(s).',
        type: r.juste ? TypeToast.succes : TypeToast.attention);
  }

  /// Marque « rapprochés » les versements MOBILE MONEY concordants, par le moteur existant ([rapprocherMobileMoney] : geste réservé, journal). Le journal des
  /// rapprochements ne connaît que le Mobile Money : un versement TPE concordant est constaté au procès-verbal, il n'est pas marqué.
  void _marquerConcordants(ContexteEcran c) {
    final r = _croisement;
    if (r == null) return;
    final mm = [
      for (final x in r.concordants)
        if ('${x.versement['type']}' == codeTypeMobileMoney) LigneReleve(reference: x.ligne.reference, montant: x.ligne.montant, numeroLigne: x.ligne.numeroLigne)
    ];
    final res = rapprocherMobileMoney(
        releve: mm,
        versements: c.magasin.collection(colVersements).toutes,
        rapprochements: c.magasin.collection(colRapprochementsVersement).toutes,
        gestes: gestesEcran(c),
        role: c.role,
        auteur: acteur(c).nom,
        maintenant: c.magasin.horloge().toIso8601String());
    for (final fiche in res.fiches) {
      c.magasin.collection(colRapprochementsVersement).inserer(fiche, prefixe: 'RMM');
      c.magasin.journaliser('Rapprochement Mobile Money', 'M8', 'Versement', '${fiche['versementNumero'] ?? fiche['versementId']}', null,
          {'reference': fiche['reference'], 'montant': fiche['montant'], 'auteur': fiche['auteur'], 'role': fiche['role']});
    }
    ToastsSigh.afficher(context, '${nombre(res.fiches.length)} versement(s) Mobile Money marqué(s) rapproché(s).',
        type: res.fiches.isEmpty ? TypeToast.info : TypeToast.succes, detail: res.nombreEcarts > 0 ? '${res.nombreEcarts} déjà rapproché(s) ou refusé(s).' : null);
  }

  /// LE PROCÈS-VERBAL DE RAPPROCHEMENT : le croisement du relevé (concordances, anomalies des deux sens) et le bloc espèces, à signer.
  void _pv(ContexteEcran c) {
    final r = _croisement;
    final f = _formImport(c);
    final e = rapprochementEspeces(sessions: c.magasin.collection(colSessionsCaisse).toutes, mouvements: c.magasin.collection(colMouvementsCaisse).toutes, du: '${f['du'] ?? ''}'.trim(), au: '${f['au'] ?? ''}'.trim());
    TableauEtat anomalies(List<AnomalieRapprochement> l) => TableauEtat(colonnes: [
          ColonneEtat(libelle: 'Anomalie', valeur: (x) => x['code']),
          ColonneEtat(libelle: 'Constat', valeur: (x) => x['motif']),
          ColonneEtat(libelle: 'À faire', valeur: (x) => x['geste']),
        ], lignes: [
          for (final a in l) {'code': a.code, 'motif': a.motif, 'geste': a.geste}
        ]);
    afficherApercu(
        context,
        PieceA4(
          titre: 'Procès-verbal de rapprochement des paiements',
          sousTitre: r == null ? 'Espèces — ${dateDe(f['du'])} au ${dateDe(f['au'])}' : _croisementLibelle,
          reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
          utilisateur: acteur(c).nom,
          edite: c.aujourdhui,
          cartouche: [
            ('Période', '${dateDe(f['du'])} au ${dateDe(f['au'])}'),
            if (r != null) ...[
              ('Total du relevé', money(r.totalReleve)),
              ('Total des versements', money(r.totalJournal)),
              ('Écart', money(r.ecart)),
              ('Concordances', nombre(r.concordants.length)),
              ('Anomalies', nombre(r.anomaliesReleve.length + r.anomaliesJournal.length)),
            ],
          ],
          blocs: [
            if (r != null) ...[
              BlocTableau(
                  TableauEtat(colonnes: [
                    ColonneEtat(libelle: 'Référence', valeur: (x) => x['reference']),
                    ColonneEtat(libelle: 'Versement', valeur: (x) => x['numero']),
                    ColonneEtat(libelle: 'Date', valeur: (x) => x['date']),
                    ColonneEtat(libelle: 'Montant', valeur: (x) => m(x['montant']), droite: true, somme: (x) => n(x['montant'])),
                  ], lignes: [
                    for (final x in r.concordants) {'reference': x.ligne.reference, 'numero': x.versement['numero'], 'date': dateDe(x.versement['date']), 'montant': x.ligne.montant}
                  ]),
                  titre: 'Transactions concordantes (référence, montant${r.concordants.any((x) => x.ligne.date.isNotEmpty) ? ', date' : ''})'),
              if (r.anomaliesReleve.isNotEmpty) BlocTableau(anomalies(r.anomaliesReleve), titre: 'Au relevé, non confirmé par le journal de caisse', alerte: true),
              if (r.anomaliesJournal.isNotEmpty) BlocTableau(anomalies(r.anomaliesJournal), titre: 'Au journal de caisse, absent du relevé', alerte: true),
              if (r.juste) const BlocTexte('Aucune anomalie : le relevé et le journal de caisse concordent.', gras: true),
            ],
            BlocTableau(
                TableauEtat(colonnes: [
                  ColonneEtat(libelle: 'Espèces', valeur: (x) => x['k']),
                  ColonneEtat(libelle: 'Montant', valeur: (x) => x['v'], droite: true),
                ], lignes: _rubriquesEspeces(e)),
                titre: 'Espèces : billetage des clôtures et bordereaux de versement'),
            if (e.sessionsOuvertes > 0) BlocTexte('${nombre(e.sessionsOuvertes)} session(s) encore ouverte(s) sur la période : leur tiroir n’est pas compté, il n’entre pas dans ce bloc.', italique: true),
          ],
          signatures: [
            Signature('Le Comptable', nom: acteur(c).nom, qualite: PaiQualite.comptable),
            const Signature('La Direction', qualite: PaiQualite.daf),
          ],
        ));
  }

  static List<Map<String, Object?>> _rubriquesEspeces(({num compte, num ouvertures, num bordereaux, num generees, num resteAVerser, int sessionsCloses, int sessionsOuvertes}) e) => [
        {'k': 'Espèces comptées aux clôtures (${nombre(e.sessionsCloses)} session(s) close(s))', 'v': m(e.compte)},
        {'k': 'Fonds de caisse à l’ouverture de ces sessions', 'v': m(e.ouvertures)},
        {'k': 'Bordereaux de versement (remises en banque, versements au coffre)', 'v': m(e.bordereaux)},
        {'k': 'Espèces générées par la période (compté + bordereaux − ouvertures)', 'v': m(e.generees)},
        {'k': 'RESTE À VERSER (au-delà des fonds d’ouverture)', 'v': m(e.resteAVerser)},
      ];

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
        listenable: Listenable.merge([vers, rap, c.magasin.collection(colSessionsCaisse), c.magasin.collection(colMouvementsCaisse)]),
        builder: (context, _) {
          final peut = gestesEcran(c).peut(c.role, gesteRapprocherMobileMoney);
          final aRapprocher = versementsARapprocher(vers.toutes, rap.toutes);
          final montant = aRapprocher.fold<num>(0, (a, v) => a + n(v['montant']));
          final faits = rap.actives;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!peut) ...[
              const NoteSigh('Lecture seule : rapprocher les paiements est le geste réservé « Rapprocher le Mobile Money » (comptable, Direction et administrateur d’origine).',
                  key: Key('rapprochement:lecture-seule'), icone: LucideIcons.lock),
              const SizedBox(height: 12),
            ],
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'À rapprocher', valeur: nombre(aRapprocher.length), icone: LucideIcons.hourglass, ton: aRapprocher.isEmpty ? TonSigh.succes : TonSigh.attention, indice: money(montant)),
              KpiSigh(libelle: 'Rapprochés', valeur: nombre(faits.length), icone: LucideIcons.circleCheck, ton: TonSigh.succes),
              // Indicateurs du 11/12/2026 (`kpi_ecrans.dart` du domaine) : les écarts NOMMÉS (refus avec code) du dernier relevé croisé, « — » tant qu'aucun relevé n'est lancé ;
              // le montant des versements rapprochés, « — » sans rapprochement.
              KpiSigh(
                  libelle: 'Écarts nommés',
                  valeur: kpiTexteNombre(kpiNombre([for (final i in _issues) {'code': i.refus?.code}], champ: 'code', nonVide: true)),
                  icone: LucideIcons.triangleAlert,
                  ton: TonSigh.attention,
                  indice: 'dernier relevé lancé'),
              KpiSigh(libelle: 'Montant rapproché', valeur: kpiTexteMontant(kpiSomme(faits, champMontant: 'montant')), icone: LucideIcons.scale, ton: TonSigh.navy),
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
            // --- CROISEMENT D'UN RELEVÉ CSV : opérateur Mobile Money ou banque du TPE (06/12/2026) --------------------------------------------------
            if (peut) ...[
              CarteSigh(
                  key: const Key('rapprochement:import'),
                  titre: 'Importer un relevé (CSV) : opérateur ou TPE',
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    FormulaireSigh(controleur: _formImport(c)),
                    const SizedBox(height: 6),
                    () {
                      final f = _formImport(c);
                      final e = entetesReleveCsv('${f['csv'] ?? ''}', separateur: '${f['separateur'] ?? ';'}');
                      return Text(
                          e.isEmpty
                              ? 'Colonnes lues : aucune (relevé vide).'
                              : 'Colonnes lues : ${[for (final (i, x) in e.indexed) '${i + 1} = ${x.isEmpty ? '(vide)' : x}'].join(' · ')} — ${nombre(_versementsDuCroisement(c).length)} versement(s) à confirmer sur la période.',
                          key: const Key('rapprochement:colonnes'),
                          style: const TextStyle(fontSize: 13, color: JetonsShell.slate600));
                    }(),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      BoutonSigh(
                          key: const Key('rapprochement:charger'),
                          libelle: 'Charger un fichier CSV',
                          icone: LucideIcons.fileUp,
                          variante: VarianteBouton.secondaire,
                          onPressed: () async {
                            final texte = await EcranRapprochementMobileMoney.choisirReleve();
                            if (texte != null && mounted) _formImport(c).poser('csv', texte);
                          }),
                      BoutonSigh(key: const Key('rapprochement:croiser'), libelle: 'Croiser avec le journal de caisse', icone: LucideIcons.gitCompareArrows, onPressed: () => _croiser(c)),
                    ]),
                  ])),
              const SizedBox(height: 16),
            ],
            if (_croisement != null) ...[
              CarteSigh(
                  key: const Key('rapprochement:croisement'),
                  titre: 'Résultat du croisement — $_croisementLibelle',
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                        'Relevé ${money(_croisement!.totalReleve)} ; versements ${money(_croisement!.totalJournal)} ; écart ${money(_croisement!.ecart)} — ${nombre(_croisement!.concordants.length)} concordance(s).',
                        key: const Key('rapprochement:croisement:totaux'),
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: JetonsShell.slate800)),
                    const SizedBox(height: 8),
                    if (_croisement!.juste) const NoteSigh('Aucune anomalie : le relevé et le journal de caisse concordent.', ton: TonSigh.succes, icone: LucideIcons.circleCheck),
                    if (_croisement!.anomaliesReleve.isNotEmpty) ...[
                      const Text('AU RELEVÉ, NON CONFIRMÉ PAR LE JOURNAL DE CAISSE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: JetonsShell.slate500, letterSpacing: 0.6)),
                      for (final (i, a) in _croisement!.anomaliesReleve.indexed)
                        Padding(
                            key: Key('rapprochement:anomalie-releve:$i'),
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Text('${a.code} : ${a.motif} (geste : ${a.geste})', style: const TextStyle(fontSize: 14, color: JetonsShell.slate800))),
                      const SizedBox(height: 8),
                    ],
                    if (_croisement!.anomaliesJournal.isNotEmpty) ...[
                      const Text('AU JOURNAL DE CAISSE, ABSENT DU RELEVÉ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: JetonsShell.slate500, letterSpacing: 0.6)),
                      for (final (i, a) in _croisement!.anomaliesJournal.indexed)
                        Padding(
                            key: Key('rapprochement:anomalie-journal:$i'),
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Text('${a.code} : ${a.motif} (geste : ${a.geste})', style: const TextStyle(fontSize: 14, color: JetonsShell.slate800))),
                      const SizedBox(height: 8),
                    ],
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (peut && _croisement!.concordants.any((x) => '${x.versement['type']}' == codeTypeMobileMoney))
                        BoutonSigh(
                            key: const Key('rapprochement:marquer'),
                            libelle: 'Marquer rapprochés les Mobile Money concordants',
                            icone: LucideIcons.clipboardCheck,
                            variante: VarianteBouton.secondaire,
                            onPressed: () => _marquerConcordants(c)),
                    ]),
                  ])),
              const SizedBox(height: 16),
            ],
            // --- BLOC ESPÈCES : billetage de clôture contre bordereaux de versement -----------------------------------------------------------------
            () {
              final f = _formImport(c);
              final e = rapprochementEspeces(
                  sessions: c.magasin.collection(colSessionsCaisse).toutes, mouvements: c.magasin.collection(colMouvementsCaisse).toutes, du: '${f['du'] ?? ''}'.trim(), au: '${f['au'] ?? ''}'.trim());
              return CarteSigh(
                  key: const Key('rapprochement:especes'),
                  titre: 'Espèces du ${dateDe(f['du'])} au ${dateDe(f['au'])} : billetage des clôtures et bordereaux de versement',
                  sansRemplissage: true,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    MiniTableauSigh(colonnes: [
                      ColonneMini('Rubrique', (r) => '${r['k']}'),
                      ColonneMini('Montant', (r) => '${r['v']}', droite: true),
                    ], lignes: _rubriquesEspeces(e)),
                    if (e.sessionsOuvertes > 0)
                      Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text('${nombre(e.sessionsOuvertes)} session(s) encore ouverte(s) : leur tiroir n’est pas compté.', style: const TextStyle(fontSize: 13, color: JetonsShell.slate600))),
                    Padding(
                        padding: const EdgeInsets.all(12),
                        child: Align(
                            alignment: Alignment.centerLeft,
                            child: BoutonSigh(key: const Key('rapprochement:pv'), libelle: 'Éditer le procès-verbal de rapprochement', icone: LucideIcons.printer, variante: VarianteBouton.secondaire, onPressed: () => _pv(c)))),
                  ]));
            }(),
            const SizedBox(height: 16),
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
