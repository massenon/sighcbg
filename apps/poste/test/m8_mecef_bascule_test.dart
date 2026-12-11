// PRD Baguidi P0-5 : la bascule MECeF coupe VRAIMENT la normalisation au poste. L'état se lit dans `modulesActifs` (fermetures en vigueur), se passe
// aux moteurs du domaine et aux pièces imprimées. Module fermé : aucune pièce nouvelle ne porte de champ fiscal, le reçu et la facture imprimés
// n'affichent pas le bloc MECeF (l'IFU et le RCCM de l'en-tête légal restent), une pièce émise pendant que MECeF était ouvert garde ses champs.
// Vérifie aussi que les pièces de caisse lisent l'identité sur IdentiteClinique (P0-2), jamais une valeur recopiée.
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'aide_session_caisse.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/parcours_caisse.dart';
import 'package:sigh_poste/impression/piece.dart';
import 'package:sigh_poste/modules/m8/commun.dart';
import 'package:sigh_poste/modules/mecef/commun.dart' show entreeTicketDeFacture;
import 'package:sigh_poste/donnees/normalisation_mecef.dart';

import 'aide_identite_origine.dart';

typedef F = Map<String, Object?>;

/// La fiche `modulesActifs` que pose la bascule « Activité des modules » pour le module MECEF entier.
F fermetureMecef({bool actif = false, String statut = 'actif'}) => {
      'id': 'MOD90',
      'code': 'MODULE-MECEF',
      'module': 'MECEF',
      'libelle': 'Module — MECeF',
      'actif': actif,
      'statut': statut,
      'motif': 'Hors périmètre Clinique Baguidi',
    };

F factureNormalisee() => {
      'id': 'F1',
      'numero': 'FN-2026-00001',
      'patient': 'AGENT Test',
      'patientCode': 'CBG/1/26',
      'date': '2026-11-06',
      'type': 'Consultation',
      'montantTTC': 5000,
      'partAssurance': 0,
      'partPatient': 5000,
      'montantPaye': 5000,
      'reliquat': 0,
      'modePaiement': 'especes',
      'statutPaiement': 'soldee',
      'statutMecef': 'valide',
      'baseMecef': 5000,
      'numeroMecef': 'MECEF1234567',
      'lignes': [
        {
          'id': 'L1',
          'categorie': 'consultation',
          'designation': 'Consultation',
          'quantite': 1,
          'prixUnitaire': 5000,
          'partPatient': 5000,
          'statutPaiement': 'paye'
        },
      ],
    };

List<String> rubriques(PieceA4 p) => [
      for (final b in p.blocsTousNiveaux)
        if (b is BlocTableau)
          for (final l in b.tableau.lignes) '${l['k'] ?? ''}'
    ];

List<String> textes(PieceA4 p) =>
    [for (final b in p.blocsTousNiveaux) if (b is BlocTexte) b.texte];

