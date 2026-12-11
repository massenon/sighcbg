import 'dart:math';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/service_installation.dart';
import '../../donnees/magasin.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'rha_commun.dart';
import 'rhb_commun.dart';
import 'rhc_assurance_service.dart';
import 'rhe_commun.dart';
import '../../donnees/secrets_clinique.dart';
import 'rhf_dossier.dart' show RhfPhotoAgent, RhfPiecesAgent;

/// COMPLÉMENTS RH du 06/12/2026 (manques prioritaires du relevé) : dossier de l'agent et clôture du départ, vie d'un contrat, compteurs de congés, jours fériés, types de vacation,
/// indicateurs du tableau de bord, signature du badge. Chaque brique s'AJOUTE à un écran existant par un point d'accroche court ; les règles sont au domaine (`rh_v2_regles.dart`).

// =====================================================================================================================
// RÉFÉRENTIEL GÉNÉRIQUE : liste vivante + ajout + archivage (RG-14), dans une modale.
// =====================================================================================================================

void rheReferentiel(BuildContext ctx, ContexteEcran c,
    {required String titre,
    required String collection,
    required String entite,
    required List<ColonneTableau> colonnes,
    required List<ChampDef> champs,
    required Map<String, Object?> initial,
    required RefusRh2? Function(Map<String, Object?> saisie, List<Fiche> existantes) controler,
    required Fiche Function(Map<String, Object?> saisie) fiche,
    required String Function(Fiche) reference,
    String? note,
    String messageVide = 'Aucune fiche.',
    String libelleAjout = 'Ajouter',
    String prefixe = 'REF',
    bool peutEcrire = true}) {
  final col = c.magasin.collection(collection);
  afficherModale<void>(ctx,
      titre: titre,
      taille: TailleModale.lg,
      corps: ListenableBuilder(
          listenable: col,
          builder: (ctx2, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                if (note != null) ...[NoteSigh(note), const SizedBox(height: 12)],
                TableauSigh(
                  key: Key('rhe:ref:$collection'),
                  // L'archivage de la SÉLECTION (constat de la Direction du 03/12/2026), avec le motif gardé sur la fiche, comme la ligne.
                  archivage: ArchivageLot(collection: col, droit: peutEcrire && c.droit.annuler, archiver: effetArchivageAvecMotif(col), entite: entite),
                  lignes: col.actives,
                  colonnes: colonnes,
                  taillePage: 8,
                  recherche: false,
                  exportable: false,
                  proposerImport: false,
                  messageVide: messageVide,
                  actions: [
                    if (peutEcrire)
                      BoutonSigh(
                          key: Key('rhe:ref-ajouter:$collection'),
                          libelle: libelleAjout,
                          icone: LucideIcons.plus,
                          taille: TailleBouton.sm,
                          onPressed: () => rheSaisir(ctx2,
                              titre: libelleAjout,
                              champs: champs,
                              initial: initial,
                              cle: Key('rhe:ref-ok:$collection'),
                              enregistrer: (v) {
                                final r = controler(v, col.toutes);
                                if (r != null) return r;
                                col.inserer({'statut': 'actif', ...fiche(v), '_creePar': rheAuteur(c), '_creeLe': rheInstant(c)}, prefixe: prefixe);
                                return null;
                              })),
                  ],
                  actionsLigne: (ctx3, f) => [
                    if (peutEcrire && c.droit.annuler) BoutonIcone(icone: LucideIcons.archive, libelle: 'Archiver', onPressed: () => rheArchiver(ctx3, c, collection, f, entite: entite, reference: reference(f))),
                  ],
                ),
              ])),
      pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);
}

// =====================================================================================================================
// JOURS FÉRIÉS (référentiel daté, graine VIDE) et TYPES DE VACATION (graine = l'existant, modifiable)
// =====================================================================================================================

void rheJoursFeries(BuildContext ctx, ContexteEcran c) => rheReferentiel(ctx, c,
    titre: 'Jours fériés',
    collection: rh2ColJoursFeries,
    entite: 'Jour férié',
    prefixe: 'JFE',
    peutEcrire: c.droit.editer,
    note: 'Le référentiel est livré VIDE : aucun jour férié n’est inventé. Chaque jour se saisit avec sa date ; les statistiques de garde distinguent alors semaine, week-end et férié.',
    messageVide: 'Aucun jour férié au référentiel : les gardes ne se classent qu’en semaine et week-end.',
    libelleAjout: 'Ajouter un jour férié',
    colonnes: [rheCol('date', 'Date', (f) => rheDate(f['date'])), rheCol('libelle', 'Libellé', (f) => '${f['libelle']}')],
    champs: const [ChampDef(nom: 'date', libelle: 'Date', type: TypeChamp.date, requis: true), ChampDef(nom: 'libelle', libelle: 'Libellé', requis: true)],
    initial: const {'date': '', 'libelle': ''},
    controler: (v, ex) => rh2ControlerJourFerie(v, existants: ex),
    fiche: (v) => {'date': v['date'], 'libelle': '${v['libelle']}'.trim()},
    reference: (f) => 'Jour férié du ${rheDate(f['date'])}');

