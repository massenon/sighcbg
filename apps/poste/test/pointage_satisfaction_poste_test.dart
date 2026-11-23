import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/pointage_vacation_poste.dart';
import 'package:sigh_poste/donnees/satisfaction_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m13/qual_commun.dart';

import 'aide_polices.dart';
import 'aide_qualite.dart';

/// Pointage rapproché des vacations, export vers la paie, modération des commentaires et appréciation du personnel (23/11/2026) AU POSTE : ce qui est lu en base, écrit,
/// journalisé, refusé. Les règles chiffrées sont rejouées par `packages/domaine/test/pointage_vacation_test.dart` et `qual_rapports_test.dart`.
final jour = DateTime(2026, 8, 16, 10);

Fiche vac(String id, String employe, String date, {String type = 'permanence'}) => {'id': id, 'statut': 'actif', 'employeId': employe, 'date': date, 'type': type, 'validationEtat': 'validee'};
Fiche pres(String id, String employe, String date, String arr, String? dep, {String validation = 'valide'}) =>
    {'id': id, 'statut': 'actif', 'employeId': employe, 'date': date, 'etat': 'present', 'heureArrivee': arr, if (dep != null) 'heureDepart': dep, 'validationEtat': validation};

Magasin magasinPointage() => magasinDe({
      'personnel': [
        {'id': 'E1', 'statut': 'actif', 'nomComplet': 'Agent Un', 'matricule': 'M1', 'service': 'Soins', 'fonction': 'infirmier', 'salaireBase': 173330},
        {'id': 'E2', 'statut': 'actif', 'nomComplet': 'Agent Deux', 'matricule': 'M2', 'service': 'Maternité', 'fonction': 'infirmier', 'salaireBase': 173330},
      ],
      'planning': [
        vac('V1', 'E1', '2026-08-10'),
        vac('V2', 'E1', '2026-08-11'),
        vac('V3', 'E1', '2026-08-12'),
        vac('V4', 'E1', '2026-08-13'),
        vac('V5', 'E2', '2026-08-10'),
        {...vac('V6', 'E2', '2026-08-11'), 'validationEtat': 'a_valider'},
      ],
      'presences': [
        pres('P1', 'E1', '2026-08-10', '08:00', '19:00'), // 60 minutes de plus
        pres('P2', 'E1', '2026-08-11', '08:40', '18:00'), // retard de 40
        pres('P4', 'E1', '2026-08-13', '08:00', '18:00', validation: 'a_valider'),
        pres('P5', 'E2', '2026-08-10', '08:00', '18:45'), // 45 minutes de plus
      ],
    });

