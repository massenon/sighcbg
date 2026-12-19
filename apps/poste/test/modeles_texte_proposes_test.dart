import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'aide_types_piece.dart';
import 'm14_aide.dart';

/// LES MODÈLES DE TEXTE PROPOSÉS (Direction, 10/12/2026) : à l'écran « Types de pièces certifiantes », les types sans texte qui correspondent à l'un des treize modèles reçoivent, d'un geste
/// réservé, leur texte en vigueur (version datée du jour, « à valider par le Directeur Médical », décision du 10/12/2026) ; « Texte en vigueur » s'ouvre prérempli ; la contresignature est tracée ; la délivrance rend
/// le texte avec les valeurs réelles. Données d'ESSAI (types et patients fictifs).
Magasin magasin() {
  final m = magasinM14();
  poserTypesPieceDeTest(m);
  final col = m.collection('typesPiece');
  col.inserer({'id': 'TPCD1', 'statut': 'actif', 'sigle': 'CMD', 'libelle': 'Certificat médical de décès', 'direction': 'DA'});
  col.inserer({'id': 'TPCG1', 'statut': 'actif', 'sigle': 'ATG', 'libelle': 'Attestation de grossesse', 'direction': 'DG/DE', 'trame': 'grossesse'});
  col.inserer({'id': 'TPCP1', 'statut': 'actif', 'sigle': 'CMP', 'libelle': 'Certificat médical prénuptial', 'direction': 'CN'});
  return m;
}

