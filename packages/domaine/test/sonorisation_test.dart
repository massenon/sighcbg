import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  group('catalogue', () {
    test('une vingtaine d’événements, codes uniques et stables, aucune phrase nominative', () {
      expect(catalogueSonore.length, inInclusiveRange(18, 30));
      expect({for (final e in catalogueSonore) e.code}.length, catalogueSonore.length);
      for (final e in catalogueSonore) {
        expect(refusGabaritSonore(e.gabarit), isNull, reason: e.code);
        expect(RegExp(r'^[a-z_]+$').hasMatch(e.code), isTrue);
        expect(categoriesSonores.containsKey(e.categorie), isTrue, reason: e.code);
      }
      expect(catalogueSonore.where((e) => e.branche).length, greaterThanOrEqualTo(6));
    });
    test('la bienvenue cite la clinique de l’identité', () {
      final e = evenementSonore('accueil_bienvenue')!;
      expect(phraseParlee(e, variables: {'clinique': 'Clinique Exemple'}).phrase, 'Soyez les bienvenus à la Clinique Exemple.');
      expect(phraseParlee(e).phrase, isNull, reason: 'sans nom de clinique, pas de phrase à trou');
      expect(nomParleDeLIdentite('CLINIQUE EXEMPLE'), 'Clinique Exemple');
      expect(nomParleDeLIdentite('CLINIQUE DU CŒUR SARL'), 'Clinique du Cœur Sarl');
    });
  });

  group('aucune donnée nominative (S-1)', () {
    for (final v in ['nom', 'patient', 'prenom', 'medecin', 'telephone', 'dossier', 'PATIENT']) {
      test('{{$v}} est refusé en nommant', () {
        final r = refusGabaritSonore('{{$v}} est attendu au cabinet.');
        expect(r, isNotNull);
        expect(r!.code, sonRefusNominatif);
        expect(r.motif, isNotEmpty);
        expect(r.geste, isNotEmpty);
      });
    }
    test('variable inconnue refusée, variables admises acceptées', () {
      expect(refusGabaritSonore('Bonjour {{xyz}}')!.code, sonRefusVariable);
      expect(refusGabaritSonore('{{nombre}} produits à la {{clinique}}'), isNull);
      expect(refusGabaritSonore('Phrase sans variable.'), isNull);
    });
    test('un événement à gabarit nominatif ne produit aucune phrase', () {
      const e = EvenementSonore('x', 'X', 'accueil', '{{patient}} est attendu', GraviteSon.information);
      final r = phraseParlee(e, variables: {'patient': 'Untel'});
      expect(r.phrase, isNull);
      expect(r.refus!.code, sonRefusNominatif);
    });
  });

  group('plages silencieuses', () {
    final nuit = const PlageSilencieuse(22 * 60, 6 * 60);
    test('à cheval sur minuit', () {
      expect(nuit.contient(DateTime(2026, 12, 2, 23, 0)), isTrue);
      expect(nuit.contient(DateTime(2026, 12, 2, 3, 30)), isTrue);
      expect(nuit.contient(DateTime(2026, 12, 2, 6, 0)), isFalse);
      expect(nuit.contient(DateTime(2026, 12, 2, 12, 0)), isFalse);
      expect(nuit.contient(DateTime(2026, 12, 2, 22, 0)), isTrue);
    });
    test('plage du jour et plage vide', () {
      expect(const PlageSilencieuse(12 * 60, 14 * 60).contient(DateTime(2026, 1, 1, 13)), isTrue);
      expect(const PlageSilencieuse(600, 600).contient(DateTime(2026, 1, 1, 10)), isFalse);
    });
    test('HH:mm', () {
      expect(PlageSilencieuse.minutesDe('22:00'), 1320);
      expect(PlageSilencieuse.minutesDe('24:00'), isNull);
      expect(PlageSilencieuse.minutesDe('abc'), isNull);
      expect(PlageSilencieuse.hhmm(375), '06:15');
    });
  });

  group('réglages', () {
    test('défauts : 70, silence 22:00–06:00, 30 s, tous actifs', () {
      const r = ReglagesSonorisation();
      expect(r.volume, 70);
      expect(r.plages.single, const PlageSilencieuse(1320, 360));
      expect(r.delaiAntiRafaleSecondes, 30);
      expect(r.actif('stock_rupture'), isTrue);
      expect(r.refus(), isEmpty);
    });
    test('volume hors bornes refusé en nommant', () {
      expect(const ReglagesSonorisation(volume: 101).refus().single.code, sonRefusVolume);
      expect(const ReglagesSonorisation(volume: -1).refus().single.code, sonRefusVolume);
      expect(const ReglagesSonorisation(volume: 0).refus(), isEmpty);
      expect(const ReglagesSonorisation(volume: 100).refus(), isEmpty);
    });
    test('rappel de rendez-vous : 15 min par défaut, 0 à 1440 admis, sinon refus nommé', () {
      expect(const ReglagesSonorisation().rappelRendezVousMinutes, 15);
      expect(const ReglagesSonorisation(rappelRendezVousMinutes: 0).refus(), isEmpty);
      expect(const ReglagesSonorisation(rappelRendezVousMinutes: 1441).refus().single.code, sonRefusDelai);
      expect(const ReglagesSonorisation(rappelRendezVousMinutes: -5).refus().single.code, sonRefusDelai);
      expect(ReglagesSonorisation.depuisJson(const ReglagesSonorisation(rappelRendezVousMinutes: 45).versJson()).rappelRendezVousMinutes, 45);
    });
    test('aller-retour JSON, lecture tolérante', () {
      final r = const ReglagesSonorisation().avec(volume: 40, sourdine: true).avecEvenement('stock_rupture', false);
      final b = ReglagesSonorisation.depuisJson(r.versJson());
      expect(b.volume, 40);
      expect(b.sourdine, isTrue);
      expect(b.actif('stock_rupture'), isFalse);
      expect(b.actif('notification_recue'), isTrue);
      expect(ReglagesSonorisation.depuisJson('n’importe quoi').volume, 70);
      expect(versionsSonorisationDepuisJson('{pas du json'), isEmpty);
    });
    test('versionnés par date : la plus récente atteinte', () {
      final v = [
        VersionReglagesSonorisation(DateTime.utc(2026, 12, 1), const ReglagesSonorisation(volume: 50)),
        VersionReglagesSonorisation(DateTime.utc(2026, 12, 10), const ReglagesSonorisation(volume: 90)),
      ];
      expect(reglagesSonorisationAu(v, DateTime.utc(2026, 11, 30)).volume, 70, reason: 'avant toute version : le défaut');
      expect(reglagesSonorisationAu(v, DateTime.utc(2026, 12, 5)).volume, 50);
      expect(reglagesSonorisationAu(v, DateTime.utc(2026, 12, 10)).volume, 90);
      final rond = versionsSonorisationDepuisJson(versionsSonorisationVersJson(v));
      expect(rond.length, 2);
      expect(reglagesSonorisationAu(rond, DateTime.utc(2027)).volume, 90);
    });
  });

  group('décision d’annonce', () {
    final jour = DateTime(2026, 12, 2, 10, 0);
    test('annoncer, puis anti-rafale, puis de nouveau après le délai', () {
      final m = MoteurAnnonces();
      const r = ReglagesSonorisation();
      expect(m.decider('caisse_alerte', jour, r), RaisonSon.annoncer);
      expect(m.decider('caisse_alerte', jour.add(const Duration(seconds: 10)), r), RaisonSon.antiRafale);
      expect(m.decider('stock_seuil', jour.add(const Duration(seconds: 10)), r), RaisonSon.annoncer, reason: 'un autre événement n’est pas bloqué');
      expect(m.decider('caisse_alerte', jour.add(const Duration(seconds: 31)), r), RaisonSon.annoncer);
    });
    test('sourdine, événement désactivé, plage silencieuse, volume nul, inconnu', () {
      final m = MoteurAnnonces();
      expect(m.decider('caisse_alerte', jour, const ReglagesSonorisation(sourdine: true)), RaisonSon.sourdine);
      expect(m.decider('caisse_alerte', jour, const ReglagesSonorisation().avecEvenement('caisse_alerte', false)), RaisonSon.evenementDesactive);
      expect(m.decider('caisse_alerte', DateTime(2026, 12, 2, 23, 0), const ReglagesSonorisation()), RaisonSon.plageSilencieuse);
      expect(m.decider('caisse_alerte', DateTime(2026, 12, 2, 7, 0), const ReglagesSonorisation()), RaisonSon.annoncer);
      expect(m.decider('stock_seuil', jour, const ReglagesSonorisation(volume: 0)), RaisonSon.volumeNul);
      expect(m.decider('code_inconnu', jour, const ReglagesSonorisation()), RaisonSon.evenementInconnu);
      expect(RaisonSon.antiRafale.code, 'anti_rafale');
    });
    test('critique : passe malgré la sourdine, la plage silencieuse et l’anti-rafale ; seule la désactivation de l’événement la tait (le volume est relevé au plancher)', () {
      final m = MoteurAnnonces();
      expect(evenementSonore('stock_rupture')!.critique, isTrue);
      expect(evenementSonore('alerte_critique')!.critique, isTrue);
      expect(evenementSonore('caisse_alerte')!.critique, isFalse);
      expect([for (final e in catalogueSonore) if (e.critique) e.code], ['alerte_critique', 'stock_rupture'], reason: 'les critiques sont un choix de la Direction, pas un effet de bord');
      const calme = ReglagesSonorisation(sourdine: true);
      final nuit = DateTime(2026, 12, 2, 23, 0);
      expect(m.decider('stock_rupture', nuit, calme), RaisonSon.annoncer, reason: 'sourdine ET plage 22h-06h');
      expect(m.decider('stock_rupture', nuit.add(const Duration(seconds: 1)), calme), RaisonSon.annoncer, reason: 'pas d’anti-rafale');
      expect(m.decider('alerte_critique', nuit, calme), RaisonSon.annoncer);
      expect(m.decider('stock_rupture', jour, const ReglagesSonorisation().avecEvenement('stock_rupture', false)), RaisonSon.evenementDesactive, reason: 'l’activation par événement reste');
      expect(m.decider('stock_rupture', jour, const ReglagesSonorisation(volume: 0)), RaisonSon.annoncer, reason: 'volume relevé au plancher : une critique ne se tait pas par le volume');
      expect(m.decider('stock_rupture', jour, const ReglagesSonorisation(volume: 0, volumePlancherCritique: 0)), RaisonSon.volumeNul, reason: 'seul un plancher réglé à 0 la rend muette');
      expect(m.decider('stock_seuil', jour, const ReglagesSonorisation(volume: 0)), RaisonSon.volumeNul, reason: 'le plancher ne concerne pas les autres événements');
      expect(m.decider('caisse_alerte', nuit, calme), RaisonSon.sourdine, reason: 'une alerte importante, elle, se tait');
    });
    test('plancher de volume des alertes critiques (03/12/2026) : 50 % par défaut, relevé pour les critiques seulement, versionné, borné', () {
      expect(sonVolumePlancherCritiqueDefaut, 50);
      const r = ReglagesSonorisation(volume: 20);
      expect(r.volumePlancherCritique, 50);
      expect(r.volumeEffectif('stock_rupture'), 50, reason: 'critique : relevé au plancher');
      expect(r.volumeEffectif('alerte_critique'), 50);
      expect(r.volumeEffectif('caisse_alerte'), 20, reason: 'important : jamais relevé');
      expect(r.volumeEffectif('notification_recue'), 20, reason: 'information : jamais relevé');
      expect(r.volumeEffectif('code_inconnu'), 20);
      expect(const ReglagesSonorisation(volume: 80).volumeEffectif('stock_rupture'), 80, reason: 'au-dessus du plancher : le volume réglé');
      expect(const ReglagesSonorisation(volume: 0).volumeEffectif('stock_rupture'), 50);
      expect(const ReglagesSonorisation(volume: 0).volumeEffectif('stock_seuil'), 0);
      // La désactivation de l'événement critique reste possible.
      expect(MoteurAnnonces().decider('stock_rupture', jour, r.avecEvenement('stock_rupture', false)), RaisonSon.evenementDesactive);
      // Versionné avec les réglages : aller-retour JSON, valeur absente = défaut, bornes refusées en nommant.
      final b = ReglagesSonorisation.depuisJson(const ReglagesSonorisation(volumePlancherCritique: 65).versJson());
      expect(b.volumePlancherCritique, 65);
      expect(ReglagesSonorisation.depuisJson({'volume': 30}).volumePlancherCritique, 50);
      expect(const ReglagesSonorisation(volumePlancherCritique: 101).refus().single.code, sonRefusPlancher);
      expect(const ReglagesSonorisation(volumePlancherCritique: -1).refus().single.code, sonRefusPlancher);
      expect(const ReglagesSonorisation(volumePlancherCritique: 0).refus(), isEmpty);
      final v = [
        VersionReglagesSonorisation(DateTime.utc(2026, 12, 1), const ReglagesSonorisation()),
        VersionReglagesSonorisation(DateTime.utc(2026, 12, 10), const ReglagesSonorisation(volumePlancherCritique: 70)),
      ];
      expect(reglagesSonorisationAu(v, DateTime.utc(2026, 12, 5)).volumePlancherCritique, 50);
      expect(reglagesSonorisationAu(v, DateTime.utc(2026, 12, 10)).volumePlancherCritique, 70);
    });
    test('une annonce non décidée n’ouvre pas la fenêtre anti-rafale', () {
      final m = MoteurAnnonces();
      expect(m.decider('caisse_alerte', jour, const ReglagesSonorisation(sourdine: true)), RaisonSon.sourdine);
      expect(m.decider('caisse_alerte', jour, const ReglagesSonorisation()), RaisonSon.annoncer);
    });
  });
}
