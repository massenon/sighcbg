import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

String delta(List<Object> ops) => jsonEncode(ops);

void main() {
  group('le jeu fermé de variables', () {
    test('clés uniques, jetons {{cle}}, aperçu pour chacune', () {
      final cles = patVariablesCertificat.map((v) => v.cle).toList();
      expect(cles.toSet().length, cles.length);
      for (final k in [
        'patient_nom',
        'patient_prenom',
        'patient_date_naissance',
        'patient_sexe',
        'patient_adresse',
        'patient_profession',
        'date_jour',
        'date_examen',
        'medecin_signataire',
        'medecin_titre',
        'medecin_numero_ordre',
        'clinique_nom',
        'clinique_adresse',
        'clinique_ville',
        'piece_numero',
        'motif',
        'duree_arret'
      ]) {
        expect(cles, contains(k));
      }
      expect(patVariablesCertificat.first.jeton, '{{patient_nom}}');
      expect(patExemplesVariables().keys.toSet(), cles.toSet());
    });

    test('VARIABLE_INCONNUE : une variable hors du jeu est refusée à l’enregistrement du modèle', () {
      final corps = delta([
        {'insert': 'Je certifie que {{patient_nom}} a une {{tension_arterielle}}.\n'}
      ]);
      final r = patRefusVariablesInconnues(corps);
      expect(r!.code, codeVariableInconnue);
      expect(r.motif, contains('{{tension_arterielle}}'));
      expect(r.motif, startsWith('Variable(s) inconnue(s) : {{tension_arterielle}} '), reason: 'seule la variable inconnue est nommée comme inconnue');
      expect(RegExp(r'\{\{patient_nom\}\} \(la plus proche').hasMatch(r.motif), isFalse);
      final m = patRefusModeleRiche(trameId: null, corps: corps, motif: 'x', dateEffet: '2026-11-24', aujourdhui: '2026-11-24');
      expect(m!.code, codeVariableInconnue);
    });

    test('VARIABLE_INCONNUE (Direction, 25/11/2026) : le refus dit LAQUELLE et propose la plus proche du moteur', () {
      final r = patRefusVariablesInconnues(delta([
        {'insert': 'Je soussigné {{medecin_signatair}} certifie que {{patien_nom}} et {{duree_arrets}}.\n'}
      ]))!;
      expect(r.motif, contains('{{medecin_signatair}} (la plus proche : {{medecin_signataire}}, « Médecin signataire »)'));
      expect(r.motif, contains('{{patien_nom}} (la plus proche : {{patient_nom}}'));
      expect(r.motif, contains('{{duree_arrets}} (la plus proche : {{duree_arret}}'));
      expect(r.geste, contains('Variables à utiliser'));
      // la proposition vient du MOTEUR : chaque variable du jeu est sa propre plus proche
      for (final v in patVariablesCertificat) {
        expect(patVariableLaPlusProche(v.cle), same(v));
        expect(patVariableLaPlusProche(v.cle.toUpperCase()), same(v), reason: 'casse ignorée');
      }
    });

    test('chaque variable dit CE QU’ELLE INSÈRE (origine lue du moteur) et porte un exemple fictif', () {
      for (final v in patVariablesCertificat) {
        expect(v.insere, startsWith(v.libelle), reason: v.cle);
        expect(v.exemple.trim(), isNotEmpty, reason: v.cle);
      }
      expect(patVariableCertificat('motif')!.insere, contains('saisi(e) par l’agent'));
      expect(patVariableCertificat('patient_nom')!.insere, contains('dossier du patient'));
    });

    test('un modèle recevable : motif obligatoire, date non passée, texte non vide, variables du jeu', () {
      final ok = delta([
        {'insert': '{{patient_nom_complet}} né(e) le {{patient_date_naissance}}.\n'}
      ]);
      expect(patRefusModeleRiche(trameId: null, corps: ok, motif: 'Création', dateEffet: '2026-11-24', aujourdhui: '2026-11-24'), isNull);
      expect(patRefusModeleRiche(trameId: null, corps: ok, motif: ' ', dateEffet: '2026-11-24', aujourdhui: '2026-11-24')!.code, codeModeleMotifRequis);
      expect(patRefusModeleRiche(trameId: null, corps: ok, motif: 'x', dateEffet: '2026-11-23', aujourdhui: '2026-11-24')!.code, codeModeleDatePassee);
      expect(patRefusModeleRiche(trameId: null, corps: '', motif: 'x', dateEffet: '2026-11-24', aujourdhui: '2026-11-24')!.code, codeModeleVide);
      expect(patRefusModeleRiche(trameId: null, corps: 'pas du json', motif: 'x', dateEffet: '2026-11-24', aujourdhui: '2026-11-24')!.code, codeTexteRicheJson);
    });

    test('un type à trame : jetons de la trame permis, mentions saisies obligatoires', () {
      final sans = delta([
        {'insert': 'Repos pour {{patient_nom}}.\n'}
      ]);
      expect(patRefusModeleRiche(trameId: 'repos', corps: sans, motif: 'x', dateEffet: '2026-11-24', aujourdhui: '2026-11-24')!.code, codeModeleJetonManquant);
      final avec = delta([
        {'insert': '{praticien} certifie que {patient} ({{patient_sexe}}) doit se reposer {duree} jour(s) dès le {dateDebut}.\n'}
      ]);
      expect(patRefusModeleRiche(trameId: 'repos', corps: avec, motif: 'x', dateEffet: '2026-11-24', aujourdhui: '2026-11-24'), isNull);
      final inconnu = delta([
        {'insert': '{praticien} {patient} {duree} {dateDebut} {truc}\n'}
      ]);
      expect(patRefusModeleRiche(trameId: 'repos', corps: inconnu, motif: 'x', dateEffet: '2026-11-24', aujourdhui: '2026-11-24')!.code, codeModeleJetonInconnu);
    });
  });

  group('le rendu à la délivrance', () {
    final patient = {'nom': 'TESTEUR', 'prenom': 'Prénom', 'sexe': 'F', 'dateNaissance': '1990-03-12', 'adresse': 'Quartier Test'};
    Map<String, String?> valeurs({Map<String, Object?> saisies = const {}, Map<String, Object?>? medecin}) => patValeursVariables(
        patient: patient,
        medecin: medecin,
        nomMedecin: 'Dr TEST Paul',
        reference: 'CMR n°1/1/CBG/DG-DE/2026',
        dateDelivrance: '2026-11-24',
        clinique: (nom: 'CLINIQUE TEST', adresse: 'Rue Test, Ville', ville: 'Ville'),
        saisies: saisies);

    test('valeurs réelles, dates en français, sexe en toutes lettres, rien d’inventé', () {
      final v = valeurs();
      expect(v['patient_nom_complet'], 'TESTEUR Prénom');
      expect(v['patient_date_naissance'], '12/03/1990');
      expect(v['patient_sexe'], 'féminin');
      expect(v['date_jour'], '24/11/2026');
      expect(v['patient_profession'], isNull);
      expect(v['medecin_numero_ordre'], isNull);
      expect(v['motif'], isNull);
    });

    test('N° d’Ordre : lu du soignant (paramètre numeroOrdre), JAMAIS du numéro d’agent au registre du personnel', () {
      expect(valeurs(medecin: {'numeroOrdre': 'REG-AGENT-7'})['medecin_numero_ordre'], isNull);
      final v = patValeursVariables(
          patient: patient,
          medecin: {'numeroOrdre': 'REG-AGENT-7'},
          numeroOrdre: 'ORD-ESSAI-1',
          nomMedecin: 'Dr TEST Paul',
          reference: 'R',
          dateDelivrance: '2026-11-24',
          clinique: (nom: 'CLINIQUE TEST', adresse: 'Rue Test, Ville', ville: 'Ville'));
      expect(v['medecin_numero_ordre'], 'ORD-ESSAI-1');
    });

    test('VARIABLE_SANS_VALEUR : une donnée qui manque refuse la délivrance, sans rien rendre', () {
      final corps = delta([
        {'insert': '{{patient_nom}} exerce comme {{patient_profession}}, n° d’ordre {{medecin_numero_ordre}}.\n'}
      ]);
      final r = patRendreContenuRiche(corps, valeurs());
      expect(r.refus!.code, codeVariableSansValeur);
      expect(r.refus!.motif, contains('Profession du patient'));
      expect(r.refus!.motif, contains('Numéro d’ordre du médecin'));
      expect(r.riche, isNull);
    });

    test('le rendu garde la mise en forme et copie les valeurs ; un texte rendu ne change plus', () {
      final corps = delta([
        {'insert': 'Motif : '},
        {
          'insert': '{{motif}}',
          'attributes': {'bold': true}
        },
        {'insert': ', durée {{duree_arret}} jour(s).\n'}
      ]);
      final r = patRendreContenuRiche(corps, valeurs(saisies: {'motif': 'grippe', 'duree_arret': '3'}));
      expect(r.refus, isNull);
      final ops = jsonDecode(r.riche!) as List;
      expect(ops[1], {
        'insert': 'grippe',
        'attributes': {'bold': true}
      });
      expect(r.brut, 'Motif : grippe, durée 3 jour(s).');
      // Une autre valeur plus tard ne touche pas le texte déjà rendu (il est copié).
      final autre = patRendreContenuRiche(corps, valeurs(saisies: {'motif': 'angine', 'duree_arret': '5'}));
      expect(autre.brut, isNot(r.brut));
      expect(jsonDecode(r.riche!), ops);
    });

    test('les jetons {champ} d’une trame sont rendus après les variables', () {
      final corps = delta([
        {'insert': '{praticien} certifie que {patient} ({{patient_sexe}}) : {duree} jour(s) dès le {dateDebut}.\n'}
      ]);
      final r = patRendreContenuRiche(corps, valeurs(), jetons: {'praticien': 'Dr TEST Paul', 'patient': 'TESTEUR Prénom', 'duree': '3', 'dateDebut': '2026-11-25'});
      expect(r.brut, 'Dr TEST Paul certifie que TESTEUR Prénom (féminin) : 3 jour(s) dès le 25/11/2026.');
    });

    test('l’aperçu emploie des valeurs d’exemple fictives', () {
      final corps = delta([
        {'insert': '{{patient_nom}} / {{clinique_nom}}\n'}
      ]);
      final r = patRendreVariables(corps, patExemplesVariables());
      expect(r.complet, isTrue);
      expect(jsonDecode(r.json)[0]['insert'], contains('EXEMPLE'));
    });

    test('un corps plus ancien (texte simple) n’est pas un texte riche', () {
      expect(patCorpsEstRiche('Je soussigné {praticien}'), isFalse);
      expect(patCorpsEstRiche(texteRicheDepuisTexte('Je soussigné {praticien}')), isTrue);
      final versions = [
        {
          'trame': 'TPCX',
          'statut': 'actif',
          'version': 1,
          'dateEffet': '2026-11-01',
          'corps': delta([
            {'insert': 'Texte {{patient_nom}}\n'}
          ])
        }
      ];
      expect(patCorpsRicheEnVigueur('TPCX', versions, '2026-11-24'), isNotNull);
      expect(patCorpsRicheEnVigueur('TPCX', versions, '2026-10-31'), isNull);
      expect(patCleModele('TPC02', null), 'TPC02');
      expect(patCleModele('TPC17', 'repos'), 'repos');
    });
  });

  group('les réglages d’un type de pièce', () {
    test('signataire : exigé sauf indication contraire ; délai : aucun sauf indication', () {
      expect(patExigeSignataire({}), isTrue);
      expect(patExigeSignataire({'exigeSignataire': false}), isFalse);
      expect(patExigeSignataire({'exigeSignataire': true}), isTrue);
      expect(patDelaiValiditeJours({}), isNull);
      expect(patDelaiValiditeJours({'delaiValiditeJours': 30}), 30);
      expect(patDelaiValiditeJours({'delaiValiditeJours': '15'}), 15);
      expect(patFinValidite('2026-11-24', 30), '2026-12-23');
      expect(patFinValidite('2026-11-24', null), isNull);
    });
    test('refus nommés', () {
      expect(patRefusTypePiece({'sigle': 'X', 'libelle': 'Y', 'direction': 'DA'}), isNull);
      expect(patRefusTypePiece({'sigle': '', 'libelle': 'Y', 'direction': 'DA'})!.code, codeTypePieceNomRequis);
      expect(patRefusTypePiece({'sigle': 'X', 'libelle': 'Y', 'direction': 'DA', 'delaiValiditeJours': '0'})!.code, codeTypePieceDelaiInvalide);
      expect(patRefusSignataire({'exigeSignataire': true}, '')!.code, codeTypePieceSignataireRequis);
      expect(patRefusSignataire({'exigeSignataire': false}, ''), isNull);
    });
  });

  group('la table des boutons du héros', () {
    final manifeste = File('../referentiels/data/manifeste.json').readAsStringSync();
    // Écrans AJOUTÉS par le poste au manifeste engendré (`DonneesNavigation.ecransAjoutes`) : absents du fichier engendré, présents à l'exécution (24/11/2026 : fiche prescripteur).
    // + 24/11/2026 (module RH, lot 3) : « Affectation de poste ».
// + 24/11/2026 (module RH, lot 4) : « Propositions à valider », « Grille salariale » et l'import de la grille.
    const ajoutesParLePoste = {'m14-soignant-fiche', 'm10-affectations', 'pil-stats-rh', 'm3-bloc-dossier', 'm3-poste-soins', 'm3-bloc-programmation', 'm10-remunerations-a-valider', 'm10-grille-salariale', 'imp-grille-salariale'};
    bool existe(String id) => ajoutesParLePoste.contains(id) || manifeste.contains('"id": "$id"');

    test('au plus trois boutons par écran, tous vers un écran ou un jeu qui existe', () {
      for (final e in boutonsHerosParEcran.entries) {
        expect(existe(e.key), isTrue, reason: 'écran inconnu : ${e.key}');
        expect(e.value.length, lessThanOrEqualTo(boutonsHerosMax), reason: e.key);
        for (final b in e.value) {
          switch (b.type) {
            case TypeBoutonHero.ecran:
              expect(existe(b.cible!), isTrue, reason: '${e.key} vers ${b.cible}');
            case TypeBoutonHero.importer:
              final j = jeuImportParId(b.cible!);
              expect(j, isNotNull, reason: '${e.key} : jeu ${b.cible}');
              expect(existe(j!.ecran), isTrue, reason: 'écran d’import ${j.ecran}');
            case TypeBoutonHero.nouveau:
              expect(b.libelle, isNotEmpty);
          }
        }
      }
    });

    test('« Certificats et attestations » : types, tarifs, nouvelle pièce', () {
      final l = boutonsHerosEcran('m1-pieces');
      expect(l.map((b) => b.cible), ['cfg-types-piece', 'cfg-certificats', null]);
      expect(l.last.type, TypeBoutonHero.nouveau);
      expect(boutonsHerosEcran('cfg-types-piece').map((b) => b.cible), contains('m1-pieces'));
    });

    test('« Importer » est dans la table des écrans qui hébergent les jeux de référence', () {
      final jeuxVises = {
        for (final l in boutonsHerosParEcran.values)
          for (final b in l)
            if (b.type == TypeBoutonHero.importer) jeuImportParId(b.cible!)!.id
      };
      for (final id in ['tarifs', 'analyses', 'produits', 'fournisseurs', 'assureurs', 'plan-comptable', 'soldes-ouverture', 'patients', 'personnel']) {
        expect(jeuxVises, contains(id));
      }
    });
  });
}
