/// PROGRAMMATION DU BLOC OPÉRATOIRE (M3, Direction, 23/11/2026) : salles, créneaux, interventions, équipes, consentement électronique, dossier opératoire.
///
/// Doctrine :
///  * une SALLE et une PERSONNE ne sont jamais sur deux interventions qui se chevauchent : le refus se NOMME (`SALLE_OCCUPEE`, `PERSONNE_OCCUPEE`) et dit avec quelle intervention ;
///    deux interventions qui se suivent sans se recouvrir (fin = début) sont permises ;
///  * une intervention ANNULÉE ne tient plus ni la salle ni l'équipe ; elle se garde (RG-14 : on n'efface rien), avec son motif ;
///  * une intervention TERMINÉE ou ANNULÉE ne se réécrit plus (`INTERVENTION_FIGEE`) ;
///  * une intervention URGENTE n'attend ni le créneau d'ouverture de la salle ni le consentement signé : le fait est SIGNALÉ, jamais refusé (l'urgence vitale n'attend pas une fiche) ;
///  * la plage d'ouverture d'une salle est une DONNÉE de la salle (référentiel en base) : une salle sans plage n'a pas de taux d'occupation CALCULABLE (« non calculable » n'est pas zéro) ;
///  * le texte du consentement est une donnée versionnée par date, jamais écrit dans le code : sans texte en vigueur, le consentement est refusé (`CONSENTEMENT_TEXTE_ABSENT`) ;
///  * le consentement est signé par le patient ou son représentant (nom, date, empreinte SHA-256 du texte et de la signature) ; une pièce signée ne se réécrit pas, elle se REVOQUE (motif, date).
///
/// Les durées, plages et textes ne sont pas des constantes de clinique : ils viennent des fiches. Aucun nom de rôle n'est écrit ici ; les droits sont des gestes réservés réglables.
library;

import 'dart:convert';

import '../documents/doc_sha256.dart' show docSha256;
import '../patients/pat_patients.dart' show patTypesDocument;
import 'bloc_regles.dart' show BlocRefus;

const String colSallesBloc = 'sallesBloc';
const String colInterventionsBloc = 'interventionsBloc';
const String colConsentementsBloc = 'consentementsBloc';
const String colTextesConsentementBloc = 'textesConsentementBloc';

/// Le TYPE de document de la GED que le consentement réutilise (`patTypesDocument`) : le consentement signé y est rattaché au dossier du patient.
const String blocTypeDocumentConsentement = 'Consentement éclairé';

/// Les états d'une intervention.
const String blocEtatProgrammee = 'programmee';
const String blocEtatEnCours = 'en_cours';
const String blocEtatTerminee = 'terminee';
const String blocEtatAnnulee = 'annulee';
const List<String> blocEtats = [blocEtatProgrammee, blocEtatEnCours, blocEtatTerminee, blocEtatAnnulee];

String blocEtatLibelle(Object? e) => switch ('$e') {
      blocEtatProgrammee => 'Programmée',
      blocEtatEnCours => 'En cours',
      blocEtatTerminee => 'Terminée',
      blocEtatAnnulee => 'Annulée',
      _ => '—',
    };

/// Les POSTES d'une équipe d'intervention (la place tenue dans l'équipe, pas un rôle de la matrice des droits) : identifiant, libellé.
const String blocPosteOperateur = 'operateur';
const String blocPosteAnesthesie = 'anesthesie';
const String blocPosteInstrumentation = 'instrumentation';
const String blocPosteSoinsBloc = 'soins_bloc';
const List<({String id, String libelle})> blocPostesEquipe = [
  (id: blocPosteOperateur, libelle: 'Chirurgien'),
  (id: blocPosteAnesthesie, libelle: 'Anesthésiste'),
  (id: blocPosteInstrumentation, libelle: 'Instrumentiste'),
  (id: blocPosteSoinsBloc, libelle: 'Infirmier de bloc'),
];

String blocPosteLibelle(Object? id) {
  for (final p in blocPostesEquipe) {
    if (p.id == '$id') return p.libelle;
  }
  return '$id';
}

