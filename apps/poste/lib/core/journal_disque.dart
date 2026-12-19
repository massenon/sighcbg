import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// LE JOURNAL DU POSTE SUR DISQUE (11/12/2026) : un poste livré (Windows, sans console) n'écrivait ses messages nulle part ; un poste qui se fige ne laissait aucune trace.
/// Chaque message de `debugPrint`, chaque erreur de rendu et chaque erreur non rattrapée est AJOUTÉ, horodaté, au fichier du jour
/// `<dossier des données>/journaux/poste-AAAA-MM-JJ.log`. Le fichier ne porte que des messages techniques (jamais un mot de passe, jamais une donnée de santé : les messages du poste
/// n'en contiennent pas). Taille bornée par fichier ([tailleMaxOctets]) : au-delà, la ligne n'est plus écrite et le dépassement est dit une fois. Une écriture qui échoue ne fait
/// jamais tomber le poste.
///
/// LE GUETTEUR DE BLOCAGE : un battement toutes les secondes sur le fil de Dart. Un écart de plus de [seuilBlocage] entre deux battements est écrit (« fil de l'interface bloqué N s »).
/// Il distingue un calcul qui occupe le fil de Dart (l'écart est journalisé) d'un blocage de la carte graphique ou de Windows (aucun écart : le fil de Dart continue).
class JournalDisque {
  JournalDisque._(this.dossier, this._horloge);

  /// Le journal en service ; `null` tant que [installer] n'a pas été appelé (tests).
  static JournalDisque? courant;

  final String dossier;
  final DateTime Function() _horloge;

  static const int tailleMaxOctets = 5 * 1024 * 1024;
  static const Duration seuilBlocage = Duration(seconds: 3);

  bool _depassementDit = false;
  Timer? _guetteur;

  /// Le fichier du jour.
  File get fichier {
    final j = _horloge();
    String d2(int n) => n.toString().padLeft(2, '0');
    return File('$dossier${Platform.pathSeparator}poste-${j.year}-${d2(j.month)}-${d2(j.day)}.log');
  }

  /// Ajoute une ligne horodatée. Jamais d'exception.
  void ecrire(String message) {
    try {
      final f = fichier;
      if (f.existsSync() && f.lengthSync() > tailleMaxOctets) {
        if (_depassementDit) return;
        _depassementDit = true;
        message = 'Journal du jour plein (${tailleMaxOctets ~/ (1024 * 1024)} Mo) : les lignes suivantes ne sont plus écrites.';
      }
      f.writeAsStringSync('${_horloge().toIso8601String()} $message\n', mode: FileMode.append, flush: true);
    } catch (_) {
      // Le journal ne fait jamais tomber le poste.
    }
  }

  /// Installe le journal : dossier créé, `debugPrint` et les erreurs de rendu recopiés dans le fichier, guetteur de blocage démarré. Rend le journal.
  static JournalDisque installer(String dossierDonnees, {DateTime Function()? horloge, bool guetter = true}) {
    final dossier = '$dossierDonnees${Platform.pathSeparator}journaux';
    try {
      Directory(dossier).createSync(recursive: true);
    } catch (_) {}
    final j = JournalDisque._(dossier, horloge ?? DateTime.now);
    courant = j;
    final precedent = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      precedent(message, wrapWidth: wrapWidth);
      if (message != null) j.ecrire(message);
    };
    final erreurRendu = FlutterError.onError;
    FlutterError.onError = (details) {
      j.ecrire('Erreur de rendu : ${details.exceptionAsString()}\n${details.stack?.toString().split('\n').take(8).join('\n') ?? ''}');
      erreurRendu?.call(details);
    };
    if (guetter) j.demarrerGuetteur();
    return j;
  }

  /// Le battement du guetteur ([installer] le démarre).
  void demarrerGuetteur() {
    _guetteur?.cancel();
    final montre = Stopwatch()..start();
    var dernier = montre.elapsed;
    _guetteur = Timer.periodic(const Duration(seconds: 1), (_) {
      final t = montre.elapsed;
      final ecart = noterBattement(t - dernier);
      if (ecart != null) ecrire(ecart);
      dernier = t;
    });
  }

  /// Le message d'un battement en retard, ou `null` : l'écart attendu est d'une seconde ; au-delà de [seuilBlocage], le fil de Dart a été occupé.
  static String? noterBattement(Duration ecart) =>
      ecart > seuilBlocage ? 'Fil de l’interface bloqué ${(ecart.inMilliseconds / 1000).toStringAsFixed(1)} s (calcul long sur le fil de Dart).' : null;

  /// Arrête le guetteur (tests).
  void arreter() => _guetteur?.cancel();
}

/// Écrit [message] au journal du poste s'il est installé (repères de parcours : connexion, synchronisation).
void journaliserDisque(String message) => JournalDisque.courant?.ecrire(message);
