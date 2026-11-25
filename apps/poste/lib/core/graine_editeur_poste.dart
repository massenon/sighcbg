import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';

import '../donnees/magasin.dart';
import 'service_parametres.dart';

/// LA GRAINE DE L'INSTALLATION des coordonnées de l'éditeur (Direction, 25/11/2026, image 184). `build_windows.bat` lit le fichier PRIVÉ hors dépôt
/// `%USERPROFILE%\.sigh-cbg\couverture.json` et pose `donnees-editeur.json` ([accFichierGraineEditeur]) dans l'installateur, donc à côté de l'exécutable. Au premier démarrage
/// de la MÈRE, ce fichier devient des RÉGLAGES DATÉS (`support.*`, motif [accMotifGraineEditeur]) : l'écran les montre déjà saisis, modifiables par le geste réservé.
/// Le dépôt public n'en contient rien. Un réglage déjà réglé (une version au-delà du semis) n'est JAMAIS réécrit : la graine ne sert qu'une fois, et une valeur effacée
/// exprès reste effacée.
class GraineEditeurPoste {
  GraineEditeurPoste._();

  /// Le JSON brut de la graine de [dossierExecutable] ; `null` : fichier absent ou illisible.
  static Object? _json(String dossierExecutable) {
    final f = File('$dossierExecutable/$accFichierGraineEditeur');
    if (!f.existsSync()) return null;
    try {
      var texte = f.readAsStringSync();
      if (texte.startsWith('﻿')) texte = texte.substring(1);
      return jsonDecode(texte);
    } catch (_) {
      return null;
    }
  }

  /// Lit la graine de [dossierExecutable] ; `null` : fichier absent ou illisible (l'écran dit alors « À saisir »).
  static Map<String, String>? lire(String dossierExecutable) {
    final j = _json(dossierExecutable);
    return j == null ? null : accReglagesDepuisGraineEditeur(j);
  }

  /// Le dossier où chercher la graine pour [relaisParDefaut] ; `null` : celui de l'exécutable (les essais le posent sur un dossier temporaire).
  static String? dossierExecutable;

  /// L'ADRESSE DU RELAIS PROPOSÉE PAR DÉFAUT dans « Activer la mère » (Direction, 25/11/2026) : la clé `relais` de la graine (écrite à la construction depuis le fichier
  /// privé, jamais dans le dépôt), telle qu'on la tape (nom d'hôte, sans « https:// »). `null` (le champ reste vide) si le poste a DÉJÀ une adresse de relais réglée
  /// ([relaisDejaRegle] : la configuration de la clinique, lue de `config-clinique.json`, ou posée par une activation), si la graine est absente, illisible ou sans adresse
  /// valable. La graine ne fait que PROPOSER : rien n'est écrit tant que l'administrateur n'a pas activé la mère, et la valeur reste modifiable.
  static String? relaisParDefaut({required String relaisDejaRegle, String? dossier}) {
    if (relaisDejaRegle.trim().isNotEmpty) return null;
    final d = dossier ?? dossierExecutable ?? File(Platform.resolvedExecutable).parent.path;
    return accRelaisDepuisGraine(_json(d));
  }

  /// Applique la graine au registre des paramètres du magasin [m] (sur la mère : elle seule écrit la famille R, les fileuls la reçoivent). Rend le nombre de réglages écrits.
  static int appliquer(Magasin m, {required String dossierExecutable, DateTime Function()? horloge}) {
    final graine = lire(dossierExecutable);
    if (graine == null || graine.isEmpty) return 0;
    final h = horloge ?? m.horloge;
    final s = serviceParametres(m, auteur: () => 'Installation', horloge: h);
    final jour = parametreDateIso(h());
    final ecrits = <String>[];
    for (final e in graine.entries) {
      if (s.definition(e.key) == null) continue;
      // Seul le semis (version 0) existe : la clé n'a jamais été réglée.
      if (s.versions(e.key).any((v) => v.version > 0)) continue;
      final r = s.regler(e.key, e.value, jour, motif: accMotifGraineEditeur);
      if (r.ok) ecrits.add(e.key);
    }
    if (ecrits.isNotEmpty) {
      // Le journal nomme les CLÉS, jamais les valeurs.
      m.journaliser('Coordonnées de l’éditeur préremplies (graine de l’installation)', 'CFG', parCollectionParametres, 'support', null, {'cles': ecrits.join(', ')});
    }
    return ecrits.length;
  }
}
