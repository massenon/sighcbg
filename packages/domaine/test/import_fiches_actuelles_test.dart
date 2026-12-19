// Les modèles d'import suivent les fiches d'aujourd'hui (Direction, 08/12/2026). Pour chaque jeu mis à jour :
//  1. le modèle produit porte exactement les colonnes du jeu, dont les colonnes ajoutées ;
//  2. un fichier d'exemple (toutes colonnes, valeurs fictives non nominatives) s'importe et écrit les nouveaux champs ;
//  3. une colonne obligatoire manquante donne un refus nommé (code, motif, geste) ;
//  4. un fichier d'avant, sans les nouvelles colonnes, s'importe encore (elles sont nommées en avertissement, jamais refusées).
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef Fiche = Map<String, Object?>;

/// Un cas : le jeu, les colonnes ajoutées (libellés), une ligne valide complète (par clé de colonne), le magasin de départ, la collection écrite et les champs attendus sur la fiche.
class Cas {
  const Cas(this.jeu, this.ajoutees, this.ligne, this.magasin, this.collection, this.attendus, {this.cleFiche});
  final JeuImport jeu;
  final List<String> ajoutees;
  final Fiche ligne;
  final Map<String, Object?> Function() magasin;
  final String collection;
  final Fiche attendus;

  /// Désigne la fiche écrite par la ligne (par défaut la dernière insérée).
  final bool Function(Fiche f)? cleFiche;
}

List<List<Object?>> fichier(JeuImport j, List<Fiche> lignes, {Set<String> sansCles = const {}}) {
  final cols = [for (final c in j.colonnes) if (!sansCles.contains(c.cle)) c];
  return [
    [for (final c in cols) c.label],
    for (final l in lignes) [for (final c in cols) l[c.cle] ?? ''],
  ];
}

const _assureurs = [
  {'id': 'AS1', 'code': 'CIEA', 'nom': 'Compagnie A', 'statut': 'actif'},
  {'id': 'AS2', 'code': 'CIEB', 'nom': 'Compagnie B', 'statut': 'actif'},
];

