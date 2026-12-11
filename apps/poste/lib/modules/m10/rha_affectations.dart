import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/affectations_poste.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';

/// `m10-affectations` — « Affectation de poste » (module RH, lot 3, Direction, 24/11/2026) : le registre des affectations (versions courantes), l'organigramme des postes par service
/// (titulaires lus des affectations, effectif cible, places vacantes, taux d'occupation) et les gestes Affecter, Intérim, Clôturer, Muter, Promouvoir, Archiver. Aucune règle ici : le domaine
/// contrôle (`affectation_poste.dart`), le magasin garde (une affectation ne se réécrit jamais), `AffectationsPoste` écrit et journalise. Une commande sans son geste réservé est ABSENTE.

/// Les droits de la session sur les affectations (gestes réservés, jamais un nom de rôle).
({bool affecter, bool cloturer}) droitsAffectation(ContexteEcran c) => (affecter: gestePeutEcran(c, gesteRhAffecterPoste), cloturer: gestePeutEcran(c, gesteRhCloturerAffectation));

String _auteur(ContexteEcran c) => acteur(c).nom.isEmpty ? 'Utilisateur non identifié' : acteur(c).nom;

DateTime _jour(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// L'état lisible d'une affectation à [date].
String etatAffectation(Affectation a, DateTime date) {
  final j = _jour(date);
  if (a.archivee) return 'archivee';
  if (a.debut.isAfter(j)) return 'a_venir';
  if (a.fin != null && a.fin!.isBefore(j)) return 'cloturee';
  return 'en_cours';
}

const Map<String, String> libellesEtatsAffectation = {'en_cours': 'En cours', 'a_venir': 'À venir', 'cloturee': 'Clôturée', 'archivee': 'Archivée'};

TonSigh _tonEtat(String e) => switch (e) {
      'en_cours' => TonSigh.succes,
      'a_venir' => TonSigh.info,
      'cloturee' => TonSigh.neutre,
      _ => TonSigh.attention,
    };

/// La durée d'une affectation (années et mois révolus) à [date] ; « — » si elle n'a pas commencé.
String dureeAffectationTexte(Affectation a, DateTime date) {
  final j = _jour(date);
  if (a.debut.isAfter(j)) return '—';
  final fin = a.fin == null || a.fin!.isAfter(j) ? j : a.fin!;
  final d = ancienneteEntre(a.debut, fin);
  return d.ans == 0 && d.mois == 0 ? '${d.joursRestants} j' : '${d.ans} an(s) ${d.mois} mois';
}

String _dateFr(DateTime? d) => d == null ? '' : dateFR(d);

Fiche _ligne(Magasin m, Affectation a, DateTime date) {
  final agent = m.collection('personnel').parId(a.agentId);
  final e = etatAffectation(a, date);
  return {
    'id': a.lignee,
    'agentId': a.agentId,
    'agent': '${agent?['nomComplet'] ?? a.agentId}',
    'matricule': '${agent?['matricule'] ?? ''}',
    'posteId': a.posteId,
    'poste': intitulePosteDuMagasin(m, a.posteId),
    'service': a.serviceId,
    'type': a.type.name,
    'debut': a.debut,
    'fin': a.fin,
    'etat': e,
    'duree': dureeAffectationJours(a, date) ?? 0,
    'motif': a.motif,
    '_a': a,
  };
}

List<OptionChamp> _optionsPostes(Magasin m) => [
      for (final p in m.collection('postes').actives) OptionChamp('${p['id']}', intitulePoste(p)),
    ];

List<OptionChamp> _optionsAgents(Magasin m) => [
      for (final e in trierPar(m.collection('personnel').actives, (e) => e['nomComplet'])) OptionChamp('${e['id']}', '${e['matricule'] ?? ''} — ${e['nomComplet']}'),
    ];

void _toastRefus(BuildContext ctx, RefusAffectation r) =>
    ToastsSigh.afficher(ctx, 'Geste refusé.', type: TypeToast.erreur, detail: '${r.code} : ${r.motif} ${r.geste}');

void _toastSucces(BuildContext ctx, String titre, ResultatAffectationPoste r) {
  ToastsSigh.afficher(ctx, titre, type: TypeToast.succes);
  for (final s in r.signalements) {
    ToastsSigh.afficher(ctx, 'Effectif cible atteint.', type: TypeToast.attention, detail: s.motif);
  }
}

DateTime? _lire(Object? v) {
  final t = '${v ?? ''}'.trim();
  return t.isEmpty ? null : DateTime.tryParse(t);
}

/// « Affecter à un poste » (ou « Intérim ») : agent, poste, type, date de début, (fin pour un intérim), motif, pièce. L'effectif cible atteint est signalé ; il ne bloque que si le réglage daté le demande.
void ouvrirAffecter(BuildContext ctx, ContexteEcran c, {String? agentId, TypeAffectation type = TypeAffectation.principale}) {
  final m = c.magasin;
  final interim = type == TypeAffectation.interim;
  final champs = <ChampDef>[
    ChampDef(nom: 'agentId', libelle: 'Agent', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: _optionsAgents(m)),
    ChampDef(nom: 'posteId', libelle: 'Poste', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: _optionsPostes(m)),
    ChampDef(nom: 'type', libelle: 'Type', type: TypeChamp.select, requis: true, options: [
      for (final t in [TypeAffectation.principale, TypeAffectation.interim, TypeAffectation.detachement]) OptionChamp(t.name, libellesTypesAffectation[t]!),
    ]),
    const ChampDef(nom: 'debut', libelle: 'Date de début', type: TypeChamp.date, requis: true),
    const ChampDef(nom: 'fin', libelle: 'Date de fin (facultative)', type: TypeChamp.date),
    const ChampDef(nom: 'piece', libelle: 'Pièce ou décision'),
    const ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.textarea, lignes: 2, requis: true, col: ColChamp.plein),
  ];
  final ctl = ControleurFormulaire(champs, {'agentId': agentId ?? '', 'posteId': '', 'type': type.name, 'debut': iso(c.aujourdhui), 'fin': '', 'piece': '', 'motif': ''});
  afficherModale<void>(ctx,
      titre: interim ? 'Ouvrir un intérim' : 'Affecter à un poste',
      taille: TailleModale.md,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('aff:enregistrer'),
                libelle: 'Affecter',
                icone: LucideIcons.userCheck,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final r = AffectationsPoste(m).affecter(
                    peut: droitsAffectation(c).affecter,
                    agentId: '${v['agentId']}',
                    posteId: '${v['posteId']}',
                    type: TypeAffectation.depuis(v['type']) ?? TypeAffectation.principale,
                    debut: _lire(v['debut']) ?? c.aujourdhui,
                    fin: _lire(v['fin']),
                    motif: '${v['motif'] ?? ''}',
                    piece: '${v['piece'] ?? ''}',
                    auteur: _auteur(c),
                  );
                  if (!r.ok) {
                    _toastRefus(ctx, r.refus!);
                    return;
                  }
                  fermer();
                  _toastSucces(ctx, 'Affectation enregistrée.', r);
                }),
          ]);
}

