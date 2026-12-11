import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'import_test.dart' show MagasinMemoire;

/// Vague 3 de l'administration, de la GED et des rapports (Direction, 06/12/2026) : règles pures de `adm_v3.dart` et jeu d'import des ambulances.
void main() {
  final le = DateTime(2026, 12, 6, 10);

  group('Enquêtes', () {
    final enq = {
      'id': 'E1',
      'service': 'Maternité',
      'statutCampagne': 'brouillon',
      'questions': [
        {'code': 'Q1', 'libelle': 'Accueil', 'type': 'note'},
        {'code': 'Q2', 'libelle': 'Commentaire', 'type': 'texte'},
      ],
    };
    test('campagne : brouillon → active → clôturée, terminal ; une enquête ancienne est active', () {
      expect(admStatutCampagneCode({}), 'active');
      expect(admRefusRecueil(enq)?.code, 'ENQUETE_NON_ACTIVE');
      expect(admRefusCampagne({...enq, 'questions': []}, 'active')?.code, 'ENQUETE_SANS_QUESTION');
      expect(admRefusCampagne(enq, 'cloturee')?.code, 'ENQUETE_NON_ACTIVE');
      expect(admRefusCampagne(enq, 'active'), isNull);
      final active = {...enq, ...admChangerCampagne(enq, 'active', par: 'Agent', le: le)};
      expect(admRefusRecueil(active), isNull);
      expect((active['historiqueCampagne'] as List).single, containsPair('vers', 'active'));
      final close = {...active, ...admChangerCampagne(active, 'cloturee', par: 'Agent', le: le)};
      expect(admRefusRecueil(close)?.code, 'ENQUETE_CLOTUREE');
      expect(admRefusCampagne(close, 'active')?.code, 'ENQUETE_CLOTUREE');
    });

    test('réponse papier : feuillet unique, date non future, service de l’enquête', () {
      final active = {...enq, 'statutCampagne': 'active'};
      expect(admRefusReponsePapier(active, const [], feuillet: '', datePapier: '2026-12-01', aujourdhui: le)?.code, 'FEUILLET_REQUIS');
      expect(admRefusReponsePapier(active, const [], feuillet: '12', datePapier: '2026-12-09', aujourdhui: le)?.code, 'DATE_PAPIER_FUTURE');
      final r = admReponseEnquete(active, {'Q1': '4', 'Q2': 'Bien'}, aujourdhui: le, canal: admCanalPapier, saisiPar: 'Agent', feuillet: '12', datePapier: '2026-12-01');
      expect(r['service'], 'Maternité');
      expect(r['date'], '2026-12-01');
      expect((r['reponses'] as Map)['Q1'], 4);
      expect(admRefusReponsePapier(active, [r], feuillet: ' 12 ', datePapier: '2026-12-01', aujourdhui: le)?.code, 'FEUILLET_DEJA_SAISI');
    });

    test('score moyen, export CSV dédié, scores par service', () {
      final reps = [
        {'enqueteId': 'E1', 'date': '2026-12-01', 'canal': admCanalPapier, 'service': 'Maternité', 'feuillet': '1', 'reponses': {'Q1': 4, 'Q2': 'Bien'}},
        {'enqueteId': 'E1', 'date': '2026-12-02', 'canal': 'Au guichet', 'reponses': {'Q1': 3}},
        {'enqueteId': 'AUTRE', 'date': '2026-12-02', 'reponses': {'Q1': 1}},
      ];
      expect(admScoreMoyenEnquete(enq, reps), 3.5);
      expect(admScoreMoyenEnquete({'id': 'VIDE'}, reps), isNull, reason: 'sans note : non calculable, jamais zéro');
      final csv = admCsvEnquete(enq, reps);
      final lignes = csv.split('\r\n');
      expect(lignes, hasLength(3), reason: 'en-tête + deux réponses de CETTE enquête');
      expect(lignes.first, contains('"Accueil"'));
      expect(lignes[1], contains('"Questionnaire papier"'));
      final s = admScoresParService([enq], reps);
      expect(s.single.service, 'Maternité');
      expect(s.single.reponses, 2, reason: 'la réponse sans service prend celui de son enquête');
    });
  });

  group('Bibliothèque documentaire', () {
    test('statut dérivé, nouvelle version qui conserve la précédente, obsolescence motivée', () {
      expect(gedStatutDocumentCode({'etatValidation': 'valide'}), 'en_vigueur');
      expect(gedStatutDocumentCode({'etatValidation': 'en_attente'}), 'en_revision');
      final d = {'version': 1, 'statutDocument': 'en_vigueur', 'scan': {'sha256': 'abc'}, 'date': '2026-01-01', 'deposePar': 'A'};
      expect(gedRefusNouvelleVersion(d, motif: ' ')?.code, 'MOTIF_REQUIS');
      final v2 = {...d, ...gedNouvelleVersion(d, motif: 'Mise à jour', par: 'B', le: le)};
      expect(v2['version'], 2);
      expect(gedStatutDocumentCode(v2), 'en_revision');
      expect(gedVersionsAnterieures(v2).single, allOf(containsPair('version', 1), containsPair('statut', 'en_vigueur')));
      expect((gedVersionsAnterieures(v2).single['scan'] as Map)['sha256'], 'abc', reason: 'le fichier de la version précédente reste lisible');
      expect(gedRefusNouvelleVersion(v2, motif: 'x')?.code, 'REVISION_EN_COURS');
      expect(gedRefusNouvelleVersion({...d, 'verseAuxArchives': true}, motif: 'x')?.code, 'DOCUMENT_VERSE');
      expect(gedRefusObsolete(d, motif: '')?.code, 'MOTIF_REQUIS');
      final obs = {...d, ...gedRendreObsolete(d, motif: 'Remplacé', par: 'B', le: le)};
      expect(gedStatutDocumentCode(obs), 'obsolete');
      expect(gedRefusNouvelleVersion(obs, motif: 'x')?.code, 'DOCUMENT_OBSOLETE');
    });

    test('fichiers de la bibliothèque : Word et Excel reconnus sur leurs octets, à la GED seulement', () {
      List<int> zip(String partie) => [0x50, 0x4b, 0x03, 0x04, ...List.filled(26, 0), ...partie.codeUnits, ...List.filled(20, 0)];
      expect(docFormatDesOctets(zip('word/document.xml'))?.id, 'docx');
      expect(docFormatDesOctets(zip('xl/workbook.xml'))?.id, 'xlsx');
      expect(docFormatDesOctets(zip('autre/fichier.txt')), isNull, reason: 'une archive quelconque n’est pas un document');
      expect(docControlerDepot(octets: zip('word/document.xml'), nomOrigine: 'procedure.docx', famille: docFamilleGed), isNull);
      expect(docControlerDepot(octets: zip('word/document.xml'), nomOrigine: 'procedure.docx', famille: docFamilleCourrier)?.code, 'FORMAT_REFUSE');
      final nom = docNomNormalise(famille: docFamilleGed, fiche: {'date': '2026-12-06', 'code': 'GED-P1', 'reference': 'DOC-2026-00007'}, ext: 'docx');
      expect(docNomNormaliseValide(nom), isTrue, reason: nom);
    });

    test('droits de lecture par rôle : vide = ouvert, le gestionnaire lit tout', () {
      expect(gedPeutLire({}, 'caissier'), isTrue);
      final d = {'rolesLecture': ['medecin']};
      expect(gedPeutLire(d, 'caissier'), isFalse);
      expect(gedPeutLire(d, 'medecin'), isTrue);
      expect(gedPeutLire(d, 'caissier', gestionnaire: true), isTrue);
    });
  });

  group('Workflow documentaire', () {
    final doc = gedNouveauDocument({'libelle': 'Procédure', 'categorie': 'courrier', 'service': 'Maternité', 'chefService': 'Chef A'}, reference: 'DOC-2026-00001', par: 'Rédacteur', le: le);
    test('rédaction : titre, catégorie, service et chef de service obligatoires', () {
      expect(gedRefusRedaction({'libelle': 'X', 'categorie': 'courrier', 'service': 'Maternité'})?.code, 'CHEF_SERVICE_REQUIS');
      expect(gedEtapeCircuit(doc), 'redaction');
      expect(gedVersionCourante(doc), 1);
    });

    test('visa du chef AVANT la Direction ; renvoi commenté ; publication', () {
      expect(gedRefusGeste(doc, 'approuver', acteur: 'Direction', direction: true)?.code, 'VISA_MANQUANT');
      expect(gedRefusGeste(doc, 'soumettre', acteur: 'Rédacteur', direction: false), isNull);
      var d = {...doc, ...gedGeste(doc, 'soumettre', par: 'Rédacteur', le: le)};
      expect(gedRefusGeste(d, 'viser', acteur: 'Autre', direction: true)?.code, 'VISA_RESERVE_AU_CHEF');
      expect(gedRefusGeste(d, 'approuver', acteur: 'Direction', direction: true)?.code, 'VISA_MANQUANT');
      expect(gedRefusGeste(d, 'renvoyer', acteur: 'Chef A', direction: false, commentaire: ' ')?.code, 'COMMENTAIRE_REQUIS');
      final renvoye = {...d, ...gedGeste(d, 'renvoyer', par: 'Chef A', le: le, commentaire: 'Préciser le §2')};
      expect(gedEtapeCircuit(renvoye), 'renvoye');
      expect(renvoye['motifRejet'], 'Préciser le §2');
      d = {...renvoye, ...gedGeste(renvoye, 'soumettre', par: 'Rédacteur', le: le)};
      expect(gedRefusGeste(d, 'viser', acteur: 'chef a', direction: false), isNull, reason: 'le nom se compare sans casse');
      d = {...d, ...gedGeste(d, 'viser', par: 'Chef A', le: le)};
      expect(gedRefusGeste(d, 'approuver', acteur: 'X', direction: false)?.code, 'APPROBATION_RESERVEE_DIRECTION');
      d = {...d, ...gedGeste(d, 'approuver', par: 'La Direction', le: le)};
      expect(gedEtapeCircuit(d), 'publie');
      expect(gedStatutDocumentCode(d), 'en_vigueur');
      expect(d['signe'], isTrue);
      expect([for (final v in gedVisas(d)) v['decision']], [
        'Rédaction ouverte',
        'Soumis au visa du chef de service',
        'Renvoyé pour correction',
        'Soumis au visa du chef de service',
        'Visé par le chef de service',
        'Approuvé par la Direction et publié',
      ]);
      expect(gedRefusGeste(d, 'soumettre', acteur: 'Rédacteur', direction: false)?.code, 'HORS_CIRCUIT');
    });
  });

  group('Bibliothèque des états', () {
    test('favoris par utilisateur, périodicité « à régler » sans réglage', () {
      final f = [
        {'utilisateur': 'A', 'etat': 'Fiche patient'},
        {'utilisateur': 'B', 'etat': 'Ordonnance'},
      ];
      expect(rapFavorisDe(f, 'A'), {'Fiche patient'});
      expect(rapFicheFavori(f, 'B', 'Fiche patient'), isNull);
      expect(rapReglageEtat(const [], 'Fiche patient').periodicite, 'À régler');
      final r = rapReglageEtat([{'etat': 'Fiche patient', 'periodicite': 'Mensuelle', 'format': 'PDF et Excel'}], 'Fiche patient');
      expect((r.periodicite, r.format, r.regle), ('Mensuelle', 'PDF et Excel', true));
    });
  });

  group('Générateur de requêtes', () {
    final factures = [
      {'numero': 'F1', 'date': '2026-11-02', 'assureur': 'X', 'montantTTC': 1000, 'statutPaiement': 'soldee'},
      {'numero': 'F2', 'date': '2026-11-05', 'assureur': 'Y', 'montantTTC': 3000, 'statutPaiement': 'soldee'},
      {'numero': 'F3', 'date': '2026-12-01', 'assureur': 'X', 'montantTTC': 500, 'statutPaiement': 'en_attente'},
    ];
    bool tout(String _) => true;

    test('refus nommés : source fermée, sans colonne, somme non numérique, filtre incomplet', () {
      expect(rapRefusRequete(rapRequeteDepuis({'source': 'factures', 'colonnes': ['numero']}), sourceOuverte: (_) => false)?.code, 'SOURCE_FERMEE');
      expect(rapRefusRequete(rapRequeteDepuis({'source': 'factures'}), sourceOuverte: tout)?.code, 'COLONNES_REQUISES');
      expect(
          rapRefusRequete(rapRequeteDepuis({'source': 'factures', 'colonnes': ['numero'], 'calculs': [{'fonction': 'somme', 'colonne': 'assureur'}]}), sourceOuverte: tout)?.code,
          'CALCUL_NON_NUMERIQUE');
      expect(
          rapRefusRequete(rapRequeteDepuis({'source': 'factures', 'colonnes': ['numero'], 'filtres': [{'colonne': 'assureur', 'operateur': 'egal', 'valeur': ''}]}), sourceOuverte: tout)?.code,
          'FILTRE_INCOMPLET');
    });

    test('filtres multicritères et calculs sur la liste', () {
      final r = rapRequeteDepuis({
        'source': 'factures',
        'colonnes': ['numero', 'montantTTC'],
        'filtres': [
          {'colonne': 'statutPaiement', 'operateur': 'egal', 'valeur': 'soldee'},
          {'colonne': 'date', 'operateur': 'inferieur', 'valeur': '2026-11-30'},
        ],
        'calculs': [{'fonction': 'somme', 'colonne': 'montantTTC'}],
      });
      expect(rapRefusRequete(r, sourceOuverte: tout), isNull);
      final res = rapExecuterRequete(r, factures);
      expect(res.lignes, [['F1', 1000], ['F2', 3000]]);
      expect(res.totaux, ['Total (2 lignes)', 4000]);
      expect(res.csv(), contains('"4000"'));
    });

    test('regroupement : somme, moyenne, comptage par groupe', () {
      final r = rapRequeteDepuis({
        'source': 'factures',
        'regroupement': 'assureur',
        'calculs': [
          {'fonction': 'somme', 'colonne': 'montantTTC'},
          {'fonction': 'moyenne', 'colonne': 'montantTTC'},
          {'fonction': 'comptage'},
        ],
      });
      final res = rapExecuterRequete(r, factures);
      expect(res.entetes, ['Assureur', 'Somme — Montant TTC', 'Moyenne — Montant TTC', 'Comptage']);
      expect(res.lignes, [['X', 1500, 750.0, 2], ['Y', 3000, 3000.0, 1]]);
      expect(res.totaux, ['Ensemble', 4500, 1500.0, 3]);
    });

    test('actes facturés : le service vient du catalogue, sinon la catégorie', () {
      final l = rapLignesActes([
        {'numero': 'F1', 'date': '2026-11-02', 'lignes': [
          {'categorie': 'acte', 'designation': 'Consultation généraliste', 'quantite': 1, 'montant': 5000},
          {'categorie': 'analyse', 'designation': 'NFS', 'quantite': 1, 'montant': 3000},
        ]}
      ], [{'libelle': 'Consultation généraliste', 'secteur': 'Médecine générale'}]);
      expect([for (final x in l) x['service']], ['Médecine générale', 'analyse']);
    });

    test('modèle : nom requis et unique par auteur', () {
      expect(rapRefusModeleRequete(' ', const [], auteur: 'A')?.code, 'NOM_REQUIS');
      expect(rapRefusModeleRequete('Ventes', [{'nom': 'ventes', 'creePar': 'A'}], auteur: 'A')?.code, 'MODELE_EXISTANT');
      expect(rapRefusModeleRequete('Ventes', [{'nom': 'ventes', 'creePar': 'B'}], auteur: 'A'), isNull);
    });
  });

  group('Import du répertoire des ambulances', () {
    List<List<Object?>> fich(List<Map<String, Object?>> lignes) => [
          [for (final c in jeuAmbulances.colonnes) c.label],
          for (final l in lignes) [for (final c in jeuAmbulances.colonnes) l[c.cle] ?? ''],
        ];

    test('modèle, contrôle, exécution, refus nommés', () {
      final port = MagasinMemoire({
        'ambulances': [
          {'id': 'A1', 'libelle': 'Ambulance 1', 'type': 'clinique', 'immatriculation': 'AB 1234', 'statut': 'actif'}
        ],
        'ambulance': <Object?>[],
      });
      final modele = modeleImport(jeuAmbulances, port);
      expect(modele.donnees.first, [for (final c in jeuAmbulances.colonnes) c.label]);
      final refus = analyserLignes(jeuAmbulances, fich([
        {'libelle': 'Ambulance 2', 'type': 'Ambulance de la clinique', 'immatriculation': 'ab 1234', 'telephone': '0100000000'},
      ]), 'f.xlsx', port);
      expect(refus.accepte, isFalse);
      expect(refus.lignes.expand((l) => l.problemes).map((p) => p.code), contains('IMMATRICULATION_TENUE'));
      final a = analyserLignes(jeuAmbulances, fich([
        {'libelle': 'Structure partenaire B', 'type': 'Structure partenaire', 'disponibilite': 'Disponible'},
        {'libelle': 'Ambulance 3', 'type': 'Ambulance de la clinique', 'immatriculation': 'CD 5678', 'telephone': '0100000001', 'echeanceAssurance': '2027-01-31'},
      ]), 'f.xlsx', port);
      expect(a.accepte, isTrue, reason: '${a.globaux.map((g) => g.code)} ${a.lignes.expand((l) => l.problemes).map((p) => p.code)}');
      expect(a.lignes.expand((l) => l.problemes).map((p) => p.code), contains('TELEPHONE_A_COMPLETER'));
      appliquer(jeuAmbulances, a, port);
      final b = port.actives('ambulances').firstWhere((x) => x['libelle'] == 'Structure partenaire B');
      expect(b['aCompleter'], isTrue);
      expect(b['disponibilite'], 'disponible');
      expect(port.actives('ambulances').firstWhere((x) => x['libelle'] == 'Ambulance 3')['echeanceAssurance'], '2027-01-31');
    });
  });
}
