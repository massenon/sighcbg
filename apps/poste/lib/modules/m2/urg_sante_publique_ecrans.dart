import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../fiches/blocs_fiche.dart' show ouvrirFiche;
import '../m3/hos_admissions.dart' show EcranAdmissions;
import '../m3/hos_etat_lits_vue.dart' show refusLitNonDisponible;
import '../m5/dem_commun.dart' show medecins, optionsPatients;
import '../pil/filtres_tableau_bord.dart';
import '../pil/liste_filtree.dart';
import 'acc_jour_ecrans.dart' show colTrisArrivee;
import 'cr_commun.dart' show dateHeureDe;
import 'cs_modale.dart' show modaleFormulaire;

/// SOINS › « URGENCES & SANTÉ PUBLIQUE » (Direction, 08/12/2026, nuit, arbitré) : quatre écrans de la suite du lot 1 (`docs/suivi/LOTS-ECRANS-2026-12-08.md`, RD-L1-03 à 06).
/// Règles : `urg_sante_publique.dart` du domaine. Droits dérivés de l'écran voisin (salle de soins, pathologies, dossiers de consultation).

const String colPassagesUrgences = 'passagesUrgences';
const String colDeclarationsMdo = 'declarationsMdo';
const String colVaccinations = 'vaccinations';
const String colSuivisChroniques = 'suivisChroniques';

String _refus(RefusHosMat r) => '${r.code} : ${r.motif} ${r.geste}';
String _j(DateTime d) => iso(d);
Fiche? _patient(Magasin m, Object? code) => m.collection('patients').actives.where((p) => '${p['code']}' == '${code ?? ''}' && '$code'.isNotEmpty).firstOrNull;
Map<String, Object?> _duPatient(Fiche p) => {'patientId': p['id'], 'patientCode': p['code'], 'patient': '${p['nom'] ?? ''} ${p['prenom'] ?? ''}'.trim()};
String _date(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  return d == null ? '—' : dateFR(d);
}

List<OptionChamp> _options(List<String> l) => [for (final x in l) OptionChamp(x)];
const _tonsPriorite = {accPrioriteVitale: TonSigh.danger, accPrioriteUrgent: TonSigh.attention};

// =============================================================================================================================================
// 1. URGENCES
// =============================================================================================================================================

