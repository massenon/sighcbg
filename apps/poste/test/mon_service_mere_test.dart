import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/service_parametres.dart';
import 'package:sigh_poste/donnees/bloc_programmation_poste.dart';
import 'package:sigh_poste/donnees/execution_service_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/sync/service_mon_service_mere.dart';
import 'package:sigh_poste/sync/service_validations_deposees.dart';

/// Décisions de la Direction du 23/11/2026 côté poste : textes de consentement validés par le médecin responsable (geste réservé), consentement requis pour démarrer une intervention (sauf urgence),
/// « Mon service » sur les téléphones (vue par service établie par la mère, « Fait » et « Administrer » appliqués par les gestes existants, cloisonnement par service).
final aujourdhui = DateTime(2026, 11, 23, 10);
final svcA = d.hosServicesDeSoins().first;
final svcB = d.hosServicesDeSoins().firstWhere((s) => s != svcA);
final chA = d.hosChambres.firstWhere((c) => c.aile == svcA);
final chB = d.hosChambres.firstWhere((c) => c.aile == svcB);

Magasin magasin([Map<String, List<Fiche>> plus = const {}]) {
  final m = Magasin({
    'patients': [
      {'id': 'PAT1', 'statut': 'actif', 'code': 'CBG/1/26', 'nom': 'TIAMOU', 'prenom': 'Bodje'},
    ],
    'personnel': [
      {'id': 'm-010', 'statut': 'actif', 'nomComplet': 'Dr SURGEON Un', 'poste': 'Chirurgien'},
    ],
    'sallesBloc': [
      {'id': 'SAL1', 'statut': 'actif', 'code': 'B1', 'libelle': 'Bloc 1', 'ouvertureDebut': '08:00', 'ouvertureFin': '16:00'},
    ],
    'audit': const <Fiche>[],
    for (final e in plus.entries) e.key: [for (final f in e.value) {...f}],
  }, 'POSTE', {...(jsonDecode(File('test/fixtures/jeu_reference/referentiels.json').readAsStringSync()) as Map).cast<String, Object?>()});
  m.horloge = () => aujourdhui;
  return m;
}

Map<String, Object?> texte({String? validation}) => {'id': 'TCB1', 'statut': 'actif', 'code': 'CONS-GEN', 'version': 1, 'dateEffet': '2026-11-01', 'texte': 'Texte d’essai.', if (validation != null) 'validation': validation};

Fiche programmer(Magasin m) {
  final r = BlocProgrammationPoste.programmer(m, role: 'admin', saisie: {
    'patientCode': 'CBG/1/26',
    'acte': 'Hernie',
    'salleId': 'SAL1',
    'date': '2026-11-23',
    'heure': '09:00',
    'dureeMinutes': 60,
    'urgence': false,
    'equipe': [
      {'personnelId': 'm-010', 'poste': d.blocPosteOperateur}
    ],
  });
  expect(r.refus, isEmpty, reason: '${r.refus}');
  return r.fiche!;
}

