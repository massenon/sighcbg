import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m2/cs_modale.dart' show modaleFormulaire;
import '../pil/filtres_tableau_bord.dart';
import '../pil/liste_filtree.dart';
import 'mat_commun.dart';

/// MATERNITÉ › « SUIVI & SOINS » : deux écrans décidés le 08/12/2026 (nuit, A ter ; registre RD-A3-1 et RD-A3-2). Règles : `mat_salle_naissance.dart` du domaine.

/// La collection des saisies de vaccination du nouveau-né (registre propre ; la case cochée au registre des naissances reste lue).
const String colVaccinationsNouveauNe = 'vaccinationsNouveauNe';

/// Les cases du registre des naissances qu'une vaccination « faite » coche aussi (une seule vérité affichée partout).
// H5 (09/12/2026) : `collyre` est la case « Collyre » du registre des naissances (prophylaxie oculaire), reprise telle quelle.
const Set<String> _casesNaissance = {'vitK1', 'vpo0', 'bcg', 'hepB0', 'collyre'};

// =============================================================================================================================================
// 1. TABLEAU DE LA SALLE DE NAISSANCE (lecture seule)
// =============================================================================================================================================

class EcranSalleNaissance extends StatelessWidget with EcranMaquette {
  const EcranSalleNaissance({super.key});
  @override
  String get titre => 'Tableau de la salle de naissance';
  @override
  String get description => 'Femmes en travail : lit, dilatation, dernier contrôle du partogramme, temps écoulé, alertes.';
  @override
  String get regle =>
      'Lecture seule des partogrammes ouverts : aucune saisie ici. Alertes : ligne d’alerte ou d’action franchie, rythme cardiaque fœtal hors des bornes du partogramme, contrôle en retard (délai réglé, proposition à valider par la sage-femme responsable).';