/// Un refus nommé : le code, ce qui s'est passé, le geste qui corrige.
class RefusProgrammationBloc {
  const RefusProgrammationBloc(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;
  @override
  String toString() => '$code : $motif';

  /// Le même refus dans la forme que les écrans du bloc savent dire (message, détail).
  BlocRefus enBlocRefus() => BlocRefus('$code : $motif', geste);
}

const String codeBlocPatientRequis = 'INTERVENTION_PATIENT_REQUIS';
const String codeBlocActeRequis = 'INTERVENTION_ACTE_REQUIS';
const String codeBlocSalleRequise = 'INTERVENTION_SALLE_REQUISE';
const String codeBlocSalleInconnue = 'INTERVENTION_SALLE_INCONNUE';
const String codeBlocInstantInvalide = 'INTERVENTION_INSTANT_INVALIDE';
const String codeBlocDureeInvalide = 'INTERVENTION_DUREE_INVALIDE';
const String codeBlocEquipeSansOperateur = 'EQUIPE_SANS_OPERATEUR';
const String codeBlocPersonneEnDouble = 'EQUIPE_PERSONNE_EN_DOUBLE';
const String codeBlocPosteInconnu = 'EQUIPE_POSTE_INCONNU';
const String codeBlocSalleOccupee = 'SALLE_OCCUPEE';
const String codeBlocPersonneOccupee = 'PERSONNE_OCCUPEE';
const String codeBlocHorsCreneau = 'SALLE_HORS_CRENEAU';
const String codeBlocGesteReserve = 'BLOC_GESTE_RESERVE';
const String codeBlocTransitionInterdite = 'INTERVENTION_TRANSITION_INTERDITE';
const String codeBlocMotifAnnulation = 'INTERVENTION_MOTIF_ANNULATION_REQUIS';
const String codeBlocFigee = 'INTERVENTION_FIGEE';
const String codeBlocSansConsentement = 'CONSENTEMENT_REQUIS';

/// Un texte de consentement n'est signable qu'une fois VALIDÉ par le médecin responsable (geste réservé `bloc_valider_texte_consentement`) ; brouillon : refus nommé.
const String codeConsentementTexteNonValide = 'CONSENTEMENT_TEXTE_NON_VALIDE';
const String codeTexteDejaValide = 'TEXTE_DEJA_VALIDE';
const String codeTexteVide = 'TEXTE_SANS_CONTENU';
const String codeTexteValideFige = 'TEXTE_VALIDE_FIGE';
const String codeConsentementTexteAbsent = 'CONSENTEMENT_TEXTE_ABSENT';
const String codeConsentementSignataire = 'CONSENTEMENT_SIGNATAIRE_REQUIS';
const String codeConsentementQualite = 'CONSENTEMENT_QUALITE_INCONNUE';
const String codeConsentementRepresentant = 'CONSENTEMENT_REPRESENTANT_SANS_LIEN';
const String codeConsentementDejaSigne = 'CONSENTEMENT_DEJA_SIGNE';
const String codeConsentementInterventionClose = 'CONSENTEMENT_INTERVENTION_CLOSE';
const String codeConsentementMotifRevocation = 'CONSENTEMENT_MOTIF_REVOCATION_REQUIS';
const String codeConsentementNonSigne = 'CONSENTEMENT_NON_SIGNE';

String _s(Object? v) => '${v ?? ''}';
bool _actif(Map<String, Object?> f) => f['statut'] != 'archive' && f['actif'] != false;

/// Début et fin d'une intervention (heure locale de la clinique, sans fuseau : la date et l'heure saisies sont celles du mur). `null` si illisible.
({DateTime debut, DateTime fin})? blocIntervalle(Map<String, Object?> i) {
  final d = _s(i['date']).trim();
  final h = _s(i['heure']).trim();
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(d) || !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(h)) return null;
  final debut = DateTime.tryParse('${d}T$h:00');
  final duree = blocDuree(i['dureeMinutes']);
  if (debut == null || duree == null) return null;
  return (debut: debut, fin: debut.add(Duration(minutes: duree)));
}

/// La durée prévue en minutes (entier strictement positif), sinon `null`.
int? blocDuree(Object? v) {
  final n = v is num ? v.toInt() : int.tryParse(_s(v).trim());
  return n == null || n <= 0 ? null : n;
}

/// Deux intervalles se chevauchent s'ils partagent un instant : fin = début ne chevauche PAS.
bool blocChevauche(DateTime debutA, DateTime finA, DateTime debutB, DateTime finB) => debutA.isBefore(finB) && debutB.isBefore(finA);

/// Une intervention occupe-t-elle encore la salle et l'équipe ? (programmée, en cours ou terminée : oui ; annulée ou archivée : non.)
bool blocOccupe(Map<String, Object?> i) => _actif(i) && _s(i['etat']) != blocEtatAnnulee;

/// L'équipe d'une intervention : liste de `{personnelId, nom, poste}`.
List<Map<String, Object?>> blocEquipe(Map<String, Object?> i) => [
      for (final m in (i['equipe'] is List ? i['equipe'] as List : const [])) if (m is Map) m.cast<String, Object?>()
    ];

/// Les CONFLITS de disponibilité d'une intervention candidate : la salle et chaque personne, face aux interventions qui occupent encore. [ignorerId] : l'intervention qu'on modifie.
/// [nomPersonne] : le nom lisible d'une fiche du personnel (`id → nom`).
List<RefusProgrammationBloc> blocConflits({
  required String salleId,
  required DateTime debut,
  required DateTime fin,
  required List<Map<String, Object?>> equipe,
  required Iterable<Map<String, Object?>> existantes,
  String? ignorerId,
  String Function(Object? personnelId)? nomPersonne,
}) {
  final out = <RefusProgrammationBloc>[];
  final dejaPerso = <String>{};
  for (final e in existantes) {
    if (!blocOccupe(e) || (ignorerId != null && _s(e['id']) == ignorerId)) continue;
    final iv = blocIntervalle(e);
    if (iv == null || !blocChevauche(debut, fin, iv.debut, iv.fin)) continue;
    final ref = _s(e['reference']).isEmpty ? _s(e['id']) : _s(e['reference']);
    if (salleId.isNotEmpty && _s(e['salleId']) == salleId) {
      out.add(RefusProgrammationBloc(codeBlocSalleOccupee, 'La salle est déjà prise par l’intervention $ref (${_s(e['date'])} à ${_s(e['heure'])}, ${_s(e['dureeMinutes'])} min).',
          'Choisir une autre salle, un autre horaire, ou annuler $ref en disant pourquoi.'));
    }
    final prises = {for (final m in blocEquipe(e)) _s(m['personnelId'])};
    for (final m in equipe) {
      final p = _s(m['personnelId']);
      if (p.isEmpty || !prises.contains(p) || !dejaPerso.add('$p|$ref')) continue;
      final nom = nomPersonne?.call(p) ?? _s(m['nom']);
      out.add(RefusProgrammationBloc(codeBlocPersonneOccupee, '${nom.isEmpty ? p : nom} est déjà sur l’intervention $ref (${_s(e['date'])} à ${_s(e['heure'])}).',
          'Remplacer cette personne dans l’équipe, ou décaler l’intervention.'));
    }
  }
  return out;
}