/// LE RÉFÉRENTIEL DES TYPES DE VACATION : la graine (l'existant, plus matin, après-midi, nuit et astreinte SANS horaires) se lit ; un type s'ajoute, se remplace (même code) ou
/// s'archive à la collection `typesVacation`.
void rheTypesVacation(BuildContext ctx, ContexteEcran c) {
  final col = c.magasin.collection(TypesVacation.collection);
  afficherModale<void>(ctx,
      titre: 'Types de vacation',
      taille: TailleModale.lg,
      corps: ListenableBuilder(
          listenable: col,
          builder: (ctx2, _) {
            final surcharges = {for (final f in col.actives) '${f['code']}': f};
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              const NoteSigh(
                  'Référentiel réglable : la liste de départ reprend les types déjà en usage. Matin, après-midi, nuit et astreinte sont livrés SANS horaires (aucun document ne les fixe) : ils ne comptent aucune heure tant que leurs horaires ne sont pas saisis ici.'),
              const SizedBox(height: 12),
              TableauSigh(
                key: const Key('rhe:types-vacation'),
                lignes: [
                  for (final t in rhbTypesPlanning)
                    <String, Object?>{'id': t.id, 'code': t.id, 'libelle': t.label, 'sigle': t.court, 'debut': t.debut, 'fin': t.fin, 'duree': t.duree, 'ton': t.couleur, 'aRenseigner': t.horairesARenseigner}
                ],
                taillePage: 20,
                recherche: false,
                exportable: false,
                proposerImport: false,
                actions: [
                  if (c.droit.editer)
                    BoutonSigh(key: const Key('rhe:type-vacation-ajouter'), libelle: 'Ajouter un type', icone: LucideIcons.plus, taille: TailleBouton.sm, onPressed: () => _saisirTypeVacation(ctx2, c, null)),
                ],
                actionsLigne: (ctx3, t) => [
                  if (c.droit.editer) BoutonIcone(icone: LucideIcons.pencil, libelle: 'Modifier le type', onPressed: () => _saisirTypeVacation(ctx3, c, t)),
                  if (c.droit.annuler && surcharges['${t['code']}'] != null)
                    BoutonIcone(
                        icone: LucideIcons.undo2,
                        libelle: 'Revenir à la valeur de départ',
                        onPressed: () => rheArchiver(ctx3, c, TypesVacation.collection, surcharges['${t['code']}']!, entite: 'Type de vacation', reference: '${t['libelle']}')),
                ],
                colonnes: [
                  rheCol('sigle', 'Sigle', (t) => '${t['sigle']}', mono: true),
                  rheCol('libelle', 'Libellé', (t) => '${t['libelle']}'),
                  rheCol('horaires', 'Horaires', (t) => t['debut'] == null ? (t['aRenseigner'] == true ? 'Horaires $rheARenseigner' : '—') : '${t['debut']} → ${t['fin']}'),
                  rheCol('duree', 'Durée', (t) => (t['duree'] as num) > 0 ? '${rheNombre(t['duree'] as num)} h' : '—', droite: true),
                  ColonneTableau(
                      cle: 'origine',
                      libelle: 'Origine',
                      texte: (t) => surcharges['${t['code']}'] != null ? 'Réglé par la clinique' : 'Liste de départ',
                      rendu: (_, t) => surcharges['${t['code']}'] != null ? const BadgeSigh('Réglé par la clinique', ton: TonSigh.info) : const BadgeSigh('Liste de départ', ton: TonSigh.neutre)),
                ],
              ),
            ]);
          }),
      pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);
}

void _saisirTypeVacation(BuildContext ctx, ContexteEcran c, Map<String, Object?>? t) {
  final col = c.magasin.collection(TypesVacation.collection);
  final existante = t == null ? null : col.actives.where((f) => f['code'] == t['code']).firstOrNull;
  rheSaisir(ctx,
      titre: t == null ? 'Ajouter un type de vacation' : 'Modifier « ${t['libelle']} »',
      cle: const Key('rhe:type-vacation-ok'),
      champs: [
        ChampDef(nom: 'code', libelle: 'Code', requis: true, lectureSeule: t != null, aide: 'Minuscules, chiffres et « _ ». Le code ne change plus : il est écrit sur les vacations.'),
        const ChampDef(nom: 'libelle', libelle: 'Libellé', requis: true),
        const ChampDef(nom: 'sigle', libelle: 'Sigle (grille du planning)'),
        ChampDef(nom: 'ton', libelle: 'Couleur', type: TypeChamp.select, options: [for (final x in TypesVacation.tons) OptionChamp(x)]),
        const ChampDef(nom: 'debut', libelle: 'Début', indicatif: 'HH:MM', aide: 'Vide pour un repos, un congé ou une absence.'),
        const ChampDef(nom: 'fin', libelle: 'Fin', indicatif: 'HH:MM', aide: 'Une fin qui ne dépasse pas le début tombe le lendemain.'),
      ],
      initial: {'code': t?['code'] ?? '', 'libelle': t?['libelle'] ?? '', 'sigle': t?['sigle'] ?? '', 'ton': t?['ton'] ?? 'neutral', 'debut': t?['debut'] ?? '', 'fin': t?['fin'] ?? ''},
      succes: 'Type de vacation enregistré.',
      enregistrer: (v) {
        final r = TypesVacation.controler(v, existantes: col.toutes, idCourant: existante?['id']);
        if (r != null) return RefusRh2(r.code, r.motif, r.geste);
        final f = <String, Object?>{'code': '${v['code']}'.trim(), 'libelle': '${v['libelle']}'.trim(), 'sigle': '${v['sigle'] ?? ''}'.trim(), 'ton': v['ton'], 'debut': '${v['debut'] ?? ''}'.trim(), 'fin': '${v['fin'] ?? ''}'.trim()};
        if (existante != null) {
          col.mettreAJour(existante['id'], f);
        } else {
          col.inserer({'statut': 'actif', ...f, '_creePar': rheAuteur(c), '_creeLe': rheInstant(c)}, prefixe: 'TVA');
        }
        return null;
      });
}

/// La répartition des gardes par type de jour (semaine, week-end, férié du référentiel).
class RheGardesParJour extends StatelessWidget {
  const RheGardesParJour({super.key, required this.vacations});
  final List<Fiche> vacations;

  @override
  Widget build(BuildContext context) => RhbEcoute(
      collections: const [rh2ColJoursFeries],
      construire: (ctx, c) {
        final feries = rhbActives(c, rh2ColJoursFeries);
        final r = rh2RepartitionParJour(vacations, feries);
        return CarteSigh(
            key: const Key('rhe:gardes-par-jour'),
            titre: 'Gardes : semaine, week-end et jours fériés',
            actions: [BoutonSigh(key: const Key('rhe:jours-feries'), libelle: 'Jours fériés', icone: LucideIcons.calendarDays, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => rheJoursFeries(ctx, c))],
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              DescListeSigh([
                ('En semaine', nombre(r.semaine)),
                ('Le week-end', nombre(r.weekend)),
                ('Un jour férié', feries.isEmpty ? 'Référentiel des jours fériés $rheARenseigner' : nombre(r.ferie)),
              ]),
            ]));
      });
}

