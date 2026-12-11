/// LES LIBELLÉS AFFICHÉS DES RÔLES SONT RÉGLABLES (décision de l'utilisateur du 09/12/2026, point E) : aucun nom de rôle en dur dans le code. Le libellé qu'un écran affiche pour un rôle se lit
/// du paramètre [cleLibellesRoles] (collection `parametres`, versionné par date, la mère seule écrit, les fileuls le reçoivent). Son DÉFAUT est celui de l'INSTALLATION
/// ([IdentiteClinique.libellesRolesDefaut], `impression/identite.dart`) : la graine de chaque installation nomme ses rôles, le code ne les nomme pas.
///
/// Les IDENTIFIANTS techniques (`da`, `agentadmin`…) ne changent jamais : seul l'affichage suit le réglage. Un rôle que le réglage ne nomme pas garde le libellé de la matrice (et son
/// renommage par l'écran « Rôles & permissions »). Les signatures des états (« La Direction ») ne sont pas des libellés de rôle : elles ne passent pas par ici.
///
/// Forme du réglage : entrées `identifiant=Libellé` séparées par un point-virgule (« da=Direction ; agentadmin=Agent Administratif »). Une entrée illisible est ignorée ; un réglage
/// vide ou illisible retombe sur le défaut de l'installation (un réglage mal saisi ne fait jamais disparaître un libellé).
///
/// Dart pur, aucune horloge : la date de la version à appliquer est fournie par l'appelant.
library;

import '../impression/identite.dart';
import '../parametres/parametres.dart';
import '../parametres/parametres_clinique.dart' show reglageTexteA;

/// La clé du réglage des libellés affichés des rôles.
const String cleLibellesRoles = 'roles.libellesAffiches';

/// Le rôle qui ARBITRE les besoins et valide les commandes d'origine (geste réservé `achats_valider`, fiche RBAC) : son libellé affiché suit le réglage.
const String roleArbitreBesoins = 'da';

/// Les entrées `identifiant=Libellé` d'un réglage (texte ou table). Ordre conservé ; la dernière entrée d'un même identifiant l'emporte ; une entrée sans `=`, sans identifiant ou sans
/// libellé est ignorée.
Map<String, String> libellesRolesLus(Object? valeur) {
  final out = <String, String>{};
  if (valeur is Map) {
    for (final e in valeur.entries) {
      final id = '${e.key}'.trim();
      final l = '${e.value ?? ''}'.trim();
      if (id.isNotEmpty && l.isNotEmpty) out[id] = l;
    }
    return out;
  }
  if (valeur is! String) return out;
  for (final brut in valeur.split(';')) {
    final i = brut.indexOf('=');
    if (i <= 0) continue;
    final id = brut.substring(0, i).trim();
    final l = brut.substring(i + 1).trim();
    if (id.isNotEmpty && l.isNotEmpty) out[id] = l;
  }
  return out;
}

/// Le texte d'un réglage (l'inverse de [libellesRolesLus]).
String libellesRolesTexte(Map<String, String> libelles) => [for (final e in libelles.entries) '${e.key}=${e.value}'].join(' ; ');

/// Les libellés en vigueur à [date] (AAAA-MM-JJ) d'après les versions du réglage : la version datée qui s'applique, sinon le défaut de l'installation. Un réglage illisible ou vide
/// retombe sur le défaut.
Map<String, String> libellesRolesA(Iterable<Map<String, Object?>> fichesParametres, String date) {
  final lus = libellesRolesLus(reglageTexteA(fichesParametres, cleLibellesRoles, date));
  return lus.isEmpty ? libellesRolesLus(IdentiteClinique.libellesRolesDefaut) : lus;
}

/// Les libellés APPLIQUÉS aux écrans (porte d'entrée unique, comme [IdentiteClinique]) : le poste les pose au démarrage et à chaque nouvelle version du réglage ([appliquer]) ; sans
/// application, le défaut de l'installation vaut.
class LibellesRoles {
  const LibellesRoles._();

  static Map<String, String>? _appliques;

  /// Pose les libellés en vigueur (`null` : revient au défaut de l'installation ; une table VIDE : aucun rôle réglé, la matrice parle seule — essais de parité avec la maquette).
  static void appliquer(Map<String, String>? libelles) => _appliques = libelles == null ? null : Map.unmodifiable(libelles);

  /// Revient au défaut de l'installation (tests, réinitialisation).
  static void reinitialiser() => _appliques = null;

  /// Les libellés en vigueur (copie).
  static Map<String, String> get enVigueur => Map.of(_appliques ?? libellesRolesLus(IdentiteClinique.libellesRolesDefaut));

  /// Le libellé réglé de [role], ou `null` quand le réglage ne le nomme pas.
  static String? de(String role) => (_appliques ?? libellesRolesLus(IdentiteClinique.libellesRolesDefaut))[role];

  /// Le libellé affiché de [role] : le réglage, sinon [repli], sinon l'identifiant.
  static String libelle(String role, {String? repli}) => de(role) ?? repli ?? role;
}

/// Un texte qui cite un rôle par `{role:<identifiant>}` (« Validation {role:da} ») rendu avec les libellés en vigueur : aucun libellé de rôle n'est écrit dans le gabarit.
String avecLibellesRoles(String gabarit) => gabarit.replaceAllMapped(RegExp(r'\{role:([A-Za-z0-9_]+)\}'), (m) => LibellesRoles.libelle(m.group(1)!));

/// La définition du réglage (registre des paramètres) : défaut = celui de l'installation.
List<DefinitionParametre> libellesRolesDefinitionsParametres() => const [
      DefinitionParametre(
        cle: cleLibellesRoles,
        famille: 'securite',
        type: TypeParametre.texte,
        defaut: IdentiteClinique.libellesRolesDefaut,
        libelle: 'Libellés affichés des rôles',
        aide:
            'Le nom sous lequel les écrans affichent un rôle, entrées « identifiant=Libellé » séparées par un point-virgule (« da=… ; agentadmin=… »). L’identifiant du rôle ne change jamais : seuls l’affichage et les statuts qui citent le rôle suivent ce réglage. Un rôle non nommé ici garde le libellé de la matrice. Se règle par une nouvelle version datée.',
        source: 'Décision de l’utilisateur du 09/12/2026 (point E) : libellés de rôle réglables, défaut de l’installation',
        branche: true,
        appliquePar: 'Tous les écrans qui nomment un rôle ; statut « En attente d’arbitrage » des besoins',
      ),
    ];