final cas = <Cas>[
  Cas(
    jeuAssureurs,
    const ['IFU de la compagnie', 'Personne de contact', 'RCCM', 'Adresse',
      'Contact facturation / recouvrement', 'Téléphone facturation / recouvrement', 'Courriel facturation / recouvrement', 'Mode de facturation',
      'Délai de paiement contractuel (jours)', 'Plafond global d’encours (FCFA)', 'Numéro de bon exigé', 'Observations'],
    const {
      'code': 'CIEX', 'nom': 'COMPAGNIE EXEMPLE', 'tel': '0100000001', 'email': 'contact@exemple.bj', 'convention': 'Signée', 'ifu': '0000000000000', 'contact': 'Service clients',
      'rccm': 'RB/XXX/00 B 0000', 'adresse': 'BP 0000',
      'facturationNom': 'Recouvrement', 'facturationTel': '0100000003', 'facturationEmail': 'factures@exemple.bj', 'modeFacturation': 'Bordereau mensuel',
      'delaiPaiementJours': 30, 'plafondGlobal': 5000000, 'bonExige': 'Oui', 'observations': 'Exemple fictif',
    },
    () => {'assureurs': <Object?>[]},
    'assureurs',
    const {'rccm': 'RB/XXX/00 B 0000', 'modeFacturation': 'bordereau', 'delaiPaiementJours': 30, 'plafondGlobal': 5000000, 'bonExige': true, 'ifu': '0000000000000', 'facturationEmail': 'factures@exemple.bj'},
  ),
  Cas(
    jeuFournisseurs,
    const ['RCCM', 'Courriel', 'Délai de règlement (jours)', 'Assujetti à l’AIB', 'Statut'],
    const {'code': 'FX1', 'nom': 'FOURNISSEUR EXEMPLE', 'compte': '000000000000', 'rccm': 'RB/XXX/00 B 0001', 'courriel': 'ventes@exemple.bj', 'delaiReglement': 30, 'assujettiAib': 'Oui', 'statutFournisseur': 'Suspendu'},
    () => {'fournisseurs': <Object?>[]},
    'fournisseurs',
    const {'rib': '000000000000', 'compte': '000000000000', 'rccm': 'RB/XXX/00 B 0001', 'courriel': 'ventes@exemple.bj', 'delaiReglement': 30, 'assujettiAib': true, 'statutFournisseur': 'suspendu'},
  ),
  Cas(
    jeuSouscripteurs,
    const ['Interlocuteur'],
    const {'nom': 'Employeur exemple', 'police': 'POL/X/1', 'assureur': 'CIEA', 'categorie': 'entreprise', 'contact': 'Service du personnel'},
    () => {'assureurs': _assureurs, 'souscripteurs': <Object?>[]},
    'souscripteurs',
    const {'contact': 'Service du personnel'},
  ),
  Cas(
    jeuPersonnel,
    const ['Date de naissance', 'Titre médical', 'Numéro d’ordre', 'Titre à l’organigramme', 'IFU de l’agent'],
    const {
      'matricule': 'X99', 'nom': 'AGENT', 'prenom': 'Exemple', 'sexe': 'F', 'fonction': 'infirmier', 'poste': 'Infirmière', 'service': 'Soins infirmiers', 'situation': 'Divorcé(e)',
      'dateNaissance': '1990-01-01', 'titreMedical': 'Infirmière diplômée', 'numeroOrdre': 'ORD-0000', 'titreOrganigramme': 'INF', 'ifu': '0000000000001',
    },
    () => {
      'personnel': [
        {'id': 'E0', 'matricule': 'X00', 'nom': 'AUTRE', 'prenom': 'Agent', 'service': 'Soins infirmiers', 'statut': 'actif'}
      ]
    },
    'personnel',
    const {'situation': 'Divorcé(e)', 'dateNaissance': '1990-01-01', 'titreMedical': 'Infirmière diplômée', 'numeroOrdre': 'ORD-0000', 'titreOrganigramme': 'INF', 'ifu': '0000000000001'},
    cleFiche: _matriculeX99,
  ),
  Cas(
    jeuPatients,
    const ['Profession', 'Téléphone de la personne à prévenir'],
    const {'nom': 'PATIENT', 'prenom': 'Exemple', 'sexe': 'M', 'age': 40, 'telephone': '0100000004', 'profession': 'Commerçant', 'telephonePersonneAPrevenir': '0100000005'},
    () => {'patients': <Object?>[], 'assureurs': _assureurs},
    'patients',
    const {'profession': 'Commerçant', 'telephonePersonneAPrevenir': '0100000005'},
  ),
  Cas(
    jeuProduits,
    const ['Code-barres', 'DCI', 'Forme', 'Groupe de taxe', 'Assurance', 'Seuil maximum', 'Unités par boîte', 'Substances / allergènes concernés'],
    const {
      'code': 'ART1', 'designation': 'ARTICLE EXEMPLE', 'categorie': 'Autre', 'unite': 'Pièce', 'prixAchat': 1000, 'prixVente': 1200, 'codeBarres': '0000000000000',
      'dci': 'Exemple', 'forme': 'Comprimé', 'groupeTaxe': 'b', 'assurance': 'Exclu de l’assurance', 'seuilMax': 50, 'unitesParBoite': 10, 'allergenes': 'Pénicilline ; Latex',
    },
    () => {'produits': <Object?>[], 'fournisseurs': <Object?>[]},
    'produits',
    const {'categorie': 'autre', 'codeBarres': '0000000000000', 'groupeTaxe': 'b', 'assurance': 'exclu', 'seuilMax': 50, 'unitesParBoite': 10, 'allergenes': ['Pénicilline', 'Latex']},
  ),
  Cas(
    jeuEmplacements,
    const ['Allée', 'Étagère', 'Bac', 'Observation'],
    const {'code': 'Z9', 'libelle': 'Casier exemple', 'zone': 'Rayonnage sec', 'allee': 'A', 'etagere': '2', 'bac': '3', 'observation': 'Exemple'},
    () => {'emplacements': <Object?>[]},
    'emplacements',
    const {'allee': 'A', 'etagere': '2', 'bac': '3', 'observation': 'Exemple'},
  ),
  Cas(
    jeuCatalogueImagerie,
    const ['Région anatomique', 'Préparation du patient'],
    const {'code': 'IMGX', 'libelle': 'Examen exemple', 'modalite': 'Radiographie', 'region': 'Thorax', 'preparation': 'Aucune consigne particulière'},
    () => {'examensImagerie': <Object?>[]},
    'examensImagerie',
    const {'region': 'Thorax', 'preparation': 'Aucune consigne particulière'},
  ),
  Cas(
    jeuBirads,
    const ['À valider par le radiologue'],
    const {'modalite': 'Mammographie', 'categorie': '4A', 'libelle': 'Faible suspicion', 'aValider': 'Oui'},
    () => {colCategoriesBirads: <Object?>[]},
    colCategoriesBirads,
    const {'aValider': true},
  ),
  Cas(
    jeuCourriers,
    const ['Confidentialité', 'Accusé de réception', 'Observations'],
    {'sens': 'Arrivée', 'date': '2026-11-03', 'correspondant': 'Correspondant exemple', 'objet': 'Objet exemple', 'affecteA': 'Soins infirmiers', 'confidentialite': admConfidentialites.last.$2, 'accuseReception': 'Oui', 'observations': 'Exemple'},
    () => {'courriers': <Object?>[]},
    'courriers',
    {'confidentialite': admConfidentialites.last.$1, 'accuseReception': true, 'observations': 'Exemple'},
  ),
  Cas(
    jeuAmbulances,
    const ['Second numéro', 'Observations'],
    const {'libelle': 'Véhicule exemple', 'type': 'Ambulance de la clinique', 'telephone': '00 00 00 00 01', 'telephone2': '00 00 00 00 02', 'disponibilite': 'Disponible', 'observations': 'Exemple'},
    () => {'ambulances': <Object?>[], 'ambulance': <Object?>[]},
    'ambulances',
    const {'telephone2': '00 00 00 00 02', 'observations': 'Exemple'},
  ),
  Cas(
    jeuCouverturesAssurance,
    const ['Couverture concernée', 'Matricule de l’assuré', 'La couverture actuelle est'],
    const {'patient': 'CBG/2/26', 'assureur': 'CIEB', 'police': 'POL/2', 'dateEffet': '2026-12-01', 'motif': 'Changement d’employeur', 'carteExpiration': '2027-12-31', 'rang': 'Assurance principale (rang 1)', 'matricule': 'MAT-0002', 'statutCloture': 'Résiliée'},
    _magasinCouvertures,
    'couverturesAssurance',
    const {'matricule': 'MAT-0002', 'debut': '2026-12-01', 'numeroPolice': 'POL/2'},
    cleFiche: _debut1201,
  ),
];

