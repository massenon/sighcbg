import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../donnees/mes_poste.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'rha_commun.dart';
import 'rhb_circuit.dart';
import 'rhb_commun.dart';
import 'rhe_commun.dart';

/// SECOND LOT DE COMPLÉMENTS RH (Direction, 06/12/2026, « Ce qui reste » de `docs/modifications/rh-v2-06-12.md`) : planning dupliqué et publié, lot mensuel des primes et export
/// vers la paie, demandes de « Mon espace », pointage du jour et absences justifiées, heures prévues contre réalisées, états des permanences, campagnes d'évaluation, journal des
/// vacations des prestataires. Chaque brique s'AJOUTE à un écran existant par un point d'accroche court ; les règles sont au domaine (`rh2_complements.dart`).

String _moisDe(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

/// Les mois d'une année glissante (le courant en tête, jusqu'au même mois de l'an passé), pour les listes de choix du mois.
List<OptionChamp> rhfOptionsMois(DateTime auj) => [
      for (var d = DateTime(auj.year, auj.month); !d.isBefore(DateTime(auj.year - 1, auj.month)); d = DateTime(d.year, d.month - 1)) OptionChamp(_moisDe(d), moisAnnee(d))
    ];

// =====================================================================================================================
// PLANNING : dupliquer la semaine, publier la semaine
// =====================================================================================================================

/// Peut-on écrire le planning (droit d'écrire l'écran ET geste d'encadrement) ? Sans lui, « Dupliquer » et « Publier » sont ABSENTS.
bool rhfPeutPlanifier(ContexteEcran c) => c.droit.editer && gestePeutEcran(c, gesteRhEncadrer);

/// Le badge de l'état de publication d'une semaine (non publiée, publiée, modifiée depuis).
Widget rhfEtatPublication(ContexteEcran c, String lundi) {
  final etat = rh2EtatPublication(lundi, rhbActives(c, 'planning'), rhbActives(c, rh2ColPublications));
  final p = rh2PublicationEnVigueur(lundi, rhbActives(c, rh2ColPublications));
  final texte = p == null ? rh2Libelle(rh2EtatsPublication, etat) : '${rh2Libelle(rh2EtatsPublication, etat)} (version ${p['version']}, ${rheDate(p['publieLe'])})';
  return BadgeSigh(texte, key: const Key('rhf:etat-publication'), ton: rhbTon(rh2Ton(rh2EtatsPublication, etat)));
}

/// Les deux commandes ajoutées à la grille du planning. [lundi] : le lundi de la semaine affichée.
List<Widget> rhfCommandesPlanning(BuildContext ctx, ContexteEcran c, DateTime premierJour) {
  final lundi = rh2LundiDe(premierJour);
  return [
    rhfEtatPublication(c, lundi),
    if (rhfPeutPlanifier(c)) ...[
      BoutonSigh(
          key: const Key('rhf:dupliquer-semaine'),
          libelle: 'Dupliquer la semaine',
          icone: LucideIcons.copy,
          taille: TailleBouton.sm,
          variante: VarianteBouton.secondaire,
          onPressed: () => rhfDupliquerSemaine(ctx, c, lundi)),
      BoutonSigh(key: const Key('rhf:publier-semaine'), libelle: 'Publier', icone: LucideIcons.send, taille: TailleBouton.sm, onPressed: () => rhfPublierSemaine(ctx, c, lundi)),
    ],
  ];
}

/// DUPLIQUER LA SEMAINE : les vacations validées de la semaine source sont posées sur la semaine cible par la voie ordinaire (`poserVacation` : repos, régime, congé, sortie).
/// Rien n'est écrasé ; chaque jour écarté ou refusé est nommé dans le bilan.
void rhfDupliquerSemaine(BuildContext ctx, ContexteEcran c, String lundi) {
  final suivant = rh2JoursSemaine(lundi).isEmpty ? '' : rh2LundiDe(DateTime.parse(lundi).add(const Duration(days: 7)));
  rheSaisir(ctx,
      titre: 'Dupliquer la semaine',
      note: 'Les vacations VALIDÉES de la semaine recopiée sont posées sept jours plus loin. Rien n’est écrasé : un jour déjà occupé, un congé accordé, un agent sorti ou un repos obligatoire écarte la vacation, et le bilan le dit.',
      cle: const Key('rhf:dupliquer-ok'),
      champs: const [
        ChampDef(nom: 'source', libelle: 'Semaine recopiée (un jour de la semaine)', type: TypeChamp.date, requis: true),
        ChampDef(nom: 'cible', libelle: 'Semaine de destination (un jour de la semaine)', type: TypeChamp.date, requis: true),
      ],
      initial: {'source': lundi, 'cible': suivant},
      libelle: 'Dupliquer',
      icone: LucideIcons.copy,
      enregistrer: (v) {
        final p = rhbPlanningPoste(c);
        final r = rh2DupliquerSemaine(
            lundiSource: v['source'],
            lundiCible: v['cible'],
            planning: rhbActives(c, 'planning'),
            personnel: c.magasin.collection('personnel').toutes,
            conges: rhbActives(c, 'conges'),
            deTravail: (t) => (rhbTypePlanning(t)?.duree ?? 0) > 0,
            publications: rhbActives(c, rh2ColPublications));
        if (r.refus != null) return r.refus;
        var posees = 0;
        final refusees = <String>[...r.ecartees.map((e) => '${rheDate(e.date)} ${e.employe} : ${e.motif}')];
        // VD-17 (Direction, 08/12/2026) : le message ne nomme aucun agent ; il dit combien sont concernés, et « Voir » ouvre le bilan nominatif.
        final agentsEcartes = <String>{...r.ecartees.map((e) => e.employe)};
        for (final l in r.aPoser) {
          final res = p.poserVacation(employeId: l.employeId, date: l.date, type: l.type, observation: 'Semaine dupliquée');
          if (res['ok'] == true) {
            posees++;
          } else {
            refusees.add('${rheDate(l.date)} ${l.employe} : ${res['motif']}');
            agentsEcartes.add(l.employe);
          }
        }
        c.magasin.journaliser('Duplication de semaine', 'M10', 'Planning', 'Semaine du ${rheDate(rh2LundiDe(v['cible']))}', null,
            {'source': rh2LundiDe(v['source']), 'cible': rh2LundiDe(v['cible']), 'posees': posees, 'ecartees': refusees.length});
        ToastsSigh.afficher(ctx, '$posees vacation(s) posée(s), ${refusees.length} écartée(s).',
            type: refusees.isEmpty ? TypeToast.succes : TypeToast.attention,
            detail: refusees.isEmpty ? null : '${agentsEcartes.length == 1 ? '1 agent concerné' : '${agentsEcartes.length} agent(s) concerné(s)'} : « Voir » donne le bilan jour par jour.',
            voir: refusees.isEmpty
                ? null
                : () {
                    if (!ctx.mounted) return;
                    afficherModale<void>(ctx,
                        titre: 'Vacations écartées',
                        sousTitre: '${refusees.length} vacation(s), semaine du ${rheDate(rh2LundiDe(v['cible']))}',
                        corps: Column(
                            key: const Key('rhf:bilan-ecartees'),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [for (final x in refusees) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(x))]));
                  });
        return null;
      });
}

