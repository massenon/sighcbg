/// « MON SERVICE » SUR LE TÉLÉPHONE DU SOIGNANT (Direction, 23/11/2026) : la vue du poste de soins par service (`hosPosteSoins`), portée au téléphone, et les deux gestes qui s'y font : « Fait » et « Administrer ».
///
/// Ce que le téléphone reçoit est un instantané des SEULES données du SERVICE (aile) du soignant, fixé par la mère à l'appairage (jamais choisi sur le téléphone) : pour chaque patient hospitalisé en cours,
/// sa dernière constante, ses soins planifiés, ses ordres à exécuter, ses traitements à administrer et les alertes nommées. Il voyage par le canal des téléphones, CHIFFRÉ de bout en bout (message
/// `mon_service`), avec la date à laquelle la mère l'a établi ; le relais n'en voit rien. Cloisonnement (RG-13) : aucun patient d'un autre service, aucun champ inutile (ni adresse, ni téléphone, ni diagnostic).
///
/// Quatre règles :
///  * le droit de VOIR l'écran vient de la MATRICE (écran du téléphone `mon-service` relié à l'écran du poste `m3-poste-soins`, droits dérivés de la feuille de soins), évalué à chaque affichage ; la mère,
///    elle, ne diffuse qu'aux rôles qui détiennent le geste réservé [gesteConsulterServiceMobile] ;
///  * le schéma est FERMÉ et contrôlé aux deux bouts ([mobValiderMonService]) ;
///  * « Fait » et « Administrer » sont des DÉPÔTS SIGNÉS (collection `validationsDeposees`, genres [mobGenreServiceFait], [mobGenreServiceAdministrer]) que la MÈRE contrôle à l'arrivée puis applique par
///    les gestes existants (feuille de soins, administrations) sous le nom de l'agent, avec leurs refus nommés ; sans le geste réservé [gesteExecuterServiceMobile] la commande est ABSENTE ;
///  * le canal SUIT l'interrupteur de publication : coupé, le téléphone retire le service et dit `PUBLICATION_SUSPENDUE`.
///
/// L'empreinte d'un dépôt est un sceau d'intégrité, pas une signature à clé ; le rôle est celui du code d'appairage, l'agent le nom saisi à l'appairage.
library;

import 'dart:convert';

import '../documents/doc_sha256.dart' show docSha256;
import '../droits/gestes_reserves.dart' show DroitsGestes, gesteExecuterServiceMobile;
import '../hospitalisation/hos_poste_soins.dart';
import '../hospitalisation/hos_regles.dart' show HosFiche, hosExecuteSoins;
import '../validation/validation_deposee.dart' show valDepotDeposee, valChampsVerdictDepot;
import 'mob_direction.dart' show mobProfilDirection, mobTableauAncienApres;
import 'mob_regles.dart' show RefusMobile;
import 'mob_synchro_ecran.dart' show mobCodeExecutantInconnu, mobGesteExecutantInconnu, mobTexteExecutantInconnu;

/// Version du schéma du message. Le téléphone refuse une version qu'il ne connaît pas.
const int mobServiceVersion = 1;

/// L'écran du téléphone, et l'écran du poste dont il porte le droit. Les droits de l'écran du poste sont DÉRIVÉS d'un écran du manifeste engendré (la feuille de soins) : [mobEcransServiceDerives].
const String mobEcranMonService = 'mon-service';
const String mobLibelleMonService = 'Mon service';
const Map<String, String> mobEcransService = {mobEcranMonService: 'm3-poste-soins'};

/// Les écrans AJOUTÉS par le logiciel, absents du manifeste engendré de la maquette (écran → écran modèle dont il reçoit les droits, rôle par rôle) : même mécanisme que `DonneesNavigation.ecransAjoutes`
/// du poste (un test les rapproche). La matrice du téléphone les calcule comme celle du poste.
const Map<String, String> mobEcransServiceDerives = {'m3-poste-soins': 'm3-soins'};