class EcranUrgences extends StatelessWidget with EcranMaquette {
  const EcranUrgences({super.key});
  @override
  String get titre => 'Urgences';
  @override
  String get description => 'Les passages aux urgences : arrivée, box, médecin, premiers soins et décision (sortie, hospitalisation, transfert).';
  @override
  String get regle =>
      'La priorité est celle de la grille du tri à l’arrivée. Un box n’accueille qu’un patient présent. La décision est prise par un médecin nommé ; une fois prise, le passage ne se modifie plus.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [if (c.droit.editer) BoutonSigh(key: const Key('urgences:nouveau'), libelle: 'Nouvelle arrivée', icone: LucideIcons.plus, onPressed: () => nouvelleArrivee(context, c))];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => nouvelleArrivee(context, c) : null;
  }

  static List<String> _boxes() => ListesReference.valeurs(cleUrgBox);

  /// NOUVELLE ARRIVÉE : du dossier du patient (ou d'une identité provisoire), éventuellement d'un tri orienté vers les urgences (sa priorité est reprise).
  static Future<void> nouvelleArrivee(BuildContext ctx, ContexteEcran c) {
    final m = c.magasin;
    final col = m.collection(colPassagesUrgences);
    final tris = [
      for (final t in m.collection(colTrisArrivee).actives)
        if ('${t['orientation'] ?? t['orientationProposee'] ?? ''}' == accOrientationUrgences && !col.actives.any((p) => '${p['triId']}' == '${t['id']}')) t
    ];
    final libres = [for (final b in _boxes()) if (!urgBoxOccupes(col.actives).contains(b)) b];
    return modaleFormulaire(ctx,
        titre: 'Nouvelle arrivée aux urgences',
        sousTitre: 'Priorité de la grille du tri à l’arrivée',
        champs: [
          ChampDef(nom: 'triId', libelle: 'Depuis un tri à l’arrivée', type: TypeChamp.select, col: ColChamp.plein, options: [
            const OptionChamp('', 'Sans tri préalable'),
            for (final t in tris) OptionChamp('${t['id']}', '${t['numero']} — ${t['motif'] ?? ''} (${accLibellePriorite(accPrioriteEnVigueur(t))})'),
          ]),
          ChampDef(nom: 'patientCode', libelle: 'Patient (si son dossier existe)', type: TypeChamp.select, recherche: true, sansPreselection: true, col: ColChamp.demi, options: [
            const OptionChamp('', 'Dossier à ouvrir plus tard'),
            ...optionsPatients(m),
          ]),
          const ChampDef(nom: 'identite', libelle: 'Identité provisoire (sans dossier)', col: ColChamp.demi),
          const ChampDef(nom: 'motif', libelle: 'Motif de l’arrivée', requis: true, col: ColChamp.plein),
          ChampDef(
              nom: 'priorite',
              libelle: 'Priorité',
              type: TypeChamp.select,
              requis: true,
              options: optionsCodes(accPrioritesTri),
              proposition: (v) {
                final t = m.collection(colTrisArrivee).parId(v['triId']);
                return t == null ? '${v['priorite'] ?? accPrioriteUrgent}' : accPrioriteEnVigueur(t);
              },
              propositionDepend: 'triId'),
          ChampDef(nom: 'box', libelle: 'Box (libre)', type: TypeChamp.select, options: [const OptionChamp('', 'À attribuer'), ..._options(libres)]),
        ],
        initial: {'triId': '', 'priorite': accPrioriteUrgent, 'box': ''},
        libelleOk: 'Enregistrer l’arrivée',
        valider: (v) {
          final refus = urgRefusArrivee(motif: '${v['motif'] ?? ''}', priorite: '${v['priorite'] ?? ''}');
          if (refus != null) return _refus(refus);
          final box = '${v['box'] ?? ''}';
          if (box.isNotEmpty) {
            final r = urgRefusBox(const {}, box, boxes: _boxes(), occupes: urgBoxOccupes(col.actives));
            if (r != null) return _refus(r);
          }
          final p = _patient(m, v['patientCode']);
          final tri = m.collection(colTrisArrivee).parId(v['triId']);
          final ins = col.inserer({
            'numero': numeroSuivant('urgences.passages', date: c.aujourdhui.toIso8601String(), existants: col.toutes),
            'dateHeure': c.aujourdhui.toIso8601String(),
            if (p != null) ..._duPatient(p) else 'patient': '${v['identite'] ?? ''}'.trim().isEmpty ? 'Identité à préciser' : '${v['identite']}'.trim(),
            'motif': '${v['motif']}'.trim(),
            'priorite': v['priorite'],
            if (box.isNotEmpty) 'box': box,
            if (tri != null) 'triId': tri['id'],
            'soins': <Object?>[],
            'agent': acteur(c).nom,
          }, prefixe: 'URG');
          if (tri != null && tri['statut'] != 'oriente') {
            m.collection(colTrisArrivee).mettreAJour(tri['id'], {'statut': 'oriente', 'orientation': accOrientationUrgences, 'orienteLe': c.aujourdhui.toIso8601String(), 'orientePar': acteur(c).nom});
          }
          // E8 : le médecin est avisé par le NOMBRE seul ; « Voir » ouvre les urgences.
          notifierSansNom(c,
              type: 'urgences_arrivee',
              poste: 'geste:$gesteAlertesPrescripteur',
              singulier: 'arrivée aux urgences en attente du médecin',
              pluriel: 'arrivées aux urgences en attente du médecin',
              detail: 'Passage ${ins.fiche['numero']} — ${accLibellePriorite('${v['priorite']}')}.',
              reference: '${ins.fiche['numero']}',
              ecran: 'm2-urgences',
              fiche: ins.fiche,
              priorite: v['priorite'] == accPrioriteVitale ? 'haute' : 'normale');
          return null;
        });
  }

  static List<Fiche> lignes(ContexteEcran c) => [
        for (final p in c.magasin.collection(colPassagesUrgences).actives)
          {...p, 'etat': urgEtat(p), 'duree': urgDureeMinutes(p), 'medecinAffiche': '${p['medecin'] ?? ''}', 'boxAffiche': '${p['box'] ?? ''}'}
      ];

  Future<void> _box(BuildContext ctx, ContexteEcran c, Fiche r) {
    final col = c.magasin.collection(colPassagesUrgences);
    final occupes = urgBoxOccupes(col.actives, sauf: '${r['id']}');
    return modaleFormulaire(ctx,
        titre: 'Attribuer un box',
        sousTitre: '${r['numero']}',
        champs: [
          ChampDef(nom: 'box', libelle: 'Box', type: TypeChamp.select, requis: true, sansPreselection: true, options: _options([for (final b in _boxes()) if (!occupes.contains(b)) b])),
          ChampDef(nom: 'medecin', libelle: 'Médecin qui prend en charge', type: TypeChamp.select, options: [const OptionChamp('', 'Pas encore'), ...medecins(c.magasin)]),
        ],
        initial: {'box': r['box'], 'medecin': '${r['medecin'] ?? ''}'},
        libelleOk: 'Attribuer',
        valider: (v) {
          final refus = urgRefusBox(col.parId(r['id'])!, '${v['box'] ?? ''}', boxes: _boxes(), occupes: occupes);
          if (refus != null) return _refus(refus);
          col.mettreAJour(r['id'], {
            'box': v['box'],
            if ('${v['medecin'] ?? ''}'.isNotEmpty) ...{'medecin': v['medecin'], 'prisEnChargeLe': c.aujourdhui.toIso8601String()},
          });
          return null;
        });
  }

  Future<void> _soins(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Premiers soins',
      sousTitre: '${r['numero']}',
      champs: const [ChampDef(nom: 'acte', libelle: 'Soin donné (geste, produit, dose)', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, requis: true, col: ColChamp.plein)],
      libelleOk: 'Enregistrer le soin',
      valider: (v) {
        final col = c.magasin.collection(colPassagesUrgences);
        final p = col.parId(r['id'])!;
        final refus = urgRefusPremiersSoins(p, '${v['acte'] ?? ''}');
        if (refus != null) return _refus(refus);
        col.mettreAJour(r['id'], {
          'soins': [
            ...((p['soins'] as List?) ?? const []),
            {'dateHeure': c.aujourdhui.toIso8601String(), 'acte': '${v['acte']}'.trim(), ...richesDe(v, ['acte']), 'agent': acteur(c).nom}
          ]
        });
        return null;
      });

  Future<void> _decider(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Décider de l’issue du passage',
      sousTitre: '${r['numero']}',
      champs: [
        ChampDef(nom: 'decision', libelle: 'Décision', type: TypeChamp.select, requis: true, sansPreselection: true, options: optionsCodes(urgDecisions)),
        ChampDef(nom: 'medecin', libelle: 'Médecin qui décide', type: TypeChamp.select, requis: true, sansPreselection: true, options: [
          ...medecins(c.magasin),
          if ('${r['medecin'] ?? ''}'.isNotEmpty && !medecins(c.magasin).any((o) => o.valeur == '${r['medecin']}')) OptionChamp('${r['medecin']}'),
        ]),
        const ChampDef(nom: 'destination', libelle: 'Établissement d’accueil', col: ColChamp.plein, condition: (controle: 'decision', quand: [urgTransfert])),
        // ÉCART RELEVÉ PAR LES MANUELS (09/12/2026) : l'hospitalisation CRÉE l'admission, sur un lit libre ou « en attente de lit » (VD-24).
        ChampDef(nom: 'lit', libelle: 'Lit', type: TypeChamp.select, condition: (controle: 'decision', quand: [urgHospitalisation]), options: [
          const OptionChamp('', 'Aucun lit libre : admission en attente de lit'),
          ...EcranAdmissions.optionsLits(c.magasin.collection('admissions').actives, null),
        ]),
        ChampDef(nom: 'service', libelle: 'Service', type: TypeChamp.select, condition: (controle: 'decision', quand: [urgHospitalisation]), options: optionsServices()),
        const ChampDef(nom: 'observations', libelle: 'Observations', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
      ],
      initial: {'medecin': '${r['medecin'] ?? ''}', 'lit': ''},
      libelleOk: 'Enregistrer la décision',
      valider: (v) {
        final col = c.magasin.collection(colPassagesUrgences);
        final p = col.parId(r['id'])!;
        final decision = '${v['decision'] ?? ''}';
        final refus = urgRefusDecision(p, decision: decision, medecin: '${v['medecin'] ?? ''}', destination: '${v['destination'] ?? ''}');
        if (refus != null) return _refus(refus);
        final adm = c.magasin.collection('admissions');
        final lit = '${v['lit'] ?? ''}'.trim();
        final refusAdm = urgRefusAdmission(p, decision: decision, lit: lit, litsOccupes: {for (final a in hosEnCours(adm.actives)) '${a['lit']}'});
        if (refusAdm != null) return _refus(refusAdm);
        if (decision == urgHospitalisation && lit.isNotEmpty) {
          final indispo = refusLitNonDisponible(c.magasin, lit);
          if (indispo != null) return indispo;
        }
        Fiche? admission;
        if (decision == urgHospitalisation) {
          final valeurs = urgValeursAdmission(p, lit: lit, service: '${v['service'] ?? ''}', medecin: '${v['medecin'] ?? ''}', jour: iso(c.aujourdhui));
          admission = adm.inserer(hosConstruireAdmission(valeurs, null, c.magasin.collection('patients').actives, adm.toutes), prefixe: 'ADM').fiche;
        }
        col.mettreAJour(r['id'], {
          if (admission != null) ...{'admissionId': admission['id'], 'admissionReference': admission['reference']},
          'decision': v['decision'],
          'medecin': v['medecin'],
          'decisionLe': c.aujourdhui.toIso8601String(),
          'decisionPar': acteur(c).nom,
          if ('${v['destination'] ?? ''}'.trim().isNotEmpty) 'destination': '${v['destination']}'.trim(),
          if ('${v['observations'] ?? ''}'.trim().isNotEmpty) ...{'observations': '${v['observations']}'.trim(), ...richesDe(v, ['observations'])},
          // Le courrier de transfert est ÉTABLI avec la décision ; il s'imprime de la ligne (« Courrier de transfert »).
          if (decision == urgTransfert) ...{'courrierTransfertLe': c.aujourdhui.toIso8601String(), 'courrierTransfertPar': acteur(c).nom},
        });
        if (admission != null) {
          ToastsSigh.afficher(ctx,
              admission['statut'] == hosStatutAttenteLit ? 'Admission créée, en attente de lit.' : 'Admission créée sur le lit ${admission['lit']}.',
              type: TypeToast.succes, detail: '${admission['reference'] ?? admission['id']} — « Admissions »');
        } else if (decision == urgTransfert) {
          ToastsSigh.afficher(ctx, 'Courrier de transfert établi.', type: TypeToast.succes, detail: '« Courrier de transfert » sur la ligne du passage.');
        }
        return null;
      });

  /// LE COURRIER DE TRANSFERT (écart relevé par les manuels, 09/12/2026) : lu du passage (`urgRubriquesCourrierTransfert`), refus nommé sans décision « Transfert » ou sans
  /// établissement d'accueil ; chaque impression est journalisée (RG-12).
  static Future<void> imprimerCourrierTransfert(BuildContext ctx, ContexteEcran c, Fiche r) async {
    final refus = urgRefusCourrierTransfert(r);
    if (refus != null) return direRefus(ctx, refus.code, refus.motif, refus.geste);
    c.magasin.journaliser('Impression du courrier de transfert', 'M2', 'PassageUrgences', '${r['numero'] ?? r['id']}', null, {'destination': r['destination']});
    return imprimerFicheSigh(ctx,
        titre: 'Courrier de transfert',
        sousTitre: '${r['numero']} — vers ${r['destination']}',
        rubriques: [for (final (l, x) in urgRubriquesCourrierTransfert(r, libellePriorite: accLibellePriorite)) (l, x)],
        riches: {'Observations': r['observationsRiche']},
        suite: [
          'Premiers soins donnés aux urgences :',
          ...urgSoinsCourrierTransfert(r).isEmpty ? ['—'] : urgSoinsCourrierTransfert(r),
        ],
        qualite: 'Le médecin',
        signataire: '${r['medecin'] ?? ''}');
  }

  static List<(String, Object?)> _detail(Fiche r) => [
        ('Arrivée', dateHeureDe(r['dateHeure'])),
        ('Patient', '${r['patient'] ?? ''} ${r['patientCode'] ?? ''}'.trim()),
        ('Motif', r['motif']),
        ('Priorité', accLibellePriorite('${r['priorite']}')),
        ('Box', r['box']),
        ('Médecin', r['medecin']),
        ('État', urgLibelleEtat(urgEtat(r))),
        ('Décision', '${r['decision'] ?? ''}'.isEmpty ? null : urgLibelleDecision('${r['decision']}')),
        ('Établissement d’accueil', r['destination']),
        ('Observations', r['observations']),
      ];

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colPassagesUrgences);
    return ListeFiltreeSigh(
      nom: 'urgences',
      collectionArchivage: col,
      titre: 'Urgences',
      ecoute: Listenable.merge([col, m.collection(parCollectionParametres)]),
      lignes: lignes,
      champDate: 'dateHeure',
      axes: (c) => [
        tbChoix('priorite', 'Priorité', 'Toutes les priorités', [for (final p in accPrioritesTri) p.code], etiquette: accLibellePriorite),
        tbChoix('boxAffiche', 'Box', 'Tous les box', [..._boxes(), ...tbDistincts(col.actives, 'box')]),
        tbChoix('etat', 'Statut', 'Tous les statuts', [for (final e in urgEtats) e.code], etiquette: urgLibelleEtat),
        tbChoix('medecinAffiche', 'Médecin', 'Tous les médecins', tbDistincts(col.actives, 'medecin')),
      ],
      champsAxes: const ['priorite', 'boxAffiche', 'etat', 'medecinAffiche'],
      resume: (r) => '${r['numero']} — ${accLibellePriorite('${r['priorite']}')} — ${urgLibelleEtat('${r['etat']}')}',
      kpis: (rows) {
        final moyenne = urgDureeMoyenne(rows);
        return [
          KpiSigh(libelle: 'Présents', valeur: nombre(urgPresents(rows).length), icone: LucideIcons.users, ton: TonSigh.navy),
          KpiSigh(libelle: 'En attente du médecin', valeur: nombre(rows.where((r) => r['etat'] == urgAttenteMedecin).length), icone: LucideIcons.clock, ton: TonSigh.attention),
          // « Non calculable » se dit « — », jamais 0 (E2).
          KpiSigh(libelle: 'Durée moyenne', valeur: moyenne == null ? '—' : '${nombre(moyenne)} min', icone: LucideIcons.timer, ton: TonSigh.info, indice: 'arrivée → décision'),
          KpiSigh(libelle: 'Hospitalisés', valeur: nombre(rows.where((r) => r['decision'] == urgHospitalisation).length), icone: LucideIcons.bedDouble, ton: TonSigh.neutre),
        ];
      },
      avant: (ctx, _) => const MentionAValider('Liste des box : adopté par la Direction, à contresigner par le médecin chef (liste datée).'),
      messageVide: 'Aucun passage aux urgences.',
      triInitial: 'dateHeure',
      colonnes: [
        ColonneTableau(cle: 'dateHeure', libelle: 'Arrivée', texte: (r) => dateHeureDe(r['dateHeure'])),
        ColonneTableau(cle: 'numero', libelle: 'N°'),
        ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (r) => '${r['patient'] ?? ''}'),
        ColonneTableau(cle: 'motif', libelle: 'Motif'),
        ColonneTableau(
            cle: 'priorite',
            libelle: 'Priorité',
            texte: (r) => accLibellePriorite('${r['priorite']}'),
            rendu: (_, r) => BadgeSigh(accLibellePriorite('${r['priorite']}'), ton: _tonsPriorite['${r['priorite']}'] ?? TonSigh.neutre)),
        ColonneTableau(cle: 'boxAffiche', libelle: 'Box', texte: (r) => '${r['box'] ?? ''}'.isEmpty ? '—' : '${r['box']}'),
        ColonneTableau(cle: 'medecinAffiche', libelle: 'Médecin', texte: (r) => '${r['medecin'] ?? ''}'.isEmpty ? '—' : '${r['medecin']}'),
        ColonneTableau(
            cle: 'etat',
            libelle: 'Statut',
            texte: (r) => urgLibelleEtat('${r['etat']}'),
            rendu: (_, r) => BadgeSigh(urgLibelleEtat('${r['etat']}'), ton: r['etat'] == urgAttenteMedecin ? TonSigh.attention : (r['etat'] == urgDecide ? TonSigh.neutre : TonSigh.info))),
        ColonneTableau(cle: 'decision', libelle: 'Décision', texte: (r) => '${r['decision'] ?? ''}'.isEmpty ? '—' : urgLibelleDecision('${r['decision']}')),
      ],
      actionsLigne: (ctx, r) {
        final ouvert = r['etat'] != urgDecide;
        return [
          BoutonIcone(
              key: Key('urgences:voir:${r['id']}'),
              icone: LucideIcons.eye,
              libelle: 'Voir',
              onPressed: () => afficherTiroir<void>(ctx,
                  titre: '${r['numero']}',
                  corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    DescListeSigh(_detail(r)),
                    const SizedBox(height: 12),
                    MiniTableauSigh(colonnes: [
                      ColonneMini('Heure', (x) => dateHeureDe(x['dateHeure'])),
                      ColonneMini('Premier soin', (x) => '${x['acte'] ?? ''}'),
                      ColonneMini('Agent', (x) => '${x['agent'] ?? ''}'),
                    ], lignes: [for (final s in (r['soins'] as List? ?? const [])) if (s is Map) s.cast<String, Object?>()]),
                  ]))),
          if (c.droit.editer && ouvert) ...[
            BoutonIcone(key: Key('urgences:box:${r['id']}'), icone: LucideIcons.doorOpen, libelle: 'Attribuer un box', onPressed: () => _box(ctx, c, r)),
            BoutonIcone(key: Key('urgences:soins:${r['id']}'), icone: LucideIcons.syringe, libelle: 'Premiers soins', onPressed: () => _soins(ctx, c, r)),
            BoutonIcone(key: Key('urgences:decider:${r['id']}'), icone: LucideIcons.signpost, libelle: 'Décider (sortie, hospitalisation, transfert)', onPressed: () => _decider(ctx, c, r)),
          ],
          if (peutImprimerTableau(c))
            BoutonIcone(
                key: Key('urgences:imprimer:${r['id']}'),
                icone: LucideIcons.printer,
                libelle: 'Imprimer la fiche de passage',
                onPressed: () => imprimerFicheSigh(ctx,
                    titre: 'Fiche de passage aux urgences',
                    sousTitre: '${r['numero']}',
                    rubriques: _detail(r),
                    riches: {'Observations': r['observationsRiche']},
                    suite: [for (final s in (r['soins'] as List? ?? const [])) if (s is Map) 'Soin du ${dateHeureDe(s['dateHeure'])} : ${s['acte']} (${s['agent'] ?? ''})'],
                    qualite: 'Le médecin',
                    signataire: '${r['medecin'] ?? ''}')),
          // ÉCART RELEVÉ PAR LES MANUELS (09/12/2026) : la décision « Transfert » a son COURRIER DE TRANSFERT, lu du passage (pièce imprimable).
          if (r['decision'] == urgTransfert && peutImprimerTableau(c))
            BoutonIcone(
                key: Key('urgences:courrier:${r['id']}'),
                icone: LucideIcons.mail,
                libelle: 'Courrier de transfert',
                onPressed: () => imprimerCourrierTransfert(ctx, c, col.parId(r['id']) ?? r)),
          ...boutonArchiverSigh(ctx, c, col, r, cle: 'urgences'),
        ];
      },
    );
  }
}