/// PUBLIER LA SEMAINE : la publication (versionnée, collection `publicationsPlanning`) annonce aux agents le planning VALIDÉ de la semaine ; elle ne change aucune vacation.
void rhfPublierSemaine(BuildContext ctx, ContexteEcran c, String lundi) {
  rheSaisir(ctx,
      titre: 'Publier la semaine',
      note: 'La publication fige l’empreinte du planning validé de la semaine et l’annonce aux agents (« Mon espace »). Une semaine modifiée après sa publication est signalée « modifiée » et se republie (version suivante).',
      cle: const Key('rhf:publier-ok'),
      champs: const [ChampDef(nom: 'semaine', libelle: 'Semaine (un jour de la semaine)', type: TypeChamp.date, requis: true, col: ColChamp.plein)],
      initial: {'semaine': lundi},
      libelle: 'Publier',
      icone: LucideIcons.send,
      enregistrer: (v) {
        final col = c.magasin.collection(rh2ColPublications);
        final r = rh2PublierSemaine(lundi: v['semaine'], planning: rhbActives(c, 'planning'), publications: col.actives, auteur: rheAuteur(c), instant: rheInstant(c));
        if (r.refus != null) return r.refus;
        col.inserer({'statut': 'actif', ...r.publication!, '_creePar': rheAuteur(c), '_creeLe': rheInstant(c)}, prefixe: 'PUB');
        c.magasin.journaliser('Publication du planning', 'M10', 'Planning', 'Semaine du ${rheDate(r.publication!['semaine'])}', null,
            {'version': r.publication!['version'], 'vacations': r.publication!['vacations']});
        ToastsSigh.afficher(ctx, 'Semaine du ${rheDate(r.publication!['semaine'])} publiée (version ${r.publication!['version']}).', type: TypeToast.succes);
        return null;
      });
}

// =====================================================================================================================
// PRIMES : lot mensuel (import, rendement et indemnités, validation verrouillée) et export vers la paie
// =====================================================================================================================

/// L'EXPORT VERS LA PAIE, lu par le module de paie : les primes du mois [mois] (« AAAA-MM ») de l'agent [employeId] (ou de tous) telles que le lot VALIDÉ les a figées.
/// `valide: false` tant que le lot n'est pas validé (la paie ne lit jamais un brouillon). Aucun recalcul : la photographie du lot fait foi.
({bool valide, String? reference, List<Rh2PrimePaie> lignes}) rhfPrimesPourPaie(Magasin m, String mois, {Object? employeId}) =>
    rh2PrimesPourPaie(m.collection(rh2ColLotsPrimes).actives, mois: mois, employeId: employeId);

/// La carte du LOT MENSUEL des primes, sous les primes acquises.
class RhfLotPrimes extends StatefulWidget {
  const RhfLotPrimes({super.key});
  @override
  State<RhfLotPrimes> createState() => _RhfLotPrimesState();
}

class _RhfLotPrimesState extends State<RhfLotPrimes> {
  ControleurFormulaire? _ctl;
  String? _mois;

