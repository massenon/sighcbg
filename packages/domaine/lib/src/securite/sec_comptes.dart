/// COMPTES UTILISATEURS ET SOIGNANTS (M14) — port de `m14-utilisateurs` et `m14-soignants` (prototype_html/assets/js/modules/m14-securite.js).
/// Vecteurs : `test/vecteurs/securite.json` (les formulaires de la maquette pilotés dans Chrome).
///
/// LE MOT DE PASSE EST SAISI, IL N'EST PAS GARDÉ (vague 67) : ce qui entre au magasin, c'est la DATE de définition, son auteur et l'obligation de
/// changer à la première connexion — jamais le secret. [secTransformerCompte] retire la saisie avant toute écriture, et un test le prouve.
library;

import '../organisation/services_clinique.dart' show ServicesClinique;
import '../consultation/cs_referentiels.dart' show csSecteursSoins;
import 'sec_donnees.dart';
import '../droits/gestes_reserves.dart' show DroitsGestes, gesteReserve, gesteDoubleFacteurImpose;

typedef FicheSec = Map<String, Object?>;

/// Vérité à la manière de JavaScript : ni `null`, ni `''`, ni `false`, ni `0`.
bool secVrai(Object? v) => v != null && v != '' && v != false && v != 0;

/// Les rôles à privilèges élevés D'ORIGINE : le double facteur leur est IMPOSÉ, que la case soit cochée ou non. L'ORIGINE du geste réservé `securite_double_facteur`,
/// DÉRIVÉE du référentiel (affichage et vecteurs) ; la décision lit la matrice en force ([secDoubleFacteurExige]).
List<String> get secRolesDoubleFacteur => gesteReserve(gesteDoubleFacteurImpose)?.rolesDefaut ?? const [];

/// Longueur minimale d'un mot de passe saisi à la création.
const secLongueurMinMotDePasse = 8;

/// `D.SERVICES` (data.js) : les services proposés au rattachement d'un compte.
List<String> get secServices => ServicesClinique.libelles();

/// Valeurs d'un compte NEUF (`onCreate`).
FicheSec secCompteParDefaut() =>
    {'actif': true, 'mfa': false, 'role': 'reception', 'doitChangerMotDePasse': true};

/// `beforeSave` : le refus se dit, il n'est jamais muet. Un identifiant ne se partage pas (aucun compte partagé) ; les deux mots de passe se
/// contrôlent à la CRÉATION seulement (à la modification, le formulaire n'en porte pas). Les comptes archivés comptent : l'identifiant reste pris.
String? secVerifierCompte(FicheSec saisie,
    {required Iterable<FicheSec> comptes, FicheSec? record}) {
  final existe = comptes.any((u) =>
      u['identifiant'] == saisie['identifiant'] &&
      (record == null || u['id'] != record['id']));
  if (existe) {
    return 'Cet identifiant est déjà attribué : aucun compte ne peut être partagé.';
  }
  if (record == null) {
    final mdp = secVrai(saisie['motDePasse']) ? '${saisie['motDePasse']}' : '';
    if (mdp.length < secLongueurMinMotDePasse) {
      return 'Le mot de passe doit compter au moins huit caractères.';
    }
    final conf = secVrai(saisie['motDePasseConfirmation'])
        ? '${saisie['motDePasseConfirmation']}'
        : '';
    if (mdp != conf) return 'Les deux mots de passe saisis ne correspondent pas.';
  }
  return null;
}

/// `transform` : ce qui est ÉCRIT. Le secret ne franchit pas cette ligne. [agent] : la fiche du personnel désignée par `employeId` (ou `null`).
/// [jour] : `AAAA-MM-JJ` du jour. Un compte neuf naît avec zéro échec et SANS dernier accès (écart voulu, 24/11/2026 : la maquette posait le jour de création,
/// l'écran disait « dernier accès … il y a 1 j » d'un compte jamais connecté ; seul l'accès réel le pose). Une modification n'y touche pas (E591 :
/// la maquette les remettait à zéro à chaque correction de fiche). Le double facteur n'est JAMAIS déclaré activé par la transformation (écart voulu, 24/11/2026 :
/// la maquette le cochait pour les rôles qui portent « Double facteur imposé au rôle » ; l'écran disait « Activé » d'un compte jamais enrôlé). Un rôle qui
/// l'exige se lit « À activer » (`secDoubleFacteurExige`) tant que l'agent ne l'a pas activé.
FicheSec secTransformerCompte(FicheSec saisie,
    {FicheSec? record,
    FicheSec? agent,
    required String utilisateur,
    required DateTime maintenant,
    required String jour,
    DroitsGestes? gestes}) {
  final v = {...saisie};
  if (secVrai(v['motDePasse'])) {
    final t = maintenant.toUtc();
    v['motDePasseDefiniLe'] =
        DateTime.utc(t.year, t.month, t.day, t.hour, t.minute, t.second, t.millisecond)
            .toIso8601String();
    v['motDePasseDefiniPar'] = utilisateur;
    v['doitChangerMotDePasse'] ??= true;
  }
  v.remove('motDePasse');
  v.remove('motDePasseConfirmation');
  if (agent != null) {
    v['nomComplet'] = agent['nomComplet'];
    v['matricule'] = agent['matricule'];
    v['poste'] = agent['poste'];
    v['service'] = secVrai(v['service']) ? v['service'] : agent['service'];
  }
  if (record == null) {
    v['echecs'] ??= 0;
  }
  return v;
}

