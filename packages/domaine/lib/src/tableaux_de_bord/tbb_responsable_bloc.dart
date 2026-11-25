/// TABLEAU DE BORD DU RESPONSABLE BLOC OPÉRATOIRE (`dash-responsable-bloc`, demande de la Direction du 25/11/2026 : « indicateurs du métier, liste du jour, alertes, accès
/// rapides ; aucune valeur inventée »). La maquette n'a pas de tableau propre à ce rôle : il n'y a donc pas de vecteur à rejouer, les règles sont éprouvées par
/// `test/tbb_responsable_bloc_test.dart`.
///
/// Tout est LU dans les collections du bloc, sans rien dupliquer ni écrire : interventions programmées (`interventionsBloc`), salles (`sallesBloc`), consentements
/// (`consentementsBloc`), check-listes (`checklistsBloc`), comptes rendus opératoires (`crOperatoires`). Les règles de rattachement sont celles du dossier opératoire
/// (`blocDossierOperatoire`) et de l'occupation (`blocOccupation`) : un indicateur n'a pas sa propre définition d'une « check-liste manquante ».
///
/// Ce que le logiciel ne connaît pas n'est pas compté : une salle sans plage d'ouverture n'a pas de taux d'occupation (« non calculable », jamais zéro) ; un compte rendu
/// opératoire ne porte aucune marque « relu » : « à relire » désigne les comptes rendus des sept derniers jours (période dite à l'écran).
library;

import '../format/format_fr.dart' show nombre;
import '../hospitalisation/bloc_programmation.dart';
import 'tbb_regles.dart';

