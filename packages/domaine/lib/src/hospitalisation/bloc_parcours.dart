/// LE PARCOURS OPÉRATOIRE D'UNE INTERVENTION (Direction, 24/11/2026, image 155 : « Dossier opératoire » repris avec son design et son contenu).
///
/// Le parcours LIT les fiches des écrans existants (consentement, consultation pré-anesthésique, bilan, check-listes, comptes rendus, relevés, ordonnances) : rien n'est copié, rien n'est écrit.
/// Chaque étape porte un ÉTAT : « à faire » (pas encore l'heure), « en cours » (c'est l'étape du moment), « fait » (une fiche existe), « manquant » (l'étape aurait dû être faite : la phase
/// est passée), « sans objet » (intervention annulée). Une étape manquante est SIGNALÉE, jamais bloquante ici : la seule règle qui bloque reste celle de `blocRefusTransition`
/// (`CONSENTEMENT_REQUIS` au démarrage, sauf urgence).
library;

import 'bloc_programmation.dart';
import 'hos_regles.dart' show hosRelevesDe;

const String blocEtapeAFaire = 'a_faire';
const String blocEtapeEnCours = 'en_cours';
const String blocEtapeFaite = 'fait';
const String blocEtapeManquante = 'manquant';
const String blocEtapeSansObjet = 'sans_objet';

/// Le libellé d'un état d'étape.
String blocEtapeEtatLibelle(String etat) => switch (etat) {
      blocEtapeAFaire => 'À faire',
      blocEtapeEnCours => 'En cours',
      blocEtapeFaite => 'Fait',
      blocEtapeManquante => 'Manquant',
      blocEtapeSansObjet => 'Sans objet',
      _ => etat,
    };

/// Les trois phases, dans l'ordre.
const List<({String id, String libelle})> blocPhasesParcours = [
  (id: 'pre', libelle: 'Pré-opératoire'),
  (id: 'per', libelle: 'Per-opératoire'),
  (id: 'post', libelle: 'Post-opératoire'),
];

/// Une étape du parcours : l'écran propriétaire, la fiche lue (ou `null`), l'état, une précision éventuelle.
class EtapeParcoursBloc {
  const EtapeParcoursBloc({required this.id, required this.phase, required this.libelle, required this.ecran, required this.etat, this.fiche, this.detail});
  final String id;
  final String phase;
  final String libelle;
  final String ecran;
  final String etat;
  final Map<String, Object?>? fiche;
  final String? detail;
  bool get faite => etat == blocEtapeFaite;
}

/// La complétude : étapes faites sur étapes attendues (hors « sans objet »).
class CompletudeParcoursBloc {
  const CompletudeParcoursBloc(this.faites, this.total, this.manquantes);
  final int faites;
  final int total;
  final int manquantes;
  int get pourcent => total == 0 ? 0 : (faites * 100 / total).round();
  bool get complet => total > 0 && faites == total;
}

String _t(Object? v) => '${v ?? ''}'.trim();
bool _ok(Map<String, Object?> f) => f['statut'] != 'archive' && f['actif'] != false;
bool _vrai(Object? v) => v == true || '$v'.toLowerCase() == 'true' || '$v'.toLowerCase() == 'oui' || '$v' == '1';
String _jour(Object? v) {
  final t = _t(v);
  return t.length >= 10 ? t.substring(0, 10) : t;
}