// =====================================================================================================================
// CONTRATS : statut calculé, renouveler, résilier avec motif, avenants
// =====================================================================================================================

Widget rheStatutContrat(ContexteEcran c, Fiche contrat) =>
    rheBadge(rh2StatutsContrat, rh2StatutContrat(contrat, aujourdhui: rheAujourdhui(c), horizonJours: rheHorizonsContrat(c).last));

String rheStatutContratTexte(ContexteEcran c, Fiche contrat) =>
    rh2Libelle(rh2StatutsContrat, rh2StatutContrat(contrat, aujourdhui: rheAujourdhui(c), horizonJours: rheHorizonsContrat(c).last));

List<Widget> rheActionsContrat(BuildContext ctx, ContexteEcran c, Fiche contrat) {
  final col = c.magasin.collection('contrats');
  final resilie = contrat['statutContrat'] == 'resilie';
  return [
    if (c.droit.editer && !resilie)
      BoutonIcone(
          icone: LucideIcons.filePlus2,
          libelle: 'Ajouter un avenant',
          onPressed: () => rheSaisir(ctx,
              titre: 'Avenant au contrat ${contrat['reference']}',
              sousTitre: '${contrat['employe']}',
              cle: const Key('rhe:avenant-ok'),
              champs: const [
                ChampDef(nom: 'dateEffet', libelle: 'Date d’effet', type: TypeChamp.date, requis: true),
                ChampDef(nom: 'objet', libelle: 'Objet de l’avenant', type: TypeChamp.textarea, lignes: 3, requis: true, col: ColChamp.plein, aide: 'Ce que l’avenant modifie (poste, durée, horaires…).'),
              ],
              initial: const {'dateEffet': '', 'objet': ''},
              succes: 'Avenant enregistré.',
              enregistrer: (v) {
                final r = rh2ControlerAvenant(v, contrat: contrat);
                if (r != null) return r;
                final av = c.magasin.collection(rh2ColAvenants);
                av.inserer({
                  'statut': 'actif',
                  'reference': rheReference(c, 'rh.avenants', av.toutes),
                  'contratId': contrat['id'],
                  'contratReference': contrat['reference'],
                  'employeId': contrat['employeId'],
                  'dateEffet': v['dateEffet'],
                  'objet': '${v['objet']}'.trim(),
                  '_creePar': rheAuteur(c),
                  '_creeLe': rheInstant(c),
                }, prefixe: 'AVE');
                return null;
              })),
    if (c.droit.editer && !resilie && rhaVrai(contrat['dateFin']))
      BoutonIcone(
          icone: LucideIcons.refreshCw,
          libelle: 'Renouveler le contrat',
          onPressed: () => rheSaisir(ctx,
              titre: 'Renouveler le contrat ${contrat['reference']}',
              sousTitre: '${contrat['employe']} — fin actuelle : ${rheDate(contrat['dateFin'])}',
              cle: const Key('rhe:renouveler-ok'),
              champs: const [ChampDef(nom: 'nouvelleFin', libelle: 'Nouvelle date de fin', type: TypeChamp.date, requis: true, col: ColChamp.plein)],
              initial: const {'nouvelleFin': ''},
              libelle: 'Renouveler',
              icone: LucideIcons.refreshCw,
              succes: 'Contrat renouvelé.',
              enregistrer: (v) {
                final r = rh2RenouvelerContrat(contrat, nouvelleFin: v['nouvelleFin'], auteur: rheAuteur(c), instant: rheInstant(c));
                if (r.refus != null) return r.refus;
                col.mettreAJour(contrat['id'], r.patch);
                return null;
              })),
    if (c.droit.annuler && !resilie)
      BoutonIcone(
          icone: LucideIcons.fileX2,
          libelle: 'Résilier le contrat',
          onPressed: () => rheSaisir(ctx,
              titre: 'Résilier le contrat ${contrat['reference']}',
              sousTitre: '${contrat['employe']}',
              note: 'Le contrat résilié est conservé (rien n’est supprimé). La résiliation ne clôt pas le départ de l’agent : « Clôturer le départ » se fait à sa fiche.',
              cle: const Key('rhe:resilier-ok'),
              champs: const [
                ChampDef(nom: 'date', libelle: 'Date d’effet', type: TypeChamp.date, requis: true),
                ChampDef(nom: 'motif', libelle: 'Motif de la résiliation', type: TypeChamp.textarea, lignes: 2, requis: true, col: ColChamp.plein),
              ],
              initial: {'date': rheAujourdhui(c), 'motif': ''},
              libelle: 'Résilier',
              icone: LucideIcons.fileX2,
              succes: 'Contrat résilié.',
              enregistrer: (v) {
                final r = rh2ResilierContrat(contrat, date: v['date'], motif: v['motif'], auteur: rheAuteur(c));
                if (r.refus != null) return r.refus;
                col.mettreAJour(contrat['id'], r.patch);
                return null;
              })),
  ];
}

/// Le détail ajouté au tiroir d'un contrat : résiliation, renouvellements et avenants.
class RheVieContrat extends StatelessWidget {
  const RheVieContrat({super.key, required this.contrat});
  final Fiche contrat;

  @override
  Widget build(BuildContext context) => RhbEcoute(
      collections: const [rh2ColAvenants, 'contrats'],
      construire: (ctx, c) {
        final k = c.magasin.collection('contrats').parId(contrat['id']) ?? contrat;
        final avenants = [for (final a in rhbActives(c, rh2ColAvenants)) if (a['contratId'] == k['id']) a];
        final renouvellements = [for (final x in (k['renouvellements'] as List? ?? const [])) (x as Map).cast<String, Object?>()];
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DescListeSigh([
            ('Statut', rheStatutContrat(c, k)),
            if (rh2FinEssai(k) != null) ('Fin de la période d’essai', rheDate(rh2FinEssai(k))),
            if (k['statutContrat'] == 'resilie') ('Résiliation', 'Le ${rheDate(k['resilieLe'])} par ${k['resiliePar'] ?? '—'} — ${k['resiliationMotif'] ?? ''}'),
            for (final r in renouvellements) ('Renouvellement', 'Fin portée du ${rheDate(r['ancienneFin'])} au ${rheDate(r['nouvelleFin'])} par ${r['par'] ?? '—'}'),
          ]),
          const SizedBox(height: 12),
          const Text('Avenants', style: rhbCorps),
          if (avenants.isEmpty) const Padding(padding: EdgeInsets.only(top: 4), child: Text('Aucun avenant.', style: rhbPetit)),
          for (final a in avenants) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${a['reference']} — effet au ${rheDate(a['dateEffet'])} : ${a['objet']}', style: rhbPetit)),
        ]);
      });
}

