import '../format/recherche.dart' show exporterCsv, normaliser;
import '../qualite/qual_enquetes.dart' show qualNormaliserReponses;
import 'adm_regles.dart' show AdmFiche;
import 'adm_v2.dart' show AdmRefus, admNoteReponse;

/// LOT ADMINISTRATION, GED ET RAPPORTS — VAGUE 3 (Direction, 06/12/2026, suite de la source S19) : ce qui RESTAIT de la vague 2.
///
///  * 10 Enquêtes : campagne par service (brouillon → active → clôturée), réponses papier transcrites (feuillet numéroté), export CSV dédié, score moyen ;
///  * 12 Bibliothèque documentaire : versions (la précédente conservée), statut en vigueur / en révision / obsolète, service, droits de lecture par rôle ;
///  * 13 Workflow : rédaction → visa du chef de service DÉSIGNÉ → approbation de la Direction → publication ; renvoi pour correction avec commentaire ; visas horodatés ;
///  * 15 Bibliothèque des états : favoris par utilisateur, périodicité et format réglés (aucune périodicité inventée : « à régler » tant que rien n'est réglé) ;
///  * 17 Générateur de requêtes : source, colonnes, filtres multicritères, regroupement, calculs (somme, moyenne, comptage), modèle sauvegardé.
///
/// Un refus se NOMME ([AdmRefus]) ; rien ne se supprime (RG-14) ; aucune valeur n'est inventée. Symboles préfixés `adm` / `ged` / `rap`.

String _t(Object? v) => '${v ?? ''}'.trim();

List<Map<String, Object?>> _liste(Object? v) => [
      if (v is List)
        for (final x in v)
          if (x is Map) x.cast<String, Object?>()
    ];

num? _nb(Object? v) => v is num ? v : num.tryParse(_t(v).replaceAll(' ', '').replaceAll(' ', '').replaceAll(',', '.'));

String _iso(DateTime d) => d.toIso8601String();

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 10. Enquêtes : campagne par service, réponses papier, export CSV, score moyen
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les trois états d'une campagne d'enquête : (libellé, ton).
const Map<String, (String, String)> admStatutsCampagne = {
  'brouillon': ('Brouillon', 'neutral'),
  'active': ('Active', 'success'),
  'cloturee': ('Clôturée', 'navy'),
};

/// L'état d'une campagne : le champ `statutCampagne` s'il est connu, sinon « active » (une enquête d'avant la vague 3 continue de recueillir, rien n'est réécrit).
String admStatutCampagneCode(AdmFiche e) => admStatutsCampagne.containsKey(_t(e['statutCampagne'])) ? _t(e['statutCampagne']) : 'active';

/// Le canal des réponses TRANSCRITES d'un questionnaire papier : posé par la saisie papier, jamais sélectionnable à la main (comme le lien public).
const String admCanalPapier = 'Questionnaire papier';

/// Activer : brouillon ou (re)prise d'une enquête sans question refusée ; clôturer : seulement une campagne active. Une campagne clôturée ne se rouvre pas :
/// une nouvelle campagne naît d'un nouveau modèle (les réponses d'une campagne restent celles de SA période).
AdmRefus? admRefusCampagne(AdmFiche e, String vers) {
  final de = admStatutCampagneCode(e);
  if (de == 'cloturee') {
    return const AdmRefus('ENQUETE_CLOTUREE', 'Cette enquête est clôturée : ses réponses appartiennent à sa période.', 'Créer un nouveau modèle pour une nouvelle campagne.');
  }
  if (vers == 'active') {
    if (de == 'active') return const AdmRefus('ENQUETE_DEJA_ACTIVE', 'L’enquête est déjà active.', 'Recueillir les réponses.');
    if (_liste(e['questions']).isEmpty) return const AdmRefus('ENQUETE_SANS_QUESTION', 'Un questionnaire sans question ne recueille rien.', 'Ajouter au moins une question au modèle.');
    return null;
  }
  if (vers == 'cloturee') {
    if (de != 'active') return const AdmRefus('ENQUETE_NON_ACTIVE', 'Seule une enquête active se clôture.', 'Activer l’enquête d’abord.');
    return null;
  }
  return AdmRefus('ENQUETE_TRANSITION_INTERDITE', 'Passage vers « $vers » non prévu.', 'Activer ou clôturer l’enquête.');
}

/// Le correctif d'un changement d'état de campagne, avec sa ligne d'historique horodatée.
Map<String, Object?> admChangerCampagne(AdmFiche e, String vers, {required String par, required DateTime le}) => {
      'statutCampagne': vers,
      if (vers == 'active') 'activeeLe': _iso(le),
      if (vers == 'cloturee') 'clotureeLe': _iso(le),
      'historiqueCampagne': [
        ..._liste(e['historiqueCampagne']),
        {'de': admStatutCampagneCode(e), 'vers': vers, 'par': par, 'le': _iso(le)}
      ],
    };

/// Recueillir une réponse n'est permis que sur une campagne ACTIVE.
AdmRefus? admRefusRecueil(AdmFiche e) => switch (admStatutCampagneCode(e)) {
      'brouillon' => const AdmRefus('ENQUETE_NON_ACTIVE', 'L’enquête n’est pas encore active : elle ne recueille aucune réponse.', 'Activer l’enquête.'),
      'cloturee' => const AdmRefus('ENQUETE_CLOTUREE', 'L’enquête est clôturée : elle ne recueille plus de réponse.', 'Créer un nouveau modèle pour une nouvelle campagne.'),
      _ => null,
    };

