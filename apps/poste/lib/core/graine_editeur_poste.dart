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

  /// Lit la graine de [dossierExecutable] ; `null` : fichier absent ou illisible (l'écran dit alors « À saisir »).
  static Map<String, String>? lire(String dossierExecutable) {
    final f = File('$dossierExecutable/$accFichierGraineEditeur');
    if (!f.existsSync()) return null;
    try {
      var texte = f.readAsStringSync();
      if (texte.startsWith('﻿')) texte = texte.substring(1);
      return accReglagesDepuisGraineEditeur(jsonDecode(texte));
    } catch (_) {
      return null;
    }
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
