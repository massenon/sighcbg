import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m1/pieces.dart' show amorcerTypesCertificatsDirection;

import 'aide_polices.dart';
import 'm14_aide.dart';

/// Direction, 23/11/2026 : « le contenu texte des certificats est-il éditable, et non éditable pour certains rôles ? » Une pièce délivrée est FIGÉE (moteur ET écran : « Modifier » absent) ; on corrige
/// par un nouveau certificat qui référence l'ancien (archivé, motif) ; le texte se rédige avec le geste `certificat_rediger_texte` ; le modèle de texte se versionne par date avec motif et auteur,
/// sous le geste `certificat_modeles_regler`, sans jamais toucher un certificat délivré.
void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  Fiche deliverer(Magasin m, {String id = 'PCE-T1', String contenu = 'Texte délivré'}) {
    final p = m.collection('patients').actives.first;
    return m.collection('pieces').inserer({
      'id': id,
      'statut': 'actif',
      'typeId': 'TPC17',
      'sigle': 'CRP',
      'libelle': 'Certificat de repos',
      'direction': 'DG/DE',
      'reference': 'CRP 1/1/CBG/DG-DE/2026',
      'numero': 1,
      'annee': 2026,
      'patientId': p['id'],
      'patientCode': p['code'],
      'patient': '${p['nom']} ${p['prenom']}',
      'medecin': 'Dr X',
      'dateDelivrance': '2026-10-30',
      'contenu': contenu,
      'remisA': 'L’intéressé(e)',
    }).fiche;
  }

  group('le moteur fige la pièce délivrée', () {
    test('réécrire le texte, le signataire ou la date est refusé (CERTIFICAT_FIGE) et journalisé ; archiver reste permis', () {
      final m = magasinM14();
      deliverer(m);
      final col = m.collection('pieces');
      for (final k in ['contenu', 'medecin', 'dateDelivrance', 'remisA']) {
        expect(() => col.mettreAJour('PCE-T1', {k: 'autre'}), throwsA(isA<EcritureRefusee>().having((e) => '$e', 'message', contains('CERTIFICAT_FIGE'))), reason: k);
      }
      expect(col.parId('PCE-T1')!['contenu'], 'Texte délivré');
      col.archiver('PCE-T1');
      expect(col.parId('PCE-T1')!['statut'], 'archive', reason: 'RG-14 : archivage permis');
    });
  });

  group('à l’écran : « Modifier » n’existe pas, « Corriger » n’existe que sous le geste', () {
    casM14('le médecin : pas de « Modifier » (absent, pas grisé), « Corriger (nouveau certificat) » présent', (t) async {
      final m = magasinM14();
      deliverer(m);
      await ouvrirM14(t, m, 'm1-pieces', role: 'medecin');
      expect(find.byTooltip('Modifier'), findsNothing);
      expect(find.byKey(const Key('piece-corriger:PCE-T1')), findsOneWidget);
    });

    casM14('la réception écrit l’écran mais n’a pas le geste : ni « Modifier » ni « Corriger »', (t) async {
      final m = magasinM14();
      deliverer(m);
      await ouvrirM14(t, m, 'm1-pieces', role: 'reception');
      expect(find.byTooltip('Modifier'), findsNothing);
      expect(find.byKey(const Key('piece-corriger:PCE-T1')), findsNothing);
    });

    casM14('un geste accordé par la fiche de rôle ouvre « Corriger » à la réception ; retiré, il le ferme au médecin', (t) async {
      final m = magasinM14();
      deliverer(m);
      m.collection('rbac').inserer({'id': 'RBAC-C1', 'role': 'reception', 'statut': 'actif', 'droitsGestes': {gesteCertificatRediger: true}});
      m.collection('rbac').inserer({'id': 'RBAC-C2', 'role': 'medecin', 'statut': 'actif', 'droitsGestes': {gesteCertificatRediger: false}});
      await ouvrirM14(t, m, 'm1-pieces', role: 'reception');
      // `notes_consultation` : le droit de lire le texte médical reste requis en plus du geste.
      final peut = DroitsGestes(fiches: m.collection('rbac').actives);
      expect(peut.peut('reception', gesteCertificatRediger), isTrue);
      expect(peut.peut('medecin', gesteCertificatRediger), isFalse);
    });

    casM14('la correction délivre un NOUVEAU certificat qui référence l’ancien ; l’ancien est archivé avec le motif, rien n’est supprimé', (t) async {
      final m = magasinM14();
      amorcerTypesCertificatsDirection(m);
      deliverer(m);
      await ouvrirM14(t, m, 'm1-pieces', role: 'medecin');
      await toucherM14(t, find.byKey(const Key('piece-corriger:PCE-T1')));
      final ctl = t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;
      ctl.poser('contenu', 'Texte corrigé');
      ctl.poser('medecin', '${m.collection('personnel').actives.firstWhere((a) => a['fonction'] == 'medecin')['nomComplet']}');
      await toucherM14(t, find.text('Délivrer le certificat corrigé').last);
      expect(m.collection('pieces').parId('PCE-T1')!['statut'], 'actif', reason: 'sans motif : refus, rien n’est écrit');
      expect(find.text('Le formulaire comporte des erreurs.'), findsOneWidget);
      ToastsSigh.viderPourTests();
      ctl.poser('motif', 'Faute de frappe sur la durée');
      await toucherM14(t, find.text('Délivrer le certificat corrigé').last);
      final col = m.collection('pieces');
      final ancien = col.parId('PCE-T1')!;
      expect(ancien['statut'], 'archive');
      expect('${ancien['_motifArchivage']}', contains('Faute de frappe sur la durée'));
      expect(ancien['contenu'], 'Texte délivré', reason: 'l’ancien texte est conservé tel quel');
      final nouveau = col.actives.firstWhere((p) => p['corrige'] == 'PCE-T1');
      expect(nouveau['contenu'], 'Texte corrigé');
      expect(nouveau['corrigeReference'], ancien['reference']);
      expect(nouveau['reference'], isNot(ancien['reference']));
      expect(ancien['remplaceePar'], nouveau['id']);
      expect(col.toutes.length, 2, reason: 'RG-14 : aucune suppression');
    });
  });

  group('le texte d’un certificat à trame est réservé', () {
    casM14('sans le geste, aucun champ de texte au formulaire de délivrance (absents, pas grisés)', (t) async {
      final m = magasinM14();
      amorcerTypesCertificatsDirection(m);
      await ouvrirM14(t, m, 'm1-pieces', role: 'reception');
      await toucherM14(t, find.text('Délivrer une pièce').last);
      expect(find.byKey(const Key('kit:champ:contenu')), findsNothing);
      expect(find.byKey(const Key('kit:champ:typeId')), findsOneWidget);
    });

    casM14('le médecin voit le champ de texte à la délivrance', (t) async {
      final m = magasinM14();
      amorcerTypesCertificatsDirection(m);
      await ouvrirM14(t, m, 'm1-pieces', role: 'medecin');
      await toucherM14(t, find.text('Délivrer une pièce').last);
      expect(find.byKey(const Key('kit:champ:contenu')), findsOneWidget);
    });
  });

  group('les modèles de texte : version datée, motif, auteur ; réservés au geste', () {
    casM14('l’administrateur écrit l’écran mais n’a pas le geste : « Modèle de texte » est absent ; la Direction le voit', (t) async {
      final m = magasinM14();
      amorcerTypesCertificatsDirection(m);
      await ouvrirM14(t, m, 'cfg-types-piece', role: 'admin');
      expect(find.byKey(const Key('cfa:modele:TPC17')), findsNothing);
      await ouvrirM14(t, m, 'cfg-types-piece', role: 'direction');
      expect(find.byKey(const Key('cfa:modele:TPC17')), findsOneWidget);
    });

    casM14('une nouvelle version est datée, motivée, signée ; l’ancienne est conservée ; un certificat délivré ne change pas', (t) async {
      final m = magasinM14();
      amorcerTypesCertificatsDirection(m);
      deliverer(m);
      await ouvrirM14(t, m, 'cfg-types-piece', role: 'direction');
      await toucherM14(t, find.byKey(const Key('cfa:modele:TPC17')));
      final ctl = t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;
      ctl.poser('corps', texteRicheDepuisTexte('NOUVEAU {praticien} {patient} {duree} {dateDebut}'));
      await toucherM14(t, find.text('Enregistrer la version').last);
      expect(m.collection(colModelesCertificat).toutes, isEmpty, reason: 'sans motif : refus, rien n’est écrit');
      ToastsSigh.viderPourTests();
      ctl.poser('motif', 'Formulation validée par la Direction Médicale');
      await toucherM14(t, find.text('Enregistrer la version').last);
      final l = m.collection(colModelesCertificat).toutes;
      expect(l.length, 1);
      expect(l.first['version'], 1);
      expect(l.first['trame'], 'repos');
      expect(l.first['motif'], isNotEmpty);
      expect('${l.first['auteur']}', isNotEmpty);
      expect(texteRicheEnTexte(patCorpsModele('repos', l, '2026-10-30')), startsWith('NOUVEAU'));
      expect(m.collection('pieces').parId('PCE-T1')!['contenu'], 'Texte délivré', reason: 'un modèle modifié ne change jamais un certificat déjà délivré');
      expect(() => m.collection(colModelesCertificat).mettreAJour('${l.first['id']}', {'corps': 'autre'}), throwsA(isA<EcritureRefusee>()), reason: 'une version ne se réécrit pas');
    });
  });
}