  @override
  void dispose() {
    _ctl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RhbEcoute(
      collections: const [rh2ColLotsPrimes, rh2ColPrimesVariables, 'planning', 'personnel', 'grillePrimes'],
      construire: (ctx, c) {
        final mois = _mois ??= _moisDe(c.aujourdhui);
        final ctl = _ctl ??= (ControleurFormulaire([ChampDef(nom: 'mois', libelle: 'Mois du lot', type: TypeChamp.select, options: rhfOptionsMois(c.aujourdhui))], {'mois': mois})
          ..addListener(() {
            if (mounted && '${_ctl!['mois']}' != _mois) setState(() => _mois = '${_ctl!['mois']}');
          }));
        final lots = rhbActives(c, rh2ColLotsPrimes);
        final lot = rh2LotPrimesDuMois(lots, mois);
        final valide = lot?['etat'] == 'valide';
        final variables = [for (final v in rhbActives(c, rh2ColPrimesVariables)) if (rh2Mois(v['mois']) == mois) v];
        final lignes = [for (final l in (lot?['lignesGardes'] as List? ?? const [])) (l as Map).cast<String, Object?>()];
        final peutValider = gestePeutEcran(c, gesteRhValiderRemuneration);
        return CarteSigh(
            key: const Key('rhf:lot-primes'),
            titre: 'Lot mensuel des primes',
            actions: [
              BadgeSigh(lot == null ? 'Aucun lot' : rh2Libelle(rh2EtatsLotPrimes, lot['etat']), ton: lot == null ? TonSigh.neutre : rhbTon(rh2Ton(rh2EtatsLotPrimes, lot['etat']))),
              if (c.droit.editer && !valide) ...[
                BoutonSigh(
                    key: const Key('rhf:importer-gardes'),
                    libelle: 'Importer depuis les statistiques de garde',
                    icone: LucideIcons.download,
                    taille: TailleBouton.sm,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => _importer(ctx, c, mois)),
                BoutonSigh(key: const Key('rhf:prime-ajouter'), libelle: 'Ajouter une prime', icone: LucideIcons.plus, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _ajouter(ctx, c, mois)),
              ],
              if (peutValider && lot != null && !valide)
                BoutonSigh(key: const Key('rhf:valider-lot'), libelle: 'Valider le lot', icone: LucideIcons.lock, taille: TailleBouton.sm, onPressed: () => _valider(ctx, c, lot, variables)),
            ],
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 320), child: FormulaireSigh(controleur: ctl)),
              const SizedBox(height: 8),
              NoteSigh(valide
                  ? 'Lot validé le ${rheDate(lot!['valideLe'])} par ${lot['validePar']} : il est VERROUILLÉ. La paie lit cette photographie, jamais un recalcul.'
                  : 'Le lot réunit les primes de garde et de permanence IMPORTÉES du planning validé et les primes de rendement et indemnités SAISIES (aucun montant proposé). Validé par un autre agent que celui qui l’a préparé, il se verrouille et part à la paie.'),
              const SizedBox(height: 12),
              DescListeSigh([
                ('Import du planning', lot == null || lot['importeLe'] == null ? 'Non fait' : 'Le ${rheDate(lot['importeLe'])} par ${lot['importePar']} — ${nombre(lignes.length)} agent(s)'),
                ('Primes de garde et de permanence', money(lignes.fold<num>(0, (a, l) => a + rh2TotalLigneGardes(l)))),
                ('Primes de rendement et indemnités', '${nombre(variables.length)} ligne(s) — ${money(variables.fold<num>(0, (a, v) => a + rhaNum(v['montant'])))}'),
                if (valide) ('Total figé', money(lot!['total'])),
              ]),
              const SizedBox(height: 12),
              if (variables.isEmpty)
                const Text('Aucune prime de rendement ni indemnité saisie pour ce mois.', style: rhbPetit)
              else
                MiniTableauSigh(colonnes: [
                  ColonneMini('Agent', (v) => '${v['employe']}'),
                  ColonneMini('Type', (v) => rh2Libelle(rh2TypesPrimeVariable, v['type'])),
                  ColonneMini('Intitulé', (v) => '${v['libelle']}'),
                  ColonneMini('Montant', (v) => money(v['montant'], avecDevise: false), droite: true),
                  ColonneMini('Motif', (v) => '${v['motif']}'),
                ], lignes: variables),
            ]));
      });

  void _importer(BuildContext ctx, ContexteEcran c, String mois) {
    final an = int.parse(mois.substring(0, 4)), mo = int.parse(mois.substring(5, 7));
    final planning = rhbPlanningPoste(c);
    final acquises = rhbPrimesAcquises(
        personnelActif: rhbActives(c, 'personnel'),
        planningActif: rhbActives(c, 'planning'),
        grille: rhbActives(c, 'grillePrimes'),
        historique: rhbActives(c, 'historiquePrimes'),
        designations: rhbActives(c, 'beneficiairesPrimes'),
        date: rh2Jour(DateTime(an, mo + 1, 0)),
        annee: an,
        mois: mo,
        honoraireRegimeDe: (e) => planning.honoraireMois(e, an, mo).montant);
    final col = c.magasin.collection(rh2ColLotsPrimes);
    final r = rh2ImporterPrimesGardes(
        mois: mois,
        acquises: [
          for (final x in acquises)
            {
              'employeId': x.id, 'matricule': x.matricule, 'employe': x.employe, 'gardes': x.gardes, 'primeGarde': x.primeGarde, 'permanences': x.permanences,
              'primePermanence': x.primePermanence, 'primesFixes': x.primesFixes, 'honoraireRegime': x.honoraireRegime,
            }
        ],
        lots: col.actives,
        auteur: rheAuteur(c),
        instant: rheInstant(c));
    if (r.refus != null) return rheRefus(ctx, r.refus!);
    final lot = rh2LotPrimesDuMois(col.actives, mois);
    if (lot == null) {
      col.inserer({'statut': 'actif', ...r.patch!, '_creePar': rheAuteur(c), '_creeLe': rheInstant(c)}, prefixe: 'LPR');
    } else {
      col.mettreAJour(lot['id'], r.patch!);
    }
    ToastsSigh.afficher(ctx, 'Primes du planning validé importées.', type: TypeToast.succes, detail: '${(r.patch!['lignesGardes'] as List).length} agent(s), mois $mois');
  }

  void _ajouter(BuildContext ctx, ContexteEcran c, String mois) => rheSaisir(ctx,
      titre: 'Prime de rendement ou indemnité',
      sousTitre: 'Mois $mois',
      cle: const Key('rhf:prime-ok'),
      champs: [
        ChampDef(nom: 'employeId', libelle: 'Agent', type: TypeChamp.select, requis: true, recherche: true, col: ColChamp.plein, options: rheOptionsAgents(c.magasin)),
        ChampDef(nom: 'type', libelle: 'Type', type: TypeChamp.select, requis: true, options: rheOptions(rh2TypesPrimeVariable)),
        const ChampDef(nom: 'libelle', libelle: 'Intitulé (au bulletin)', requis: true),
        const ChampDef(nom: 'montant', libelle: 'Montant (FCFA)', type: TypeChamp.nombre, requis: true, aide: 'Le montant décidé : aucun montant n’est proposé.'),
        const ChampDef(nom: 'motif', libelle: 'Motif et décision', type: TypeChamp.textarea, lignes: 2, requis: true, col: ColChamp.plein),
      ],
      initial: const {'employeId': '', 'type': '', 'libelle': '', 'montant': '', 'motif': ''},
      succes: 'Prime enregistrée.',
      enregistrer: (v) {
        final p = {...v, 'mois': mois};
        final r = rh2ControlerPrimeVariable(p, lots: rhbActives(c, rh2ColLotsPrimes));
        if (r != null) return r;
        final a = rheAgent(c.magasin, v['employeId']);
        final col = c.magasin.collection(rh2ColPrimesVariables);
        col.inserer({
          'statut': 'actif', 'mois': mois, 'employeId': v['employeId'], 'employe': a?['nomComplet'], 'matricule': a?['matricule'], 'type': v['type'],
          'libelle': '${v['libelle']}'.trim(), 'montant': rhaNum(v['montant']), 'motif': '${v['motif']}'.trim(), '_creePar': rheAuteur(c), '_creeLe': rheInstant(c),
        }, prefixe: 'PVA');
        // La prime saisie entre au lot en préparation : le lot existe dès la première prime (son préparateur est l'auteur de la saisie s'il n'y en a pas d'autre).
        final lots = c.magasin.collection(rh2ColLotsPrimes);
        if (rh2LotPrimesDuMois(lots.actives, mois) == null) {
          lots.inserer({'statut': 'actif', 'mois': mois, 'etat': 'brouillon', 'lignesGardes': const [], 'preparePar': rheAuteur(c), '_creePar': rheAuteur(c), '_creeLe': rheInstant(c)},
              prefixe: 'LPR');
        }
        return null;
      });

  Future<void> _valider(BuildContext ctx, ContexteEcran c, Fiche lot, List<Fiche> variables) async {
    final ok = await confirmerSigh(ctx,
        titre: 'Valider le lot des primes de ${lot['mois']} ?',
        message: 'Le lot sera verrouillé : plus aucune prime ne s’y ajoute ni ne s’y modifie, et la paie lira cette photographie.',
        libelleOk: 'Valider le lot');
    if (!ok || !ctx.mounted) return;
    final r = rh2ValiderLotPrimes(lot, variables: variables, auteur: rheAuteur(c), instant: rheInstant(c));
    if (r.refus != null) return rheRefus(ctx, r.refus!);
    c.magasin.collection(rh2ColLotsPrimes).mettreAJour(lot['id'], r.patch!);
    c.magasin.journaliser('Validation du lot des primes', 'M10', 'Primes', '${lot['reference'] ?? lot['mois']}', null, {'total': r.patch!['total']});
    ToastsSigh.afficher(ctx, 'Lot des primes de ${lot['mois']} validé et verrouillé.', type: TypeToast.succes);
  }
}

