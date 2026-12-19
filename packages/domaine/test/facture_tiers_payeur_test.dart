// LA FACTURE À UNE ENTREPRISE (Direction de Baguidi, 17/11/2026, point 2) : une vente normalisée distincte de la facture du patient, avec l'IFU et le nom de l'acheteur, la situation d'AIB
// CHOISIE par le comptable (jamais d'office), numérotée par la série `caisse.factures-tiers`, rattachée à une ligne du relevé de M9, sous un geste réservé, avec des refus nommés.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

CpdFiche v(String id, String situation, num taux, {String? effet, bool arrete = true}) => {
      'id': id, 'situation': situation, 'taux': taux, 'dateEffet': effet, 'statutArret': arrete ? cpdStatutArrete : cpdStatutNonArrete, 'arrete': arrete, 'aValider': !arrete, 'statut': 'actif',
    };
CpdFiche s(String code, String libelle, String declencheur, int ordre) => {'id': 'S-$code', 'code': code, 'libelle': libelle, 'declencheur': declencheur, 'ordre': ordre, 'statut': 'actif'};

F facture(String numero, {String assureur = 'NSIA', String souscripteur = 'GIZ Bénin', num ttc = 20000, num part = 16000, String date = '2026-11-10', String statut = 'actif'}) => {
      'id': 'ID-$numero', 'numero': numero, 'assureur': assureur, 'souscripteur': souscripteur, 'montantTTC': ttc, 'partAssurance': part, 'partPatient': ttc - part, 'date': date, 'statut': statut,
      'lignes': [{'id': 'L1'}],
    };