/// Les écrans que le logiciel ajoute à un PROFIL du simulateur (les données du simulateur sont engendrées de la maquette et ne sont pas éditées à la main) : « Mon service » pour les soignants.
const Map<String, List<String>> mobEcransAjoutesAuProfil = {
  'soignant': [mobEcranMonService],
  'sagefemme': [mobEcranMonService],
  // L'écran « Synchronisation » (23/11/2026) est l'appareil lui-même : le téléphone de la Direction l'ouvre aussi (les quatre profils cliniques du simulateur le portent déjà).
  mobProfilDirection: ['sync'],
};

/// Plafonds : un message reste de petite taille.
const int mobMaxPatientsService = 60;
const int mobMaxLignesParPatient = 20;
const int mobMaxAlertesParPatient = mobMaxLignesParPatient ~/ 2;
const int mobMaxLibelleService = 160;

/// Au-delà de cette durée sans nouveau message, la vue est dite ANCIENNE à l'écran (la mère la diffuse à chaque tour de publication).
const Duration mobServiceAncienneApres = mobTableauAncienApres;

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Refus nommés
// ---------------------------------------------------------------------------------------------------------------------------------------------

const RefusMobile mobRefusServiceNonAffecte = RefusMobile(
    'SERVICE_NON_AFFECTE',
    'Aucun service n’est affecté à ce téléphone : la mère ne sait pas de quel service (aile) il est, elle ne lui envoie donc aucun patient.',
    'Demander à l’administrateur de la clinique un nouveau code d’appairage qui nomme le service (console de la mère)');

/// Le refus À L'ÉMISSION d'un code de soignant sans service, quand sa fonction ouvre « Mon service » (essai piloté du 25/11/2026 : le téléphone était connecté mais inutilisable).
const RefusMobile mobRefusServiceRequis = RefusMobile(
    'SERVICE_REQUIS',
    'Le service du soignant est obligatoire : sa fonction ouvre « Mon service » et, sans service (aile), la mère ne lui enverrait aucun patient. Le téléphone serait connecté mais inutilisable.',
    'Choisir le service du soignant dans la liste, puis générer le code');

/// Ce que le téléphone ajoute au message de réappairage quand il a été appairé SANS service (cas d'un code émis avant le 25/11/2026) : ce qui marche encore, ce qui manque.
const String mobExplicationSansService =
    'Ce téléphone a été appairé sans service : « Mon service » n’a aucun patient à afficher. Les autres écrans restent utilisables. Le code d’un soignant nomme désormais son service.';

const RefusMobile mobRefusMonServiceNonRecu = RefusMobile(
    'MON_SERVICE_NON_RECU',
    'Aucune vue du service n’a encore été reçue de la clinique : ce téléphone n’a rien à afficher.',
    'Se connecter au réseau : la mère la diffuse dès que le téléphone est joignable');

/// Le refus d'un service affecté inconnu du plan des chambres (à l'émission du code d'appairage).
RefusMobile mobRefusServiceInconnu(String service) => RefusMobile(
    'service_inconnu', 'Service « $service » inconnu du plan des chambres : choisir parmi ${hosServicesDeSoins().join(', ')}.', 'Choisir le service dans la liste');

