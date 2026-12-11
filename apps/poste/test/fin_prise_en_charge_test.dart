import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show tarCollectionTarifs, tarCollectionVersions;
import 'package:sigh_poste/donnees/facture_sortie_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/tarifs_poste.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'aide_qualite.dart' show cas, choisir, donnees, ouvrir, toucher;

/// LES TROIS BOUTONS DE FIN DE PRISE EN CHARGE (Direction, 03/12/2026) : « Facturer la consultation » (Consultations), « Facturer les urgences » (Dossiers de consultation, venue en urgence)
/// et « Facturer les soins ambulatoires » (Salle de soins). Même moteur que la facture de sortie : ce qui a été réellement consommé le jour du parcours, au prix du référentiel ; un refus se nomme ;
/// la commande est ABSENTE de qui n'écrit pas ; aucun prix inventé (les prix de l'essai sont FICTIFS, posés dans la base de l'essai seulement).
const _prixEssai = {'MG01': 5000, 'SO03': 1500};
const _jour = '2026-08-16';

Magasin jeu() {
  final m = Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');
  final versions = m.collection(tarCollectionVersions);
  for (final e in _prixEssai.entries) {
    // Les prix de départ du jeu livré prennent effet le 03/12/2026 : ils ne sont pas en vigueur aux dates de l'essai.
    if (versions.toutes.any((v) => v['code'] == e.key && '${v['dateEffet'] ?? ''}'.compareTo('2026-12-01') <= 0)) continue;
    versions.ajouterSansJournal({'id': '${e.key}@essai@1', 'code': e.key, 'version': 1, 'prixNonAssure': e.value, 'etatAssure': 'unique', 'origine': 'migration', 'statut': 'valide'});
  }
  // L'essai part d'une salle vide : le jeu de démonstration (consultations, dossiers) est archivé, jamais supprimé.
  for (final nom in ['consultations', 'dossiersConsultation', 'soins', 'administrations', 'prescriptions']) {
    final col = m.collection(nom);
    for (final x in col.actives.toList()) {
      col.archiver('${x['id']}');
    }
  }
  m.collection('patients').ajouterSansJournal({'id': 'PAT-FPC', 'code': 'FPC/1/26', 'nom': 'Essai', 'prenom': 'Patient', 'statut': 'actif'});
  return m;
}

void consultation(Magasin m, {String statut = 'terminee', Object? code = 'MG01', Map<String, Object?> plus = const {}}) => m.collection('consultations').ajouterSansJournal({
      'id': 'CON-T1',
      'statut': statut,
      'reference': 'C-T1',
      'patientId': 'PAT-FPC',
      'patient': 'Essai Patient',
      'patientCode': 'FPC/1/26',
      'medecin': 'Dr Essai',
      'date': '${_jour}T08:00:00.000Z',
      'motif': 'Fièvre',
      'type': 'Consultation généraliste',
      'tarif': 5000,
      if (code != null) 'tarifCode': code,
      ...plus
    });

void soin(Magasin m, {String id = 'SOI-T1', Map<String, Object?> plus = const {}}) => m.collection('soins').ajouterSansJournal({
      'id': id,
      'statut': 'actif',
      'patientId': 'PAT-FPC',
      'acte': 'Injection',
      'date': _jour,
      'etat': 'realise',
      'codePrestation': 'SO03',
      ...plus
    });

void dossier(Magasin m, {String typeVenue = 'urgence', String etat = 'cloture'}) => m.collection('dossiersConsultation').ajouterSansJournal({
      'id': 'DOS-T1',
      'statut': 'actif',
      'reference': 'DOS-T1',
      'patientId': 'PAT-FPC',
      'patient': 'Essai Patient',
      'patientCode': 'FPC/1/26',
      'typeVenue': typeVenue,
      'etat': etat,
      'dateArrivee': _jour,
    });

/// Capte la proposition déposée pour « Nouvelle facture » (qui la consomme dès qu'elle s'ouvre).
Map<String, Object?>? deposee;
void ecouter() {
  deposee = null;
  FactureSortiePoste.enAttente.addListener(() {
    if (FactureSortiePoste.enAttente.value != null) deposee = FactureSortiePoste.enAttente.value;
  });
}

List<Object?> codes(Map<String, Object?> d) => [for (final l in (d['lignes'] as List)) (l as Map)['codePrestation']];