void main() {
  // La caisse par sessions n'est pas l'objet de ce fichier : le verrou d'essai évite de rouvrir une caisse à chaque scénario (voir `m8_sessions_caisse_test.dart`).
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  final auj = DateTime(2026, 11, 6);

  group('l’état du module se lit dans modulesActifs', () {
    test('aucune fiche : MECeF est ouvert par défaut', () {
      expect(mecefEnService(Magasin({})), isTrue);
    });
    test('fiche module entier : fermé ; archivée ou réouverte : ouvert', () {
      expect(mecefEnService(Magasin({'modulesActifs': [fermetureMecef()]})), isFalse);
      expect(mecefEnService(Magasin({'modulesActifs': [fermetureMecef(statut: 'archive')]})), isTrue);
      expect(mecefEnService(Magasin({'modulesActifs': [fermetureMecef(actif: true)]})), isTrue);
    });
  });

  group('la facture imprimée suit la bascule', () {
    test('MECeF ouvert : titre « Facture normalisée », base MECeF, identifiant fiscal', () {
      final p = pieceFacture(factureNormalisee(),
          utilisateur: 'Caissier', edite: auj, reference: 'REF-1');
      expect(p.titre, 'Facture normalisée');
      expect(rubriques(p), contains('Base normalisée MECeF'));
      expect(textes(p).join(' '), contains('Identifiant fiscal MECeF'));
    });

    test('MECeF fermé : aucun bloc MECeF, mais l’en-tête légal (RCCM) reste', () {
      final p = pieceFacture(factureNormalisee(),
          mecefActif: false,
          utilisateur: 'Caissier',
          edite: auj,
          reference: 'REF-1');
      // Règle du 10/12/2026 : MECeF fermé, la facture émise est une PRO-FORMA, titre compris.
      expect(p.titre, 'Facture pro-forma');
      expect(p.sousTitre, 'REF N° : FN-2026-00001',
          reason: 'l’identifiant fiscal ne s’imprime pas module fermé');
      final tout = [...rubriques(p), ...textes(p)].join(' ');
      expect(tout.contains('Base normalisée MECeF'), isFalse);
      expect(tout.contains('Identifiant fiscal MECeF'), isFalse);
      // Le paragraphe « n’est pas une facture normalisée » n’est plus imprimé sur la pièce A4 (11/12/2026) : le titre et le filigrane le disent.
      expect(tout, isNot(contains('n’est pas une facture normalisée')));
      // Décision du 20/11/2026 : la facture ne mentionne ni versements ni modes de règlement.
      expect(textes(p).join(' '), isNot(contains('Mode de règlement')));
      expect(p.identiteImprimee.rccm, IdentiteClinique.rccm,
          reason: 'l’IFU et le RCCM relèvent de l’en-tête légal, pas du dispositif');
    });
  });

  // « NORMALISER » UNE FACTURE PRO-FORMA (décision de l'utilisateur, 10/12/2026) : retransmission existante, même numéro, refus nommés, journal (RG-12).
  group('« Normaliser » une facture pro-forma', () {
    F proForma({String? numeroMecef}) => {...factureNormalisee(), 'statutMecef': 'en_attente', 'numeroMecef': numeroMecef};

    test('la commande n’existe que pour une pro-forma, MECeF en service', () {
      expect(commandeNormaliserPossible(proForma(), mecefEnService: true), isTrue);
      expect(commandeNormaliserPossible(proForma(), mecefEnService: false), isFalse, reason: 'MECeF hors service : commande absente');
      expect(commandeNormaliserPossible(factureNormalisee(), mecefEnService: true), isFalse, reason: 'déjà normalisée');
      expect(commandeNormaliserPossible({...proForma(), 'proforma': true}, mecefEnService: true), isFalse, reason: 'devis');
      expect(commandeNormaliserPossible({...proForma(), 'factureSimple': true}, mecefEnService: true), isFalse, reason: 'facture simple');
    });

    test('boîtier non configuré : refus nommé (code, motif, geste), la pièce reste pro-forma, la demande est tracée', () {
      final m = Magasin({'factures': [proForma()]});
      final r = normaliserFactureProForma(m, 'F1', role: 'admin', gestes: DroitsGestes(fiches: const []), maintenant: auj);
      expect(r.ok, isFalse);
      expect(r.code, mecefCodeNonConfigure);
      expect(r.motif, isNotEmpty);
      expect(r.geste, isNotEmpty);
      final f = m.collection('factures').parId('F1')!;
      expect(f['numero'], 'FN-2026-00001');
      expect(factureImprimeeProForma(f, mecefEnService: true), isTrue);
      expect(m.collection('audit').toutes.any((a) => a['action'] == 'Normaliser une facture pro-forma'), isTrue, reason: 'RG-12');
    });

    test('pièce certifiée (numéro rendu par le dispositif) : normalisée, MÊME numéro de facture, la réimpression est la facture normalisée', () {
      final m = Magasin({'factures': [proForma(numeroMecef: 'CODE-ESSAI')]});
      final r = normaliserFactureProForma(m, 'F1', role: 'admin', gestes: DroitsGestes(fiches: const []), maintenant: auj);
      expect(r.ok, isTrue, reason: '${r.code} ${r.motif}');
      final f = m.collection('factures').parId('F1')!;
      expect(f['numero'], 'FN-2026-00001', reason: 'la série FN- ne change jamais');
      expect(pieceFacture(f, utilisateur: 'Caissier', edite: auj, reference: 'R').titre, 'Facture normalisée');
    });

    test('profil sans le geste réservé : refus RETRANSMISSION_INTERDITE nommé ; module fermé : refus nommé', () {
      final m = Magasin({'factures': [proForma()]});
      final r = normaliserFactureProForma(m, 'F1', role: 'medecin', gestes: DroitsGestes(fiches: const []), maintenant: auj);
      expect(r.code, 'RETRANSMISSION_INTERDITE');
      final ferme = Magasin({'factures': [proForma()], 'modulesActifs': [fermetureMecef()]});
      expect(normaliserFactureProForma(ferme, 'F1', role: 'admin', gestes: DroitsGestes(fiches: const []), maintenant: auj).ok, isFalse);
    });
  });

  // RÈGLE DU 10/12/2026 : « Tant que le MECeF ou le boîtier n'est pas actif, toutes les factures émises sont des PRO-FORMA, et leur titre aussi. » Un essai par état.
  group('la règle pro-forma : la facture imprimée et le ticket suivent l’état du MECeF', () {
    F enAttente() => {
          ...factureNormalisee(),
          'statutMecef': 'en_attente',
          'codeRetour': 'MECEF_NON_CONFIGURE',
        }..remove('numeroMecef');

    BlocEnteteFacture entete(PieceA4 p) => p.blocsAvantTitre.whereType<BlocEnteteFacture>().single;

    test('MECeF actif, pièce certifiée : facture normalisée, bloc fiscal (code, NIM, compteurs, QR), base MECeF', () {
      final f = {...factureNormalisee(), 'codeMecefDgi': 'ABCD-EFGH', 'nimMecef': 'NIM-ESSAI', 'compteursMecef': '1/2 FV', 'heureMecef': '06/11/2026 10:00:00', 'qrCode': 'F;QR-ESSAI'};
      final p = pieceFacture(f, utilisateur: 'Caissier', edite: auj, reference: 'R');
      expect(p.titre, 'Facture normalisée');
      expect(p.filigrane, isNull);
      final e = entete(p);
      expect(e.mecef, isNotNull);
      expect(e.mecef!.code, 'ABCD-EFGH');
      expect(e.mecef!.qr, 'F;QR-ESSAI');
      expect(e.mecef!.lignes.join(' '), allOf(contains('NIM-ESSAI'), contains('1/2 FV')));
      expect(e.avertissement, isNull);
      expect(rubriques(p), contains('Base normalisée MECeF'));
      final t = entreeTicketDeFacture(f, operateur: 'Caissier');
      expect(t.proforma, isFalse);
      expect(lignesTicketCaisse(t).map((l) => l.brut), contains('FACTURE'));
    });

    test('MECeF ouvert mais boîtier non relié ou non activé (en attente) : PRO-FORMA, titre et mention, aucun bloc fiscal', () {
      final p = pieceFacture(enAttente(), utilisateur: 'Caissier', edite: auj, reference: 'R');
      expect(p.titre, 'Facture pro-forma');
      expect(p.filigrane, 'Pro-forma');
      expect(entete(p).mecef, isNull);
      expect(entete(p).avertissement, isNull, reason: 'avertissement retiré de l’impression (11/12/2026)');
      expect(textes(p).join(' '), isNot(contains('n’est pas une facture normalisée')));
      expect(rubriques(p), isNot(contains('Base normalisée MECeF')));
      expect(textes(p).join(' '), isNot(contains('Identifiant fiscal MECeF')));
      final t = entreeTicketDeFacture(enAttente(), operateur: 'Caissier');
      expect(t.proforma, isTrue);
      final lignes = lignesTicketCaisse(t).map((l) => l.brut).toList();
      expect(lignes, contains('FACTURE PRO-FORMA'));
      expect(lignes.join('|'), contains('n’est pas une facture normalisée'));
    });

    test('MECeF fermé (P0-5) : la pièce, même certifiée autrefois, s’imprime pro-forma ; le ticket aussi', () {
      final p = pieceFacture(factureNormalisee(), mecefActif: false, utilisateur: 'Caissier', edite: auj, reference: 'R');
      expect(p.titre, 'Facture pro-forma');
      expect(p.filigrane, 'Pro-forma', reason: 'le paragraphe explicatif n’est plus imprimé (11/12/2026) : le titre et le filigrane le disent');
      final t = entreeTicketDeFacture(factureNormalisee(), operateur: 'Caissier', mecefEnService: false);
      expect(t.proforma, isTrue);
    });

    test('le modèle de facture : opérateur, date, cadres ASSUREUR / ASSURÉ, colonnes, MONTANT TOTAL, parts, arrêté, signataire nommé sous la ligne', () {
      final f = {
        ...factureNormalisee(),
        'assureur': 'ASS1',
        'numeroPolice': 'POL-ESSAI',
        'partAssurance': 4000,
        'partPatient': 1000,
        'lignes': [
          {'id': 'L1', 'designation': 'Consultation', 'quantite': 1, 'prixUnitaire': 5000, 'prixNet': 5000, 'montant': 5000, 'taux': 80, 'partAssureur': 4000, 'partPatient': 1000},
        ],
      };
      final p = pieceFacture(f, utilisateur: 'Agent Essai', operateur: '12 - Agent Essai', nomAssureur: 'Compagnie Essai', edite: auj, reference: 'R');
      final e = entete(p);
      expect(e.operateur, '12 - Agent Essai');
      expect(e.cadres.map((c) => c.titre), ['Assureur', 'Assuré']);
      expect(e.cadres.first.lignes, containsAll(['Compagnie Essai', 'N° de police : POL-ESSAI']));
      final lignes = p.blocs.whereType<BlocTableau>().first.tableau;
      expect(lignes.colonnes.map((c) => c.libelle), ['Référence', 'Désignation', 'Qté', 'P.U', 'Remise', 'P.U net', 'Taux', 'Part ass.', 'Part pat.', 'Montant']);
      expect(lignes.libelleTotal, 'MONTANT TOTAL');
      expect('${lignes.colonnes[6].valeur(lignes.lignes.first)}', '80 %');
      expect(rubriques(p), containsAll(['PART ASSUREUR', 'PART ASSURÉ']));
      expect(textes(p).join(' '), contains(IdentiteImprimee.semence.formuleArrete));
      expect(p.signatures.single.nom, 'Agent Essai', reason: 'le nom du signataire sous la ligne');
      expect(p.signatures.map((s) => s.role).join(' '), isNot(contains('DAF')));
      // AIB jamais pour un patient (01/12/2026) : la facture de la caisse n'en porte aucune.
      expect(p.textesImprimes.join(' '), isNot(contains('AIB')));
    });
  });

  group('l’encaissement suit la bascule (orchestration du poste)', () {
    F piecePayable({bool emiseOuverte = false}) => {
          'id': 'F2',
          'numero': 'FN-2026-00002',
          'patient': 'AGENT Test',
          'patientCode': 'CBG/1/26',
          'date': '2026-11-06',
          'type': 'Consultation',
          'montantTTC': 5000,
          'partPatient': 5000,
          'montantPaye': 0,
          'reliquat': 5000,
          'statutPaiement': 'impayee',
          if (emiseOuverte) ...{'statutMecef': 'en_attente', 'baseMecef': 0.0},
          'lignes': [
            {
              'id': 'L1',
              'categorie': 'consultation',
              'designation': 'Consultation',
              'quantite': 1,
              'prixUnitaire': 5000,
              'partPatient': 5000,
              'statutPaiement': 'du'
            },
          ],
        };

    test('module fermé, pièce émise fermée : le versement n’écrit ni statutMecef ni baseMecef', () {
      final m = Magasin({
        'factures': [piecePayable()],
        'modulesActifs': [fermetureMecef()],
        'sessionsCaisse': [sessionEssai(utilisateur: 'Caissier')],
      })
        ..utilisateur = 'Caissier';
      final r = encaisserFacture(m, 'F2', montant: 5000, maintenant: auj);
      expect(r.restantDu, 0);
      final f = m.collection('factures').parId('F2')!;
      expect(f['statutPaiement'], 'soldee');
      expect(f.containsKey('statutMecef'), isFalse);
      expect(f.containsKey('baseMecef'), isFalse);
      expect(r.ecritures, isNotEmpty,
          reason: 'l’écriture comptable ne dépend pas de MECeF');
    });

    test('module fermé, pièce émise PENDANT l’ouverture : ses champs restent tels quels', () {
      final m = Magasin({
        'factures': [piecePayable(emiseOuverte: true)],
        'modulesActifs': [fermetureMecef()],
      })
        ..utilisateur = 'Caissier';
      encaisserFacture(m, 'F2', montant: 5000, maintenant: auj);
      final f = m.collection('factures').parId('F2')!;
      expect(f['statutMecef'], 'en_attente',
          reason: 'une pièce émise MECeF ouvert garde ses champs, jamais réécrits');
      expect(f['baseMecef'], 0.0);
      expect(f['statutPaiement'], 'soldee');
    });

    test('module rouvert (fiche archivée) : le versement reprend la tenue des champs', () {
      final m = Magasin({
        'factures': [piecePayable()],
        'modulesActifs': [fermetureMecef(statut: 'archive')],
      })
        ..utilisateur = 'Caissier';
      encaisserFacture(m, 'F2', montant: 5000, maintenant: auj);
      final f = m.collection('factures').parId('F2')!;
      // Lot L3 : le module rouvert reprend la tenue des champs fiscaux ; sans adaptateur configuré, la vente attend sa certification, SANS numéro fabriqué.
      expect(f['statutMecef'], 'en_attente');
      expect(f['codeRetour'], 'MECEF_NON_CONFIGURE');
      expect(f['numeroMecef'], isNull);
      expect(f['baseMecef'], 5000);
    });
  });

  group('l’identité des pièces de caisse se lit sur IdentiteClinique (P0-2)', () {
    test('le reçu nomme la clinique en vigueur, jamais une valeur recopiée', () {
      final p = pieceRecu(factureNormalisee(),
          utilisateur: 'Caissier', edite: auj, reference: 'REF-1');
      final t = textes(p).join(' ');
      expect(t, contains(IdentiteClinique.nom));
      expect(traceOrigine(t), isNull);
    });

    test('l’engagement de paiement nomme la clinique en vigueur', () {
      final p = pieceEngagement({
        ...factureNormalisee(),
        'reliquat': 5000,
        'engagement': {'montant': 5000, 'tranches': 2, 'modalite': 'echeancier', 'date': '2026-11-06'},
      }, utilisateur: 'Comptable', edite: auj, reference: 'REF-2');
      final t = textes(p).join(' ');
      expect(t, contains(IdentiteClinique.nom));
      expect(traceOrigine(t), isNull);
    });
  });
}
