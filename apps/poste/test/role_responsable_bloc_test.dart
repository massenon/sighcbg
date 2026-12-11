import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/demande_acces_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';

/// LE RÔLE « RESPONSABLE BLOC OPÉRATOIRE » (`responsable_bloc`, décision de la Direction du 25/11/2026) : créé sur le modèle du Responsable Radiologie et du Responsable
/// Assurance. Il ouvre les écrans du bloc — et seulement eux —, détient les gestes du bloc, reste proposable à la demande d'accès, et n'a aucune personne ni compte créés d'office.
final donnees = DonneesNavigation.depuisDossier();
const r = 'responsable_bloc';

Magasin poste() => Magasin.depuisDossier(['rbac', 'modulesActifs', 'rolesBase', 'postes']);

void main() {
  setUpAll(chargerPolices);

  test('il existe à froid : matrice engendrée, fiche RBAC créée du jeu, fiche de base ; libellés, couleur, accueil', () {
    final livre = Magasin.depuisDossier(['rbac', 'rolesBase', 'postes'], 'assets/donnees/jeu');
    final fiche = livre.collection('rbac').toutes.where((f) => f['role'] == r).toList();
    expect(fiche, hasLength(1), reason: 'une fiche RBAC explicite : un rôle sans fiche aurait tous les droits');
    expect(fiche.single['nouveau'], true);
    expect(fiche.single['libelleCourt'], 'Resp. Bloc');
    expect(fiche.single['couleur'], 'success', reason: 'la couleur des responsables de soins (maternité, surveillant)');
    expect(livre.collection('rolesBase').toutes.where((f) => f['id'] == r), hasLength(1));
    expect(donnees.matrice.roleConnu(r), isTrue);
    expect(donnees.matrice.libelle(r), 'Responsable Bloc Opératoire');
    expect(donnees.matrice.accueil(r), 'dash-responsable-bloc');
    expect(donnees.matrice.peutVoir(r, 'dash-responsable-bloc'), isTrue, reason: 'l’accueil d’un rôle est un écran qu’il voit');
  });

  test('la superposition à chaud ne change rien à froid (matrice engendrée = fiche du jeu)', () {
    final vive = donnees.aChaud(poste()).matrice;
    expect(vive.ecransVisibles(r), donnees.matrice.ecransVisibles(r));
    for (final e in donnees.matrice.ecransVisibles(r)) {
      expect(vive.droit(r, e), donnees.matrice.droit(r, e), reason: e);
    }
  });

  test('écrans : le bloc en écriture, comptes rendus, dossiers et planning en lecture, rien d’autre', () {
    final mat = donnees.aChaud(poste()).matrice;
    final v = mat.ecransVisibles(r);
    for (final e in ['m3-bloc-programmation', 'm3-bloc-dossier', 'm3-bloc-checklist', 'm3-cpa', 'dash-responsable-bloc']) {
      expect(mat.peutVoir(r, e) && mat.peutEditer(r, e), isTrue, reason: 'écriture : $e');
      expect(mat.peutAnnuler(r, e), isFalse, reason: 'jamais d’archivage : $e');
    }
    for (final e in ['m3-bloc-cro', 'm3-cr-anesthesie', 'm3-stats-bloc', 'm1-patients', 'm1-patient-profil', 'm1-antecedents', 'm1-dossier-medical', 'm10-planning', 'adm-validations']) {
      expect(mat.peutVoir(r, e) && !mat.peutEditer(r, e), isTrue, reason: 'lecture seule : $e');
    }
    for (final e in ['m3-admissions', 'm3-soins', 'm3-feuille-temperature', 'm3-sorties', 'm1-constantes', 'm2-prescriptions', 'm2-ordonnances', 'm5-resultats']) {
      expect(v.contains(e), isFalse, reason: 'fermé : $e');
    }
    // RG-13 : aucun écran de caisse, comptabilité, paie, RH (hors écrans universels), stock, paramétrage, administration du système, mère ou relais.
    // « Paramètres de ce poste » (01/12/2026) : ouvert à tout profil, comme « Mon espace ».
    const universels = {'m10-mes', 'm10-propositions-planning', 'm7-besoins', 'm10-planning', 'cfg-parametres-poste'};
    for (final e in v.difference(universels)) {
      final mod = donnees.manifeste.ecran(e)?.module ?? '';
      expect(['M4', 'M6', 'M7', 'M8', 'M9', 'MECEF', 'M10', 'M11', 'M12', 'M14', 'CFG', 'IMP', 'MERE', 'RLS', 'GED', 'RAP'].contains(mod), isFalse, reason: 'hors périmètre : $e ($mod)');
    }
  });

  test('gestes : ceux du bloc par leur ORIGINE ; ni appairage, ni administration du système ; proposable à la demande d’accès', () {
    final g = gestesOrigine();
    for (final x in [gesteValiderRefBloc, gesteBlocProgrammer, gesteBlocAnnuler, gesteBlocSignerConsentement, gesteBlocValiderTexteConsentement]) {
      expect(g.peut(r, x), isTrue, reason: x);
    }
    expect(gesteReserve(gesteValiderRefBloc)!.rolesDefaut, [r, 'chirurgien', 'anesthesiste']);
    final detenus = [for (final x in gestesReserves) if (g.peut(r, x.id)) x.id]..sort();
    expect(detenus, [gesteBlocAnnuler, gesteBlocProgrammer, gesteBlocSignerConsentement, gesteBlocValiderTexteConsentement, gesteValiderRefBloc]..sort(),
        reason: 'aucun autre geste réservé (ni caisse, ni paie, ni paramétrage)');
    expect(g.peut(r, gesteGererAppairage), isFalse);
    expect(g.peut(r, gesteSystemeAdministrer), isFalse);
    final proposes = ServiceDemandeAcces.rolesProposes(donnees.matrice);
    expect(proposes.map((x) => x.id), contains(r), reason: 'proposable à la demande d’accès et à l’appairage');
    expect(proposes.firstWhere((x) => x.id == r).libelle, 'Responsable Bloc Opératoire');
  });

  test('organigramme : poste RBO rattaché à la Direction médicale, effectif 0, aucun titulaire ; aucune personne ni compte créés d’office', () {
    final postes = (jsonDecode(File('assets/donnees/jeu/postes.json').readAsStringSync()) as List).cast<Map>();
    final rbo = postes.singleWhere((p) => p['code'] == 'RBO');
    final rr = postes.singleWhere((p) => p['code'] == 'RR');
    expect(rbo['role'], r);
    expect(rbo['poste'], 'Responsable Bloc Opératoire');
    expect(rbo['parentId'], rr['parentId'], reason: 'rattaché comme RR et RA');
    expect(rbo['effectif'], 0);
    expect(rbo['titulaire'], '');
    expect(rbo['fictif'], isNull);
    for (final f in Directory('assets/donnees/jeu').listSync().whereType<File>()) {
      final nom = f.uri.pathSegments.last;
      if (['rbac.json', 'rolesBase.json', 'postes.json', 'secteurs.json'].contains(nom)) continue; // un service porte le rôle de son responsable (rattachement, 26/11/2026), jamais une personne
      expect(f.readAsStringSync().contains(r), isFalse, reason: '$nom : aucune personne, aucun compte, aucune affectation créés d’office');
    }
  });

  testWidgets('le tableau de bord : jeu sans intervention → zéro dit, alertes LUES (celles du domaine, rien d’inventé), aucun montant', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    t.view.physicalSize = const Size(1600, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(SighPoste(
        key: UniqueKey(),
        donnees: donnees,
        config: const ConfigPoste(mode: ModePoste.fileul, role: r),
        ecranInitial: 'dash-responsable-bloc',
        magasin: m,
        horloge: () => DateTime(2026, 9, 3, 9)));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Tableau de bord — Responsable Bloc Opératoire'), findsWidgets);
    expect(find.text('Aucune intervention n’est programmée aujourd’hui.'), findsWidgets);
    final attendu = tbbResponsableBloc(
        interventions: m.collection(colInterventionsBloc).toutes,
        salles: m.collection(colSallesBloc).toutes,
        consentements: m.collection(colConsentementsBloc).toutes,
        checklists: m.collection('checklistsBloc').toutes,
        comptesRendus: m.collection('crOperatoires').toutes,
        cpa: m.collection('cpa').toutes,
        cra: m.collection('crAnesthesie').toutes,
        auj: DateTime(2026, 9, 3, 9));
    expect(attendu.duJour, isEmpty);
    if (attendu.alertes.isEmpty) {
      expect(find.textContaining('Rien à signaler'), findsOneWidget);
    } else {
      for (final a in attendu.alertes) {
        expect(find.text(a.libelle), findsOneWidget, reason: a.libelle);
      }
    }
    // Direction, 01/12/2026 : quatre cartes KPI ; « Comptes rendus à relire » n'est plus affichée.
    for (final l in ['Programmées cette semaine', 'En cours', 'Check-listes incomplètes', 'Consentements non signés']) {
      expect(find.text(l), findsOneWidget, reason: l);
    }
    expect(find.textContaining('FCFA'), findsNothing);
    await t.pump(const Duration(seconds: 10));
  });
}