/// Le service affecté est-il valable (vide : aucun service, permis ; sinon une aile du plan) ? `null` si oui.
RefusMobile? mobRefusServiceAffecte(String? service) {
  final s = (service ?? '').trim();
  if (s.isEmpty || hosServicesDeSoins().contains(s)) return null;
  return mobRefusServiceInconnu(s);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Le message « mon_service »
// ---------------------------------------------------------------------------------------------------------------------------------------------

String _s(Object? v) => '${v ?? ''}';
String _rogne(String s, [int n = mobMaxLibelleService]) => s.length <= n ? s : '${s.substring(0, n - 1)}…';

Map<String, Object?> _constante(HosFiche k) => {
      'le': _rogne(_s(k['dateHeure']), 40),
      if (k['temperature'] is num) 'temperature': k['temperature'],
      if (_s(k['tension']).isNotEmpty) 'tension': _rogne(_s(k['tension']), 20),
      if (k['pouls'] is num) 'pouls': k['pouls'],
      if (k['fr'] is num) 'fr': k['fr'],
      if (k['spo2'] is num) 'spo2': k['spo2'],
    };

/// CONSTRUIT le message d'un service à partir du poste de soins ([patients], déjà restreints au [service]) : seulement ce que l'écran du téléphone montre. PURE.
Map<String, Object?> mobConstruireMonService({
  required String service,
  required List<PatientPosteSoins> patients,
  required DateTime maintenant,
  required int constantePerimeeHeures,
}) =>
    {
      'schema': mobServiceVersion,
      'genere_le': maintenant.toUtc().millisecondsSinceEpoch,
      'service': _rogne(service, 60),
      'perimee_heures': constantePerimeeHeures,
      'patients': [
        for (final p in patients.where((p) => p.service == service).take(mobMaxPatientsService))
          {
            'admission': _rogne(_s(p.admission['id']), 80),
            'patient_id': _rogne(_s(p.admission['patientId']), 80),
            'code': _rogne(_s(p.admission['patientCode']), 40),
            'nom': _rogne(p.patient, 120),
            'lit': _rogne(p.lit, 40),
            'chambre': _rogne(p.chambre, 40),
            'constante': p.derniereConstante == null ? null : _constante(p.derniereConstante!),
            'soins': [
              for (final s in p.soinsPlanifies.take(mobMaxLignesParPatient))
                {'id': _rogne(_s(s['id']), 80), 'acte': _rogne(_s(s['acte'])), 'date': _rogne(_s(s['date']), 10), 'heure': _rogne(_s(s['heure']), 5)}
            ],
            'ordres': [
              for (final t in p.ordres.take(mobMaxLignesParPatient))
                {'id': _rogne(_s(t['id']), 80), 'libelle': _rogne(_s(t['detail']).isEmpty ? _s(t['libelle']) : _s(t['detail'])), 'urgent': t['urgent'] == true}
            ],
            'traitements': [
              for (final d in p.traitements.take(mobMaxLignesParPatient))
                {
                  'prescription': _rogne(_s(d.prescription['id']), 80),
                  'ligne': d.index,
                  'libelle': _rogne(_s(d.ligne['libelle'])),
                  'rang': d.rang,
                  'total': d.total,
                  'bloque': d.bloque,
                }
            ],
            'alertes': [
              for (final a in p.alertes.take(mobMaxAlertesParPatient)) {'code': _rogne(a.code, 40), 'motif': _rogne(a.motif)}
            ],
          }
      ],
    };

final RegExp _reCode = RegExp(r'^[A-Z0-9_]{1,40}$');

bool _estNum(Object? v) => v is num;

/// Vérifie STRICTEMENT le message : schéma fermé, types, plafonds. Liste vide : conforme.
List<String> mobValiderMonService(Object? m) {
  final d = <String>[];
  if (m is! Map) return ['message : objet attendu'];
  void ferme(Map x, Set<String> permis, String c) {
    for (final k in x.keys) {
      if (!permis.contains(k)) d.add('$c.$k : champ inattendu');
    }
  }

  ferme(m, const {'schema', 'genere_le', 'service', 'perimee_heures', 'patients'}, 'message');
  if (m['schema'] != mobServiceVersion) d.add('schema : version inconnue');
  if (m['genere_le'] is! int || (m['genere_le'] as int) < 0) d.add('genere_le : horodatage entier attendu');
  if (m['service'] is! String || (m['service'] as String).isEmpty || (m['service'] as String).length > 60) d.add('service : nom court attendu');
  if (m['perimee_heures'] is! int || (m['perimee_heures'] as int) < 1 || (m['perimee_heures'] as int) > 24) d.add('perimee_heures : entier de 1 à 24 attendu');
  final ps = m['patients'];
  if (ps is! List) return [...d, 'patients : liste attendue'];
  if (ps.length > mobMaxPatientsService) d.add('patients : plus de $mobMaxPatientsService patients');
  bool court(Object? v, int n) => v is String && v.length <= n;
  for (var i = 0; i < ps.length && i < mobMaxPatientsService; i++) {
    final p = ps[i];
    final c = 'patients[$i]';
    if (p is! Map) {
      d.add('$c : objet attendu');
      continue;
    }
    ferme(p, const {'admission', 'patient_id', 'code', 'nom', 'lit', 'chambre', 'constante', 'soins', 'ordres', 'traitements', 'alertes'}, c);
    for (final (k, n) in const [('admission', 80), ('patient_id', 80), ('code', 40), ('nom', 120), ('lit', 40), ('chambre', 40)]) {
      if (!court(p[k], n)) d.add('$c.$k : texte court attendu');
    }
    final k = p['constante'];
    if (k != null) {
      if (k is! Map) {
        d.add('$c.constante : objet ou null attendu');
      } else {
        ferme(k, const {'le', 'temperature', 'tension', 'pouls', 'fr', 'spo2'}, '$c.constante');
        if (!court(k['le'], 40)) d.add('$c.constante.le : date courte attendue');
        for (final n in const ['temperature', 'pouls', 'fr', 'spo2']) {
          if (k.containsKey(n) && !_estNum(k[n])) d.add('$c.constante.$n : nombre attendu');
        }
        if (k.containsKey('tension') && !court(k['tension'], 20)) d.add('$c.constante.tension : texte court attendu');
      }
    }
    void liste(String nom, Set<String> permis, void Function(Map x, String cx) champs, int max) {
      final l = p[nom];
      if (l is! List) {
        d.add('$c.$nom : liste attendue');
        return;
      }
      if (l.length > max) d.add('$c.$nom : plus de $max éléments');
      for (var j = 0; j < l.length && j < max; j++) {
        final x = l[j];
        final cx = '$c.$nom[$j]';
        if (x is! Map) {
          d.add('$cx : objet attendu');
          continue;
        }
        ferme(x, permis, cx);
        champs(x, cx);
      }
    }

    liste('soins', const {'id', 'acte', 'date', 'heure'}, (x, cx) {
      for (final (n, l) in const [('id', 80), ('acte', mobMaxLibelleService), ('date', 10), ('heure', 5)]) {
        if (!court(x[n], l)) d.add('$cx.$n : texte court attendu');
      }
    }, mobMaxLignesParPatient);
    liste('ordres', const {'id', 'libelle', 'urgent'}, (x, cx) {
      if (!court(x['id'], 80)) d.add('$cx.id : identifiant court attendu');
      if (!court(x['libelle'], mobMaxLibelleService)) d.add('$cx.libelle : libellé court attendu');
      if (x['urgent'] is! bool) d.add('$cx.urgent : booléen attendu');
    }, mobMaxLignesParPatient);
    liste('traitements', const {'prescription', 'ligne', 'libelle', 'rang', 'total', 'bloque'}, (x, cx) {
      if (!court(x['prescription'], 80)) d.add('$cx.prescription : identifiant court attendu');
      if (!court(x['libelle'], mobMaxLibelleService)) d.add('$cx.libelle : libellé court attendu');
      for (final n in const ['ligne', 'rang', 'total']) {
        if (x[n] is! int || (x[n] as int) < 0) d.add('$cx.$n : entier positif attendu');
      }
      if (x['bloque'] is! bool) d.add('$cx.bloque : booléen attendu');
    }, mobMaxLignesParPatient);
    liste('alertes', const {'code', 'motif'}, (x, cx) {
      if (x['code'] is! String || !_reCode.hasMatch(x['code'] as String)) d.add('$cx.code : code attendu');
      if (!court(x['motif'], mobMaxLibelleService)) d.add('$cx.motif : motif court attendu');
    }, mobMaxAlertesParPatient);
  }
  return d;
}

/// Ce que le téléphone affiche : une ligne de constante, un soin, un ordre, un traitement, un patient.
class MobConstanteService {
  const MobConstanteService({required this.le, required this.resume});
  final String le;
  final String resume;
  DateTime? get instant => DateTime.tryParse(le);
}

class MobSoinService {
  const MobSoinService(this.id, this.acte, this.date, this.heure);
  final String id, acte, date, heure;
}

class MobOrdreService {
  const MobOrdreService(this.id, this.libelle, this.urgent);
  final String id, libelle;
  final bool urgent;
}

class MobTraitementService {
  const MobTraitementService({required this.prescription, required this.ligne, required this.libelle, required this.rang, required this.total, required this.bloque});
  final String prescription, libelle;
  final int ligne, rang, total;
  final bool bloque;
  String get cle => '$prescription|$ligne';
}

class MobAlerteService {
  const MobAlerteService(this.code, this.motif);
  final String code, motif;
}

class MobPatientService {
  const MobPatientService({
    required this.admission,
    required this.patientId,
    required this.code,
    required this.nom,
    required this.lit,
    required this.chambre,
    required this.constante,
    required this.soins,
    required this.ordres,
    required this.traitements,
    required this.alertes,
  });
  final String admission, patientId, code, nom, lit, chambre;
  final MobConstanteService? constante;
  final List<MobSoinService> soins;
  final List<MobOrdreService> ordres;
  final List<MobTraitementService> traitements;
  final List<MobAlerteService> alertes;
}

class MobMonService {
  const MobMonService({required this.genereLe, required this.service, required this.perimeeHeures, required this.patients});
  final DateTime genereLe;
  final String service;
  final int perimeeHeures;
  final List<MobPatientService> patients;
}

/// Le résumé d'une constante comme le poste le dit (« 37,5 °C · TA 12/8 · pouls 80 · FR 18 · SpO₂ 98 % »).
String mobResumeConstante(Map k) {
  String n(num v) => v == v.roundToDouble() ? '${v.toInt()}' : '$v'.replaceAll('.', ',');
  final p = <String>[
    if (k['temperature'] is num) '${n(k['temperature'] as num)} °C',
    if (_s(k['tension']).isNotEmpty) 'TA ${k['tension']}',
    if (k['pouls'] is num) 'pouls ${n(k['pouls'] as num)}',
    if (k['fr'] is num) 'FR ${n(k['fr'] as num)}',
    if (k['spo2'] is num) 'SpO₂ ${n(k['spo2'] as num)} %',
  ];
  return p.isEmpty ? 'constantes vides' : p.join(' · ');
}

/// Décode un message déjà vérifié ([mobValiderMonService] vide).
MobMonService mobDecoderMonService(Map<String, Object?> m) => MobMonService(
      genereLe: DateTime.fromMillisecondsSinceEpoch(m['genere_le'] as int, isUtc: true),
      service: m['service'] as String,
      perimeeHeures: m['perimee_heures'] as int,
      patients: [
        for (final p in (m['patients'] as List).cast<Map>())
          MobPatientService(
            admission: p['admission'] as String,
            patientId: p['patient_id'] as String,
            code: p['code'] as String,
            nom: p['nom'] as String,
            lit: p['lit'] as String,
            chambre: p['chambre'] as String,
            constante: p['constante'] == null ? null : MobConstanteService(le: (p['constante'] as Map)['le'] as String, resume: mobResumeConstante(p['constante'] as Map)),
            soins: [for (final s in (p['soins'] as List).cast<Map>()) MobSoinService(s['id'] as String, s['acte'] as String, s['date'] as String, s['heure'] as String)],
            ordres: [for (final o in (p['ordres'] as List).cast<Map>()) MobOrdreService(o['id'] as String, o['libelle'] as String, o['urgent'] as bool)],
            traitements: [
              for (final t in (p['traitements'] as List).cast<Map>())
                MobTraitementService(
                    prescription: t['prescription'] as String, ligne: t['ligne'] as int, libelle: t['libelle'] as String, rang: t['rang'] as int, total: t['total'] as int, bloque: t['bloque'] as bool)
            ],
            alertes: [for (final a in (p['alertes'] as List).cast<Map>()) MobAlerteService(a['code'] as String, a['motif'] as String)],
          )
      ],
    );

/// Les alertes À AFFICHER d'un patient : celles de la mère, plus « constante périmée » recalculée à l'heure du téléphone (la vue peut dater : le temps passe, la mère n'est pas toujours joignable).
List<MobAlerteService> mobAlertesAffichees(MobPatientService p, {required DateTime maintenant, required int perimeeHeures}) {
  final out = [...p.alertes];
  final le = p.constante?.instant;
  if (le != null && !out.any((a) => a.code == codePosteConstantePerimee) && hosConstantePerimee(le, maintenant, perimeeHeures)) {
    out.add(MobAlerteService(codePosteConstantePerimee, 'Constante périmée : la dernière date de plus de $perimeeHeures h (${p.constante!.le}).'));
  }
  return out;
}

/// La phrase de fraîcheur : « Établi le 23/11/2026 à 14h05 (il y a 12 min) », ancien au-delà de [mobServiceAncienneApres].
String mobPhraseFraicheurService(DateTime genereLe, DateTime maintenant) {
  final l = genereLe.toLocal();
  String d2(int n) => n.toString().padLeft(2, '0');
  final age = maintenant.difference(genereLe);
  final min = age.isNegative ? 0 : age.inMinutes;
  final texte = min < 60 ? 'il y a $min min' : (min < 2880 ? 'il y a ${min ~/ 60} h' : 'il y a ${min ~/ 1440} j');
  return 'Établi le ${d2(l.day)}/${d2(l.month)}/${l.year} à ${d2(l.hour)}h${d2(l.minute)} ($texte)${age > mobServiceAncienneApres ? ' — ancien : la mère n’a pas répondu depuis' : ''}';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// « Fait » et « Administrer » : des dépôts signés
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String mobGenreServiceFait = 'service_soin_fait';
const String mobGenreServiceAdministrer = 'service_administrer';
const List<String> mobGenresService = [mobGenreServiceFait, mobGenreServiceAdministrer];

/// La cible d'un « Administrer » : `<prescription>|<ligne>`.
String mobCibleAdministration(String prescription, int ligne) => '$prescription|$ligne';

String _objetSigne(String genre, String cible) => 'service:$genre|$cible';

/// L'empreinte SHA-256 d'un dépôt : genre, cible, auteur, rôle, date, observation. Elle se recalcule à la mère.
String mobEmpreinteDepotService({required String genre, required String cible, required String auteur, required String role, required String le, String observation = ''}) =>
    docSha256(utf8.encode(jsonEncode(['SERVICE1', _objetSigne(genre, cible), auteur.trim(), role, le, observation.trim()])));

/// COMPOSE le dépôt signé (téléphone). Refus nommé ([RefusMobile]), ou la fiche à écrire. [peutExecuter] : le geste réservé du rôle, lu dans la matrice en force sur le téléphone (la mère le refait chez elle).
({RefusMobile? refus, Map<String, Object?>? fiche}) mobComposerDepotService({
  required String genre,
  required String cible,
  required String libelle,
  required String patientCode,
  required String auteur,
  required String role,
  required DateTime maintenant,
  required bool peutExecuter,
  required String nouvelId,
  String observation = '',
}) {
  if (!mobGenresService.contains(genre)) return (refus: const RefusMobile('GENRE_INCONNU', 'Dépôt d’un genre inconnu.', 'Refaire le geste depuis « Mon service »'), fiche: null);
  if (!peutExecuter) return (refus: mobRefusExecutionReservee(role), fiche: null);
  if (auteur.trim().isEmpty) {
    return (refus: const RefusMobile('ACTEUR_INCONNU', 'Aucune action anonyme : le nom de l’agent n’est pas renseigné sur ce téléphone.', 'Réappairer le téléphone en indiquant l’agent'), fiche: null);
  }
  final le = maintenant.toUtc().toIso8601String();
  return (
    refus: null,
    fiche: {
      'id': nouvelId,
      'statut': 'actif',
      'genre': genre,
      'cible': cible,
      'libelle': libelle,
      'patientCode': patientCode,
      'etat': valDepotDeposee,
      'demandeRole': role,
      'demandePar': auteur.trim(),
      'demandePoste': 'mobile',
      'demandeLe': le,
      'demandeInstant': le,
      'observation': observation.trim(),
      'signeeObjet': _objetSigne(genre, cible),
      'signeeRole': role,
      'signeeLe': le,
      'signeeEmpreinte': mobEmpreinteDepotService(genre: genre, cible: cible, auteur: auteur, role: role, le: le, observation: observation),
    }
  );
}

RefusMobile mobRefusExecutionReservee(String role) => RefusMobile(
    'EXECUTION_RESERVEE',
    'Le rôle « $role » n’a pas le droit d’exécuter les soins du service depuis un téléphone (geste réservé « Exécuter les soins du service depuis un téléphone »).',
    'Exécuter le soin au poste de la clinique, ou demander ce droit à l’administrateur (« Rôles & permissions »)');

/// Le contrôle de la MÈRE à l'arrivée d'un dépôt de téléphone, et à l'application : refus nommé ([RefusMobile]), ou `null`. [fonctionAppairee] : le rôle FIXÉ par le code d'appairage (jamais celui que le
/// téléphone déclare) ; [peutExecuter] : le geste réservé de ce rôle dans la matrice de la mère. La capacité d'exécuter les soins (`hosExecuteSoins`) est refaite : le médecin prescrit, il n'exécute pas.
RefusMobile? mobDepotServiceControler(Map<String, Object?> d, {required String fonctionAppairee, required bool peutExecuter}) {
  final genre = _s(d['genre']);
  if (!mobGenresService.contains(genre)) return const RefusMobile('GENRE_INCONNU', 'Dépôt d’un genre inconnu de la mère.', 'Refaire le geste depuis « Mon service »');
  final cible = _s(d['cible']);
  if (cible.isEmpty) return const RefusMobile('DEPOT_INCOMPLET', 'Le dépôt ne désigne aucun soin ni traitement.', 'Refaire le geste depuis « Mon service »');
  if (_s(d['signeeObjet']) != _objetSigne(genre, cible)) {
    return const RefusMobile('EMPREINTE_INVALIDE', 'L’objet signé n’est pas celui qui est déposé : le dépôt a été altéré.', 'Refaire le geste depuis « Mon service »');
  }
  if (_s(d['signeeRole']) != fonctionAppairee || _s(d['demandeRole']) != fonctionAppairee) {
    return const RefusMobile('EMPREINTE_INVALIDE', 'Le rôle signé n’est pas celui que la clinique a fixé à l’appairage de ce téléphone.', 'Refaire le geste depuis « Mon service »');
  }
  final attendue = mobEmpreinteDepotService(
      genre: genre, cible: cible, auteur: _s(d['demandePar']), role: _s(d['signeeRole']), le: _s(d['signeeLe']), observation: _s(d['observation']));
  if (_s(d['signeeEmpreinte']) != attendue || _s(d['signeeLe']).isEmpty) {
    return const RefusMobile('EMPREINTE_INVALIDE', 'L’empreinte du dépôt ne correspond pas à son contenu : le dépôt a été altéré.', 'Refaire le geste depuis « Mon service »');
  }
  if (_s(d['demandePar']).trim().isEmpty) return const RefusMobile('ACTEUR_INCONNU', 'Aucune action anonyme : le dépôt ne porte pas le nom de l’agent.', 'Réappairer le téléphone en indiquant l’agent');
  if (!peutExecuter) return mobRefusExecutionReservee(fonctionAppairee);
  if (hosExecuteSoins[fonctionAppairee] != true) {
    return const RefusMobile('SOIN_NON_HABILITE', 'Cette validation revient aux infirmiers : la fonction de ce téléphone n’exécute pas les soins.', 'Faire exécuter le soin par un infirmier ou une sage-femme');
  }
  return null;
}

/// Ce que la mère retient d'un dépôt : les champs du dépôt, sans AUCUN champ de verdict (seule la mère les écrit), avec le rôle FIXÉ à l'appairage, l'état « déposée » et le SERVICE FIXÉ de l'appareil
/// (le périmètre : la mère refusera tout soin d'un autre service).
Map<String, Object?> mobDepotServiceNormaliser(Map<String, Object?> champs, {required String fonctionAppairee, required String? service, String? utilisateur}) => {
      for (final e in champs.entries)
        if (!valChampsVerdictDepot.contains(e.key) && e.key != 'notifieLe' && e.key != 'serviceAppareil' && e.key != mobChampUtilisateurAppareil) e.key: e.value,
      'statut': 'actif',
      'etat': valDepotDeposee,
      'demandeRole': fonctionAppairee,
      'demandePoste': 'mobile',
      'serviceAppareil': service ?? '',
      if ((utilisateur ?? '').isNotEmpty) mobChampUtilisateurAppareil: utilisateur,
    };

/// L'UTILISATEUR ATTRIBUÉ au téléphone (24/11/2026), FIXÉ par la mère sur le dépôt (jamais celui que le téléphone déclarerait) : l'exécutant d'une administration est retrouvé par ce compte,
/// plus par le nom saisi à l'appairage.
const String mobChampUtilisateurAppareil = 'utilisateurAppareil';

/// Le refus d'un soin ou d'un traitement qui n'est pas du service du téléphone (RG-13).
RefusMobile mobRefusHorsService(String service) => RefusMobile(
    'HORS_SERVICE',
    'Ce soin ne concerne aucun patient hospitalisé du service « $service » de ce téléphone : la clinique ne l’exécute pas depuis lui.',
    'Rafraîchir « Mon service », ou exécuter le soin depuis le poste de l’autre service');

/// Le geste réservé, lu dans [gestes] (fiches `rbac` de la mère) pour [fonction].
bool mobPeutExecuterService(DroitsGestes gestes, String fonction) => gestes.peut(fonction, gesteExecuterServiceMobile);

/// L'état d'un dépôt, tel que le téléphone l'affiche (acquittement de la mère).
enum EtatDepotService { transmis, applique, dejaFait, refuse }

class DepotServiceLu {
  const DepotServiceLu({required this.etat, required this.texte, this.code, this.geste});
  final EtatDepotService etat;
  final String texte;
  final String? code, geste;
}

/// Lit le verdict d'une fiche déposée : tant que la mère n'a rien écrit, « transmis, en attente » — jamais « fait » avant l'acquittement.
DepotServiceLu mobDepotServiceLire(Map<String, Object?>? fiche) {
  final etat = _s(fiche?['etat']).isEmpty ? valDepotDeposee : _s(fiche?['etat']);
  switch (etat) {
    case 'appliquee':
      return const DepotServiceLu(etat: EtatDepotService.applique, texte: 'Enregistré : la mère a appliqué votre geste.');
    case 'sans_effet':
      return DepotServiceLu(etat: EtatDepotService.dejaFait, texte: 'Déjà fait : ${_s(fiche?['resultatMotif']).isEmpty ? 'ce geste était déjà enregistré' : _s(fiche?['resultatMotif'])}');
    case 'refusee':
      // (23/11/2026) L'exécutant introuvable se lit sans jargon : « Votre nom d'appairage ne correspond à aucun agent : contactez l'administrateur ».
      if (_s(fiche?['resultatCode']) == mobCodeExecutantInconnu) {
        return DepotServiceLu(etat: EtatDepotService.refuse, code: mobCodeExecutantInconnu, geste: mobGesteExecutantInconnu, texte: 'Refusé : ${mobTexteExecutantInconnu[0].toLowerCase()}${mobTexteExecutantInconnu.substring(1)}.');
      }
      return DepotServiceLu(
          etat: EtatDepotService.refuse,
          code: _s(fiche?['resultatCode']),
          geste: _s(fiche?['resultatGeste']),
          texte: 'Refusé par la mère (${_s(fiche?['resultatCode']).isEmpty ? 'refus' : _s(fiche?['resultatCode'])}) : ${_s(fiche?['resultatMotif'])}');
    default:
      return const DepotServiceLu(etat: EtatDepotService.transmis, texte: 'Transmis à la mère, en attente de son acquittement : rien n’est encore enregistré.');
  }
}