/// « Clôturer » : date de fin et motif obligatoire ; une nouvelle version de l'affectation.
void ouvrirCloturer(BuildContext ctx, ContexteEcran c, Affectation a) {
  final champs = <ChampDef>[
    const ChampDef(nom: 'fin', libelle: 'Date de fin', type: TypeChamp.date, requis: true),
    const ChampDef(nom: 'motif', libelle: 'Motif de clôture', type: TypeChamp.textarea, lignes: 2, requis: true, col: ColChamp.plein),
  ];
  final ctl = ControleurFormulaire(champs, {'fin': iso(c.aujourdhui), 'motif': ''});
  afficherModale<void>(ctx,
      titre: 'Clôturer l’affectation',
      sousTitre: '${c.magasin.collection('personnel').parId(a.agentId)?['nomComplet'] ?? a.agentId} — ${intitulePosteDuMagasin(c.magasin, a.posteId)}',
      taille: TailleModale.sm,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('aff:cloturer-ok'),
                libelle: 'Clôturer',
                icone: LucideIcons.calendarX,
                variante: VarianteBouton.attention,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final r = AffectationsPoste(c.magasin)
                      .cloturer(peut: droitsAffectation(c).cloturer, lignee: a.lignee, fin: _lire(v['fin']) ?? c.aujourdhui, motif: '${v['motif'] ?? ''}', auteur: _auteur(c));
                  if (!r.ok) {
                    _toastRefus(ctx, r.refus!);
                    return;
                  }
                  fermer();
                  _toastSucces(ctx, 'Affectation clôturée.', r);
                }),
          ]);
}