// =============================================================================================================================================
// 2. MALADIES À DÉCLARATION OBLIGATOIRE
// =============================================================================================================================================

List<String> _maladiesMdo(Magasin m) => mdoMaladies(m.collection('pathologies').toutes, ListesReference.valeurs(cleMdoMaladies));

class EcranMaladiesDeclaration extends StatelessWidget with EcranMaquette {
  const EcranMaladiesDeclaration({super.key});
  @override
  String get titre => 'Maladies à déclaration obligatoire';
  @override
  String get description => 'Les cas déclarés, leur fiche, leur transmission aux autorités sanitaires, et le registre de la semaine.';
  @override
  String get regle =>
      'La liste se lit au référentiel des pathologies (« déclaration obligatoire ») et, en attendant, à une liste datée adoptée par la Direction, à contresigner par le médecin chef. Les cas codés en consultation sont proposés, jamais déclarés à la place du médecin. Une déclaration transmise ne se modifie plus.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      if (c.droit.editer) BoutonSigh(key: const Key('mdo:declarer'), libelle: 'Déclarer', icone: LucideIcons.plus, onPressed: () => declarer(context, c)),
      if (peutImprimerTableau(c))
        BoutonSigh(
            key: const Key('mdo:registre'),
            libelle: 'Registre hebdomadaire (PDF)',
            icone: LucideIcons.printer,
            variante: VarianteBouton.secondaire,
            onPressed: () => imprimerRegistre(context, c)),
    ];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => declarer(context, c) : null;
  }

  static Future<void> imprimerRegistre(BuildContext ctx, ContexteEcran c) {
    final semaine = mdoSemaine(_j(c.aujourdhui));
    final l = mdoRegistreHebdomadaire(c.magasin.collection(colDeclarationsMdo).actives, semaine);
    return imprimerEtatSigh(ctx,
        titre: 'Registre hebdomadaire des maladies à déclaration obligatoire',
        sousTitre: 'Semaine $semaine',
        colonnes: [
          ColonneEtat(libelle: 'Maladie', valeur: (r) => r['maladie']),
          ColonneEtat(libelle: 'Cas', valeur: (r) => nombre(r['cas'] as num), droite: true),
          ColonneEtat(libelle: 'Dont transmis', valeur: (r) => nombre(r['transmis'] as num), droite: true),
        ],
        lignes: [for (final x in l) {'maladie': x.maladie, 'cas': x.cas, 'transmis': x.transmis}]);
  }

  static List<ChampDef> _champsFiche() => [
        ChampDef(nom: 'classification', libelle: 'Classification du cas', type: TypeChamp.select, sansPreselection: true, options: optionsCodes(mdoClassifications)),
        const ChampDef(nom: 'dateDebutSignes', libelle: 'Début des signes', type: TypeChamp.date),
        const ChampDef(nom: 'service', libelle: 'Service'),
        const ChampDef(nom: 'notes', libelle: 'Renseignements (prélèvement, évolution, contacts)', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
      ];

  static Map<String, Object?> _fiche(Map<String, Object?> v) => {
        for (final k in const ['classification', 'dateDebutSignes', 'service', 'notes'])
          if ('${v[k] ?? ''}'.trim().isNotEmpty) k: '${v[k]}'.trim(),
        // Les renseignements rédigés à l'éditeur riche (RD-N76, 09/12/2026) : le document à côté du texte brut.
        ...richesDe(v, ['notes']),
      };

  static Future<void> declarer(BuildContext ctx, ContexteEcran c) {
    final m = c.magasin;
    final ref = m.collection('pathologies').toutes;
    final proposees = mdoConsultationsADeclarer(m.collection('consultations').actives, ref, m.collection(colDeclarationsMdo).toutes);
    final maladies = _maladiesMdo(m);
    return modaleFormulaire(ctx,
        titre: 'Déclarer un cas',
        sousTitre: 'Liste des maladies : adoptée par la Direction, à contresigner par le médecin chef',
        champs: [
          ChampDef(nom: 'consultationId', libelle: 'Depuis une consultation codée', type: TypeChamp.select, col: ColChamp.plein, options: [
            const OptionChamp('', 'Sans consultation'),
            for (final x in proposees) OptionChamp('${x['id']}', '${x['reference'] ?? x['id']} — ${x['patientCode'] ?? ''} — ${mdoMaladieDeConsultation(x, ref)}'),
          ]),
          ChampDef(
              nom: 'patientCode',
              libelle: 'Patient',
              type: TypeChamp.select,
              requis: true,
              recherche: true,
              sansPreselection: true,
              options: optionsPatients(m),
              proposition: (v) => '${m.collection('consultations').parId(v['consultationId'])?['patientCode'] ?? v['patientCode'] ?? ''}',
              propositionDepend: 'consultationId'),
          ChampDef(
              nom: 'maladie',
              libelle: 'Maladie',
              type: TypeChamp.select,
              requis: true,
              sansPreselection: true,
              options: _options(maladies),
              proposition: (v) {
                final x = m.collection('consultations').parId(v['consultationId']);
                return x == null ? '${v['maladie'] ?? ''}' : mdoMaladieDeConsultation(x, ref);
              },
              propositionDepend: 'consultationId'),
          ..._champsFiche(),
        ],
        initial: const {'consultationId': ''},
        libelleOk: 'Déclarer',
        valider: (v) {
          final p = _patient(m, v['patientCode']);
          final refus = mdoRefusDeclarer(maladie: '${v['maladie'] ?? ''}', patient: p == null ? '' : '${p['code']}', maladies: maladies);
          if (refus != null) return _refus(refus);
          final col = m.collection(colDeclarationsMdo);
          final ins = col.inserer({
            'numero': numeroSuivant('sante-publique.declarations', date: c.aujourdhui.toIso8601String(), existants: col.toutes),
            'dateHeure': c.aujourdhui.toIso8601String(),
            ..._duPatient(p!),
            'maladie': '${v['maladie']}',
            if ('${v['consultationId'] ?? ''}'.isNotEmpty) 'consultationId': v['consultationId'],
            ..._fiche(v),
            'declarePar': acteur(c).nom,
          }, prefixe: 'MDO');
          notifierSansNom(c,
              type: 'mdo_a_transmettre',
              poste: 'geste:$gesteMdoTransmettre',
              singulier: 'déclaration obligatoire à transmettre',
              pluriel: 'déclarations obligatoires à transmettre',
              detail: 'Déclaration ${ins.fiche['numero']}.',
              reference: '${ins.fiche['numero']}',
              ecran: 'm2-maladies-declaration',
              fiche: ins.fiche);
          return null;
        });
  }

  Future<void> _completer(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Compléter la fiche',
      sousTitre: '${r['numero']} — ${r['maladie']}',
      champs: _champsFiche(),
      initial: {for (final k in const ['classification', 'dateDebutSignes', 'service', 'notes']) k: r[k], 'notesRiche': r['notesRiche']},
      libelleOk: 'Enregistrer',
      valider: (v) {
        final col = c.magasin.collection(colDeclarationsMdo);
        final refus = mdoRefusCompleter(col.parId(r['id'])!);
        if (refus != null) return _refus(refus);
        col.mettreAJour(r['id'], _fiche(v));
        return null;
      });

  Future<void> _transmettre(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Marquer la déclaration « transmise »',
      sousTitre: '${r['numero']} — ${r['maladie']}',
      champs: const [
        ChampDef(nom: 'moyen', libelle: 'Moyen de transmission (téléphone, courrier, plateforme…)', requis: true, col: ColChamp.plein),
        ChampDef(nom: 'referenceTransmission', libelle: 'Référence de la transmission', col: ColChamp.plein),
      ],
      libelleOk: 'Marquer transmise',
      valider: (v) {
        final col = c.magasin.collection(colDeclarationsMdo);
        final refus = mdoRefusTransmettre(col.parId(r['id'])!, moyen: '${v['moyen'] ?? ''}');
        if (refus != null) return _refus(refus);
        col.mettreAJour(r['id'], {
          'transmiseLe': c.aujourdhui.toIso8601String(),
          'transmisePar': acteur(c).nom,
          'moyenTransmission': '${v['moyen']}'.trim(),
          if ('${v['referenceTransmission'] ?? ''}'.trim().isNotEmpty) 'referenceTransmission': '${v['referenceTransmission']}'.trim(),
        });
        return null;
      });

  static List<(String, Object?)> _detail(Fiche r) => [
        ('Déclarée le', dateHeureDe(r['dateHeure'])),
        ('Semaine', mdoSemaine(r['dateHeure'])),
        ('Patient', '${r['patient'] ?? ''} ${r['patientCode'] ?? ''}'.trim()),
        ('Maladie', r['maladie']),
        ('Classification', '${r['classification'] ?? ''}'.isEmpty ? null : mdoLibelleClassification('${r['classification']}')),
        ('Début des signes', '${r['dateDebutSignes'] ?? ''}'.isEmpty ? null : _date(r['dateDebutSignes'])),
        ('Service', r['service']),
        ('Renseignements', r['notes']),
        ('Statut', mdoLibelleStatut(mdoStatut(r))),
        ('Transmise le', '${r['transmiseLe'] ?? ''}'.isEmpty ? null : dateHeureDe(r['transmiseLe'])),
        ('Moyen de transmission', r['moyenTransmission']),
        ('Déclarée par', r['declarePar']),
      ];

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colDeclarationsMdo);
    final semaineCourante = mdoSemaine(_j(c.aujourdhui));
    final transmettre = gestePeutEcran(c, gesteMdoTransmettre);
    return ListeFiltreeSigh(
      nom: 'maladies-declaration',
      collectionArchivage: col,
      titre: 'Maladies à déclaration obligatoire',
      ecoute: Listenable.merge([col, m.collection('pathologies'), m.collection('consultations'), m.collection(parCollectionParametres)]),
      lignes: (c) => [for (final d in col.actives) {...d, 'etat': mdoStatut(d), 'semaine': mdoSemaine(d['dateHeure']), 'serviceAffiche': '${d['service'] ?? ''}'}],
      champDate: 'dateHeure',
      axes: (c) => [
        tbChoix('maladie', 'Maladie', 'Toutes les maladies', [..._maladiesMdo(m), ...tbDistincts(col.actives, 'maladie')]),
        tbChoix('semaine', 'Semaine', 'Toutes les semaines', [for (final d in col.actives) mdoSemaine(d['dateHeure'])]),
        tbChoix('etat', 'Statut', 'Tous les statuts', [for (final s in mdoStatuts) s.code], etiquette: mdoLibelleStatut),
        tbChoix('serviceAffiche', 'Service', 'Tous les services', tbDistincts(col.actives, 'service')),
      ],
      champsAxes: const ['maladie', 'semaine', 'etat', 'serviceAffiche'],
      resume: (r) => '${r['numero']} — ${r['maladie']} — ${mdoLibelleStatut('${r['etat']}')}',
      kpis: (rows) => [
        KpiSigh(libelle: 'Cas de la semaine', valeur: nombre(rows.where((r) => r['semaine'] == semaineCourante).length), icone: LucideIcons.megaphone, ton: TonSigh.navy, indice: semaineCourante),
        KpiSigh(libelle: 'À transmettre', valeur: nombre(rows.where((r) => r['etat'] != mdoTransmise).length), icone: LucideIcons.send, ton: TonSigh.attention),
        // Indicateur du 11/12/2026 (`kpi_ecrans.dart` du domaine) : il suit les filtres ; « — » sans déclaration.
        KpiSigh(
            libelle: 'Cas du mois',
            valeur: kpiTexteNombre(kpiNombre(rows, champDate: 'dateHeure', periode: kpiMois(c.aujourdhui))),
            icone: LucideIcons.calendarClock,
            ton: TonSigh.info),
      ],
      avant: (ctx, _) {
        final n = mdoConsultationsADeclarer(m.collection('consultations').actives, m.collection('pathologies').toutes, col.toutes).length;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (n > 0)
            NoteSigh(
                key: const Key('mdo:proposees'),
                '${nombre(n)} consultation${n > 1 ? 's' : ''} codée${n > 1 ? 's' : ''} d’une maladie à déclaration obligatoire, non encore déclarée${n > 1 ? 's' : ''} : « Déclarer » les propose.',
                ton: TonSigh.info),
          const MentionAValider('Liste d’attente des maladies : adopté par la Direction, à contresigner par le médecin chef (le référentiel des pathologies importé l’emporte).'),
        ]);
      },
      messageVide: 'Aucune déclaration.',
      triInitial: 'dateHeure',
      colonnes: [
        ColonneTableau(cle: 'dateHeure', libelle: 'Date', texte: (r) => dateHeureDe(r['dateHeure'])),
        ColonneTableau(cle: 'numero', libelle: 'N°'),
        ColonneTableau(cle: 'semaine', libelle: 'Semaine'),
        ColonneTableau(cle: 'maladie', libelle: 'Maladie'),
        ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (r) => '${r['patient'] ?? ''}'),
        ColonneTableau(cle: 'serviceAffiche', libelle: 'Service', texte: (r) => '${r['service'] ?? ''}'.isEmpty ? '—' : '${r['service']}'),
        ColonneTableau(
            cle: 'etat',
            libelle: 'Statut',
            texte: (r) => mdoLibelleStatut('${r['etat']}'),
            rendu: (_, r) => BadgeSigh(mdoLibelleStatut('${r['etat']}'), ton: r['etat'] == mdoTransmise ? TonSigh.succes : TonSigh.attention)),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(
            key: Key('mdo:voir:${r['id']}'),
            icone: LucideIcons.eye,
            libelle: 'Voir la fiche',
            onPressed: () => afficherTiroir<void>(ctx, titre: '${r['numero']}', sousTitre: '${r['maladie']}', corps: DescListeSigh(_detail(r)))),
        if (c.droit.editer && r['etat'] != mdoTransmise)
          BoutonIcone(key: Key('mdo:completer:${r['id']}'), icone: LucideIcons.pencil, libelle: 'Compléter la fiche', onPressed: () => _completer(ctx, c, r)),
        if (transmettre && r['etat'] != mdoTransmise)
          BoutonIcone(key: Key('mdo:transmettre:${r['id']}'), icone: LucideIcons.send, libelle: 'Marquer « transmise »', onPressed: () => _transmettre(ctx, c, r)),
        if (peutImprimerTableau(c))
          BoutonIcone(
              key: Key('mdo:imprimer:${r['id']}'),
              icone: LucideIcons.printer,
              libelle: 'Imprimer la fiche de déclaration',
              onPressed: () => imprimerFicheSigh(ctx,
                  titre: 'Fiche de déclaration obligatoire', sousTitre: '${r['numero']}', rubriques: _detail(r), riches: {'Renseignements': r['notesRiche']}, qualite: 'Le déclarant', signataire: '${r['declarePar'] ?? ''}')),
        ...boutonArchiverSigh(ctx, c, col, r, cle: 'mdo'),
      ],
    );
  }
}

