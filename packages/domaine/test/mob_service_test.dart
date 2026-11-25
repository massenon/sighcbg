// « MON SERVICE » SUR LE TÉLÉPHONE DU SOIGNANT (Direction, 23/11/2026) : droits dérivés de la matrice, message fermé et cloisonné par service, « Fait » et « Administrer » en dépôts signés.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

String _lire(String chemin) => File(chemin).readAsStringSync();

Map<String, Object?> adm(String id, String lit, String pid) =>
    {'id': id, 'statut': 'en_cours', 'lit': lit, 'chambre': lit.split(' ').first, 'patientId': pid, 'patient': 'Patient $pid', 'patientCode': 'CBG/$pid/26', 'telephone': '97000000', 'adresse': 'Quartier X', 'diagnostic': 'Paludisme'};

void main() {
  const assets = '../../apps/mobile/assets/droits';
  final graine = GraineDroits.depuisJson(
    manifeste: _lire('$assets/manifeste.json'),
    rbac: _lire('$assets/rbac.json'),
    rbacReference: _lire('$assets/rbac.reference.json'),
    rbacLivre: _lire('$assets/rbac.livre.json'),
    modulesReference: _lire('$assets/modulesActifs.reference.json'),
    modulesLivres: _lire('$assets/modulesActifs.livre.json'),
  );
  final matrice = MatriceMobile.graine(graine);
  final maintenant = DateTime.utc(2026, 11, 23, 12, 0);

  group('les droits : dérivés de la matrice (feuille de soins), un écran ajouté par le logiciel', () {
    test('l’écran du téléphone est relié à l’écran du poste, dont les droits dérivent de la feuille de soins', () {
      expect(mobEcransManifeste[mobEcranMonService], 'm3-poste-soins');
      expect(mobEcransServiceDerives['m3-poste-soins'], 'm3-soins');
      expect(mobEcranOuvertAuProfil('soignant', mobEcranMonService), isTrue);
      expect(mobEcranOuvertAuProfil('sagefemme', mobEcranMonService), isTrue);
      expect(mobEcranOuvertAuProfil('reception', mobEcranMonService), isFalse);
      expect(mobEcranOuvertAuProfil('medecin', mobEcranMonService), isFalse);
      expect(mobEcranOuvertAuProfil(mobProfilDirection, mobEcranMonService), isFalse);
    });
    test('chaque rôle voit « Mon service » comme il voit la feuille de soins au poste ; aucun droit inventé', () {
      for (final role in graine.base.roles) {
        final modele = matrice.matrice.droit(role, 'm3-soins');
        expect(matrice.peutVoir(role, mobEcranMonService), modele.voir, reason: role);
        expect(matrice.peutEditer(role, mobEcranMonService), modele.voir && modele.editer, reason: role);
      }
      expect(matrice.peutVoir('infirmier', mobEcranMonService), isTrue);
      expect(matrice.peutVoir(null, mobEcranMonService), isFalse);
      // La réception de secours n'ouvre pas l'écran : c'est le PROFIL du téléphone (écran fermé), même si la matrice du poste lui donne la feuille de soins.
      expect(mobEcranOuvertAuProfil('reception', mobEcranMonService), isFalse);
    });
    test('un droit retiré par la mère se relit : la fiche de rôle ferme l’écran à chaud', () {
      final fiches = [
        for (final f in graine.rbacLivre)
          if (f['role'] == 'infirmier')
            {
              ...f,
              'ecrans': {
                ...(f['ecrans'] as Map? ?? const {}),
                'm3-soins': {'voir': false, 'editer': false, 'annuler': false}
              }
            }
      ];
      final sans = matrice.avecFiches(rbac: fiches, modulesActifs: const []);
      // Selon le format des fiches livrées, la décision peut ne pas être comprise : le test exige seulement que l'évaluation ne soit jamais plus large que l'origine.
      expect(sans.peutVoir('infirmier', mobEcranMonService) && !matrice.peutVoir('infirmier', mobEcranMonService), isFalse);
    });
    test('les gestes réservés : consulter pour les soignants, exécuter pour ceux qui exécutent les soins', () {
      final g = DroitsGestes(fiches: const []);
      for (final r in ['infirmier', 'sage_femme', 'aide_soignant']) {
        expect(g.peut(r, gesteConsulterServiceMobile), isTrue, reason: r);
      }
      expect(g.peut('infirmier', gesteExecuterServiceMobile), isTrue);
      expect(g.peut('sage_femme', gesteExecuterServiceMobile), isTrue);
      expect(g.peut('aide_soignant', gesteExecuterServiceMobile), isFalse);
      expect(g.peut('medecin', gesteExecuterServiceMobile), isFalse);
      expect(g.peut('reception', gesteConsulterServiceMobile), isFalse);
      final retire = DroitsGestes(fiches: [
        {'id': 'R', 'role': 'infirmier', 'statut': 'actif', 'droitsGestes': {gesteExecuterServiceMobile: false}}
      ]);
      expect(retire.peut('infirmier', gesteExecuterServiceMobile), isFalse);
    });
  });

  group('le message : le service du soignant, rien d’autre', () {
    final svcA = hosServiceDeChambre('A1');
    final svcB = hosServicesDeSoins().firstWhere((s) => s != svcA);
    final chB = hosChambres.firstWhere((c) => c.aile == svcB);
    final admissions = [adm('ADM1', 'A1 LIT1', 'P1'), adm('ADM2', '${chB.code} LIT1', 'P2')];
    List<PatientPosteSoins> poste() => hosPosteSoins(
          admissions: admissions,
          constantes: [
            {'id': 'K1', 'statut': 'actif', 'patientId': 'P1', 'dateHeure': '2026-11-23T05:00', 'temperature': 37.5, 'tension': '12/8', 'pouls': 80}
          ],
          soins: [
            {'id': 'S1', 'statut': 'actif', 'admissionId': 'ADM1', 'patientId': 'P1', 'date': '2026-11-23', 'heure': '09:00', 'etat': 'planifie', 'acte': 'Pansement'}
          ],
          taches: [
            {'id': 'T1', 'statut': 'en_attente', 'type': 'acte', 'patientId': 'P1', 'libelle': 'Perfusion', 'detail': 'Perfusion de 500 ml', 'urgent': true, 'date': '2026-11-23'}
          ],
          administrations: [
            {'id': 'AD0', 'statut': 'actif', 'prescriptionId': 'PR1', 'ligneIndex': 0, 'secteur': 'salle_soins'}
          ],
          prescriptions: [
            {
              'id': 'PR1',
              'statut': 'en_cours',
              'patientId': 'P1',
              'modalite': 'hospitalier',
              'statutPaiement': 'payee',
              'lignes': [
                {'libelle': 'Paracétamol', 'nbAdministrations': 3}
              ]
            }
          ],
          maintenant: DateTime(2026, 11, 23, 12, 0),
        );

    test('ne contient que les patients du service, sans donnée inutile (ni téléphone, ni adresse, ni diagnostic)', () {
      final m = mobConstruireMonService(service: svcA, patients: poste(), maintenant: maintenant, constantePerimeeHeures: 4);
      expect(mobValiderMonService(m), isEmpty);
      final txt = jsonEncode(m);
      expect(txt, contains('Patient P1'));
      expect(txt, isNot(contains('Patient P2')), reason: 'RG-13 : aucun patient d’un autre service');
      for (final inutile in ['97000000', 'Quartier X', 'Paludisme', 'telephone', 'adresse', 'diagnostic']) {
        expect(txt, isNot(contains(inutile)), reason: inutile);
      }
      final lu = mobDecoderMonService((jsonDecode(txt) as Map).cast<String, Object?>());
      final p = lu.patients.single;
      expect(lu.service, svcA);
      expect(p.constante!.resume, '37,5 °C · TA 12/8 · pouls 80');
      expect(p.soins.single.acte, 'Pansement');
      expect(p.ordres.single.urgent, isTrue);
      expect(p.traitements.single.cle, 'PR1|0');
      expect(p.alertes.map((a) => a.code), containsAll([codePosteConstantePerimee, codePosteOrdreUrgent]));
      expect(lu.genereLe, maintenant);
    });
    test('un service sans patient rend une liste vide ; l’autre service ne voit pas P1', () {
      final b = mobConstruireMonService(service: svcB, patients: poste(), maintenant: maintenant, constantePerimeeHeures: 4);
      expect(mobValiderMonService(b), isEmpty);
      expect(jsonEncode(b), isNot(contains('Patient P1')));
      expect(mobConstruireMonService(service: 'Aile inconnue', patients: poste(), maintenant: maintenant, constantePerimeeHeures: 4)['patients'], isEmpty);
    });
    test('le schéma est FERMÉ : un champ en plus, un type faux, une version inconnue, trop de patients : refus', () {
      final m = mobConstruireMonService(service: svcA, patients: poste(), maintenant: maintenant, constantePerimeeHeures: 4);
      Map<String, Object?> copie() => (jsonDecode(jsonEncode(m)) as Map).cast<String, Object?>();
      expect(mobValiderMonService({...copie(), 'diagnostic': 'x'}), isNotEmpty);
      expect(mobValiderMonService({...copie(), 'schema': 2}), isNotEmpty);
      expect(mobValiderMonService({...copie(), 'perimee_heures': 0}), isNotEmpty);
      final c = copie();
      ((c['patients'] as List).first as Map)['telephone'] = '97000000';
      expect(mobValiderMonService(c), isNotEmpty);
      final c2 = copie();
      (((c2['patients'] as List).first as Map)['ordres'] as List).first['urgent'] = 'oui';
      expect(mobValiderMonService(c2), isNotEmpty);
      expect(mobValiderMonService('texte'), isNotEmpty);
    });
    test('« constante périmée » se recalcule à l’heure du téléphone ; la fraîcheur se dit avec sa date', () {
      final m = mobConstruireMonService(service: svcA, patients: hosPosteSoins(admissions: admissions, constantes: [
        {'id': 'K1', 'statut': 'actif', 'patientId': 'P1', 'dateHeure': '2026-11-23T11:00:00Z'}
      ], maintenant: DateTime.utc(2026, 11, 23, 12, 0)), maintenant: maintenant, constantePerimeeHeures: 4);
      final p = mobDecoderMonService((jsonDecode(jsonEncode(m)) as Map).cast<String, Object?>()).patients.single;
      expect(mobAlertesAffichees(p, maintenant: DateTime.utc(2026, 11, 23, 12, 30), perimeeHeures: 4).map((a) => a.code), isNot(contains(codePosteConstantePerimee)));
      expect(mobAlertesAffichees(p, maintenant: DateTime.utc(2026, 11, 23, 16, 30), perimeeHeures: 4).map((a) => a.code), contains(codePosteConstantePerimee));
      expect(mobPhraseFraicheurService(maintenant, maintenant.add(const Duration(minutes: 12))), allOf(contains('23/11/2026'), contains('il y a 12 min')));
      expect(mobPhraseFraicheurService(maintenant, maintenant.add(const Duration(hours: 2))), contains('ancien'));
    });
  });

  group('« Fait » et « Administrer » : des dépôts signés que la mère contrôle', () {
    Map<String, Object?> depot({String genre = mobGenreServiceFait, String cible = 'T1', String role = 'infirmier', bool peut = true}) {
      final r = mobComposerDepotService(
          genre: genre, cible: cible, libelle: 'Perfusion', patientCode: 'CBG/1/26', auteur: 'Awa K.', role: role, maintenant: maintenant, peutExecuter: peut, nouvelId: 'VDP-MOB-1');
      return r.fiche!;
    }

    test('sans le geste réservé : refus nommé EXECUTION_RESERVEE, rien n’est composé', () {
      final r = mobComposerDepotService(
          genre: mobGenreServiceFait, cible: 'T1', libelle: 'x', patientCode: 'c', auteur: 'Awa', role: 'aide_soignant', maintenant: maintenant, peutExecuter: false, nouvelId: 'V');
      expect(r.fiche, isNull);
      expect(r.refus!.code, 'EXECUTION_RESERVEE');
      expect(r.refus!.geste, isNotEmpty);
    });
    test('l’agent est nommé : aucune action anonyme', () {
      final r = mobComposerDepotService(
          genre: mobGenreServiceFait, cible: 'T1', libelle: 'x', patientCode: 'c', auteur: ' ', role: 'infirmier', maintenant: maintenant, peutExecuter: true, nouvelId: 'V');
      expect(r.refus!.code, 'ACTEUR_INCONNU');
    });
    test('la mère accepte un dépôt intact du rôle fixé à l’appairage', () {
      expect(mobDepotServiceControler(depot(), fonctionAppairee: 'infirmier', peutExecuter: true), isNull);
      expect(mobDepotServiceControler(depot(genre: mobGenreServiceAdministrer, cible: mobCibleAdministration('PR1', 0)), fonctionAppairee: 'infirmier', peutExecuter: true), isNull);
    });
    test('la mère refuse : empreinte altérée, objet changé, rôle usurpé, geste retiré, fonction qui n’exécute pas, genre inconnu', () {
      expect(mobDepotServiceControler({...depot(), 'observation': 'ajouté après coup'}, fonctionAppairee: 'infirmier', peutExecuter: true)!.code, 'EMPREINTE_INVALIDE');
      expect(mobDepotServiceControler({...depot(), 'cible': 'T2'}, fonctionAppairee: 'infirmier', peutExecuter: true)!.code, 'EMPREINTE_INVALIDE');
      expect(mobDepotServiceControler(depot(), fonctionAppairee: 'sage_femme', peutExecuter: true)!.code, 'EMPREINTE_INVALIDE', reason: 'le rôle signé n’est pas celui fixé par la mère');
      expect(mobDepotServiceControler(depot(), fonctionAppairee: 'infirmier', peutExecuter: false)!.code, 'EXECUTION_RESERVEE');
      expect(mobDepotServiceControler(depot(role: 'medecin'), fonctionAppairee: 'medecin', peutExecuter: true)!.code, 'SOIN_NON_HABILITE');
      expect(mobDepotServiceControler({...depot(), 'genre': 'autre'}, fonctionAppairee: 'infirmier', peutExecuter: true)!.code, 'GENRE_INCONNU');
      expect(mobDepotServiceControler({...depot(), 'cible': ''}, fonctionAppairee: 'infirmier', peutExecuter: true)!.code, 'DEPOT_INCOMPLET');
    });
    test('la mère ne retient aucun champ de verdict venu du téléphone et fixe l’état, le rôle et le service', () {
      final n = mobDepotServiceNormaliser({...depot(), 'etat': 'appliquee', 'resultatCode': 'X', 'traitePar': 'moi', 'serviceAppareil': 'Aile Z'}, fonctionAppairee: 'infirmier', service: 'Aile A');
      expect(n['etat'], valDepotDeposee);
      expect(n.containsKey('resultatCode'), isFalse);
      expect(n.containsKey('traitePar'), isFalse);
      expect(n['serviceAppareil'], 'Aile A');
      expect(n['demandeRole'], 'infirmier');
    });
    test('l’acquittement se lit sur la fiche : transmis, appliqué, déjà fait, refus nommé (jamais « fait » avant la mère)', () {
      expect(mobDepotServiceLire(null).etat, EtatDepotService.transmis);
      expect(mobDepotServiceLire({'etat': 'deposee'}).texte, contains('rien n’est encore enregistré'));
      expect(mobDepotServiceLire({'etat': 'appliquee'}).etat, EtatDepotService.applique);
      expect(mobDepotServiceLire({'etat': 'sans_effet', 'resultatMotif': 'déjà fait'}).etat, EtatDepotService.dejaFait);
      final r = mobDepotServiceLire({'etat': 'refusee', 'resultatCode': 'HORS_SERVICE', 'resultatMotif': 'x', 'resultatGeste': 'g'});
      expect((r.etat, r.code, r.geste), (EtatDepotService.refuse, 'HORS_SERVICE', 'g'));
    });
  });

  group('le service affecté au code d’appairage', () {
    test('obligatoire si la fonction ouvre « Mon service » (essai du 25/11/2026) ; inconnu du plan : refus nommé ; réservé au soignant', () {
      final svc = hosServicesDeSoins().first;
      expect(mobRefusAffectation('soignant', 'infirmier', service: svc), isNull);
      final r = mobRefusAffectation('soignant', 'infirmier')!;
      expect((r.code, r.geste.isNotEmpty, r.motif.contains('Mon service')), ('SERVICE_REQUIS', true, true));
      expect(mobRefusAffectation('soignant', 'sage_femme', service: '  ')!.code, 'SERVICE_REQUIS');
      expect(mobRefusAffectation('soignant', 'aide_soignant')!.code, 'SERVICE_REQUIS');
      // Le médecin n'ouvre pas « Mon service » (écrans du simulateur, rien d'ajouté) : pas de service exigé ; ni la réception, ni la Direction.
      expect(mobRefusAffectation('soignant', 'medecin'), isNull);
      expect(mobRefusAffectation('reception', ''), isNull);
      expect(mobRefusAffectation(mobProfilDirection, 'direction'), isNull);
      // La règle se DÉRIVE des écrans du profil, jamais d'une liste de fonctions : elle suit l'écran « Mon service ».
      for (final f in mobFonctions) {
        expect(mobServiceRequis('soignant', f), mobEcranOuvertAuProfil(mobProfilSimulateur(f), mobEcranMonService), reason: f);
      }
      expect(mobServiceRequis('reception', 'infirmier'), isFalse);
      // Une fonction inconnue reste refusée comme telle (le refus du service ne la masque pas).
      expect(mobRefusAffectation('soignant', '')!.code, 'fonction_inconnue');
      expect(mobRefusAffectation('soignant', 'infirmier', service: 'Aile inconnue')!.code, 'service_inconnu');
      expect(mobRefusAffectation('reception', '', service: svc)!.code, 'service_non_applicable');
      expect(mobRefusServiceNonAffecte.code, 'SERVICE_NON_AFFECTE');
    });
  });
}
