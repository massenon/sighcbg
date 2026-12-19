import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/prestations_sejour_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m3/hos_etat_lits_vue.dart' show marquerLitANettoyer;
import 'package:sigh_poste/modules/m4/mat_commun.dart';
import 'package:sigh_poste/modules/m4/mat_registres.dart' show apresAccouchement, EcranAccouchements;
import 'package:sigh_poste/modules/m3/hos_plan_lits.dart' show EcranPlanLits;
import 'package:sigh_poste/shell/contexte_ecran.dart';

import 'aide_polices.dart';
import 'hos_aide.dart';

/// Hospitalisation et maternité, lot du 07/12/2026 : passerelles (césarienne ↔ bloc sans double forfait, admission de la parturiente, dossier du nouveau-né et registre des
/// naissances, lit libéré → bionettoyage), praticiens sans agent sorti, et présence des commandes nouvelles (dystocie, perdue de vue, Glasgow, relève des consignes).
Magasin jeu() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

ContexteEcran contexte(WidgetTester t, Type ecran) => ContexteEcran.of(t.element(find.byType(ecran).first));

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('INT-MAT-02 : un seul forfait d’accouchement', () {
    Magasin m() => Magasin({
          'accouchements': [
            {'id': 'ACC1', 'statut': 'actif', 'patientId': 'P1', 'admissionId': 'ADM1', 'type': 'Césarienne', 'voie': 'Césarienne', 'codePrestation': 'CES', 'interventionId': 'INT1', 'dateHeure': '2026-08-15T08:00:00Z', 'actes': ['Accouchement voie basse', 'Épisiotomie']},
          ],
          colInterventionsBloc: [
            {'id': 'INT1', 'statut': 'actif', 'patientId': 'P1', 'admissionId': 'ADM1', 'etat': blocEtatTerminee, 'codePrestation': 'CH10', 'codeAnesthesie': 'AN01', 'acte': 'Césarienne', 'date': '2026-08-15'},
          ],
          'audit': const [],
        }, 'POSTE');

    test('la césarienne liée porte le forfait ; l’acte du bloc et le forfait voie basse saisi en acte associé sont écartés', () {
      final ecartees = <HosPrestationDoublon>[];
      final c = PrestationsSejourPoste.candidats(m(), aujourdhui: DateTime.utc(2026, 8, 16), ecartees: ecartees);
      final ids = [for (final p in c) '${p['id']}'];
      expect(ids, contains('ACC1#factureIdAccouchement'));
      expect(ids, contains('INT1#factureIdAnesthesie'));
      expect(ids, isNot(contains('INT1#factureIdActe')));
      expect(ecartees.map((e) => '${e.prestation['id']}'), containsAll(['INT1#factureIdActe', 'ACC1#factureIdActes']));
      // L'épisiotomie (acte ordinaire) reste.
      expect(c.where((p) => p['designation'] == 'Épisiotomie'), hasLength(1));
    });

    test('CPN tarifée : la visite entre au panier ; sans code, rien n’est ajouté', () {
      final mm = Magasin({
        'grossesses': [
          {'id': 'G1', 'statut': 'actif', 'patientId': 'P1', 'visites': [
            {'n': 1, 'date': '2026-08-01', 'codePrestation': 'CPN'},
            {'n': 2, 'date': '2026-08-10'},
          ]},
        ],
        'audit': const [],
      }, 'POSTE');
      final c = PrestationsSejourPoste.candidats(mm, aujourdhui: DateTime.utc(2026, 8, 16));
      expect([for (final p in c) p['id']], ['G1#factureIdCpn1']);
    });
  });

  test('praticiens de la maternité : un agent sorti n’est jamais proposé ; le médecin constatant est un médecin', () {
    final m = Magasin({
      'personnel': [
        {'id': 'A1', 'statut': 'actif', 'nomComplet': 'ESSAI Sage', 'fonction': 'sage_femme'},
        {'id': 'A2', 'statut': 'actif', 'nomComplet': 'ESSAI Medecin', 'fonction': 'medecin'},
        {'id': 'A3', 'statut': 'actif', 'nomComplet': 'ESSAI Sorti', 'fonction': 'medecin', 'statutEmploi': 'sorti', 'dateSortie': '2026-07-01'},
      ],
      'audit': const [],
    }, 'POSTE');
    final sf = [for (final o in matSagesFemmes(m)) o.valeur];
    expect(sf, containsAll(['ESSAI Sage', 'ESSAI Medecin']));
    expect(sf, isNot(contains('ESSAI Sorti')));
    expect([for (final o in matMedecins(m)) o.valeur], ['ESSAI Medecin']);
    expect(matEstMedecinNomme(m, 'ESSAI Sage'), isFalse);
    expect(matEstMedecinNomme(m, 'ESSAI Medecin'), isTrue);
  });

  cas('INT-MAT-01 et INT-MAT-03 : admission de la parturiente, accouchement → registre des naissances et dossier du nouveau-né', (t) async {
    final m = jeu();
    await ouvrir(t, m, 'm4-accouchements');
    final c = contexte(t, EcranAccouchements);
    final femme = matFemmes(m).firstWhere((p) => !hosEnCours(m.collection('admissions').actives).any((a) => a['patientId'] == p['id']));
    final lits = matOptionsLitsMaternite(m);
    expect(lits, isNotEmpty);
    final adm = matAdmettre(c, femme, lits.first.valeur);
    expect(adm.refus, isNull);
    expect(adm.admission!['statut'], 'en_cours');
    // Une seconde admission de la même patiente est refusée par son nom.
    expect(matAdmettre(c, femme, lits.last.valeur).refus, contains('PARTURIENTE_DEJA_HOSPITALISEE'));

    final patientsAvant = m.collection('patients').toutes.length;
    final acc = m.collection('accouchements').inserer({
      'statut': 'actif',
      'patientId': femme['id'],
      'patientCode': femme['code'],
      'patient': '${femme['nom']} ${femme['prenom']}',
      'dateHeure': c.aujourdhui.toIso8601String(),
      'type': 'Eutocique',
      'voie': 'Voie basse',
      'admissionId': adm.admission!['id'],
      'nouveauNeSexe': 'F',
      'nouveauNePoids': 3.1,
      'nouveauNeVivant': true,
    }, prefixe: 'ACC');
    final suite = apresAccouchement(c, acc.fiche);
    final n = m.collection('naissances').actives.where((x) => x['accouchementId'] == acc.fiche['id']).single;
    expect(n['aCompleter'], isTrue);
    expect(m.collection('patients').toutes.length, patientsAvant + 1);
    final bebe = m.collection('patients').parId(n['patientId'])!;
    expect(bebe['merePatientId'], femme['id']);
    expect(bebe['prenomProvisoire'], isTrue);
    expect(suite.message, contains('dossier'));
    // L'annulation retire la naissance et le dossier.
    suite.annuler!();
    expect(m.collection('naissances').actives.where((x) => x['accouchementId'] == acc.fiche['id']), isEmpty);
  });

  cas('INT-HOS-02 : le lit libéré passe « à nettoyer » et crée la tâche de bionettoyage (une seule)', (t) async {
    final m = jeu();
    await ouvrir(t, m, 'm3-plan-lits');
    final c = contexte(t, EcranPlanLits);
    final lit = hosTousLits().first.label;
    final avant = m.collection(hosColHygiene).actives.length;
    final annuler = marquerLitANettoyer(c, lit, admissionId: 'ADM-ESSAI', cause: 'décès');
    expect(annuler, isNotNull);
    final tache = m.collection(hosColHygiene).actives.last;
    expect(m.collection(hosColHygiene).actives.length, avant + 1);
    expect(tache['type'], hosTypeBionettoyage);
    expect(tache['litCode'], lit);
    expect(tache['etat'], 'planifiee');
    expect(tache['cause'], 'décès');
    annuler!();
    expect(m.collection(hosColHygiene).actives.length, avant);
  });

  cas('partogramme : alerte de dystocie et clôture vers l’accouchement présentes', (t) async {
    final m = Magasin({
      'partogrammes': [
        {
          'id': 'PAR1',
          'statut': 'actif',
          'reference': 'PARTO-ESSAI',
          'patient': 'ESSAI Parturiente',
          'patientCode': 'X',
          'debut': '2026-08-16T02:00:00Z',
          'clos': false,
          'mesures': [
            {'heure': 0, 'dilatation': 4, 'bdf': 140},
            {'heure': 1, 'dilatation': 6, 'bdf': 140},
            {'heure': 4, 'dilatation': 6, 'bdf': 95},
          ],
        }
      ],
      'audit': const [],
    }, 'POSTE');
    await ouvrir(t, m, 'm4-partogramme');
    expect(find.byKey(const Key('partogramme:dystocie')), findsOneWidget);
    expect(find.byKey(const Key('partogramme:cloturer')), findsOneWidget);
  });

  cas('Glasgow : pupilles inégales → alerte et commande « Alerter »', (t) async {
    final m = Magasin({
      'scoresGlasgow': [
        {
          'id': 'GCS1',
          'statut': 'actif',
          'reference': 'GCS-ESSAI',
          'patient': 'ESSAI Patient',
          'dateHeure': '2026-08-16T08:00:00Z',
          'score': 14,
          'axes': const [],
          'pupilleGauche': 'normale',
          'pupilleDroite': 'mydriase',
        }
      ],
      'audit': const [],
    }, 'POSTE');
    await ouvrir(t, m, 'm3-glasgow');
    expect(find.byKey(const Key('glasgow:alerter:GCS1')), findsOneWidget);
  });

  cas('poste de soins : la relève des consignes est proposée', (t) async {
    await ouvrir(t, jeu(), 'm3-poste-soins');
    expect(find.text('Relève des consignes'), findsOneWidget);
    expect(find.byKey(const Key('releve:transmettre')), findsOneWidget);
  });
}