// =====================================================================================================================
// CONGÉS : compteurs acquis / pris / restants, règles d'acquisition paramétrées, titre de congé
// =====================================================================================================================

void rheReglesConges(BuildContext ctx, ContexteEcran c) => rheReferentiel(ctx, c,
    titre: 'Règles d’acquisition des congés',
    collection: rh2ColDroitsConges,
    entite: 'Règle d’acquisition',
    prefixe: 'DCG',
    peutEcrire: c.droit.editer,
    note: 'Aucun nombre de jours n’est proposé par le logiciel : chaque règle se saisit d’après les textes que la clinique applique. Un type de congé sans règle affiche « acquis : $rheARenseigner ».',
    messageVide: 'Aucune règle d’acquisition : les jours acquis sont $rheARenseigner.',
    libelleAjout: 'Ajouter une règle',
    colonnes: [
      rheCol('nature', 'Type de congé', (f) => '${f['nature']}'),
      rheCol('joursParAn', 'Jours par an', (f) => rheNombre(f['joursParAn'] as num?), droite: true),
      rheCol('prorata', 'Année d’embauche', (f) => f['prorata'] == true ? 'Au prorata des mois entamés' : 'Droit entier'),
    ],
    champs: [
      ChampDef(nom: 'nature', libelle: 'Type de congé', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: rhaOptions(rhaNaturesConge)),
      const ChampDef(nom: 'joursParAn', libelle: 'Jours acquis par an', type: TypeChamp.nombre, requis: true),
      const ChampDef(nom: 'prorata', libelle: 'Au prorata des mois entamés l’année d’embauche', type: TypeChamp.case_),
    ],
    initial: const {'nature': '', 'joursParAn': '', 'prorata': false},
    controler: (v, ex) => rh2ControlerDroitConge(v, existants: ex),
    fiche: (v) => {'nature': v['nature'], 'joursParAn': rhaNum(v['joursParAn']), 'prorata': v['prorata'] == true},
    reference: (f) => 'Règle « ${f['nature']} »');

/// La carte des COMPTEURS de congés : un agent, une année, une ligne par type.
class RheCompteursConges extends StatefulWidget {
  const RheCompteursConges({super.key});
  @override
  State<RheCompteursConges> createState() => _RheCompteursCongesState();
}

class _RheCompteursCongesState extends State<RheCompteursConges> {
  String? _agent;
  ControleurFormulaire? _ctl;

  @override
  void dispose() {
    _ctl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RhbEcoute(
      collections: const ['conges', rh2ColDroitsConges, 'personnel'],
      construire: (ctx, c) {
        final agents = rhaAgents(c.magasin);
        final id = agents.any((a) => a['id'] == _agent) ? _agent : (agents.isEmpty ? null : '${agents.first['id']}');
        final agent = id == null ? null : rhaAgentPar(c.magasin, id);
        final annee = c.aujourdhui.year;
        final compteurs = agent == null
            ? const <Rh2CompteurConge>[]
            : rh2CompteursConges(employeId: id, conges: rhbActives(c, 'conges'), droits: rhbActives(c, rh2ColDroitsConges), annee: annee, dateEmbauche: agent['dateEmbauche']);
        final ctl = _ctl ??= (ControleurFormulaire([
          ChampDef(nom: 'agent', libelle: 'Agent', type: TypeChamp.select, recherche: true, col: ColChamp.plein, options: [for (final a in agents) OptionChamp('${a['id']}', '${a['nomComplet']}')])
        ], {'agent': id ?? ''})
          ..addListener(() {
            if (mounted && _ctl!['agent'] != _agent) setState(() => _agent = '${_ctl!['agent']}');
          }));
        return CarteSigh(
            key: const Key('rhe:compteurs-conges'),
            titre: 'Compteurs de congés $annee',
            actions: [
              BoutonSigh(key: const Key('rhe:regles-conges'), libelle: 'Règles d’acquisition', icone: LucideIcons.settings2, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => rheReglesConges(ctx, c)),
            ],
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 512), child: FormulaireSigh(key: const Key('rhe:compteurs-agent'), controleur: ctl)),
              const SizedBox(height: 12),
              if (compteurs.isEmpty)
                const VideSigh('Aucun congé ni règle d’acquisition pour cet agent cette année.', icone: LucideIcons.calendarOff)
              else
                TableauSigh(
                  key: const Key('rhe:compteurs-tableau'),
                  lignes: [
                    for (final k in compteurs) <String, Object?>{'id': k.nature, 'nature': k.nature, 'acquis': k.acquis, 'pris': k.pris, 'attente': k.enAttente, 'restants': k.restants}
                  ],
                  recherche: false,
                  exportable: false,
                  proposerImport: false,
                  taillePage: 12,
                  colonnes: [
                    rheCol('nature', 'Type de congé', (k) => '${k['nature']}'),
                    rheCol('acquis', 'Acquis (jours)', (k) => rheNombre(k['acquis'] as num?), droite: true),
                    rheCol('pris', 'Pris', (k) => rheNombre(k['pris'] as num?), droite: true),
                    rheCol('attente', 'En attente', (k) => rheNombre(k['attente'] as num?), droite: true),
                    rheCol('restants', 'Restants', (k) => rheNombre(k['restants'] as num?), droite: true),
                  ],
                ),
            ]));
      });
}