bool _matriculeX99(Fiche f) => f['matricule'] == 'X99';
bool _debut1201(Fiche f) => f['debut'] == '2026-12-01';

Map<String, Object?> _magasinCouvertures() => {
      'assureurs': _assureurs,
      'souscripteurs': [
        {'id': 'S1', 'nom': 'Employeur un', 'assureur': 'CIEA', 'police': 'POL/1', 'categorie': 'entreprise', 'statut': 'actif'},
        {'id': 'S2', 'nom': 'Employeur deux', 'assureur': 'CIEB', 'police': 'POL/2', 'categorie': 'particulier', 'statut': 'actif'},
      ],
      'patients': [
        {'id': 'P1', 'code': 'CBG/1/26', 'nom': 'UN', 'prenom': 'Assuré', 'assureur': 'CIEA', 'assureurNom': 'Compagnie A', 'numeroPolice': 'POL/1', 'souscripteurId': 'S1', 'statut': 'actif'},
        {'id': 'P2', 'code': 'CBG/2/26', 'nom': 'DEUX', 'prenom': 'Assuré', 'statut': 'actif'},
        {'id': 'P3', 'code': 'CBG/3/26', 'nom': 'TROIS', 'prenom': 'Non assuré', 'statut': 'actif'},
      ],
      'couverturesAssurance': [
        {'id': 'C0', 'patientId': 'P2', 'patientCode': 'CBG/2/26', 'assureur': 'CIEA', 'souscripteurId': 'S1', 'numeroPolice': 'POL/1', 'debut': '2026-01-01', 'fin': null, 'statut': 'actif'}
      ],
      'factures': <Object?>[],
    };

