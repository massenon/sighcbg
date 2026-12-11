import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Les passerelles hospitalisation / bloc / maternité (Direction, 07/12/2026) : double forfait, caution, bionettoyage, verrouillage, Aldrete, Glasgow, nouveau-né,
/// perdue de vue, dystocie, médecin constatant, constantes de CPN, exports.
void main() {
  final t0 = DateTime.utc(2026, 12, 7, 10);

  group('INT-MAT-02 : césarienne liée au bloc, jamais deux forfaits', () {
    final acc = {'collection': 'accouchements', 'id': 'ACC1#factureIdAccouchement', 'cesarienne': true, 'interventionId': 'INT1', 'code': 'CES'};
    final acteBloc = {'collection': 'interventionsBloc', 'id': 'INT1#factureIdActe', 'code': 'CH10'};
    final anesth = {'collection': 'interventionsBloc', 'id': 'INT1#factureIdAnesthesie', 'code': 'AN01'};
    final acteVb = {'collection': 'accouchements', 'id': 'ACC1#factureIdActes', 'forfait': true, 'code': 'VB'};
    final episio = {'collection': 'accouchements', 'id': 'ACC1#factureIdActes', 'code': 'EPI'};

    test('l’acte de l’intervention liée est écarté, l’anesthésie reste', () {
      final r = hosSansDoubleForfait([acc, acteBloc, anesth]);
      expect(r.retenues.map((p) => p['code']), ['CES', 'AN01']);
      expect(r.ecartees.single.prestation['code'], 'CH10');
      expect(r.ecartees.single.motif, contains('forfait césarienne'));
    });

    test('le lien peut venir de l’intervention (accouchementId)', () {
      final r = hosSansDoubleForfait([
        {...acc}..remove('interventionId'),
        {...acteBloc, 'accouchementId': 'ACC1'},
      ]);
      expect(r.retenues.map((p) => p['code']), ['CES']);
    });

    test('un forfait voie basse saisi en acte associé est écarté, un acte ordinaire reste', () {
      final r = hosSansDoubleForfait([acc, acteVb, episio]);
      expect(r.retenues.map((p) => p['code']), ['CES', 'EPI']);
    });

    test('voie basse liée au bloc : rien n’est écarté', () {
      final r = hosSansDoubleForfait([{...acc, 'cesarienne': false}, acteBloc]);
      expect(r.ecartees, isEmpty);
    });

    test('l’intervention de la césarienne se retrouve au jour et au libellé', () {
      final a = {'id': 'ACC1', 'patientId': 'P1', 'dateHeure': '2026-12-07T08:00:00Z'};
      final i = hosInterventionDeCesarienne(a, [
        {'id': 'I1', 'patientId': 'P1', 'acte': 'Césarienne segmentaire', 'date': '2026-12-07'},
        {'id': 'I2', 'patientId': 'P2', 'acte': 'Césarienne', 'date': '2026-12-07'},
      ]);
      expect(i?['id'], 'I1');
    });

    test('forfait d’accouchement lu au libellé', () {
      expect(hosEstForfaitAccouchement('Accouchement voie basse'), isTrue);
      expect(hosEstForfaitAccouchement('Épisiotomie'), isFalse);
      expect(hosEstForfaitAccouchement('Certificat d’accouchement'), isFalse);
    });
  });

  group('caution d’hospitalisation', () {
    final mvts = [
      {'id': 'M1', 'numero': 'MVC-1', 'categorie': 'caution_hospitalisation', 'patientOperationId': 'P1', 'montant': 50000},
      {'id': 'M2', 'categorie': 'caution_hospitalisation', 'patientOperationId': 'P2', 'montant': 9000},
      {'id': 'M3', 'categorie': 'caution_hospitalisation', 'patientOperationId': 'P1', 'montant': 1000, 'statut': 'archive'},
    ];
    test('versée, imputée, disponible', () {
      final c = hosCautionDuPatient('P1', mvts, [
        {'id': 'V1', 'type': 'caution_hospitalisation', 'patientId': 'P1', 'montant': 20000},
        {'id': 'V2', 'type': 'caution_hospitalisation', 'patientId': 'P1', 'montant': 5000},
        {'id': 'V3', 'sens': 'contrepassation', 'annule': 'V2', 'type': 'caution_hospitalisation', 'patientId': 'P1', 'montant': 5000},
      ]);
      expect(c.versee, 50000);
      expect(c.imputee, 20000);
      expect(c.disponible, 30000);
      expect(c.operations, ['MVC-1']);
    });
    test('déduite de la facture de sortie : reste dû ou caution restante', () {
      expect(hosDeduireCaution(total: 80000, disponible: 50000), (deduite: 50000, resteDu: 30000, cautionRestante: 0));
      expect(hosDeduireCaution(total: 30000, disponible: 50000), (deduite: 30000, resteDu: 0, cautionRestante: 20000));
    });
    test('montant de caution : entier positif ou vide', () {
      expect(hosRefusMontantCaution(''), isNull);
      expect(hosRefusMontantCaution('25000'), isNull);
      expect(hosRefusMontantCaution('-3')?.code, 'CAUTION_MONTANT_INVALIDE');
      expect(hosRefusMontantCaution('12,5')?.code, 'CAUTION_MONTANT_INVALIDE');
    });
    test('couverture à l’admission', () {
      expect(hosCouvertureAdmission(assurance: {'assureurNom': 'Compagnie A', 'tauxPriseEnCharge': 80}).code, hosCouvertureAssure);
      expect(hosCouvertureAdmission(membreM10: true).code, hosCouverturePersonnel);
      final p = hosCouvertureAdmission();
      expect(p.code, hosCouvertureParticulier);
      expect(p.cautionConseillee, isTrue);
    });
  });

  group('INT-HOS-02 : tâche de bionettoyage', () {
    test('reprend la liste de contrôle de la dernière opération, jamais deux tâches', () {
      final ops = [
        {'type': 'bionettoyage_chambre', 'date': '2026-11-01', 'points': 'Sol\nLit', 'etat': 'faite'},
        {'type': 'bionettoyage_chambre', 'date': '2026-12-01', 'points': 'Sol\nLit\nSanitaires', 'etat': 'faite'},
      ];
      final t = hosTacheBionettoyage(lit: 'A1 LIT1', chambre: 'A1', admissionId: 'ADM1', cause: 'sortie', agent: 'Agent', maintenant: t0, operationsExistantes: ops)!;
      expect(t['points'], 'Sol\nLit\nSanitaires');
      expect(t['etat'], 'planifiee');
      expect(t['litCode'], 'A1 LIT1');
      expect(hosTacheBionettoyage(lit: 'A1 LIT1', admissionId: 'ADM1', cause: 'sortie', agent: 'Agent', maintenant: t0, operationsExistantes: [...ops, t]), isNull);
    });
    test('sans précédent : points à saisir (rien d’inventé)', () {
      final t = hosTacheBionettoyage(lit: 'B2', cause: 'décès', agent: 'Agent', maintenant: t0, operationsExistantes: const [])!;
      expect(t['points'], '');
      expect(t['pointsASaisir'], isTrue);
    });
  });

  group('verrouillage des documents', () {
    test('valider puis refuser la modification', () {
      final r = hosValiderDocument({'reference': 'CRO-1', 'compteRendu': 'texte'}, libelle: 'compte rendu opératoire', agent: 'Dr X', maintenant: t0, champsRequis: {'compteRendu': 'Compte rendu'});
      expect(r.refus, isNull);
      final f = {'reference': 'CRO-1', ...r.patch!};
      expect(hosDocumentVerrouille(f), isTrue);
      expect(hosRefusModifierVerrouille(f, 'compte rendu opératoire')?.code, 'DOCUMENT_VERROUILLE');
      expect(hosValiderDocument(f, libelle: 'x', agent: 'Dr X', maintenant: t0).refus?.code, 'DOCUMENT_VERROUILLE');
    });
    test('champ requis, signataire non médecin, anonyme', () {
      expect(hosValiderDocument({}, libelle: 'CRH', agent: 'A', maintenant: t0, champsRequis: {'diagnostic': 'Diagnostic'}).refus?.code, 'DOCUMENT_INCOMPLET');
      expect(hosValiderDocument({}, libelle: 'certificat', agent: 'A', maintenant: t0, estMedecin: false).refus?.code, 'SIGNATAIRE_NON_MEDECIN');
      expect(hosValiderDocument({}, libelle: 'CRH', agent: ' ', maintenant: t0).refus?.code, 'VALIDATION_ANONYME');
    });
    test('forme CIM-10', () {
      expect(hosCodeCim10Forme('O82.0'), isTrue);
      expect(hosCodeCim10Forme('A09'), isTrue);
      expect(hosCodeCim10Forme(''), isTrue);
      expect(hosCodeCim10Forme('12A'), isFalse);
    });
    test('import des données du séjour dans le CRH', () {
      final i = hosImportSejourCrh(
        admission: {'id': 'ADM1', 'patientId': 'P1', 'diagnosticEntree': 'Paludisme grave'},
        constantes: [
          {'admissionId': 'ADM1', 'dateHeure': '2026-12-01T08:00', 'temperature': 39},
          {'admissionId': 'ADM1', 'dateHeure': '2026-12-03T08:00', 'temperature': 37.2, 'pouls': 80},
        ],
        soins: [
          {'admissionId': 'ADM1', 'etat': 'realise', 'acte': 'Perfusion'},
          {'admissionId': 'ADM1', 'etat': 'planifie', 'acte': 'Pansement'},
        ],
      );
      expect(i['motif'], 'Paludisme grave');
      expect(i['constantes'], contains('37.2'));
      expect(i['actes'], 'Perfusion');
    });
  });

  group('salle de réveil : Aldrete', () {
    final ok = {for (final it in blocItemsAldrete) it.code: 2};
    test('score et sortie', () {
      expect(blocScoreAldrete(ok), 10);
      expect(blocScoreAldrete({...ok, 'aldreteConscience': ''}), isNull);
      expect(blocValiderSortieSspi(ok, seuil: 9, agent: 'IADE', maintenant: t0).patch?['sortieSspiValidee'], isTrue);
      expect(blocValiderSortieSspi({...ok, 'aldreteActivite': 0, 'aldreteRespiration': 1}, seuil: 9, agent: 'IADE', maintenant: t0).refus?.code, 'ALDRETE_INSUFFISANT');
      expect(blocValiderSortieSspi({}, seuil: 9, agent: 'IADE', maintenant: t0).refus?.code, 'ALDRETE_INCOMPLET');
    });
    test('seuil lu du paramètre, valeur d’attente hors bornes', () {
      expect(blocSeuilAldrete('8'), 8);
      expect(blocSeuilAldrete('42'), seuilAldreteSortieDefaut);
      expect(blocSeuilAldrete(null), seuilAldreteSortieDefaut);
      expect(blocAldreteMax, 10);
    });
  });

  group('Glasgow : pupilles et alerte', () {
    test('Y2+V3+M4 = 9 : altéré, sans alerte pupillaire ; maximum lu de l’échelle', () {
      expect(hosGlasgowScoreMax, 15);
      final a = hosAlerteGlasgow(9);
      expect(a.niveau, 'altere');
      expect(a.alerte, isFalse);
    });
    test('coma et anisocorie', () {
      expect(hosAlerteGlasgow(7).alerte, isTrue);
      final a = hosAlerteGlasgow(14, pupilleGauche: 'normale', pupilleDroite: 'mydriase', reactiveDroite: false);
      expect(a.motifs, containsAll(['Anisocorie (pupilles inégales)', 'Mydriase', 'Pupille aréactive à la lumière']));
    });
  });

  group('alertes, consignes, programmation', () {
    test('alerte au médecin de garde motivée', () {
      expect(hosAlerteMedecinGarde(motif: '', agent: 'A', maintenant: t0).refus?.code, 'ALERTE_MOTIF_REQUIS');
      expect(hosAlerteMedecinGarde(motif: 'Saignement', agent: 'A', maintenant: t0, admissionId: 'ADM1').alerte?['statut'], 'envoyee');
    });
    test('consigne de relève : acquittée par l’équipe suivante seulement', () {
      final c = hosConsigneReleve(texte: 'Surveiller la diurèse', service: 'Médecine', equipe: 'Nuit', agent: 'A', maintenant: t0).consigne!;
      expect(hosAcquitterConsigne(c, agent: 'A', maintenant: t0).refus?.code, 'CONSIGNE_AUTEUR');
      expect(hosAcquitterConsigne(c, agent: 'B', maintenant: t0).patch?['acquittee'], isTrue);
      expect(hosConsigneReleve(texte: ' ', service: '', equipe: '', agent: 'A', maintenant: t0).refus?.code, 'CONSIGNE_VIDE');
    });
    test('filtres avancés de la programmation', () {
      final l = [
        {'id': '1', 'date': '2026-12-07', 'salle': 'Salle 1', 'chirurgien': 'C1', 'etat': 'planifiee'},
        {'id': '2', 'date': '2026-12-09', 'salle': 'Salle 2', 'chirurgien': 'C2', 'etat': 'terminee'},
      ];
      expect(blocFiltrerProgrammation(l, du: '2026-12-08').map((x) => x['id']), ['2']);
      expect(blocFiltrerProgrammation(l, salle: 'Salle 1', chirurgien: 'C1').map((x) => x['id']), ['1']);
      expect(blocFiltrerProgrammation(l, etat: 'terminee').single['id'], '2');
    });
  });

  group('INT-MAT-03 : nouveau-né', () {
    final mere = {'id': 'P1', 'code': 'X/1/26', 'nom': 'NOM', 'prenom': 'Prénom'};
    test('dossier patient lié à la mère, prénom provisoire', () {
      final r = matDossierNouveauNe(mere: mere, sexe: 'F', dateHeure: '2026-12-07T06:30:00Z', code: 'X/2/26', agent: 'SF', maintenant: t0);
      expect(r.patient?['merePatientId'], 'P1');
      expect(r.patient?['prenomProvisoire'], isTrue);
      expect(r.patient?['dateNaissance'], '2026-12-07');
      expect(matDossierNouveauNe(mere: mere, sexe: '', dateHeure: '', code: 'X', agent: 'SF', maintenant: t0).refus?.code, 'NAISSANCE_SEXE_REQUIS');
      expect(matDossierNouveauNe(mere: null, sexe: 'M', dateHeure: '', code: 'X', agent: 'SF', maintenant: t0).refus?.code, 'NAISSANCE_MERE_INCONNUE');
    });
    test('registre des naissances alimenté depuis l’accouchement, à compléter', () {
      final n = matNaissanceDepuisAccouchement({'id': 'ACC1', 'patientId': 'P1', 'patientCode': 'X/1/26', 'patient': 'NOM Prénom', 'dateHeure': '2026-12-07T06:30:00Z'},
          sexe: 'M', reference: 'NAI-1');
      expect(n['accouchementId'], 'ACC1');
      expect(n['aCompleter'], isTrue);
      expect(n.containsKey('apgar5'), isFalse);
    });
    test('rattachement proposé', () {
      expect(matRattachementPropose(couvertureMere: {'assureurNom': 'A'}).m9, isTrue);
      expect(matRattachementPropose(agentIdMere: 'AG1').m10, isTrue);
      expect(matRattachementPropose().detail, contains('Aucune couverture'));
    });
  });

  group('INT-MAT-01 : admission de la parturiente', () {
    test('saisie de l’admission, refus si déjà hospitalisée', () {
      final p = {'id': 'P1', 'code': 'X/1/26'};
      final r = matAdmissionParturiente(patiente: p, lit: 'M1 LIT1', maintenant: t0, admissionsActives: const []);
      expect(r.saisie?['service'], matServiceMaternite);
      expect(matAdmissionParturiente(patiente: p, lit: 'M1', maintenant: t0, admissionsActives: [{'statut': 'en_cours', 'patientId': 'P1'}]).refus?.code, 'PARTURIENTE_DEJA_HOSPITALISEE');
      expect(matLitDeMaternite(aile: 'Maternité'), isTrue);
      expect(matLitDeMaternite(aile: 'Médecine'), isFalse);
    });
  });

  group('perdue de vue et relance', () {
    final g = {'id': 'G1', 'patientId': 'P1', 'dateOuverture': '2026-09-01', 'statutDossier': 'suivi'};
    test('dernière CPN au-delà du délai', () {
      final l = matPerduesDeVue([g], [{'patientId': 'P1', 'date': '2026-10-01'}], aujourdhui: t0, delaiJours: 30);
      expect(l.single.derniereVisite, '2026-10-01');
      expect(l.single.jours, 67);
      expect(matPerduesDeVue([g], [{'patientId': 'P1', 'date': '2026-11-20'}], aujourdhui: t0, delaiJours: 30), isEmpty);
    });
    test('relancée après la dernière visite : sortie de la liste', () {
      final r = matRelancer(g, moyen: 'Appel', agent: 'SF', maintenant: t0);
      expect(matPerduesDeVue([{...g, ...r.patch!}], const [], aujourdhui: t0, delaiJours: 30), isEmpty);
      expect(matRelancer(g, moyen: '', agent: 'SF', maintenant: t0).refus?.code, 'RELANCE_MOYEN_REQUIS');
    });
    test('délai lu du paramètre', () {
      expect(matDelaiPerdueDeVue('45'), 45);
      expect(matDelaiPerdueDeVue('x'), 30);
    });
  });

  group('partogramme : dystocie et clôture', () {
    final s = matSeuilsDystocie();
    test('stagnation, BCF, contractions', () {
      final p = {
        'mesures': [
          {'heure': 0, 'dilatation': 4, 'bdf': 140},
          {'heure': 1, 'dilatation': 6, 'bdf': 140},
          {'heure': 3, 'dilatation': 6, 'bdf': 100, 'contractions': 6},
        ]
      };
      final a = matAlertesDystocie(p, seuils: s);
      expect(a, hasLength(3));
      expect(a.first, contains('stagnante'));
      expect(matAlertesDystocie({'mesures': [{'heure': 0, 'dilatation': 4, 'bdf': 140}]}, seuils: s), isEmpty);
      expect(matAlertesDystocie(const {}, seuils: s, actionFranchie: true), ['Ligne d’action franchie']);
    });
    test('clôture vers l’accouchement', () {
      final r = matCloturerPartogramme({'id': 'PG1', 'patientCode': 'X/1/26', 'accoucheur': 'SF', 'mesures': [{'heure': 7, 'dilatation': 10}]}, maintenant: t0, agent: 'SF');
      expect(r.accouchement?['duree'], '7 h');
      expect(r.accouchement?['partogrammeId'], 'PG1');
      expect(r.patch?['clos'], isTrue);
      expect(matCloturerPartogramme({'accouchementId': 'A'}, maintenant: t0, agent: 'SF').refus?.code, 'PARTOGRAMME_DEJA_CLOTURE');
    });
  });

  group('décès, CPN, exports', () {
    test('médecin constatant = médecin uniquement', () {
      expect(matRefusMedecinConstatant(nom: 'SF', estMedecin: false)?.code, 'CONSTATANT_NON_MEDECIN');
      expect(matRefusMedecinConstatant(nom: '', estMedecin: true)?.code, 'CONSTATANT_REQUIS');
      expect(matRefusMedecinConstatant(nom: 'Dr', estMedecin: true), isNull);
    });
    test('constantes de CPN structurées', () {
      expect(matRefusConstantesCpn({'poids': '64', 'taSystolique': '120', 'taDiastolique': '80'}), isNull);
      expect(matRefusConstantesCpn({'poids': 'abc'})?.code, 'CPN_CONSTANTE_INVALIDE');
      expect(matRefusConstantesCpn({'poids': '-3'})?.code, 'CPN_CONSTANTE_INVALIDE');
      expect(matRefusConstantesCpn({'taSystolique': '80', 'taDiastolique': '90'})?.code, 'CPN_TENSION_INCOHERENTE');
      expect(matTensionCpn({'taSystolique': '120', 'taDiastolique': '80'}), '120/80');
    });
    test('export PTME anonymisé : aucune donnée nominative', () {
      final l = matExportPtmeAnonyme([
        {'date': '2026-12-02', 'patient': 'NOM', 'patientCode': 'X/1/26', 'telephone': '00', 'depistage': 'fait'},
        {'date': '2026-12-05', 'patient': 'NOM2', 'depistage': 'refus'},
      ], colonnes: ['depistage', 'patient']);
      expect(l.first['anonymat'], 1);
      expect(l.first['mois'], '2026-12');
      expect(l[1]['anonymat'], 2);
      expect(l.first.containsKey('patient'), isFalse);
      expect(l.first.containsKey('patientCode'), isFalse);
      expect(l[1]['depistage'], 'refus');
    });
    test('export SONU par fonction', () {
      final e = matExportSonu([
        {'date': '2026-12-02', 'fonction': 'Césarienne', 'niveau': 'SONUC'},
        {'date': '2026-12-03', 'fonction': 'Césarienne', 'niveau': 'SONUC'},
        {'date': '2026-11-03', 'fonction': 'AMIU', 'niveau': 'SONUB'},
      ], du: '2026-12-01', au: '2026-12-31');
      expect(e.lignes, hasLength(2));
      expect(e.parFonction['Césarienne'], 2);
    });
    test('les paramètres sont déclarés au registre, propositions à valider', () {
      final cles = {for (final d in definitionsParametres) d.cle};
      for (final c in [cleMatDelaiPerdueDeVue, cleMatDystocieStagnationHeures, cleMatDystocieBcfMin, cleMatDystocieBcfMax, cleMatDystocieContractionsMax, cleSeuilAldreteSortie]) {
        expect(cles, contains(c));
      }
      // ADAPTÉ (décision du 08/12/2026, registre VM-06, VM-12) : le délai « perdue de vue » et le score d'Aldrete sont ADOPTÉS par la Direction, contresignature du
      // professionnel à recueillir ; les autres restent « à valider ». Aucune graine ne se dit validée sans l'une de ces deux mentions.
      for (final d in matDefinitionsParametres()) {
        final s = '${d.source}';
        expect(s.contains('à valider') || (s.contains('Adopté par la Direction') && s.contains('contresignature')), isTrue, reason: '${d.cle} : $s');
      }
    });
  });
}
