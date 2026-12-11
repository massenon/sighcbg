import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/shell/centre_notifications.dart';
import 'package:sigh_poste/sync/alerte_cartes_a_verifier.dart';
import 'package:sigh_poste/sync/moteur_fileul.dart';
import 'package:sigh_poste/sync/pont_activite.dart';
import 'package:sigh_sync/sigh_sync.dart';
import 'aide_nettoyage.dart';

/// LES CARTES À VÉRIFIER ATTEIGNENT L'ASSURANCE SUR UN AUTRE POSTE (décisions de l'utilisateur du 10/12/2026), À TRAVERS LA VRAIE MÈRE DART : la caisse (fileul F1) marque une
/// couverture « à vérifier » ; la marque, champ de la couverture, passe par le pont ; le poste de l'Assurance (fileul F2) écrit LUI-MÊME sa notification (la collection
/// `notifications` ne voyage pas), une seule, sans nom, rejouable, pour les rôles qui modifient « Assurés et cartes » ; la confirmation la fait retomber.
final donnees = DonneesNavigation.depuisDossier();
const collections = ['rbac', 'modulesActifs', 'audit', 'rolesBase', 'utilisateurs', 'patients', 'couverturesAssurance', 'notifications'];
Magasin poste() => Magasin.depuisDossier(collections);

void main() {
  test('une couverture marquée à la caisse arrive par le pont ; la notification apparaît sur le poste de l’Assurance, une seule, sans nom ; la confirmation l’éteint', () async {
    const port = 19793;
    final d = Directory.systemTemp.createTempSync('cartes-a-verifier');
    addTearDown(() => supprimerTemp(d));
    final mere = await Mere.creer(ConfigMere(port: port, dbChemin: '${d.path}/mere.db', admin: 'secret-test', dossierSauvegardes: '${d.path}/sauv'));
    await mere.demarrer();
    addTearDown(() async {
      try {
        await mere.arreter();
      } catch (_) {}
    });
    final console = ClientMere(base: Uri.parse('http://127.0.0.1:$port'), secretAdmin: 'secret-test');
    final jour = DateTime(2026, 12, 10);
    final mm = poste(), caisse = poste(), assurance = poste();
    for (final m in [mm, caisse, assurance]) {
      m.horloge = () => jour;
    }
    final moteur1 = MoteurFileul.creer(dbChemin: '${d.path}/F1.db', mere: 'http://127.0.0.1:1', nom: 'F1');
    final moteur2 = MoteurFileul.creer(dbChemin: '${d.path}/F2.db', mere: 'http://127.0.0.1:1', nom: 'F2');
    TransportFileul tf(MoteurFileul m) => TransportFileul(lire: m.liste, ecrireFiche: (c, f, {required existe, required champs}) => m.ecrire(c, f, existe: existe, champs: champs), restaurerFiche: m.restaurer);
    const cols = {'couverturesAssurance', 'patients'};
    final pm = PontActivite(mm, TransportMereLocale(port: port, admin: 'secret-test'), etiquette: 'M', collections: cols);
    final p1 = PontActivite(caisse, tf(moteur1), etiquette: 'F1', collections: cols);
    final p2 = PontActivite(assurance, tf(moteur2), etiquette: 'F2', collections: cols);
    Future<void> tour() async {
      await p1.cycle();
      await p2.cycle();
      await pm.cycle();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await p1.cycle();
      await p2.cycle();
    }

    Future<void> converger(bool Function() fini, String quoi) async {
      final fin = DateTime.now().add(const Duration(seconds: 60));
      while (!fini()) {
        await tour();
        if (DateTime.now().isAfter(fin)) fail('$quoi : pas de convergence. erreurs ${pm.erreur.value} ${p1.erreur.value} ${p2.erreur.value}');
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    }

    for (final (nom, moteur) in [('F1', moteur1), ('F2', moteur2)]) {
      final code = await console.codeAppareil(nom).timeout(const Duration(seconds: 20));
      await moteur.rattacher('http://127.0.0.1:$port', code).timeout(const Duration(seconds: 20));
      moteur.demarrer();
    }

    // LA CAISSE (F1) ajoute une couverture et la marque « à vérifier » (la marque est un champ de la couverture).
    final pat = caisse.collection('patients').actives.firstWhere((p) => p['externe'] != true && '${p['assureur'] ?? ''}'.isEmpty);
    caisse.collection('couverturesAssurance').inserer({
      'statut': 'actif', 'patientId': pat['id'], 'patientCode': pat['code'], 'patient': '${pat['nom']} ${pat['prenom']}', 'assureur': 'ESSAI', 'numeroPolice': 'POL-ESSAI',
      'carteExpiration': '2027-12-31', 'debut': '2026-12-10', 'fin': null,
      ...assMarqueAVerifier(par: 'Caissier', le: jour.toIso8601String(), quoi: 'ajoutee'),
    }, prefixe: 'COV');
    expect(assNombreCartesAVerifier(assurance.collection('couverturesAssurance').toutes), 0, reason: 'pas encore arrivée');
    await converger(() => assNombreCartesAVerifier(assurance.collection('couverturesAssurance').toutes) == 1, 'la couverture marquée arrive au poste de l’Assurance');

    // LE POSTE DE L'ASSURANCE écrit SA notification : une seule, sans nom ; un second passage ne fait rien.
    final alerte = AlerteCartesAVerifier.de(assurance)..horloge = () => jour;
    expect(alerte.verifier(), 'inserer');
    expect(alerte.verifier(), 'rien', reason: 'rejouable, sans doublon');
    final notifs = [for (final n in assurance.collection('notifications').actives) if (n['type'] == typeNotifCartesAVerifier) n];
    expect(notifs, hasLength(1));
    expect(notifs.single['libelle'], '1 carte d’assurance à vérifier');
    expect(notifRefusNominative(notifs.single, notifNomsDe(pat)), isNull, reason: 'F5 : aucun nom');

    // Les DESTINATAIRES : les rôles qui modifient « Assurés et cartes » (la matrice), et eux seuls.
    final roles = [for (final r in donnees.matrice.rolesBruts) '${r['id']}'];
    final avec = roles.where((r) => !donnees.matrice.estArchive(r) && donnees.matrice.droit(r, ecranAssuresCartes).editer).toList();
    final sans = roles.where((r) => !donnees.matrice.droit(r, ecranAssuresCartes).editer && !donnees.matrice.estArchive(r)).toList();
    expect(avec, isNotEmpty);
    bool voit(String role) => CentreNotifications(magasin: assurance, donnees: () => donnees, role: () => role, horloge: () => jour)
        .collecter()
        .any((n) => n.titre == '1 carte d’assurance à vérifier');
    expect(voit(avec.first), isTrue, reason: avec.first);
    if (sans.isNotEmpty) expect(voit(sans.first), isFalse, reason: sans.first);

    // LA CONFIRMATION (sur le poste de l'Assurance) fait tomber la marque ; la notification s'éteint.
    final cov = assurance.collection('couverturesAssurance').actives.firstWhere((c) => c['aVerifier'] == true);
    assurance.collection('couverturesAssurance').mettreAJour(cov['id'], assConfirmationCarte(par: 'Assurance', le: jour.toIso8601String()));
    expect(alerte.verifier(), 'eteindre');
    expect([for (final n in assurance.collection('notifications').actives) if (n['type'] == typeNotifCartesAVerifier && n['lue'] != true) n], isEmpty);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
