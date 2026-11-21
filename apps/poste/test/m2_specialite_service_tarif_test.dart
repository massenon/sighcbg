import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/tarifs_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m2/cs_tarifs_consultation.dart';

import 'aide_polices.dart';
import 'aide_qualite.dart' show ouvrir, toucher, saisir, cas, aujourdhui;
import 'm2_tarifs_consultation_test.dart' show magasin;

/// SPÉCIALITÉS ↔ SERVICES ↔ TARIFS (Direction, 24/11/2026) : créer une spécialité la rend service (champ « Service » de tous les écrans) et ouvre sa prestation de consultation « sans prix » ;
/// l'archiver la retire des choix ; « vice versa » : la prestation créée au catalogue se rattache à sa spécialité sans double saisie. Aucun tarif n'est écrit dans le code.
void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  Map<String, Object?> spec(Magasin m, String code) => m.collection('specialites').toutes.firstWhere((x) => x['code'] == code);

  group('la prestation de consultation « sans prix » d\'une spécialité', () {
    test('une spécialité sans acte de consultation reçoit sa prestation (famille CONSULTATION), sans version ; rejouable', () {
      final m = magasin();
      final versionsAvant = m.collection('versionsTarif').toutes.length;
      expect(spec(m, 'sante-publique')['acteConsultation'], anyOf(isNull, ''));
      final ouverts = assurerConsultationsSpecialites(m, horloge: () => aujourdhui);
      expect(ouverts, containsAll(['CONS-SANTE-PUBLIQUE']));
      final p = TarifsPoste.lire(m).parCode['CONS-SANTE-PUBLIQUE']!;
      expect(p['famille'], 'CONSULTATION');
      expect(p['codeSpecialite'], 'sante-publique');
      expect(m.collection('versionsTarif').toutes.length, versionsAvant, reason: 'aucune version : aucun prix écrit');
      expect(spec(m, 'sante-publique')['codePrixConsultation'], 'CONS-SANTE-PUBLIQUE');
      // La DAF est prévenue, une seule fois.
      expect(m.collection('notifications').toutes.where((n) => n['reference'] == 'CONS-SANTE-PUBLIQUE'), hasLength(1));
      // Le type de consultation de la spécialité passe par cette prestation : « à valider », jamais zéro ; pas de doublon dans la liste.
      final t = typeConsultationDe(m, 'spec:sante-publique')!;
      expect(t.codePrix, 'CONS-SANTE-PUBLIQUE');
      expect(prixDuType(m, t, tarIso(aujourdhui)).absent, isTrue);
      expect(typesConsultation(m).where((x) => x.valeur == 'CONS-SANTE-PUBLIQUE'), isEmpty);
      // Une spécialité déjà rattachée à son acte (cardiologie : CH01) n'est pas touchée ; rejouer n'ouvre plus rien.
      expect(TarifsPoste.lire(m).parCode['CONS-CARDIOLOGIE'], isNull);
      expect(assurerConsultationsSpecialites(m, horloge: () => aujourdhui), isEmpty);
    });

    test('une spécialité créée plus tard : sa prestation s\'ouvre, elle est un service ; archivée, elle quitte les choix et les types', () {
      final m = magasin();
      assurerConsultationsSpecialites(m);
      final ins = m.collection('specialites').inserer({'code': 'dermatologie', 'libelle': 'Dermatologie', 'statut': 'actif', 'ordre': 99, 'modele': {'version': 1, 'sections': []}}, prefixe: 'SPE');
      expect(ServicesClinique.libelles(), contains('Dermatologie'));
      expect(assurerConsultationsSpecialites(m), ['CONS-DERMATOLOGIE']);
      final t = typeConsultationDe(m, 'spec:dermatologie')!;
      expect(prixDuType(m, t, tarIso(aujourdhui)).absent, isTrue);
      m.collection('specialites').archiver(ins.fiche['id']);
      expect(ServicesClinique.libelles(), isNot(contains('Dermatologie')));
      expect(typesConsultation(m).where((x) => x.valeur == 'spec:dermatologie' || x.valeur == 'CONS-DERMATOLOGIE'), isEmpty);
      // La prestation et son historique ne sont jamais supprimés (RG-14).
      expect(TarifsPoste.lire(m).parCode['CONS-DERMATOLOGIE'], isNotNull);
    });

    test('un référentiel de prix absent (poste neuf) : rien n\'est inventé', () {
      final m = Magasin({'specialites': specFichesDeBase(), 'tarifs': const <Fiche>[], 'versionsTarif': const <Fiche>[]});
      expect(assurerConsultationsSpecialites(m), isEmpty);
    });
  });

  group('à l\'écran', () {
    cas('« Nouvelle spécialité » la crée, la rend service et ouvre sa prestation ; « Tarifs de consultation » la montre « à valider »', (t) async {
      final m = magasin();
      await ouvrir(t, m, 'm2-specialites', role: 'admin');
      await toucher(t, find.text('Nouvelle spécialité').first);
      final ctl = t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;
      ctl.poser('libelle', 'Dermatologie');
      ctl.poser('code', 'dermatologie');
      ctl.poser('appareils', [csAppareils.first['code']]);
      await t.pump();
      await toucher(t, find.text('Créer la spécialité').last);
      expect(m.collection('specialites').actives.any((x) => x['code'] == 'dermatologie'), isTrue);
      expect(ServicesClinique.libelles(), contains('Dermatologie'));
      expect(TarifsPoste.lire(m).parCode['CONS-DERMATOLOGIE'], isNotNull);
      await ouvrir(t, m, 'm2-tarifs-consultation', role: 'admin');
      await t.enterText(find.byType(TextField).first, 'Dermatologie');
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Consultation — Dermatologie'), findsOneWidget);
      expect(find.text('à valider'), findsWidgets);
      expect(find.text('CONS-DERMATOLOGIE'), findsOneWidget);
    });

    cas('vice versa : la prestation créée à « Nouvelle prestation » se rattache à sa spécialité sans double saisie', (t) async {
      final m = magasin();
      await ouvrir(t, m, 'm2-tarifs-consultation', role: 'admin');
      await t.enterText(find.byType(TextField).first, 'Santé publique');
      await t.pump(const Duration(milliseconds: 400));
      await toucher(t, find.byTooltip('Proposer / Modifier le prix').first);
      final ctl = t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;
      expect(ctl.champs.any((c) => c.nom == 'specialite'), isTrue);
      expect('${ctl['specialite']}', 'sante-publique', reason: 'la spécialité est préremplie : aucune double saisie');
      ctl.poser('code', 'CONS-SP');
      ctl.poser('prixNonAssure', '4000');
      ctl.poser('etatAssure', 'unique');
      ctl.poser('motif', 'Test : consultation de santé publique');
      await t.pump();
      await toucher(t, find.widgetWithText(BoutonSigh, 'Valider'));
      expect(spec(m, 'sante-publique')['codePrixConsultation'], 'CONS-SP');
      expect(typeConsultationDe(m, 'spec:sante-publique')!.codePrix, 'CONS-SP');
      expect(prixDuType(m, typeConsultationDe(m, 'spec:sante-publique')!, tarIso(aujourdhui)).na, 4000);
    });
  });
}