// =====================================================================================================================
// MON ESPACE : demander un congé, proposer un échange de garde, enregistrer son planning ou une attestation
// =====================================================================================================================

/// La carte des DEMANDES de l'agent connecté (son propre compte, jamais celui d'un autre).
class RhfMesDemandes extends StatelessWidget {
  const RhfMesDemandes({super.key, required this.agent});
  final Fiche agent;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return CarteSigh(
        key: const Key('rhf:mes-demandes'),
        titre: 'Mes demandes et mes documents',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Une demande part à la validation de l’encadrement : elle ne change rien tant qu’elle n’est pas accordée.', style: rhbPetit),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            BoutonSigh(key: const Key('rhf:mes-conge'), libelle: 'Demander un congé', icone: LucideIcons.plane, taille: TailleBouton.sm, onPressed: () => _conge(context, c)),
            BoutonSigh(
                key: const Key('rhf:mes-echange'),
                libelle: 'Proposer un échange de garde',
                icone: LucideIcons.arrowLeftRight,
                taille: TailleBouton.sm,
                variante: VarianteBouton.secondaire,
                onPressed: () => _echange(context, c)),
            BoutonSigh(
                key: const Key('rhf:mes-planning-pdf'),
                libelle: 'Enregistrer mon planning',
                icone: LucideIcons.fileDown,
                taille: TailleBouton.sm,
                variante: VarianteBouton.secondaire,
                onPressed: () => enregistrerPieceSous(context, rhfPiecePlanningAgent(c, agent))),
            BoutonSigh(
                key: const Key('rhf:mes-attestation-pdf'),
                libelle: 'Enregistrer une attestation de travail',
                icone: LucideIcons.fileDown,
                taille: TailleBouton.sm,
                variante: VarianteBouton.secondaire,
                onPressed: () => enregistrerPieceSous(context, rhfAttestationTravail(c, agent))),
          ]),
        ]));
  }

  void _conge(BuildContext ctx, ContexteEcran c) => rheSaisir(ctx,
      titre: 'Demander un congé',
      sousTitre: '${agent['nomComplet']}',
      cle: const Key('rhf:mes-conge-ok'),
      champs: [
        ChampDef(nom: 'nature', libelle: 'Nature du congé', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: rhaOptions(rhaNaturesConge)),
        const ChampDef(nom: 'dateDebut', libelle: 'Du', type: TypeChamp.date, requis: true),
        const ChampDef(nom: 'dateFin', libelle: 'Au (inclus)', type: TypeChamp.date, requis: true),
        const ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
      ],
      initial: const {'nature': '', 'dateDebut': '', 'dateFin': '', 'motif': ''},
      libelle: 'Transmettre la demande',
      icone: LucideIcons.send,
      succes: 'Demande de congé transmise.',
      enregistrer: (v) {
        final col = c.magasin.collection('conges');
        final r = rh2ControlerDemandeConge(v, employeId: agent['id'], conges: col.actives);
        if (r != null) return r;
        final f = rhaCongeEnregistrable({...v, 'employeId': agent['id'], 'motif': '${v['motif'] ?? ''}'.trim()}, agent,
            reference: numeroSuivant('rh.conges', date: c.aujourdhui, existants: col.toutes));
        col.inserer({'statut': 'actif', ...f, 'statutConge': 'en_attente', 'demandeParAgent': true, ...rhbPlanningPoste(c).naissance()}, prefixe: 'CNG');
        return null;
      });

  void _echange(BuildContext ctx, ContexteEcran c) {
    final auj = rheAujourdhui(c);
    final plan = rhbActives(c, 'planning');
    bool garde(Object? t) => (rhbTypePlanning(t)?.duree ?? 0) > 0;
    final miennes = trierPar([for (final v in plan) if (v['employeId'] == agent['id'] && '${v['date']}'.compareTo(auj) >= 0 && garde(v['type'])) v], (v) => v['date']);
    final autres = trierPar([for (final v in plan) if (v['employeId'] != agent['id'] && '${v['date']}'.compareTo(auj) >= 0 && garde(v['type'])) v], (v) => v['date']);
    if (miennes.isEmpty) {
      ToastsSigh.afficher(ctx, 'Aucune vacation à venir à votre planning : rien à échanger.', type: TypeToast.info);
      return;
    }
    rheSaisir(ctx,
        titre: 'Proposer un échange de garde',
        sousTitre: '${agent['nomComplet']}',
        note: 'L’échange passe toujours par la validation du surveillant ; le contrôle des repos est refait à la validation.',
        cle: const Key('rhf:mes-echange-ok'),
        champs: [
          ChampDef(nom: 'vacationId', libelle: 'Ma vacation', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [
            for (final v in miennes) OptionChamp('${v['id']}', '${rheDate(v['date'])} · ${rhbTypePlanningLabel(v['type'])}')
          ]),
          ChampDef(nom: 'contrepartieId', libelle: 'Vacation du collègue', type: TypeChamp.select, requis: true, recherche: true, col: ColChamp.plein, options: [
            for (final v in autres) OptionChamp('${v['id']}', '${v['employe']} · ${rheDate(v['date'])} · ${rhbTypePlanningLabel(v['type'])}')
          ]),
          const ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.textarea, lignes: 2, requis: true, col: ColChamp.plein),
        ],
        initial: const {'vacationId': '', 'contrepartieId': '', 'motif': ''},
        libelle: 'Transmettre la proposition',
        icone: LucideIcons.send,
        succes: 'Proposition d’échange transmise au surveillant.',
        enregistrer: (v) {
          final r = rhbPlanningPoste(c).proposer(type: 'echange', vacationId: v['vacationId'] as String?, contrepartieId: v['contrepartieId'] as String?, motif: v['motif'] as String?);
          if (r['ok'] != true) return RefusRh2('${r['code']}', '${r['motif']}', '${r['geste'] ?? ''}');
          return null;
        });
  }
}