/// « Muter » ou « Promouvoir » : clôture à la veille de la date d'effet et ouverture du nouveau poste, d'un seul geste.
void ouvrirChanger(BuildContext ctx, ContexteEcran c, Affectation a, TypeAffectation type) {
  final champs = <ChampDef>[
    ChampDef(nom: 'posteId', libelle: 'Nouveau poste', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [
      for (final o in _optionsPostes(c.magasin))
        if (o.valeur != a.posteId) o,
    ]),
    const ChampDef(nom: 'dateEffet', libelle: 'Date d’effet', type: TypeChamp.date, requis: true),
    const ChampDef(nom: 'piece', libelle: 'Pièce ou décision'),
    const ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.textarea, lignes: 2, requis: true, col: ColChamp.plein),
  ];
  final ctl = ControleurFormulaire(champs, {'posteId': '', 'dateEffet': iso(c.aujourdhui), 'piece': '', 'motif': ''});
  final promotion = type == TypeAffectation.promotion;
  afficherModale<void>(ctx,
      titre: promotion ? 'Promouvoir' : 'Muter',
      sousTitre: '${c.magasin.collection('personnel').parId(a.agentId)?['nomComplet'] ?? a.agentId} — ${intitulePosteDuMagasin(c.magasin, a.posteId)}',
      taille: TailleModale.md,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: Key('aff:${type.name}-ok'),
                libelle: promotion ? 'Promouvoir' : 'Muter',
                icone: promotion ? LucideIcons.trendingUp : LucideIcons.arrowRightLeft,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final d = droitsAffectation(c);
                  final r = AffectationsPoste(c.magasin).changer(
                      peutAffecter: d.affecter,
                      peutCloturer: d.cloturer,
                      lignee: a.lignee,
                      type: type,
                      posteId: '${v['posteId']}',
                      dateEffet: _lire(v['dateEffet']) ?? c.aujourdhui,
                      motif: '${v['motif'] ?? ''}',
                      piece: '${v['piece'] ?? ''}',
                      auteur: _auteur(c));
                  if (!r.ok) {
                    _toastRefus(ctx, r.refus!);
                    return;
                  }
                  fermer();
                  _toastSucces(ctx, promotion ? 'Promotion enregistrée.' : 'Mutation enregistrée.', r);
                }),
          ]);
}

Future<void> _archiver(BuildContext ctx, ContexteEcran c, Affectation a) async {
  final motif = await confirmerAvecMotif(ctx,
      titre: 'Archiver l’affectation ?',
      message: 'Une affectation saisie par erreur reste lisible et ne compte plus. L’archivage est journalisé.',
      libelleOk: 'Archiver',
      dangereux: true,
      motifObligatoire: false);
  if (motif == null || !ctx.mounted) return;
  final r = AffectationsPoste(c.magasin).archiver(peut: droitsAffectation(c).cloturer, lignee: a.lignee, motif: motif, auteur: _auteur(c));
  if (!r.ok) {
    _toastRefus(ctx, r.refus!);
    return;
  }
  ToastsSigh.afficher(ctx, 'Affectation archivée.', type: TypeToast.succes);
}

/// Les commandes d'une ligne, selon les gestes ; une affectation close ou archivée ne se clôture, ne se mute ni ne se promeut plus.
List<Widget> commandesAffectation(BuildContext ctx, ContexteEcran c, Affectation a) {
  final d = droitsAffectation(c);
  final ouverte = !a.archivee && a.fin == null;
  return [
    if (d.cloturer && ouverte)
      BoutonIcone(icone: LucideIcons.calendarX, libelle: 'Clôturer', onPressed: () => ouvrirCloturer(ctx, c, a)),
    if (d.affecter && d.cloturer && ouverte && a.type.titulaire) ...[
      BoutonIcone(icone: LucideIcons.arrowRightLeft, libelle: 'Muter', onPressed: () => ouvrirChanger(ctx, c, a, TypeAffectation.mutation)),
      BoutonIcone(icone: LucideIcons.trendingUp, libelle: 'Promouvoir', onPressed: () => ouvrirChanger(ctx, c, a, TypeAffectation.promotion)),
    ],
    if (d.cloturer && !a.archivee) BoutonIcone(icone: LucideIcons.archive, libelle: 'Archiver', onPressed: () => _archiver(ctx, c, a)),
  ];
}

class EcranAffectations extends StatelessWidget with EcranMaquette {
  const EcranAffectations({super.key});

  @override
  String get titre => 'Affectation de poste';