PortImportMemoire port(Cas c) => PortImportMemoire(c.magasin(), jourFixe: '2026-11-14');

void main() {
  setUpAll(() => ServicesClinique.brancher(() => [for (final l in ['Soins infirmiers', 'Direction']) {'libelle': l}], () => const []));
  tearDownAll(ServicesClinique.debrancher);

  for (final c in cas) {
    final j = c.jeu;
    group('${j.id} : le modèle suit la fiche', () {
      test('le modèle produit porte exactement les colonnes du jeu, dont les colonnes ajoutées (facultatives)', () {
        final m = modeleImport(j, port(c), colonnesAccordees: j.colonnesReservees);
        final entetes = [for (final x in m.donnees.first) '$x'];
        expect(entetes, [for (final col in j.colonnes) col.label]);
        expect(entetes, containsAll(c.ajoutees));
        for (final col in j.colonnes.where((x) => c.ajoutees.contains(x.label))) {
          expect(col.obligatoire, isFalse, reason: '${col.label} : une colonne ajoutée reste facultative');
        }
        // Chaque colonne est décrite à l'onglet Instructions ; le CSV porte les mêmes en-têtes.
        final decrites = {for (final l in m.instructions) if (l.isNotEmpty) '${l.first}'};
        expect(decrites, containsAll(entetes));
        expect(modeleCsvImport(j, colonnesAccordees: j.colonnesReservees).split('\r\n').first, contains(c.ajoutees.last));
        // La ligne d'exemple du modèle, laissée telle quelle, n'est jamais importée.
        final a = analyserLignes(j, m.donnees, 'modele.xlsx', port(c), options: OptionsImport(colonnesAccordees: j.colonnesReservees));
        expect(a.accepte, isFalse);
      });

      test('un fichier d’exemple complet s’importe et écrit les nouveaux champs', () {
        final p = port(c);
        final a = analyserLignes(j, fichier(j, [c.ligne]), 'exemple.xlsx', p, options: OptionsImport(colonnesAccordees: j.colonnesReservees));
        expect(a.accepte, isTrue, reason: '${[for (final x in a.problemes) '${x.code} ${x.colonne} ${x.motif}']}');
        expect(a.problemes.where((x) => x.code == 'COLONNE_ABSENTE'), isEmpty);
        final r = appliquer(j, a, p);
        expect(r.ok, isTrue, reason: '${r.motif}');
        final ecrites = p.actives(c.collection);
        final f = c.cleFiche == null ? ecrites.first : ecrites.firstWhere(c.cleFiche!);
        for (final e in c.attendus.entries) {
          expect(f[e.key], e.value, reason: e.key);
        }
      });

      test('une colonne obligatoire manquante donne un refus nommé (code, motif, geste)', () {
        final obligatoire = j.colonnes.firstWhere((x) => x.obligatoire);
        final a = analyserLignes(j, fichier(j, [c.ligne], sansCles: {obligatoire.cle}), 'sans.xlsx', port(c), options: OptionsImport(colonnesAccordees: j.colonnesReservees));
        expect(a.accepte, isFalse);
        final refus = a.globaux.where((x) => x.code == 'COLONNE_MANQUANTE').single;
        expect(refus.colonne, obligatoire.label);
        expect(refus.niveau, importRefus);
        expect(refus.motif, isNotEmpty);
        expect(refus.geste, isNotEmpty);
      });

      test('un fichier d’avant, sans les nouvelles colonnes, s’importe encore', () {
        final nouvelles = {for (final col in j.colonnes) if (c.ajoutees.contains(col.label)) col.cle};
        final p = port(c);
        final a = analyserLignes(j, fichier(j, [c.ligne], sansCles: nouvelles), 'ancien.xlsx', p, options: OptionsImport(colonnesAccordees: j.colonnesReservees));
        expect(a.accepte, isTrue, reason: '${[for (final x in a.problemes) '${x.code} ${x.colonne} ${x.motif}']}');
        final absentes = [for (final x in a.globaux) if (x.code == 'COLONNE_ABSENTE') x];
        expect({for (final x in absentes) x.colonne}, c.ajoutees.toSet());
        expect(absentes.every((x) => x.niveau == importAvertissement), isTrue);
        expect(appliquer(j, a, p).ok, isTrue);
      });
    });
  }

  // LE MÉDECIN-CONSEIL RETIRÉ DU MODÈLE (décision de l'utilisateur du 10/12/2026) : un classeur d'avant qui porte encore ses trois colonnes reste accepté ; chacune est
  // nommée en AVERTISSEMENT (`COLONNE_IGNOREE`) et n'est pas lue : rien n'est écrit sous ses clés.
  test('assureurs : un classeur d’avant avec les colonnes du médecin-conseil s’importe ; elles sont ignorées en avertissement, jamais refusées ni écrites', () {
    final j = jeuAssureurs;
    final anciennes = ['Médecin-conseil', 'Téléphone du médecin-conseil', 'Courriel du médecin-conseil'];
    expect([for (final c in j.colonnes) c.label], isNot(containsAll(anciennes)));
    expect([for (final c in j.colonnes) c.cle].where((k) => k.startsWith('medecinConseil')), isEmpty);
    final lignes = [
      [for (final c in j.colonnes) c.label, ...anciennes],
      [for (final c in j.colonnes) cas.first.ligne[c.cle] ?? '', 'Dr Ancien', '0100000002', 'mc@exemple.bj'],
    ];
    final p = PortImportMemoire({'assureurs': <Object?>[]}, jourFixe: '2026-11-14');
    final a = analyserLignes(j, lignes, 'ancien-assureurs.xlsx', p);
    expect(a.accepte, isTrue, reason: '${[for (final x in a.problemes) '${x.code} ${x.colonne} ${x.motif}']}');
    final ignorees = [for (final x in a.globaux) if (x.code == 'COLONNE_IGNOREE') x];
    expect({for (final x in ignorees) x.colonne}, anciennes.toSet());
    expect(ignorees.every((x) => x.niveau == importAvertissement), isTrue);
    expect(appliquer(j, a, p).ok, isTrue);
    final f = p.actives('assureurs').single;
    expect(f.keys.where((k) => k.startsWith('medecinConseil')), isEmpty);
  });

  test('assureurs : le courriel et le destinataire d’une relance — la facturation, sinon le contact général ; jamais le médecin-conseil ni le responsable comptabilité (10/12/2026)', () {
    const complet = {'facturationEmail': 'f@exemple.bj', 'comptabiliteEmail': 'c@exemple.bj', 'email': 'g@exemple.bj', 'medecinConseilEmail': 'mc@exemple.bj',
      'facturationNom': 'Facturation', 'comptabiliteNom': 'Comptabilité', 'contact': 'Contact général', 'medecinConseilNom': 'Dr Ancien'};
    expect(assCourrielRelance(complet), 'f@exemple.bj');
    expect(assCourrielRelance({...complet}..remove('facturationEmail')), 'g@exemple.bj', reason: 'le responsable comptabilité n’est plus lu');
    expect(assDestinataireRelance(complet), 'Facturation');
    expect(assDestinataireRelance({...complet}..remove('facturationNom')), 'Contact général');
    expect(assRefusCourrielRelance(complet), isNull);
    // Aucun courriel connu (les anciens champs restent en base, jamais lus) : le refus est NOMMÉ, rien n'est inventé.
    final refus = assRefusCourrielRelance(const {'comptabiliteEmail': 'c@exemple.bj', 'medecinConseilEmail': 'mc@exemple.bj'});
    expect(refus?.code, codeRelanceSansCourriel);
    expect(refus?.motif, isNotEmpty);
    expect(refus?.geste, isNotEmpty);
    expect(assCourrielRelance(const {'comptabiliteEmail': 'c@exemple.bj'}), '');
  });

  group('couvertures : principale et complémentaire (rang 2)', () {
    final j = jeuCouverturesAssurance;
    Fiche ligne(Map<String, Object?> m) => {
          'patient': 'CBG/1/26', 'assureur': 'CIEB', 'police': 'MUT/0001', 'dateEffet': '2026-12-01', 'motif': 'Changement d’employeur', 'carteExpiration': '2027-12-31',
          'rang': 'Assurance complémentaire (rang 2)', 'matricule': 'MAT-0001', ...m,
        };

    test('une complémentaire s’ajoute à la principale sans la clore ni toucher la fiche du dossier ; sa police peut n’avoir aucun souscripteur (avertie)', () {
      final p = PortImportMemoire(_magasinCouvertures(), jourFixe: '2026-11-14');
      final avant = {...p.parId('patients', 'P1')!};
      final a = analyserLignes(j, fichier(j, [ligne({})]), 'c.xlsx', p);
      expect(a.accepte, isTrue, reason: '${[for (final x in a.problemes) '${x.code} ${x.motif}']}');
      expect(a.problemes.map((x) => x.code), contains('POLICE_SANS_SOUSCRIPTEUR'));
      expect(appliquer(j, a, p).ok, isTrue);
      final c2 = p.actives('couverturesAssurance').firstWhere((x) => x['patientId'] == 'P1');
      expect(c2['rang'], 2);
      expect(c2['matricule'], 'MAT-0001');
      expect(c2['numeroPolice'], 'MUT/0001');
      expect(c2['souscripteurId'], isNull);
      final apres = p.parId('patients', 'P1')!;
      for (final k in ['assureur', 'numeroPolice', 'souscripteurId']) {
        expect(apres[k], avant[k], reason: 'la fiche du dossier ne reflète que la principale : $k');
      }
    });

    test('une complémentaire sans principale est refusée en la nommant ; avec la principale importée juste avant dans le même fichier, elle passe', () {
      final p = PortImportMemoire(_magasinCouvertures(), jourFixe: '2026-11-14');
      final seule = analyserLignes(j, fichier(j, [ligne({'patient': 'CBG/3/26'})]), 'c.xlsx', p);
      expect(seule.accepte, isFalse);
      final r = seule.problemes.firstWhere((x) => x.code == codeComplementaireSansPrincipale);
      expect(r.motif, isNotEmpty);
      expect(r.geste, isNotEmpty);
      final deux = analyserLignes(
          j,
          fichier(j, [
            {'patient': 'CBG/3/26', 'assureur': 'CIEA', 'police': 'POL/1', 'dateEffet': '2026-12-01', 'motif': 'Changement d’employeur', 'carteExpiration': '2027-12-31'},
            ligne({'patient': 'CBG/3/26'}),
          ]),
          'c2.xlsx',
          p);
      expect(deux.accepte, isTrue, reason: '${[for (final x in deux.problemes) '${x.code} ${x.motif}']}');
      expect(appliquer(j, deux, p).ok, isTrue);
      final cs = p.actives('couverturesAssurance').where((x) => x['patientId'] == 'P3').toList();
      expect(cs.map((x) => x['rang'] ?? 1).toSet(), {1, 2});
    });

    test('le statut de la couverture qui s’achève est écrit sur elle, et l’annulation du lot le retire', () {
      final p = PortImportMemoire(_magasinCouvertures(), jourFixe: '2026-11-14');
      final a = analyserLignes(j, fichier(j, [{'patient': 'CBG/2/26', 'assureur': 'CIEB', 'police': 'POL/2', 'dateEffet': '2026-12-01', 'motif': 'Changement d’employeur', 'statutCloture': 'Résiliée'}]), 'c.xlsx', p);
      expect(a.accepte, isTrue, reason: '${[for (final x in a.problemes) '${x.code} ${x.motif}']}');
      final r = appliquer(j, a, p);
      expect(r.ok, isTrue);
      final close = p.parId('couverturesAssurance', 'C0')!;
      expect(close['fin'], '2026-11-30');
      expect(close['statutCouverture'], 'resiliee');
      final an = annulerLot(jeuImportParId, r.lot!['id'], 'erreur', p);
      expect(an.ok, isTrue, reason: '${an.motif}');
      expect(p.parId('couverturesAssurance', 'C0')!['fin'], isNull);
      expect(p.parId('couverturesAssurance', 'C0')!['statutCouverture'], isNull);
    });
  });

  group('décisions de la Direction du 08/12/2026', () {
    test('catalogue des analyses : l’import écrit la fiche du catalogue (`analyses`) ; un examen d’un import d’avant (`examensLabo`) compte encore comme tenu', () {
      final p = PortImportMemoire({
        'analyses': [
          {'id': 'ANA01', 'code': 'L01', 'designation': 'Examen tenu', 'categorie': 'Parasitologie', 'statut': 'Actif'}
        ],
        'examensLabo': [
          {'id': 'EXA01', 'code': 'NFS', 'designation': 'Numération', 'section': 'hematologie', 'statut': 'actif'}
        ],
        'demandesLabo': <Object?>[],
      });
      expect(jeuAnalyses.cibles, ['analyses']);
      final a = analyserLignes(jeuAnalyses, [
        ['Code examen', 'Désignation', 'Section', 'Échantillon', 'Délai de rendu'],
        ['GLX', 'Glycémie exemple', 'biochimie', 'Sérum', '4 h'],
        ['NFS', 'Doublon d’avant', 'Hématologie', '', ''],
      ], 'a.xlsx', p);
      expect(a.problemes.where((x) => x.code == 'DOUBLON_MAGASIN').map((x) => x.n), [3]);
      final b = analyserLignes(jeuAnalyses, [
        ['Code examen', 'Désignation', 'Section', 'Échantillon', 'Délai de rendu'],
        ['GLX', 'Glycémie exemple', 'biochimie', 'Sérum', '4 h'],
      ], 'b.xlsx', p);
      expect(b.accepte, isTrue, reason: '${[for (final x in b.problemes) x.code]}');
      expect(appliquer(jeuAnalyses, b, p).ok, isTrue);
      final f = p.actives('analyses').firstWhere((x) => x['code'] == 'GLX');
      expect(f['categorie'], 'Biochimie', reason: 'la catégorie en clair, comme la fiche du catalogue (l’ancien code de section se relit)');
      expect(p.toutes('examensLabo'), hasLength(1), reason: 'les examens d’avant restent intacts');
      // Les catégories déjà tenues au catalogue sont proposées.
      expect([for (final x in modeleImport(jeuAnalyses, p).listes.skip(1)) '${x.first}'], contains('Parasitologie'));
    });

    test('plan comptable : l’exemple du modèle est le compte de caisse validé 571100 ; la règle 4 à 8 chiffres reste', () {
      final m = modeleImport(jeuPlanComptable, PortImportMemoire({'comptes': <Object?>[]}));
      expect('${m.donnees[1].first}', '571100');
      final a = analyserLignes(jeuPlanComptable, [
        ['N° de compte', 'Libellé', 'Journal'],
        ['6051', 'Eau', ''],
      ], 'p.xlsx', PortImportMemoire({'comptes': <Object?>[]}));
      expect(a.accepte, isTrue);
    });

    test('personnel : la fonction se lit dans les fonctions de la clinique (créées à « Organisation »), et un ancien code reste lisible', () {
      FonctionsClinique.brancher(() => [
            {'code': 'kinesitherapeute', 'libelle': 'Kinésithérapeute', 'statut': 'actif'},
            {'code': 'chauffeur', 'libelle': 'Chauffeur', 'statut': 'archive'},
          ]);
      addTearDown(FonctionsClinique.debrancher);
      final p = PortImportMemoire({
        'personnel': [
          {'id': 'E0', 'matricule': 'X00', 'nom': 'AUTRE', 'prenom': 'Agent', 'service': 'Soins infirmiers', 'statut': 'actif'}
        ]
      });
      Fiche ligne(String mat, String nom, String fonction) =>
          {'matricule': mat, 'nom': nom, 'prenom': 'Exemple', 'sexe': 'F', 'fonction': fonction, 'poste': 'Poste', 'service': 'Soins infirmiers'};
      final a = analyserLignes(jeuPersonnel, fichier(jeuPersonnel, [ligne('X1', 'UN', 'Kinésithérapeute'), ligne('X2', 'DEUX', 'chauffeur')]), 'p.xlsx', p,
          options: OptionsImport(colonnesAccordees: jeuPersonnel.colonnesReservees));
      expect(a.accepte, isTrue, reason: '${[for (final x in a.problemes) '${x.code} ${x.motif}']}');
      expect(appliquer(jeuPersonnel, a, p).ok, isTrue);
      expect(p.actives('personnel').firstWhere((x) => x['matricule'] == 'X1')['fonction'], 'kinesitherapeute');
      expect(p.actives('personnel').firstWhere((x) => x['matricule'] == 'X2')['fonction'], 'chauffeur', reason: 'fonction archivée depuis : l’ancien code se relit');
      final refus = analyserLignes(jeuPersonnel, fichier(jeuPersonnel, [ligne('X3', 'TROIS', 'Astronaute')]), 'q.xlsx', p,
          options: OptionsImport(colonnesAccordees: jeuPersonnel.colonnesReservees));
      expect(refus.problemes.map((x) => x.code), contains('VALEUR_HORS_LISTE'));
    });

    test('articles : la catégorie « Autre » de la fiche s’importe', () {
      expect(importCategoriesProduit.map((c) => c[0]), contains('autre'));
      expect([for (final c in jeuProduits.colonnes.firstWhere((c) => c.cle == 'categorie').liste!(null)) c.label], contains('Autre'));
    });
  });

  test('une ancienne valeur de liste (état de convention d’avant) se relit encore, sans être proposée par le modèle', () {
    final p = PortImportMemoire({'assureurs': <Object?>[]});
    final a = analyserLignes(jeuAssureurs, [
      ['Code compagnie', 'Raison sociale', 'Téléphones', 'E-mail', 'Convention'],
      ['CIEZ', 'COMPAGNIE Z', '', '', 'En négociation'],
    ], 'ancien.xlsx', p);
    expect(a.accepte, isTrue, reason: '${[for (final x in a.problemes) '${x.code} ${x.motif}']}');
    final m = modeleImport(jeuAssureurs, p);
    expect(m.listes.expand((l) => l).map((x) => '$x'), isNot(contains('En négociation')));
  });
}
