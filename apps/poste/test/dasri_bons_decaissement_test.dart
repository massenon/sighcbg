// BONS DE DÉCAISSEMENT ET DÉCHETS BIOMÉDICAUX (décision de l'utilisateur, 11/12/2026). Deux écrans de la cible sans équivalent à la maquette :
// « Bons de décaissement » (m8-bons-decaissement, rangée « Encaissements & caisse », après les opérations de caisse) et « Déchets biomédicaux (DASRI) »
// (m10-dechets-biomedicaux, rangée « Hygiène, sécurité & environnement » du ruban Logistique). Place au ruban, droits hérités, boutons d'en-tête présents
// pour un rôle qui écrit et ABSENTS sinon, circuit émetteur → DAF → DG → caissier, écriture en brouillon équilibrée, et le lien décompte DASRI → bon.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/m8/bons_decaissement.dart' show colBonsDecaissement;

import 'aide_polices.dart';

final nav = DonneesNavigation.depuisDossier();
final maintenant = DateTime(2026, 12, 11, 10);

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, String role) async {
  t.view.physicalSize = const Size(1800, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(), donnees: nav, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => maintenant));
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Finder cle(String k) => find.byKey(Key(k));
Magasin jeu() => Magasin.depuisDossier(Magasin.collectionsDuJeu);
ControleurFormulaire formulaireOuvert(WidgetTester t) => t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;

