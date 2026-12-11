import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/documents/ocr_poste.dart';
import 'package:sigh_poste/documents/panneau_scan.dart' show ScanChoisi;
import 'package:sigh_poste/documents/rendeur_pages_pdf.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/parcours_caisse.dart' show encaisserFacture, imputerMaternite;
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/m12/cpa_depenses.dart' show LectureFactureDepense, preremplirDepense;
import 'package:sigh_poste/modules/m4/mat_commun.dart' show matSortieStockSoin;
import 'package:sigh_poste/modules/m4/mat_dossier.dart' show matMarquerGhr, matRecalculerDpa, matRefererDossier;
import 'package:sigh_poste/modules/m4/mat_registres.dart' show apresAccouchement;
import 'package:sigh_poste/modules/m4/mat_suivis.dart' show EcranCpn;
import 'package:sigh_poste/modules/m8/saisie_versements.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';

import 'aide_polices.dart';

/// LES DÉCISIONS DE L'UTILISATEUR DU 10/12/2026 (lot maternité + OCR), à l'écran et dans les écritures : caution déduite au règlement, confidentialité PTME, registre des
/// naissances complet, lots de vaccins (FEFO, RG-03), pré-éclampsie à la CPN, gestes du dossier obstétrical, imputation de la maternité, rendu des PDF scannés, lecture de la
/// facture d'une dépense. Les règles chiffrées sont éprouvées au domaine (vecteurs) ; ici, le branchement.
final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 12, 10, 9);

Magasin jeu() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

ContexteEcran contexte(Magasin m, [String ecran = 'm4-dossier-obstetrical']) => ContexteEcran(
    ecranId: ecran,
    role: 'admin',
    droit: const Droit(voir: true, editer: true, annuler: true),
    magasin: m,
    utilisateur: 'U-ESSAI',
    aller: (_) {},
    horloge: () => auj,
    child: const SizedBox());

Fiche femme(Magasin m) => m.collection('patients').actives.firstWhere((p) => p['sexe'] == 'F' && '${p['dateNaissance'] ?? ''}'.isNotEmpty);

