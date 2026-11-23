import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/service_parametres.dart' show seuilClinique;
import '../donnees/magasin.dart';

/// « MON SERVICE » SUR LES TÉLÉPHONES DES SOIGNANTS, côté poste de la MÈRE (Direction, 23/11/2026).
///
/// Le poste de la mère détient les fiches de l'hospitalisation (admissions, constantes, feuille de soins, ordres, prescriptions, administrations). Ce service établit, pour CHAQUE service (aile du plan des
/// chambres), la vue du poste de soins (`hosPosteSoins`, la même règle que l'écran « Mon service » du poste, rien n'est recopié) et la remet au service de synchronisation de la mère (`POST /admin/mon-service`),
/// qui la livre par le canal chiffré aux seuls téléphones de CE service, fixé à l'appairage, sous le geste réservé « Consulter Mon service sur un téléphone ». La mère refuse de livrer la vue d'un service à un
/// autre (RG-13) et suit l'interrupteur de publication (rien ne part s'il est fermé : elle envoie une notice et le téléphone retire sa vue).
///
/// Le délai de péremption d'une constante est le RÉGLAGE de clinique `soins.constantePerimeeHeures` (daté, défaut 4, à valider), lu à chaque vue.
class ServiceMonServiceMere {
  ServiceMonServiceMere({required this.magasin, required this.envoyer, DateTime Function()? maintenant}) : _maintenant = maintenant ?? DateTime.now;

  final Magasin magasin;

  /// Remet les vues à la mère : service → message. En production [envoyerVersMereLocale] ; en essai, un enregistreur.
  final Future<void> Function(Map<String, Object?> services) envoyer;
  final DateTime Function() _maintenant;
  Timer? _minuterie;
  bool _enCours = false;

  /// La vue de chaque service du plan des chambres. Pure lecture du magasin.
  Map<String, Object?> composer() {
    final maintenant = _maintenant();
    final heures = seuilClinique(magasin, cleConstantePerimeeHeures, maintenant);
    final patients = hosPosteSoins(
        admissions: magasin.collection('admissions').actives,
        constantes: magasin.collection('constantes').actives,
        soins: magasin.collection('soins').actives,
        taches: magasin.collection('taches').actives,
        prescriptions: magasin.collection('prescriptions').actives,
        administrations: magasin.collection('administrations').actives,
        maintenant: maintenant,
        constantePerimeeHeures: heures);
    return {
      for (final s in hosServicesDeSoins()) s: mobConstruireMonService(service: s, patients: patients, maintenant: maintenant, constantePerimeeHeures: heures),
    };
  }

  /// Un passage : compose et remet. Une panne de la mère (pas encore prête) se retente au passage suivant.
  Future<void> passer() async {
    if (_enCours) return;
    _enCours = true;
    try {
      await envoyer(composer());
    } finally {
      _enCours = false;
    }
  }

  void demarrer({Duration intervalle = const Duration(seconds: 10)}) {
    _minuterie?.cancel();
    _minuterie = Timer.periodic(intervalle, (_) => unawaited(passer().then((_) {}, onError: (Object _) {/* la mère n'est pas prête : au prochain passage */})));
  }

  void arreter() => _minuterie?.cancel();
}

/// La remise réelle : le service de la mère du MÊME processus, par son point d'entrée d'administration (`POST /admin/mon-service`).
Future<void> Function(Map<String, Object?>) envoyerVersMereLocale({required int port, required String admin, http.Client? client}) {
  final c = client ?? http.Client();
  return (services) async {
    final r = await c
        .post(Uri.parse('http://127.0.0.1:$port/admin/mon-service'), headers: {'content-type': 'application/json', 'x-admin': admin}, body: jsonEncode({'services': services}))
        .timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) throw StateError('la mère a répondu ${r.statusCode} : ${r.body}');
  };
}