void main() {
  setUp(Numerotation.reinitialiser);
  tearDown(Numerotation.reinitialiser);
  final situations = [
    s('ifu_actif', 'Acheteur avec IFU actif', cpdDeclencheurIfuRenseigne, 1),
    s('ifu_inactif_ou_absent', 'Acheteur sans IFU actif', cpdDeclencheurIfuAbsent, 2),
    s('prestation_service', 'Prestation de service', cpdDeclencheurChoix, 3),
  ];
  // 5 % arrêté (acheteur sans IFU actif) ; 1 % non arrêté (IFU actif) : seul un taux ARRÊTÉ s'applique.
  final bareme = [v('B1', 'ifu_inactif_ou_absent', 5, effet: '2026-09-07'), v('B2', 'ifu_actif', 1, arrete: false)];
  final auj = DateTime(2026, 11, 16, 10);
  final factures = [facture('FP-2026-00001'), facture('FP-2026-00002', part: 8000), facture('FP-2026-00003', souscripteur: 'Mairie de Parakou')];
  final lignes = assFillesMere(factures, 'NSIA', 'NSIA ASSURANCE', '2026-10-17');
  AssFilleMere? giz() => lignes.where((l) => l.souscripteur == 'GIZ Bénin').firstOrNull;
  const ifu = '1201555000123';

  VerdictFactureTiers emettre({
    String role = 'comptable',
    DroitsGestes? gestes,
    bool fileul = false,
    Object? acheteurIfu = ifu,
    Object? acheteurNom = 'GIZ Bénin SARL',
    Object? situation = 'ifu_inactif_ou_absent',
    Object? taux = '5',
    String? mode = 'base_plus_aib',
    AssFilleMere? ligne,
    bool sansLigne = false,
    List<F> tiers = const [],
    List<F> meres = const [],
  }) =>
      emettreFactureTiersPayeur(
          role: role,
          gestes: gestes,
          fileul: fileul,
          acheteurIfu: acheteurIfu,
          acheteurNom: acheteurNom,
          situationChoisie: situation,
          aibTaux: taux,
          aibMode: mode,
          compagnieCode: 'NSIA',
          compagnieNom: 'NSIA ASSURANCE',
          periode: 'mois',
          periodeLibelle: 'Mensuelle',
          depuis: '2026-10-17',
          ligne: sansLigne ? null : (ligne ?? giz()),
          facturesTiers: tiers,
          facturesMere: meres,
          date: auj,
          situations: situations,
          versions: bareme,
          auteur: 'TACHEDI Arialu');

  test('la ligne du relevé de M9 : 24 000 F pris en charge par le souscripteur sur deux factures patients', () {
    expect([giz()!.assureur, giz()!.factures.length], [24000, 2]);
  });

  group('l\'émission réussie : numérotée par la fabrique, rattachée au relevé, normalisée avec son acheteur', () {
    test('numéro de la série `caisse.factures-tiers`, IFU et nom, AIB du barème arrêté sur le hors taxes, rattachement', () {
      final v0 = emettre();
      expect(v0.ok, isTrue, reason: '${v0.refus?.code} ${v0.refus?.motif}');
      final f = v0.fiche!;
      expect(f['numero'], 'FT-2026-0001');
      expect(f['type'], typeFactureTiersPayeur);
      expect([f['acheteurIfu'], f['acheteurNom']], [ifu, 'GIZ Bénin SARL']);
      expect([f['aibTaux'], f['aibMode']], [5, 'base_plus_aib'], reason: 'le taux SAISI par le comptable et qui porte l’AIB (01/12/2026)');
      expect(f['montantTTC'], 24000);
      expect(f['aibMontant'], 1200, reason: '5 % du hors taxes (produits de santé exonérés : HT = 24 000)');
      expect(f['netAPayer'], 25200, reason: 'HT + AIB, comme la facture certifiée de référence');
      expect(f['statutMecef'], 'en_attente', reason: 'aucun numéro n\'est fabriqué sans appareil');
      expect(f['piecesFilles'], ['FP-2026-00001', 'FP-2026-00002']);
      expect([f['compagnieCode'], f['souscripteur'], f['montantReleve'], f['nbFilles']], ['NSIA', 'GIZ Bénin', 24000, 2]);
      expect(rattachementFactureTiers(f), allOf(contains('GIZ Bénin'), contains('FP-2026-00001'), contains('24 000')));
    });

    test('le numéro suit le plus grand rang porté, archives comprises (une fiche archivée au milieu ne redonne jamais un numéro)', () {
      final tiers = [
        {'numero': 'FT-2026-0001', 'statut': 'actif', 'piecesFilles': ['AUTRE-1']},
        {'numero': 'FT-2026-0006', 'statut': 'archive', 'piecesFilles': ['AUTRE-2']},
      ];
      expect(emettre(tiers: tiers).fiche!['numero'], 'FT-2026-0007');
      // L'année suivante, la série repart à 1.
      final v1 = emettreFactureTiersPayeur(
          role: 'comptable', acheteurIfu: ifu, acheteurNom: 'GIZ', situationChoisie: 'ifu_inactif_ou_absent', compagnieCode: 'NSIA', compagnieNom: 'NSIA ASSURANCE', periode: 'mois',
          periodeLibelle: 'Mensuelle', depuis: '2026-10-17', ligne: giz(), facturesTiers: tiers, date: DateTime(2027, 1, 5), situations: situations, versions: bareme, auteur: 'T');
      expect(v1.fiche!['numero'], 'FT-2027-0001');
    });

    test('la facture du PATIENT reste sans acheteur ni AIB : le moteur de la caisse n\'est pas touché par cette pièce', () {
      expect(acheteurFacturePatient.ifu, isNull);
      expect(acheteurFacturePatient.aibTaux, 0);
      expect(Numerotation.semence('caisse.factures').prefixe, 'FN');
      expect(Numerotation.semence(serieFactureTiers).prefixe, isNot('FN'), reason: 'une série à part');
      expect(Numerotation.semence(serieFactureTiers).aValider, isTrue, reason: 'le préfixe est une proposition à valider');
    });
  });

  group('les refus NOMMÉS, dans l\'ordre, et rien d\'écrit', () {
    test('sans le geste réservé : TIERS_PAYEUR_RESERVE (le caissier, le médecin) ; le comptable et la DAF d\'origine, une fiche de rôle règle', () {
      for (final r in ['medecin', '']) {
        expect(emettre(role: r).refus!.code, 'TIERS_PAYEUR_RESERVE', reason: r);
      }
      expect(emettre(role: 'caissier').refus!.code, 'AIB_DECISION_RESERVEE', reason: 'BE 1 : le caissier émet, il ne décide jamais de l’AIB');
      expect(emettre(role: 'admin').ok, isTrue);
      expect(emettre(role: 'da').ok, isTrue);
      final retire = DroitsGestes(fiches: [
        {'role': 'comptable', 'droitsGestes': {gesteFactureTiersEmettre: false}},
        {'role': 'caissier', 'droitsGestes': {gesteFactureTiersEmettre: true}},
      ]);
      expect(emettre(role: 'comptable', gestes: retire).refus!.code, 'TIERS_PAYEUR_RESERVE');
      expect(emettre(role: 'caissier', gestes: retire).refus!.code, 'AIB_DECISION_RESERVEE', reason: 'le geste d’émission ne donne pas l’AIB');
    });

    test('un fileul n\'émet pas (la mère tient la numérotation) : FILEUL_LECTURE_SEULE', () {
      expect(emettre(fileul: true).refus!.code, 'FILEUL_LECTURE_SEULE');
    });

    test('ligne du relevé absente : RELEVE_VIDE ; part prise en charge nulle : MONTANT_NUL', () {
      expect(emettre(sansLigne: true).refus!.code, 'RELEVE_VIDE');
      final nulle = AssFilleMere('Sans part')..factures.add(facture('FP-9', part: 0));
      expect(emettre(ligne: nulle).refus!.code, 'MONTANT_NUL');
    });

    test('une facture patient déjà réclamée par une autre facture à une entreprise, ou par une facture mère émise : FILLE_DEJA_FACTUREE, la pièce est nommée', () {
      final r1 = emettre(tiers: [
        {'numero': 'FT-2026-0002', 'statut': 'actif', 'piecesFilles': ['FP-2026-00002']}
      ]).refus!;
      expect(r1.code, 'FILLE_DEJA_FACTUREE');
      expect(r1.motif, allOf(contains('FP-2026-00002'), contains('FT-2026-0002')));
      final r2 = emettre(meres: [
        {'numero': 'FM-2026-0004', 'statut': 'actif', 'piecesFilles': ['FP-2026-00001']}
      ]).refus!;
      expect(r2.code, 'FILLE_DEJA_FACTUREE');
      expect(r2.motif, contains('FM-2026-0004'));
      // Une pièce ARCHIVÉE ne réclame plus rien (RG-14 : elle a été retirée).
      expect(emettre(tiers: [
        {'numero': 'FT-2026-0002', 'statut': 'archive', 'piecesFilles': ['FP-2026-00002']}
      ]).ok, isTrue);
    });

    test('l\'acheteur : IFU facultatif (01/12/2026), 13 chiffres s\'il est saisi, nom obligatoire', () {
      expect(emettre(acheteurIfu: '').ok, isTrue);
      expect(emettre(acheteurIfu: null).ok, isTrue);
      expect(emettre(acheteurIfu: '12345').refus!.code, 'IFU_INVALIDE');
      expect(emettre(acheteurNom: '  ').refus!.code, 'NOM_ACHETEUR_ABSENT');
    });

    test('le taux SE SAISIT (01/12/2026) : vide = pas d\'AIB ; décimal permis ; illisible ou sans « qui la porte », refus nommés ; plus de barème', () {
      final sans = emettre(taux: '', mode: null).fiche!;
      expect([sans['aibTaux'], sans['aibMontant'], sans['netAPayer']], [0, 0, 24000]);
      final dec = emettre(taux: '2,5').fiche!;
      expect([dec['aibTaux'], dec['aibMontant'], dec['netAPayer']], [2.5, 600, 24600]);
      final retenue = emettre(taux: '5', mode: 'aib_soustrait').fiche!;
      expect([retenue['aibMode'], retenue['montantDu']], ['aib_soustrait', 22800], reason: 'l’assureur paie la base moins l’AIB qu’il retient');
      expect(emettre(taux: 'abc').refus!.code, 'AIB_TAUX_INVALIDE');
      expect(emettre(taux: '5', mode: '').refus!.code, 'AIB_MODE_ABSENT');
      expect(emettre(situation: 'ifu_actif', taux: '1').ok, isTrue, reason: 'l’ancien refus du 1 % non arrêté n’existe plus');
    });
  });

  test('BE 1 : émettre = administrateur, caissier, DAF, comptable, Responsable Assurance (24/11/2026) ; corriger = administrateur, comptable, DAF ; le module M9 porte les deux', () {
    final g = gesteReserve(gesteEmettreFactureTiers)!;
    expect(g.id, 'emettre_facture_tiers');
    expect(g.module, 'M9');
    const tous = ['admin', 'da', 'direction', 'comptable', 'caissier', 'stock', 'responsable_assurance'];
    expect(DroitsGestes(fiches: const []).rolesAvec(gesteEmettreFactureTiers, tous), ['admin', 'da', 'comptable', 'caissier', 'responsable_assurance']);
    expect(gesteReserve(gesteCorrigerFactureTiers)!.id, 'corriger_facture_tiers');
    expect(DroitsGestes(fiches: const []).rolesAvec(gesteCorrigerFactureTiers, tous), ['admin', 'da', 'comptable']);
    expect(DroitsGestes(fiches: const []).peut('caissier', gesteAibTenir), isFalse, reason: 'le caissier ne décide jamais de l’AIB');
  });
}