/// LE PLANNING DE L'AGENT (mois en cours et suivant), pièce A4 à enregistrer.
PieceA4 rhfPiecePlanningAgent(ContexteEcran c, Fiche agent) {
  final debut = DateTime(c.aujourdhui.year, c.aujourdhui.month, 1);
  final fin = DateTime(c.aujourdhui.year, c.aujourdhui.month + 2, 0);
  final l = trierPar([
    for (final v in rhbActives(c, 'planning'))
      if (v['employeId'] == agent['id'] && rh2Jour(v['date']).compareTo(rh2Jour(debut)) >= 0 && rh2Jour(v['date']).compareTo(rh2Jour(fin)) <= 0) v
  ], (v) => v['date']);
  return rhbPiece(c,
      titre: 'Planning individuel',
      sousTitre: '${agent['nomComplet']} — du ${rheDate(debut)} au ${rheDate(fin)}',
      cartouche: [('Agent', '${agent['nomComplet']}'), ('Matricule', '${agent['matricule'] ?? ''}'), ('Service', '${agent['service'] ?? '—'}')],
      tableaux: [
        TableauEtat(colonnes: [
          ColonneEtat(libelle: 'Date', valeur: (v) => rheDate(v['date'])),
          ColonneEtat(libelle: 'Vacation', valeur: (v) => rhbTypePlanningLabel(v['type'])),
          ColonneEtat(libelle: 'Service', valeur: (v) => '${v['service'] ?? ''}'),
          ColonneEtat(libelle: 'État', valeur: (v) => vacationEtatLibelleRh(v)),
        ], lignes: l)
      ],
      blocs: [if (l.isEmpty) const BlocTexte('Aucune vacation sur la période.', italique: true)]);
}

/// L'ATTESTATION DE TRAVAIL de l'agent, signée « La Direction ». Rien n'est inventé : poste et date d'embauche sont lus au dossier.
PieceA4 rhfAttestationTravail(ContexteEcran c, Fiche agent) => rhbPiece(c,
    titre: 'Attestation de travail',
    sousTitre: '${agent['nomComplet']}',
    cartouche: [('Agent', '${agent['nomComplet']}'), ('Matricule', '${agent['matricule'] ?? ''}'), ('Service', '${agent['service'] ?? '—'}')],
    blocs: [
      BlocTexte('La Direction de ${IdentiteClinique.nom} atteste que ${agent['nomComplet']}, matricule ${agent['matricule'] ?? '—'}, '
          '${rh2AgentSorti(agent, date: rheAujourdhui(c)) ? 'a été employé(e) du ${rheDate(agent['dateEmbauche'])} au ${rheDate(agent['dateSortie'])}' : 'est employé(e) depuis le ${rheDate(agent['dateEmbauche'])}'}'
          ' en qualité de ${'${agent['poste'] ?? ''}'.trim().isEmpty ? rhaFonctionLabel(agent['fonction']) : agent['poste']}.'),
      const BlocTexte('La présente attestation est délivrée à l’intéressé(e) pour servir et valoir ce que de droit.', italique: true),
    ],
    signatures: [rhbSignDaf]);

/// La lecture de l'agent de la session, pour « Mon espace ».
Fiche? rhfAgentDeLaSession(ContexteEcran c) => EspaceMesPoste(c.magasin, auteur: () => acteur(c).nom, role: c.role, horloge: () => c.aujourdhui).agent().agent;

// =====================================================================================================================
// PRÉSENCES : pointage du jour, permission et arrêt maladie
// =====================================================================================================================

