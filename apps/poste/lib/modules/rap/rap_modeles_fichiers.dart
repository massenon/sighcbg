import 'dart:convert';

import 'package:file_selector/file_selector.dart' as fs;

import '../../kit/export_tableau.dart' show choisirFichierTelechargement;

/// Les ÉCHANGES DE FICHIERS des modèles de rapports (export JSON / HTML / texte, import JSON) : INJECTABLES (aucun test ne dépend d'une fenêtre système). Un refus d'écriture LÈVE : l'appelant le dit à
/// l'écran, jamais en silence. Aucun accès réseau : tout est local.
class FichiersModeles {
  const FichiersModeles._();

  /// L'agent choisit le fichier JSON d'un modèle ; rend son contenu, ou `null` s'il annule.
  static Future<String?> Function() choisir = choisirNatif;

  /// « Enregistrer sous » ouvert sur « Téléchargements » : l'agent choisit le dossier et le nom (Direction, 06/12/2026) ; rend le chemin écrit, ou `null` s'il annule.
  /// [extension] : `json`, `html` ou `txt`.
  static Future<String?> Function(String nom, String contenu, String extension) enregistrer = enregistrerNatif;

  static void reinitialiser() {
    choisir = choisirNatif;
    enregistrer = enregistrerNatif;
  }

  static Future<String?> choisirNatif() async {
    final f = await fs.openFile(acceptedTypeGroups: [const fs.XTypeGroup(label: 'Modèle de rapport (JSON)', extensions: ['json'])]);
    if (f == null) return null;
    return utf8.decode(await f.readAsBytes());
  }

  static Future<String?> enregistrerNatif(String nom, String contenu, String extension) async {
    final f = await choisirFichierTelechargement(nom, extension: extension,
        libelle: switch (extension) { 'json' => 'Modèle de rapport (JSON)', 'html' => 'Page HTML', _ => 'Texte' });
    if (f == null) return null;
    await f.writeAsString(contenu, encoding: utf8);
    return f.path;
  }
}