  @override
  String get description => 'Les postes occupés par chaque agent, datés, et l’organigramme des postes par service.';

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return droitsAffectation(c).affecter ? () => ouvrirAffecter(context, c) : null;
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([m.collection(colAffectations), m.collection('postes'), m.collection('personnel')]),
        builder: (context, _) {
          final auj = c.aujourdhui;
          final courantes = AffectationsPoste(m).courantes();
          final lignes = [for (final a in courantes) _ligne(m, a, auj)];
          final orga = organigrammeParService(m.collection('postes').toutes, courantes, _jour(auj));
          final vac = [for (final s in orga) for (final l in s.lignes) l.vacance];
          final taux = tauxOccupationGlobalPct(vac);
          final enCours = lignes.where((l) => l['etat'] == 'en_cours').length;
          final actifs = m.collection('personnel').actives;
          final sans = actifs.where((e) => postesOccupesParAgent(courantes, '${e['id']}', _jour(auj)).isEmpty).length;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'Affectations en cours', valeur: nombre(enCours), icone: LucideIcons.briefcase),
              KpiSigh(
                  libelle: 'Postes vacants',
                  valeur: nombre(vac.where((v) => v.vacant).length),
                  indice: '${nombre(vac.fold<int>(0, (a, v) => a + v.placesVacantes))} place(s) à pourvoir',
                  icone: LucideIcons.userX,
                  ton: TonSigh.attention),
              KpiSigh(libelle: 'Taux d’occupation', valeur: taux == null ? 'Non calculable' : pourcent(taux, 0), icone: LucideIcons.gauge, ton: TonSigh.info),
              KpiSigh(libelle: 'Agents sans affectation', valeur: nombre(sans), icone: LucideIcons.userRoundSearch, ton: TonSigh.neutre),
            ]),
            const SizedBox(height: 16),
            OngletsSigh(onglets: [
              OngletDef(id: 'registre', libelle: 'Registre', compte: lignes.length, construire: (_) => _registre(context, c, lignes)),
              OngletDef(id: 'organigramme', libelle: 'Organigramme des postes', construire: (_) => OrganigrammePostes(services: orga, c: c)),
            ]),
          ]);
        });
  }

  Widget _registre(BuildContext context, ContexteEcran c, List<Fiche> lignes) {
    final m = c.magasin;
    final d = droitsAffectation(c);
    final actions = [
      if (d.affecter) ...[
        BoutonSigh(key: const Key('aff:interim'), libelle: 'Intérim', icone: LucideIcons.userCog, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => ouvrirAffecter(context, c, type: TypeAffectation.interim)),
        BoutonSigh(key: const Key('aff:affecter'), libelle: 'Affecter à un poste', icone: LucideIcons.userPlus, taille: TailleBouton.sm, onPressed: () => ouvrirAffecter(context, c)),
      ],
    ];
    if (lignes.isEmpty) {
      return Padding(
          padding: const EdgeInsets.only(top: 16),
          child: CarteSigh(
              child: VideSigh('Aucune affectation.',
                  key: const Key('aff:vide'),
                  icone: LucideIcons.briefcase,
                  indice: m.collection('postes').actives.isEmpty ? 'L’organigramme ne porte aucun poste : les postes se créent dans « Organisation & organigramme ».' : null,
                  action: actions.isEmpty ? null : Wrap(spacing: 8, children: actions.reversed.toList()))));
    }
    final services = {for (final l in lignes) if ('${l['service']}'.isNotEmpty) '${l['service']}'}.toList()..sort();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: TableauSigh(
        key: const Key('aff:registre'),
        nomExport: 'affectations',
        // L'archivage de la sélection passe par le MÊME moteur que la commande de ligne (AffectationsPoste.archiver) : mêmes gardes, mêmes refus nommés ; une affectation archivée n'est plus au registre courant.
        archivage: ArchivageLot(
            droit: d.cloturer,
            entite: 'affectation',
            refuser: (f) => (f['_a'] as Affectation).archivee
                ? const RefusArchivage(code: 'AFFECTATION_DEJA_ARCHIVEE', motif: 'Cette affectation est déjà archivée.', geste: 'Aucun : elle ne compte déjà plus.')
                : null,
            archiver: (f, motif) {
              final r = AffectationsPoste(m).archiver(peut: d.cloturer, lignee: (f['_a'] as Affectation).lignee, motif: motif, auteur: _auteur(c));
              if (!r.ok) throw RefusArchivageLigne(RefusArchivage(code: r.refus!.code, motif: r.refus!.motif, geste: r.refus!.geste));
              return null;
            }),
        triInitial: 'debut',
        sensInitial: 'desc',
        actions: actions,
        colonnes: [
          ColonneTableau(cle: 'agent', libelle: 'Agent', rendu: (_, r) => Text('${r['agent']}', style: const TextStyle(fontSize: 14, color: JetonsShell.slate800, fontWeight: FontWeight.w500))),
          const ColonneTableau(cle: 'poste', libelle: 'Poste'),
          const ColonneTableau(cle: 'service', libelle: 'Service'),
          ColonneTableau(
              cle: 'type',
              libelle: 'Type',
              texte: (r) => libellesTypesAffectation[TypeAffectation.depuis(r['type'])] ?? '${r['type']}',
              rendu: (_, r) => BadgeSigh(libellesTypesAffectation[TypeAffectation.depuis(r['type'])] ?? '${r['type']}', ton: TonSigh.navy)),
          ColonneTableau(cle: 'debut', libelle: 'Début', sansCoupure: true, texte: (r) => _dateFr(r['debut'] as DateTime?), valeurExport: (r) => r['debut']),
          ColonneTableau(cle: 'fin', libelle: 'Fin', sansCoupure: true, texte: (r) => r['fin'] == null ? '—' : _dateFr(r['fin'] as DateTime?), valeurExport: (r) => r['fin']),
          ColonneTableau(
              cle: 'etat',
              libelle: 'Statut',
              texte: (r) => libellesEtatsAffectation['${r['etat']}'] ?? '${r['etat']}',
              rendu: (_, r) => BadgeSigh(libellesEtatsAffectation['${r['etat']}'] ?? '${r['etat']}', ton: _tonEtat('${r['etat']}'))),
          ColonneTableau(cle: 'duree', libelle: 'Durée', droite: true, texte: (r) => dureeAffectationTexte(r['_a'] as Affectation, c.aujourdhui)),
        ],
        lignes: lignes,
        filtres: [
          filtreService(existants: services),
          FiltreTableau(nom: 'posteId', libelle: 'Poste', options: _optionsPostes(m)),
          FiltreTableau(nom: 'type', libelle: 'Type', options: [for (final e in libellesTypesAffectation.entries) OptionChamp(e.key.name, e.value)]),
          FiltreTableau(nom: 'etat', libelle: 'Statut', options: [for (final e in libellesEtatsAffectation.entries) OptionChamp(e.key, e.value)]),
        ],
        actionsLigne: (ctx, r) => commandesAffectation(context, c, r['_a'] as Affectation),
      ),
    );
  }
}