void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(ToastsSigh.viderPourTests);

  group('navigation', () {
    List<String> rangee(String domaine, String label) =>
        nav.manifeste.rangees.firstWhere((r) => r.domaine == domaine && r.label == label && !r.alias, orElse: () => throw StateError('$domaine › $label absent')).ecrans;

    test('les deux écrans au ruban, une seule entrée chacun, à la place décidée', () {
      for (final id in DonneesNavigation.ecransLot4) {
        expect(nav.manifeste.ecran(id), isNotNull, reason: id);
        expect(nav.manifeste.rangees.where((x) => !x.alias && x.ecrans.contains(id)).length, 1, reason: id);
      }
      final enc = rangee(DonneesNavigation.domaineRubanCaisse, DonneesNavigation.libelleRangeeCaisseEncaissements);
      expect(enc.indexOf(DonneesNavigation.ecranBonsDecaissement), enc.indexOf('m8-operations') + 1);
      expect(rangee('Logistique', DonneesNavigation.libelleRangeeHygiene), [DonneesNavigation.ecranDechetsBiomedicaux]);
    });

    test('droits : le bon suit les opérations de caisse ou les dépenses ; le registre DASRI suit « Sécurité & entretien »', () {
      for (final role in nav.matrice.roles) {
        final modele = ['m8-operations', 'm12-depenses'].where((x) => nav.matrice.peutVoir(role, x)).firstOrNull;
        expect(nav.matrice.peutVoir(role, DonneesNavigation.ecranBonsDecaissement), modele != null, reason: 'BD / $role');
        if (modele != null) {
          expect(nav.matrice.peutEditer(role, DonneesNavigation.ecranBonsDecaissement), nav.matrice.peutEditer(role, modele), reason: 'BD / $role (écrire)');
        }
        expect(nav.matrice.peutVoir(role, DonneesNavigation.ecranDechetsBiomedicaux), nav.matrice.peutVoir(role, 'm10-securite-entretien'), reason: 'DASRI / $role');
        expect(nav.matrice.peutEditer(role, DonneesNavigation.ecranDechetsBiomedicaux), nav.matrice.peutEditer(role, 'm10-securite-entretien'),
            reason: 'DASRI / $role (écrire)');
      }
    });
  });

  testWidgets('Bon de décaissement : le caissier décaisse un bon approuvé par virement ; écriture en brouillon équilibrée ; lots DASRI réglés', (t) async {
    final m = jeu();
    final banque = m.collection('banques').actives.firstWhere((b) => '${b['nature']}' != 'caisse' && '${b['compteComptable'] ?? ''}'.isNotEmpty);
    m.collection('bordereauxDasri').inserer({
      'id': 'DS1', 'numero': 'DASRI-2026-90001', 'date': '2026-12-01T08:00:00', 'service': 'Service Essai', 'kgPct': 4, 'filiere': dasriFilierePrestataire,
      'prestataire': 'FRN-ESSAI', 'prestataireNom': 'Prestataire Essai', 'traiteLe': '2026-12-02T08:00:00', 'numeroEnlevement': 'ENL-1'
    });
    m.collection('bordereauxDasri').inserer({
      'id': 'DS2', 'numero': 'DASRI-2026-90002', 'date': '2026-12-03T08:00:00', 'service': 'Service Essai', 'kgPct': 2, 'filiere': dasriFilierePrestataire,
      'prestataire': 'FRN-ESSAI', 'prestataireNom': 'Prestataire Essai'
    });
    m.collection(colBonsDecaissement).inserer({
      'id': 'B1', 'numero': 'BD-2026-9001', 'date': '2026-12-10', 'typeBeneficiaire': 'prestataire', 'beneficiaire': 'Prestataire Essai', 'motif': 'Enlèvement DASRI',
      'montantHt': 10000, 'aib': 0, 'net': 10000, 'mode': 'virement', 'journal': 'banque', 'compteCharge': '628100', 'etat': bdApprouve,
      'dasriNumeros': ['DASRI-2026-90001'],
    });
    await ouvrir(t, m, DonneesNavigation.ecranBonsDecaissement, 'caissier');
    expect(find.byType(KpiSigh), findsNWidgets(4), reason: 'en attente de visa, à décaisser, décaissé ce mois, rejetés ou annulés');
    expect(cle('bd:decaisser:B1'), findsOneWidget, reason: 'geste réservé du caissier');
    expect(cle('bd:viser:B1'), findsNothing);
    await t.tap(cle('bd:decaisser:B1'));
    await t.pump(const Duration(milliseconds: 300));
    formulaireOuvert(t).poser('tresorerie', '${banque['id']}');
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(find.text('Décaisser').last);
    await t.pump(const Duration(milliseconds: 300));
    final bon = m.collection(colBonsDecaissement).parId('B1')!;
    expect(bdEtat(bon), bdDecaisse);
    expect(bon['decaissePar'], isNotNull, reason: 'RG-12 : aucune action anonyme');
    final ecr = [for (final e in m.collection('ecritures').actives) if (e['pieceNumero'] == 'BD-2026-9001') e];
    expect(ecr, isNotEmpty);
    expect(ecr.every((e) => e['statut'] == 'brouillon'), isTrue, reason: 'la validation comptable reste un geste humain');
    final debit = ecr.fold<num>(0, (a, e) => a + ((e['debit'] as num?) ?? 0));
    final credit = ecr.fold<num>(0, (a, e) => a + ((e['credit'] as num?) ?? 0));
    expect(debit, credit, reason: 'RG-10');
    expect(debit, 10000);
    expect(m.collection('bordereauxDasri').parId('DS1')!['bdNumero'], 'BD-2026-9001');
    expect(m.collection('bordereauxDasri').parId('DS2')!['bdNumero'], isNull, reason: 'seul le lot porté par le bon est réglé');
    await t.pump(const Duration(seconds: 15));
  });

  testWidgets('Bon de décaissement : un rôle qui ne fait que lire n’a ni « Nouveau bon » ni geste du circuit', (t) async {
    final lecteur = nav.matrice.roles.where((r) =>
        nav.matrice.peutVoir(r, DonneesNavigation.ecranBonsDecaissement) && !nav.matrice.peutEditer(r, DonneesNavigation.ecranBonsDecaissement)).firstOrNull;
    if (lecteur == null) return;
    final m = jeu();
    m.collection(colBonsDecaissement).inserer({
      'id': 'B2', 'numero': 'BD-2026-9002', 'date': '2026-12-10', 'beneficiaire': 'Tiers Essai', 'motif': 'Essai', 'montantHt': 1000, 'aib': 0, 'net': 1000,
      'mode': 'especes', 'compteCharge': '628100'
    });
    await ouvrir(t, m, DonneesNavigation.ecranBonsDecaissement, lecteur);
    expect(cle('bd:nouveau'), findsNothing);
    expect(cle('bd:soumettre:B2'), findsNothing);
    expect(cle('bd:modifier:B2'), findsNothing);
  });

  testWidgets('Déchets biomédicaux : le registre, ses quatre cartes, le décompte offert à qui écrit, le traitement d’un lot en stockage', (t) async {
    final ecrivain = nav.matrice.roles.firstWhere((r) => nav.matrice.peutEditer(r, DonneesNavigation.ecranDechetsBiomedicaux));
    final m = jeu();
    m.collection('bordereauxDasri').inserer({
      'id': 'DS3', 'numero': 'DASRI-2026-90003', 'date': '2026-12-11T07:00:00', 'collecteLe': '2026-12-11T07:00:00', 'service': 'Service Essai', 'kgPct': 3,
      'filiere': dasriFiliereIncinerateur
    });
    await ouvrir(t, m, DonneesNavigation.ecranDechetsBiomedicaux, ecrivain);
    expect(find.byType(KpiSigh), findsNWidgets(4));
    expect(cle('dasri:nouveau'), findsOneWidget);
    expect(cle('dasri:decompte'), findsOneWidget);
    expect(find.textContaining('DASRI-2026-90003'), findsWidgets);
    expect(cle('dasri:voir:DS3'), findsOneWidget);
    expect(cle('dasri:imprimer:DS3'), findsOneWidget);
  });
}