/// Une réponse PAPIER : le feuillet (numéro porté sur le papier) est obligatoire et unique dans l'enquête ; la date du questionnaire ne dépasse pas le jour.
AdmRefus? admRefusReponsePapier(AdmFiche e, Iterable<AdmFiche> reponses, {required Object? feuillet, required Object? datePapier, required DateTime aujourdhui}) {
  final r = admRefusRecueil(e);
  if (r != null) return r;
  final f = _t(feuillet);
  if (f.isEmpty) return const AdmRefus('FEUILLET_REQUIS', 'Le numéro du feuillet papier est obligatoire : il relie la saisie au questionnaire rempli.', 'Reporter le numéro écrit sur le feuillet.');
  final d = DateTime.tryParse(_t(datePapier));
  if (d == null) return const AdmRefus('DATE_PAPIER_REQUISE', 'La date du questionnaire papier est obligatoire.', 'Reporter la date écrite sur le feuillet.');
  final jour = DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day);
  if (DateTime(d.year, d.month, d.day).isAfter(jour)) {
    return const AdmRefus('DATE_PAPIER_FUTURE', 'La date du questionnaire est postérieure à aujourd’hui.', 'Corriger la date reportée.');
  }
  final deja = reponses.any((x) => x['enqueteId'] == e['id'] && normaliser(_t(x['feuillet'])) == normaliser(f));
  if (deja) return AdmRefus('FEUILLET_DEJA_SAISI', 'Le feuillet « $f » est déjà saisi pour cette enquête.', 'Vérifier le numéro, ou ne pas saisir deux fois le même questionnaire.');
  return null;
}

/// La réponse d'une enquête, enrichie de son SERVICE (celui de l'enquête) : c'est ce qui la fait compter dans les avis par service de la satisfaction.
Map<String, Object?> admReponseEnquete(AdmFiche e, Map<String, Object?> valeurs,
        {required DateTime aujourdhui, required String canal, required String saisiPar, Object? feuillet, Object? datePapier}) =>
    {
      'enqueteId': e['id'],
      'date': _t(datePapier).isNotEmpty ? _t(datePapier).substring(0, _t(datePapier).length >= 10 ? 10 : _t(datePapier).length) : _iso(aujourdhui).substring(0, 10),
      'canal': canal,
      'reponses': qualNormaliserReponses(e['questions'], valeurs),
      'saisiPar': saisiPar,
      if (_t(e['service']).isNotEmpty) 'service': _t(e['service']),
      if (_t(feuillet).isNotEmpty) 'feuillet': _t(feuillet),
      if (_t(datePapier).isNotEmpty) 'saisieLe': _iso(aujourdhui),
    };

/// Le SCORE MOYEN d'une enquête : moyenne des notes (1 à 5) de ses réponses, arrondie au dixième ; null sans aucune note (jamais zéro).
double? admScoreMoyenEnquete(AdmFiche e, Iterable<AdmFiche> reponses) {
  final notes = [
    for (final r in reponses)
      if (r['enqueteId'] == e['id'])
        if (admNoteReponse(r) case final n?) n
  ];
  if (notes.isEmpty) return null;
  return (notes.reduce((a, b) => a + b) / notes.length * 10).round() / 10;
}

/// L'EXPORT CSV DÉDIÉ d'une enquête : une ligne par réponse, une colonne par question (dans l'ordre du modèle), le canal, le service, le feuillet et la note
/// moyenne de la réponse. Les réponses d'une autre enquête n'y entrent pas.
String admCsvEnquete(AdmFiche e, Iterable<AdmFiche> reponses) {
  final questions = _liste(e['questions']);
  final entetes = ['Date', 'Canal', 'Service', 'Feuillet', for (final q in questions) _t(q['libelle']), 'Note moyenne de la réponse'];
  String note(AdmFiche r) {
    final n = admNoteReponse(r);
    return n == null ? '' : ((n * 10).round() / 10).toString().replaceAll('.', ',');
  }

  final lignes = [
    for (final r in reponses)
      if (r['enqueteId'] == e['id'])
        [
          _t(r['date']),
          _t(r['canal']),
          _t(r['service']),
          _t(r['feuillet']),
          for (final q in questions) _t((r['reponses'] as Map?)?[q['code']]),
          note(r),
        ]
  ];
  return exporterCsv(entetes, lignes);
}