ControleurFormulaire formulaireOuvert(WidgetTester t) => t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  casM14('l’administrateur adopte les modèles proposés : une version par type sans texte, à valider par le Directeur Médical ; la commande disparaît ensuite', (t) async {
    final m = magasin();
    await ouvrirM14(t, m, 'cfg-types-piece', role: 'admin');
    final bouton = find.byKey(const Key('cfa:adopter-modeles'));
    expect(bouton, findsOneWidget);
    // Le jeu d'essai porte déjà les types des treize modèles (sauf l'attestation de grossesse sans trame) ; plus les trois types posés ici.
    expect(t.widget<BoutonSigh>(bouton).libelle, contains('Adopter les modèles proposés (15, à valider)'));
    await toucherM14(t, bouton);
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Adopter').last);
    final v = m.collection(colModelesCertificat).actives;
    expect(v.map((x) => x['trame']).toSet(), containsAll(['TPCD1', 'grossesse', 'TPCP1', 'TPC06']), reason: 'l’attestation de grossesse range son texte sous sa trame');
    expect(v, hasLength(15));
    expect(v.map((x) => x['trame']), isNot(contains('TPC01')), reason: 'l’attestation sans trame ne reçoit pas un modèle qui emploie les mentions de la trame');
    expect(v.map((x) => x['trame']), isNot(contains('TPC14')), reason: 'aucun modèle pour la sortie contre avis médical');
    for (final x in v) {
      expect(x['aValider'], isTrue);
      expect('${x['motifAValider']}', contains('à valider par le Directeur Médical'));
      expect(RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch('${x['dateEffet']}'), isTrue, reason: 'version datée du jour');
      expect(patCorpsEstRiche('${x['corps']}'), isTrue);
    }
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('cfa:adopter-modeles')), findsNothing, reason: 'plus rien à adopter : la commande est absente');
  });

  casM14('sans le geste « Régler les modèles de texte des certificats », la commande est ABSENTE', (t) async {
    final m = magasin();
    await ouvrirM14(t, m, 'cfg-types-piece', role: 'medecin');
    expect(find.byKey(const Key('cfa:adopter-modeles')), findsNothing);
  });

  casM14('« Texte en vigueur » d’un type sans texte s’ouvre sur le modèle proposé ; enregistré tel quel, il garde la mention à valider', (t) async {
    final m = magasin();
    await ouvrirM14(t, m, 'cfg-types-piece', role: 'direction');
    await toucherM14(t, find.byKey(const Key('cfa:modele:TPCD1')));
    final ctl = formulaireOuvert(t);
    expect(patVariablesDuTexteRiche('${ctl['corps']}'), containsAll(['medecin_signataire', 'clinique_nom', 'patient_nom_complet', 'patient_age', 'date_evenement']));
    expect('${ctl['motif']}', contains('Modèle proposé'));
    await toucherM14(t, find.byKey(const Key('cfa:texte-vigueur:enregistrer')));
    final v = m.collection(colModelesCertificat).actives.where((x) => x['trame'] == 'TPCD1').single;
    expect(v['aValider'], isTrue);
    expect(v['modelePropose'], 'deces');
  });

  casM14('la contresignature (administrateur) lève la mention et la trace ; le texte de la version ne change pas', (t) async {
    // Un seul type au catalogue : une seule commande « Consulter ».
    final m = magasinM14();
    m.collection('typesPiece').inserer({'id': 'TPCD1', 'statut': 'actif', 'sigle': 'CMD', 'libelle': 'Certificat médical de décès', 'direction': 'DA'});
    for (final x in [...m.collection('typesPiece').actives]) {
      if (x['id'] != 'TPCD1') m.collection('typesPiece').archiver(x['id']);
    }
    final plan = patPlanSemisModeles(m.collection('typesPiece').actives, const [], jour: '2026-01-01', par: 'Test', le: '2026-01-01T08:00:00Z');
    for (final x in plan.where((x) => x.fiche != null)) {
      m.collection(colModelesCertificat).inserer(x.fiche!, prefixe: 'MCE');
    }
    await ouvrirM14(t, m, 'cfg-types-piece', role: 'admin');
    await toucherM14(t, find.byTooltip('Consulter').first);
    await t.pump(const Duration(seconds: 1)); // le tiroir finit de glisser
    expect(find.byKey(const Key('cfa:texte-vigueur:a-valider:TPCD1')), findsOneWidget);
    final corpsAvant = m.collection(colModelesCertificat).actives.firstWhere((x) => x['trame'] == 'TPCD1')['corps'];
    await toucherM14(t, find.byKey(const Key('cfa:texte-vigueur:contresigner:TPCD1')));
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Contresigner').last);
    final v = m.collection(colModelesCertificat).actives.firstWhere((x) => x['trame'] == 'TPCD1');
    expect(v['aValider'], isFalse);
    expect('${v['validePar']}', isNotEmpty);
    expect(v['corps'], corpsAvant);
  });

  Future<Magasin> unTypeSeme() async {
    final m = magasinM14();
    m.collection('typesPiece').inserer({'id': 'TPCD1', 'statut': 'actif', 'sigle': 'CMD', 'libelle': 'Certificat médical de décès', 'direction': 'DA'});
    for (final x in [...m.collection('typesPiece').actives]) {
      if (x['id'] != 'TPCD1') m.collection('typesPiece').archiver(x['id']);
    }
    for (final x in patPlanSemisModeles(m.collection('typesPiece').actives, const [], jour: '2026-01-01', par: 'Test', le: '2026-01-01T08:00:00Z').where((x) => x.fiche != null)) {
      m.collection(colModelesCertificat).inserer(x.fiche!, prefixe: 'MCE');
    }
    return m;
  }

  casM14('le Directeur Médical (geste de contresignature, décision du 10/12/2026) ouvre « Types de pièces certifiantes » en lecture et contresigne ; il ne règle pas les types', (t) async {
    final m = await unTypeSeme();
    final nav = donneesNav.aChaud(m).matrice;
    expect(nav.peutVoir('dm', 'cfg-types-piece'), isTrue, reason: 'ouvert en lecture au détenteur du geste');
    expect(nav.peutEditer('dm', 'cfg-types-piece'), isFalse, reason: 'écrire les types reste le droit de l’écran');
    expect(nav.peutVoir('medecin', 'cfg-types-piece'), isFalse);
    await ouvrirM14(t, m, 'cfg-types-piece', role: 'dm');
    expect(find.byKey(const Key('cfa:adopter-modeles')), findsNothing);
    await toucherM14(t, find.byTooltip('Consulter').first);
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('cfa:texte-vigueur:a-valider:TPCD1')), findsOneWidget);
    await toucherM14(t, find.byKey(const Key('cfa:texte-vigueur:contresigner:TPCD1')));
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Contresigner').last);
    final v = m.collection(colModelesCertificat).actives.firstWhere((x) => x['trame'] == 'TPCD1');
    expect(v['aValider'], isFalse);
    expect(v['valideRole'], 'dm');
  });

  casM14('le geste retiré au Directeur Médical par sa fiche de rôle : il ne le détient plus ; l’administrateur le garde', (t) async {
    final m = await unTypeSeme();
    final fiche = m.collection('rbac').actives.where((f) => f['role'] == 'dm').firstOrNull;
    if (fiche == null) {
      m.collection('rbac').inserer({'statut': 'actif', 'role': 'dm', 'droitsGestes': {gesteCertificatTextesContresigner: false}});
    } else {
      m.collection('rbac').mettreAJour(fiche['id'], {'droitsGestes': {...?(fiche['droitsGestes'] as Map?)?.cast<String, Object?>(), gesteCertificatTextesContresigner: false}});
    }
    expect(DroitsGestes(fiches: m.collection('rbac').actives).peut('dm', gesteCertificatTextesContresigner), isFalse, reason: 'la fiche de rôle retire le geste');
    expect(DroitsGestes(fiches: m.collection('rbac').actives).peut('admin', gesteCertificatTextesContresigner), isTrue, reason: 'l’administrateur le garde');
    // L'ÉCRAN DISPARAÎT (rétabli le 10/12/2026) : ouvert par le geste seul, « Types de pièces certifiantes » se ferme quand la fiche de rôle retire le geste — une commande
    // interdite est absente. Cause du défaut : la superposition à chaud partait de la matrice DÉJÀ adaptée au chargement avec les gestes d'origine, et l'accord de lecture
    // n'y était jamais retiré ; elle part désormais de la matrice engendrée (`DonneesNavigation.matriceEngendree`).
    final nav = donneesNav.aChaud(m).matrice;
    expect(nav.peutVoir('dm', 'cfg-types-piece'), isFalse, reason: 'geste retiré : l’écran n’est plus ouvert au Directeur Médical');
    expect(nav.peutVoir('admin', 'cfg-types-piece'), isTrue, reason: 'l’administrateur garde l’écran (son profil l’ouvre)');
    // Rendre le geste rouvre l'écran.
    final f = m.collection('rbac').actives.firstWhere((f) => f['role'] == 'dm');
    m.collection('rbac').mettreAJour(f['id'], {'droitsGestes': {...(f['droitsGestes'] as Map).cast<String, Object?>(), gesteCertificatTextesContresigner: true}});
    expect(donneesNav.aChaud(m).matrice.peutVoir('dm', 'cfg-types-piece'), isTrue, reason: 'le geste rendu rouvre l’écran en lecture');
  });

  casM14('la délivrance d’un certificat de décès rend le modèle adopté avec les valeurs réelles et les saisies (date, heure) ; les zones restent à compléter', (t) async {
    final m = magasin();
    final plan = patPlanSemisModeles(m.collection('typesPiece').actives, const [], jour: '2026-01-01', par: 'Test', le: '2026-01-01T08:00:00Z');
    for (final x in plan.where((x) => x.fiche != null)) {
      m.collection(colModelesCertificat).inserer(x.fiche!, prefixe: 'MCE');
    }
    await ouvrirM14(t, m, 'm1-pieces', role: 'medecin');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Délivrer une pièce').last);
    final ctl = formulaireOuvert(t);
    ctl.poser('typeId', 'TPCD1');
    await t.pump();
    final patient = m.collection('patients').actives.firstWhere((p) => '${p['dateNaissance'] ?? ''}'.length >= 10);
    ctl.poser('patientCode', patient['code']);
    final medecin = '${m.collection('personnel').actives.firstWhere((a) => a['fonction'] == 'medecin')['nomComplet']}';
    ctl.poser('medecin', medecin);
    ctl.poser('var_date_evenement', '2026-10-29');
    ctl.poser('var_heure_evenement', '06 h 10');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer').last);
    final p = m.collection('pieces').actives.firstWhere((x) => x['typeId'] == 'TPCD1');
    final texte = '${p['contenu']}';
    expect(texte, contains('Docteur $medecin'));
    expect(texte, contains('${patient['nom']} ${patient['prenom']}'));
    expect(texte, contains('le 29/10/2026 à 06 h 10 heures'));
    expect(texte, contains('Lieu du décès : ……'));
    expect(texte, isNot(contains('{{')));
  });
}