// =============================================================================================================================================
// 3. VACCINATIONS (TOUS ÂGES)
// =============================================================================================================================================

List<String> _doses() => ListesReference.valeurs(cleVacDoses);

class EcranVaccinations extends StatelessWidget with EcranMaquette {
  const EcranVaccinations({super.key});
  @override
  String get titre => 'Vaccinations (tous âges)';
  @override
  String get description => 'Le registre des vaccinations de tous âges, avec celles déjà saisies au nouveau-né et en consultation de spécialité ; rappels dus et en retard.';
  @override
  String get regle =>
      'Aucun calendrier n’est déduit : la date du rappel se saisit (liste des vaccins adoptée par la Direction, à contresigner par le médecin chef). Les vaccinations du nouveau-né et des spécialités sont lues là où elles sont saisies, jamais recopiées.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [if (c.droit.editer) BoutonSigh(key: const Key('vaccinations:nouveau'), libelle: 'Enregistrer une vaccination', icone: LucideIcons.plus, onPressed: () => enregistrer(context, c))];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => enregistrer(context, c) : null;
  }

  static Future<void> enregistrer(BuildContext ctx, ContexteEcran c, {String? patientCode}) {
    final m = c.magasin;
    bool fait(Map<String, Object?> v) => v['statut'] == vacFait;
    return modaleFormulaire(ctx,
        titre: 'Enregistrer une vaccination',
        sousTitre: 'Liste des vaccins : adoptée par la Direction, à contresigner par le médecin chef',
        champs: [
          ChampDef(nom: 'patientCode', libelle: 'Patient', type: TypeChamp.select, requis: true, recherche: true, sansPreselection: true, col: ColChamp.plein, options: optionsPatients(m)),
          ChampDef(nom: 'vaccin', libelle: 'Vaccin', type: TypeChamp.select, requis: true, sansPreselection: true, options: _options(ListesReference.valeurs(cleVacVaccins))),
          ChampDef(nom: 'dose', libelle: 'Dose', type: TypeChamp.select, options: [const OptionChamp('', '—'), ..._options(_doses())]),
          ChampDef(nom: 'statut', libelle: 'Statut', type: TypeChamp.select, requis: true, options: optionsCodes(vacStatuts)),
          const ChampDef(nom: 'date', libelle: 'Date d’administration', type: TypeChamp.date, requisSi: _fait, condition: (controle: 'statut', quand: [vacFait])),
          const ChampDef(nom: 'lot', libelle: 'Numéro de lot', requisSi: _fait, condition: (controle: 'statut', quand: [vacFait])),
          const ChampDef(nom: 'rappel', libelle: 'Prochaine dose ou rappel (date, facultatif ; reporté : nouvelle date)', type: TypeChamp.date),
          const ChampDef(nom: 'motif', libelle: 'Motif du report', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein, condition: (controle: 'statut', quand: [vacReporte])),
        ],
        initial: {'statut': vacFait, 'date': _j(c.aujourdhui), 'dose': '', if (patientCode != null) 'patientCode': patientCode},
        libelleOk: 'Enregistrer',
        valider: (v) {
          final p = _patient(m, v['patientCode']);
          final refus = vacRefusSaisie(
              statut: '${v['statut'] ?? ''}',
              vaccin: '${v['vaccin'] ?? ''}',
              patient: p == null ? '' : '${p['code']}',
              date: fait(v) ? '${v['date'] ?? ''}' : '',
              lot: fait(v) ? '${v['lot'] ?? ''}' : '',
              rappel: '${v['rappel'] ?? ''}',
              motif: '${v['motif'] ?? ''}',
              jour: _j(c.aujourdhui));
          if (refus != null) return _refus(refus);
          m.collection(colVaccinations).inserer({
            ..._duPatient(p!),
            'vaccin': v['vaccin'],
            if ('${v['dose'] ?? ''}'.isNotEmpty) 'dose': v['dose'],
            'statut': v['statut'],
            if (fait(v)) ...{'date': v['date'], 'lot': '${v['lot']}'.trim()},
            if ('${v['rappel'] ?? ''}'.isNotEmpty) 'rappel': v['rappel'],
            if (!fait(v)) ...{'motif': '${v['motif']}'.trim(), ...richesDe(v, ['motif'])},
            'agent': acteur(c).nom,
            'saisieLe': c.aujourdhui.toIso8601String(),
          }, prefixe: 'VAC');
          return null;
        });
  }

  static bool _fait(Map<String, Object?> v) => v['statut'] == vacFait;

  /// TOUTES les vaccinations lues : le registre, plus (en lecture) celles du nouveau-né et des consultations de spécialité. Une ligne lue ailleurs porte sa [source].
  static List<Fiche> lignes(ContexteEcran c) {
    final m = c.magasin;
    final jour = _j(c.aujourdhui);
    final patients = {for (final p in m.collection('patients').actives) '${p['code']}': p};
    final debuts = csTranchesAgeMorbidite(reglageTexteA(m.collection(parCollectionParametres).toutes, cleTranchesAgeMorbidite, jour));
    final libelles = csLibellesTranches(debuts);
    final vnn = {for (final v in matVaccinsNouveauNe(ListesReference.valeurs(cleMatVaccinsNouveauNe))) v.code: v.libelle};
    final brutes = <Fiche>[
      for (final v in m.collection(colVaccinations).actives) {...v, 'source': 'registre'},
      for (final v in m.collection('vaccinationsNouveauNe').actives)
        if (v['statut'] == matVaccinFait)
          () {
            final n = m.collection('naissances').parId(v['naissanceId']);
            return <String, Object?>{
              'id': 'VNN:${v['id']}',
              'patient': n == null ? 'Nouveau-né' : 'Nouveau-né de ${n['mere'] ?? ''}',
              'patientCode': '${n?['enfantCode'] ?? ''}',
              'vaccin': vnn['${v['vaccin']}'] ?? '${v['vaccin']}',
              'statut': vacFait,
              'date': v['date'],
              'lot': v['lot'],
              'agent': v['agent'],
              'age': 0,
              'source': 'nouveau_ne',
            };
          }(),
      for (final x in m.collection('consultations').actives)
        if (x['statut'] == 'terminee' && '${((x['reponses'] as Map?) ?? const {})['vaccin'] ?? ''}'.trim().isNotEmpty)
          () {
            final q = ((x['reponses'] as Map?) ?? const {}).cast<String, Object?>();
            return <String, Object?>{
              'id': 'SPE:${x['id']}',
              'patient': x['patient'],
              'patientCode': x['patientCode'],
              'vaccin': '${q['vaccin']}'.trim(),
              'dose': q['vaccin_dose'],
              'statut': vacFait,
              'date': '${x['date'] ?? ''}'.length >= 10 ? '${x['date']}'.substring(0, 10) : x['date'],
              'lot': q['vaccin_lot'],
              'rappel': q['rappel_date'],
              'agent': x['medecin'],
              'source': 'specialite',
            };
          }(),
    ];
    return [
      for (final v in brutes)
        () {
          final p = patients['${v['patientCode'] ?? ''}'];
          final quand = DateTime.tryParse('${v['date'] ?? ''}') ?? c.aujourdhui;
          final age = v['age'] is int ? v['age'] as int : agePatient(p, quand);
          final t = csTrancheDe(age, debuts);
          return <String, Object?>{
            ...v,
            'etatRappel': vacEtatRappel(v, brutes, jour),
            'tranche': t == null ? 'Âge inconnu' : libelles[t],
            'lotAffiche': '${v['lot'] ?? ''}',
          };
        }()
    ];
  }

  static String _libelleSource(Object? s) => switch ('$s') {
        'nouveau_ne' => 'Vaccination du nouveau-né',
        'specialite' => 'Consultation de spécialité',
        _ => 'Registre des vaccinations',
      };

  static Future<void> imprimerCarnet(BuildContext ctx, ContexteEcran c, Fiche r) {
    final l = [for (final x in lignes(c)) if ('${x['patientCode']}' == '${r['patientCode']}' && x['statut'] == vacFait) x]
      ..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
    return imprimerEtatSigh(ctx, titre: 'Carnet de vaccination', sousTitre: '${r['patient'] ?? ''} — ${r['patientCode'] ?? ''}', colonnes: [
      ColonneEtat(libelle: 'Date', valeur: (x) => _date(x['date'])),
      ColonneEtat(libelle: 'Vaccin', valeur: (x) => x['vaccin']),
      ColonneEtat(libelle: 'Dose', valeur: (x) => x['dose']),
      ColonneEtat(libelle: 'Lot', valeur: (x) => x['lot']),
      ColonneEtat(libelle: 'Rappel', valeur: (x) => '${x['rappel'] ?? ''}'.isEmpty ? '—' : _date(x['rappel'])),
    ], lignes: l);
  }

  Future<void> _reporter(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Reporter le rappel',
      sousTitre: '${r['vaccin']} — rappel prévu le ${_date(r['rappel'])}',
      champs: const [
        ChampDef(nom: 'date', libelle: 'Nouvelle date', type: TypeChamp.date, requis: true),
        ChampDef(nom: 'motif', libelle: 'Motif du report', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, requis: true, col: ColChamp.plein),
      ],
      libelleOk: 'Reporter',
      valider: (v) {
        final col = c.magasin.collection(colVaccinations);
        final f = col.parId(r['id'])!;
        final refus = vacRefusReporter(f, nouvelleDate: '${v['date'] ?? ''}', motif: '${v['motif'] ?? ''}', jour: _j(c.aujourdhui));
        if (refus != null) return _refus(refus);
        col.mettreAJour(r['id'], {
          'rappel': v['date'],
          'reports': [
            ...((f['reports'] as List?) ?? const []),
            {'de': f['rappel'], 'a': v['date'], 'motif': '${v['motif']}'.trim(), ...richesDe(v, ['motif']),'par': acteur(c).nom, 'le': c.aujourdhui.toIso8601String()}
          ],
        });
        return null;
      });

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colVaccinations);
    return ListeFiltreeSigh(
      nom: 'vaccinations',
      titre: 'Vaccinations (tous âges)',
      ecoute: Listenable.merge([col, m.collection('vaccinationsNouveauNe'), m.collection('consultations'), m.collection(parCollectionParametres)]),
      // ARCHIVAGE D'UNE SÉLECTION (écart relevé par les manuels, 09/12/2026 ; RG-14) : les saisies du registre, avec motif ; une ligne lue ailleurs (nouveau-né,
      // consultation de spécialité) est refusée, nommément, et s'archive depuis son écran.
      archivage: ArchivageLot(
          collection: col,
          droit: c.droit.annuler,
          fiche: (l) => l['source'] == 'registre' ? col.parId(l['id']) : l,
          refuser: (f) => const {'nouveau_ne', 'specialite'}.contains(f['source'])
              ? RefusArchivage(
                  code: 'VACCINATION_LUE_AILLEURS',
                  motif: 'Cette vaccination vient de « ${_libelleSource(f['source'])} » : elle n’appartient pas au registre des vaccinations.',
                  geste: 'L’archiver depuis son écran d’origine.')
              : null,
          archiver: effetArchivageAvecMotif(col),
          entite: 'vaccination',
          entiteP: 'vaccinations'),
      lignes: lignes,
      champDate: 'date',
      axes: (c) {
        final l = lignes(c);
        return [
          tbChoix('vaccin', 'Vaccin', 'Tous les vaccins', [for (final r in l) '${r['vaccin'] ?? ''}']),
          tbChoix('tranche', 'Âge', 'Tous les âges', [for (final r in l) '${r['tranche']}']),
          tbChoix('etatRappel', 'Rappel dû', 'Tous', [for (final e in vacEtatsRappel) e.code], etiquette: vacLibelleRappel),
          tbChoix('source', 'Saisie', 'Toutes les saisies', const ['registre', 'nouveau_ne', 'specialite'], etiquette: _libelleSource),
          tbTexte('lotAffiche', 'Lot'),
        ];
      },
      champsAxes: const ['vaccin', 'tranche', 'etatRappel', 'source'],
      retenir: (r, f) => f.contient('lotAffiche', [r['lot']]),
      resume: (r) => '${_date(r['date'])} — ${r['vaccin']} — ${vacLibelleRappel('${r['etatRappel']}')}',
      kpis: (rows) => [
        KpiSigh(libelle: 'Rappels dus ce mois', valeur: nombre(rows.where((r) => r['etatRappel'] == vacRappelDuMois).length), icone: LucideIcons.calendarClock, ton: TonSigh.info),
        KpiSigh(libelle: 'Rappels en retard', valeur: nombre(rows.where((r) => r['etatRappel'] == vacRappelEnRetard).length), icone: LucideIcons.triangleAlert, ton: TonSigh.danger),
        // Indicateurs du 11/12/2026 (`kpi_ecrans.dart` du domaine) : vaccinations FAITES du mois et personnes distinctes (code du dossier, à défaut le nom) ; « — » sans ligne.
        KpiSigh(
            libelle: 'Vaccinations du mois',
            valeur: kpiTexteNombre(kpiNombre(rows, champDate: 'date', periode: kpiMois(c.aujourdhui), champ: 'statut', valeurs: const [vacFait])),
            icone: LucideIcons.shieldCheck,
            ton: TonSigh.succes),
        KpiSigh(
            libelle: 'Personnes vaccinées ce mois',
            valeur: kpiTexteNombre(
                kpiDistincts(rows, champsCle: const ['patientCode', 'patient'], champDate: 'date', periode: kpiMois(c.aujourdhui), champ: 'statut', valeurs: const [vacFait])),
            icone: LucideIcons.users,
            ton: TonSigh.navy),
      ],
      avant: (ctx, _) => const MentionAValider('Liste des vaccins : adopté par la Direction, à contresigner par le médecin chef (calendrier vaccinal national non fourni ; aucun rappel n’est calculé).'),
      messageVide: 'Aucune vaccination enregistrée.',
      triInitial: 'date',
      colonnes: [
        ColonneTableau(cle: 'date', libelle: 'Date', texte: (r) => r['statut'] == vacReporte ? 'Reportée' : _date(r['date'])),
        ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (r) => '${r['patient'] ?? ''}'),
        ColonneTableau(cle: 'tranche', libelle: 'Âge'),
        ColonneTableau(cle: 'vaccin', libelle: 'Vaccin'),
        ColonneTableau(cle: 'dose', libelle: 'Dose', texte: (r) => '${r['dose'] ?? ''}'.isEmpty ? '—' : '${r['dose']}'),
        ColonneTableau(cle: 'lotAffiche', libelle: 'Lot', texte: (r) => '${r['lot'] ?? ''}'.isEmpty ? '—' : '${r['lot']}'),
        ColonneTableau(
            cle: 'etatRappel',
            libelle: 'Rappel',
            texte: (r) => '${vacLibelleRappel('${r['etatRappel']}')}${'${r['rappel'] ?? ''}'.isEmpty ? '' : ' (${_date(r['rappel'])})'}',
            rendu: (_, r) => BadgeSigh(vacLibelleRappel('${r['etatRappel']}'),
                ton: r['etatRappel'] == vacRappelEnRetard ? TonSigh.danger : (r['etatRappel'] == vacRappelDuMois ? TonSigh.attention : TonSigh.neutre))),
        ColonneTableau(cle: 'source', libelle: 'Saisie', texte: (r) => _libelleSource(r['source'])),
      ],
      actionsLigne: (ctx, r) {
        final propre = r['source'] == 'registre';
        return [
          BoutonIcone(
              key: Key('vaccinations:voir:${r['id']}'),
              icone: LucideIcons.eye,
              libelle: 'Voir',
              onPressed: () => afficherTiroir<void>(ctx,
                  titre: '${r['vaccin']}',
                  sousTitre: '${r['patient'] ?? ''}',
                  corps: DescListeSigh([
                    ('Date', _date(r['date'])),
                    ('Dose', r['dose']),
                    ('Lot', r['lot']),
                    ('Rappel', '${r['rappel'] ?? ''}'.isEmpty ? null : _date(r['rappel'])),
                    ('État du rappel', vacLibelleRappel('${r['etatRappel']}')),
                    ('Motif du report', r['motif']),
                    ('Administré par', r['agent']),
                    ('Saisie', _libelleSource(r['source'])),
                  ]))),
          if (peutImprimerTableau(c) && '${r['patientCode'] ?? ''}'.isNotEmpty)
            BoutonIcone(key: Key('vaccinations:carnet:${r['id']}'), icone: LucideIcons.bookOpen, libelle: 'Carnet du patient (PDF)', onPressed: () => imprimerCarnet(ctx, c, r)),
          if (c.droit.editer && propre && const {vacRappelEnRetard, vacRappelDuMois, vacRappelAVenir}.contains(r['etatRappel']))
            BoutonIcone(key: Key('vaccinations:reporter:${r['id']}'), icone: LucideIcons.calendarClock, libelle: 'Reporter le rappel', onPressed: () => _reporter(ctx, c, r)),
          if (propre) ...boutonArchiverSigh(ctx, c, col, r, cle: 'vaccinations'),
        ];
      },
    );
  }
}