PointageVacationPoste pointage(Magasin m, String role) => PointageVacationPoste(m, auteur: () => 'Essai', role: role, horloge: () => jour);
SatisfactionPoste satisfaction(Magasin m, String role) => SatisfactionPoste(m, auteur: () => 'Essai', role: role, horloge: () => jour);

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('pointage rapproché des vacations au poste', () {
    test('les écarts viennent du planning VALIDÉ : retard, heures supplémentaires, absence non justifiée, pointage à valider ; une vacation non validée ne se rapproche pas', () {
      final m = magasinPointage();
      final l = pointage(m, 'surveillant').ecarts('2026-08-10', '2026-08-14');
      EcartPointage e(String agent, String date) => l.firstWhere((x) => x.agentId == agent && x.date == date);
      expect(e('E1', '2026-08-10').minutesSup, 60);
      expect(e('E1', '2026-08-10').code, ptEcartConforme);
      expect(e('E1', '2026-08-11').code, ptEcartRetard);
      expect(e('E1', '2026-08-11').minutesRetard, 40);
      expect(e('E1', '2026-08-12').code, ptEcartAbsenceNonJustifiee);
      expect(e('E1', '2026-08-13').code, ptEcartAValider);
      expect(e('E1', '2026-08-13').compte, isFalse);
      expect(l.where((x) => x.agentId == 'E2' && x.date == '2026-08-11'), isEmpty, reason: 'vacation « à valider » : rien à rapprocher');
      expect(pointage(m, 'surveillant').ecarts('2026-08-10', '2026-08-14', service: 'Maternité').map((x) => x.agentId).toSet(), {'E2'});
    });

    test('les règles se lisent en base : une tolérance réglée par une version datée change le verdict', () {
      final m = magasinPointage();
      final defaut = pointage(m, 'surveillant').regles();
      expect([defaut.toleranceRetardMin, defaut.toleranceDepartMin, defaut.seuilHeuresSupMin, defaut.majorationPct], [10, 10, 30, 25]);
      m.collection('parametres').inserer({
        'id': 'PAR-T', 'statut': 'actif', 'cle': clePointageToleranceRetard, 'famille': 'planning', 'type': 'entier', 'valeur': 60, 'defaut': 10, 'dateEffet': '2026-01-01', 'version': 1, 'auteur': 'Essai'
      });
      expect(pointage(m, 'surveillant').regles().toleranceRetardMin, 60);
      expect(pointage(m, 'surveillant').ecarts('2026-08-10', '2026-08-14').firstWhere((x) => x.date == '2026-08-11').code, ptEcartConforme, reason: '40 minutes de retard sous la tolérance de 60');
    });

    test('l\'export crée UNE déclaration non validée par agent payé, sans doublon, journalisée ; un rôle sans le geste est refusé en le nommant', () {
      final m = magasinPointage();
      final refus = pointage(m, 'caissier').exporterVersPaie(2026, 8);
      expect([refus['ok'], refus['code']], [false, 'EXPORT_PAIE_RESERVE']);
      expect(m.collection('heuresSup').toutes, isEmpty);

      final r = pointage(m, 'surveillant').exporterVersPaie(2026, 8);
      expect([r['ok'], r['crees'], r['misesAJour'], r['periode']], [true, 2, 0, 'Août 2026']);
      final hs = m.collection('heuresSup').actives;
      final e1 = hs.firstWhere((x) => x['employeId'] == 'E1');
      expect([e1['heures'], e1['valide'], e1['origine'], e1['periode']], [1, false, 'pointage', 'Août 2026']);
      expect(e1['montant'], 1 * paiTauxHoraire(173330, 25));
      expect(hs.firstWhere((x) => x['employeId'] == 'E2')['heures'], 0.75);
      expect('${e1['reference']}', isNotEmpty);
      expect(hs.map((x) => x['reference']).toSet().length, 2, reason: 'deux références distinctes');
      expect([for (final x in m.collection('audit').toutes) x['action']], contains('Heures du pointage proposées à la paie'));

      final encore = pointage(m, 'rh').exporterVersPaie(2026, 8);
      expect([encore['crees'], encore['misesAJour']], [0, 0], reason: 'rien ne change : aucun doublon');
      expect(m.collection('heuresSup').actives.length, 2);

      // Une présence validée en plus : la déclaration non validée est mise à jour ; validée par la paie, elle ne bouge plus.
      m.collection('presences').inserer(pres('P9', 'E1', '2026-08-12', '08:00', '19:00'));
      final maj = pointage(m, 'rh').exporterVersPaie(2026, 8);
      expect([maj['crees'], maj['misesAJour']], [0, 1]);
      expect(m.collection('heuresSup').actives.firstWhere((x) => x['employeId'] == 'E1')['heures'], 2);
      m.collection('heuresSup').mettreAJour(e1['id'], {'valide': true});
      m.collection('presences').inserer(pres('P10', 'E1', '2026-08-11', '08:00', '19:00'));
      final fige = pointage(m, 'rh').exporterVersPaie(2026, 8);
      expect((fige['ignores'] as List).map((x) => (x as Map)['code']), contains('HEURES_DEJA_VALIDEES'));
    });

    test('le point d\'entrée d\'un lecteur : une ligne « biometrie » devient une présence à valider ; une source inconnue est refusée', () {
      final m = magasinPointage();
      final ok = pointage(m, 'surveillant').deposerLigneLecteur({'source': 'biometrie', 'matricule': 'M2', 'date': '2026-08-14', 'heureArrivee': '08:05'});
      expect(ok['ok'], isTrue);
      final f = m.collection('presences').parId(ok['presenceId'])!;
      expect([f['origine'], f['source'], f['validationEtat'], f['employeId']], ['biometrie', 'biometrie', 'a_valider', 'E2']);
      expect(compteRh('presences', f), isFalse);
      expect(pointage(m, 'surveillant').deposerLigneLecteur({'source': 'iris', 'matricule': 'M2', 'date': '2026-08-14', 'heureArrivee': '08:05'})['code'], 'SOURCE_POINTAGE_INCONNUE');
      expect(pointage(m, 'surveillant').deposerLigneLecteur({'source': 'biometrie', 'matricule': 'inconnu', 'date': '2026-08-14', 'heureArrivee': '08:05'})['code'], 'AGENT_INTROUVABLE');
      expect(pointage(m, 'surveillant').deposerLigneLecteur({'source': 'biometrie', 'date': '2026-08-14', 'heureArrivee': '08:05'})['code'], 'AGENT_INTROUVABLE');
    });

    cas('l\'écran « Taux de présence par service » porte la carte des écarts ; le bouton de l\'export est celui du geste réservé', (t) async {
      await ouvrir(t, magasinPointage(), 'm10-stats-presence', role: 'surveillant');
      expect(find.text('Écarts de pointage : présence réelle et vacation prévue'), findsNothing, reason: 'la carte s’ouvre à la demande');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Écarts de pointage'));
      expect(find.text('Écarts de pointage : présence réelle et vacation prévue'), findsOneWidget);
      expect(find.widgetWithText(BoutonSigh, 'Proposer les heures du mois à la paie'), findsOneWidget);
      expect(find.textContaining('Le pointage biométrique n’est pas lu par le logiciel'), findsOneWidget);
    });
  });

  group('satisfaction au poste : points de collecte, modération, appréciation du personnel', () {
    Fiche rep(String id, String date, String point, String note, String libre, {Map<String, Object?>? moderation}) => {
          'id': id,
          'statut': 'actif',
          'enqueteId': 'ENQ0001',
          'date': date,
          'canal': 'Au guichet',
          'reponses': {if (point.isNotEmpty) qualCodePoint: point, 'Q_ACCUEIL': note, 'Q_RECO': 'Plutôt oui', if (libre.isNotEmpty) 'Q_LIBRE': libre},
          if (moderation != null) 'moderation': moderation,
        };
    Magasin mag() => magasinDe({
          'enquetes': jeuJson('enquetes'),
          'reponsesEnquetes': [
            rep('R1', '2026-08-02', 'Accueil', '5', 'Trop d’attente'),
            rep('R2', '2026-08-09', 'Pharmacie', '2', 'Médicament en rupture'),
            rep('R3', '2026-08-10', '', '4', ''),
          ],
        });

    test('l\'écran de collecte LIT les points en base : les sept d\'origine, puis la version datée de la clinique', () {
      final m = mag();
      final enq = m.collection('enquetes').actives.first;
      final q = questionsDuFormulaire(m, enq, jour);
      expect(q.first['code'], qualCodePoint);
      expect((q.first['options'] as List).length, 7);
      expect(champsDeModele(q).first.options.map((o) => o.valeur), contains('Maternité'));
      m.collection('parametres').inserer({
        'id': 'PAR-P', 'statut': 'actif', 'cle': qualClePointsCollecte, 'famille': 'qualite', 'type': 'texte', 'valeur': 'accueil:Accueil;bloc:Bloc opératoire', 'defaut': '', 'dateEffet': '2026-01-01', 'version': 1, 'auteur': 'Essai'
      });
      expect(questionsDuFormulaire(m, enq, jour).first['options'], ['Accueil', 'Bloc opératoire']);
      expect(satisfaction(m, 'admin').points().map((p) => p.id), ['accueil', 'bloc']);
    });

    test('la modération : publier, masquer avec motif, refus nommés, journalisée ; seul le publié entre dans le rapport', () {
      final m = mag();
      final s = satisfaction(m, 'direction');
      expect(s.commentaires().map((c) => c.etat), everyElement(modAModerer));
      expect(s.rapport(du: '2026-08-01', au: '2026-08-31')!.commentaires, isEmpty, reason: 'rien n\'est publié : rien dans le rapport');
      expect(satisfaction(m, 'caissier').moderer('R1', 'Q_LIBRE', modPublie)['code'], 'MODERATION_RESERVEE');
      expect(s.moderer('R1', 'Q_LIBRE', modMasque)['code'], 'MOTIF_MASQUAGE_OBLIGATOIRE');
      expect(s.moderer('R1', 'Q_LIBRE', modPublie)['ok'], isTrue);
      expect(s.moderer('R2', 'Q_LIBRE', modMasque, motif: 'Nom d\'un agent')['ok'], isTrue);
      expect(s.moderer('R9', 'Q_LIBRE', modPublie)['code'], 'COMMENTAIRE_INCONNU');
      final etats = {for (final c in s.commentaires()) c.reponseId: c.etat};
      expect(etats, {'R1': modPublie, 'R2': modMasque});
      final r = s.rapport(du: '2026-08-01', au: '2026-08-31')!;
      expect(r.commentaires.map((c) => c.texte), ['Trop d’attente']);
      expect([r.aModerer, r.masques], [0, 1]);
      expect(m.collection('reponsesEnquetes').parId('R2')!['moderation'], containsPair('Q_LIBRE', containsPair('motif', 'Nom d\'un agent')));
      expect([for (final x in m.collection('audit').toutes) x['action']], containsAll(['Commentaire de satisfaction publié', 'Commentaire de satisfaction masqué']));
    });

    test('le rapport par point : les points lus en base, une réponse sans point en « point non précisé », taux de réponse non calculable', () {
      final r = satisfaction(mag(), 'admin').rapport(du: '2026-08-01', au: '2026-08-31')!;
      expect(r.parPoint.map((l) => l.id), [...qualPointsCollecte(null).map((p) => p.id), qualPointNonPrecise]);
      expect(r.parPoint.firstWhere((l) => l.id == 'accueil').reponses, 1);
      expect(r.parPoint.last.reponses, 1);
      expect(r.tauxReponse, 'Non calculable');
      expect(r.tendance.single.id, '2026-08');
    });

    test('appréciation du personnel : le questionnaire distinct se crée une fois ; une catégorie de moins de 5 réponses n\'est jamais détaillée', () {
      final m = mag();
      final s = satisfaction(m, 'admin');
      expect(s.appreciation(), isNull);
      expect(s.creerEnquetePersonnel()['ok'], isTrue);
      expect(s.creerEnquetePersonnel()['code'], 'DEJA_CREE');
      final enq = s.enquetePersonnel()!;
      expect(qualPorteeEnquete(enq), 'personnel');
      expect(s.enquetePatients()!['reference'], 'ENQ-SAT', reason: 'la satisfaction n\'est jamais l\'enquête du personnel');
      Fiche p(int i, String cat) => {
            'id': 'AP$i',
            'statut': 'actif',
            'enqueteId': enq['id'],
            'date': '2026-08-10',
            'reponses': {qualCodeCategorie: cat, 'Q_COURTOISIE': '5', 'Q_DISPONIBILITE': '4', 'Q_EXPLICATIONS': '4', 'Q_CONFIDENTIALITE': '5'}
          };
      for (var i = 0; i < 6; i++) {
        m.collection('reponsesEnquetes').inserer(p(i, 'Médecins'));
      }
      for (var i = 10; i < 13; i++) {
        m.collection('reponsesEnquetes').inserer(p(i, 'Laboratoire'));
      }
      final a = s.appreciation()!;
      expect(a.lignes.map((l) => l.id), ['medecins']);
      expect(a.lignes.single.reponses, 6);
      expect(a.total, isNull);
      expect(a.supprimees, 1);
    });

    cas('l\'écran de satisfaction : quatre onglets, la file de modération et ses commandes réservées au geste', (t) async {
      await ouvrir(t, mag(), 'adm-satisfaction', role: 'direction');
      for (final o in ['Vue d’ensemble', 'Rapport de la Direction', 'Modération', 'Appréciation du personnel']) {
        expect(find.text(o), findsWidgets, reason: o);
      }
      await toucher(t, find.text('Modération').first);
      expect(find.textContaining('Trop d’attente'), findsOneWidget);
      expect(find.byTooltip('Publier ce commentaire'), findsWidgets);
      await toucher(t, find.byTooltip('Publier ce commentaire').first);
      // Le plus récent d'abord : « Médicament en rupture » est publié.
      expect(find.text('Commentaire publié.'), findsOneWidget);
      await toucher(t, find.text('Rapport de la Direction').first);
      expect(find.text('Par point de collecte'), findsOneWidget);
      expect(find.widgetWithText(BoutonSigh, 'Imprimer le rapport'), findsOneWidget);
    });
  });
}