void main() {
  test('une source, jamais deux : les droits de l’écran ajouté « Mon service » dérivent de la même feuille de soins au poste et sur le téléphone', () {
    expect(DonneesNavigation.ecransAjoutes[DonneesNavigation.ecranPosteSoins], d.mobEcransServiceDerives[DonneesNavigation.ecranPosteSoins]);
    expect(d.mobEcransService[d.mobEcranMonService], DonneesNavigation.ecranPosteSoins);
  });

  group('bloc : consentement requis, texte validé par le médecin responsable', () {
    test('démarrer sans consentement : CONSENTEMENT_REQUIS ; urgence : passe ; consentement signé : passe', () {
      final m = magasin({'textesConsentementBloc': [texte(validation: d.blocTexteValide)]});
      final i = programmer(m);
      final refus = BlocProgrammationPoste.changerEtat(m, i, d.blocEtatEnCours, role: 'admin')!;
      expect(refus.code, 'CONSENTEMENT_REQUIS');
      // Consentement signé (texte validé) : l'intervention démarre.
      expect(BlocProgrammationPoste.signer(m, i, role: 'chirurgien', signataire: 'Awa TIAMOU', qualite: d.blocQualitePatient).refus, isNull);
      // Spécification Hospitalisation & Bloc (08/12/2026) : il faut aussi une CPA apte et valable.
      m.collection('cpa').inserer({'statut': 'actif', 'interventionId': i['id'], 'patientId': i['patientId'], 'date': i['date'], 'conclusion': d.blocConclusionsCpa[0]});
      expect(BlocProgrammationPoste.changerEtat(m, m.collection(d.colInterventionsBloc).parId(i['id'])!, d.blocEtatEnCours, role: 'admin'), isNull);
      // Urgence : passe, sans consentement.
      final m2 = magasin();
      final u = programmer(m2);
      m2.collection(d.colInterventionsBloc).mettreAJour(u['id'], {'urgence': true});
      expect(BlocProgrammationPoste.changerEtat(m2, m2.collection(d.colInterventionsBloc).parId(u['id'])!, d.blocEtatEnCours, role: 'admin'), isNull);
    });

    test('un texte en brouillon ne peut pas être signé par un patient ; une fois validé par le médecin responsable, oui', () {
      final m = magasin({'textesConsentementBloc': [texte(validation: d.blocTexteBrouillon)]});
      final i = programmer(m);
      final r = BlocProgrammationPoste.signer(m, i, role: 'chirurgien', signataire: 'Awa TIAMOU', qualite: d.blocQualitePatient);
      expect(r.refus!.code, d.codeConsentementTexteNonValide);
      expect(BlocProgrammationPoste.texteEnVigueurNonValide(m, i), isTrue);
      // Le geste de validation est réservé : l'infirmier et le chirurgien sans fiche... le médecin responsable (Directeur Médical) d'origine.
      final brouillon = m.collection(d.colTextesConsentementBloc).parId('TCB1')!;
      expect(BlocProgrammationPoste.validerTexte(m, brouillon, role: 'infirmier')!.code, d.codeBlocGesteReserve);
      expect(BlocProgrammationPoste.validerTexte(m, brouillon, role: 'dm'), isNull);
      final v = m.collection(d.colTextesConsentementBloc).parId('TCB1')!;
      expect(v['validation'], d.blocTexteValide);
      expect(v['validePar'], isNotEmpty);
      expect(v['valideLe'], isNotEmpty);
      expect(v['valideEmpreinte'], hasLength(64));
      expect(BlocProgrammationPoste.validerTexte(m, v, role: 'dm')!.code, d.codeTexteDejaValide);
      expect(BlocProgrammationPoste.signer(m, i, role: 'chirurgien', signataire: 'Awa TIAMOU', qualite: d.blocQualitePatient).refus, isNull);
      // Un texte validé ne se réécrit pas (garde d'écriture, d'où qu'elle vienne).
      expect(() => m.collection(d.colTextesConsentementBloc).mettreAJour('TCB1', {'texte': 'autre'}), throwsA(isA<EcritureRefusee>()));
    });

    test('le geste retiré par la fiche de rôle : le médecin responsable ne valide plus', () {
      final m = magasin({
        'textesConsentementBloc': [texte(validation: d.blocTexteBrouillon)],
        'rbac': [
          {'id': 'R1', 'role': 'dm', 'statut': 'actif', 'droitsGestes': {d.gesteBlocValiderTexteConsentement: false}}
        ]
      });
      expect(BlocProgrammationPoste.validerTexte(m, m.collection(d.colTextesConsentementBloc).parId('TCB1')!, role: 'dm')!.code, d.codeBlocGesteReserve);
    });
  });

  group('« Mon service » côté mère', () {
    Magasin hopital() => magasin({
          'admissions': [
            {'id': 'ADM1', 'statut': 'en_cours', 'lit': '${chA.code} LIT1', 'chambre': chA.code, 'patientId': 'P1', 'patient': 'Patient A', 'patientCode': 'CBG/1/26'},
            {'id': 'ADM2', 'statut': 'en_cours', 'lit': '${chB.code} LIT1', 'chambre': chB.code, 'patientId': 'P2', 'patient': 'Patient B', 'patientCode': 'CBG/2/26'},
          ],
          'constantes': [
            {'id': 'K1', 'statut': 'actif', 'patientId': 'P1', 'dateHeure': '2026-11-23T04:00', 'temperature': 37.5},
          ],
          'taches': [
            {'id': 'T1', 'statut': 'en_attente', 'type': 'acte', 'patientId': 'P1', 'libelle': 'Perfusion', 'detail': 'Perfusion de 500 ml', 'date': '2026-11-23', 'ordonnanceId': 'O1'},
            {'id': 'T2', 'statut': 'en_attente', 'type': 'acte', 'patientId': 'P2', 'libelle': 'Pansement', 'detail': 'Pansement', 'date': '2026-11-23'},
          ],
          'ordonnances': [
            {'id': 'O1', 'statut': 'actif'}
          ],
          'prescriptions': [
            {
              'id': 'PR1',
              'reference': 'PRS-1',
              'statut': 'en_cours',
              'patientId': 'P1',
              'modalite': 'hospitalier',
              'statutPaiement': 'payee',
              'lignes': [
                {'libelle': 'Paracétamol', 'nbAdministrations': 3}
              ]
            },
          ],
          'administrations': [
            {'id': 'AD0', 'statut': 'actif', 'prescriptionId': 'PR1', 'ligneIndex': 0, 'secteur': 'salle_soins'}
          ],
          'soignants': [
            {'id': 'S1', 'statut': 'actif', 'nomComplet': 'Awa K.', 'poste': 'Infirmier', 'execute': true, 'secteurs': ['hospitalisation']}
          ],
        });

    test('la vue est établie PAR SERVICE : chaque service ne contient que ses patients ; le délai de péremption est le réglage (défaut 4 h)', () {
      final m = hopital();
      final s = ServiceMonServiceMere(magasin: m, envoyer: (_) async {}, maintenant: () => aujourdhui).composer();
      expect(d.mobValiderMonService(s[svcA]), isEmpty);
      expect(d.mobValiderMonService(s[svcB]), isEmpty);
      final a = jsonEncode(s[svcA]), b = jsonEncode(s[svcB]);
      expect(a, contains('Patient A'));
      expect(a, isNot(contains('Patient B')));
      expect(b, contains('Patient B'));
      expect(b, isNot(contains('Patient A')));
      expect((s[svcA] as Map)['perimee_heures'], 4);
      expect(a, contains('CONSTANTE_PERIMEE'), reason: 'relevée à 04:00, il est 10:00 : plus de 4 h');
    });

    test('un réglage de clinique daté change le délai : 24 h, la constante n\'est plus périmée', () {
      final m = hopital();
      final p = serviceParametres(m, auteur: () => 'Poste mère', horloge: () => aujourdhui)..semerDefauts();
      final r = p.regler(d.cleConstantePerimeeHeures, 24, '2026-11-01', motif: 'Décision de la Direction');
      expect(r.ok, isTrue, reason: '${r.refus}');
      final s = ServiceMonServiceMere(magasin: m, envoyer: (_) async {}, maintenant: () => aujourdhui).composer();
      expect(d.mobValiderMonService(s[svcA]), isEmpty);
      expect((s[svcA] as Map)['perimee_heures'], 24);
      expect(jsonEncode(s[svcA]), isNot(contains('CONSTANTE_PERIMEE')), reason: 'relevée il y a 6 h, délai réglé à 24 h');
    });

    test('passer remet les vues à la mère', () async {
      final recues = <Map<String, Object?>>[];
      await ServiceMonServiceMere(magasin: hopital(), envoyer: (x) async => recues.add(x), maintenant: () => aujourdhui).passer();
      expect(recues.single.keys, containsAll([svcA, svcB]));
    });

    Fiche depot(String genre, String cible, {String role = 'infirmier', String service = '', String auteur = 'Awa K.'}) {
      final f = d.mobComposerDepotService(
              genre: genre, cible: cible, libelle: 'x', patientCode: 'CBG/1/26', auteur: auteur, role: role, maintenant: aujourdhui.toUtc(), peutExecuter: true, nouvelId: 'VDP-1')
          .fiche!;
      return d.mobDepotServiceNormaliser(f, fonctionAppairee: role, service: service.isEmpty ? svcA : service);
    }

    d.DroitsGestes gestes([List<Map<String, Object?>> fiches = const []]) => d.DroitsGestes(fiches: fiches);

    test('« Fait » : appliqué sous le nom de l\'agent ; rejoué, sans effet ; l\'ordre d\'un autre service : HORS_SERVICE', () {
      final m = hopital();
      final r = ExecutionServicePoste.appliquer(m, depot(d.mobGenreServiceFait, 'T1'), gestes: gestes(), maintenant: aujourdhui);
      expect(r.etat, d.valDepotAppliquee, reason: '${r.code} ${r.motif}');
      final t = m.collection('taches').parId('T1')!;
      expect((t['statut'], t['faitPar']), ('fait', 'Awa K.'));
      expect(m.collection('ordonnances').parId('O1')!['actesFaitsPar'], 'Awa K.');
      expect(ExecutionServicePoste.appliquer(m, depot(d.mobGenreServiceFait, 'T1'), gestes: gestes(), maintenant: aujourdhui).etat, d.valDepotSansEffet);
      final hors = ExecutionServicePoste.appliquer(m, depot(d.mobGenreServiceFait, 'T2'), gestes: gestes(), maintenant: aujourdhui);
      expect((hors.etat, hors.code), (d.valDepotRefusee, 'HORS_SERVICE'));
      expect(m.collection('taches').parId('T2')!['statut'], 'en_attente', reason: 'rien n\'est écrit');
      expect(ExecutionServicePoste.appliquer(m, depot(d.mobGenreServiceFait, 'T9'), gestes: gestes(), maintenant: aujourdhui).code, 'SOIN_INTROUVABLE');
    });

    test('« Administrer » : passage 2 dû à l\'hospitalisation, attribué à l\'infirmier nommé ; exécutant inconnu et geste retiré : refus nommés', () {
      final m = hopital();
      final inconnu = ExecutionServicePoste.appliquer(m, depot(d.mobGenreServiceAdministrer, 'PR1|0', auteur: 'Inconnu Z.'), gestes: gestes(), maintenant: aujourdhui);
      expect(inconnu.code, 'EXECUTANT_INCONNU');
      final retire = ExecutionServicePoste.appliquer(m, depot(d.mobGenreServiceAdministrer, 'PR1|0'),
          gestes: gestes([
            {'id': 'R', 'role': 'infirmier', 'statut': 'actif', 'droitsGestes': {d.gesteExecuterServiceMobile: false}}
          ]),
          maintenant: aujourdhui);
      expect(retire.code, 'EXECUTION_RESERVEE');
      expect(m.collection('administrations').actives, hasLength(1), reason: 'rien n\'est écrit sur un refus');
      final ok = ExecutionServicePoste.appliquer(m, depot(d.mobGenreServiceAdministrer, 'PR1|0'), gestes: gestes(), maintenant: aujourdhui);
      expect(ok.etat, d.valDepotAppliquee, reason: '${ok.code} ${ok.motif}');
      final adm = m.collection('administrations').actives;
      expect(adm, hasLength(2));
      final nouvelle = adm.firstWhere((a) => a['id'] != 'AD0');
      expect(nouvelle['prescriptionId'], 'PR1');
      expect(nouvelle['secteur'], 'hospitalisation');
    });

    test('téléphone ATTRIBUÉ (24/11/2026) : l\'exécutant est le soignant du compte attribué, le nom saisi ne compte plus ; sans rattachement : AGENT_NON_RATTACHE, jamais EXECUTANT_INCONNU', () {
      final m = hopital();
      m.collection('personnel').ajouterSansJournal({'id': 'PER-INF', 'statut': 'actif', 'nomComplet': 'Awa K.'});
      m.collection('soignants').mettreAJour('S1', {'personnelId': 'PER-INF'});
      m.collection('utilisateurs').ajouterSansJournal({'id': 'USR-INF', 'identifiant': 'awa.k', 'nomComplet': 'Awa K.', 'role': 'infirmier', 'statut': 'actif', 'employeId': 'PER-INF'});
      m.collection('utilisateurs').ajouterSansJournal({'id': 'USR-SANS', 'identifiant': 'sans', 'nomComplet': 'Sans Dossier', 'role': 'infirmier', 'statut': 'actif'});
      Fiche attribue(String compte) => {...depot(d.mobGenreServiceAdministrer, 'PR1|0', auteur: 'Nom saisi au hasard'), d.mobChampUtilisateurAppareil: compte};
      final sans = ExecutionServicePoste.appliquer(m, attribue('USR-SANS'), gestes: gestes(), maintenant: aujourdhui);
      expect(sans.code, 'AGENT_NON_RATTACHE');
      final ok = ExecutionServicePoste.appliquer(m, attribue('USR-INF'), gestes: gestes(), maintenant: aujourdhui);
      expect(ok.etat, d.valDepotAppliquee, reason: '${ok.code} ${ok.motif}');
      final nouvelle = m.collection('administrations').actives.firstWhere((a) => a['id'] != 'AD0');
      expect(nouvelle['executantId'], 'S1');
      final fait = ExecutionServicePoste.appliquer(m, {...depot(d.mobGenreServiceFait, 'T1', auteur: 'Nom saisi au hasard'), d.mobChampUtilisateurAppareil: 'USR-INF'}, gestes: gestes(), maintenant: aujourdhui);
      expect(fait.etat, d.valDepotAppliquee);
      expect(m.collection('taches').parId('T1')!['faitPar'], 'Awa K.', reason: 'le geste est fait au nom de l\'utilisateur attribué');
    });

    test('le dépôt d\'un téléphone d\'un autre service est refusé : HORS_SERVICE (cloisonnement RG-13)', () {
      final m = hopital();
      final r = ExecutionServicePoste.appliquer(m, depot(d.mobGenreServiceAdministrer, 'PR1|0', service: svcB), gestes: gestes(), maintenant: aujourdhui);
      expect((r.etat, r.code), (d.valDepotRefusee, 'HORS_SERVICE'));
    });

    test('la mère applique le dépôt et écrit le verdict sur la MÊME fiche (qui revient au téléphone)', () {
      final m = hopital();
      final f = depot(d.mobGenreServiceFait, 'T1');
      m.collection('validationsDeposees').inserer({...f, 'statut': 'actif'}, prefixe: 'VDP');
      final n = ServiceValidationsDeposees.de(m).traiter();
      expect(n, 1);
      final v = m.collection('validationsDeposees').toutes.single;
      expect(v['etat'], d.valDepotAppliquee);
      expect(v['traitePar'], isNotEmpty);
      expect(m.collection('taches').parId('T1')!['statut'], 'fait');
      // Un refus s'écrit nommé sur la fiche.
      final g = depot(d.mobGenreServiceFait, 'T2');
      m.collection('validationsDeposees').inserer({...g, 'id': 'VDP-2', 'statut': 'actif'}, prefixe: 'VDP');
      ServiceValidationsDeposees.de(m).traiter();
      final refuse = m.collection('validationsDeposees').toutes.firstWhere((x) => x['cible'] == 'T2');
      expect((refuse['etat'], refuse['resultatCode']), (d.valDepotRefusee, 'HORS_SERVICE'));
      expect(refuse['resultatGeste'], isNotEmpty);
    });
  });
}