void main() {
  setUpAll(chargerPolices);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  setUp(ecouter);
  tearDown(() {
    FactureSortiePoste.enAttente.removeListener(() {});
    FactureSortiePoste.enAttente.value = null;
    ToastsSigh.viderPourTests();
  });

  group('consultation seule — « Facturer la consultation »', () {
    cas('une consultation terminée : le bouton ouvre la facture (acte de consultation et soin du jour, au prix du référentiel)', (t) async {
      final m = jeu();
      consultation(m);
      soin(m);
      await ouvrir(t, m, 'm2-consultations');
      await toucher(t, find.byTooltip('Consulter').first);
      expect(find.textContaining('Facture proposée : 2 ligne(s)'), findsOneWidget);
      await toucher(t, find.widgetWithText(BoutonSigh, 'Facturer la consultation'));
      expect(deposee, isNotNull);
      expect(codes(deposee!), unorderedEquals(['MG01', 'SO03']));
      expect(deposee!['patientId'], 'PAT-FPC');
      expect(deposee!['admissionId'], isNull);
      expect(deposee!['service'], 'consultation');
    });

    cas('une consultation sans code de prix : refus LIGNE_SANS_CODE, dit à l’écran, aucune commande', (t) async {
      final m = jeu();
      consultation(m, code: null);
      await ouvrir(t, m, 'm2-consultations');
      await toucher(t, find.byTooltip('Consulter').first);
      expect(find.byKey(const Key('fin-prise-en-charge:refus')), findsOneWidget);
      expect(find.textContaining('LIGNE_SANS_CODE'), findsOneWidget);
      expect(find.widgetWithText(BoutonSigh, 'Facturer la consultation'), findsNothing);
      expect(deposee, isNull);
    });

    cas('une consultation dont le prix est absent : refus LIGNE_SANS_PRIX, jamais à zéro', (t) async {
      final m = jeu();
      // Une prestation d'essai SANS aucune version de prix : le cas ne dépend pas de la grille du jeu livré.
      m.collection(tarCollectionTarifs).ajouterSansJournal({'id': 'ESSAI-SP', 'code': 'ESSAI-SP', 'libelle': 'Prestation d’essai sans prix', 'famille': 'CONSULTATION', 'statut': 'actif'});
      consultation(m, code: 'ESSAI-SP');
      await ouvrir(t, m, 'm2-consultations');
      await toucher(t, find.byTooltip('Consulter').first);
      expect(find.textContaining('LIGNE_SANS_PRIX'), findsOneWidget);
      expect(find.widgetWithText(BoutonSigh, 'Facturer la consultation'), findsNothing);
    });

    cas('déjà facturée : SORTIE_DEJA_FACTUREE, la commande est absente', (t) async {
      final m = jeu();
      m.collection('factures').ajouterSansJournal({'id': 'FAC-T1', 'numero': 'FAC-T1', 'statut': 'actif', 'origine': 'prestations', 'patientId': 'PAT-FPC', 'lignes': const []});
      consultation(m, plus: {'factureId': 'FAC-T1'});
      await ouvrir(t, m, 'm2-consultations');
      await toucher(t, find.byTooltip('Consulter').first);
      expect(find.textContaining('SORTIE_DEJA_FACTUREE'), findsOneWidget);
      expect(find.widgetWithText(BoutonSigh, 'Facturer la consultation'), findsNothing);
    });

    cas('une consultation en cours : rien à facturer encore, ni bouton ni note', (t) async {
      final m = jeu();
      consultation(m, statut: 'en_cours');
      await ouvrir(t, m, 'm2-consultations');
      await toucher(t, find.byTooltip('Consulter').first);
      expect(find.widgetWithText(BoutonSigh, 'Facturer la consultation'), findsNothing);
      expect(find.byKey(const Key('fin-prise-en-charge:refus')), findsNothing);
    });

    cas('un rôle qui lit sans écrire : la commande est ABSENTE (pas grisée)', (t) async {
      final role = [for (final r in ['comptable', 'caissier', 'medecin', 'infirmier', 'reception', 'stock', 'laborantin', 'da', 'dm', 'direction', 'agentadmin', 'aide_soignant', 'surveillant', 'assistant_comptable', 'aide_comptable', 'ambulancier']) if (donnees.matrice.droit(r, 'm2-consultations').voir && !donnees.matrice.droit(r, 'm2-consultations').editer) r].firstOrNull;
      if (role == null) return; // aucun rôle de lecture seule sur cet écran dans la matrice livrée
      final m = jeu();
      consultation(m);
      await ouvrir(t, m, 'm2-consultations', role: role);
      await toucher(t, find.byTooltip('Consulter').first);
      expect(find.widgetWithText(BoutonSigh, 'Facturer la consultation'), findsNothing);
      expect(find.byType(BoutonSigh).evaluate().where((e) => (e.widget as BoutonSigh).libelle == 'Facturer la consultation'), isEmpty);
    });
  });

  group('urgences — « Facturer les urgences »', () {
    cas('un dossier d’urgence clôturé : le bouton ouvre la facture des gestes du jour', (t) async {
      final m = jeu();
      dossier(m);
      consultation(m);
      soin(m);
      await ouvrir(t, m, 'm2-dossiers-consultation');
      await toucher(t, find.textContaining('Essai Patient').first);
      await toucher(t, find.widgetWithText(BoutonSigh, 'Facturer les urgences'));
      expect(deposee, isNotNull);
      expect(codes(deposee!), unorderedEquals(['MG01', 'SO03']));
      expect(deposee!['service'], 'urgences');
    });

    cas('rien n’a été consommé : AUCUNE_PRESTATION_A_FACTURER, la commande est absente', (t) async {
      final m = jeu();
      dossier(m);
      await ouvrir(t, m, 'm2-dossiers-consultation');
      await toucher(t, find.textContaining('Essai Patient').first);
      expect(find.textContaining('AUCUNE_PRESTATION_A_FACTURER'), findsOneWidget);
      expect(find.widgetWithText(BoutonSigh, 'Facturer les urgences'), findsNothing);
    });

    cas('un soin sans code : LIGNE_SANS_CODE ; une venue qui n’est pas une urgence : aucune commande', (t) async {
      final m = jeu();
      dossier(m);
      soin(m, plus: {'codePrestation': null});
      await ouvrir(t, m, 'm2-dossiers-consultation');
      await toucher(t, find.textContaining('Essai Patient').first);
      expect(find.textContaining('LIGNE_SANS_CODE'), findsOneWidget);
      expect(find.widgetWithText(BoutonSigh, 'Facturer les urgences'), findsNothing);

      final m2 = jeu();
      dossier(m2, typeVenue: 'premiere');
      soin(m2);
      await ouvrir(t, m2, 'm2-dossiers-consultation');
      await toucher(t, find.textContaining('Essai Patient').first);
      expect(find.widgetWithText(BoutonSigh, 'Facturer les urgences'), findsNothing);
      expect(find.byKey(const Key('fin-prise-en-charge:refus')), findsNothing);
    });

    cas('déjà facturé : SORTIE_DEJA_FACTUREE', (t) async {
      final m = jeu();
      m.collection('factures').ajouterSansJournal({'id': 'FAC-T2', 'numero': 'FAC-T2', 'statut': 'actif', 'origine': 'prestations', 'patientId': 'PAT-FPC', 'lignes': const []});
      dossier(m);
      soin(m, plus: {'factureId': 'FAC-T2'});
      await ouvrir(t, m, 'm2-dossiers-consultation');
      await toucher(t, find.textContaining('Essai Patient').first);
      expect(find.textContaining('SORTIE_DEJA_FACTUREE'), findsOneWidget);
    });
  });

  group('ambulatoire — « Facturer les soins ambulatoires »', () {
    cas('le patient et le jour du passage : la facture s’ouvre avec les soins consommés', (t) async {
      final m = jeu();
      soin(m);
      await ouvrir(t, m, 'm2-salle-soins');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Facturer les soins ambulatoires'));
      await choisir(t, 'patientCode', 'FPC/1/26 — Essai Patient');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Ouvrir la facture'));
      expect(deposee, isNotNull);
      expect(codes(deposee!), ['SO03']);
      expect(deposee!['service'], 'ambulatoire');
    });

    cas('rien consommé ce jour-là : refus AUCUNE_PRESTATION_A_FACTURER dit en toute lettre, rien n’est déposé', (t) async {
      final m = jeu();
      await ouvrir(t, m, 'm2-salle-soins');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Facturer les soins ambulatoires'));
      await choisir(t, 'patientCode', 'FPC/1/26 — Essai Patient');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Ouvrir la facture'));
      expect(find.textContaining('AUCUNE_PRESTATION_A_FACTURER'), findsWidgets);
      expect(deposee, isNull);
    });

    cas('un soin sans code : LIGNE_SANS_CODE ; déjà facturé : SORTIE_DEJA_FACTUREE', (t) async {
      final m = jeu();
      soin(m, plus: {'codePrestation': null});
      await ouvrir(t, m, 'm2-salle-soins');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Facturer les soins ambulatoires'));
      await choisir(t, 'patientCode', 'FPC/1/26 — Essai Patient');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Ouvrir la facture'));
      expect(find.textContaining('LIGNE_SANS_CODE'), findsWidgets);
      expect(deposee, isNull);

      final m2 = jeu();
      m2.collection('factures').ajouterSansJournal({'id': 'FAC-T3', 'numero': 'FAC-T3', 'statut': 'actif', 'origine': 'prestations', 'patientId': 'PAT-FPC', 'lignes': const []});
      soin(m2, plus: {'factureId': 'FAC-T3'});
      await ouvrir(t, m2, 'm2-salle-soins');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Facturer les soins ambulatoires'));
      await choisir(t, 'patientCode', 'FPC/1/26 — Essai Patient');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Ouvrir la facture'));
      expect(find.textContaining('SORTIE_DEJA_FACTUREE'), findsWidgets);
      expect(deposee, isNull);
    });

    cas('un rôle qui lit sans écrire : la commande est ABSENTE', (t) async {
      final role = [for (final r in ['comptable', 'caissier', 'medecin', 'infirmier', 'reception', 'stock', 'laborantin', 'da', 'dm', 'direction', 'agentadmin', 'aide_soignant', 'surveillant', 'assistant_comptable', 'aide_comptable', 'ambulancier']) if (donnees.matrice.droit(r, 'm2-salle-soins').voir && !donnees.matrice.droit(r, 'm2-salle-soins').editer) r].firstOrNull;
      if (role == null) return;
      await ouvrir(t, jeu(), 'm2-salle-soins', role: role);
      expect(find.widgetWithText(BoutonSigh, 'Facturer les soins ambulatoires'), findsNothing);
    });
  });
}
