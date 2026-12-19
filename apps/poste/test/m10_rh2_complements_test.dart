import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m10/rha_commun.dart' show rhaOptionsEmployes;
import 'package:sigh_poste/modules/m10/rhf_complements.dart' show rhfPrimesPourPaie;

import 'aide_polices.dart';
import 'm10_aide.dart';
import 'm10_rhc_aide.dart' show fermerToasts;
import 'm14_aide.dart' as m14;
import 'rhb_aide.dart' as rhb;

/// RESSOURCES HUMAINES, second lot de compléments (Direction, 06/12/2026) : planning dupliqué et publié, lot des primes, absences justifiées, badges (perte, planche),
/// fiches de poste dupliquées, vacations des prestataires, agent sorti écarté des listes, demande de congé de « Mon espace ». Règles : `packages/domaine/test/rh2_complements_test.dart`.

bool affiche(WidgetTester t, String x) => texteAffiche(t).contains(sansEspaces(x).toLowerCase());

Future<void> toucher(WidgetTester t, String cle) => cliquer(t, find.byKey(Key(cle)).first);

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  testWidgets('planning : dupliquer une semaine (rien d’écrasé, journalisé) puis la publier (version 1)', (t) async {
    final m = poste({'planning': jeu('planning'), 'regimesTravail': jeu('regimesTravail'), 'conges': const []});
    await ouvrir(t, m, 'm10-planning');
    expect(find.byKey(const Key('rhf:etat-publication')), findsOneWidget);
    final avant = m.collection('planning').actives.length;
    await toucher(t, 'rhf:dupliquer-semaine');
    poser(t, {'source': '2026-08-17', 'cible': '2026-11-02'});
    await toucher(t, 'rhf:dupliquer-ok');
    final posees = m.collection('planning').actives.where((v) => '${v['date']}'.compareTo('2026-11-02') >= 0 && '${v['date']}'.compareTo('2026-11-08') <= 0).toList();
    expect(posees, isNotEmpty);
    expect(m.collection('planning').actives.length, avant + posees.length);
    expect(m.collection('audit').toutes.any((a) => a['action'] == 'Duplication de semaine'), isTrue);
    await fermerToasts(t);
    await toucher(t, 'rhf:publier-semaine');
    poser(t, {'semaine': '2026-11-04'});
    await toucher(t, 'rhf:publier-ok');
    final p = m.collection(rh2ColPublications).actives.single;
    expect([p['semaine'], p['version'], p['vacations']], ['2026-11-02', 1, posees.length]);
    await fermerToasts(t);
  });

  testWidgets('primes : import du planning validé, prime sans montant refusée, auto-validation refusée, export vide tant que le lot n’est pas validé', (t) async {
    final m = poste({
      'planning': jeu('planning'),
      'grillePrimes': jeu('grillePrimes'),
      'historiquePrimes': jeu('historiquePrimes'),
      'regimesTravail': jeu('regimesTravail'),
    });
    // Le rôle RH détient le geste de validation (`rh_valider_remuneration`) : la commande est présente, la séparation des tâches refuse l'auteur.
    await ouvrir(t, m, 'm10-primes', role: 'rh');
    expect(find.byKey(const Key('rhf:lot-primes')), findsOneWidget);
    await toucher(t, 'rhf:prime-ajouter');
    poser(t, {'employeId': 'EMP02', 'type': 'rendement', 'libelle': 'Prime de rendement', 'montant': '', 'motif': 'Décision de la Direction'});
    await toucher(t, 'rhf:prime-ok');
    expect(m.collection(rh2ColPrimesVariables).actives, isEmpty, reason: 'aucun montant proposé : le montant est exigé');
    poser(t, {'montant': '15000'});
    await toucher(t, 'rhf:prime-ok');
    final v = m.collection(rh2ColPrimesVariables).actives.single;
    expect([v['mois'], v['type'], v['montant']], ['2026-10', 'rendement', 15000]);
    final lot = m.collection(rh2ColLotsPrimes).actives.single;
    expect(lot['etat'], 'brouillon');
    await fermerToasts(t);
    await toucher(t, 'rhf:importer-gardes');
    final importe = m.collection(rh2ColLotsPrimes).actives.single;
    expect(importe['importeLe'] != null || affiche(t, 'LOT_IMPORT_VIDE'), isTrue, reason: 'import fait, ou refus nommé quand le planning validé ne donne rien');
    await fermerToasts(t);
    await toucher(t, 'rhf:valider-lot');
    await cliquer(t, find.widgetWithText(BoutonSigh, 'Valider le lot').last);
    expect(m.collection(rh2ColLotsPrimes).actives.single['etat'], 'brouillon', reason: 'celui qui prépare ne valide pas');
    expect(rhfPrimesPourPaie(m, '2026-10').valide, isFalse);
    await fermerToasts(t);
  });

  testWidgets('présences : un arrêt maladie sans justificatif est refusé en le nommant, puis enregistré à valider', (t) async {
    final m = poste({'presences': const [], 'planning': const []});
    await ouvrir(t, m, 'm10-presences');
    expect(find.byKey(const Key('rhf:pointage-jour')), findsOneWidget);
    await toucher(t, 'rhf:absence-justifiee');
    poser(t, {'employeId': 'EMP02', 'date': '2026-10-30', 'motifAbsence': 'arret_maladie'});
    await toucher(t, 'rhf:absence-ok');
    expect(m.collection('presences').actives, isEmpty);
    expect(affiche(t, 'ABSENCE_JUSTIFICATIF_REQUIS'), isTrue);
    poser(t, {'justificatif': 'CERT-001'});
    await toucher(t, 'rhf:absence-ok');
    final p = m.collection('presences').actives.single;
    expect([p['etat'], p['motifAbsence'], p['motifCode'], p['validationEtat']], ['absent', 'arret_maladie', 'maladie', 'a_valider']);
    await fermerToasts(t);
  });

  testWidgets('badges : déclarer perdu (refusé ensuite à la vérification) ; ajouter à la planche', (t) async {
    final m = poste({'badges': jeu('badges'), 'modelesBadge': jeu('modelesBadge')});
    await ouvrir(t, m, 'm10-badges');
    final b = m.collection('badges').actives.firstWhere((x) => rhcEtatBadge(x['etat']).actif);
    await cliquer(t, find.byTooltip('Ajouter à la planche').first);
    expect((m.collection(rh2ColLotsBadges).actives.single['badgeIds'] as List).length, 1);
    await fermerToasts(t);
    await cliquer(t, find.byTooltip('Déclarer perdu').first);
    await toucher(t, 'rhf:perdu-ok');
    final perdus = m.collection('badges').actives.where((x) => x['etat'] == 'perdu' && x['retirePar'] != null).toList();
    expect(perdus.length, 1);
    expect(rhcEtatBadge(perdus.single['etat']).actif, isFalse);
    expect(b['id'], isNotNull);
    await fermerToasts(t);
  });

  testWidgets('fiches de poste : dupliquer donne une copie « à rédiger » ; le profil de droits est lu de la matrice', (t) async {
    final m = poste({'fichesPoste': jeu('fichesPoste')});
    final n = m.collection('fichesPoste').actives.length;
    await ouvrir(t, m, 'm10-fiches-poste');
    await cliquer(t, find.byTooltip('Dupliquer la fiche').first);
    final copies = m.collection('fichesPoste').actives.where((f) => '${f['intitule']}'.endsWith('(copie)')).toList();
    expect([m.collection('fichesPoste').actives.length, copies.length, copies.single['redigee']], [n + 1, 1, false]);
    await fermerToasts(t);
  });

  testWidgets('prestataires : une vacation à actes non entiers est refusée, puis enregistrée ; le rappel AIB est affiché', (t) async {
    final m = poste({'prestataires': jeu('prestataires')});
    await ouvrir(t, m, 'm10-prestataires');
    expect(affiche(t, 'le taux est saisi lors de chaque règlement'), isTrue);
    await toucher(t, 'rhf:vacation-prestataire-ajouter');
    final pid = m.collection('prestataires').actives.first['id'];
    poser(t, {'prestataireId': pid, 'actes': '1,5', 'objet': 'Actes du jour'});
    await toucher(t, 'rhf:vacation-prestataire-ok');
    expect(m.collection(rh2ColVacationsPrestataires).actives, isEmpty);
    poser(t, {'actes': '2'});
    await toucher(t, 'rhf:vacation-prestataire-ok');
    expect(m.collection(rh2ColVacationsPrestataires).actives.single['actes'], 2);
    await fermerToasts(t);
  });

  test('agent sorti : plus proposé dans les listes de saisie (filtre partagé), son dossier reste', () {
    final m = poste({});
    final id = m.collection('personnel').actives.first['id'];
    expect(rhaOptionsEmployes(m).any((o) => o.valeur == '$id'), isTrue);
    m.collection('personnel').mettreAJour(id, {'dateSortie': '2026-01-01', 'statutEmploi': 'sorti'});
    expect(rhaOptionsEmployes(m).any((o) => o.valeur == '$id'), isFalse);
    expect(m.collection('personnel').parId(id), isNotNull);
  });

  m14.casM14('mon espace : l’agent demande un congé pour lui-même ; un chevauchement est refusé en le nommant', (t) async {
    final m = rhb.magasinRhb();
    final nom = agentDemonstration('medecin', nom: m14.donneesNav.matrice.libelle('medecin')).nom;
    m.collection('personnel').inserer({'id': 'EMPMES', 'statut': 'actif', 'nomComplet': nom, 'matricule': '888', 'fonction': 'medecin', 'service': 'Médecine générale', 'poste': 'Médecin'},
        prefixe: 'EMP');
    await m14.ouvrirM14(t, m, 'm10-mes', horloge: rhb.auj16, role: 'medecin');
    expect(find.byKey(const Key('rhf:mes-demandes')), findsOneWidget);
    final avant = m.collection('conges').actives.length;
    await toucher(t, 'rhf:mes-conge');
    poser(t, {'nature': rhaNaturesConge.first, 'dateDebut': '2026-09-01', 'dateFin': '2026-09-05'});
    await toucher(t, 'rhf:mes-conge-ok');
    final c = m.collection('conges').actives.firstWhere((x) => x['employeId'] == 'EMPMES');
    expect([m.collection('conges').actives.length, c['statutConge'], c['demandeParAgent'], c['validationEtat']], [avant + 1, 'en_attente', true, 'a_valider']);
    await t.pump(const Duration(seconds: 10));
    await toucher(t, 'rhf:mes-conge');
    poser(t, {'nature': rhaNaturesConge.first, 'dateDebut': '2026-09-04', 'dateFin': '2026-09-08'});
    await toucher(t, 'rhf:mes-conge-ok');
    expect(m.collection('conges').actives.length, avant + 1);
    expect(affiche(t, 'CONGE_CHEVAUCHEMENT'), isTrue);
  });
}
