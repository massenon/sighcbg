import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';
import 'rhb_aide.dart';

/// L'ÉQUIPE DU SURVEILLANT et le PLANNING PERSONNALISÉ à l'écran (BF et AW, 23/11/2026) : la liste du personnel limitée à l'équipe (plusieurs services, sans lui-même) avec la paie
/// masquée au domaine, le cliquet des champs de la fiche (aucun champ de paie non classé), la définition et l'application du modèle depuis la fiche. Agents FICTIFS.
final _lundi = DateTime(2026, 11, 23, 10);

Magasin _magasin({bool surveillant = true, List<String> services = const ['Maternité']}) {
  final m = magasinRhb();
  final p = m.collection('personnel');
  p.inserer({'id': 'EQ1', 'statut': 'actif', 'nomComplet': 'AGENT Soins Fictif', 'nom': 'AGENT', 'prenom': 'Soins', 'matricule': '1', 'fonction': 'infirmier', 'service': 'Soins infirmiers', 'poste': 'Infirmier', 'categorie': 'B', 'salaireBase': 80001, 'cnss': '55443322', 'dateEmbauche': '2019-03-02'}, prefixe: 'EMP');
  p.inserer({'id': 'EQ2', 'statut': 'actif', 'nomComplet': 'AGENT Maternite Fictif', 'nom': 'AGENT', 'prenom': 'Maternite', 'matricule': '2', 'fonction': 'infirmier', 'service': 'Maternité', 'poste': 'Infirmier', 'categorie': 'B', 'salaireBase': 80002}, prefixe: 'EMP');
  p.inserer({'id': 'EQ3', 'statut': 'actif', 'nomComplet': 'AGENT Compta Fictif', 'nom': 'AGENT', 'prenom': 'Compta', 'matricule': '3', 'fonction': 'comptable', 'service': 'Comptabilité', 'poste': 'Comptable', 'categorie': 'B', 'salaireBase': 80003}, prefixe: 'EMP');
  if (surveillant) {
    final nom = agentDemonstration('surveillant', nom: donneesNav.matrice.libelle('surveillant')).nom;
    p.inserer({'id': 'EQS', 'statut': 'actif', 'nomComplet': nom, 'nom': 'SURV', 'prenom': 'Fictif', 'matricule': '9', 'fonction': 'infirmier', 'service': 'Soins infirmiers', 'servicesEquipe': services, 'poste': 'Surveillant', 'categorie': 'B', 'salaireBase': 99999}, prefixe: 'EMP');
  }
  return m;
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  test('CLIQUET : chaque champ du formulaire du personnel est CLASSÉ (visible, paie ou technique) ; ceux qui touchent à la paie sont classés « paie »', () {
    final src = File('lib/modules/m10/rha_personnel.dart').readAsStringSync();
    final champs = {for (final m in RegExp(r"ChampDef\(\s*nom: '(\w+)'").allMatches(src)) m.group(1)!};
    expect(champs, containsAll(['matricule', 'nom', 'salaireBase', 'cnss', 'categorie', 'dateEmbauche']), reason: 'le test lit bien le formulaire');
    expect(champsPersonnelNonClassesRh(champs), isEmpty,
        reason: 'un champ ajouté au formulaire du personnel doit être classé dans fiche_equipe.dart : visible (liste blanche), paie ou technique');
    for (final c in champs) {
      if (RegExp(r'salaire|cnss|assurance|prime|retenue|categorie|embauche', caseSensitive: false).hasMatch(c)) {
        expect(classeChampPersonnelRh(c), 'paie', reason: 'le champ « $c » touche à la paie : il ne peut pas être visible de l’équipe');
      }
    }
  });

  group('la liste du personnel du Surveillant', () {
    casM14('seuls les agents de SES services, sans lui-même ; catégorie, ancienneté, CNSS et salaire « réservé »', (t) async {
      final m = _magasin();
      await ouvrirM14(t, m, 'm10-personnel', horloge: _lundi, role: 'surveillant');
      final txt = texteAffiche(t);
      expect(txt.contains('agentsoinsfictif'), isTrue, reason: 'son service');
      expect(txt.contains('agentmaternitefictif'), isTrue, reason: 'son second service');
      expect(txt.contains('agentcomptafictif'), isFalse, reason: 'hors équipe : absent');
      expect(txt.contains('survfictif'), isFalse, reason: 'lui-même : absent');
      for (final secret in ['80001', '80 001', '55443322']) {
        expect(txt.contains(secret.replaceAll(' ', '')), isFalse, reason: '« $secret » ne fuit pas');
      }
      expect(find.text('réservé'), findsWidgets);
    });

    casM14('l’administrateur lit tout le personnel, sans périmètre d’équipe', (t) async {
      final m = _magasin();
      await ouvrirM14(t, m, 'm10-personnel', horloge: _lundi);
      final txt = texteAffiche(t);
      expect(txt.contains('agentcomptafictif'), isTrue);
      expect(txt.contains('agentsoinsfictif'), isTrue);
    });
  });

  group('le planning personnalisé depuis la fiche', () {
    Future<void> ouvrir(WidgetTester t, Magasin m, {String role = 'surveillant'}) async {
      await ouvrirM14(t, m, 'm10-employe-profil', horloge: _lundi, role: role);
      t.widget<FormulaireSigh>(find.byType(FormulaireSigh).first).controleur.poser('agent', 'EQ1');
      await t.pump(const Duration(milliseconds: 300));
      await toucherM14(t, find.text('Planning individuel').last);
    }

    casM14('le Surveillant définit le modèle de la semaine d’un agent de son équipe, puis l’applique : vacations VALIDÉES, jour occupé conservé', (t) async {
      final m = _magasin();
      // Un jour déjà occupé par une vacation validée : jamais écrasé.
      m.collection('planning').inserer(
          {'id': 'OCC1', 'statut': 'validee', 'validationEtat': 'validee', 'date': '2026-11-30', 'type': 'garde_soins', 'employeId': 'EQ1', 'employe': 'AGENT Soins Fictif', 'fonction': 'infirmier', 'service': 'Soins infirmiers'},
          prefixe: 'PLN');
      await ouvrir(t, m);
      expect(find.byKey(const Key('ppe:carte')), findsOneWidget);
      await toucherM14(t, find.byKey(const Key('ppe:definir:hebdomadaire')));
      final ctl = t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;
      ctl.poser('dateEffet', '2026-11-23');
      ctl.poser('j1', 'garde_soins');
      ctl.poser('j3', 'garde_soins');
      ctl.poser('motif', 'Horaire adapté (fictif)');
      await t.pump();
      await toucherM14(t, find.byKey(const Key('ppe:enregistrer-modele')));
      final v = m.collection('planningsPersonnalises').toutes;
      expect(v, hasLength(1));
      expect([v.single['periodicite'], v.single['dateEffet'], v.single['jours']], [
        'hebdomadaire',
        '2026-11-23',
        [
          {'jour': 1, 'type': 'garde_soins'},
          {'jour': 3, 'type': 'garde_soins'}
        ]
      ]);

      await toucherM14(t, find.byKey(const Key('ppe:appliquer')));
      final c2 = t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;
      c2.poser('du', '2026-11-30');
      c2.poser('au', '2026-12-06');
      await t.pump();
      await toucherM14(t, find.byKey(const Key('ppe:apercu-bouton')));
      expect(find.byKey(const Key('ppe:apercu')), findsOneWidget);
      expect(m.collection('planning').toutes.where((x) => x['employeId'] == 'EQ1'), hasLength(1), reason: 'l’aperçu n’écrit rien');
      await toucherM14(t, find.byKey(const Key('ppe:appliquer-bouton')));
      final posees = m.collection('planning').toutes.where((x) => x['employeId'] == 'EQ1' && x['id'] != 'OCC1').toList();
      expect(posees.map((x) => x['date']), ['2026-12-02']);
      expect(posees.single['validationEtat'], 'validee', reason: 'validée par celui qui applique');
      expect(m.collection('planning').parId('OCC1')!['type'], 'garde_soins');
      expect(find.textContaining('Non posés, jamais écrasés'), findsOneWidget, reason: 'le jour occupé est dit et nommé');
      expect(find.textContaining('JOUR_OCCUPE'), findsOneWidget);
    });

    casM14('hors équipe, les commandes du planning personnalisé sont ABSENTES (jamais grisées)', (t) async {
      final m = _magasin(services: const []);
      m.collection('personnel').mettreAJour('EQS', {'service': 'Comptabilité'});
      await ouvrir(t, m);
      expect(find.byKey(const Key('ppe:definir:hebdomadaire')), findsNothing);
      expect(find.byKey(const Key('ppe:appliquer')), findsNothing);
      expect(find.byKey(const Key('ppe:perimetre')), findsOneWidget);
    });
  });
}