/// La plage d'ouverture d'une salle (minutes depuis minuit) : `null` si la salle n'en porte pas (non calculable, jamais devinée).
({int debut, int fin})? blocPlageSalle(Map<String, Object?> salle) {
  int? m(Object? v) {
    final t = _s(v).trim();
    final r = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(t);
    return r == null ? null : int.parse(r.group(1)!) * 60 + int.parse(r.group(2)!);
  }

  final a = m(salle['ouvertureDebut']);
  final b = m(salle['ouvertureFin']);
  if (a == null || b == null || b <= a) return null;
  return (debut: a, fin: b);
}

/// Les jours (1 = lundi … 7 = dimanche) où la salle ouvre ; liste vide ou absente : tous les jours.
Set<int> blocJoursOuverts(Map<String, Object?> salle) {
  final l = salle['joursOuverts'];
  final s = <int>{
    if (l is List)
      for (final x in l)
        if ((x is num ? x.toInt() : int.tryParse('$x')) case final n? when n >= 1 && n <= 7) n
  };
  return s.isEmpty ? {1, 2, 3, 4, 5, 6, 7} : s;
}

/// L'intervention tient-elle dans le CRÉNEAU d'ouverture de la salle ? `true` si la salle n'a pas de plage (rien à comparer : pas de refus inventé).
bool blocDansCreneau(Map<String, Object?> salle, DateTime debut, DateTime fin) {
  final p = blocPlageSalle(salle);
  if (p == null) return true;
  if (!blocJoursOuverts(salle).contains(debut.weekday)) return false;
  final a = debut.hour * 60 + debut.minute;
  final b = a + fin.difference(debut).inMinutes;
  return fin.year == debut.year && fin.month == debut.month && fin.day == debut.day && a >= p.debut && b <= p.fin;
}

/// Les contrôles de PROGRAMMATION (création ou modification), dans l'ordre où la personne les corrige. Retourne les refus (vide = programmable) et les SIGNALEMENTS (urgence hors créneau).
({List<RefusProgrammationBloc> refus, List<RefusProgrammationBloc> alertes}) blocControlerProgrammation(
  Map<String, Object?> v, {
  required Map<String, Object?>? salle,
  required Iterable<Map<String, Object?>> existantes,
  Set<String> personnelConnu = const {},
  String? ignorerId,
  String Function(Object? personnelId)? nomPersonne,
}) {
  final refus = <RefusProgrammationBloc>[];
  final alertes = <RefusProgrammationBloc>[];
  if (_s(v['patientCode']).trim().isEmpty && _s(v['patientId']).trim().isEmpty) {
    refus.add(const RefusProgrammationBloc(codeBlocPatientRequis, 'Une intervention se programme pour un patient.', 'Choisir le patient.'));
  }
  if (_s(v['acte']).trim().isEmpty) {
    refus.add(const RefusProgrammationBloc(codeBlocActeRequis, 'L’acte prévu n’est pas nommé.', 'Nommer l’acte (ou l’intervention) prévu.'));
  }
  if (_s(v['salleId']).trim().isEmpty) {
    refus.add(const RefusProgrammationBloc(codeBlocSalleRequise, 'Aucune salle choisie.', 'Choisir une salle d’opération.'));
  } else if (salle == null || !_actif(salle)) {
    refus.add(const RefusProgrammationBloc(codeBlocSalleInconnue, 'Cette salle n’existe pas ou est archivée.', 'Choisir une salle active, ou la désarchiver au référentiel des salles.'));
  }
  final iv = blocIntervalle(v);
  if (blocDuree(v['dureeMinutes']) == null) {
    refus.add(const RefusProgrammationBloc(codeBlocDureeInvalide, 'La durée prévue doit être un nombre de minutes supérieur à zéro.', 'Saisir la durée prévue en minutes.'));
  } else if (iv == null) {
    refus.add(const RefusProgrammationBloc(codeBlocInstantInvalide, 'La date ou l’heure de début est illisible.', 'Saisir une date (AAAA-MM-JJ) et une heure (HH:MM).'));
  }
  final equipe = blocEquipe(v);
  final vus = <String>{};
  var operateur = false;
  for (final m in equipe) {
    final p = _s(m['personnelId']);
    final poste = _s(m['poste']);
    if (!blocPostesEquipe.any((x) => x.id == poste)) {
      refus.add(RefusProgrammationBloc(codeBlocPosteInconnu, 'Le poste « $poste » n’existe pas dans une équipe d’intervention.', 'Choisir chirurgien, anesthésiste, instrumentiste ou infirmier de bloc.'));
    }
    if (poste == blocPosteOperateur) operateur = true;
    if (p.isNotEmpty && !vus.add(p)) {
      refus.add(RefusProgrammationBloc(codeBlocPersonneEnDouble, '${nomPersonne?.call(p) ?? p} figure deux fois dans l’équipe.', 'Une personne tient un seul poste dans une intervention.'));
    }
  }
  if (!operateur) {
    refus.add(const RefusProgrammationBloc(codeBlocEquipeSansOperateur, 'L’équipe n’a pas de chirurgien.', 'Ajouter le chirurgien à l’équipe.'));
  }
  if (iv != null && salle != null && refus.every((r) => r.code != codeBlocSalleInconnue)) {
    refus.addAll(blocConflits(
        salleId: _s(v['salleId']), debut: iv.debut, fin: iv.fin, equipe: equipe, existantes: existantes, ignorerId: ignorerId, nomPersonne: nomPersonne));
    if (!blocDansCreneau(salle, iv.debut, iv.fin)) {
      final r = RefusProgrammationBloc(codeBlocHorsCreneau, 'L’intervention sort du créneau d’ouverture de la salle (${_s(salle['ouvertureDebut'])}–${_s(salle['ouvertureFin'])}).',
          'Choisir un horaire dans le créneau, ou déclarer l’intervention urgente.');
      if (v['urgence'] == true) {
        alertes.add(r);
      } else {
        refus.add(r);
      }
    }
  }
  return (refus: refus, alertes: alertes);
}