/// Le parcours complet d'une intervention, dans l'ordre pré, per, post.
List<EtapeParcoursBloc> blocParcoursOperatoire(
  Map<String, Object?> intervention, {
  Iterable<Map<String, Object?>> consentements = const [],
  Iterable<Map<String, Object?>> cpa = const [],
  Iterable<Map<String, Object?>> checklists = const [],
  Iterable<Map<String, Object?>> cra = const [],
  Iterable<Map<String, Object?>> cro = const [],
  Iterable<Map<String, Object?>> demandesAnalyses = const [],
  Iterable<Map<String, Object?>> constantes = const [],
  Iterable<Map<String, Object?>> admissions = const [],
  Iterable<Map<String, Object?>> releves = const [],
  Iterable<Map<String, Object?>> ordonnances = const [],
}) {
  final base = {
    for (final e in blocDossierOperatoire(intervention, consentements: consentements, cpa: cpa, checklists: checklists, cra: cra, cro: cro)) e.id: e
  };
  final etat = _t(intervention['etat']);
  final annulee = etat == blocEtatAnnulee;
  final rangCourant = etat == blocEtatTerminee ? 2 : (etat == blocEtatEnCours ? 1 : 0);
  final urgence = intervention['urgence'] == true;
  final jour = _jour(intervention['date']);
  final pid = _t(intervention['patientId']);
  final code = _t(intervention['patientCode']);

  String etatAbsent(String phase) {
    if (annulee) return blocEtapeSansObjet;
    final rang = phase == 'pre' ? 0 : (phase == 'per' ? 1 : 2);
    if (rang < rangCourant) return blocEtapeManquante;
    if (rang > rangCourant) return blocEtapeAFaire;
    return rangCourant == 0 ? blocEtapeAFaire : blocEtapeEnCours;
  }

  EtapeParcoursBloc etape(String id, String phase, String libelle, String ecran, Map<String, Object?>? fiche, {String? detail}) => EtapeParcoursBloc(
      id: id, phase: phase, libelle: libelle, ecran: ecran, fiche: fiche, detail: detail, etat: fiche != null ? blocEtapeFaite : etatAbsent(phase));

  EtapeParcoursBloc deBase(String id, String phase, {String? detail}) {
    final b = base[id]!;
    return etape(id, phase, b.libelle, b.ecran, b.fiche, detail: detail);
  }

  // Bilan : la dernière demande d'analyses du patient à la date de l'intervention ou avant (rattachée à l'intervention, à défaut au patient).
  Map<String, Object?>? bilan;
  {
    final idI = _t(intervention['id']);
    bool rattachee(Map<String, Object?> d) {
      if (idI.isNotEmpty && _t(d['interventionId']) == idI) return true;
      return _t(d['interventionId']).isEmpty && pid.isNotEmpty && _t(d['patientId']) == pid && _jour(d['dateHeure']).compareTo(jour) <= 0;
    }

    final l = [for (final d in demandesAnalyses) if (_ok(d) && rattachee(d)) d];
    l.sort((a, b) => _t(a['dateHeure']).compareTo(_t(b['dateHeure'])));
    bilan = l.isEmpty ? null : l.last;
  }
  final cpaF = base['cpa']!.fiche;
  final jeune = cpaF != null && _vrai(cpaF['jeuneConsigne']) ? cpaF : null;
  final equipe = blocEquipe(intervention);
  final aOperateur = equipe.any((e) => e['poste'] == blocPosteOperateur);
  final aAnesthesie = equipe.any((e) => e['poste'] == blocPosteAnesthesie);
  final craF = base['cra']!.fiche;
  final reveil = craF != null && _t(craF['etatReveil']).isNotEmpty ? craF : null;
  final sortie = craF != null && _t(craF['decisionSortie']).isNotEmpty ? craF : null;
  final suivi = pid.isEmpty
      ? const <Map<String, Object?>>[]
      : [for (final r in hosRelevesDe(pid, constantes: constantes.where(_ok), admissions: admissions.where(_ok), releves: releves.where(_ok))) if (_t(r['date']).compareTo(jour) >= 0) r];
  final prescrites = [for (final o in ordonnances) if (_ok(o) && code.isNotEmpty && _t(o['patientCode']) == code && _jour(o['date']).compareTo(jour) >= 0) o];

  return [
    deBase('consentement', 'pre', detail: urgence && base['consentement']!.fiche == null ? 'Urgence : l’intervention peut démarrer sans cette pièce.' : null),
    deBase('cpa', 'pre'),
    etape('bilan', 'pre', 'Bilan pré-opératoire', 'm3-demande-examen', bilan),
    etape('jeune', 'pre', 'Consigne de jeûne', 'm3-cpa', jeune, detail: cpaF != null && jeune == null ? 'Non cochée à la consultation pré-anesthésique.' : null),
    deBase('checklist_entree', 'per'),
    deBase('cro', 'per'),
    deBase('cra', 'per'),
    deBase('checklist_sortie', 'per'),
    etape('equipe', 'per', 'Équipe affectée', 'm3-bloc-programmation', aOperateur && aAnesthesie ? intervention : null,
        detail: equipe.isEmpty ? 'Aucun membre affecté.' : (!aOperateur ? 'Opérateur non affecté.' : (!aAnesthesie ? 'Anesthésie non affectée.' : null))),
    etape('surveillance', 'post', 'Surveillance et constantes', 'm3-surveillance', suivi.isEmpty ? null : suivi.last),
    etape('reveil', 'post', 'Salle de réveil', 'm3-cr-anesthesie', reveil),
    etape('prescriptions', 'post', 'Prescriptions post-opératoires', 'm2-ordonnances', prescrites.isEmpty ? null : prescrites.last),
    etape('sortie', 'post', 'Décision de sortie de salle', 'm3-cr-anesthesie', sortie),
  ];
}

/// La complétude d'un parcours (les étapes « sans objet » ne comptent pas).
CompletudeParcoursBloc blocCompletudeParcours(List<EtapeParcoursBloc> etapes) {
  final attendues = [for (final e in etapes) if (e.etat != blocEtapeSansObjet) e];
  return CompletudeParcoursBloc(attendues.where((e) => e.faite).length, attendues.length, attendues.where((e) => e.etat == blocEtapeManquante).length);
}
