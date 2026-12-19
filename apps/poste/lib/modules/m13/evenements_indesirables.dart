import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../m2/cr_commun.dart' show dateHeureDe;
import '../m2/cs_modale.dart' show modaleFormulaire;
import '../pil/filtres_tableau_bord.dart';
import '../pil/liste_filtree.dart';

/// ADMINISTRATION › DIRECTION & SECRÉTARIAT : « Événements indésirables » (lot 2 des écrans, Direction, 08/12/2026 ; RD-L2-12). Règles : `evenements_indesirables.dart` du
/// domaine. Déclarer (tout agent des services de soins et de l'administration), analyser, engager l'action corrective, clore (geste réservé). Typologie, gravités et
/// gravités « graves » : adoptés par la Direction, à contresigner par le médecin chef. La notification dit le NOMBRE seul.

const String colEvenementsIndesirables = 'evenementsIndesirables';

String _refus(RefusHosMat r) => '${r.code} : ${r.motif} ${r.geste}';
String _date(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  return d == null ? '—' : dateFR(d);
}

List<String> _graves(Magasin m, DateTime jour) => eiGravitesGravesDe(reglageTexteA(m.collection(parCollectionParametres).toutes, cleEiGravitesGraves, iso(jour)) ?? definitionDeParametre(cleEiGravitesGraves)!.defaut);