String _s(Object? v) => '${v ?? ''}';
bool _actif(Map<String, Object?> f) => f['statut'] != 'archive' && f['actif'] != false;
String _jour(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Une intervention du jour, telle que la liste la montre : l'heure, le patient, l'acte, la salle, l'état et ce qui manque encore à son dossier.
class InterventionDuJourBloc {
  const InterventionDuJourBloc({required this.fiche, required this.heure, required this.patient, required this.acte, required this.salle, required this.etat, required this.manques});
  final Map<String, Object?> fiche;
  final String heure, patient, acte, salle, etat;

  /// Les libellés des étapes obligatoires du dossier opératoire encore manquantes (consentement, CPA, check-listes, comptes rendus).
  final List<String> manques;
}

/// L'occupation d'une salle sur la semaine en cours : `taux` est `null` quand la salle n'a pas de plage d'ouverture (non calculable).
class OccupationSalleBloc {
  const OccupationSalleBloc({required this.salle, required this.taux, required this.interventions});
  final String salle;
  final double? taux;
  final int interventions;
}

/// Une alerte du tableau : un libellé, le nombre de cas et l'écran où agir.
class AlerteBloc {
  const AlerteBloc(this.libelle, this.nombre, this.ecran, this.ton);
  final String libelle;
  final int nombre;
  final String ecran, ton;
}

/// Le relevé complet du tableau du Responsable Bloc Opératoire.
class ReleveResponsableBloc {
  const ReleveResponsableBloc({required this.releve, required this.duJour, required this.occupation, required this.alertes, required this.semaineDu, required this.semaineAu});
  final TbbReleve releve;
  final List<InterventionDuJourBloc> duJour;
  final List<OccupationSalleBloc> occupation;
  final List<AlerteBloc> alertes;

  /// La semaine lue (du lundi au dimanche contenant le jour), dates AAAA-MM-JJ.
  final String semaineDu, semaineAu;
}

/// Lit le tableau du Responsable Bloc Opératoire au jour [auj].
ReleveResponsableBloc tbbResponsableBloc({
  required Iterable<Map<String, Object?>> interventions,
  required Iterable<Map<String, Object?>> salles,
  required Iterable<Map<String, Object?>> consentements,
  required Iterable<Map<String, Object?>> checklists,
  required Iterable<Map<String, Object?>> comptesRendus,
  Iterable<Map<String, Object?>> cpa = const [],
  Iterable<Map<String, Object?>> cra = const [],
  required DateTime auj,
}) {
  final jour = _jour(auj);
  final lundi = DateTime(auj.year, auj.month, auj.day - (auj.weekday - 1));
  final du = _jour(lundi);
  final au = _jour(DateTime(lundi.year, lundi.month, lundi.day + 6));
  final actives = [for (final i in interventions) if (_actif(i)) i];
  final vivantes = [for (final i in actives) if (_s(i['etat']) != blocEtatAnnulee) i];
  final duJourFiches = [for (final i in vivantes) if (_s(i['date']) == jour) i]..sort((a, b) => _s(a['heure']).compareTo(_s(b['heure'])));
  final semaine = [for (final i in vivantes) if (_s(i['date']).compareTo(du) >= 0 && _s(i['date']).compareTo(au) <= 0) i];
  final enCours = [for (final i in actives) if (_s(i['etat']) == blocEtatEnCours) i];
  final nomsSalles = {for (final s in salles) _s(s['id']): _s(s['libelle']).isNotEmpty ? _s(s['libelle']) : _s(s['nom'])};

  List<EtapeDossierBloc> dossier(Map<String, Object?> i) =>
      blocDossierOperatoire(i, consentements: consentements, cpa: cpa, checklists: checklists, cra: cra, cro: comptesRendus);

  // Consentements non signés : interventions à venir ou en cours (programmées ou en cours) sans consentement valable.
  final sansConsentement = [
    for (final i in actives)
      if ((_s(i['etat']) == blocEtatProgrammee || _s(i['etat']) == blocEtatEnCours) && _s(i['date']).compareTo(jour) >= 0 && blocConsentementValable(_s(i['id']), consentements) == null) i
  ];
  // Check-listes incomplètes : celles qui sont commencées sans être cochées en entier (même règle que le tableau du chirurgien) ; et les interventions terminées
  // dont le dossier n'a pas sa check-liste d'entrée ou de sortie.
  final checklistsIncompletes = [for (final c in tbbActives(checklists)) if (tbbChecklistIncomplete(c)) c];
  final termineesSansChecklist = [
    for (final i in actives)
      if (_s(i['etat']) == blocEtatTerminee && dossier(i).any((e) => !e.faite && (e.id == 'checklist_entree' || e.id == 'checklist_sortie'))) i
  ];
  final termineesSansCro = [
    for (final i in actives)
      if (_s(i['etat']) == blocEtatTerminee && dossier(i).any((e) => !e.faite && e.id == 'cro')) i
  ];
  final debut7 = _jour(DateTime(auj.year, auj.month, auj.day - 6));
  final croARelire = [
    for (final r in tbbActives(comptesRendus))
      if (_s(r['dateOperation']).length >= 10 && _s(r['dateOperation']).substring(0, 10).compareTo(debut7) >= 0 && _s(r['dateOperation']).substring(0, 10).compareTo(jour) <= 0) r
  ];

  final occupation = [
    for (final s in salles)
      if (_actif(s))
        () {
          final o = blocOccupation(s, actives, du: du, au: au);
          return OccupationSalleBloc(salle: nomsSalles[_s(s['id'])] ?? _s(s['id']), taux: o.taux, interventions: o.interventions);
        }()
  ];

  final duJour = [
    for (final i in duJourFiches)
      InterventionDuJourBloc(
        fiche: i,
        heure: _s(i['heure']),
        patient: _s(i['patient']).isNotEmpty ? _s(i['patient']) : _s(i['patientCode']),
        acte: _s(i['acte']),
        salle: nomsSalles[_s(i['salleId'])] ?? _s(i['salleId']),
        etat: blocEtatLibelle(i['etat']),
        manques: [for (final e in blocEtapesManquantes(dossier(i))) e.libelle],
      )
  ];

  final alertes = [
    if (sansConsentement.isNotEmpty) AlerteBloc('Intervention(s) à venir sans consentement éclairé signé', sansConsentement.length, 'm3-bloc-dossier', 'danger'),
    if (checklistsIncompletes.isNotEmpty) AlerteBloc('Check-liste(s) commencée(s) et incomplète(s)', checklistsIncompletes.length, 'm3-bloc-checklist', 'warning'),
    if (termineesSansChecklist.isNotEmpty) AlerteBloc('Intervention(s) terminée(s) sans check-liste d’entrée ou de sortie', termineesSansChecklist.length, 'm3-bloc-checklist', 'warning'),
    if (termineesSansCro.isNotEmpty) AlerteBloc('Intervention(s) terminée(s) sans compte rendu opératoire', termineesSansCro.length, 'm3-bloc-cro', 'warning'),
  ];

  final aSignaler = sansConsentement.length + checklistsIncompletes.length + termineesSansChecklist.length + termineesSansCro.length;
  return ReleveResponsableBloc(
    releve: TbbReleve(
      TbbRegard(
        valeur: duJourFiches.length,
        unite: 'intervention(s)',
        question: 'programmées aujourd’hui au bloc',
        vide: 'Aucune intervention n’est programmée aujourd’hui.',
        ton: aSignaler > 0 ? 'warning' : 'info',
        icone: 'calendar-clock',
        ecran: 'm3-bloc-programmation',
        lienLabel: 'Programmation du bloc',
        note: 'Une étape manquante du dossier opératoire est signalée, jamais bloquante : l’urgence n’attend pas.',
      ),
      [
        TbbKpi('Programmées cette semaine', nombre(semaine.length), 'calendar-days', 'navy', indice: 'hors interventions annulées'),
        TbbKpi('En cours', nombre(enCours.length), 'activity', 'info'),
        TbbKpi('Check-listes incomplètes', nombre(checklistsIncompletes.length + termineesSansChecklist.length), 'clipboard-check', 'warning',
            indice: 'commencées et incomplètes, ou absentes d’une intervention terminée'),
        TbbKpi('Consentements non signés', nombre(sansConsentement.length), 'file-signature', 'danger', indice: 'interventions à venir ou en cours'),
        TbbKpi('Comptes rendus à relire', nombre(croARelire.length), 'file-text', 'navy', indice: 'opérations des sept derniers jours'),
      ],
    ),
    duJour: duJour,
    occupation: occupation,
    alertes: alertes,
    semaineDu: du,
    semaineAu: au,
  );
}