void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('caution d’hospitalisation déduite au règlement (maternité comprise)', () {
    test('la pièce d’un séjour propose la caution d’office ; le règlement la consomme, écriture équilibrée au 4191', () {
      final m = jeu();
      final f = m.collection('factures').actives.firstWhere((x) =>
          (x['reliquat'] is num && (x['reliquat'] as num) > 0) &&
          '${x['patientId'] ?? ''}'.isNotEmpty &&
          x['rangAssurance'] != 2 &&
          (x['lignesAValoriser'] as List? ?? const []).isEmpty &&
          !(x['lignes'] as List? ?? const []).any((l) => (l as Map)['prixAValoriser'] == true));
      m.collection('factures').mettreAJour(f['id'], {'admissionId': 'ADM-ESSAI'});
      final du = (m.collection('factures').parId(f['id'])!['reliquat'] as num);
      m.collection(colMouvementsCaisse).inserer({'categorie': hosCategorieCaution, 'patientOperationId': f['patientId'], 'montant': du + 5000, 'sens': 'entree', 'numero': 'OPC-ESSAI'}, prefixe: 'MVC');
      final fac = m.collection('factures').parId(f['id'])!;
      expect(SaisieVersements.cautionPourFacture(m, fac), du + 5000);
      final sv = SaisieVersements(magasin: m, aRepartir: () => du, cautionDisponible: SaisieVersements.cautionPourFacture(m, fac), guichetPatient: true);
      expect(sv.saisis.single.type, cpaTypeCaution, reason: 'proposée d’office');
      expect(sv.saisis.single.montant, du.floor());
      final r = encaisserFacture(m, '${f['id']}', montant: du, versements: [VersementSaisi(montant: du.floor(), type: cpaTypeCaution)], maintenant: auj);
      expect(r.versements.single['type'], cpaTypeCaution);
      final ecr = [for (final e in m.collection('ecritures').actives) if (e['pieceId'] == f['id']) e];
      expect(ecr.any((e) => e['cautionImputee'] == true && (e['debit'] as num) > 0), isTrue, reason: 'la caution imputée');
      final d = ecr.fold<num>(0, (a, e) => a + (e['debit'] as num)), c = ecr.fold<num>(0, (a, e) => a + (e['credit'] as num));
      expect(d, c, reason: 'RG-10');
      expect(hosCautionDuPatient(f['patientId'], m.collection(colMouvementsCaisse).toutes, m.collection(colVersements).toutes).disponible, 5000);
    });

    test('pièce ambulatoire : aucune caution proposée', () {
      final m = jeu();
      final f = m.collection('factures').actives.firstWhere((x) => '${x['patientId'] ?? ''}'.isNotEmpty && '${x['admissionId'] ?? ''}'.isEmpty);
      expect(SaisieVersements.cautionPourFacture(m, f), 0);
    });
  });

  test('imputation de la maternité : sous-comptes proposés et centre « Maternité », écriture équilibrée', () {
    final m = jeu();
    final fac = {
      'id': 'F-ESSAI',
      'lignes': [
        {'id': 'L1', 'designation': 'Accouchement eutocique', 'categorie': 'maternite', 'montant': 40000},
      ]
    };
    final r = imputerMaternite(m, fac, [
      {'compte': '571000', 'debit': 40000.0, 'credit': 0.0},
      {'compte': comptePrestations, 'debit': 0.0, 'credit': 40000.0},
    ], jour: auj);
    expect(r[1]['compte'], '706110', reason: 'sous-compte des accouchements, sous le 7061 (décision du 10/12/2026)');
    expect(r[1]['centreCout'], matCentreCout);
  });

  group('registre des naissances complet', () {
    test('triplés : trois entrées, le 3ᵉ mort-né macéré, sans dossier patient', () {
      final m = jeu();
      final p = femme(m);
      final a = m.collection('accouchements').inserer({
        'patientId': p['id'],
        'patientCode': p['code'],
        'patient': '${p['nom']} ${p['prenom']}',
        'dateHeure': '2026-12-10T08:00',
        'type': 'Trimellaire',
        'voie': 'Voie basse',
        'nombreEnfants': '3',
        'nouveauNeSexe': 'M',
        'nouveauNeVivant': true,
        'nouveauNe2Sexe': 'F',
        'nouveauNe3Sexe': 'F',
        'nouveauNe3Issue': 'mort_ne_macere',
        'statut': 'actif',
      }, prefixe: 'ACC').fiche;
      final n0 = m.collection('naissances').toutes.length;
      apresAccouchement(contexte(m, 'm4-accouchements'), a);
      final nes = [for (final x in m.collection('naissances').toutes) if (x['accouchementId'] == a['id']) x]..sort((x, y) => '${x['rang']}'.compareTo('${y['rang']}'));
      expect(nes.length, 3, reason: 'n0 = $n0');
      expect(nes[2]['vivant'], false);
      expect(nes[2]['mortNeType'], 'macere');
      expect(matLibelleIssueNaissance(nes[2]), 'Mort-né macéré');
      expect(nes[2]['patientId'], isNull, reason: 'aucun dossier pour un mort-né');
    });

    test('césarienne ou pertes au-delà du seuil réglé : la fiche SONU naît préremplie', () {
      final m = jeu();
      final p = femme(m);
      final a = m.collection('accouchements').inserer({
        'patientId': p['id'], 'patientCode': p['code'], 'patient': 'x', 'dateHeure': '2026-12-10T08:00', 'type': 'Eutocique', 'voie': 'Voie basse', 'quantiteSang': 800, 'statut': 'actif'
      }, prefixe: 'ACC').fiche;
      final s0 = m.collection('registreSONU').toutes.length;
      apresAccouchement(contexte(m, 'm4-accouchements'), a);
      expect(m.collection('registreSONU').toutes.length, s0 + 1);
    });
  });

  group('lots des soins : déstockage FEFO, RG-03', () {
    test('une dose sort du premier lot à périmer, le numéro est repris, l’annulation rend le stock', () {
      final m = jeu();
      final prod = m.collection('produits').inserer({'designation': 'Vaccin d’essai', 'stockDetail': 2, 'stockGros': 0, 'stock': 2, 'cump': 100, 'statut': 'actif'}, prefixe: 'PRD').fiche;
      m.collection('lots').inserer({'produitId': prod['id'], 'numeroLot': 'L-TARD', 'datePeremption': '2028-01-01', 'quantiteRestante': 1, 'statut': 'actif'}, prefixe: 'LOT');
      m.collection('lots').inserer({'produitId': prod['id'], 'numeroLot': 'L-TOT', 'datePeremption': '2027-02-01', 'quantiteRestante': 1, 'statut': 'actif'}, prefixe: 'LOT');
      final c = contexte(m, 'm4-vaccination-nouveau-ne');
      final s = matSortieStockSoin(c, produitId: prod['id'], destination: 'NN', justificatif: 'J', circuit: 'soins_maternite', libelle: 'Vaccination du nouveau-né');
      expect(s.refus, isNull);
      expect(s.lots, 'L-TOT');
      expect(m.collection('produits').parId(prod['id'])!['stockDetail'], 1);
      s.annuler!();
      expect(m.collection('produits').parId(prod['id'])!['stockDetail'], 2);
      final trop = matSortieStockSoin(c, produitId: prod['id'], quantite: 3, destination: 'NN', justificatif: 'J', circuit: 'soins_maternite', libelle: 'x');
      expect(trop.refus, startsWith('STOCK_INSUFFISANT'));
      expect(m.collection('produits').parId(prod['id'])!['stockDetail'], 2, reason: 'rien n’est sorti');
    });
  });

  test('CPN : l’alerte de pré-éclampsie suit les bornes vitales en vigueur', () {
    final m = jeu();
    final p = femme(m);
    final c = contexte(m, 'm4-cpn');
    final g = {'patientCode': p['code'], 'patientId': p['id']};
    final normal = EcranCpn.alertePreEclampsieVisite(c, g, {'taSystolique': '120', 'taDiastolique': '80', 'albumine': '—'});
    expect(normal.motif, isNull);
    final albumine = EcranCpn.alertePreEclampsieVisite(c, g, {'taSystolique': '120', 'taDiastolique': '80', 'albumine': '++'});
    expect(albumine.motif, contains('protéinurie'));
  });

  group('dossier obstétrical : Recalculer DPA, Marquer GHR, Référer', () {
    test('les trois gestes écrivent, tracent, et refusent sans motif', () {
      final m = jeu();
      final d = m.collection('dossiersObstetricaux').actives.firstWhere((x) => '${x['ddr'] ?? ''}'.isNotEmpty, orElse: () => m.collection('dossiersObstetricaux').actives.first);
      final c = contexte(m);
      matRecalculerDpa(c, d);
      expect(matMarquerGhr(c, d, motif: '').refus, startsWith('MOTIF_GHR_REQUIS'));
      final g = matMarquerGhr(c, d, motif: 'Pré-éclampsie sévère');
      expect(g.refus, isNull);
      expect(m.collection('dossiersObstetricaux').parId(d['id'])!['ghr'], true);
      expect(matRefererDossier(c, d, structure: '', motif: 'x', date: '').refus, startsWith('STRUCTURE_REQUISE'));
      final r = matRefererDossier(c, d, structure: 'Centre de référence d’essai', motif: 'Dystocie', date: '2026-12-10');
      expect(r.refus, isNull);
      expect((m.collection('dossiersObstetricaux').parId(d['id'])!['referenceSortante'] as Map)['structure'], 'Centre de référence d’essai');
    });
  });

  testWidgets('PTME : un profil NON habilité voit le code confidentiel, sans nom ni donnée VIH, et l’écran le dit', (t) async {
    final m = jeu();
    final mere = femme(m);
    m.collection('ptme').inserer({
      'patientCode': mere['code'],
      'patientId': mere['id'],
      'patient': 'NOM-MERE-ESSAI',
      'date': '2026-12-01',
      'vihResultat': 'P',
      'chargeVirale': 'Détectable',
      'codeConfidentiel': 'PTME-C0042/2026',
      'allaitement': 'Exclusif',
    }, prefixe: 'PTM');
    m.collection('rbac').inserer({'role': 'admin', 'donneesSensibles': {'ptme_vih': false}}, prefixe: 'RB');
    t.view.physicalSize = const Size(1600, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(SighPoste(
        key: UniqueKey(), donnees: donnees, config: const ConfigPoste(mode: ModePoste.fileul, role: 'admin'), ecranInitial: 'm4-ptme', magasin: m, horloge: () => auj));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('Données PTME restreintes'), findsOneWidget);
    expect(find.textContaining('NOM-MERE-ESSAI'), findsNothing);
    expect(find.text('Détectable'), findsNothing);
    expect(find.textContaining('PTME-C0042/2026'), findsWidgets);
    await t.pump(const Duration(seconds: 15));
  });

  group('OCR : rendu des PDF scannés page par page', () {
    test('un PDF de deux pages se lit page par page par le moteur local', () async {
      final avant = RendeurPagesPdfium.rasteriser;
      addTearDown(() => RendeurPagesPdfium.rasteriser = avant);
      RendeurPagesPdfium.rasteriser = (o, dpi) => Stream.fromIterable([
            (page: 1, png: () async => Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1])),
            (page: 2, png: () async => Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 2])),
          ]);
      final moteur = MoteurOcrFactice(texteParDefaut: 'Total TTC : 10 000');
      final r = await ocrLireFichier(
          moteur: moteur, octets: Uint8List.fromList('%PDF-1.4 essai'.codeUnits), formatId: 'pdf', mime: null, langue: 'fra', delaiMs: 5000, rendeur: RendeurPagesPdfium());
      expect(r.ok, isTrue);
      expect(r.pages, 2);
      expect(moteur.appels, 2);
    });

    test('un PDF illisible est refusé en le nommant', () async {
      final avant = RendeurPagesPdfium.rasteriser;
      addTearDown(() => RendeurPagesPdfium.rasteriser = avant);
      RendeurPagesPdfium.rasteriser = (o, dpi) => Stream.error(StateError('abîmé'));
      final r = await ocrLireFichier(
          moteur: MoteurOcrFactice(), octets: Uint8List.fromList('%PDF-1.4'.codeUnits), formatId: 'pdf', mime: null, langue: 'fra', delaiMs: 5000, rendeur: RendeurPagesPdfium());
      expect(r.refus!.code, CodeOcr.imageIllisible);
    });
  });

  group('« Nouvelle dépense » : la facture lue par la machine préremplit, rien ne s’enregistre seul', () {
    const texte = 'ETABLISSEMENTS ESSAI\nFacture N° FE-12\nDate : 14/11/2026\nTotal HT : 10 000\nTVA 18 % : 1 800\nTotal TTC : 11 800';
    ControleurFormulaire depense() => ControleurFormulaire(const [ChampDef(nom: 'date', libelle: 'Date', type: TypeChamp.date)], {'date': '2026-12-10'});
    ControleurFormulaire facturier() => ControleurFormulaire(const [
          ChampDef(nom: 'fournisseurId', libelle: 'F'),
          ChampDef(nom: 'ifuFournisseur', libelle: 'I'),
          ChampDef(nom: 'numeroFacture', libelle: 'N'),
          ChampDef(nom: 'montantTTC', libelle: 'T'),
          ChampDef(nom: 'montantHT', libelle: 'H'),
          ChampDef(nom: 'montantTVA', libelle: 'V'),
        ]);

    test('les champs trouvés sont préremplis ; une ligne du TTC sans compte de charge', () {
      final d = depense(), f = facturier(), lignes = <Map<String, Object?>>[];
      final poses = preremplirDepense(ocrExtraireFacture(texte), d, f, lignes);
      expect(d['date'], '2026-11-14');
      expect(f['numeroFacture'], 'FE-12');
      expect(f['montantTTC'], '11800');
      expect(poses, containsAll(['date', 'numero', 'ttc', 'ht', 'tva']));
      expect(lignes.single['montant'], 11800);
      expect(lignes.single['compteCharge'], '');
      expect(lignes.single['luParMachine'], true);
    });

    test('sans moteur installé, l’écran le dit et rien n’est prérempli', () async {
      final m = jeu();
      OcrPoste(m, estMere: () => true)
        ..automatique = false
        ..installer();
      final l = LectureFactureDepense();
      final d = depense(), f = facturier();
      await l.lire(contexte(m, 'm12-depenses'), ScanChoisi('f.png', Uint8List.fromList([0x89, 0x50, 0x4E, 0x47])), d, f, [], () {});
      expect(l.etat, LectureFactureDepense.sansMoteur);
      expect(l.extraction, isNull);
      expect(d['date'], '2026-12-10');
    });

    test('moteur local prêt : lecture, préremplissage, trace des champs corrigés et du valideur', () async {
      final m = jeu();
      final o = OcrPoste(m, estMere: () => true)
        ..automatique = false
        ..installer();
      o.enregistrer(MoteurOcrFactice(texteParDefaut: texte));
      o.definirReglage(peutRegler: true, actif: true, moteur: 'factice', langue: 'fra', motif: 'essai');
      final l = LectureFactureDepense();
      final d = depense(), f = facturier(), lignes = <Map<String, Object?>>[];
      final c = contexte(m, 'm12-depenses');
      await l.lire(c, ScanChoisi('f.png', Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])), d, f, lignes, () {});
      expect(l.extraction, isNotNull, reason: '${l.etat}');
      expect(d['date'], '2026-11-14');
      // Le comptable corrige le TTC avant d'enregistrer.
      final t = l.trace(c, {'date': d['date']}, champsFactureLus: {'numeroFacture': 'FE-12', 'montantTTC': '11 000', 'montantHT': '10000', 'montantTVA': '1800'}, lignes: lignes);
      expect(t['corriges'], ['ttc']);
      expect(t['validePar'], isNotEmpty);
    });
  });
}