/// L'ORGANIGRAMME DES POSTES par service : titulaires (lus des affectations), effectif cible, places vacantes, taux d'occupation.
class OrganigrammePostes extends StatelessWidget {
  const OrganigrammePostes({super.key, required this.services, required this.c});
  final List<ServiceOrganigramme> services;
  final ContexteEcran c;

  @override
  Widget build(BuildContext context) {
    if (services.isEmpty) {
      return const Padding(
          padding: EdgeInsets.only(top: 16),
          child: CarteSigh(child: VideSigh('Aucun poste à l’organigramme.', key: Key('orga:vide'), icone: LucideIcons.network, indice: 'Les postes se créent dans « Organisation & organigramme ».')));
    }
    final personnel = c.magasin.collection('personnel');
    String nom(String id) => '${personnel.parId(id)?['nomComplet'] ?? id}';
    return Column(key: const Key('orga:services'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final s in services) ...[
        const SizedBox(height: 16),
        CarteSigh(
          titre: s.service,
          actions: [
            BadgeSigh('${s.titulaires} / ${s.effectifCible} titulaire(s)', ton: TonSigh.navy),
            const SizedBox(width: 8),
            BadgeSigh(s.tauxOccupationPct == null ? 'Taux non calculable' : 'Occupation ${pourcent(s.tauxOccupationPct!, 0)}', ton: s.placesVacantes > 0 ? TonSigh.attention : TonSigh.succes),
          ],
          child: MiniTableauSigh(colonnes: [
            ColonneMini('Poste', (l) => '${l['poste']}'),
            ColonneMini('Titulaires', (l) => '${l['titulaires']}'),
            ColonneMini('Effectif cible', (l) => '${l['cible']}', droite: true),
            ColonneMini('Places vacantes', (l) => '${l['vacantes']}', droite: true,
                rendu: (l) => (l['vacantes'] as int) > 0 ? BadgeSigh('${l['vacantes']} vacante(s)', ton: TonSigh.attention) : const BadgeSigh('Pourvu', ton: TonSigh.succes)),
            ColonneMini('Occupation', (l) => '${l['taux']}', droite: true),
          ], lignes: [
            for (final l in s.lignes)
              {
                'poste': l.intitule,
                'titulaires': l.titulaires.isEmpty ? '—' : l.titulaires.map(nom).join(', '),
                'cible': l.vacance.effectifCible,
                'vacantes': l.vacance.placesVacantes,
                'taux': l.vacance.tauxOccupationPct == null ? 'Non calculable' : '${pourcent(l.vacance.tauxOccupationPct!, 0)}${l.vacance.sureffectif > 0 ? ' (sureffectif ${l.vacance.sureffectif})' : ''}',
              }
          ]),
        ),
      ],
    ]);
  }
}

