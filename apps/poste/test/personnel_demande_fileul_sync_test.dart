import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/matrice_vive.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/sync/configuration_sync.dart';
import 'package:sigh_poste/sync/moteur_fileul.dart';
import 'package:sigh_poste/sync/pont_activite.dart';
import 'package:sigh_poste/sync/service_demandes_import.dart';
import 'package:sigh_sync/sigh_sync.dart';

import 'aide_comptes.dart';
import 'aide_nettoyage.dart';

/// P 4 (Direction, 23/11/2026, « validations une à une ») : LE PERSONNEL VOYAGE dans la demande d'un fileul, de bout en bout (vraie mère, vrai moteur de fileul, vrais ponts), SEULEMENT si
/// l'AUTEUR détient le droit paie : jugé par le fileul avant toute écriture, RELU par la mère avant d'appliquer ; refus nommés, rien d'écrit sinon ; le journal d'audit ne porte aucun montant.
typedef M = Map<String, Object?>;

final donnees = DonneesNavigation.depuisDossier();
const collections = ['rbac', 'modulesActifs', 'audit', 'rolesBase', 'utilisateurs', 'personnel', 'planning', 'notifications'];
Magasin poste() => Magasin.depuisDossier(collections);

const salaire = 1234567;

List<List<Object?>> fichier(JeuImport j, ProfilImport profil, List<String> matricules) {
  final cols = j.colonnesPour(profil.aLeDroitPaie ? {...j.colonnesReservees} : const {});
  return [
    [for (final c in cols) c.label],
    for (final m in matricules)
      [
        for (final c in cols)
          switch (c.cle) {
            'matricule' => m,
            'nom' => 'FICTIF$m',
            'prenom' => 'Alpha',
            'salaireBase' => salaire,
            _ => c.exemple ?? '',
          }
      ],
  ];
}

AnalyseImport verifier(Magasin m, List<String> matricules, ProfilImport profil) {
  final a = analyserLignes(jeuPersonnel, fichier(jeuPersonnel, profil, matricules), 'personnel.xlsx',
      PortImportMemoire({'personnel': m.collection('personnel').toutes}, profilFixe: profil, utilisateurFixe: 'AUTEUR'),
      options: OptionsImport(colonnesAccordees: profil.aLeDroitPaie ? {...jeuPersonnel.colonnesReservees} : const {}));
  expect(a.accepte, isTrue, reason: '${[for (final p in a.problemes) '${p.code}:${p.motif}']}');
  return a;
}

ProfilImport profilDe(String role) => ProfilImport(role: role, libelleRole: role, droitEcran: (e) => donnees.matrice.droit(role, e));