/// LE TITRE DE CONGÉ d'un congé accordé, signé « La Direction ».
PieceA4 rheTitreConge(ContexteEcran c, Fiche conge) => rhbPiece(c,
    titre: 'Titre de congé',
    sousTitre: '${conge['reference']} — ${conge['nature']}',
    cartouche: [
      ('Agent', '${conge['employe']}'),
      ('Matricule', '${conge['matricule']}'),
      ('Service', '${conge['service'] ?? '—'}'),
      ('Nature', '${conge['nature']}'),
      ('Du', rheDate(conge['dateDebut'])),
      ('Au', rheDate(conge['dateFin'])),
    ],
    blocs: [
      BlocTexte('${conge['employe']}, matricule ${conge['matricule']}, est autorisé(e) à s’absenter du ${rheDate(conge['dateDebut'])} au ${rheDate(conge['dateFin'])} inclus, soit ${conge['duree']} jour(s), au titre de : ${conge['nature']}.'),
      const BlocTexte('La reprise du service a lieu le premier jour ouvré suivant la date de fin. Le présent titre est à présenter à toute réquisition.', italique: true),
    ],
    signatures: [Signature('L’Agent', nom: '${conge['employe']}', mention: 'Pris connaissance', nomFige: true), rhbSignDaf]);

// =====================================================================================================================
// TABLEAU DE BORD RH : indicateurs ajoutés
// =====================================================================================================================

class RheIndicateursRh extends StatelessWidget {
  const RheIndicateursRh({super.key});

  @override
  Widget build(BuildContext context) => RhbEcoute(
      collections: const ['personnel', 'presences', 'planning', 'contrats', 'conges'],
      construire: (ctx, c) {
        final auj = rheAujourdhui(c), mois = auj.substring(0, 7);
        final personnel = rhbActives(c, 'personnel'), presences = rhbActives(c, 'presences'), contrats = rhbActives(c, 'contrats');
        final sexe = rh2RepartitionSexe(personnel);
        final abs = rh2Absenteisme(presences, mois);
        final gardes = rh2GardesPlanifieesRealisees(rhbActives(c, 'planning'), presences, mois, estGarde: (t) => '$t'.startsWith('garde'));
        final enAttente = rhbActives(c, 'conges').where((x) => x['statutConge'] == 'en_attente').length;
        return CarteSigh(
            key: const Key('rhe:indicateurs-rh'),
            titre: 'Suivi du mois et échéances',
            child: DescListeSigh([
              ('Effectif par sexe', [for (final e in sexe.entries) '${e.key} : ${nombre(e.value)}'].join(' — ')),
              ('Absentéisme du mois', abs.taux == null ? 'Non calculable (aucun pointage ce mois)' : '${pourcent(abs.taux)} (${nombre(abs.absences)} absence(s) sur ${nombre(abs.pointages)} pointage(s))'),
              ('Gardes du mois', '${nombre(gardes.realisees)} réalisée(s) sur ${nombre(gardes.planifiees)} planifiée(s)'),
              for (final h in rheHorizonsContrat(c)) ('Contrats à échéance sous $h jours', nombre(rh2ContratsAEcheance(contrats, aujourdhui: auj, jours: h).length)),
              ('Congés en attente de décision', nombre(enAttente)),
            ]));
      });
}

// =====================================================================================================================
// DOSSIER DE L'AGENT : départ, compte lié, contacts d'urgence, pièces
// =====================================================================================================================

const String rheColPieces = 'piecesPersonnel';

/// Les pièces attendues au dossier d'un agent (demande de la Direction du 06/12/2026).
const rheTypesPieces = <Rh2Choix>[Rh2Choix('cv', 'CV'), Rh2Choix('diplome', 'Diplôme'), Rh2Choix('cni', 'Pièce d’identité'), Rh2Choix('cnss', 'Attestation CNSS'), Rh2Choix('ifu', 'Attestation IFU')];

/// « CLÔTURER LE DÉPART » : date, motif, auteur. Cascade : contrats en cours résiliés, comptes utilisateur suspendus, badges retirés, droits M10 de l'agent ET de sa famille clos
/// PAR LA FONCTION M10. Rien n'est supprimé : tous les dossiers sont conservés. Si la fonction M10 refuse (autre que « déjà clos »), RIEN n'est écrit.
void rheCloturerDepart(BuildContext ctx, ContexteEcran c, Fiche agent) {
  rheSaisir(ctx,
      titre: 'Clôturer le départ',
      sousTitre: '${agent['nomComplet']} — matricule ${agent['matricule']}',
      note: 'À l’enregistrement : les contrats en cours sont résiliés, le compte utilisateur est suspendu, le badge est retiré et les droits de l’assurance du personnel de l’agent et de sa famille sont clos à la date. Les dossiers sont conservés.',
      cle: const Key('rhe:depart-ok'),
      champs: const [
        ChampDef(nom: 'date', libelle: 'Date de sortie', type: TypeChamp.date, requis: true),
        ChampDef(nom: 'motif', libelle: 'Motif du départ', type: TypeChamp.textarea, lignes: 2, requis: true, col: ColChamp.plein),
      ],
      initial: {'date': rheAujourdhui(c), 'motif': ''},
      libelle: 'Clôturer le départ',
      icone: LucideIcons.logOut,
      enregistrer: (v) {
        final m = c.magasin;
        final courant = m.collection('personnel').parId(agent['id']) ?? agent;
        final r = rh2PlanCloturerDepart(
            agent: courant,
            date: v['date'],
            motif: v['motif'],
            auteur: rheAuteur(c),
            instant: rheInstant(c),
            contrats: m.collection('contrats').actives,
            utilisateurs: m.collection('utilisateurs').actives,
            badges: m.collection('badges').actives);
        if (r.refus != null) return r.refus;
        final p = r.plan!;
        final m10 = AssurancePersonnelPoste(m).cloturer('${agent['id']}', date: p.date, motif: p.motif, auteur: rheAuteur(c));
        if (m10.refus != null && m10.refus!.code != 'M10_DROITS_DEJA_CLOS') return RefusRh2(m10.refus!.code, m10.refus!.motif, m10.refus!.geste);
        for (final x in p.contrats) {
          m.collection('contrats').mettreAJour(x.id, x.patch);
        }
        for (final x in p.comptes) {
          m.collection('utilisateurs').mettreAJour(x.id, x.patch);
        }
        for (final x in p.badges) {
          m.collection('badges').mettreAJour(x.id, x.patch);
        }
        m.collection('personnel').mettreAJour(agent['id'], p.agent);
        m.journaliser('Clôture du départ', 'M10', 'Personnel', '${agent['matricule'] ?? agent['id']}', null,
            {'date': p.date, 'motif': p.motif, 'contratsResilies': p.contrats.length, 'comptesSuspendus': p.comptes.length, 'badgesRetires': p.badges.length, 'ayantsDroitClos': m10.membres});
        ToastsSigh.afficher(ctx, 'Départ clôturé.',
            type: TypeToast.succes,
            detail: '${p.contrats.length} contrat(s) résilié(s), ${p.comptes.length} compte(s) suspendu(s), ${p.badges.length} badge(s) retiré(s), droits M10 clos (${m10.membres} ayant(s) droit).');
        return null;
      });
}