/// L'onglet « Affectations » de la fiche du personnel : la frise des postes occupés (versions courantes, du plus ancien au plus récent), l'ancienneté dans la clinique et dans le poste actuel.
class OngletAffectationsAgent extends StatelessWidget {
  const OngletAffectationsAgent({super.key, required this.agent, required this.c, required this.ctx, this.ancienneteVisible = true});
  final Fiche agent;
  final ContexteEcran c;
  final BuildContext ctx;

  /// Faux à la portée d'équipe : la date d'embauche est masquée, l'ancienneté dans la clinique aussi.
  final bool ancienneteVisible;

  @override
  Widget build(BuildContext context) {
    final m = c.magasin;
    return ListenableBuilder(
        listenable: m.collection(colAffectations),
        builder: (context, _) {
          final id = '${agent['id']}';
          final auj = _jour(c.aujourdhui);
          final toutes = affectationsDuMagasin(m);
          final frise = historiqueAgent(toutes, id);
          final affiche = posteAfficheAgent(toutes, id, auj, posteDossier: '${agent['poste'] ?? ''}');
          final clinique = ancienneteVisible ? ancienneteClinique(agent['dateEmbauche'], auj, dateProvisoire: agent['dateEmbaucheProvisoire'] == true) : null;
          final p = affiche.principale;
          final poste = p == null ? null : anciennetePoste(toutes, id, p.posteId, auj);
          final d = droitsAffectation(c);
          return Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              DescListeSigh([
                ('Poste', affiche.texte((x) => intitulePosteDuMagasin(m, x)) + (affiche.horsAffectation && affiche.posteDossier.isNotEmpty ? ' (hors affectation)' : '')),
                if (ancienneteVisible) ('Ancienneté dans la clinique', clinique?.texte ?? 'Non calculable (date d’embauche absente)'),
                ('Ancienneté dans le poste', poste?.texte ?? '—'),
              ]),
              const SizedBox(height: 12),
              if (frise.isEmpty)
                VideSigh('Aucune affectation.',
                    key: const Key('fiche-aff:vide'),
                    icone: LucideIcons.briefcase,
                    action: d.affecter
                        ? BoutonSigh(libelle: 'Affecter à un poste', icone: LucideIcons.userPlus, taille: TailleBouton.sm, onPressed: () => ouvrirAffecter(ctx, c, agentId: id))
                        : null)
              else
                MiniTableauSigh(key: const Key('fiche-aff:frise'), colonnes: [
                  ColonneMini('Poste', (l) => '${l['poste']}'),
                  ColonneMini('Type', (l) => '${l['type']}'),
                  ColonneMini('Du', (l) => '${l['du']}'),
                  ColonneMini('Au', (l) => '${l['au']}'),
                  ColonneMini('Statut', (l) => '${l['etatLibelle']}', rendu: (l) => BadgeSigh('${l['etatLibelle']}', ton: _tonEtat('${l['etat']}'))),
                  ColonneMini('Durée', (l) => '${l['duree']}', droite: true),
                ], lignes: [
                  for (final a in frise)
                    {
                      'poste': intitulePosteDuMagasin(m, a.posteId),
                      'type': libellesTypesAffectation[a.type] ?? a.type.name,
                      'du': _dateFr(a.debut),
                      'au': a.fin == null ? '—' : _dateFr(a.fin),
                      'etat': etatAffectation(a, auj),
                      'etatLibelle': libellesEtatsAffectation[etatAffectation(a, auj)],
                      'duree': dureeAffectationTexte(a, auj),
                    }
                ]),
            ]),
          );
        });
  }
}
