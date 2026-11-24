import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show MrbLigneJournal, MrcValeur, smsStatutMotsInterdits;
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/modules/mere/mrb_source.dart';
import 'package:sigh_poste/modules/mere/mrd_reprise_poste.dart';
import 'package:sigh_poste/modules/mere/mra_source.dart';

import 'capture_manuel_test.dart' show anonymiser;
import 'mere_b_test.dart' as b;
import 'mere_c_test.dart' as c;
import 'mra_ecrans_test.dart' as a;

/// DONNÉES DE DÉMONSTRATION des captures du chapitre « Poste mère » (capture_manuel_mere_test.dart). Tout est FICTIF : la clinique Baguidi, des appareils
/// désignés par leur poste (Caisse, Réception, Laboratoire…), aucun nom de personne, des adresses d'exemple (.exemple.bj, réseau privé 192.168.x.x).
/// La mère ne tourne pas : ses lectures sont SIMULÉES ici (état, appareils, santé, sauvegardes, relais, SMS) ; les écrans, eux, sont ceux du logiciel.

/// L'horloge de la démonstration : l'instant du rendu (les écrans datent « il y a … » sur l'heure réelle, les contacts des appareils sont donc relatifs).
final DateTime maintenantDemo = _arrondi(DateTime.now());
DateTime _arrondi(DateTime d) => DateTime(d.year, d.month, d.day, d.hour, d.minute);
DateTime _il(Duration d) => maintenantDemo.subtract(d);
int _ms(Duration d) => _il(d).millisecondsSinceEpoch;

const String adresseRelaisDemo = 'sigh-baguidi.exemple.bj';