// --- Prescripteurs & exécutants de soins ---------------------------------------------------------------------------------------------------

/// `D.QUALITES_SOIGNANT` : médecin, sage-femme, infirmier.
List<FicheSec> get secQualitesSoignant => [
      for (final q in (secDonnees['qualites'] as List))
        (q as Map).cast<String, Object?>()
    ];

FicheSec? secQualite(Object? code) {
  for (final q in secQualitesSoignant) {
    if (q['code'] == code) return q;
  }
  return null;
}

/// `D.SECTEURS_SOINS` (salle de soins, hospitalisation, maternité) — le référentiel de la consultation, qui est le même.
List<FicheSec> get secSecteursSoins => csSecteursSoins;

/// Les SECTEURS D'EXERCICE proposés à l'habilitation d'un soignant (retour de la Direction, 02/12/2026) : les trois secteurs de soins du référentiel
/// ([secSecteursSoins]) PLUS les spécialités de la clinique ([specialites] : la collection `specialites`, administrable, fiches actives seulement). Un code
/// de spécialité qui reprendrait un secteur de soins n'est pas doublé. La liste des secteurs de soins reste, elle, celle de la consultation (destinataire d'une prescription).
List<FicheSec> secSecteursExercice(Iterable<Map<String, Object?>> specialites) {
  final codes = {for (final s in secSecteursSoins) '${s['code']}'};
  return [
    ...secSecteursSoins,
    for (final sp in specialites)
      if ('${sp['statut'] ?? 'actif'}' == 'actif' && '${sp['code'] ?? ''}'.isNotEmpty && '${sp['libelle'] ?? ''}'.isNotEmpty && codes.add('${sp['code']}'))
        {'code': '${sp['code']}', 'label': '${sp['libelle']}', 'icone': 'stethoscope'},
  ];
}

/// Un soignant est-il habilité à exercer dans [secteur] ? Sans secteur renseigné (champ facultatif, 02/12/2026), il l'est dans TOUS : l'absence de secteur n'écarte jamais un soignant.
bool secSoignantHabiliteAuSecteur(Map<String, Object?> soignant, Object? secteur) {
  final l = (soignant['secteurs'] as List?) ?? const [];
  return l.isEmpty || l.map((e) => '$e').contains('$secteur');
}

/// Le libellé d'un secteur, ou son code s'il est inconnu. [specialites] : les fiches de spécialités (y compris archivées, pour relire une habilitation ancienne).
String secLibelleSecteurSoins(Object? code, {Iterable<Map<String, Object?>> specialites = const []}) {
  for (final s in secSecteursExercice(specialites.map((x) => {...x, 'statut': 'actif'}))) {
    if (s['code'] == code) return '${s['label']}';
  }
  return '$code';
}

/// Colonne « Secteurs » : les libellés séparés par « · », ou « — ».
String secSecteursEnTexte(Object? secteurs, {Iterable<Map<String, Object?>> specialites = const []}) {
  final l = (secteurs as List? ?? const []).map((c) => secLibelleSecteurSoins(c, specialites: specialites)).toList();
  return l.isEmpty ? '—' : l.join(' · ');
}

/// `transform` de « Nouveau soignant » : la fiche est DÉRIVÉE du personnel — le nom ne se ressaisit pas.
FicheSec secTransformerSoignant(FicheSec saisie, FicheSec? agent) => {
      ...saisie,
      'nomComplet': agent != null ? agent['nomComplet'] : '—',
      'poste': agent != null ? agent['poste'] : '',
      'source': 'Habilitation saisie par l’administrateur',
    };

/// Les quatre indicateurs : soignants, prescripteurs, exécutants, ceux qui cumulent.
({int total, int prescripteurs, int executants, int cumul}) secCompteSoignants(
        Iterable<FicheSec> fiches) =>
    (
      total: fiches.length,
      prescripteurs: fiches.where((x) => secVrai(x['prescrit'])).length,
      executants: fiches.where((x) => secVrai(x['execute'])).length,
      cumul: fiches.where((x) => secVrai(x['prescrit']) && secVrai(x['execute'])).length,
    );

// --- Habilitations métier (onglet de m14-roles) --------------------------------------------------------------------------------------------

/// Une ligne de l'onglet « Habilitations métier » : `D.CAPACITES`, ligne à ligne.
List<FicheSec> secHabilitationsMetier() {
  final capacites = (secDonnees['capacites'] as Map).cast<String, Object?>();
  final natures = [
    for (final n in (secDonnees['naturesPrescription'] as List))
      (n as Map).cast<String, Object?>()
  ];
  return [
    for (final e in capacites.entries)
      () {
        final c = (e.value as Map).cast<String, Object?>();
        final prescrire = ((c['prescrire'] as List?) ?? const []).cast<String>();
        return <String, Object?>{
          'fonction': e.key,
          'label': c['label'],
          'resultats': c['voirResultats'],
          'echographie': c['voirEchographie'],
          'prescrire': prescrire.length,
          'natures': [
            for (final n in prescrire)
              () {
                for (final x in natures) {
                  if (x['id'] == n) return '${x['label']}';
                }
                return n;
              }()
          ].join(', '),
          'soins': c['executerSoins'],
          'remise': c['remettreResultats'],
          'note': c['note'] ?? '',
        };
      }()
  ];
}
