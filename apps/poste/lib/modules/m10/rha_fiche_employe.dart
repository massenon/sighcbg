import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../m13/adm_commun.dart';
import '../m4/mat_commun.dart';
import '../../donnees/affectations_poste.dart' show textePosteAffiche;
import '../../donnees/remunerations_poste.dart' show lignesRemunerationDuMagasin;
import 'rha_affectations.dart' show OngletAffectationsAgent;
import 'rha_carriere.dart' show OngletCarriereAgent, voitCarriere;
import 'rha_remuneration.dart' show OngletRemunerationAgent;
import 'rha_commun.dart';
import 'rha_planning_individuel.dart';
import 'rhe_complements.dart' show OngletDossierAgent;

/// `ficheEmploye(e)` de la maquette : le bandeau de l'agent puis SIX onglets — informations, planning du mois, primes NS 132, présences & congés,
/// évaluations & sanctions, assurances du personnel — plus, depuis le 16/11/2026, l'onglet « Planning individuel » (régime effectif, calendrier, régime individuel). Servie par le tiroir de `m10-personnel` ET par la page `m10-employe-profil`.
/// Le contexte de l'écran est passé explicitement : le tiroir et les modales vivent AU-DESSUS de la coque.
class FicheEmploye extends StatelessWidget {
  const FicheEmploye({super.key, required this.agent, required this.c, required this.ctx});
  final Fiche agent;
  final ContexteEcran c;

  /// Le contexte de l'écran (celui qui peut ouvrir une modale de saisie).
  final BuildContext ctx;

  static const _col = 'assurancesPersonnel';

  /// LA PORTÉE de la session sur le personnel (BF, 23/11/2026) : à la portée « équipe », la fiche ouverte est la fiche COMPLÈTE de l'agent moins ses champs de paie, masqués au niveau du
  /// DOMAINE (`masquerFichePersonnelEquipeRh`, liste blanche) : l'écran ne reçoit jamais salaire, catégorie, date d'embauche ni CNSS.
  PorteePersonnel get _portee => porteePersonnelDe(c);