  static List<Fiche> lignes(ContexteEcran c) {
    final m = c.magasin;
    final f = m.collection(parCollectionParametres).toutes;
    String? lire(String cle) => reglageTexteA(f, cle, iso(c.aujourdhui))?.toString();
    final s = matSeuilsDystocie(stagnation: lire(cleMatDystocieStagnationHeures), bcfMin: lire(cleMatDystocieBcfMin), bcfMax: lire(cleMatDystocieBcfMax), contractions: lire(cleMatDystocieContractionsMax));
    final t = matSalleNaissance(
        partogrammes: m.collection('partogrammes').actives,
        admissions: m.collection('admissions').actives,
        maintenant: c.aujourdhui,
        bcfMin: s.bcfMin,
        bcfMax: s.bcfMax,
        controleRetardMinutes: reglageEntierPoste(m, cleMatSalleControleRetardMinutes, c.aujourdhui));
    return [
      for (final x in t)
        {
          'id': x.partogrammeId,
          'reference': x.reference,
          'patient': x.patient,
          'patientCode': x.patientCode,
          'lit': x.lit.isEmpty ? '—' : x.lit,
          'debut': x.debut?.toIso8601String() ?? '',
          'dilatation': x.dilatation,
          'rcf': x.rcf,
          'ecoule': x.minutesEcoulees,
          'depuisControle': x.minutesDepuisControle,
          'alertes': x.alertes,
          'enAlerte': x.enAlerte ? 'oui' : 'non',
        }
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final retard = reglageEntierPoste(m, cleMatSalleControleRetardMinutes, c.aujourdhui);
    List<String> al(Fiche r) => [for (final x in (r['alertes'] as List? ?? const [])) '$x'];
    return ListeFiltreeSigh(
      nom: 'salle-naissance',
      titre: 'Tableau de la salle de naissance',
      ecoute: Listenable.merge([m.collection('partogrammes'), m.collection('admissions'), m.collection(parCollectionParametres)]),
      lignes: lignes,
      champDate: 'debut',
      axes: (c) {
        final l = lignes(c);
        return [
          tbChoix('alerte', 'Alerte', 'Toutes les alertes', [for (final a in matAlertesSalleNaissance) a.code], etiquette: matLibelleAlerteSalle),
          tbChoix('enAlerte', 'En alerte', 'Toutes', const ['oui', 'non'], etiquette: (v) => v == 'oui' ? 'En alerte' : 'Sans alerte'),
          tbChoix('lit', 'Lit ou salle', 'Tous les lits', [for (final r in l) '${r['lit']}']),
        ];
      },
      champsAxes: const ['enAlerte', 'lit'],
      retenir: (r, f) => f['alerte'].isEmpty || al(r).contains(f['alerte']),
      resume: (r) => '${r['lit']} — dilatation ${r['dilatation'] ?? '—'} cm — ${al(r).map(matLibelleAlerteSalle).join(', ')}',
      kpis: (rows) => [
        KpiSigh(libelle: 'Femmes en travail', valeur: nombre(rows.length), icone: LucideIcons.baby, ton: TonSigh.navy),
        KpiSigh(libelle: 'En alerte', valeur: nombre(rows.where((r) => al(r).isNotEmpty).length), icone: LucideIcons.triangleAlert, ton: TonSigh.danger),
        KpiSigh(libelle: 'Ligne d’action franchie', valeur: nombre(rows.where((r) => al(r).contains(matAlerteLigneAction)).length), icone: LucideIcons.activity, ton: TonSigh.danger),
        KpiSigh(libelle: 'Contrôles en retard', valeur: nombre(rows.where((r) => al(r).contains(matAlerteControleRetard)).length), icone: LucideIcons.clock, ton: TonSigh.attention),
      ],
      // L1 (Direction, 09/12/2026, complément) : la mention lit l'état de validation (adoptée, à contresigner, puis « Validé par … »). Bornes du RCF : celles du partogramme.
      avant: (ctx, _) => MentionAdoptee('Contrôle en retard après $retard min (bornes du RCF : celles du partogramme)', const [cleMatSalleControleRetardMinutes]),
      messageVide: 'Aucune femme en travail : aucun partogramme ouvert.',
      triInitial: 'debut',
      sensInitial: 'asc',
      colonnes: [
        ColonneTableau(cle: 'lit', libelle: 'Lit / salle'),
        ColonneTableau(cle: 'patient', libelle: 'Parturiente', texte: (r) => '${r['patient']} ${r['patientCode']}', rendu: (_, r) => matCelPatient('${r['patient']}', '${r['patientCode']}')),
        ColonneTableau(cle: 'dilatation', libelle: 'Dilatation (cm)', droite: true, texte: (r) => r['dilatation'] == null ? '—' : matTexteNombre(r['dilatation'])),
        ColonneTableau(cle: 'rcf', libelle: 'RCF (/min)', droite: true, texte: (r) => r['rcf'] == null ? '—' : matTexteNombre(r['rcf'])),
        ColonneTableau(cle: 'depuisControle', libelle: 'Dernier contrôle', droite: true, texte: (r) => 'il y a ${matDureeLisible(r['depuisControle'] as int?)}'),
        ColonneTableau(cle: 'ecoule', libelle: 'Temps écoulé', droite: true, texte: (r) => matDureeLisible(r['ecoule'] as int?)),
        ColonneTableau(
            cle: 'alertes',
            libelle: 'Alertes',
            triable: false,
            texte: (r) => al(r).map(matLibelleAlerteSalle).join(', '),
            rendu: (_, r) => al(r).isEmpty
                ? const BadgeSigh('Aucune', ton: TonSigh.succes)
                : Wrap(spacing: 4, runSpacing: 4, children: [
                    for (final a in al(r)) BadgeSigh(matLibelleAlerteSalle(a), ton: a == matAlerteControleRetard ? TonSigh.attention : TonSigh.danger)
                  ])),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(key: Key('salle:partogramme:${r['id']}'), icone: LucideIcons.chartLine, libelle: 'Ouvrir le partogramme',
            // Relecture des manuels (09/12/2026) : le partogramme s'ouvre SUR la parturiente de la ligne (passerelle des fiches, identifiant du partogramme).
            onPressed: () {
              CiblesFiches.deposer(CibleFiche(TypeFiche.patient, '${r['id']}', ecran: 'm4-partogramme'));
              c.aller('m4-partogramme');
            }),
      ],
    );
  }
}

// =============================================================================================================================================
// 2. VACCINATION DU NOUVEAU-NÉ
// =============================================================================================================================================

List<({String code, String libelle})> _vaccins() => matVaccinsNouveauNe(ListesReference.valeurs(cleMatVaccinsNouveauNe));

Future<void> saisirVaccinationNouveauNe(BuildContext ctx, ContexteEcran c, {Fiche? naissance, String? vaccin}) {
  final m = c.magasin;
  final bebes = [for (final n in m.collection('naissances').actives) if (matNouveauNeSuivi(n)) n];
  final vaccins = _vaccins();
  return modaleFormulaire(ctx,
      titre: 'Enregistrer une vaccination',
      sousTitre: naissance == null ? null : 'Nouveau-né de ${naissance['mere']} — ${matDateHeure(naissance['dateHeure'])}',
      champs: [
        if (naissance == null)
          ChampDef(nom: 'naissanceId', libelle: 'Nouveau-né', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [
            for (final n in bebes) OptionChamp('${n['id']}', 'Nouveau-né de ${n['mere']} ${n['mereCode'] ?? ''} — ${matDateHeure(n['dateHeure'])}')
          ]),
        ChampDef(nom: 'vaccin', libelle: 'Vaccin ou soin', type: TypeChamp.select, requis: true, options: [for (final v in vaccins) OptionChamp(v.code, v.libelle)]),
        ChampDef(nom: 'statut', libelle: 'Statut', type: TypeChamp.select, requis: true, options: [
          for (final s in matStatutsVaccinNn)
            if (s.code != matVaccinARenseigner) OptionChamp(s.code, s.libelle)
        ]),
        const ChampDef(nom: 'date', libelle: 'Date d’administration', type: TypeChamp.date, requisSi: _estFait),
        // LE LOT DU VACCIN (décision de l'utilisateur du 10/12/2026) : l'article choisi sort du stock par lot FEFO (RG-05, RG-03 : jamais négatif) et son numéro de lot est repris ;
        // sans article (vaccin hors stock), le numéro se saisit à la main.
        ChampDef(
            nom: 'produitId',
            libelle: 'Article du stock (déstockage FEFO)',
            type: TypeChamp.select,
            col: ColChamp.plein,
            condition: (controle: 'statut', quand: [matVaccinFait]),
            options: matOptionsArticlesSoin(m, RegExp(r'vacc|bcg|polio|vpo|h[ée]patite', caseSensitive: false)),
            aide: 'Choisi : une dose sort du lot qui périme le premier ; le numéro de lot est repris d’office. Stock insuffisant : rien ne sort, le refus le dit.'),
        const ChampDef(nom: 'lot', libelle: 'Numéro de lot', requisSi: _lotRequis, aide: 'Repris du stock quand un article est choisi.'),
        const ChampDef(nom: 'agent', libelle: 'Agent qui a administré', requis: true),
        const ChampDef(nom: 'motif', libelle: 'Motif (non fait ou reporté)', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein, condition: (controle: 'statut', quand: [matVaccinNonFait, matVaccinReporte])),
      ],
      initial: {'vaccin': vaccin ?? vaccins.firstOrNull?.code, 'statut': matVaccinFait, 'date': iso(c.aujourdhui), 'agent': acteur(c).nom},
      libelleOk: 'Enregistrer',
      valider: (v) {
        final n = naissance ?? m.collection('naissances').parId(v['naissanceId']);
        if (n == null) return 'NAISSANCE_REQUISE : aucun nouveau-né choisi. Choisir le nouveau-né.';
        final statut = '${v['statut'] ?? ''}';
        final refus = matRefusSaisieVaccinNn(
            // Avec un article du stock, le lot vient de la sortie FEFO (contrôlée plus bas) : la règle du lot obligatoire porte alors sur elle.
            statut: statut, date: '${v['date'] ?? ''}', lot: '${v['produitId'] ?? ''}'.isNotEmpty ? 'FEFO' : '${v['lot'] ?? ''}', motif: '${v['motif'] ?? ''}', jour: iso(c.aujourdhui), naissance: '${n['dateHeure'] ?? ''}');
        if (refus != null) return '${refus.code} : ${refus.motif} ${refus.geste}';
        final code = '${v['vaccin']}';
        // La saisie qui coche la case du registre des naissances le retient (`casePosee`) : l'archiver décoche la case avec elle.
        final pose = statut == matVaccinFait && _casesNaissance.contains(code) && n[code] != true;
        // Le déstockage FEFO (10/12/2026) : AVANT l'écriture de la vaccination ; un refus (stock insuffisant, article inconnu) n'écrit rien.
        final produit = statut == matVaccinFait ? '${v['produitId'] ?? ''}' : '';
        var lot = '${v['lot'] ?? ''}'.trim();
        List<String> mouvements = const [];
        if (produit.isNotEmpty) {
          final s = matSortieStockSoin(c,
              produitId: produit,
              destination: 'Nouveau-né de ${n['mere'] ?? ''}',
              justificatif: 'Vaccination du nouveau-né ${n['reference'] ?? n['id']}',
              circuit: 'soins_maternite',
              libelle: 'Vaccination du nouveau-né');
          if (s.refus != null) return s.refus;
          if (s.lots != null) {
            lot = s.lots!;
          } else if (lot.isEmpty) {
            s.annuler?.call();
            return 'LOT_REQUIS : l’article choisi n’a aucun lot suivi en stock : saisir le numéro de lot porté par le flacon.';
          }
          mouvements = s.mouvements;
        }
        m.collection(colVaccinationsNouveauNe).inserer({
          'naissanceId': n['id'],
          'vaccin': code,
          'statut': statut,
          if (statut == matVaccinFait) 'date': v['date'],
          if (statut == matVaccinFait) 'lot': lot,
          if (produit.isNotEmpty) 'produitId': produit,
          if (mouvements.isNotEmpty) 'mouvementsStock': mouvements,
          if (statut != matVaccinFait) ...{'motif': '${v['motif']}'.trim(), ...richesDe(v, ['motif'])},
          'agent': '${v['agent'] ?? acteur(c).nom}',
          'saisieLe': c.aujourdhui.toIso8601String(),
          'saisiePar': acteur(c).nom,
          if (pose) 'casePosee': true,
        }, prefixe: 'VNN');
        if (pose) m.collection('naissances').mettreAJour(n['id'], {code: true});
        return null;
      });
}

/// ARCHIVER UNE SAISIE de vaccination du nouveau-né (écart relevé par les manuels, 09/12/2026 ; RG-14 : jamais de suppression) : archivage logique AVEC MOTIF, annulable,
/// restaurable depuis la Corbeille. La saisie archivée ne compte plus (`matEtatVaccinsNouveauNe` l'écarte) ; la case du registre des naissances qu'ELLE avait cochée
/// (`casePosee`) est décochée avec elle, et recochée si l'archivage est annulé.
Future<void> archiverSaisieVaccinNn(BuildContext ctx, ContexteEcran c, Fiche naissance) {
  final m = c.magasin;
  final col = m.collection(colVaccinationsNouveauNe);
  final libelles = {for (final v in _vaccins()) v.code: v.libelle};
  final propres = [for (final s in col.actives) if ('${s['naissanceId']}' == '${naissance['id']}') s];
  return modaleFormulaire(ctx,
      titre: 'Archiver une saisie de vaccination',
      sousTitre: 'Nouveau-né de ${naissance['mere']} — archivage logique, annulable, restaurable depuis la Corbeille',
      champs: [
        ChampDef(nom: 'saisieId', libelle: 'Saisie à archiver', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [
          for (final s in propres)
            OptionChamp('${s['id']}',
                '${libelles['${s['vaccin']}'] ?? s['vaccin']} — ${matLibelleStatutVaccinNn('${s['statut']}')}${'${s['date'] ?? ''}'.isEmpty ? '' : ' — ${s['date']}'} (${s['saisiePar'] ?? ''})')
        ]),
        const ChampDef(nom: 'motif', libelle: 'Motif de l’archivage', requis: true, col: ColChamp.plein),
      ],
      initial: {'saisieId': propres.isEmpty ? null : '${propres.last['id']}'},
      libelleOk: 'Archiver',
      valider: (v) {
        final s = col.parId(v['saisieId']);
        if (s == null || CollectionMagasin.estArchivee(s)) return 'SAISIE_INTROUVABLE : la saisie n’existe plus ou est déjà archivée. Actualiser la liste.';
        final motif = '${v['motif'] ?? ''}'.trim();
        if (motif.isEmpty) return 'MOTIF_REQUIS : un archivage porte son motif. Écrire le motif.';
        final code = '${s['vaccin']}';
        final decocher = s['casePosee'] == true && m.collection('naissances').parId(naissance['id'])?[code] == true;
        final annuler = effetArchivageAvecMotif(col)(s, motif);
        if (decocher) m.collection('naissances').mettreAJour(naissance['id'], {code: false});
        ToastsSigh.afficher(ctx, 'Saisie archivée.', type: TypeToast.succes, annuler: () {
          annuler?.call();
          if (decocher) m.collection('naissances').mettreAJour(naissance['id'], {code: true});
        }, messageAnnulation: 'Archivage annulé.');
        return null;
      });
}

bool _estFait(Map<String, Object?> v) => v['statut'] == matVaccinFait;

/// Le numéro de lot est exigé pour un vaccin fait SANS article du stock (avec un article, la sortie FEFO le donne).
bool _lotRequis(Map<String, Object?> v) => _estFait(v) && '${v['produitId'] ?? ''}'.isEmpty;

class EcranVaccinationNouveauNe extends StatelessWidget with EcranMaquette {
  const EcranVaccinationNouveauNe({super.key});
  @override
  String get titre => 'Vaccination du nouveau-né';
  @override
  String get description => 'Vaccins et soins de naissance : fait, non fait ou reporté, date, lot, agent ; ce qui manque.';
  @override
  String get regle =>
      'Liste des vaccins réglable (liste de référence datée), à valider par le médecin chef et la sage-femme : le calendrier vaccinal national n’est pas fourni. Rien ne s’efface : une correction est une nouvelle saisie ; une saisie erronée s’archive avec son motif (annulable, Corbeille). Une case cochée au registre des naissances vaut « fait ».';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      if (c.droit.editer)
        BoutonSigh(
            key: const Key('vnn:nouveau'), libelle: 'Enregistrer une vaccination', icone: LucideIcons.syringe, onPressed: () => saisirVaccinationNouveauNe(context, c)),
    ];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => saisirVaccinationNouveauNe(context, c) : null;
  }

  static List<Fiche> lignes(ContexteEcran c) {
    final m = c.magasin;
    final vaccins = _vaccins();
    final saisies = m.collection(colVaccinationsNouveauNe).toutes;
    return [
      for (final n in m.collection('naissances').actives)
        if (matNouveauNeSuivi(n))
          () {
            final e = matEtatVaccinsNouveauNe(n, saisies, vaccins);
            return <String, Object?>{
              'id': n['id'],
              'reference': n['reference'],
              'mere': n['mere'],
              'mereCode': n['mereCode'],
              'dateHeure': n['dateHeure'],
              'manquants': e.where((x) => x.manquant).length,
              'vaccins': [for (final x in e) x.versJson()..['libelle'] = x.libelle],
            };
          }()
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final vaccins = _vaccins();
    List<Map<String, Object?>> vs(Fiche r) => [for (final x in (r['vaccins'] as List? ?? const [])) (x as Map).cast<String, Object?>()];
    String statutDe(Fiche r, String code) => '${vs(r).where((x) => x['code'] == code).firstOrNull?['statut'] ?? ''}';
    return ListeFiltreeSigh(
      nom: 'vaccination-nouveau-ne',
      titre: 'Vaccination du nouveau-né',
      ecoute: Listenable.merge([m.collection('naissances'), m.collection(colVaccinationsNouveauNe), m.collection(parCollectionParametres)]),
      lignes: lignes,
      champDate: 'dateHeure',
      axes: (c) => [
        tbChoix('vaccin', 'Vaccin', 'Tous les vaccins', [for (final v in vaccins) v.code], etiquette: (x) => vaccins.where((v) => v.code == x).firstOrNull?.libelle ?? x),
        tbChoix('statut', 'Statut', 'Tous les statuts', [for (final s in matStatutsVaccinNn) s.code], etiquette: matLibelleStatutVaccinNn),
        tbChoix('manque', 'Ce qui manque', 'Tous', const ['oui', 'non'], etiquette: (v) => v == 'oui' ? 'Au moins un vaccin manquant' : 'Complets'),
      ],
      retenir: (r, f) {
        final manque = (r['manquants'] as int? ?? 0) > 0;
        if (f['manque'].isNotEmpty && (f['manque'] == 'oui') != manque) return false;
        final codes = f['vaccin'].isEmpty ? [for (final v in vaccins) v.code] : [f['vaccin']];
        return f['statut'].isEmpty || codes.any((k) => statutDe(r, k) == f['statut']);
      },
      resume: (r) => 'Nouveau-né de ${r['mere']} — ${vs(r).map((x) => '${x['libelle']} : ${matLibelleStatutVaccinNn('${x['statut']}')}').join(', ')}',
      kpis: (rows) => [
        KpiSigh(libelle: 'Nouveau-nés suivis', valeur: nombre(rows.length), icone: LucideIcons.baby, ton: TonSigh.navy),
        KpiSigh(libelle: 'Avec un vaccin manquant', valeur: nombre(rows.where((r) => (r['manquants'] as int) > 0).length), icone: LucideIcons.triangleAlert, ton: TonSigh.attention),
        KpiSigh(libelle: 'Vaccins reportés', valeur: nombre(rows.fold<int>(0, (a, r) => a + vs(r).where((x) => x['statut'] == matVaccinReporte).length)), icone: LucideIcons.clock, ton: TonSigh.info),
        // Indicateur du 11/12/2026 (`kpi_ecrans.dart` du domaine) : les vaccins FAITS ce mois-ci chez les nouveau-nés retenus par les filtres ; « — » sans vaccin.
        KpiSigh(
            libelle: 'Vaccins faits ce mois',
            valeur: kpiTexteNombre(kpiNombre([for (final r in rows) ...vs(r)], champDate: 'date', periode: kpiMois(c.aujourdhui), champ: 'statut', valeurs: const [matVaccinFait])),
            icone: LucideIcons.shieldCheck,
            ton: TonSigh.succes),
      ],
      avant: (ctx, _) => const MentionAdoptee('Liste des vaccins (calendrier vaccinal national non fourni)', [cleMatVaccinsNouveauNe]),
      messageVide: 'Aucun nouveau-né au registre des naissances.',
      triInitial: 'dateHeure',
      colonnes: [
        ColonneTableau(cle: 'mere', libelle: 'Nouveau-né de', texte: (r) => '${r['mere']} ${r['mereCode']}', rendu: (_, r) => matCelPatient('Nouveau-né de ${r['mere']}', '${r['mereCode'] ?? ''}')),
        ColonneTableau(cle: 'dateHeure', libelle: 'Naissance', texte: (r) => matDateHeure(r['dateHeure'])),
        for (final v in vaccins)
          ColonneTableau(
              cle: 'v:${v.code}',
              libelle: v.libelle,
              triable: false,
              texte: (r) => matLibelleStatutVaccinNn(statutDe(r, v.code)),
              rendu: (_, r) {
                final s = statutDe(r, v.code);
                return BadgeSigh(matLibelleStatutVaccinNn(s),
                    ton: s == matVaccinFait ? TonSigh.succes : (s == matVaccinReporte ? TonSigh.info : (s == matVaccinNonFait ? TonSigh.danger : TonSigh.attention)));
              }),
        ColonneTableau(cle: 'manquants', libelle: 'Manquants', droite: true),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(key: Key('vnn:voir:${r['id']}'), icone: LucideIcons.eye, libelle: 'Voir le détail', onPressed: () => _detail(ctx, r)),
        if (c.droit.editer)
          BoutonIcone(
              key: Key('vnn:saisir:${r['id']}'),
              icone: LucideIcons.syringe,
              libelle: 'Saisir un vaccin',
              onPressed: () => saisirVaccinationNouveauNe(ctx, c, naissance: m.collection('naissances').parId(r['id']))),
        // « Archiver » (écart relevé par les manuels, 09/12/2026) : une saisie de ce nouveau-né, avec motif ; ABSENT sans le droit d'annuler ou sans saisie active.
        if (c.droit.annuler && m.collection(colVaccinationsNouveauNe).actives.any((s) => '${s['naissanceId']}' == '${r['id']}'))
          BoutonIcone(
              key: Key('vnn:archiver:${r['id']}'),
              icone: LucideIcons.archive,
              libelle: 'Archiver une saisie',
              onPressed: () => archiverSaisieVaccinNn(ctx, c, m.collection('naissances').parId(r['id']) ?? r)),
      ],
      alClicLigne: _detail,
    );
  }

  static void _detail(BuildContext ctx, Fiche r) => afficherTiroir<void>(ctx,
      titre: 'Nouveau-né de ${r['mere']}',
      sousTitre: matDateHeure(r['dateHeure']),
      corps: MiniTableauSigh(colonnes: [
        ColonneMini('Vaccin', (x) => '${x['libelle']}'),
        ColonneMini('Statut', (x) => matLibelleStatutVaccinNn('${x['statut']}')),
        ColonneMini('Date', (x) => DateTime.tryParse('${x['date'] ?? ''}') == null ? '—' : dateFR(DateTime.parse('${x['date']}'))),
        ColonneMini('Lot', (x) => '${x['lot'] ?? ''}'.isEmpty ? '—' : '${x['lot']}'),
        ColonneMini('Agent', (x) => '${x['agent'] ?? ''}'.isEmpty ? '—' : '${x['agent']}'),
        ColonneMini('Source', (x) => x['source'] == 'naissance' ? 'Case cochée à la naissance' : (x['source'] == 'saisie' ? 'Registre des vaccinations' : '—')),
      ], lignes: [for (final x in (r['vaccins'] as List? ?? const [])) (x as Map).cast<String, Object?>()]));
}
