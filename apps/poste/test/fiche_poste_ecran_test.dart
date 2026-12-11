import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm10_aide.dart';

/// LA FICHE DE POSTE : CRÉATION ET ÉDITION (Direction, 29/11/2026) : le formulaire suit les quatre parties du document remis ; les missions se saisissent par blocs (intitulé, activités, résultats attendus,
/// un par ligne), les activités sont numérotées en continu, et la fiche se rouvre avec ses blocs. Données d'ESSAI : aucun contenu d'une clinique réelle.
void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  testWidgets('création avec deux missions : les blocs deviennent la liste des missions, les activités sont numérotées en continu', (t) async {
    final m = poste({'fichesPoste': []});
    await ouvrir(t, m, 'm10-fiches-poste');
    final col = m.collection('fichesPoste');
    await cliquer(t, find.widgetWithText(BoutonSigh, 'Nouvelle fiche de poste').first);
    // Sans mission choisie, aucun bloc de mission n'est proposé.
    expect(find.textContaining('Mission 1 — intitulé'), findsNothing);
    poser(t, {
      'intitule': 'Responsable d’essai',
      'rattachement': 'Service d’essai',
      'niveauN': 'Exécutant',
      'niveauSup': 'Direction',
      'statutTitulaire': 'Employé',
      'textes': '- Convention collective\n- Contrat de travail',
      'resume': 'Contrôler et rendre compte.',
      'nbMissions': '2',
    });
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Mission 1 — intitulé'), findsOneWidget);
    expect(find.textContaining('Mission 2 — intitulé'), findsOneWidget);
    expect(find.textContaining('Mission 3 — intitulé'), findsNothing, reason: 'autant de blocs que de missions choisies');
    poser(t, {
      'm1_libelle': 'Contrôler le personnel',
      'm1_activites': 'Contrôler les soins\nVérifier les registres',
      'm1_resultats': '100 % des registres sont contrôlés',
      'm2_libelle': 'Participer aux soins',
      'm2_activites': 'Faire la visite des patients',
      'relationsInternesEntites': 'Direction',
      'relationsInternesMoyens': 'Mails',
      'diplomes': 'Diplôme d’État',
    });
    await t.tap(find.widgetWithText(BoutonSigh, 'Créer'));
    await t.pump(const Duration(milliseconds: 500));

    expect(col.actives, hasLength(1));
    final f = col.actives.first;
    expect(f['intitule'], 'Responsable d’essai');
    expect(f['statutTitulaire'], 'Employé');
    expect(f['statut'], 'actif', reason: 'l\'état de la fiche n\'est plus écrasé par le statut du titulaire');
    expect(f['redigee'], isTrue);
    final missions = (f['missions'] as List).cast<Map>();
    expect(missions.map((x) => x['mission']), ['Contrôler le personnel', 'Participer aux soins']);
    expect(missions[0]['activites'], ['Contrôler les soins', 'Vérifier les registres']);
    expect(missions[0]['indicateurs'], ['100 % des registres sont contrôlés']);
    expect(missions[1]['indicateurs'], isEmpty);
    expect(f.containsKey('nbMissions'), isFalse, reason: 'les champs d\'aide à la saisie ne sont pas gardés');
    expect(f.keys.any((k) => RegExp(r'^m\d+_').hasMatch(k)), isFalse);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('édition : la fiche se rouvre avec ses missions en blocs ; un ancien statut du titulaire est repris, jamais un état de fiche', (t) async {
    final m = poste({
      'fichesPoste': [
        {
          'id': 'FDP1',
          'intitule': 'Poste d’essai',
          'rattachement': 'Direction',
          'statut': 'Employé',
          'resume': 'Résumé.',
          'relationsInternes': 'Direction\nSecteur soins',
          'missions': [
            {'mission': 'Mission un', 'activites': ['Activité A', 'Activité B'], 'indicateurs': ['Indicateur 1']},
            {'mission': 'Mission deux', 'activites': ['Activité C'], 'indicateurs': []},
          ],
          'redigee': true,
        }
      ]
    });
    await ouvrir(t, m, 'm10-fiches-poste');
    await cliquer(t, find.byTooltip('Modifier').first);
    final ctl = formulaire(t);
    expect(ctl['nbMissions'], '2');
    expect(ctl['m1_libelle'], 'Mission un');
    expect(ctl['m1_activites'], 'Activité A\nActivité B');
    expect(ctl['m1_resultats'], 'Indicateur 1');
    expect(ctl['m2_libelle'], 'Mission deux');
    expect(ctl['statutTitulaire'], 'Employé', reason: 'repris de l\'ancien champ `statut`');
    expect(ctl['relationsInternesEntites'], 'Direction\nSecteur soins', reason: 'repli sur le champ d\'avant la description structurée');
    // Une mission de plus : un troisième bloc apparaît, enregistré avec les autres.
    poser(t, {'nbMissions': '3'});
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Mission 3 — intitulé'), findsOneWidget);
    poser(t, {'m3_libelle': 'Mission trois', 'm3_activites': 'Activité D', 'resume': 'Résumé modifié.'});
    await t.tap(find.widgetWithText(BoutonSigh, 'Enregistrer'));
    await t.pump(const Duration(milliseconds: 500));
    final f = m.collection('fichesPoste').actives.first;
    final missions = (f['missions'] as List).cast<Map>();
    expect(missions.map((x) => x['mission']), ['Mission un', 'Mission deux', 'Mission trois']);
    expect(missions[2]['activites'], ['Activité D']);
    expect(f['resume'], 'Résumé modifié.');
    await t.pump(const Duration(seconds: 10));
  });
}
