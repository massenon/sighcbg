import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sigh_sync/sigh_sync.dart' show ClientDemandeAcces, accesAdresseValide, accesNormaliserAdresse, accesNormaliserEmpreinte;

/// LA CONFIGURATION DE LA CLINIQUE POSÉE À L'INSTALLATION (demandes de la Direction du 24/11/2026, image 161) : le fichier `config-clinique.json` qui dit à un poste NEUF où joindre sa
/// clinique, sans rien saisir au formulaire « Demander l'accès » :
///  * `relais` : l'adresse du relais web de la clinique (le chemin par défaut d'une demande d'accès) ;
///  * `mere` (facultatif) : l'adresse de la mère en réseau local (le chemin d'une demande quand la clinique n'a pas de relais) ;
///  * `empreinte` (facultatif) : l'empreinte publique de la clinique, vérifiée SILENCIEUSEMENT (refus nommé `CLINIQUE_NON_RECONNUE` si la clinique jointe n'est pas la bonne).
///
/// Qui l'écrit : l'INSTALLATEUR (page « Adresse du relais web de la clinique », ou `/RELAIS=https://…` en silencieux), à côté de l'exécutable ; l'ACTIVATION DE LA MÈRE (l'adresse du
/// relais saisie) et le RATTACHEMENT d'un poste (la mère publie son relais et son empreinte), dans le dossier des données du poste. Lu au démarrage : le dossier des données d'abord,
/// puis le dossier de l'exécutable. Aucune donnée de la clinique : des adresses et une empreinte publique.
class ConfigClinique {
  const ConfigClinique({this.relais = '', this.mere = '', this.empreinte = ''});
  final String relais, mere, empreinte;

  static const String nomFichier = 'config-clinique.json';

  /// L'adresse à laquelle part une demande d'accès : le relais, à défaut la mère en réseau local ; vide : la configuration est absente.
  String get adresseDemande => relais.isNotEmpty ? relais : mere;
  bool get vide => adresseDemande.isEmpty;

  /// Une configuration lue : chaque adresse invalide est ignorée (jamais un refus au démarrage).
  static ConfigClinique depuisJson(Map j) {
    String adresse(Object? v) {
      final a = accesNormaliserAdresse('${v ?? ''}'.trim());
      return a.isNotEmpty && accesAdresseValide(a) ? a : '';
    }

    final e = accesNormaliserEmpreinte('${j['empreinte'] ?? ''}');
    return ConfigClinique(relais: adresse(j['relais']), mere: adresse(j['mere']), empreinte: e.length == 16 ? e : '');
  }

  Map<String, Object?> versJson() => {if (relais.isNotEmpty) 'relais': relais, if (mere.isNotEmpty) 'mere': mere, if (empreinte.isNotEmpty) 'empreinte': empreinte};

  /// La configuration complétée par [autre] : les valeurs non vides d'[autre] l'emportent.
  ConfigClinique completee(ConfigClinique autre) => ConfigClinique(
      relais: autre.relais.isNotEmpty ? autre.relais : relais, mere: autre.mere.isNotEmpty ? autre.mere : mere, empreinte: autre.empreinte.isNotEmpty ? autre.empreinte : empreinte);
}

/// La configuration de la clinique EN SERVICE sur ce poste (lue au démarrage par `main`, posée directement par les essais).
class ConfigCliniquePoste {
  ConfigCliniquePoste._();

  static final ValueNotifier<ConfigClinique> valeur = ValueNotifier<ConfigClinique>(const ConfigClinique());

  /// Le dossier des données du poste (là où le poste ÉCRIT sa configuration) ; `null` : rien n'est écrit (essais).
  static String? dossierEcriture;

  /// Lit la configuration : chaque fichier de [chemins], dans l'ordre ; le premier complète les suivants (le dossier des données l'emporte sur l'installation).
  static ConfigClinique lire(List<String> chemins) {
    var c = const ConfigClinique();
    for (final chemin in chemins.reversed) {
      final f = File(chemin);
      if (!f.existsSync()) continue;
      try {
        final j = jsonDecode(f.readAsStringSync());
        if (j is Map) c = c.completee(ConfigClinique.depuisJson(j));
      } catch (_) {
        // Un fichier illisible est ignoré : le formulaire dit alors que l'adresse manque.
      }
    }
    return c;
  }

  /// Charge la configuration au démarrage : le dossier des données, puis le dossier de l'exécutable (écrit par l'installateur).
  static void charger({required String dossierDonnees, String? dossierExecutable}) {
    dossierEcriture = dossierDonnees;
    valeur.value = lire([
      '$dossierDonnees/${ConfigClinique.nomFichier}',
      if (dossierExecutable != null) '$dossierExecutable/${ConfigClinique.nomFichier}',
    ]);
  }

  /// Complète la configuration en service et l'écrit au dossier des données (activation de la mère, rattachement d'un poste).
  static Future<void> completer(ConfigClinique c) async {
    final n = valeur.value.completee(c);
    valeur.value = n;
    final d = dossierEcriture;
    if (d == null) return;
    try {
      final f = File('$d/${ConfigClinique.nomFichier}');
      await f.parent.create(recursive: true);
      await f.writeAsString(const JsonEncoder.withIndent('  ').convert(n.versJson()));
    } catch (_) {
      // Le poste garde la configuration en mémoire ; elle sera réécrite au prochain rattachement.
    }
  }

  /// Après le rattachement d'un poste à [adresse] (mère en réseau local, ou relais) : la mère PUBLIE l'adresse de son relais et son empreinte (`GET /acces/cle`) ; le poste les range.
  /// Une mère injoignable n'empêche rien (la configuration reste celle de l'installation).
  static Future<void> apprendreDe(String adresse, {bool parRelais = false, ClientDemandeAcces? client}) async {
    final a = accesNormaliserAdresse(adresse);
    if (a.isEmpty) return;
    try {
      final k = await (client ?? ClientDemandeAcces()).cle(a);
      await completer(ConfigClinique.depuisJson({'relais': parRelais ? a : k.relais, if (!parRelais) 'mere': a, 'empreinte': k.kid}));
    } catch (_) {
      await completer(ConfigClinique.depuisJson(parRelais ? {'relais': a} : {'mere': a}));
    }
  }
}