// =============================================================================================================================================
// 4. SUIVI DES MALADIES CHRONIQUES
// =============================================================================================================================================

const List<({String code, String libelle})> _echeances = [
  (code: 'depassee', libelle: 'Dépassée'),
  (code: 'ce_mois', libelle: 'Ce mois-ci'),
  (code: 'plus_tard', libelle: 'Plus tard'),
  (code: 'non_planifiee', libelle: 'Non planifiée'),
];

String _libelleEcheance(String c) => _echeances.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

class EcranMaladiesChroniques extends StatelessWidget with EcranMaquette {
  const EcranMaladiesChroniques({super.key});
  @override
  String get titre => 'Suivi des maladies chroniques';
  @override
  String get description => 'Les patients suivis pour une maladie chronique : prochaine visite, dernière consultation, perdus de vue, sortie du suivi.';
  @override
  String get regle =>
      'Les visites se lisent aux consultations du patient (rien ne se saisit en double). « Perdu de vue » : prochaine visite (à défaut dernière consultation) dépassée au-delà d’un délai réglé, adopté par la Direction, à contresigner par le médecin chef. La sortie du suivi porte son motif.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [if (c.droit.editer) BoutonSigh(key: const Key('chroniques:inscrire'), libelle: 'Inscrire un patient', icone: LucideIcons.userPlus, onPressed: () => inscrire(context, c))];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => inscrire(context, c) : null;
  }

  static Future<void> inscrire(BuildContext ctx, ContexteEcran c) {
    final m = c.magasin;
    final col = m.collection(colSuivisChroniques);
    final sansSuivi = chrPatientsSansSuivi(m.collection('patients').actives, col.actives);
    final maladies = <String>{...ListesReference.valeurs(cleChrMaladies), for (final e in sansSuivi) ...e.$2}.toList();
    final declarees = {for (final e in sansSuivi) '${e.$1['code']}': e.$2};
    return modaleFormulaire(ctx,
        titre: 'Inscrire un patient au suivi',
        sousTitre: 'Liste des maladies : adoptée par la Direction, à contresigner par le médecin chef',
        champs: [
          ChampDef(nom: 'patientCode', libelle: 'Patient', type: TypeChamp.select, requis: true, recherche: true, sansPreselection: true, col: ColChamp.plein, options: optionsPatients(m)),
          ChampDef(
              nom: 'maladie',
              libelle: 'Maladie suivie',
              type: TypeChamp.select,
              requis: true,
              sansPreselection: true,
              options: _options(maladies),
              proposition: (v) => declarees['${v['patientCode'] ?? ''}']?.firstOrNull ?? '${v['maladie'] ?? ''}',
              propositionDepend: 'patientCode'),
          ChampDef(nom: 'medecin', libelle: 'Médecin référent', type: TypeChamp.select, options: [const OptionChamp('', 'À désigner'), ...medecins(m)]),
          const ChampDef(nom: 'prochaineVisite', libelle: 'Prochaine visite', type: TypeChamp.date),
          const ChampDef(nom: 'note', libelle: 'Note (traitement de fond, objectifs)', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
        ],
        initial: const {'medecin': ''},
        libelleOk: 'Inscrire',
        valider: (v) {
          final p = _patient(m, v['patientCode']);
          final refus = chrRefusInscrire(patientCode: p == null ? '' : '${p['code']}', maladie: '${v['maladie'] ?? ''}', suivis: col.actives);
          if (refus != null) return _refus(refus);
          if ('${v['prochaineVisite'] ?? ''}'.isNotEmpty) {
            final r = chrRefusPlanifier(const {}, date: '${v['prochaineVisite']}', jour: _j(c.aujourdhui));
            if (r != null) return _refus(r);
          }
          col.inserer({
            ..._duPatient(p!),
            'maladie': v['maladie'],
            if ('${v['medecin'] ?? ''}'.isNotEmpty) 'medecin': v['medecin'],
            if ('${v['prochaineVisite'] ?? ''}'.isNotEmpty) 'prochaineVisite': v['prochaineVisite'],
            if ('${v['note'] ?? ''}'.trim().isNotEmpty) ...{'note': '${v['note']}'.trim(), ...richesDe(v, ['note'])},
            'etat': chrActif,
            'inscritLe': c.aujourdhui.toIso8601String(),
            'inscritPar': acteur(c).nom,
          }, prefixe: 'CHR');
          return null;
        });
  }

  static List<Fiche> lignes(ContexteEcran c) {
    final m = c.magasin;
    final jour = _j(c.aujourdhui);
    final delai = reglageEntierPoste(m, cleChrPerduDeVueJours, c.aujourdhui);
    final cs = m.collection('consultations').actives;
    return [
      for (final s in m.collection(colSuivisChroniques).actives)
        () {
          final derniere = chrDerniereVisite(s, cs);
          final prochaine = '${s['prochaineVisite'] ?? ''}';
          final echeance = prochaine.isEmpty
              ? 'non_planifiee'
              : prochaine.compareTo(jour) < 0
                  ? 'depassee'
                  : (prochaine.startsWith(jour.substring(0, 7)) ? 'ce_mois' : 'plus_tard');
          return <String, Object?>{
            ...s,
            'derniereVisite': derniere,
            'perdu': chrPerduDeVue(s, derniereVisite: derniere, jour: jour, delaiJours: delai) ? 'oui' : 'non',
            'echeance': echeance,
            'medecinAffiche': '${s['medecin'] ?? ''}',
            'etatAffiche': '${s['etat'] ?? chrActif}',
          };
        }()
    ];
  }

  Future<void> _planifier(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Planifier la prochaine visite',
      sousTitre: '${r['patient']} — ${r['maladie']}',
      champs: const [ChampDef(nom: 'date', libelle: 'Prochaine visite', type: TypeChamp.date, requis: true)],
      initial: {'date': r['prochaineVisite']},
      libelleOk: 'Planifier',
      valider: (v) {
        final col = c.magasin.collection(colSuivisChroniques);
        final refus = chrRefusPlanifier(col.parId(r['id'])!, date: '${v['date'] ?? ''}', jour: _j(c.aujourdhui));
        if (refus != null) return _refus(refus);
        col.mettreAJour(r['id'], {'prochaineVisite': v['date'], 'planifieLe': c.aujourdhui.toIso8601String(), 'planifiePar': acteur(c).nom});
        return null;
      });

  Future<void> _sortir(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Sortir du suivi',
      sousTitre: '${r['patient']} — ${r['maladie']}',
      champs: const [ChampDef(nom: 'motif', libelle: 'Motif (guéri, transféré, décédé, refus…)', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, requis: true, col: ColChamp.plein)],
      libelleOk: 'Sortir du suivi',
      valider: (v) {
        final col = c.magasin.collection(colSuivisChroniques);
        final refus = chrRefusSortir(col.parId(r['id'])!, motif: '${v['motif'] ?? ''}');
        if (refus != null) return _refus(refus);
        col.mettreAJour(r['id'], {'etat': chrSorti, 'sortieMotif': '${v['motif']}'.trim(), 'sortieMotifRiche': '${v['motifRiche'] ?? ''}','sortieLe': c.aujourdhui.toIso8601String(), 'sortiePar': acteur(c).nom});
        return null;
      });

  static List<(String, Object?)> _detail(Fiche r) => [
        ('Patient', '${r['patient'] ?? ''} ${r['patientCode'] ?? ''}'.trim()),
        ('Maladie suivie', r['maladie']),
        ('Médecin référent', r['medecin']),
        ('Inscrit le', _date(r['inscritLe'])),
        ('Dernière consultation', '${r['derniereVisite'] ?? ''}'.isEmpty ? null : _date(r['derniereVisite'])),
        ('Prochaine visite', '${r['prochaineVisite'] ?? ''}'.isEmpty ? null : _date(r['prochaineVisite'])),
        ('Perdu de vue', r['perdu'] == 'oui' ? 'Oui' : 'Non'),
        ('Note', r['note']),
        ('Sorti du suivi le', '${r['sortieLe'] ?? ''}'.isEmpty ? null : _date(r['sortieLe'])),
        ('Motif de sortie', r['sortieMotif']),
      ];

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colSuivisChroniques);
    final mois = _j(c.aujourdhui).substring(0, 7);
    return ListeFiltreeSigh(
      nom: 'maladies-chroniques',
      collectionArchivage: col,
      titre: 'Suivi des maladies chroniques',
      ecoute: Listenable.merge([col, m.collection('consultations'), m.collection('patients'), m.collection(parCollectionParametres)]),
      lignes: lignes,
      champDate: 'inscritLe',
      axes: (c) => [
        tbChoix('maladie', 'Maladie', 'Toutes les maladies', [...ListesReference.valeurs(cleChrMaladies), ...tbDistincts(col.actives, 'maladie')]),
        tbChoix('perdu', 'Perdu de vue', 'Tous', const ['oui', 'non'], etiquette: (v) => v == 'oui' ? 'Perdus de vue' : 'Suivis à jour'),
        tbChoix('echeance', 'Prochaine visite', 'Toutes', [for (final e in _echeances) e.code], etiquette: _libelleEcheance),
        tbChoix('medecinAffiche', 'Médecin', 'Tous les médecins', tbDistincts(col.actives, 'medecin')),
        tbChoix('etatAffiche', 'Suivi', 'Tous', const [chrActif, chrSorti], etiquette: (v) => v == chrSorti ? 'Sortis du suivi' : 'En cours'),
      ],
      champsAxes: const ['maladie', 'perdu', 'echeance', 'medecinAffiche', 'etatAffiche'],
      resume: (r) => '${r['maladie']} — prochaine visite ${'${r['prochaineVisite'] ?? ''}'.isEmpty ? 'non planifiée' : _date(r['prochaineVisite'])}',
      kpis: (rows) => [
        KpiSigh(libelle: 'Suivis', valeur: nombre(rows.where((r) => r['etatAffiche'] != chrSorti).length), icone: LucideIcons.heartPulse, ton: TonSigh.navy),
        KpiSigh(libelle: 'Perdus de vue', valeur: nombre(rows.where((r) => r['perdu'] == 'oui').length), icone: LucideIcons.userX, ton: TonSigh.danger),
        KpiSigh(libelle: 'Visites du mois', valeur: nombre(chrVisitesDuMois(rows, m.collection('consultations').actives, mois)), icone: LucideIcons.stethoscope, ton: TonSigh.info),
        // Indicateur du 11/12/2026 (`kpi_ecrans.dart` du domaine) : il suit les filtres ; « — » sans patient suivi.
        KpiSigh(
            libelle: 'Nouveaux inscrits du mois',
            valeur: kpiTexteNombre(kpiNombre(rows, champDate: 'inscritLe', periode: kpiMois(c.aujourdhui))),
            icone: LucideIcons.calendarClock,
            ton: TonSigh.succes),
      ],
      avant: (ctx, _) {
        final n = chrPatientsSansSuivi(m.collection('patients').actives, col.actives).length;
        final delai = reglageEntierPoste(m, cleChrPerduDeVueJours, c.aujourdhui);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (n > 0)
            NoteSigh(
                key: const Key('chroniques:sans-suivi'),
                '${nombre(n)} patient${n > 1 ? 's' : ''} du fichier déclare${n > 1 ? 'nt' : ''} une maladie chronique sans être suivi${n > 1 ? 's' : ''} : « Inscrire un patient » les propose.',
                ton: TonSigh.info),
          MentionAValider('Maladies suivies et « perdu de vue » au-delà de ${nombre(delai)} jours : adoptés par la Direction, à contresigner par le médecin chef.'),
        ]);
      },
      messageVide: 'Aucun patient suivi.',
      triInitial: 'prochaineVisite',
      sensInitial: 'asc',
      colonnes: [
        ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (r) => '${r['patient'] ?? ''}'),
        ColonneTableau(cle: 'maladie', libelle: 'Maladie'),
        ColonneTableau(cle: 'medecinAffiche', libelle: 'Médecin', texte: (r) => '${r['medecin'] ?? ''}'.isEmpty ? '—' : '${r['medecin']}'),
        ColonneTableau(cle: 'derniereVisite', libelle: 'Dernière visite', texte: (r) => '${r['derniereVisite'] ?? ''}'.isEmpty ? '—' : _date(r['derniereVisite'])),
        ColonneTableau(cle: 'prochaineVisite', libelle: 'Prochaine visite', texte: (r) => '${r['prochaineVisite'] ?? ''}'.isEmpty ? '—' : _date(r['prochaineVisite'])),
        ColonneTableau(
            cle: 'perdu',
            libelle: 'Suivi',
            texte: (r) => r['etatAffiche'] == chrSorti ? 'Sorti' : (r['perdu'] == 'oui' ? 'Perdu de vue' : 'À jour'),
            rendu: (_, r) => r['etatAffiche'] == chrSorti
                ? const BadgeSigh('Sorti', ton: TonSigh.neutre)
                : (r['perdu'] == 'oui' ? const BadgeSigh('Perdu de vue', ton: TonSigh.danger) : const BadgeSigh('À jour', ton: TonSigh.succes))),
      ],
      actionsLigne: (ctx, r) {
        final actif = r['etatAffiche'] != chrSorti;
        return [
          BoutonIcone(
              key: Key('chroniques:voir:${r['id']}'),
              icone: LucideIcons.eye,
              libelle: 'Voir',
              onPressed: () => afficherTiroir<void>(ctx, titre: '${r['patient'] ?? ''}', sousTitre: '${r['maladie']}', corps: DescListeSigh(_detail(r)))),
          BoutonIcone(key: Key('chroniques:dossier:${r['id']}'), icone: LucideIcons.folderOpen, libelle: 'Ouvrir le dossier',
              // Relecture des manuels (09/12/2026) : le dossier s'ouvre SUR le patient suivi (passerelle des fiches), pas sur la liste.
              onPressed: () => '${r['patientId'] ?? ''}'.isEmpty ? c.aller('m1-patient-profil') : ouvrirFiche(c, TypeFiche.patient, r['patientId'], 'm1-patient-profil')),
          if (c.droit.editer && actif) ...[
            BoutonIcone(key: Key('chroniques:planifier:${r['id']}'), icone: LucideIcons.calendarPlus, libelle: 'Planifier la visite', onPressed: () => _planifier(ctx, c, r)),
            BoutonIcone(key: Key('chroniques:sortir:${r['id']}'), icone: LucideIcons.logOut, libelle: 'Sortir du suivi (motif)', onPressed: () => _sortir(ctx, c, r)),
          ],
          if (peutImprimerTableau(c))
            BoutonIcone(
                key: Key('chroniques:imprimer:${r['id']}'),
                icone: LucideIcons.printer,
                libelle: 'Imprimer la fiche de suivi',
                onPressed: () => imprimerFicheSigh(ctx,
                    titre: 'Fiche de suivi d’une maladie chronique', sousTitre: '${r['maladie']}', rubriques: _detail(r), riches: {'Note': r['noteRiche']}, qualite: 'Le médecin référent', signataire: '${r['medecin'] ?? ''}')),
          ...boutonArchiverSigh(ctx, c, col, r, cle: 'chroniques'),
        ];
      },
    );
  }
}