  @override
  Widget build(BuildContext context) {
    final reserve = _portee == PorteePersonnel.equipe;
    final e = reserve ? masquerFichePersonnelEquipeRh(agent) : agent;
    final auj = c.aujourdhui;
    final remuneration = voitRemunerationAgent(c);
    final vac = trierPar(rhaVacations(c.magasin.collection('planning').actives, e['id'], auj.year, auj.month), (p) => p['date']);
    final gardes = rhaCompter(vac, 'garde'), permanences = rhaCompter(vac, 'permanence');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: JetonsShell.navy50, borderRadius: BorderRadius.circular(8)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: JetonsShell.navy900, shape: BoxShape.circle),
              child: Text(rhaInitiales(e['nomComplet']), style: const TextStyle(color: Colors.white, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600))),
          const SizedBox(width: 12),
          Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${e['nomComplet']}', style: const TextStyle(color: JetonsShell.slate900, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600)),
            // Le poste est LU des affectations en cours (le principal d'abord), le texte du dossier à défaut (module RH, lot 3, 24/11/2026).
            Text(textePosteAffiche(c.magasin, e, auj), key: const Key('fiche:poste'), style: const TextStyle(color: JetonsShell.navy700, fontSize: 12, height: 16 / 12)),
            Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Matricule ${e['matricule']} — ${e['service']}${reserve ? '' : ' — catégorie ${e['categorie']}'}',
                    style: const TextStyle(color: JetonsShell.slate500, fontSize: 12, height: 16 / 12))),
          ])),
        ]),
      ),
      const SizedBox(height: 16),
      OngletsSigh(onglets: [
        OngletDef(id: 'infos', libelle: 'Informations', construire: (_) => _infosVivantes(e, auj, remuneration)),
        // AFFECTATIONS (module RH, lot 3, 24/11/2026) : la frise des postes occupés, l'ancienneté dans la clinique et dans le poste.
        OngletDef(id: 'affectations', libelle: 'Affectations', construire: (_) => OngletAffectationsAgent(agent: e, c: c, ctx: ctx, ancienneteVisible: !reserve)),
        // RÉMUNÉRATION et CARRIÈRE (module RH, lot 4, 24/11/2026) : l'historique des lignes (montants masqués sans `rh_consulter_remuneration`) et la frise de carrière (sous
        // `rh_consulter_carriere`). Ni l'un ni l'autre à la portée d'équipe.
        if (!reserve) OngletDef(id: 'remuneration', libelle: 'Rémunération', construire: (_) => OngletRemunerationAgent(agent: e, c: c, ctx: ctx)),
        if (!reserve && voitCarriere(c)) OngletDef(id: 'carriere', libelle: 'Carrière', construire: (_) => OngletCarriereAgent(agent: e, c: c)),
        OngletDef(id: 'planning', libelle: 'Planning du mois', construire: (_) => _planning(vac, gardes, permanences)),
        // PLANNING INDIVIDUEL (16/11/2026) : le régime effectif de l'agent, son calendrier (semaine ou mois) et l'édition de son régime individuel.
        OngletDef(id: 'planning-individuel', libelle: 'Planning individuel', construire: (_) => OngletPlanningIndividuel(agent: e, c: c, ctx: ctx)),
        OngletDef(id: 'primes', libelle: 'Primes', construire: (_) => remuneration ? _primes(e, gardes, permanences) : const MentionRemunerationReservee()),
        OngletDef(id: 'presences', libelle: 'Présences & congés', construire: (_) => _presences(e)),
        OngletDef(id: 'evaluations', libelle: 'Évaluations & sanctions', construire: (_) => remuneration ? _evaluations(e) : const MentionRemunerationReservee()),
        OngletDef(id: 'assurances', libelle: 'Assurances', construire: (_) => remuneration ? _assurances(e) : const MentionRemunerationReservee()),
        // DOSSIER & DÉPART (Direction, 06/12/2026) : clôture du départ (cascade), compte utilisateur lié, contacts d'urgence, pièces du dossier. Jamais à la portée d'équipe.
        if (!reserve) OngletDef(id: 'dossier', libelle: 'Dossier & départ', construire: (_) => OngletDossierAgent(agent: agent, c: c, ctx: ctx)),
      ]),
    ]);
  }

  /// L'onglet se relit au magasin : confirmer une valeur d'attente (ou la saisir au registre) se voit sans fermer la fiche.
  Widget _infosVivantes(Fiche e, DateTime auj, bool remuneration) {
    final col = c.magasin.collection('personnel');
    return ListenableBuilder(
        listenable: col,
        builder: (context, _) {
          final fraisBrut = col.parId(e['id']) ?? e;
          final frais = _portee == PorteePersonnel.equipe ? masquerFichePersonnelEquipeRh(fraisBrut) : fraisBrut;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_infos(frais, auj, remuneration), if (remuneration) _valeursAttente(frais)]);
        });
  }

  /// Les VALEURS D'ATTENTE de l'agent (salaire, catégorie, date d'embauche, CNSS) : chacune est nommée, et « Confirmer » (motif obligatoire, journalisé, geste réservé
  /// `rh_confirmer_valeur`) la retient telle quelle. Une valeur vide ne se confirme pas : elle se saisit (modifier la fiche).
  Widget _valeursAttente(Fiche e) {
    // BF 6 : une valeur d'attente ne se lit ni ne se confirme depuis la portée d'équipe (`VALEUR_ATTENTE_HORS_PORTEE`) : le bloc est ABSENT.
    if (controlerPorteeValeurAttenteRh(_portee) != null) return const SizedBox.shrink();
    final champs = rhaValeursEnAttente(e, rhaAttentePersonnel);
    if (champs.isEmpty) return const SizedBox.shrink();
    final peut = gestePeutEcran(c, gesteRhConfirmerValeur);
    return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          NoteSigh(
              'Valeurs d’attente de cet agent : ${champs.map((x) => rhaLibellesAttente[x] ?? x).join(', ')}. Elles figurent à la fiche, au registre et sur les pièces (bulletin, fiche individuelle) tant qu’elles ne sont pas arrêtées.',
              ton: TonSigh.attention,
              icone: LucideIcons.hourglass),
          for (final champ in champs)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(children: [
                  Expanded(child: Text('${(rhaLibellesAttente[champ] ?? champ)[0].toUpperCase()}${(rhaLibellesAttente[champ] ?? champ).substring(1)} : valeur d’attente', style: const TextStyle(fontSize: 13, color: JetonsShell.slate700))),
                  if (peut)
                    BoutonSigh(
                        libelle: 'Confirmer',
                        icone: LucideIcons.badgeCheck,
                        taille: TailleBouton.sm,
                        variante: VarianteBouton.secondaire,
                        onPressed: () => _confirmer(e, champ)),
                ])),
        ]));
  }

  Future<void> _confirmer(Fiche e, String champ) async {
    final hors = controlerPorteeValeurAttenteRh(_portee);
    if (hors != null) {
      if (ctx.mounted) ToastsSigh.afficher(ctx, 'Confirmation refusée.', type: TypeToast.erreur, detail: hors.motif);
      return;
    }
    final libelle = rhaLibellesAttente[champ] ?? champ;
    final motif = await confirmerAvecMotif(ctx,
        titre: 'Confirmer le $libelle ?',
        message: 'Le $libelle de ${e['nomComplet']} est une valeur d’attente. La confirmer la retient telle quelle et retire le marquage « provisoire ». L’opération est journalisée.',
        motifObligatoire: false);
    if (motif == null) return;
    final r = rhaConfirmerValeur(
        agent: e, champ: champ, motif: motif, role: c.role, auteur: acteur(c).nom.isEmpty ? 'Utilisateur non identifié' : acteur(c).nom, jour: iso(c.aujourdhui), gestes: droitsGestesEcran(c));
    if (r['ok'] != true) {
      if (ctx.mounted) ToastsSigh.afficher(ctx, 'Confirmation refusée.', type: TypeToast.erreur, detail: '${r['motif']}');
      return;
    }
    final annuler = c.magasin.collection('personnel').mettreAJour(e['id'], (r['patch'] as Map).cast<String, Object?>());
    if (ctx.mounted) ToastsSigh.afficher(ctx, 'Valeur confirmée.', type: TypeToast.succes, detail: 'Le $libelle de ${e['nomComplet']} est retenu ; motif journalisé.', annuler: annuler);
  }

  Widget _infos(Fiche e, DateTime auj, bool remuneration) {
    final res = _portee == PorteePersonnel.equipe;
    return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: DescListeSigh([
          ('Matricule', '${e['matricule']}'),
          ('Nom et prénoms', '${e['nomComplet']}'),
          ('Sexe', e['sexe'] == 'F' ? 'Féminin' : (e['sexe'] == 'M' ? 'Masculin' : 'Non renseigné')),
          ('Fonction', rhaFonctionLabel(e['fonction'])),
          ('Poste', textePosteAffiche(c.magasin, e, auj)),
          ('Service', e['service'] as String?),
          ('Catégorie / échelon', res ? remunerationReservee : '${e['categorie'] ?? ''}${e['categorieProvisoire'] == true ? ' (à renseigner : valeur d’attente à confirmer)' : ''}'),
          ('Date d’embauche', res ? remunerationReservee : rhaDateFR(e['dateEmbauche']) + (e['dateEmbaucheProvisoire'] == true ? ' (provisoire : valeur d’attente à confirmer)' : '')),
          ('Ancienneté', res ? remunerationReservee : rhaAncienneteLongue(e['dateEmbauche'], auj)),
          ('Numéro CNSS', remuneration ? '${e['cnss'] ?? ''}${e['cnssProvisoire'] == true ? ' (à renseigner : valeur d’attente à confirmer)' : ''}' : remunerationReservee),
          ('IFU', '${e['ifu'] ?? ''}'.trim().isEmpty ? 'Non renseigné (facultatif)' : '${e['ifu']}'),
          ('Téléphone', e['telephone'] as String?),
          ('Situation matrimoniale', e['situation'] as String?),
          // Champs FACULTATIFS du dossier (réponses de la Direction du 24/11/2026) : vides, « — ».
          ('Date de naissance', rhaVrai(e['dateNaissance']) ? rhaDateFR(e['dateNaissance']) : null),
          ('Date de sortie', rhaVrai(e['dateSortie']) ? rhaDateFR(e['dateSortie']) : null),
          ('Motif de sortie', e['motifSortie'] as String?),
          // Le salaire FAIT FOI par la ligne validée en vigueur (réponses de la Direction du 24/11/2026) ; le champ du dossier n'en est que le rappel, dit tel quel sans ligne.
          ('Salaire de base', remuneration ? _salaireAffiche(e, auj) : remunerationReservee),
        ]),
      );
  }

  /// Le salaire de base affiché : la ligne VALIDÉE en vigueur, sinon le salaire du dossier, dit « non validé » (aucun montant inventé).
  String _salaireAffiche(Fiche e, DateTime auj) {
    final l = ligneEnVigueur(lignesRemunerationDuMagasin(c.magasin), '${e['id']}', iso(auj));
    if (l != null) return money(l.nouveauMontant);
    return moneyOu(e['salaireBase']) + (e['salaireProvisoire'] == true ? ' (provisoire : valeur d’attente à confirmer)' : (rhaVrai(e['salaireBase']) ? ' (dossier, non validé)' : ''));
  }

  Widget _planning(List<Fiche> vac, int gardes, int permanences) {
    if (vac.isEmpty) return const Padding(padding: EdgeInsets.only(top: 16), child: VideSigh('Aucune vacation programmée ce mois-ci.', icone: LucideIcons.calendar));
    return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          KpiGrilleSigh(colonnes: 2, kpis: [
            KpiSigh(libelle: 'Gardes', valeur: nombre(gardes), icone: LucideIcons.moon, ton: TonSigh.danger),
            KpiSigh(libelle: 'Permanences', valeur: nombre(permanences), icone: LucideIcons.sun, ton: TonSigh.attention),
          ]),
          const SizedBox(height: 12),
          MiniTableauSigh(colonnes: [
            ColonneMini('Date', (p) => dateJour(rhaDate(p['date'])!)),
            ColonneMini('Vacation', (p) => rhaTypePlanningLabel(p['type']),
                rendu: (p) => BadgeSigh(rhaTypePlanningLabel(p['type']), ton: matTon(rhaTypePlanningTon(p['type'])))),
            // RG-11 : une vacation « à valider » ne compte pas (gardes, permanences, primes) ; la colonne le dit.
            ColonneMini('Statut', (p) => vacationCompteRh(p) && p['statut'] == 'validee' ? 'Validée' : 'À valider',
                rendu: (p) => vacationCompteRh(p) && p['statut'] == 'validee' ? rhaBadgeStatut('validee') : const BadgeSigh('À valider', ton: TonSigh.attention)),
          ], lignes: vac),
        ]));
  }

  /// L'avis d'une activité fermée dans Paramètres système (PRD P0-5) : l'onglet reste, et DIT pourquoi il ne montre rien.
  Widget _activiteFermee(PaiBascule b, IconData icone) => Padding(
      padding: const EdgeInsets.only(top: 16),
      child: VideSigh('Activité « ${b.libelle} » fermée dans Paramètres système. ${b.effet}', icone: icone));

  Widget _primes(Fiche e, int gardes, int permanences) {
    if (!paiActivites(c.magasin.collection('modulesActifs').toutes).primesNs132) return _activiteFermee(paiBasculeNs132, LucideIcons.gift);
    final lignes = rhaPrimesAgent(c.magasin.collection('grillePrimes').actives, e['fonction'], gardes, permanences,
        historique: c.magasin.collection('historiquePrimes').actives,
        designations: c.magasin.collection('beneficiairesPrimes').actives,
        agentId: e['id'],
        date: iso(c.aujourdhui));
    if (lignes.isEmpty) return const Padding(padding: EdgeInsets.only(top: 16), child: VideSigh('Aucune prime prévue pour cette fonction par la note de service.', icone: LucideIcons.gift));
    return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          NoteSigh('Grille issue de la note de service en vigueur depuis le ${rhaDateFR(admNs132.dateEffet)}.'),
          const SizedBox(height: 12),
          MiniTableauSigh(colonnes: [
            ColonneMini('Prime', (l) => '${l['prime']}'),
            ColonneMini('Mode', (l) => '${l['mode']}'),
            ColonneMini('Montant unitaire', (l) => money(l['montant'], avecDevise: false), droite: true),
            ColonneMini('Nombre', (l) => '${l['nb']}', droite: true),
            ColonneMini('Total du mois', (l) => money(l['total'], avecDevise: false),
                droite: true, rendu: (l) => Text(money(l['total'], avecDevise: false), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: JetonsShell.slate800))),
          ], lignes: [
            for (final l in lignes) {'prime': l.prime, 'mode': l.mode, 'montant': l.montant, 'nb': l.nb, 'total': l.total}
          ]),
        ]));
  }

  Widget _presences(Fiche e) {
    final pres = [for (final x in c.magasin.collection('presences').actives) if (x['employeId'] == e['id']) x];
    final cong = [for (final x in c.magasin.collection('conges').actives) if (x['employeId'] == e['id']) x];
    final presTri = trierPar(pres, (x) => x['date'], descendant: true).take(15).toList();
    final congTri = trierPar(cong, (x) => x['dateDebut'], descendant: true);
    return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CarteSigh(
              titre: 'Présences et absences',
              child: pres.isEmpty
                  ? const VideSigh('Aucun relevé de présence.', icone: LucideIcons.calendarCheck)
                  : MiniTableauSigh(colonnes: [
                      ColonneMini('Date', (x) => rhaDateFR(x['date'])),
                      ColonneMini('État', (x) => rhaStatutBadge(x['etat'] ?? x['statutPresence'] ?? 'valide').$1, rendu: (x) => rhaBadgeStatut(x['etat'] ?? x['statutPresence'] ?? 'valide')),
                      ColonneMini('Arrivée', (x) => rhaVrai(x['heureArrivee']) ? '${x['heureArrivee']}' : '—'),
                      ColonneMini('Observation', (x) => rhaVrai(x['observation']) ? '${x['observation']}' : '—'),
                    ], lignes: presTri)),
          const SizedBox(height: 12),
          CarteSigh(
              titre: 'Congés',
              child: cong.isEmpty
                  ? const VideSigh('Aucun congé enregistré.', icone: LucideIcons.palmtree)
                  : MiniTableauSigh(colonnes: [
                      // E621 : les congés portent `nature` et `duree` — la maquette lisait `type` et `jours` (« — » partout) ; corrigé à la source.
                      ColonneMini('Type', (x) => '${x['nature'] ?? x['type'] ?? x['typeConge'] ?? '—'}'),
                      ColonneMini('Du', (x) => rhaDateFR(x['dateDebut'])),
                      ColonneMini('Au', (x) => rhaDateFR(x['dateFin'])),
                      ColonneMini('Jours', (x) => rhaVrai(x['duree'] ?? x['jours']) ? '${x['duree'] ?? x['jours']}' : '—', droite: true),
                      ColonneMini('État', (x) => rhaStatutBadge(x['statutConge'] ?? 'valide').$1, rendu: (x) => rhaBadgeStatut(x['statutConge'] ?? 'valide')),
                    ], lignes: congTri)),
        ]));
  }

  Widget _evaluations(Fiche e) {
    if (!paiActivites(c.magasin.collection('modulesActifs').toutes).sanctionsNs131) return _activiteFermee(paiBasculeNs131, LucideIcons.clipboardCheck);
    final evs = [for (final x in c.magasin.collection('evaluations').actives) if (x['employeId'] == e['id']) x];
    if (evs.isEmpty) return const Padding(padding: EdgeInsets.only(top: 16), child: VideSigh('Aucune évaluation enregistrée.', icone: LucideIcons.clipboardCheck));
    final sanctions = evs.where((x) => rhaNum(x['prelevementPct']) > 0).length;
    return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          sanctions > 0
              ? NoteSigh('$sanctions évaluation(s) ayant entraîné une retenue. La retenue découle du barème d’évaluation ; elle se corrige en modifiant l’évaluation.',
                  ton: TonSigh.attention, icone: LucideIcons.triangleAlert)
              : const NoteSigh('Aucune retenue sur la période — évaluations conformes au barème d’évaluation.', ton: TonSigh.succes, icone: LucideIcons.circleCheck),
          const SizedBox(height: 12),
          MiniTableauSigh(colonnes: [
            ColonneMini('Période', (x) => rhaVrai(x['periode']) ? '${x['periode']}' : rhaDateFR(x['date'])),
            ColonneMini('Note', (x) => '${x['note'] ?? '—'} / 20', droite: true),
            ColonneMini('Retenue', (x) => rhaNum(x['prelevementPct']) > 0 ? '${x['prelevementPct']} %' : 'Aucune', droite: true,
                rendu: (x) => rhaNum(x['prelevementPct']) > 0
                    ? Text('${x['prelevementPct']} %', style: const TextStyle(color: JetonsShell.danger600, fontWeight: FontWeight.w600, fontSize: 14))
                    : const BadgeSigh('Aucune', ton: TonSigh.succes)),
            ColonneMini('Évaluateur', (x) => rhaVrai(x['evaluateur']) ? '${x['evaluateur']}' : '—'),
          ], lignes: trierPar(evs, (x) => x['date'], descendant: true).take(12).toList()),
        ]));
  }

  List<ChampDef> get _champsAss => [
        ChampDef(nom: 'type', libelle: 'Type de couverture', type: TypeChamp.select, requis: true, options: rhaOptions(rhaTypesCouverture)),
        const ChampDef(nom: 'organisme', libelle: 'Organisme', requis: true, col: ColChamp.plein),
        const ChampDef(nom: 'numeroAdhesion', libelle: 'N° d’adhésion', requis: true),
        const ChampDef(nom: 'taux', libelle: 'Taux de couverture (%)', type: TypeChamp.nombre),
        const ChampDef(nom: 'dateDebut', libelle: 'Début de validité', type: TypeChamp.date, requis: true),
        const ChampDef(nom: 'dateFin', libelle: 'Fin de validité', type: TypeChamp.date),
        const ChampDef(nom: 'beneficiaires', libelle: 'Ayants droit couverts', type: TypeChamp.nombre),
        const ChampDef(nom: 'observation', libelle: 'Observation', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
      ];

  /// Les couvertures du personnel relèvent du DOSSIER RH : aucune écriture comptable, aucune recette (vague 20).
  Widget _assurances(Fiche e) {
    final col = c.magasin.collection(_col);
    return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: ListenableBuilder(
            listenable: col,
            builder: (context, _) {
              final rows = [for (final x in col.actives) if (x['employeId'] == e['id']) x];
              Fiche transformer(Map<String, Object?> v, Fiche? ex) {
                final f = {...v, 'taux': admNombre(v['taux']), 'beneficiaires': admNombre(v['beneficiaires'])};
                if (ex == null) {
                  f['employeId'] = e['id'];
                  f['agent'] = e['nomComplet'];
                }
                return matSansNuls(f);
              }

              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const NoteSigh('Couvertures de l’agent — dossier RH. Elles ne figurent pas dans les recettes de la clinique.', icone: LucideIcons.shieldCheck),
                const SizedBox(height: 12),
                TableauSigh(
                  colonnes: [
                    ColonneTableau(cle: 'type', libelle: 'Couverture', rendu: (_, x) => BadgeSigh('${x['type']}', ton: TonSigh.navy)),
                    const ColonneTableau(cle: 'organisme', libelle: 'Organisme'),
                    ColonneTableau(cle: 'numeroAdhesion', libelle: 'N° d’adhésion', sansCoupure: true, rendu: (_, x) => matRef(x['numeroAdhesion'])),
                    ColonneTableau(cle: 'taux', libelle: 'Taux', droite: true, texte: (x) => x['taux'] != null ? '${x['taux']} %' : '—'),
                    ColonneTableau(
                        cle: 'dateDebut',
                        libelle: 'Validité',
                        sansCoupure: true,
                        texte: (x) => '${rhaDateFR(x['dateDebut'])}${rhaVrai(x['dateFin']) ? ' → ${rhaDateFR(x['dateFin'])}' : ' → en cours'}',
                        rendu: (_, x) {
                          final d = rhaDate(x['dateFin']);
                          final expire = d != null && d.isBefore(c.aujourdhui);
                          return Text('${rhaDateFR(x['dateDebut'])}${rhaVrai(x['dateFin']) ? ' → ${rhaDateFR(x['dateFin'])}' : ' → en cours'}',
                              style: TextStyle(
                                  color: expire ? JetonsShell.danger600 : JetonsShell.slate600, fontSize: 12, height: 16 / 12, fontWeight: expire ? FontWeight.w600 : FontWeight.w400));
                        }),
                    ColonneTableau(cle: 'beneficiaires', libelle: 'Ayants droit', droite: true, texte: (x) => x['beneficiaires'] != null ? '${x['beneficiaires']}' : '—'),
                  ],
                  lignes: rows,
                  taillePage: 8,
                  nomExport: 'assurances-personnel',
                  messageVide: 'Aucune couverture enregistrée pour cet agent.',
                  actions: [
                    if (c.droit.editer)
                      BoutonSigh(
                          libelle: 'Nouveau',
                          icone: LucideIcons.plus,
                          taille: TailleBouton.sm,
                          onPressed: () => admSaisir(ctx,
                              col: col,
                              champs: _champsAss,
                              titreCreation: 'Nouvelle couverture',
                              entite: 'Couverture',
                              prefixeId: 'ASP',
                              initiales: {'dateDebut': iso(c.aujourdhui), 'taux': '80', 'beneficiaires': '0'},
                              fiche: transformer)),
                  ],
                  archivage: ArchivageLot(collection: col, droit: c.droit.annuler),
                  actionsLigne: (context, x) => admActionsLigne(ctx, c, col, x,
                      modifier: (f) => admSaisir(ctx, col: col, champs: _champsAss, titreCreation: '', entite: 'Couverture', existante: f, fiche: transformer)),
                ),
              ]);
            }));
  }
}