/// Le jeu de démonstration LIVRÉ avec le poste, rendu anonyme (aucun nom de personne réel).
Future<Magasin> jeuDemo(WidgetTester t) async =>
    anonymiser(Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu'), Magasin.collectionsDuJeu);

/// Les appareils de la clinique de démonstration : deux postes à jour, un poste en retard (silence de 5 h), un poste neuf jamais venu, un téléphone de garde,
/// un ancien poste révoqué.
List<Map<String, Object?>> appareilsDemo() => [
      {'uuid': '3f9c1e7a-5b2d-4c68-9a10-7d2e8b6f4a01', 'etiquette': 'Caisse principale', 'role': 'fileul', 'etat': 'actif', 'dernier_contact': _ms(const Duration(minutes: 2)), 'dernier_seq': 1238, 'derive_ms': 0},
      {'uuid': 'b7d20c44-91ae-4f3b-8c55-0e6a1d93f2b8', 'etiquette': 'Réception', 'role': 'fileul', 'etat': 'actif', 'dernier_contact': _ms(const Duration(minutes: 6)), 'dernier_seq': 1236, 'derive_ms': 0},
      {'uuid': '7c41d9e2-08fb-4a35-b6c7-52e1a09d3f74', 'etiquette': 'Laboratoire', 'role': 'fileul', 'etat': 'actif', 'dernier_contact': _ms(const Duration(hours: 5)), 'dernier_seq': 1190, 'derive_ms': 0},
      {'uuid': '1e8a5b30-d6c2-47f9-9b14-a3e07c58d2f6', 'etiquette': 'Pharmacie', 'role': 'fileul', 'etat': 'actif', 'dernier_contact': _ms(const Duration(minutes: 14)), 'dernier_seq': 1233, 'derive_ms': 1200},
      {'uuid': '9d2f60a8-3b71-4e05-8a9c-6f14b2e7c3d0', 'etiquette': 'Téléphone de garde', 'role': 'mobile', 'etat': 'actif', 'dernier_contact': _ms(const Duration(minutes: 40)), 'dernier_seq': 1201, 'derive_ms': 0, 'profil': 'soignant', 'fonction': 'infirmier'},
      {'uuid': '5a1e9d03-c2f7-4b6e-a8d4-39f0b7c15e62', 'etiquette': 'Ancien poste de la comptabilité', 'role': 'fileul', 'etat': 'revoque', 'dernier_contact': _ms(const Duration(days: 9)), 'dernier_seq': 3, 'derive_ms': 0},
    ];

Map<String, Object?> etatJson({bool enRetard = true}) => {
      'epoch': 3,
      'seq_max': 1240,
      'rep_seq': 1236,
      'conflits_ouverts': 2,
      'reinit_ouverte': false,
      'derives': [],
      'bloques': [],
      'alertes': [],
      'appareils': appareilsDemo(),
    };

List<Map<String, Object?>> controlesDemo() => [
      {'nom': 'Base de données', 'etat': 'ok', 'detail': 'PostgreSQL joignable (réponse en 4 ms).'},
      {'nom': 'Sauvegarde', 'etat': 'ok', 'detail': 'Dernière sauvegarde il y a 8,0 h.'},
      {'nom': 'Relais en ligne', 'etat': 'ok', 'detail': '4 opération(s) pas encore répliquées (chiffrées) vers le relais.'},
      {'nom': 'Postes', 'etat': 'attention', 'detail': 'Un poste sans contact depuis plus de 4 h : Laboratoire.'},
      {'nom': 'Conflits', 'etat': 'attention', 'detail': '2 conflit(s) ouvert(s) à trancher.'},
    ];

String _json(Object? o) => jsonEncode(o);

/// Le service de la mère tel que le poste le lit, simulé route par route (le vrai client HTTP, un faux réseau). [refus] : un refus nommé à renvoyer pour la route.
ClientMere clientDemo({Map<String, (int, String, String)> refus = const {}}) => ClientMere(
    base: Uri.parse('http://127.0.0.1:9000'),
    secretAdmin: 'secret-demo',
    client: MockClient((r) async {
      final chemin = r.url.path;
      final fautif = refus[chemin];
      if (fautif != null) return http.Response(_json({'code': fautif.$2, 'motif': fautif.$3}), fautif.$1, headers: {'content-type': 'application/json; charset=utf-8'});
      Object? corps = <String, Object?>{};
      switch (chemin) {
        case '/admin/etat':
          corps = etatJson();
        case '/admin/supervision':
          corps = {'etat': 'attention', 'depot': 'pg', 'controles': controlesDemo()};
        case '/admin/conflits':
          corps = [
            {'id': 7, 'collection': 'patients', 'fiche': 'PAT-00412', 'champ': 'telephone', 'a': _json('+229 01 00 00 01 21'), 'b': _json('+229 01 00 00 01 22'), 'etat': 'ouvert', 'appareil': '3f9c1e7a-5b2d-4c68-9a10-7d2e8b6f4a01'},
            {'id': 8, 'collection': 'patients', 'fiche': 'PAT-00977', 'champ': 'doublon_possible', 'a': _json('PAT-00412'), 'b': _json('PAT-00977'), 'etat': 'ouvert', 'appareil': 'b7d20c44-91ae-4f3b-8c55-0e6a1d93f2b8'},
            {'id': 6, 'collection': 'patients', 'fiche': 'PAT-00305', 'champ': 'adresse', 'a': _json('Quartier Zongo'), 'b': _json('Quartier Zongo, rue 12'), 'etat': 'tranche', 'decision': 'b', 'appareil': '7c41d9e2-08fb-4a35-b6c7-52e1a09d3f74'},
          ];
        case '/admin/code':
          final corpsReq = jsonDecode(r.body) as Map;
          corps = {
            'code': corpsReq['reprise'] != null ? 'ZQ7K3M9P' : 'K7M2Q9XP',
            'expire': maintenantDemo.add(const Duration(seconds: 900)).millisecondsSinceEpoch,
            'validite_s': 900
          };
        case '/admin/code-mobile':
          corps = {'code': 'T4W8N2RD', 'cle': 'cle-de-clinique-affichee-dans-le-qr', 'expire': maintenantDemo.add(const Duration(seconds: 900)).millisecondsSinceEpoch, 'validite_s': 900};
        case '/admin/sauvegarder':
          corps = {'fichier': '/srv/sigh/sauvegardes/manuelle-1000.enc'};
        default:
          corps = <String, Object?>{};
      }
      return http.Response(_json(corps), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    }));

/// La mère simulée du lot (b) : sauvegardes datées, échanges avec le relais, passerelle SMS (numéros MASQUÉS, aucun texte), indicateurs publiés, satisfaction.
class MereDemoB extends b.Faux {
  MereDemoB() {
    etatV = b.unEtat(
        seqMax: 1240,
        repSeq: 1236,
        appareils: [
          for (final x in appareilsDemo())
            MrbAppareil(uuid: '${x['uuid']}', etiquette: '${x['etiquette']}', role: '${x['role']}', etat: '${x['etat']}'),
        ]);
    santeV = MrbSante(etat: 'attention', depot: 'pg', controles: [
      MrbControle(nom: 'Sauvegarde', etat: 'ok', detail: 'Dernière sauvegarde il y a 8,0 h.', valeur: _ms(const Duration(hours: 8))),
      MrbControle(nom: 'Relais en ligne', etat: 'ok', detail: '4 opération(s) pas encore répliquées (chiffrées) vers le relais.', valeur: 4),
    ]);
    catalogue = [
      MrbSauvegarde(date: _il(const Duration(hours: 8)), nature: 'Quotidienne', tailleOctets: 6 * 1024 * 1024 + 300 * 1024, verification: 'Vérifiée'),
      MrbSauvegarde(date: _il(const Duration(hours: 32)), nature: 'Quotidienne', tailleOctets: 6 * 1024 * 1024, verification: 'Vérifiée'),
      MrbSauvegarde(date: _il(const Duration(hours: 51)), nature: 'Manuelle', tailleOctets: 5 * 1024 * 1024 + 900 * 1024),
      MrbSauvegarde(date: _il(const Duration(hours: 56)), nature: 'Quotidienne', tailleOctets: 5 * 1024 * 1024 + 700 * 1024),
      MrbSauvegarde(date: _il(const Duration(days: 7, hours: 8)), nature: 'Hebdomadaire', tailleOctets: 5 * 1024 * 1024 + 100 * 1024, verification: 'Vérifiée'),
    ];
    empreinte = '3fa91c07';
    cree = _il(const Duration(days: 14));
    battement = _il(const Duration(seconds: 40));
    verifOk = true;
    validiteCodeSecondes = 900;
    echangesV = [
      MrbEchangeRelais(quand: _il(const Duration(minutes: 1)), sens: 'dépôt', contenu: 'enveloppe de journal rang 1236, 2 048 octets chiffrés', resultat: 'Accepté'),
      MrbEchangeRelais(quand: _il(const Duration(minutes: 3)), sens: 'dépôt', contenu: 'enveloppe de journal rang 1235, 1 024 octets chiffrés', resultat: 'Accepté'),
      MrbEchangeRelais(quand: _il(const Duration(minutes: 9)), sens: 'relève', contenu: '3 opérations du téléphone de garde (chiffrées)', resultat: 'Reçu'),
      MrbEchangeRelais(quand: _il(const Duration(hours: 1, minutes: 12)), sens: 'dépôt', contenu: 'enveloppe de journal rang 1229, 4 096 octets chiffrés', resultat: 'Accepté'),
    ];
    journalV = [
      MrbLigneJournal(quand: _ms(const Duration(minutes: 1)), niveau: 'info', source: 'synchronisation', message: 'Poste « Caisse principale » : 3 opérations reçues, séquence 1238.'),
      MrbLigneJournal(quand: _ms(const Duration(minutes: 6)), niveau: 'info', source: 'synchronisation', message: 'Poste « Réception » : 1 opération reçue, séquence 1236.'),
      MrbLigneJournal(quand: _ms(const Duration(minutes: 47)), niveau: 'attention', source: 'supervision', message: 'Le poste « Laboratoire » ne s’est pas manifesté depuis 4 h.'),
      MrbLigneJournal(quand: _ms(const Duration(hours: 2)), niveau: 'info', source: 'relais', message: 'Dépôt de l’enveloppe de journal rang 1229 : accepté.'),
      MrbLigneJournal(quand: _ms(const Duration(hours: 8)), niveau: 'info', source: 'sauvegarde', message: 'Sauvegarde quotidienne faite et chiffrée (6,3 Mo).'),
      MrbLigneJournal(quand: _ms(const Duration(days: 9)), niveau: 'alerte', source: 'administration', message: 'Appareil « Ancien poste de la comptabilité » révoqué par l’administrateur.'),
    ];
  }

  @override
  Future<MrbSms?> sms() async => MrbSms(
      actif: true,
      relaisConfigure: true,
      relais: const {'plafond_jour': 100, 'envoyes_aujourdhui': 12, 'en_attente': 1, 'pilote': 'twilio', 'validite_heures': 24},
      automatiques: {
        'reglages': {'rappel_rdv_actif': true, 'voeux_anniversaire_actif': false, 'heure': 9, 'delai_rappel_heures': 24},
        'dernier_jour': '${maintenantDemo.year}-${maintenantDemo.month.toString().padLeft(2, '0')}-${maintenantDemo.day.toString().padLeft(2, '0')}',
        'dernier_bilan': {'jour': '${maintenantDemo.year}-${maintenantDemo.month.toString().padLeft(2, '0')}-${maintenantDemo.day.toString().padLeft(2, '0')}', 'candidats': 5, 'deposes': {'rappel_rdv': 2, 'anniversaire': 1}, 'refus': {'SMS_CONSENTEMENT_ABSENT': 2}, 'plafondAtteint': false},
      },
      statutMotsInterdits: smsStatutMotsInterdits,
      journal: [
        {'id': 'sms-3', 'depose': _ms(const Duration(minutes: 4)), 'numero': '+229 01 •• •• •• 12', 'modele': 'Rappel de rendez-vous', 'longueur': 96, 'statut': 'en_attente', 'tentatives': 0, 'erreur': ''},
        {'id': 'sms-2', 'depose': _ms(const Duration(minutes: 35)), 'numero': '+229 01 •• •• •• 47', 'modele': 'Rappel de rendez-vous', 'longueur': 101, 'statut': 'envoye', 'tentatives': 1, 'erreur': ''},
        {'id': 'sms-1', 'depose': _ms(const Duration(hours: 2)), 'numero': '+229 01 •• •• •• 03', 'modele': 'Essai de la passerelle', 'longueur': 58, 'statut': 'envoye', 'tentatives': 1, 'erreur': ''},
      ]);

  @override
  Future<Map<String, Object?>?> etatSatisfaction() async => {
        'relais_configure': true,
        'kid': 'sat1-01',
        'liens_en_ligne': 1,
        'derniere_releve_ms': _ms(const Duration(minutes: 1)),
        'recues': 14,
        'illisibles': 0,
      };

  @override
  Future<MrbIndicateursClinique?> indicateursClinique() async => MrbIndicateursClinique(
      publier: true,
      intervalleS: 900,
      joursPeremption: 90,
      relaisConfigure: true,
      dernier: const {
        'schema': 1,
        'version_application': '1.0.0',
        'etat_jeu': 'demonstration',
        'patients': {'actifs': 120, 'nouveaux_mois': 7},
        'facturation_mois': {'factures_emises': 31, 'montant_facture': 1520000, 'montant_encaisse': 980000, 'reste_du': 540000},
      },
      envoyeLe: _il(const Duration(minutes: 7)),
      derniereTentative: _il(const Duration(minutes: 7)));
}

/// La plateforme locale (lot c) : service en marche sur le port 9000, une adresse du réseau local, la passerelle des étapes de mise en service.
class MereDemoC extends c.FauxMrc {
  MereDemoC() : super(etatV: _etatC(), santeV: Supervision(etat: 'attention', depot: 'pg', controles: [for (final x in controlesDemo()) Controle.depuis(x.cast<String, Object?>())])) {
    horloge = maintenantDemo;
    adresses = const ['192.168.1.10'];
    injoignables = {'192.168.1.41'};
    schema = const MrcValeur.de(1);
    constatsV = {'identite': true, 'administrateur': true, 'jeu_depart': null, 'activation': true, 'appairage': true};
  }

  static EtatMere _etatC() => EtatMere.depuis(etatJson());

  @override
  Future<ParametresPoste?> parametres() async =>
      ParametresPoste(uuidPoste: '0192f4a7-6b3e-7c10-9d58-2a4e1b7f8c03', mode: ModePoste.mere, nomPoste: 'Poste principal, bureau de la Direction', relais: 'https://$adresseRelaisDemo', activeDepuis: _il(const Duration(days: 14)));

  @override
  MrcValeur<String> adresseEcoute() => const MrcValeur.de('0.0.0.0 (tout le réseau local)');
  @override
  MrcValeur<int> port() => const MrcValeur.de(9000);
  @override
  MrcValeur<String> adresseAdmin() => const MrcValeur.de('http://127.0.0.1:9000');
}

/// « Reprise d'un poste » : trois fileuls (identifiants fictifs), un code d'exemple valable 15 minutes.
class RepriseDemo implements SourceReprise {
  @override
  Future<List<Appareil>> appareils() async => [for (final x in appareilsDemo().where((x) => x['role'] == 'fileul')) Appareil.depuis(x)];
  @override
  Future<CodeReprise> emettre({required String uuid, required String etiquette}) async =>
      CodeReprise(code: 'ZQ7K3M9P', expireMs: maintenantDemo.add(const Duration(seconds: 900)).millisecondsSinceEpoch, validiteSecondes: 900);
}

/// Une source de la console de la mère (lot a) qui porte des lectures de démonstration (opérations, plages, baux, lots, et les refus que le moteur n'expose pas). Elle
/// sert à montrer la mise en page de ces écrans ; avec le vrai service, plages, baux, journal et lots viennent des routes de la mère (24/11/2026), les refus restent « non disponible ».
class SourceMraSimulee extends a.SourceFauxMra {
  SourceMraSimulee() {
    etatMere = EtatMere.depuis(etatJson());
    sante = Supervision(etat: 'attention', depot: 'pg', controles: [for (final x in controlesDemo()) Controle.depuis(x.cast<String, Object?>())]);
    conflits = [
      Conflit(id: 7, collection: 'patients', fiche: 'PAT-00412', champ: 'telephone', a: '+229 01 00 00 01 21', b: '+229 01 00 00 01 22', etat: 'ouvert', appareil: '3f9c1e7a-5b2d-4c68-9a10-7d2e8b6f4a01'),
      Conflit(id: 8, collection: 'patients', fiche: 'PAT-00977', champ: 'doublon_possible', a: 'PAT-00412', b: 'PAT-00977', etat: 'ouvert', appareil: 'b7d20c44-91ae-4f3b-8c55-0e6a1d93f2b8'),
      Conflit(id: 6, collection: 'patients', fiche: 'PAT-00305', champ: 'adresse', a: 'Quartier Zongo', b: 'Quartier Zongo, rue 12', etat: 'tranche', decision: 'b', appareil: '7c41d9e2-08fb-4a35-b6c7-52e1a09d3f74'),
    ];
    refusListe = [
      RefusMra(
          appareil: 'Laboratoire',
          operation: 'Résultat d’analyse',
          code: 'STOCK_NEGATIF',
          motif: 'La sortie de 12 boîtes dépasserait le stock disponible (8).',
          geste: 'Corriger la quantité ou enregistrer d’abord la livraison.',
          quand: _il(const Duration(hours: 1))),
      RefusMra(
          appareil: 'Caisse principale',
          operation: 'Encaissement',
          code: 'FACTURE_DEJA_PAYEE',
          motif: 'Cette facture est déjà soldée.',
          geste: 'Vérifier le numéro de facture.',
          quand: _il(const Duration(hours: 3))),
    ];
    ops = [
      OperationMra(seq: 1240, quand: _il(const Duration(minutes: 1)), appareil: 'Caisse principale', type: 'création', collection: 'paiements', fiche: 'PAY-001874'),
      OperationMra(seq: 1239, quand: _il(const Duration(minutes: 2)), appareil: 'Réception', type: 'modification', collection: 'patients', fiche: 'PAT-00977'),
      OperationMra(seq: 1238, quand: _il(const Duration(minutes: 2)), appareil: 'Caisse principale', type: 'création', collection: 'factures', fiche: 'FAC-002210'),
      OperationMra(seq: 1237, quand: _il(const Duration(minutes: 6)), appareil: 'Pharmacie', type: 'création', collection: 'mouvementsStock', fiche: 'MVT-004501'),
    ];
    plagesBaux = PlagesBauxMra(plages: [
      PlageMra(appareil: 'Caisse principale', debut: 1000, fin: 1199, annee: 2026, utilises: 57),
      PlageMra(appareil: 'Réception', debut: 1200, fin: 1399, annee: 2026, utilises: 188),
      PlageMra(appareil: 'Laboratoire', debut: 1400, fin: 1599, annee: 2026, utilises: 200),
    ], baux: [
      BailMra(appareil: 'Pharmacie', article: 'Paracétamol 500 mg', restant: 120, stock: 900, reserve: 155, disponible: 745),
      BailMra(appareil: 'Pharmacie', article: 'Amoxicilline 500 mg', restant: 35, stock: 240, reserve: 35, disponible: 205),
    ]);
    lotsListe = [
      LotMra(appareil: 'Téléphone de garde', n: 4, dossiers: 8, depose: _il(const Duration(hours: 3)), expire: maintenantDemo.add(const Duration(hours: 45)), remis: true, saisiesRemontees: 5),
    ];
  }
}

const String secretMereDemo = 'secret-de-la-mere-de-demonstration-0123456789';