/// L'onglet « Dossier » de la fiche d'un agent : départ, compte utilisateur lié, contacts d'urgence, pièces.
class OngletDossierAgent extends StatelessWidget {
  const OngletDossierAgent({super.key, required this.agent, required this.c, required this.ctx});
  final Fiche agent;
  final ContexteEcran c;
  final BuildContext ctx;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([for (final n in ['personnel', 'utilisateurs', rheColPieces]) c.magasin.collection(n)]),
      builder: (context, _) {
        final e = c.magasin.collection('personnel').parId(agent['id']) ?? agent;
        final comptes = [for (final u in c.magasin.collection('utilisateurs').actives) if (u['employeId'] == e['id']) u];
        final contacts = [for (final x in (e['contactsUrgence'] as List? ?? const [])) (x as Map).cast<String, Object?>()];
        final pieces = [for (final p in c.magasin.collection(rheColPieces).actives) if (p['employeId'] == e['id']) p];
        final clos = '${e['departClotureLe'] ?? ''}'.isNotEmpty;
        return rhbEspace([
          CarteSigh(
              key: const Key('rhe:depart'),
              titre: 'Départ de l’agent',
              actions: [
                if (!clos && c.droit.editer)
                  BoutonSigh(key: const Key('rhe:cloturer-depart'), libelle: 'Clôturer le départ', icone: LucideIcons.logOut, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => rheCloturerDepart(ctx, c, e)),
              ],
              child: clos
                  ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      DescListeSigh([('Date de sortie', rheDate(e['dateSortie'])), ('Motif', '${e['motifSortie'] ?? ''}')]),
                      const SizedBox(height: 8),
                      Text('Départ clôturé par ${e['departCloturePar'] ?? '—'}. Les dossiers sont conservés : contrats, présences, évaluations et dossier médical restent consultables.', style: rhbPetit),
                    ])
                  : const Text('Agent en poste : aucun départ clôturé.', style: rhbPetit)),
          CarteSigh(
              key: const Key('rhe:compte-lie'),
              titre: 'Compte utilisateur lié',
              child: comptes.isEmpty
                  ? const Text('Aucun compte utilisateur n’est rattaché à cet agent.', style: rhbPetit)
                  : DescListeSigh([
                      for (final u in comptes) ...[
                        ('Identifiant', '${u['identifiant']}'),
                        ('Rôle', '${u['role']}'),
                        ('État', u['actif'] == false ? BadgeSigh('${u['suspenduLe'] ?? ''}'.isEmpty ? 'Inactif' : 'Suspendu le ${rheDate(u['suspenduLe'])}', ton: TonSigh.danger) : const BadgeSigh('Actif', ton: TonSigh.succes)),
                      ]
                    ])),
          CarteSigh(
              key: const Key('rhe:contacts-urgence'),
              titre: 'Contacts d’urgence',
              actions: [
                if (c.droit.editer)
                  BoutonSigh(
                      key: const Key('rhe:contact-ajouter'),
                      libelle: 'Ajouter un contact',
                      icone: LucideIcons.plus,
                      taille: TailleBouton.sm,
                      variante: VarianteBouton.secondaire,
                      onPressed: () => rheSaisir(ctx,
                          titre: 'Contact d’urgence',
                          sousTitre: '${e['nomComplet']}',
                          cle: const Key('rhe:contact-ok'),
                          champs: const [
                            ChampDef(nom: 'nom', libelle: 'Nom et prénom', requis: true, col: ColChamp.plein),
                            ChampDef(nom: 'lien', libelle: 'Lien avec l’agent', requis: true),
                            ChampDef(nom: 'telephone', libelle: 'Téléphone', type: TypeChamp.tel, requis: true),
                          ],
                          initial: const {'nom': '', 'lien': '', 'telephone': ''},
                          succes: 'Contact d’urgence enregistré.',
                          enregistrer: (v) {
                            c.magasin.collection('personnel').mettreAJour(e['id'], {
                              'contactsUrgence': [...contacts, {'nom': '${v['nom']}'.trim(), 'lien': '${v['lien']}'.trim(), 'telephone': '${v['telephone']}'.trim(), 'ajouteLe': rheAujourdhui(c)}]
                            });
                            return null;
                          })),
              ],
              child: contacts.isEmpty
                  ? const Text('Aucun contact d’urgence renseigné.', style: rhbPetit)
                  : DescListeSigh([for (final x in contacts) ('${x['lien']}', '${x['nom']} — ${x['telephone']}')])),
          CarteSigh(
              key: const Key('rhe:pieces'),
              titre: 'Pièces du dossier',
              actions: [
                if (c.droit.editer)
                  BoutonSigh(
                      key: const Key('rhe:piece-ajouter'),
                      libelle: 'Enregistrer une pièce',
                      icone: LucideIcons.filePlus2,
                      taille: TailleBouton.sm,
                      variante: VarianteBouton.secondaire,
                      onPressed: () => rheSaisir(ctx,
                          titre: 'Pièce du dossier',
                          sousTitre: '${e['nomComplet']}',
                          cle: const Key('rhe:piece-ok'),
                          champs: [
                            ChampDef(nom: 'type', libelle: 'Pièce', type: TypeChamp.select, requis: true, options: rheOptions(rheTypesPieces)),
                            const ChampDef(nom: 'date', libelle: 'Date de remise', type: TypeChamp.date, requis: true),
                            const ChampDef(nom: 'intitule', libelle: 'Intitulé ou numéro', requis: true, col: ColChamp.plein),
                          ],
                          initial: {'type': '', 'date': rheAujourdhui(c), 'intitule': ''},
                          succes: 'Pièce enregistrée.',
                          enregistrer: (v) {
                            c.magasin.collection(rheColPieces).inserer(
                                {'statut': 'actif', 'employeId': e['id'], 'type': v['type'], 'date': v['date'], 'intitule': '${v['intitule']}'.trim(), '_creePar': rheAuteur(c), '_creeLe': rheInstant(c)},
                                prefixe: 'PPE');
                            return null;
                          })),
              ],
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DescListeSigh([
                  for (final t in rheTypesPieces)
                    (
                      t.label,
                      pieces.any((p) => p['type'] == t.id)
                          ? [for (final p in pieces) if (p['type'] == t.id) '${p['intitule']} (remise le ${rheDate(p['date'])})'].join(' ; ')
                          : const BadgeSigh('Non remise', ton: TonSigh.attention)
                    )
                ]),
                const SizedBox(height: 12),
                // LE FICHIER NUMÉRISÉ de chaque pièce (Direction, 06/12/2026) : la numérisation du poste, famille « personnel » ; le fichier part chez la mère sous son nom normalisé.
                RhfPiecesAgent(agent: e, c: c),
              ])),
          // LA PHOTOGRAPHIE de l'agent (Direction, 06/12/2026) : reprise sur le badge émis ensuite.
          RhfPhotoAgent(agent: e, c: c),
        ]);
      });
}