/// Les scores moyens par SERVICE (enquêtes rattachées à un service) : (service, réponses notées, score moyen). La satisfaction les affiche.
List<({String service, int reponses, double? score})> admScoresParService(Iterable<AdmFiche> enquetes, Iterable<AdmFiche> reponses) {
  final parEnquete = {for (final e in enquetes) e['id']: _t(e['service'])};
  final somme = <String, double>{}, nb = <String, int>{};
  for (final r in reponses) {
    final s = _t(r['service']).isNotEmpty ? _t(r['service']) : (parEnquete[r['enqueteId']] ?? '');
    if (s.isEmpty) continue;
    final n = admNoteReponse(r);
    if (n == null) continue;
    somme[s] = (somme[s] ?? 0) + n;
    nb[s] = (nb[s] ?? 0) + 1;
  }
  final services = nb.keys.toList()..sort();
  return [for (final s in services) (service: s, reponses: nb[s]!, score: ((somme[s]! / nb[s]!) * 10).round() / 10)];
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 12. Bibliothèque documentaire : statut, versions, droits de lecture par rôle
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les trois statuts d'un document de la bibliothèque : (libellé, ton).
const Map<String, (String, String)> gedStatutsDocument = {
  'en_vigueur': ('En vigueur', 'success'),
  'en_revision': ('En révision', 'warning'),
  'obsolete': ('Obsolète', 'neutral'),
};

/// Le statut d'un document : le champ `statutDocument` s'il est connu, sinon DÉRIVÉ de la validation (un document validé est en vigueur, les autres en révision).
String gedStatutDocumentCode(AdmFiche d) {
  final s = _t(d['statutDocument']);
  if (gedStatutsDocument.containsKey(s)) return s;
  return _t(d['etatValidation']) == 'valide' ? 'en_vigueur' : 'en_revision';
}

/// Le numéro de version courant (1 par défaut).
int gedVersionCourante(AdmFiche d) => (_nb(d['version']) ?? 1).toInt();

/// Les versions ANTÉRIEURES conservées : `{version, statut, date, par, scan, motif}`, de la plus ancienne à la plus récente.
List<Map<String, Object?>> gedVersionsAnterieures(AdmFiche d) => _liste(d['versionsAnterieures']);

/// Ouvrir une NOUVELLE VERSION : refusée sur un document versé aux archives, obsolète, ou déjà en révision (la révision en cours se termine d'abord).
AdmRefus? gedRefusNouvelleVersion(AdmFiche d, {required String motif}) {
  if (d['verseAuxArchives'] == true) {
    return const AdmRefus('DOCUMENT_VERSE', 'Ce document est versé aux archives : il est verrouillé en lecture seule.', 'Rédiger un nouveau document.');
  }
  final s = gedStatutDocumentCode(d);
  if (s == 'obsolete') return const AdmRefus('DOCUMENT_OBSOLETE', 'Ce document est obsolète : il ne se révise plus.', 'Rédiger un nouveau document.');
  if (s == 'en_revision') return const AdmRefus('REVISION_EN_COURS', 'Une révision est déjà en cours sur ce document.', 'Terminer la révision en cours (visa, approbation) avant d’en ouvrir une autre.');
  if (motif.trim().isEmpty) return const AdmRefus('MOTIF_REQUIS', 'Le motif de la révision est obligatoire.', 'Renseigner le motif.');
  return null;
}

/// Le correctif d'une nouvelle version : la version EN VIGUEUR passe aux versions antérieures (rien n'est écrasé, son scan reste lisible), le numéro
/// augmente, le document repart en rédaction (statut « en révision »), le circuit des visas recommence.
Map<String, Object?> gedNouvelleVersion(AdmFiche d, {required String motif, required String par, required DateTime le}) => {
      'versionsAnterieures': [
        ...gedVersionsAnterieures(d),
        {
          'version': gedVersionCourante(d),
          'statut': gedStatutDocumentCode(d),
          'date': _t(d['publieLe']).isNotEmpty ? _t(d['publieLe']) : _t(d['date']),
          'par': _t(d['publiePar']).isNotEmpty ? _t(d['publiePar']) : _t(d['deposePar']),
          if (d['scan'] is Map) 'scan': d['scan'],
          'remplaceeLe': _iso(le),
          'motif': motif.trim(),
        }
      ],
      'version': gedVersionCourante(d) + 1,
      'statutDocument': 'en_revision',
      'circuit': 'redaction',
      'etatValidation': 'en_attente',
      'signe': false,
      'visas': [
        ..._liste(d['visas']),
        {'etape': 'revision', 'decision': 'Nouvelle version ouverte', 'par': par, 'le': _iso(le), 'commentaire': motif.trim(), 'version': gedVersionCourante(d) + 1}
      ],
    };

/// Rendre un document OBSOLÈTE : motif obligatoire ; un document versé aux archives est verrouillé ; obsolète est terminal.
AdmRefus? gedRefusObsolete(AdmFiche d, {required String motif}) {
  if (d['verseAuxArchives'] == true) {
    return const AdmRefus('DOCUMENT_VERSE', 'Ce document est versé aux archives : il est verrouillé en lecture seule.', 'Aucun geste n’est possible sur une pièce versée.');
  }
  if (gedStatutDocumentCode(d) == 'obsolete') return const AdmRefus('DEJA_OBSOLETE', 'Ce document est déjà obsolète.', 'Aucun geste n’est nécessaire.');
  if (motif.trim().isEmpty) return const AdmRefus('MOTIF_REQUIS', 'Le motif est obligatoire pour rendre un document obsolète.', 'Renseigner le motif.');
  return null;
}

Map<String, Object?> gedRendreObsolete(AdmFiche d, {required String motif, required String par, required DateTime le}) => {
      'statutDocument': 'obsolete',
      'obsoleteLe': _iso(le),
      'obsoletePar': par,
      'motifObsolete': motif.trim(),
      'visas': [
        ..._liste(d['visas']),
        {'etape': 'obsolete', 'decision': 'Rendu obsolète', 'par': par, 'le': _iso(le), 'commentaire': motif.trim(), 'version': gedVersionCourante(d)}
      ],
    };

/// Les rôles admis à LIRE le document (identifiants de la matrice des droits) ; vide : tout profil qui ouvre la bibliothèque.
List<String> gedRolesLecture(AdmFiche d) => [for (final r in (d['rolesLecture'] as List? ?? const [])) if (_t(r).isNotEmpty) _t(r)];

/// Le profil [role] lit-il le document ? Le gestionnaire de la bibliothèque (droit d'écrire sur l'écran) lit tout pour l'administrer ; sinon la liste des rôles,
/// vide = ouverte. Un document qu'on ne peut pas lire est ABSENT de la liste (une commande interdite est absente).
bool gedPeutLire(AdmFiche d, String role, {bool gestionnaire = false}) {
  if (gestionnaire) return true;
  final roles = gedRolesLecture(d);
  return roles.isEmpty || roles.contains(role);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 13. Workflow documentaire : rédaction → visa du chef de service → approbation de la Direction → publication
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les étapes du circuit de rédaction : (libellé, ton).
const Map<String, (String, String)> gedEtapesCircuit = {
  'redaction': ('En rédaction', 'neutral'),
  'visa_service': ('Au visa du chef de service', 'info'),
  'approbation_direction': ('À l’approbation de la Direction', 'warning'),
  'publie': ('Publié', 'success'),
  'renvoye': ('Renvoyé pour correction', 'danger'),
};

/// L'étape d'un document dans le circuit ; un document sans circuit (déposé avant la vague 3) n'y est pas (null).
String? gedEtapeCircuit(AdmFiche d) => gedEtapesCircuit.containsKey(_t(d['circuit'])) ? _t(d['circuit']) : null;

/// Les visas horodatés : `{etape, decision, par, role, le, commentaire, version}`.
List<Map<String, Object?>> gedVisas(AdmFiche d) => _liste(d['visas']);

/// Un nouveau document en rédaction : titre, catégorie, service et chef de service désigné obligatoires.
AdmRefus? gedRefusRedaction(Map<String, Object?> v) {
  if (_t(v['libelle']).isEmpty) return const AdmRefus('TITRE_REQUIS', 'Le titre du document est obligatoire.', 'Saisir le titre.');
  if (_t(v['categorie']).isEmpty) return const AdmRefus('CATEGORIE_REQUISE', 'La catégorie est obligatoire.', 'Choisir la catégorie.');
  if (_t(v['service']).isEmpty) return const AdmRefus('SERVICE_REQUIS', 'Le service propriétaire du document est obligatoire.', 'Choisir le service.');
  if (_t(v['chefService']).isEmpty) return const AdmRefus('CHEF_SERVICE_REQUIS', 'Le chef de service qui visera le document doit être désigné.', 'Choisir le chef de service dans le personnel.');
  return null;
}

/// La fiche d'un document en rédaction (v1, en révision, circuit « redaction »).
Map<String, Object?> gedNouveauDocument(Map<String, Object?> v, {required String reference, required String par, required DateTime le}) => {
      'reference': reference,
      'libelle': _t(v['libelle']),
      'categorie': _t(v['categorie']),
      'service': _t(v['service']),
      'chefService': _t(v['chefService']),
      'rattachement': 'Administration',
      'rattacheA': _t(v['service']),
      'codeRattachement': _t(v['service']),
      'date': _iso(le).substring(0, 10),
      'format': '',
      'taille': 0,
      'version': 1,
      'etatValidation': 'en_attente',
      'statutDocument': 'en_revision',
      'circuit': 'redaction',
      'signe': false,
      'archive': false,
      'deposePar': par,
      'redacteur': par,
      'consultations': 0,
      'rolesLecture': [for (final r in (v['rolesLecture'] as List? ?? const [])) _t(r)],
      'visas': [
        {'etape': 'redaction', 'decision': 'Rédaction ouverte', 'par': par, 'le': _iso(le), 'commentaire': '', 'version': 1}
      ],
    };

/// Les gestes du circuit : `soumettre` (rédacteur), `viser` (chef de service désigné), `approuver` (Direction), `renvoyer` (à l'étape du visa ou de
/// l'approbation, par qui la tient ; commentaire obligatoire).
///
/// [acteur] : le nom de l'agent qui agit ; [direction] : il détient le geste réservé de la Direction (`valider_ref_direction`).
AdmRefus? gedRefusGeste(AdmFiche d, String geste, {required String acteur, required bool direction, String? commentaire}) {
  if (d['verseAuxArchives'] == true) {
    return const AdmRefus('DOCUMENT_VERSE', 'Ce document est versé aux archives : il est verrouillé.', 'Aucun geste n’est possible sur une pièce versée.');
  }
  final etape = gedEtapeCircuit(d);
  if (etape == null || etape == 'publie') {
    return const AdmRefus('HORS_CIRCUIT', 'Ce document n’est pas en cours de rédaction.', 'Ouvrir une nouvelle version pour le réviser.');
  }
  final chef = _t(d['chefService']);
  bool estChef() => chef.isNotEmpty && normaliser(chef) == normaliser(acteur);
  switch (geste) {
    case 'soumettre':
      if (etape != 'redaction' && etape != 'renvoye') {
        return const AdmRefus('DEJA_SOUMIS', 'Le document est déjà soumis.', 'Attendre le visa ou l’approbation.');
      }
      if (chef.isEmpty) return const AdmRefus('CHEF_SERVICE_REQUIS', 'Aucun chef de service n’est désigné pour viser ce document.', 'Désigner le chef de service.');
      return null;
    case 'viser':
      if (etape != 'visa_service') return const AdmRefus('ETAPE_INCORRECTE', 'Le document n’attend pas le visa du chef de service.', 'Soumettre le document d’abord.');
      if (!estChef()) {
        return AdmRefus('VISA_RESERVE_AU_CHEF', 'Le visa est réservé au chef de service désigné ($chef).', 'Demander à $chef de viser, ou désigner un autre chef de service.');
      }
      return null;
    case 'approuver':
      if (etape != 'approbation_direction') {
        return const AdmRefus('VISA_MANQUANT', 'Le document n’a pas reçu le visa du chef de service : la Direction n’approuve qu’après lui.', 'Obtenir le visa du chef de service.');
      }
      if (!direction) return const AdmRefus('APPROBATION_RESERVEE_DIRECTION', 'L’approbation est réservée à la Direction.', 'Transmettre à la Direction.');
      return null;
    case 'renvoyer':
      if (etape == 'visa_service' && !estChef()) {
        return AdmRefus('RENVOI_RESERVE', 'À cette étape, seul le chef de service désigné ($chef) renvoie le document.', 'Demander à $chef.');
      }
      if (etape == 'approbation_direction' && !direction) {
        return const AdmRefus('RENVOI_RESERVE', 'À cette étape, seule la Direction renvoie le document.', 'Transmettre à la Direction.');
      }
      if (etape != 'visa_service' && etape != 'approbation_direction') {
        return const AdmRefus('ETAPE_INCORRECTE', 'Le document n’est pas soumis : rien à renvoyer.', 'Soumettre le document d’abord.');
      }
      if ((commentaire ?? '').trim().isEmpty) {
        return const AdmRefus('COMMENTAIRE_REQUIS', 'Le renvoi pour correction exige un commentaire.', 'Dire ce qui est à corriger.');
      }
      return null;
  }
  return AdmRefus('GESTE_INCONNU', 'Geste « $geste » inconnu du circuit.', 'Soumettre, viser, approuver ou renvoyer.');
}

/// Le correctif d'un geste du circuit, avec son VISA horodaté. L'approbation PUBLIE : le document passe en vigueur, validé et signé par la Direction.
Map<String, Object?> gedGeste(AdmFiche d, String geste, {required String par, String? role, required DateTime le, String? commentaire}) {
  final vers = switch (geste) { 'soumettre' => 'visa_service', 'viser' => 'approbation_direction', 'approuver' => 'publie', _ => 'renvoye' };
  final decision = switch (geste) {
    'soumettre' => 'Soumis au visa du chef de service',
    'viser' => 'Visé par le chef de service',
    'approuver' => 'Approuvé par la Direction et publié',
    _ => 'Renvoyé pour correction',
  };
  return {
    'circuit': vers,
    'visas': [
      ...gedVisas(d),
      {'etape': gedEtapeCircuit(d), 'decision': decision, 'par': par, if (role != null) 'role': role, 'le': _iso(le), 'commentaire': (commentaire ?? '').trim(), 'version': gedVersionCourante(d)}
    ],
    if (geste == 'viser') ...{'viseLe': _iso(le), 'visePar': par},
    if (geste == 'approuver') ...{
      'statutDocument': 'en_vigueur',
      'etatValidation': 'valide',
      'signe': true,
      'publieLe': _iso(le),
      'publiePar': par,
      'validePar': par,
      'valideLe': _iso(le),
    },
    if (geste == 'renvoyer') ...{'etatValidation': 'rejete', 'motifRejet': (commentaire ?? '').trim()},
  };
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 15. Bibliothèque des états : favoris, périodicité et format réglés
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les favoris de l'utilisateur [utilisateur] : les intitulés d'état qu'il a marqués (collection `favorisEtats`, une fiche par couple).
Set<String> rapFavorisDe(Iterable<AdmFiche> favoris, String utilisateur) => {
      for (final f in favoris)
        if (_t(f['utilisateur']) == utilisateur.trim()) _t(f['etat'])
    };

/// La fiche favorite d'un couple (utilisateur, état), ou null.
AdmFiche? rapFicheFavori(Iterable<AdmFiche> favoris, String utilisateur, String etat) {
  for (final f in favoris) {
    if (_t(f['utilisateur']) == utilisateur.trim() && _t(f['etat']) == etat) return f;
  }
  return null;
}

/// Le réglage d'un état (collection `reglagesEtats` : `{etat, periodicite, format}`) ; « à régler » tant que la Direction ne l'a pas fixé : aucune
/// périodicité n'est inventée.
({String periodicite, String format, bool regle}) rapReglageEtat(Iterable<AdmFiche> reglages, String etat) {
  for (final r in reglages) {
    if (_t(r['etat']) == etat) {
      return (periodicite: _t(r['periodicite']).isEmpty ? 'À régler' : _t(r['periodicite']), format: _t(r['format']).isEmpty ? 'PDF' : _t(r['format']), regle: _t(r['periodicite']).isNotEmpty);
    }
  }
  return (periodicite: 'À régler', format: 'PDF', regle: false);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 17. Générateur de requêtes
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Une colonne d'une source : sa clé, son libellé, son type (`texte`, `nombre`, `date`).
typedef RapColonne = ({String cle, String libelle, String type});

/// Une SOURCE du générateur : identifiant, libellé, l'ÉCRAN dont elle dépend (une source dont l'écran est fermé au profil est ABSENTE), ses colonnes.
/// Les lignes sont fournies par le poste (collections du magasin) : le domaine ne lit aucun stockage.
typedef RapSourceRequete = ({String id, String libelle, String ecran, List<RapColonne> colonnes});

/// Les sources : factures, actes facturés (lignes, avec le service du catalogue), consultations, stocks, personnel (sans rémunération ni coordonnées :
/// une donnée sensible ne s'exporte pas par un générateur).
const List<RapSourceRequete> rapSourcesRequete = [
  (id: 'factures', libelle: 'Factures', ecran: 'm8-factures', colonnes: [
    (cle: 'numero', libelle: 'Numéro', type: 'texte'),
    (cle: 'date', libelle: 'Date', type: 'date'),
    (cle: 'type', libelle: 'Type', type: 'texte'),
    (cle: 'assureur', libelle: 'Assureur', type: 'texte'),
    (cle: 'statutPaiement', libelle: 'Statut du paiement', type: 'texte'),
    (cle: 'modePaiement', libelle: 'Mode de paiement', type: 'texte'),
    (cle: 'montantTTC', libelle: 'Montant TTC', type: 'nombre'),
    (cle: 'partAssurance', libelle: 'Part assurance', type: 'nombre'),
    (cle: 'partPatient', libelle: 'Part patient', type: 'nombre'),
    (cle: 'montantPaye', libelle: 'Montant payé', type: 'nombre'),
  ]),
  (id: 'actes', libelle: 'Actes facturés par service', ecran: 'm8-factures', colonnes: [
    (cle: 'date', libelle: 'Date', type: 'date'),
    (cle: 'numero', libelle: 'Facture', type: 'texte'),
    (cle: 'service', libelle: 'Service', type: 'texte'),
    (cle: 'categorie', libelle: 'Catégorie', type: 'texte'),
    (cle: 'designation', libelle: 'Désignation', type: 'texte'),
    (cle: 'quantite', libelle: 'Quantité', type: 'nombre'),
    (cle: 'montant', libelle: 'Montant', type: 'nombre'),
  ]),
  (id: 'consultations', libelle: 'Consultations', ecran: 'm2-consultations', colonnes: [
    (cle: 'reference', libelle: 'Référence', type: 'texte'),
    (cle: 'date', libelle: 'Date', type: 'date'),
    (cle: 'type', libelle: 'Type', type: 'texte'),
    (cle: 'medecin', libelle: 'Médecin', type: 'texte'),
    (cle: 'statut', libelle: 'Statut', type: 'texte'),
    (cle: 'tarif', libelle: 'Tarif', type: 'nombre'),
  ]),
  (id: 'stocks', libelle: 'Stocks', ecran: 'm6-produits', colonnes: [
    (cle: 'code', libelle: 'Code', type: 'texte'),
    (cle: 'designation', libelle: 'Désignation', type: 'texte'),
    (cle: 'categorie', libelle: 'Catégorie', type: 'texte'),
    (cle: 'emplacement', libelle: 'Emplacement', type: 'texte'),
    (cle: 'stock', libelle: 'Stock', type: 'nombre'),
    (cle: 'seuilAlerte', libelle: 'Seuil d’alerte', type: 'nombre'),
    (cle: 'prixAchat', libelle: 'Prix d’achat', type: 'nombre'),
  ]),
  (id: 'personnel', libelle: 'Personnel', ecran: 'm10-personnel', colonnes: [
    (cle: 'matricule', libelle: 'Matricule', type: 'texte'),
    (cle: 'nomComplet', libelle: 'Nom', type: 'texte'),
    (cle: 'fonction', libelle: 'Fonction', type: 'texte'),
    (cle: 'poste', libelle: 'Poste', type: 'texte'),
    (cle: 'service', libelle: 'Service', type: 'texte'),
    (cle: 'categorie', libelle: 'Catégorie', type: 'texte'),
    (cle: 'dateEmbauche', libelle: 'Date d’embauche', type: 'date'),
  ]),
];

RapSourceRequete? rapSourceParId(String id) {
  for (final s in rapSourcesRequete) {
    if (s.id == id) return s;
  }
  return null;
}

/// Les opérateurs de filtre : (code, libellé).
const List<(String, String)> rapOperateurs = [
  ('egal', 'égal à'),
  ('different', 'différent de'),
  ('contient', 'contient'),
  ('superieur', 'supérieur ou égal à'),
  ('inferieur', 'inférieur ou égal à'),
];

/// Les calculs : (code, libellé).
const List<(String, String)> rapCalculs = [
  ('somme', 'Somme'),
  ('moyenne', 'Moyenne'),
  ('comptage', 'Comptage'),
];

/// Une requête : la source, les colonnes affichées, les filtres (`{colonne, operateur, valeur}`, tous exigés : ET), le regroupement (une colonne ou rien),
/// les calculs (`{fonction, colonne}`).
typedef RapRequete = ({String source, List<String> colonnes, List<Map<String, Object?>> filtres, String? regroupement, List<Map<String, Object?>> calculs});

RapRequete rapRequeteDepuis(Map<String, Object?> m) => (
      source: _t(m['source']),
      colonnes: [for (final c in (m['colonnes'] as List? ?? const [])) _t(c)],
      filtres: _liste(m['filtres']),
      regroupement: _t(m['regroupement']).isEmpty ? null : _t(m['regroupement']),
      calculs: _liste(m['calculs']),
    );

Map<String, Object?> rapRequeteVersFiche(RapRequete r) => {
      'source': r.source,
      'colonnes': r.colonnes,
      'filtres': r.filtres,
      'regroupement': r.regroupement ?? '',
      'calculs': r.calculs,
    };

/// Le refus d'une requête : source inconnue ou fermée, aucune colonne (sans regroupement), colonne inconnue, calcul numérique sur une colonne non numérique,
/// filtre incomplet. [sourceOuverte] dit si l'écran de la source est ouvert au profil.
AdmRefus? rapRefusRequete(RapRequete r, {required bool Function(String ecran) sourceOuverte}) {
  final s = rapSourceParId(r.source);
  if (s == null) return const AdmRefus('SOURCE_REQUISE', 'Aucune source n’est choisie.', 'Choisir la source des données.');
  if (!sourceOuverte(s.ecran)) {
    return AdmRefus('SOURCE_FERMEE', 'La source « ${s.libelle} » est fermée à votre profil.', 'Demander l’accès à l’écran producteur, ou choisir une autre source.');
  }
  final cles = {for (final c in s.colonnes) c.cle: c};
  if (r.regroupement == null && r.colonnes.isEmpty) return const AdmRefus('COLONNES_REQUISES', 'Aucune colonne n’est choisie.', 'Cocher au moins une colonne.');
  for (final c in r.colonnes) {
    if (!cles.containsKey(c)) return AdmRefus('COLONNE_INCONNUE', 'La colonne « $c » n’existe pas dans la source.', 'Recocher les colonnes.');
  }
  if (r.regroupement != null && !cles.containsKey(r.regroupement)) {
    return AdmRefus('COLONNE_INCONNUE', 'La colonne de regroupement « ${r.regroupement} » n’existe pas dans la source.', 'Choisir une autre colonne.');
  }
  for (final f in r.filtres) {
    if (!cles.containsKey(_t(f['colonne']))) return const AdmRefus('FILTRE_INCOMPLET', 'Un filtre ne désigne aucune colonne.', 'Choisir la colonne du filtre, ou le retirer.');
    if (!rapOperateurs.any((o) => o.$1 == _t(f['operateur']))) return const AdmRefus('FILTRE_INCOMPLET', 'Un filtre n’a pas d’opérateur.', 'Choisir l’opérateur.');
    if (_t(f['valeur']).isEmpty) return const AdmRefus('FILTRE_INCOMPLET', 'Un filtre n’a pas de valeur.', 'Saisir la valeur, ou retirer le filtre.');
  }
  for (final k in r.calculs) {
    final fn = _t(k['fonction']);
    if (!rapCalculs.any((x) => x.$1 == fn)) return const AdmRefus('CALCUL_INCONNU', 'Un calcul n’a pas de fonction.', 'Choisir somme, moyenne ou comptage.');
    if (fn == 'comptage') continue;
    final col = cles[_t(k['colonne'])];
    if (col == null) return const AdmRefus('CALCUL_INCOMPLET', 'Un calcul ne désigne aucune colonne.', 'Choisir la colonne du calcul.');
    if (col.type != 'nombre') {
      return AdmRefus('CALCUL_NON_NUMERIQUE', 'La ${fn == 'somme' ? 'somme' : 'moyenne'} de « ${col.libelle} » n’a pas de sens : la colonne n’est pas numérique.', 'Choisir une colonne numérique, ou le comptage.');
    }
  }
  return null;
}

bool _filtreOk(Map<String, Object?> ligne, Map<String, Object?> f, RapColonne col) {
  final v = ligne[col.cle];
  final cible = _t(f['valeur']);
  switch (_t(f['operateur'])) {
    case 'contient':
      return normaliser(_t(v)).contains(normaliser(cible));
    case 'egal':
    case 'different':
      final egal = col.type == 'nombre' ? (_nb(v) != null && _nb(v) == _nb(cible)) : (col.type == 'date' ? _t(v).startsWith(cible) : normaliser(_t(v)) == normaliser(cible));
      return _t(f['operateur']) == 'egal' ? egal : !egal;
    case 'superieur':
    case 'inferieur':
      final sup = _t(f['operateur']) == 'superieur';
      if (col.type == 'nombre') {
        final a = _nb(v), b = _nb(cible);
        if (a == null || b == null) return false;
        return sup ? a >= b : a <= b;
      }
      final a = _t(v), b = cible;
      if (a.isEmpty) return false;
      final cmp = col.type == 'date' ? a.substring(0, a.length < b.length ? a.length : b.length).compareTo(b) : normaliser(a).compareTo(normaliser(b));
      return sup ? cmp >= 0 : cmp <= 0;
  }
  return true;
}

/// Le résultat d'une requête : les en-têtes, les lignes (valeurs brutes, une liste par ligne), la ligne des calculs (null sans calcul), le nombre de lignes lues.
class RapResultat {
  const RapResultat({required this.entetes, required this.types, required this.lignes, required this.totaux, required this.lues});
  final List<String> entetes;
  final List<String> types;
  final List<List<Object?>> lignes;
  final List<Object?>? totaux;
  final int lues;

  /// Le CSV du résultat (séparateur « ; », Excel FR), la ligne des calculs en dernier.
  String csv() => exporterCsv(entetes, [
        for (final l in lignes) [for (final v in l) rapValeurTexte(v)],
        if (totaux != null) [for (final v in totaux!) rapValeurTexte(v)],
      ]);
}

/// La valeur d'une cellule en texte (décimale à la virgule, deux chiffres au plus).
String rapValeurTexte(Object? v) {
  if (v == null) return '';
  if (v is double) {
    final r = (v * 100).round() / 100;
    return (r == r.truncateToDouble() ? '${r.truncate()}' : '$r').replaceAll('.', ',');
  }
  return '$v';
}

Object? _calculer(String fn, List<Map<String, Object?>> lignes, String? colonne) {
  if (fn == 'comptage') return lignes.length;
  final nombres = [
    for (final l in lignes)
      if (_nb(l[colonne]) case final n?) n
  ];
  if (nombres.isEmpty) return null;
  final s = nombres.fold<num>(0, (a, b) => a + b);
  return fn == 'somme' ? s : s / nombres.length;
}

String _libelleCalcul(Map<String, Object?> k, RapSourceRequete s) {
  final fn = _t(k['fonction']);
  final lib = rapCalculs.firstWhere((x) => x.$1 == fn, orElse: () => (fn, fn)).$2;
  if (fn == 'comptage') return lib;
  final col = s.colonnes.where((c) => c.cle == _t(k['colonne'])).firstOrNull;
  return '$lib — ${col?.libelle ?? _t(k['colonne'])}';
}

/// EXÉCUTE une requête sur les [lignes] de sa source (déjà filtrées par le poste : actives seulement). Sans regroupement : une ligne par fiche retenue, les
/// colonnes cochées, puis la ligne des calculs. Avec regroupement : une ligne par valeur de la colonne de regroupement (triée), avec les calculs du groupe,
/// puis la ligne des calculs sur l'ensemble. Une moyenne sans aucune valeur est vide (« non calculable »), jamais zéro.
RapResultat rapExecuterRequete(RapRequete r, Iterable<Map<String, Object?>> lignes) {
  final s = rapSourceParId(r.source)!;
  final cols = {for (final c in s.colonnes) c.cle: c};
  final retenues = [
    for (final l in lignes)
      if (r.filtres.every((f) => _filtreOk(l, f, cols[_t(f['colonne'])]!))) l
  ];
  final calculs = r.calculs;
  if (r.regroupement == null) {
    final affichees = [for (final c in r.colonnes) cols[c]!];
    final tries = [...retenues];
    final premiere = affichees.isEmpty ? null : affichees.first;
    if (premiere != null && premiere.type == 'date') tries.sort((a, b) => _t(a[premiere.cle]).compareTo(_t(b[premiere.cle])));
    return RapResultat(
      entetes: [for (final c in affichees) c.libelle],
      types: [for (final c in affichees) c.type],
      lignes: [
        for (final l in tries) [for (final c in affichees) c.type == 'nombre' ? _nb(l[c.cle]) : (c.type == 'date' ? _t(l[c.cle]).split('T').first : _t(l[c.cle]))]
      ],
      totaux: calculs.isEmpty
          ? null
          : [
              for (final (i, c) in affichees.indexed)
                () {
                  final k = calculs.where((k) => _t(k['colonne']) == c.cle && _t(k['fonction']) != 'comptage').firstOrNull;
                  if (k != null) return _calculer(_t(k['fonction']), retenues, c.cle);
                  if (i == 0) return 'Total (${retenues.length} ligne${retenues.length > 1 ? 's' : ''})';
                  return null;
                }()
            ],
      lues: retenues.length,
    );
  }
  final g = cols[r.regroupement]!;
  final groupes = <String, List<Map<String, Object?>>>{};
  for (final l in retenues) {
    final cle = g.type == 'date' ? _t(l[g.cle]).split('T').first : (_t(l[g.cle]).isEmpty ? 'Non précisé' : _t(l[g.cle]));
    (groupes[cle] ??= []).add(l);
  }
  final cles = groupes.keys.toList()..sort();
  final effectifs = calculs.isEmpty ? <Map<String, Object?>>[{'fonction': 'comptage'}] : calculs;
  return RapResultat(
    entetes: [g.libelle, for (final k in effectifs) _libelleCalcul(k, s)],
    types: ['texte', for (final _ in effectifs) 'nombre'],
    lignes: [
      for (final k in cles) [k, for (final c in effectifs) _calculer(_t(c['fonction']), groupes[k]!, _t(c['colonne']))]
    ],
    totaux: ['Ensemble', for (final c in effectifs) _calculer(_t(c['fonction']), retenues, _t(c['colonne']))],
    lues: retenues.length,
  );
}

/// Les LIGNES de la source « actes facturés » : une par ligne de facture active, avec la date et le numéro de la facture, et le SERVICE lu au catalogue
/// des actes (secteur de l'acte de même libellé) ; une ligne sans acte reconnu porte sa catégorie comme service (« analyse », « médicament »…).
List<Map<String, Object?>> rapLignesActes(Iterable<AdmFiche> factures, Iterable<AdmFiche> catalogueActes) {
  final secteurs = {for (final a in catalogueActes) normaliser(_t(a['libelle'])): _t(a['secteur'])};
  return [
    for (final f in factures)
      for (final l in _liste(f['lignes']))
        {
          'date': _t(f['date']),
          'numero': _t(f['numero']),
          'service': (secteurs[normaliser(_t(l['designation']))] ?? '').isNotEmpty ? secteurs[normaliser(_t(l['designation']))] : _t(l['categorie']),
          'categorie': _t(l['categorie']),
          'designation': _t(l['designation']),
          'quantite': l['quantite'],
          'montant': l['montant'],
        }
  ];
}

/// Un modèle de requête sauvegardé : nom obligatoire et unique pour son auteur.
AdmRefus? rapRefusModeleRequete(String nom, Iterable<AdmFiche> modeles, {required String auteur}) {
  if (nom.trim().isEmpty) return const AdmRefus('NOM_REQUIS', 'Le nom du modèle est obligatoire.', 'Nommer le modèle.');
  if (modeles.any((m) => normaliser(_t(m['nom'])) == normaliser(nom) && _t(m['creePar']) == auteur.trim())) {
    return AdmRefus('MODELE_EXISTANT', 'Vous avez déjà un modèle nommé « ${nom.trim()} ».', 'Choisir un autre nom.');
  }
  return null;
}