void main() {
  setUpAll(() => ServicesClinique.brancher(() => [for (final l in ['Soins infirmiers']) {'libelle': l}], () => const []));
  tearDownAll(ServicesClinique.debrancher);

  test('BOUT EN BOUT : sans le droit paie, rien ne part ; avec, la mère relit le droit et applique sous les mêmes identifiants ; demande forgée refusée ; aucun montant au journal', () async {
    const port = 19474;
    final d = Directory.systemTemp.createTempSync('personnel-demande');
    addTearDown(() => supprimerTemp(d));
    final mere0 = await Mere.creer(ConfigMere(port: port, dbChemin: '${d.path}/mere.db', admin: 'secret-test', dossierSauvegardes: '${d.path}/sauv'));
    await mere0.demarrer();
    addTearDown(() async {
      try {
        await mere0.arreter();
      } catch (_) {}
    });
    final console = ClientMere(base: Uri.parse('http://127.0.0.1:$port'), secretAdmin: 'secret-test');
    final moteur = MoteurFileul.creer(dbChemin: '${d.path}/F1.db', mere: 'http://127.0.0.1:1', nom: 'F1');
    final mm = poste(), mf = poste();
    mm.horloge = () => DateTime(2026, 11, 23);
    mf.horloge = () => DateTime(2026, 11, 23);
    mm.utilisateur = 'Poste mère';
    final vive = MatriceVive(donnees, mm);
    final svcM = ServiceDemandesImport.de(mm)
      ..fileulRattache = (() => false)
      ..etiquette = 'M'
      ..demarrerMere(matrice: () => vive.matrice);
    final svcF = ServiceDemandesImport.de(mf)
      ..fileulRattache = (() => true)
      ..etiquette = 'F1';
    final pub = PublicateurConfiguration(mm, publierVersMereLocale(port: port, admin: 'secret-test'), delai: Duration.zero);
    final appl = ApplicateurConfiguration(mf, moteur.liste);
    appl.demarrer(intervalle: const Duration(hours: 1));
    appl.arreter();
    TransportFileul tf() =>
        TransportFileul(lire: moteur.liste, ecrireFiche: (c, f, {required existe, required champs}) => moteur.ecrire(c, f, existe: existe, champs: champs), restaurerFiche: moteur.restaurer);
    final pm = PontActivite(mm, TransportMereLocale(port: port, admin: 'secret-test'), etiquette: 'M', collections: {demandesImportCollection});
    final pf = PontActivite(mf, tf(), etiquette: 'F1', collections: {demandesImportCollection});

    Future<void> tour() async {
      await pub.pousser();
      await appl.tirer();
      await pf.cycle();
      await pm.cycle();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await pub.pousser();
      await appl.tirer();
      await pf.cycle();
      svcF.reconcilierVerdicts();
    }

    Future<void> converger(bool Function() fini, String quoi) async {
      final fin = DateTime.now().add(const Duration(seconds: 45));
      while (!fini()) {
        await tour();
        if (DateTime.now().isAfter(fin)) {
          fail('$quoi : pas de convergence. mère ${mm.collection(demandesImportCollection).toutes.map((x) => '${x['id']}:${x['etat']}:${x['resultatCode']}')} ; fileul ${mf.collection(demandesImportCollection).toutes.map((x) => '${x['id']}:${x['etat']}')} ; '
              'erreurs ${pm.erreur.value} ${pf.erreur.value} ${svcM.derniereErreur} ; refus ${pm.motifsRefus} ${pf.motifsRefus}');
        }
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    }

    final code = await console.codeAppareil('F1').timeout(const Duration(seconds: 20));
    await moteur.rattacher('http://127.0.0.1:$port', code).timeout(const Duration(seconds: 20));
    moteur.demarrer();
    await converger(() => mf.collection('rbac').toutes.length == mm.collection('rbac').toutes.length, 'configuration de départ');

    // Les rôles sont lus de la matrice : un rôle qui a le droit paie et celui d'un guichet qui ne l'a pas.
    final avecPaie = ['admin', 'da'].map(profilDe).firstWhere((p) => p.aLeDroitPaie && p.peutImporterEcran(jeuPersonnel.ecran));
    final sansPaie = profilDe('caissier');
    expect(sansPaie.aLeDroitPaie, isFalse);
    expect(svcF.passeParUneDemande(jeuPersonnel), isTrue, reason: 'P 4 : le personnel passe par une demande sur un fileul');

    // 1. SANS LE DROIT PAIE : refus nommé au fileul, rien écrit, rien déposé.
    signerAvec(mf, mm, sansPaie.role, nom: 'AGENT SANS PAIE');
    final r0 = svcF.importerEtDemander(jeuPersonnel, verifier(mf, ['M9000'], ProfilImport.accordeTout()), profil: sansPaie, nomAgent: 'AGENT SANS PAIE');
    expect(r0.resultat.ok, isFalse);
    expect(r0.resultat.code, 'DROIT_PAIE_REQUIS');
    expect(r0.demande, isNull);
    expect(mf.collection(demandesImportCollection).toutes, isEmpty, reason: 'rien n’est déposé');
    expect(mf.collection('personnel').toutes.any((p) => p['matricule'] == 'M9000'), isFalse, reason: 'rien n’est écrit chez le fileul');

    // 2. AVEC LE DROIT PAIE : écrit chez le fileul, déposé ; la mère relit le droit paie, applique sous les mêmes identifiants, le verdict efface les lignes.
    signerAvec(mf, mm, avecPaie.role, nom: 'AGENT PAIE');
    final r1 = svcF.importerEtDemander(jeuPersonnel, verifier(mf, ['M9001'], avecPaie), profil: avecPaie, nomAgent: 'AGENT PAIE');
    expect(r1.resultat.ok, isTrue, reason: '${r1.resultat.code} ${r1.resultat.motif}');
    final locale = mf.collection('personnel').actives.singleWhere((p) => p['matricule'] == 'M9001');
    expect(locale['salaireBase'], salaire);
    expect(locale[champEnAttenteMere], r1.demande);
    await converger(() => mf.collection(demandesImportCollection).parId(r1.demande)?['etat'] == demandeImportAppliquee, 'verdict de la mère sur le personnel');
    final v1 = mf.collection(demandesImportCollection).parId(r1.demande)!;
    expect(v1['lignes'], isEmpty, reason: 'les lignes (salaire compris) sont effacées au verdict');
    expect(v1['traitePar'], 'Mère');
    final surMere = mm.collection('personnel').actives.singleWhere((p) => p['matricule'] == 'M9001');
    expect(surMere['id'], locale['id'], reason: 'mêmes identifiants : une fiche par agent');
    expect(surMere['salaireBase'], salaire);
    expect(surMere['validePar'], 'AGENT PAIE', reason: 'écrit sous le nom de l’auteur (RG-12)');
    expect(jsonEncode(mm.collection(demandesImportCollection).toutes), isNot(contains('$salaire')), reason: 'aucune ligne ne reste à la demande de la mère');

    // 3. DEMANDE FORGÉE : un fileul falsifié se prête le droit paie (profil « tout accordé ») sous un rôle qui ne l'a pas ; la MÈRE relit sa matrice et refuse en nommant ; restitution.
    final forge = ProfilImport.accordeTout(role: sansPaie.role);
    signerAvec(mf, mm, sansPaie.role, nom: 'FAUX PAIE');
    final r2 = svcF.importerEtDemander(jeuPersonnel, verifier(mf, ['M9002'], forge), profil: forge, nomAgent: 'FAUX PAIE');
    expect(r2.resultat.ok, isTrue, reason: 'le fileul falsifié a écrit chez lui (il ne se contrôle que lui-même)');
    await converger(() => mf.collection(demandesImportCollection).parId(r2.demande)?['restitution'] == restitutionFaite, 'refus de la mère puis restitution');
    expect(mf.collection(demandesImportCollection).parId(r2.demande)!['resultatCode'], 'DROIT_PAIE_REQUIS');
    expect(mm.collection('personnel').toutes.any((p) => p['matricule'] == 'M9002'), isFalse, reason: 'rien n’est écrit à la mère');
    expect(mf.collection('personnel').actives.any((p) => p['matricule'] == 'M9002'), isFalse, reason: 'l’écriture du fileul falsifié est restituée (archivée)');
    expect(jsonEncode(mf.collection(demandesImportCollection).toutes), isNot(contains('$salaire')), reason: 'lignes effacées au verdict, refus compris');

    // 4. AUDIT : aucun montant de salaire dans le journal d'audit, côté mère comme côté fileul.
    for (final a in [...mm.collection('audit').toutes, ...mf.collection('audit').toutes]) {
      expect(jsonEncode(a), isNot(contains('$salaire')), reason: 'le journal ne porte aucun montant de salaire : ${a['action']}');
    }
    expect(mm.collection('audit').toutes.any((a) => a['action'] == 'Demande d’import appliquée'), isTrue);
    svcM.arreter();
    appl.arreter();
  }, timeout: const Timeout(Duration(seconds: 240)));
}