// =====================================================================================================================
// BADGE : QR SIGNÉ par une clé du poste
// =====================================================================================================================

const String rheColSecrets = 'secretsRh';

/// Le refus nommé d'un poste rattaché qui n'a pas encore reçu la clé de la clinique.
const String rheCodeCleBadgesAbsente = 'BADGE_CLE_ABSENTE';
const RefusRh2 rheRefusCleBadgesAbsente = RefusRh2(rheCodeCleBadgesAbsente, 'La clé de signature des badges de la clinique n’est pas encore arrivée sur ce poste : il n’en tire pas une seconde.',
    'Synchroniser ce poste avec la mère (la clé y est tirée au premier badge), puis émettre le badge.');
const String _idCleBadges = 'CLE-BADGES';

/// LA CLÉ DE VÉRIFICATION DES BADGES : tirée au hasard à la première signature, rangée au magasin (base chiffrée du poste), jamais affichée ni journalisée. `creer: false` : lecture
/// seule (vérification) — `null` tant qu'aucun badge n'a été signé sur cette base.
String? rheCleBadges(Magasin m, {bool creer = true}) {
  final col = m.collection(rheColSecrets);
  final f = col.parId(_idCleBadges);
  // 10/12/2026 : la clé est rangée CHIFFRÉE par la clé de la clinique (`valeurChiffree`) ; déchiffrée ici, en mémoire, au moment de signer ou de vérifier (`SecretsClinique`).
  final lue = SecretsClinique.valeur(rheColSecrets, f);
  if (lue.isNotEmpty) return lue;
  // Une clé rangée que ce poste ne sait pas lire n'est JAMAIS remplacée par une seconde (les badges déjà signés resteraient invérifiables) : refus, comme sans clé.
  if (f != null && '${f[SecretsClinique.champ] ?? ''}'.isNotEmpty) return null;
  // LA CLÉ EST CELLE DE LA CLINIQUE (Direction, 06/12/2026) : tirée par la mère (ou un poste autonome), diffusée CHIFFRÉE aux postes desktop comme configuration (famille R,
  // `collectionsConfiguration`), jamais vers un téléphone. Un fileul rattaché n'en tire JAMAIS une seconde : sans clé reçue, l'émission est refusée (`rheCodeCleBadgesAbsente`).
  if (!creer || ServiceInstallation.de(m).rattache) return null;
  final alea = Random.secure();
  final cle = [for (var i = 0; i < 32; i++) alea.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  col.ajouterSansJournal({'id': _idCleBadges, 'statut': 'actif', ...SecretsClinique.champsPour(rheColSecrets, _idCleBadges, cle)});
  return cle;
}

/// LE RENOUVELLEMENT DE LA CLÉ DES BADGES (décision de l'utilisateur du 10/12/2026, V-SEC-1012-PURGE) : une nouvelle clé, tirée au hasard, rangée CHIFFRÉE (`SecretsClinique`), diffusée
/// aux postes desktop comme la précédente ; elle ne se tire qu'à la MÈRE (ou sur un poste sans clinique), par le détenteur du geste « Régler le personnel » ([gesteRhRegler]). Le geste est
/// tracé (jamais la valeur). Les badges signés par l'ancienne clé ne se vérifient plus : ils sont MARQUÉS à rééditer (`jetonPerimeLe`) et rendus, pour la liste à l'écran.
({RefusRh2? refus, List<Fiche> aRerediter}) rheRenouvelerCleBadges(Magasin m, {required String motif, DateTime? maintenant}) {
  if (ServiceInstallation.de(m).rattache) {
    return (
      refus: const RefusRh2('CONFIGURATION_DE_LA_MERE', 'La clé des badges se renouvelle à la mère : ce poste la reçoit par la synchronisation.', 'Renouveler la clé sur le poste mère.'),
      aRerediter: const <Fiche>[]
    );
  }
  if (motif.trim().isEmpty) return (refus: const RefusRh2('MOTIF_REQUIS', 'Le renouvellement de la clé des badges exige un motif.', 'Dire pourquoi (fin des essais, carte perdue, soupçon de fuite…).'), aRerediter: const <Fiche>[]);
  final alea = Random.secure();
  final cle = [for (var i = 0; i < 32; i++) alea.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  final col = m.collection(rheColSecrets);
  final champs = SecretsClinique.champsPour(rheColSecrets, _idCleBadges, cle);
  if (col.parId(_idCleBadges) == null) {
    col.ajouterSansJournal({'id': _idCleBadges, 'statut': 'actif', ...champs});
  } else {
    col.mettreAJour(_idCleBadges, champs, journaliser: false);
  }
  final quand = (maintenant ?? m.horloge()).toIso8601String();
  final badges = m.collection('badges');
  final aRerediter = <Fiche>[];
  for (final b in List<Fiche>.of(badges.toutes)) {
    if (b['statut'] == 'archive' || '${b['jeton'] ?? ''}'.isEmpty) continue;
    badges.mettreAJour(b['id'], {'jetonPerimeLe': quand}, journaliser: false);
    aRerediter.add(badges.parId(b['id'])!);
  }
  m.journaliser('Clé des badges renouvelée', 'M10', 'Badges', 'CLE-BADGES', null, {'motif': motif, 'badges à rééditer': aRerediter.length, 'clé': 'nouvelle (jamais affichée)'});
  return (refus: null, aRerediter: aRerediter);
}

/// Les badges à rééditer (signés par une clé renouvelée depuis).
List<Fiche> rheBadgesARerediter(Magasin m) => [for (final b in m.collection('badges').toutes) if (b['statut'] != 'archive' && '${b['jetonPerimeLe'] ?? ''}'.isNotEmpty) b];

/// RÉÉDITE un badge : son jeton est recalculé avec la clé en vigueur, la marque « à rééditer » tombe. Rend `false` sans clé (refus [rheRefusCleBadgesAbsente] à dire).
bool rheReediterBadge(Magasin m, Fiche badge) {
  final cle = rheCleBadges(m, creer: false);
  if (cle == null) return false;
  m.collection('badges').mettreAJour(badge['id'], {'jeton': rh2JetonBadge(cle, rhcBadgeQR(badge)), 'jetonPerimeLe': null}, journaliser: false);
  return true;
}

/// La charge du QR d'un badge, SIGNÉE : `<charge>|SIG:<jeton>`. Si la charge signée dépasse ce que le QR du poste sait porter, la charge nue est rendue (l'aperçu le dira « non signé »).
String rheQrBadgeSigne(Magasin m, Fiche badge) {
  final charge = rhcBadgeQR(badge);
  final cle = rheCleBadges(m);
  if (cle == null) return charge;
  final signe = rh2SignerQr(cle, charge);
  return rhcQrAcceptable(signe) ? signe : charge;
}

/// Le verdict d'un texte scanné ou saisi : la charge sans son jeton (à passer à la lecture du badge) et l'état de la signature.
({String charge, String verdict, RefusRh2? refus}) rheVerifierQrBadge(Magasin m, Object? texte) {
  final l = rh2LireQrSigne(texte);
  final cle = rheCleBadges(m, creer: false);
  if (l.jeton == null) return (charge: l.charge, verdict: 'absente', refus: null);
  if (cle == null) {
    return (
      charge: l.charge,
      verdict: 'invalide',
      refus: const RefusRh2('BADGE_CLE_ABSENTE', 'Ce poste ne détient pas la clé de vérification des badges : le jeton ne peut pas être contrôlé ici.', 'Vérifier le badge sur le poste qui l’a émis, ou par son numéro de série.')
    );
  }
  final v = rh2VerifierSignature(cle, texte);
  return (charge: l.charge, verdict: v.verdict, refus: v.refus);
}

/// LE BANDEAU de la signature : vert (jeton valide), rouge (jeton faux ou incontrôlable), attention (badge sans jeton, à rééditer).
Widget rheBandeauSignature(({String charge, String verdict, RefusRh2? refus}) v) => switch (v.verdict) {
      'valide' => const NoteSigh(key: Key('rhe:signature-valide'), 'Jeton de vérification VALIDE : ce badge a bien été émis par ce poste.', ton: TonSigh.succes, icone: LucideIcons.shieldCheck),
      'invalide' => NoteSigh(key: const Key('rhe:signature-invalide'), '${v.refus?.motif ?? 'Jeton de vérification INVALIDE.'} ${v.refus?.geste ?? ''}', ton: TonSigh.danger, icone: LucideIcons.shieldAlert),
      _ => const NoteSigh(
          key: Key('rhe:signature-absente'),
          'Aucun jeton de vérification : numéro saisi à la main, ou badge émis avant la signature des badges. Il ne prouve rien par lui-même ; le rééditer pour obtenir un QR signé.',
          ton: TonSigh.attention,
          icone: LucideIcons.shieldQuestion),
    };

/// L'HISTORIQUE DES CONTRÔLES de badge : les dernières vérifications, lues au journal d'audit (chaque vérification y est déjà écrite, RG-12) — aucun second registre.
class RheHistoriqueControles extends StatelessWidget {
  const RheHistoriqueControles({super.key, this.nombre = 20});
  final int nombre;

  @override
  Widget build(BuildContext context) => RhbEcoute(
      collections: const ['audit'],
      construire: (ctx, c) {
        final l = [
          for (final a in c.magasin.collection('audit').toutes)
            if (a['ecran'] == 'm10-badges-verification' && a['action'] == 'Vérification de badge') a
        ]..sort((a, b) => '${b['dateHeure']}'.compareTo('${a['dateHeure']}'));
        return CarteSigh(
            key: const Key('rhe:historique-controles'),
            titre: 'Historique des contrôles',
            child: l.isEmpty
                ? const VideSigh('Aucun contrôle de badge enregistré.', icone: LucideIcons.history)
                : MiniTableauSigh(colonnes: [
                    ColonneMini('Date', (a) => '${rheDate(a['dateHeure'])} ${'${a['dateHeure']}'.length >= 16 ? '${a['dateHeure']}'.substring(11, 16) : ''}'),
                    ColonneMini('Badge', (a) => '${a['reference'] ?? '—'}'),
                    ColonneMini('Agent', (a) => '${a['cible'] ?? '—'}'),
                    ColonneMini('Verdict', (a) => '${a['motif'] ?? '—'}'),
                    ColonneMini('Contrôlé par', (a) => '${a['utilisateur'] ?? '—'}'),
                  ], lignes: l.take(nombre).toList()));
      });
}
