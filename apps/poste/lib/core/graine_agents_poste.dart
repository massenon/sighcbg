import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../donnees/magasin.dart';

/// LES AGENTS DE LA CLINIQUE POSÉS PAR L'INSTALLATEUR (Direction, 25/11/2026 : « voici les agents ; créer leurs comptes avec un identifiant et un mot de passe »).
/// `tool/preparer_agents.dart` lit le fichier PRIVÉ hors dépôt et écrit `donnees-agents.json` (dossier du personnel, compte, EMPREINTE Argon2id du mot de passe provisoire : jamais le
/// mot de passe) ; l'installateur le pose à côté de l'exécutable. Au premier démarrage de la MÈRE, chaque fiche est écrite UNE fois : une fiche dont l'identifiant existe déjà
/// (même archivée) n'est jamais réécrite, un agent retiré exprès ne revient pas. Les fiches partent ensuite vers les fileuls par le journal, comme tout compte créé à l'écran.
/// Le dépôt public n'en contient rien (fichier ignoré par git). Sans le fichier : rien.
class GraineAgentsPoste {
  GraineAgentsPoste._();

  static const fichier = 'donnees-agents.json';

  /// Les collections semées, dans l'ordre (le personnel avant les comptes qui s'y rattachent) ; le préfixe est celui des identifiants que la collection engendre.
  static const _collections = [('personnel', 'AGT'), ('utilisateurs', 'USR'), ('identifiants', 'IDF')];

  /// Lit le fichier ; `(null, null)` : absent (une installation sans agents n'est pas une erreur) ; `(null, motif)` : présent mais illisible (refus DIT, jamais muet).
  static (Map<String, Object?>?, String?) lireAvecRefus(String dossierExecutable) {
    final f = File('$dossierExecutable/$fichier');
    if (!f.existsSync()) return (null, null);
    try {
      var t = f.readAsStringSync();
      if (t.startsWith('﻿')) t = t.substring(1);
      final j = jsonDecode(t);
      if (j is! Map) return (null, 'le contenu n’est pas un dossier JSON');
      return (j.cast<String, Object?>(), null);
    } catch (e) {
      return (null, 'fichier illisible ($e)');
    }
  }

  static Map<String, Object?>? lire(String dossierExecutable) => lireAvecRefus(dossierExecutable).$1;

  /// Faut-il semer ce poste ? La MÈRE (activée), ou le poste installé comme mère (le port du service n'est écrit que par la page « Port du service de la mère » de l'installateur)
  /// tant qu'il n'est pas rattaché à une autre mère. Un FILEUL rattaché ne sème jamais : il reçoit tout par la synchronisation.
  static bool doitSemer({required bool mere, required bool rattache, required bool installeCommeMere}) => mere || (installeCommeMere && !rattache);

  /// Le geste du DÉMARRAGE : sème si le poste y a droit, DIT l'échec au journal (RG-12) et à la console, rend le nombre de fiches écrites.
  static int auDemarrage(Magasin m, {required String dossierExecutable, required bool mere, required bool rattache, required bool installeCommeMere}) {
    if (!doitSemer(mere: mere, rattache: rattache, installeCommeMere: installeCommeMere)) return 0;
    try {
      return appliquer(m, dossierExecutable: dossierExecutable);
    } catch (e) {
      m.journaliser('Agents de l’installation NON posés', 'M14', 'Personnel', 'GRAINE_AGENTS_ECHEC', null, {'motif': '$e'});
      debugPrint('GRAINE_AGENTS_ECHEC : $e');
      return 0;
    }
  }

  /// Écrit les fiches absentes de [m] ; rend le nombre de fiches écrites. Un compte dont l'identifiant (ou l'id) existe déjà n'est jamais réécrit, et son empreinte n'est
  /// jamais posée sur un compte qui n'est pas celui de la graine. Un fichier présent mais illisible est dit au journal.
  static int appliquer(Magasin m, {required String dossierExecutable}) {
    final (graine, refus) = lireAvecRefus(dossierExecutable);
    if (graine == null) {
      if (refus != null) {
        m.journaliser('Agents de l’installation NON posés', 'M14', 'Personnel', 'GRAINE_AGENTS_ILLISIBLE', null, {'motif': refus});
        debugPrint('GRAINE_AGENTS_ILLISIBLE : $refus');
      }
      return 0;
    }
    var ecrites = 0;
    final comptesPoses = <String>{};
    final identifiants = {for (final u in m.collection('utilisateurs').toutes) '${u['identifiant']}'.toLowerCase()};
    for (final (nom, prefixe) in _collections) {
      final col = m.collection(nom);
      for (final f in (graine[nom] as List? ?? const [])) {
        final fiche = (f as Map).cast<String, Object?>();
        if (col.parId(fiche['id']) != null) continue;
        if (nom == 'utilisateurs') {
          if (identifiants.contains('${fiche['identifiant']}'.toLowerCase())) continue;
          comptesPoses.add('${fiche['id']}');
        }
        if (nom == 'identifiants' && !comptesPoses.contains('${fiche['utilisateurId'] ?? fiche['id']}')) continue;
        col.inserer({...fiche}, prefixe: prefixe);
        ecrites++;
      }
    }
    if (ecrites > 0) m.journaliser('Agents posés par l’installation', 'M14', 'Personnel', '$ecrites fiche(s)', null, null);
    return ecrites;
  }
}