/// Le refus d'une TRANSITION d'état : programmée → en cours (consentement signé, sauf urgence), programmée ou en cours → annulée (motif), en cours → terminée. Terminée et annulée sont figées.
RefusProgrammationBloc? blocRefusTransition(Map<String, Object?> intervention, String vers, {String? motif, bool consentementSigne = false}) {
  final de = _s(intervention['etat']);
  if (de == blocEtatTerminee || de == blocEtatAnnulee) {
    return RefusProgrammationBloc(codeBlocFigee, 'L’intervention est ${blocEtatLibelle(de).toLowerCase()} : elle ne se réécrit plus.', 'Programmer une nouvelle intervention si besoin.');
  }
  final permis = switch (de) {
    blocEtatProgrammee => const [blocEtatEnCours, blocEtatAnnulee],
    blocEtatEnCours => const [blocEtatTerminee, blocEtatAnnulee],
    _ => const <String>[],
  };
  if (!permis.contains(vers)) {
    return RefusProgrammationBloc(codeBlocTransitionInterdite, 'Une intervention ${blocEtatLibelle(de).toLowerCase()} ne passe pas à « ${blocEtatLibelle(vers).toLowerCase()} ».',
        de == blocEtatProgrammee ? 'Démarrer l’intervention avant de la terminer.' : 'Terminer ou annuler l’intervention en cours.');
  }
  if (vers == blocEtatAnnulee && _s(motif).trim().isEmpty) {
    return const RefusProgrammationBloc(codeBlocMotifAnnulation, 'Une annulation se motive.', 'Dire pourquoi l’intervention est annulée.');
  }
  if (vers == blocEtatEnCours && !consentementSigne && intervention['urgence'] != true) {
    return const RefusProgrammationBloc(codeBlocSansConsentement, 'Aucun consentement éclairé signé n’est rattaché à cette intervention.',
        'Faire signer le consentement au dossier opératoire, ou marquer l’intervention urgente.');
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// TAUX D'OCCUPATION
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// L'occupation d'une salle sur [du]..[au] (jours inclus, dates AAAA-MM-JJ) : minutes occupées (interventions qui occupent, ramenées à la plage d'ouverture), minutes ouvertes, taux en %.
/// `taux` est `null` quand la salle n'a pas de plage d'ouverture ou aucun jour ouvert : « non calculable », jamais zéro.
({int occupees, int ouvertes, double? taux, int interventions}) blocOccupation(
  Map<String, Object?> salle,
  Iterable<Map<String, Object?>> interventions, {
  required String du,
  required String au,
}) {
  final plage = blocPlageSalle(salle);
  final d0 = DateTime.tryParse(du);
  final d1 = DateTime.tryParse(au);
  if (plage == null || d0 == null || d1 == null || d1.isBefore(d0)) return (occupees: 0, ouvertes: 0, taux: null, interventions: 0);
  final jours = blocJoursOuverts(salle);
  var ouvertes = 0;
  for (var d = DateTime(d0.year, d0.month, d0.day); !d.isAfter(d1); d = DateTime(d.year, d.month, d.day + 1)) {
    if (jours.contains(d.weekday)) ouvertes += plage.fin - plage.debut;
  }
  var occupees = 0;
  var n = 0;
  for (final i in interventions) {
    if (!blocOccupe(i) || _s(i['salleId']) != _s(salle['id'])) continue;
    final iv = blocIntervalle(i);
    if (iv == null) continue;
    final jour = DateTime(iv.debut.year, iv.debut.month, iv.debut.day);
    if (jour.isBefore(d0) || jour.isAfter(d1) || !jours.contains(jour.weekday)) continue;
    n++;
    final a = iv.debut.hour * 60 + iv.debut.minute;
    final b = a + iv.fin.difference(iv.debut).inMinutes;
    final dedans = (b < plage.fin ? b : plage.fin) - (a > plage.debut ? a : plage.debut);
    if (dedans > 0) occupees += dedans;
  }
  return (occupees: occupees, ouvertes: ouvertes, taux: ouvertes == 0 ? null : occupees * 100 / ouvertes, interventions: n);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// CONSENTEMENT ÉLECTRONIQUE
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les qualités du signataire.
const String blocQualitePatient = 'patient';
const String blocQualiteRepresentant = 'representant';

/// Les statuts d'un texte de consentement (décision de la Direction du 23/11/2026) : il est RÉDIGÉ en brouillon, puis VALIDÉ par le médecin responsable ; seul un texte validé se signe.
const String blocTexteBrouillon = 'brouillon';
const String blocTexteValide = 'valide';

/// Le texte est-il validé ? Un texte sans statut (fiche d'avant la règle) n'est PAS validé : ce qu'on ne sait pas n'autorise rien.
bool blocTexteEstValide(Map<String, Object?> t) => _s(t['validation']) == blocTexteValide;

String blocTexteStatutLibelle(Map<String, Object?> t) => blocTexteEstValide(t) ? 'Validé' : 'Brouillon';

/// Le texte du consentement en VIGUEUR à [date] : la version la plus récente dont la date d'effet est atteinte ; un texte propre à l'acte l'emporte sur le texte général. `null` : aucun texte.
///
/// Un texte VALIDÉ l'emporte toujours sur un brouillon, même plus récent (un brouillon ne remplace pas ce que le médecin responsable a validé). [valideSeulement] : les brouillons sont ignorés
/// (la signature, elle, ne reçoit jamais un brouillon : voir [blocRefusSignature]) ; sinon, à défaut de texte validé, le brouillon en vigueur est rendu pour que l'écran DISE qu'il n'est pas validé.
Map<String, Object?>? blocTexteConsentement(Iterable<Map<String, Object?>> textes, {required String date, String acte = '', bool valideSeulement = false}) {
  final valides = _blocTexteEnVigueur(textes.where(blocTexteEstValide), date: date, acte: acte);
  if (valides != null || valideSeulement) return valides;
  return _blocTexteEnVigueur(textes, date: date, acte: acte);
}

Map<String, Object?>? _blocTexteEnVigueur(Iterable<Map<String, Object?>> textes, {required String date, String acte = ''}) {
  Map<String, Object?>? meilleur(bool Function(Map<String, Object?>) filtre) {
    Map<String, Object?>? m;
    for (final t in textes) {
      if (!_actif(t) || !filtre(t) || _s(t['texte']).trim().isEmpty) continue;
      final eff = _s(t['dateEffet']);
      if (eff.isEmpty || eff.compareTo(date) > 0) continue;
      if (m == null || eff.compareTo(_s(m['dateEffet'])) > 0 || (eff == _s(m['dateEffet']) && (num.tryParse(_s(t['version'])) ?? 0) > (num.tryParse(_s(m['version'])) ?? 0))) m = t;
    }
    return m;
  }

  final a = acte.trim().toLowerCase();
  if (a.isNotEmpty) {
    final propre = meilleur((t) => _s(t['acte']).trim().toLowerCase() == a);
    if (propre != null) return propre;
  }
  return meilleur((t) => _s(t['acte']).trim().isEmpty);
}

/// L'EMPREINTE d'un consentement : SHA-256 de (référence de l'intervention, patient, version et texte du consentement, signataire, qualité, date). Elle se recalcule : une pièce modifiée après coup ne la retrouve pas.
String blocEmpreinteConsentement({
  required String interventionRef,
  required String patientCode,
  required String texteVersion,
  required String texte,
  required String signataire,
  required String qualite,
  required String lien,
  required String signeLe,
}) =>
    docSha256(utf8.encode(jsonEncode([interventionRef, patientCode, texteVersion, texte, signataire.trim(), qualite, lien.trim(), signeLe])));

/// Le refus d'une SIGNATURE, ou `null`. [dejaSigne] : un consentement actif et non révoqué existe déjà pour cette intervention.
RefusProgrammationBloc? blocRefusSignature({
  required Map<String, Object?> intervention,
  required Map<String, Object?>? texte,
  required String signataire,
  required String qualite,
  String lien = '',
  required bool dejaSigne,
}) {
  final etat = _s(intervention['etat']);
  if (etat == blocEtatTerminee || etat == blocEtatAnnulee) {
    return RefusProgrammationBloc(codeConsentementInterventionClose, 'L’intervention est ${blocEtatLibelle(etat).toLowerCase()} : on ne signe plus de consentement.', 'Programmer une nouvelle intervention.');
  }
  if (dejaSigne) {
    return const RefusProgrammationBloc(codeConsentementDejaSigne, 'Un consentement signé est déjà rattaché à cette intervention : une pièce signée ne se réécrit pas.', 'Le révoquer en disant pourquoi, puis en faire signer un nouveau.');
  }
  if (texte == null) {
    return const RefusProgrammationBloc(codeConsentementTexteAbsent, 'Aucun texte de consentement n’est en vigueur.', 'Enregistrer et valider le texte du consentement (onglet « Textes de consentement »).');
  }
  if (!blocTexteEstValide(texte)) {
    return RefusProgrammationBloc(codeConsentementTexteNonValide, 'Le texte « ${_s(texte['code'])} » (version ${_s(texte['version'])}) est un brouillon : seul un texte validé par le médecin responsable peut être signé par un patient.',
        'Faire valider le texte par le médecin responsable (onglet « Textes de consentement »).');
  }
  if (signataire.trim().isEmpty) {
    return const RefusProgrammationBloc(codeConsentementSignataire, 'Le nom de la personne qui signe est obligatoire.', 'Saisir le nom du patient ou de son représentant.');
  }
  if (qualite != blocQualitePatient && qualite != blocQualiteRepresentant) {
    return const RefusProgrammationBloc(codeConsentementQualite, 'Le signataire est le patient ou son représentant.', 'Choisir la qualité du signataire.');
  }
  if (qualite == blocQualiteRepresentant && lien.trim().isEmpty) {
    return const RefusProgrammationBloc(codeConsentementRepresentant, 'Un représentant dit son lien avec le patient (parent, tuteur, conjoint…).', 'Saisir le lien avec le patient.');
  }
  return null;
}

/// La fiche d'un consentement signé (le texte et sa version sont COPIÉS : la pièce garde ce que la personne a lu).
Map<String, Object?> blocFicheConsentement({
  required Map<String, Object?> intervention,
  required Map<String, Object?> texte,
  required String signataire,
  required String qualite,
  String lien = '',
  required String signeLe,
  required String par,
  String reference = '',
}) {
  final ref = _s(intervention['reference']);
  final code = _s(intervention['patientCode']);
  final version = '${_s(texte['code'])}/v${_s(texte['version'])}';
  return {
    'reference': reference,
    'interventionId': intervention['id'],
    'interventionReference': ref,
    'patientId': intervention['patientId'],
    'patientCode': code,
    'patient': intervention['patient'],
    'typeDocument': blocTypeDocumentConsentement,
    'texteId': texte['id'],
    'texteVersion': version,
    'texte': texte['texte'],
    'signataire': signataire.trim(),
    'qualite': qualite,
    if (qualite == blocQualiteRepresentant) 'lien': lien.trim(),
    'signeLe': signeLe,
    'enregistrePar': par,
    'empreinte': blocEmpreinteConsentement(
        interventionRef: ref, patientCode: code, texteVersion: version, texte: _s(texte['texte']), signataire: signataire, qualite: qualite, lien: lien, signeLe: signeLe),
    'etat': 'signe',
  };
}

/// L'empreinte enregistrée est-elle celle que la pièce redonne ? (une pièce altérée ne l'est plus).
bool blocConsentementIntegre(Map<String, Object?> c) =>
    _s(c['empreinte']) ==
    blocEmpreinteConsentement(
        interventionRef: _s(c['interventionReference']),
        patientCode: _s(c['patientCode']),
        texteVersion: _s(c['texteVersion']),
        texte: _s(c['texte']),
        signataire: _s(c['signataire']),
        qualite: _s(c['qualite']),
        lien: _s(c['lien']),
        signeLe: _s(c['signeLe']));

/// Le consentement VALABLE d'une intervention : actif, signé (non révoqué) et intègre ; `null` sinon.
Map<String, Object?>? blocConsentementValable(String interventionId, Iterable<Map<String, Object?>> consentements) {
  for (final c in consentements) {
    if (_actif(c) && _s(c['interventionId']) == interventionId && _s(c['etat']) == 'signe' && blocConsentementIntegre(c)) return c;
  }
  return null;
}

/// Le refus d'une RÉVOCATION (le patient retire son consentement) : motif obligatoire, pièce signée seulement.
RefusProgrammationBloc? blocRefusRevocation(Map<String, Object?> consentement, String motif) {
  if (_s(consentement['etat']) != 'signe') {
    return const RefusProgrammationBloc(codeConsentementNonSigne, 'Ce consentement n’est pas (ou plus) signé.', 'Rien à révoquer.');
  }
  if (motif.trim().isEmpty) {
    return const RefusProgrammationBloc(codeConsentementMotifRevocation, 'Une révocation se motive.', 'Dire pourquoi le consentement est retiré.');
  }
  return null;
}

/// Le type de document « Consentement éclairé » est-il bien un type de la GED ? (garde de cohérence : la GED reste la seule source des types.)
bool blocTypeConsentementDansGed() => patTypesDocument.contains(blocTypeDocumentConsentement);

// ---------------------------------------------------------------------------------------------------------------------------------------------
// DOSSIER OPÉRATOIRE UNIFIÉ
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Une étape du dossier opératoire : la phase (`pre`, `per`, `post`), l'écran qui la porte, la fiche trouvée (ou `null`).
class EtapeDossierBloc {
  const EtapeDossierBloc({required this.id, required this.phase, required this.libelle, required this.ecran, this.fiche, this.obligatoire = true});
  final String id;
  final String phase;
  final String libelle;
  final String ecran;
  final Map<String, Object?>? fiche;
  final bool obligatoire;
  bool get faite => fiche != null;
}

/// Le dossier d'une intervention, réunissant ce qui EXISTE déjà (aucune donnée dupliquée) : le consentement, la CPA, les deux check-listes, le compte rendu d'anesthésie et le compte rendu opératoire.
/// Une fiche se rattache d'abord par `interventionId`, à défaut par le patient : CPA = la plus récente à la date de l'intervention ou avant ; check-listes, CRA et CRO = même patient, même jour.
/// Retourne les étapes dans l'ordre pré, per, post ; une étape manquante est SIGNALÉE (jamais bloquante : l'urgence n'attend pas).
List<EtapeDossierBloc> blocDossierOperatoire(
  Map<String, Object?> intervention, {
  Iterable<Map<String, Object?>> consentements = const [],
  Iterable<Map<String, Object?>> cpa = const [],
  Iterable<Map<String, Object?>> checklists = const [],
  Iterable<Map<String, Object?>> cra = const [],
  Iterable<Map<String, Object?>> cro = const [],
}) {
  final id = _s(intervention['id']);
  final pid = _s(intervention['patientId']);
  final jour = _s(intervention['date']);
  String jourDe(Object? v) {
    final t = _s(v);
    return t.length >= 10 ? t.substring(0, 10) : t;
  }

  Map<String, Object?>? lien(Iterable<Map<String, Object?>> l, bool Function(Map<String, Object?>) parPatient, {String champDate = 'date', bool derniere = false}) {
    final actives = [for (final f in l) if (_actif(f)) f];
    for (final f in actives) {
      if (_s(f['interventionId']) == id && id.isNotEmpty) return f;
    }
    final cand = [for (final f in actives) if (_s(f['interventionId']).isEmpty && pid.isNotEmpty && _s(f['patientId']) == pid && parPatient(f)) f];
    if (cand.isEmpty) return null;
    cand.sort((a, b) => _s(a[champDate]).compareTo(_s(b[champDate])));
    return derniere ? cand.last : cand.first;
  }

  final cpaF = lien(cpa, (f) => jourDe(f['date']).compareTo(jour) <= 0, derniere: true);
  final entree = lien([for (final c in checklists) if (_s(c['moment']) == 'entree') c], (f) => jourDe(f['dateHeure']) == jour, champDate: 'dateHeure');
  final sortie = lien([for (final c in checklists) if (_s(c['moment']) == 'sortie') c], (f) => jourDe(f['dateHeure']) == jour, champDate: 'dateHeure');
  return [
    EtapeDossierBloc(id: 'consentement', phase: 'pre', libelle: 'Consentement éclairé signé', ecran: 'm3-bloc-dossier', fiche: blocConsentementValable(id, consentements)),
    EtapeDossierBloc(id: 'cpa', phase: 'pre', libelle: 'Consultation pré-anesthésique', ecran: 'm3-cpa', fiche: cpaF),
    EtapeDossierBloc(id: 'checklist_entree', phase: 'per', libelle: 'Check-liste d’entrée', ecran: 'm3-bloc-checklist', fiche: entree),
    EtapeDossierBloc(id: 'cra', phase: 'per', libelle: 'Compte rendu d’anesthésie', ecran: 'm3-cr-anesthesie', fiche: lien(cra, (f) => jourDe(f['dateOperation']) == jour, champDate: 'dateOperation')),
    EtapeDossierBloc(id: 'checklist_sortie', phase: 'per', libelle: 'Check-liste de sortie de salle', ecran: 'm3-bloc-checklist', fiche: sortie),
    EtapeDossierBloc(id: 'cro', phase: 'post', libelle: 'Compte rendu opératoire', ecran: 'm3-bloc-cro', fiche: lien(cro, (f) => jourDe(f['dateOperation']) == jour, champDate: 'dateOperation')),
  ];
}

/// Les étapes OBLIGATOIRES encore manquantes d'un dossier (pour le signaler).
List<EtapeDossierBloc> blocEtapesManquantes(List<EtapeDossierBloc> etapes) => [for (final e in etapes) if (e.obligatoire && !e.faite) e];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// GARDES D'ÉCRITURE (refaites à chaque écriture, d'où qu'elle vienne : écran, import, synchronisation)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les champs d'une intervention qui ne se réécrivent plus une fois terminée ou annulée.
const List<String> blocChampsInterventionFigee = ['patientId', 'patientCode', 'acte', 'salleId', 'date', 'heure', 'dureeMinutes', 'equipe', 'etat', 'urgence'];

/// Garde de la collection des interventions : une intervention terminée ou annulée ne change plus (`INTERVENTION_FIGEE`). `null` : l'écriture passe.
String? blocGardeIntervention(String operation, Map<String, Object?> apres, Map<String, Object?>? avant) {
  if (operation != 'modifier' || avant == null) return null;
  final e = _s(avant['etat']);
  if (e != blocEtatTerminee && e != blocEtatAnnulee) return null;
  for (final k in blocChampsInterventionFigee) {
    if (jsonEncode(avant[k]) != jsonEncode(apres[k])) {
      return '$codeBlocFigee : le champ « $k » d’une intervention ${blocEtatLibelle(e).toLowerCase()} ne se réécrit pas. Geste : programmer une nouvelle intervention.';
    }
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// VALIDATION DES TEXTES DE CONSENTEMENT (Direction, 23/11/2026) : rédigés et validés par le médecin responsable, versionnés par date
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le refus de VALIDER un texte, ou `null`. Le geste réservé est contrôlé par l'appelant (refait à chaque appel) ; ici, l'état du texte.
RefusProgrammationBloc? blocRefusValidationTexte(Map<String, Object?> texte) {
  if (blocTexteEstValide(texte)) {
    return const RefusProgrammationBloc(codeTexteDejaValide, 'Ce texte est déjà validé : une version validée ne se revalide pas.', 'Rien à faire, ou ajouter une nouvelle version pour modifier le texte.');
  }
  if (_s(texte['texte']).trim().isEmpty) {
    return const RefusProgrammationBloc(codeTexteVide, 'Un texte vide ne se valide pas.', 'Rédiger le texte du consentement avant de le faire valider.');
  }
  return null;
}

/// Les champs posés par la validation d'un texte : le statut, qui, quand, et l'empreinte SHA-256 du texte validé (ce que le médecin responsable a lu).
Map<String, Object?> blocFicheValidationTexte(Map<String, Object?> texte, {required String par, required String le}) => {
      'validation': blocTexteValide,
      'validePar': par,
      'valideLe': le,
      'valideEmpreinte': docSha256(utf8.encode(jsonEncode([_s(texte['code']), _s(texte['version']), _s(texte['acte']), _s(texte['dateEffet']), _s(texte['texte']), par, le]))),
    };

/// Les champs d'un texte VALIDÉ qui ne se réécrivent plus : une nouvelle version porte la modification.
const List<String> blocChampsTexteFiges = ['code', 'version', 'acte', 'dateEffet', 'texte', 'validePar', 'valideLe', 'valideEmpreinte'];

/// Garde de la collection des textes : un texte validé ne se réécrit pas et ne redevient pas brouillon (RG-14 : on ajoute une version, on n'efface rien).
String? blocGardeTexteConsentement(String operation, Map<String, Object?> apres, Map<String, Object?>? avant) {
  if (operation != 'modifier' || avant == null || !blocTexteEstValide(avant)) return null;
  for (final k in blocChampsTexteFiges) {
    if (jsonEncode(avant[k]) != jsonEncode(apres[k])) {
      return '$codeTexteValideFige : le champ « $k » d’un texte validé ne se réécrit pas. Geste : ajouter une nouvelle version, avec sa date d’effet.';
    }
  }
  if (!blocTexteEstValide(apres)) {
    return '$codeTexteValideFige : un texte validé ne redevient pas brouillon. Geste : ajouter une nouvelle version.';
  }
  return null;
}

/// Les champs d'un consentement signé qui ne se réécrivent jamais.
const List<String> blocChampsConsentementFiges = ['interventionId', 'interventionReference', 'patientCode', 'texteVersion', 'texte', 'signataire', 'qualite', 'lien', 'signeLe', 'empreinte', 'enregistrePar'];

/// Garde de la collection des consentements : le texte lu, le signataire, la date et l'empreinte ne se réécrivent pas ; seule la RÉVOCATION (état, motif, date) se pose, avec son motif.
String? blocGardeConsentement(String operation, Map<String, Object?> apres, Map<String, Object?>? avant) {
  if (operation != 'modifier' || avant == null) return null;
  for (final k in blocChampsConsentementFiges) {
    if (jsonEncode(avant[k]) != jsonEncode(apres[k])) {
      return 'CONSENTEMENT_FIGE : le champ « $k » d’un consentement signé ne se réécrit pas. Geste : le révoquer en disant pourquoi, puis en faire signer un nouveau.';
    }
  }
  if (_s(avant['etat']) == 'revoque' && _s(apres['etat']) != 'revoque') {
    return 'CONSENTEMENT_FIGE : un consentement révoqué ne redevient pas signé. Geste : en faire signer un nouveau.';
  }
  if (_s(avant['etat']) == 'signe' && _s(apres['etat']) == 'revoque' && _s(apres['motifRevocation']).trim().isEmpty) {
    return '$codeConsentementMotifRevocation : une révocation se motive. Geste : dire pourquoi le consentement est retiré.';
  }
  return null;
}

/// Après SYNCHRONISATION : deux postes hors ligne ont pu programmer la même salle ou la même personne au même moment (aucun poste ne voit l'autre). Cette lecture rend les paires d'interventions
/// qui se chevauchent encore, pour que l'écran les SIGNALE (la plus ancienne garde sa place ; rien n'est modifié en silence).
List<({Map<String, Object?> premiere, Map<String, Object?> seconde, String cause})> blocConflitsExistants(Iterable<Map<String, Object?>> interventions) {
  final l = [for (final i in interventions) if (blocOccupe(i) && blocIntervalle(i) != null) i];
  l.sort((a, b) => _s(a['creeLe'] ?? a['id']).compareTo(_s(b['creeLe'] ?? b['id'])));
  final out = <({Map<String, Object?> premiere, Map<String, Object?> seconde, String cause})>[];
  for (var x = 0; x < l.length; x++) {
    for (var y = x + 1; y < l.length; y++) {
      final a = blocIntervalle(l[x])!, b = blocIntervalle(l[y])!;
      if (!blocChevauche(a.debut, a.fin, b.debut, b.fin)) continue;
      if (_s(l[x]['salleId']).isNotEmpty && _s(l[x]['salleId']) == _s(l[y]['salleId'])) {
        out.add((premiere: l[x], seconde: l[y], cause: codeBlocSalleOccupee));
      }
      final pa = {for (final m in blocEquipe(l[x])) _s(m['personnelId'])};
      if (blocEquipe(l[y]).any((m) => pa.contains(_s(m['personnelId'])) && _s(m['personnelId']).isNotEmpty)) {
        out.add((premiere: l[x], seconde: l[y], cause: codeBlocPersonneOccupee));
      }
    }
  }
  return out;
}

/// Les collections de la programmation dont l'identifiant est PRÉFIXÉ de l'étiquette du poste dès la création (`F1-SAL00001`) : une intervention désigne sa salle, son consentement et son texte par
/// identifiant, et deux postes hors ligne ne forment jamais deux fiches du même identifiant (même mécanisme que le planning et les tiers payeurs).
const List<String> blocCollectionsAPrefixe = [colSallesBloc, colInterventionsBloc, colConsentementsBloc, colTextesConsentementBloc];