String _heure(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// LE POINTAGE DU JOUR : les agents planifiés aujourd'hui (vacation de travail), leur pointage, et le geste « Pointer l'arrivée » / « Pointer le départ » (heure du poste).
class RhfPointageDuJour extends StatelessWidget {
  const RhfPointageDuJour({super.key});

  @override
  Widget build(BuildContext context) => RhbEcoute(
      collections: const ['planning', 'presences', 'personnel'],
      construire: (ctx, c) {
        final auj = rheAujourdhui(c);
        final presences = {for (final p in rhbActives(c, 'presences')) if (rh2Jour(p['date']) == auj) '${p['employeId']}': p};
        final lignes = trierPar([
          for (final v in rhbActives(c, 'planning'))
            if (rh2Jour(v['date']) == auj && (rhbTypePlanning(v['type'])?.duree ?? 0) > 0) {...v, 'pointage': presences['${v['employeId']}']}
        ], (v) => v['employe']);
        return CarteSigh(
            key: const Key('rhf:pointage-jour'),
            titre: 'Pointage du jour — ${rheDate(auj)}',
            actions: [
              if (c.droit.editer)
                BoutonSigh(
                    key: const Key('rhf:absence-justifiee'),
                    libelle: 'Permission ou arrêt maladie',
                    icone: LucideIcons.fileHeart,
                    taille: TailleBouton.sm,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => rhfAbsenceJustifiee(ctx, c)),
            ],
            child: lignes.isEmpty
                ? const VideSigh('Aucune vacation de travail planifiée aujourd’hui.', icone: LucideIcons.calendarOff)
                : MiniTableauSigh(colonnes: [
                    ColonneMini('Agent', (v) => '${v['employe']}'),
                    ColonneMini('Vacation', (v) => rhbTypePlanningLabel(v['type'])),
                    ColonneMini('Arrivée', (v) => '${(v['pointage'] as Map?)?['heureArrivee'] ?? '—'}'),
                    ColonneMini('Départ', (v) => '${(v['pointage'] as Map?)?['heureDepart'] ?? '—'}'),
                    ColonneMini('', (v) => '', droite: true, rendu: (v) {
                      final p = (v['pointage'] as Map?)?.cast<String, Object?>();
                      if (!c.droit.editer) return const SizedBox.shrink();
                      if (p == null) {
                        return BoutonSigh(key: Key('rhf:pointer-arrivee:${v['employeId']}'), libelle: 'Pointer l’arrivée', taille: TailleBouton.sm, onPressed: () => _pointer(ctx, c, v, null));
                      }
                      if (p['etat'] != 'absent' && '${p['heureDepart'] ?? ''}'.isEmpty) {
                        return BoutonSigh(
                            key: Key('rhf:pointer-depart:${v['employeId']}'), libelle: 'Pointer le départ', taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _pointer(ctx, c, v, p));
                      }
                      return BadgeSigh(p['etat'] == 'absent' ? 'Absent' : 'Pointé', ton: p['etat'] == 'absent' ? TonSigh.danger : TonSigh.succes);
                    }),
                  ], lignes: lignes));
      });

  void _pointer(BuildContext ctx, ContexteEcran c, Fiche vacation, Map<String, Object?>? existant) {
    final col = c.magasin.collection('presences');
    final h = _heure(c.magasin.horloge());
    if (existant != null) {
      final annuler = col.mettreAJour(existant['id'], {'heureDepart': h});
      ToastsSigh.afficher(ctx, 'Départ pointé à $h.', type: TypeToast.succes, annuler: annuler);
      return;
    }
    final a = rheAgent(c.magasin, vacation['employeId']);
    final r = col.inserer({
      'statut': 'actif', 'employeId': vacation['employeId'], 'employe': a?['nomComplet'] ?? vacation['employe'], 'matricule': a?['matricule'], 'service': a?['service'],
      'date': rheAujourdhui(c), 'etat': 'present', 'heureArrivee': h, 'origine': 'pointage du jour', ...rhbPlanningPoste(c).naissance(),
    }, prefixe: 'PRS');
    ToastsSigh.afficher(ctx, 'Arrivée pointée à $h.', type: TypeToast.succes, annuler: r.annuler);
  }
}

/// PERMISSION ou ARRÊT MALADIE : l'absence justifiée entre au registre des présences (état « absent », motif codé, justificatif exigé pour un arrêt maladie), à valider.
void rhfAbsenceJustifiee(BuildContext ctx, ContexteEcran c) => rheSaisir(ctx,
    titre: 'Permission ou arrêt maladie',
    cle: const Key('rhf:absence-ok'),
    champs: [
      ChampDef(nom: 'employeId', libelle: 'Agent', type: TypeChamp.select, requis: true, recherche: true, col: ColChamp.plein, options: rheOptionsAgents(c.magasin)),
      const ChampDef(nom: 'date', libelle: 'Date', type: TypeChamp.date, requis: true),
      ChampDef(nom: 'motifAbsence', libelle: 'Motif', type: TypeChamp.select, requis: true, options: rheOptions(rh2MotifsAbsence)),
      const ChampDef(nom: 'justificatif', libelle: 'Référence du justificatif', aide: 'Obligatoire pour un arrêt maladie (certificat).'),
      const ChampDef(nom: 'motif', libelle: 'Observation', col: ColChamp.plein),
    ],
    initial: {'employeId': '', 'date': rheAujourdhui(c), 'motifAbsence': '', 'justificatif': '', 'motif': ''},
    succes: 'Absence justifiée enregistrée (à valider).',
    enregistrer: (v) {
      final r = rh2ControlerAbsenceJustifiee(v);
      if (r != null) return r;
      final a = rheAgent(c.magasin, v['employeId']);
      c.magasin.collection('presences').inserer({
        'statut': 'actif', 'employeId': v['employeId'], 'employe': a?['nomComplet'], 'matricule': a?['matricule'], 'service': a?['service'], 'date': v['date'], 'etat': 'absent',
        'motifAbsence': v['motifAbsence'], 'motifCode': v['motifAbsence'] == 'arret_maladie' ? 'maladie' : '', 'justificatif': '${v['justificatif'] ?? ''}'.trim(),
        'motif': '${rh2Libelle(rh2MotifsAbsence, v['motifAbsence'])}${'${v['motif'] ?? ''}'.trim().isEmpty ? '' : ' — ${'${v['motif']}'.trim()}'}', ...rhbPlanningPoste(c).naissance(),
      }, prefixe: 'PRS');
      return null;
    });

// =====================================================================================================================
// TAUX DE PRÉSENCE : heures prévues contre heures réalisées ; PERMANENCES : planifiée, effectuée, remplacée
// =====================================================================================================================

/// HEURES PRÉVUES (durée des vacations du planning, horaires du référentiel) contre HEURES RÉALISÉES (pointages complets) du mois.
class RhfHeuresPrevuesRealisees extends StatelessWidget {
  const RhfHeuresPrevuesRealisees({super.key});

  @override
  Widget build(BuildContext context) => RhbEcoute(
      collections: const ['planning', 'presences'],
      construire: (ctx, c) {
        final mois = _moisDe(c.aujourdhui);
        final r = rh2HeuresPrevuesRealisees(rhbActives(c, 'planning'), rhbActives(c, 'presences'), mois, dureeType: (t) => (rhbTypePlanning(t)?.duree ?? 0).toDouble());
        return CarteSigh(
            key: const Key('rhf:heures-prevues-realisees'),
            titre: 'Heures prévues et réalisées — ${moisAnnee(c.aujourdhui)}',
            child: DescListeSigh([
              ('Heures prévues au planning', '${rheNombre(r.prevues)} h'),
              ('Heures réalisées (pointages complets)', '${rheNombre(r.realisees)} h'),
              ('Taux de réalisation', r.prevues == 0 ? 'Non calculable (aucune heure prévue)' : pourcent((r.realisees / r.prevues * 1000).round() / 10)),
              ('Pointages incomplets (arrivée ou départ manquant)', nombre(r.pointagesIncomplets)),
            ]));
      });
}

/// LES PERMANENCES du mois et leur état (planifiée, effectuée, remplacée) ; « Remplacer » désigne le remplaçant sur la vacation.
class RhfEtatsPermanences extends StatelessWidget {
  const RhfEtatsPermanences({super.key});

  @override
  Widget build(BuildContext context) => RhbEcoute(
      collections: const ['planning', 'presences', 'personnel'],
      construire: (ctx, c) {
        final mois = _moisDe(c.aujourdhui);
        final presences = rhbActives(c, 'presences');
        final l = trierPar([
          for (final v in rhbActives(c, 'planning'))
            if (v['type'] == 'permanence' && rh2Jour(v['date']).startsWith('$mois-')) {...v, 'etatPermanence': rh2EtatPermanence(v, presences)}
        ], (v) => v['date']);
        return CarteSigh(
            key: const Key('rhf:etats-permanences'),
            titre: 'Permanences du mois : planifiées, effectuées, remplacées',
            child: l.isEmpty
                ? const VideSigh('Aucune permanence ce mois.', icone: LucideIcons.sun)
                : MiniTableauSigh(colonnes: [
                    ColonneMini('Date', (v) => rheDate(v['date'])),
                    ColonneMini('Agent', (v) => '${v['employe']}'),
                    ColonneMini('État', (v) => rh2Libelle(rh2EtatsPermanence, v['etatPermanence']), rendu: (v) => rheBadge(rh2EtatsPermanence, v['etatPermanence'])),
                    ColonneMini('Remplaçant', (v) => '${v['remplacePar'] ?? '—'}'),
                    ColonneMini('', (v) => '', droite: true, rendu: (v) {
                      if (!rhfPeutPlanifier(c) || v['etatPermanence'] != 'planifiee') return const SizedBox.shrink();
                      return BoutonIcone(icone: LucideIcons.userRoundCog, libelle: 'Remplacer', onPressed: () => _remplacer(ctx, c, v));
                    }),
                  ], lignes: l));
      });

  void _remplacer(BuildContext ctx, ContexteEcran c, Fiche v) => rheSaisir(ctx,
      titre: 'Remplacer à la permanence du ${rheDate(v['date'])}',
      sousTitre: '${v['employe']}',
      cle: const Key('rhf:remplacer-ok'),
      champs: [
        ChampDef(nom: 'remplacantId', libelle: 'Remplaçant', type: TypeChamp.select, requis: true, recherche: true, col: ColChamp.plein, options: [
          for (final o in rheOptionsAgents(c.magasin))
            if (o.valeur != '${v['employeId']}') o
        ]),
        const ChampDef(nom: 'motif', libelle: 'Motif du remplacement', type: TypeChamp.textarea, lignes: 2, requis: true, col: ColChamp.plein),
      ],
      initial: const {'remplacantId': '', 'motif': ''},
      succes: 'Remplacement enregistré.',
      enregistrer: (x) {
        final a = rheAgent(c.magasin, x['remplacantId']);
        final sorti = rh2RefusAgentSorti(a, date: v['date']);
        if (sorti != null) return sorti;
        final conge = rh2RefusVacationSurConge(employeId: x['remplacantId'], date: v['date'], vacationDeTravail: true, conges: rhbActives(c, 'conges'));
        if (conge != null) return conge;
        c.magasin.collection('planning').mettreAJour(v['id'], {'remplacantId': x['remplacantId'], 'remplacePar': a?['nomComplet'], 'motifRemplacement': '${x['motif']}'.trim(), 'remplaceLe': rheInstant(c)});
        return null;
      });
}

// =====================================================================================================================
// ÉVALUATIONS : campagnes
// =====================================================================================================================

/// Les campagnes ouvertes, pour rattacher une évaluation (« campagneId »).
List<OptionChamp> rhfOptionsCampagnes(ContexteEcran c) => [
      const OptionChamp('', 'Hors campagne'),
      for (final k in rhbActives(c, rh2ColCampagnes))
        if (k['etat'] != 'close') OptionChamp('${k['id']}', '${k['libelle']}'),
    ];

class RhfCampagnesEvaluation extends StatelessWidget {
  const RhfCampagnesEvaluation({super.key});

  @override
  Widget build(BuildContext context) => RhbEcoute(
      collections: const [rh2ColCampagnes, 'evaluations', 'personnel'],
      construire: (ctx, c) {
        final camp = trierPar(rhbActives(c, rh2ColCampagnes), (k) => k['debut'], descendant: true);
        final evals = rhbActives(c, 'evaluations'), personnel = c.magasin.collection('personnel').toutes;
        return CarteSigh(
            key: const Key('rhf:campagnes'),
            titre: 'Campagnes d’évaluation',
            actions: [
              if (c.droit.editer)
                BoutonSigh(key: const Key('rhf:campagne-ajouter'), libelle: 'Nouvelle campagne', icone: LucideIcons.plus, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _nouvelle(ctx, c)),
            ],
            child: camp.isEmpty
                ? const VideSigh('Aucune campagne : les évaluations se saisissent une à une.', icone: LucideIcons.clipboardList)
                : MiniTableauSigh(colonnes: [
                    ColonneMini('Campagne', (k) => '${k['libelle']}'),
                    ColonneMini('Période', (k) => '${rheDate(k['debut'])} → ${rheDate(k['fin'])}'),
                    ColonneMini('Date limite', (k) => rheDate(k['dateLimite'])),
                    ColonneMini('Avancement', (k) {
                      final a = rh2AvancementCampagne(k, evals, personnel);
                      return '${nombre(a.faites)} / ${nombre(a.attendues)}';
                    }),
                    ColonneMini('État', (k) => rh2Libelle(rh2EtatsCampagne, k['etat']), rendu: (k) => rheBadge(rh2EtatsCampagne, k['etat'])),
                    ColonneMini('', (k) => '', droite: true, rendu: (k) {
                      if (!c.droit.editer || k['etat'] == 'close') return const SizedBox.shrink();
                      return BoutonIcone(icone: LucideIcons.lock, libelle: 'Clore la campagne', onPressed: () => _clore(ctx, c, k));
                    }),
                  ], lignes: camp));
      });

  void _nouvelle(BuildContext ctx, ContexteEcran c) => rheSaisir(ctx,
      titre: 'Nouvelle campagne d’évaluation',
      cle: const Key('rhf:campagne-ok'),
      champs: [
        const ChampDef(nom: 'libelle', libelle: 'Intitulé', requis: true, col: ColChamp.plein),
        const ChampDef(nom: 'debut', libelle: 'Période évaluée : du', type: TypeChamp.date, requis: true),
        const ChampDef(nom: 'fin', libelle: 'au', type: TypeChamp.date, requis: true),
        const ChampDef(nom: 'dateLimite', libelle: 'Date limite de saisie', type: TypeChamp.date),
        ChampDef(nom: 'service', libelle: 'Service (vide : tous)', type: TypeChamp.select, sansPreselection: true, options: optionsServices()),
        ChampDef(nom: 'fonction', libelle: 'Fonction (vide : toutes)', type: TypeChamp.select, sansPreselection: true, options: rhaOptionsFonctions()),
      ],
      initial: const {'libelle': '', 'debut': '', 'fin': '', 'dateLimite': '', 'service': '', 'fonction': ''},
      succes: 'Campagne ouverte.',
      enregistrer: (v) {
        final r = rh2ControlerCampagne(v);
        if (r != null) return r;
        c.magasin.collection(rh2ColCampagnes).inserer({
          'statut': 'actif', 'libelle': '${v['libelle']}'.trim(), 'debut': v['debut'], 'fin': v['fin'], 'dateLimite': v['dateLimite'], 'service': v['service'], 'fonction': v['fonction'],
          'etat': 'ouverte', '_creePar': rheAuteur(c), '_creeLe': rheInstant(c),
        }, prefixe: 'CEV');
        return null;
      });

  Future<void> _clore(BuildContext ctx, ContexteEcran c, Fiche k) async {
    final a = rh2AvancementCampagne(k, rhbActives(c, 'evaluations'), c.magasin.collection('personnel').toutes);
    final ok = await confirmerSigh(ctx,
        titre: 'Clore la campagne « ${k['libelle']} » ?',
        message: a.restants.isEmpty ? 'Tous les agents attendus sont évalués.' : '${a.restants.length} agent(s) attendu(s) ne sont pas évalués : ils le resteront hors campagne.',
        libelleOk: 'Clore');
    if (!ok || !ctx.mounted) return;
    final annuler = c.magasin.collection(rh2ColCampagnes).mettreAJour(k['id'], {'etat': 'close', 'closeLe': rheInstant(c), 'closePar': rheAuteur(c)});
    ToastsSigh.afficher(ctx, 'Campagne close.', type: TypeToast.succes, annuler: annuler);
  }
}

// =====================================================================================================================
// PRESTATAIRES : journal des vacations, rappel AIB
// =====================================================================================================================

class RhfVacationsPrestataires extends StatelessWidget {
  const RhfVacationsPrestataires({super.key});

  @override
  Widget build(BuildContext context) => RhbEcoute(
      collections: const [rh2ColVacationsPrestataires, 'prestataires'],
      construire: (ctx, c) {
        final mois = _moisDe(c.aujourdhui);
        final l = trierPar(rhbActives(c, rh2ColVacationsPrestataires), (v) => v['date'], descendant: true);
        return CarteSigh(
            key: const Key('rhf:vacations-prestataires'),
            titre: 'Journal des vacations des prestataires',
            actions: [
              if (c.droit.editer)
                BoutonSigh(key: const Key('rhf:vacation-prestataire-ajouter'), libelle: 'Enregistrer une vacation', icone: LucideIcons.plus, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _ajouter(ctx, c)),
            ],
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const NoteSigh(
                  'AIB : le taux est saisi lors de chaque règlement d’une prestation (taux général proposé, modifiable par retenue) ; aucun taux n’est appliqué ici. Un prestataire sans facture normalisée reste signalé.',
                  icone: LucideIcons.receipt),
              const SizedBox(height: 12),
              if (l.isEmpty)
                const VideSigh('Aucune vacation enregistrée.', icone: LucideIcons.notebookPen)
              else
                MiniTableauSigh(colonnes: [
                  ColonneMini('Date', (v) => rheDate(v['date'])),
                  ColonneMini('Prestataire', (v) => '${v['prestataire']}'),
                  ColonneMini('Objet', (v) => '${v['objet']}'),
                  ColonneMini('Actes', (v) => nombre(rhaNum(v['actes'])), droite: true),
                  ColonneMini('Actes du mois', (v) => nombre(rh2ActesDuMois(l, v['prestataireId'], mois)), droite: true),
                ], lignes: l.take(30).toList()),
            ]));
      });

  void _ajouter(BuildContext ctx, ContexteEcran c) => rheSaisir(ctx,
      titre: 'Vacation d’un prestataire',
      cle: const Key('rhf:vacation-prestataire-ok'),
      champs: [
        ChampDef(nom: 'prestataireId', libelle: 'Prestataire', type: TypeChamp.select, requis: true, recherche: true, col: ColChamp.plein, options: [
          for (final p in trierPar(rhbActives(c, 'prestataires'), (p) => p['nom'])) OptionChamp('${p['id']}', '${p['nom']} — ${p['specialite'] ?? ''}')
        ]),
        const ChampDef(nom: 'date', libelle: 'Date', type: TypeChamp.date, requis: true),
        const ChampDef(nom: 'actes', libelle: 'Actes réalisés', type: TypeChamp.nombre, requis: true),
        const ChampDef(nom: 'objet', libelle: 'Objet (actes, service)', requis: true, col: ColChamp.plein),
      ],
      initial: {'prestataireId': '', 'date': rheAujourdhui(c), 'actes': '', 'objet': ''},
      succes: 'Vacation enregistrée.',
      enregistrer: (v) {
        final r = rh2ControlerVacationPrestataire(v);
        if (r != null) return r;
        final p = c.magasin.collection('prestataires').parId(v['prestataireId']);
        c.magasin.collection(rh2ColVacationsPrestataires).inserer({
          'statut': 'actif', 'prestataireId': v['prestataireId'], 'prestataire': p?['nom'], 'date': v['date'], 'actes': rhaNum(v['actes']), 'objet': '${v['objet']}'.trim(),
          '_creePar': rheAuteur(c), '_creeLe': rheInstant(c),
        }, prefixe: 'VPR');
        return null;
      });
}