class EcranEvenementsIndesirables extends StatelessWidget with EcranMaquette {
  const EcranEvenementsIndesirables({super.key});
  @override
  String get titre => 'Événements indésirables';
  @override
  String get description => 'Déclarer un événement indésirable, l’analyser, engager l’action corrective et le clore.';
  @override
  String get regle =>
      'Toute déclaration nomme le type, la gravité, le service, la date et ce qui s’est passé. L’action corrective suit l’analyse ; la clôture, geste réservé, suit l’action et porte sa conclusion. Rien ne se supprime ; un événement clos ne se modifie plus.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [if (c.droit.editer) BoutonSigh(key: const Key('ei:declarer'), libelle: 'Déclarer', icone: LucideIcons.plus, onPressed: () => declarer(context, c))];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => declarer(context, c) : null;
  }

  static Future<void> declarer(BuildContext ctx, ContexteEcran c) {
    final m = c.magasin;
    final services = optionsServices();
    return modaleFormulaire(ctx,
        titre: 'Déclarer un événement indésirable',
        sousTitre: 'Types et gravités : adoptés par la Direction, à contresigner par le médecin chef.',
        champs: [
          ChampDef(nom: 'type', libelle: 'Type', type: TypeChamp.select, requis: true, sansPreselection: true, options: [for (final e in ListesReference.entrees(cleEiTypes)) OptionChamp(e.code, e.libelle)]),
          ChampDef(nom: 'gravite', libelle: 'Gravité', type: TypeChamp.select, requis: true, sansPreselection: true, options: [for (final e in ListesReference.entrees(cleEiGravites)) OptionChamp(e.code, e.libelle)]),
          // Le service se choisit dans l'organisation (`optionsServices`, une fonction partagée) ; sans service déclaré, la saisie reste libre.
          ChampDef(nom: 'service', libelle: 'Service', type: services.isEmpty ? TypeChamp.texte : TypeChamp.select, requis: true, sansPreselection: true, options: optionsServices()),
          const ChampDef(nom: 'dateEvenement', libelle: 'Date de l’événement', type: TypeChamp.date, requis: true),
          const ChampDef(nom: 'description', libelle: 'Ce qui s’est passé', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 3, requis: true, col: ColChamp.plein),
          const ChampDef(nom: 'mesures', libelle: 'Mesures immédiates prises', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
        ],
        initial: {'dateEvenement': iso(c.aujourdhui)},
        libelleOk: 'Déclarer',
        valider: (v) {
          final e = <String, Object?>{
            'type': v['type'],
            'typeLibelle': ListesReference.libelleDe(cleEiTypes, v['type']),
            'gravite': v['gravite'],
            'graviteLibelle': ListesReference.libelleDe(cleEiGravites, v['gravite']),
            'service': '${v['service'] ?? ''}'.trim(),
            'dateEvenement': v['dateEvenement'],
            'description': '${v['description'] ?? ''}'.trim(),
            if ('${v['mesures'] ?? ''}'.trim().isNotEmpty) 'mesures': '${v['mesures']}'.trim(),
          };
          final refus = eiRefusDeclaration(e, jour: iso(c.aujourdhui));
          if (refus != null) return _refus(refus);
          final col = m.collection(colEvenementsIndesirables);
          final ins = col.inserer({
            ...e,
            'numero': numeroSuivant('qualite.evenements-indesirables', date: c.aujourdhui.toIso8601String(), existants: col.toutes),
            'dateHeure': c.aujourdhui.toIso8601String(),
            'declarePar': acteur(c).nom,
            ...richesDe(v, ['description', 'mesures']),
          }, prefixe: 'EIN');
          // E8 : le NOMBRE seul, à qui clôt ; ni patient ni agent (le déclarant n'est pas nommé).
          notifierSansNom(c,
              type: 'evenement_indesirable',
              poste: 'geste:$gesteEiClore',
              singulier: 'événement indésirable déclaré',
              pluriel: 'événements indésirables déclarés',
              detail: 'Gravité : ${e['graviteLibelle']}.',
              reference: '${ins.fiche['numero']}',
              ecran: 'm13-evenements-indesirables',
              fiche: ins.fiche,
              priorite: eiEstGrave(e, _graves(m, c.aujourdhui)) ? 'haute' : 'normale');
          return null;
        });
  }

  static List<Fiche> lignes(ContexteEcran c) {
    final graves = _graves(c.magasin, c.aujourdhui);
    return [for (final e in c.magasin.collection(colEvenementsIndesirables).actives) {...e, 'etat': eiEtat(e), 'grave': eiEstGrave(e, graves) ? 'oui' : 'non'}];
  }

  Future<void> _analyser(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Analyser l’événement',
      sousTitre: '${r['numero']} — ${r['typeLibelle']}',
      champs: const [ChampDef(nom: 'analyse', libelle: 'Analyse des causes', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 4, requis: true, col: ColChamp.plein)],
      initial: initialRiches(r, ['analyse']),
      libelleOk: 'Enregistrer l’analyse',
      valider: (v) {
        final col = c.magasin.collection(colEvenementsIndesirables);
        final refus = eiRefusAnalyser(col.parId(r['id'])!, '${v['analyse'] ?? ''}');
        if (refus != null) return _refus(refus);
        col.mettreAJour(r['id'], {'analyse': '${v['analyse']}'.trim(), ...richesDe(v, ['analyse']),'analyseLe': c.aujourdhui.toIso8601String(), 'analysePar': acteur(c).nom});
        return null;
      });

  Future<void> _action(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Action corrective',
      sousTitre: '${r['numero']} — ${r['typeLibelle']}',
      champs: const [
        ChampDef(nom: 'action', libelle: 'Action corrective', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 3, requis: true, col: ColChamp.plein),
        ChampDef(nom: 'responsable', libelle: 'Responsable de l’action', requis: true),
        ChampDef(nom: 'echeance', libelle: 'Échéance', type: TypeChamp.date, requis: true),
      ],
      libelleOk: 'Engager l’action',
      valider: (v) {
        final col = c.magasin.collection(colEvenementsIndesirables);
        final refus = eiRefusAction(col.parId(r['id'])!,
            action: '${v['action'] ?? ''}', responsable: '${v['responsable'] ?? ''}', echeance: '${v['echeance'] ?? ''}', jour: iso(c.aujourdhui));
        if (refus != null) return _refus(refus);
        col.mettreAJour(r['id'], {
          'action': '${v['action']}'.trim(),
          'responsable': '${v['responsable']}'.trim(),
          'echeance': v['echeance'],
          'actionLe': c.aujourdhui.toIso8601String(),
          'actionPar': acteur(c).nom,
          ...richesDe(v, ['action']),
        });
        return null;
      });

  Future<void> _clore(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Clore l’événement',
      sousTitre: '${r['numero']} — ${r['typeLibelle']}',
      champs: const [ChampDef(nom: 'conclusion', libelle: 'Conclusion (efficacité de l’action)', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, requis: true, col: ColChamp.plein)],
      libelleOk: 'Clore',
      valider: (v) {
        final col = c.magasin.collection(colEvenementsIndesirables);
        final refus = eiRefusClore(col.parId(r['id'])!, '${v['conclusion'] ?? ''}');
        if (refus != null) return _refus(refus);
        col.mettreAJour(r['id'], {'conclusion': '${v['conclusion']}'.trim(), ...richesDe(v, ['conclusion']),'closLe': c.aujourdhui.toIso8601String(), 'closPar': acteur(c).nom});
        return null;
      });

  static List<(String, Object?)> _detail(Fiche r) => [
        ('Déclaré le', dateHeureDe(r['dateHeure'])),
        ('Date de l’événement', _date(r['dateEvenement'])),
        ('Type', r['typeLibelle'] ?? r['type']),
        ('Gravité', r['graviteLibelle'] ?? r['gravite']),
        ('Service', r['service']),
        ('Ce qui s’est passé', r['description']),
        ('Mesures immédiates', r['mesures']),
        ('Analyse', r['analyse']),
        ('Action corrective', r['action']),
        ('Responsable', r['responsable']),
        ('Échéance', '${r['echeance'] ?? ''}'.isEmpty ? null : _date(r['echeance'])),
        ('Conclusion', r['conclusion']),
        ('Statut', eiLibelleStatut('${r['etat']}')),
      ];

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colEvenementsIndesirables);
    final clore = gestePeutEcran(c, gesteEiClore);
    return ListeFiltreeSigh(
      nom: 'evenements-indesirables',
      collectionArchivage: col,
      titre: 'Événements indésirables',
      ecoute: Listenable.merge([col, m.collection(parCollectionParametres)]),
      lignes: lignes,
      champDate: 'dateEvenement',
      axes: (c) => [
        tbChoix('type', 'Type', 'Tous les types', [for (final e in ListesReference.entrees(cleEiTypes)) e.code], etiquette: (x) => ListesReference.libelleDe(cleEiTypes, x)),
        tbChoix('gravite', 'Gravité', 'Toutes les gravités', [for (final e in ListesReference.entrees(cleEiGravites)) e.code], etiquette: (x) => ListesReference.libelleDe(cleEiGravites, x)),
        tbChoix('service', 'Service', 'Tous les services', tbDistincts(col.actives, 'service')),
        tbChoix('etat', 'Statut', 'Tous les statuts', [for (final s in eiStatuts) s.code], etiquette: eiLibelleStatut),
      ],
      champsAxes: const ['type', 'gravite', 'service', 'etat'],
      resume: (r) => '${r['numero']} — ${r['typeLibelle']} — ${r['graviteLibelle']} — ${r['service']} — ${eiLibelleStatut('${r['etat']}')}',
      kpis: (rows) => [
        KpiSigh(libelle: 'Ouverts', valeur: nombre(rows.where((r) => r['etat'] != eiClos).length), icone: LucideIcons.shieldAlert, ton: TonSigh.attention),
        KpiSigh(libelle: 'Graves', valeur: nombre(rows.where((r) => r['grave'] == 'oui').length), icone: LucideIcons.triangleAlert, ton: TonSigh.danger),
      ],
      avant: (ctx, _) => const MentionAValider('Types, gravités et gravités comptées « graves » : adoptés par la Direction, à contresigner par le médecin chef (paramètres datés).'),
      messageVide: 'Aucun événement indésirable déclaré.',
      triInitial: 'dateEvenement',
      colonnes: [
        ColonneTableau(cle: 'dateEvenement', libelle: 'Date', texte: (r) => _date(r['dateEvenement'])),
        const ColonneTableau(cle: 'numero', libelle: 'N°'),
        ColonneTableau(cle: 'type', libelle: 'Type', texte: (r) => '${r['typeLibelle'] ?? r['type']}'),
        ColonneTableau(
            cle: 'gravite',
            libelle: 'Gravité',
            texte: (r) => '${r['graviteLibelle'] ?? r['gravite']}',
            rendu: (_, r) => BadgeSigh('${r['graviteLibelle'] ?? r['gravite']}', ton: r['grave'] == 'oui' ? TonSigh.danger : TonSigh.neutre)),
        const ColonneTableau(cle: 'service', libelle: 'Service'),
        ColonneTableau(
            cle: 'etat',
            libelle: 'Statut',
            texte: (r) => eiLibelleStatut('${r['etat']}'),
            rendu: (_, r) => BadgeSigh(eiLibelleStatut('${r['etat']}'), ton: r['etat'] == eiClos ? TonSigh.succes : TonSigh.info)),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(key: Key('ei:voir:${r['id']}'), icone: LucideIcons.eye, libelle: 'Voir', onPressed: () => afficherTiroir<void>(ctx, titre: '${r['numero']}', corps: DescListeSigh(_detail(r)))),
        if (c.droit.editer && r['etat'] != eiClos) BoutonIcone(key: Key('ei:analyser:${r['id']}'), icone: LucideIcons.search, libelle: 'Analyser', onPressed: () => _analyser(ctx, c, r)),
        if (c.droit.editer && r['etat'] == eiAnalyse)
          BoutonIcone(key: Key('ei:action:${r['id']}'), icone: LucideIcons.wrench, libelle: 'Action corrective', onPressed: () => _action(ctx, c, r)),
        if (clore && r['etat'] == eiAction) BoutonIcone(key: Key('ei:clore:${r['id']}'), icone: LucideIcons.circleCheck, libelle: 'Clore', onPressed: () => _clore(ctx, c, r)),
        if (peutImprimerTableau(c))
          BoutonIcone(
              key: Key('ei:imprimer:${r['id']}'),
              icone: LucideIcons.printer,
              libelle: 'Imprimer la fiche',
              onPressed: () => imprimerFicheSigh(ctx,
                  titre: 'Fiche d’événement indésirable',
                  sousTitre: '${r['numero']}',
                  rubriques: _detail(r),
                  riches: {
                    'Ce qui s’est passé': r['descriptionRiche'],
                    'Mesures immédiates': r['mesuresRiche'],
                    'Analyse': r['analyseRiche'],
                    'Action corrective': r['actionRiche'],
                    'Conclusion': r['conclusionRiche'],
                  },
                  qualite: r['etat'] == eiClos ? 'Clos par' : 'Déclaré par',
                  signataire: '${r['etat'] == eiClos ? r['closPar'] ?? '' : r['declarePar'] ?? ''}')),
        ...boutonArchiverSigh(ctx, c, col, r, cle: 'ei'),
      ],
    );
  }
}
