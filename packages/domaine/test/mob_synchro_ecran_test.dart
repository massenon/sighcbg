import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// L'écran « Synchronisation » du téléphone, le réappairage et l'exécutant inconnu se lisent sans jargon (Direction, 23/11/2026).
void main() {
  test('le réappairage n\'est demandé qu\'à un téléphone appairé, qui ouvre « Mon service », et dont la fiche d\'appairage ne porte aucun service', () {
    expect(mobReappairageRequis(appaire: true, ouvreMonService: true, serviceAffecte: ''), isTrue);
    expect(mobReappairageRequis(appaire: true, ouvreMonService: true, serviceAffecte: '  '), isTrue);
    expect(mobReappairageRequis(appaire: true, ouvreMonService: true, serviceAffecte: 'Hospitalisation A'), isFalse);
    expect(mobReappairageRequis(appaire: true, ouvreMonService: false, serviceAffecte: ''), isFalse, reason: 'un médecin ou la réception n\'a pas besoin de service');
    expect(mobReappairageRequis(appaire: false, ouvreMonService: true, serviceAffecte: ''), isFalse);
    expect(mobMessageReappairage, 'Cet appareil doit être réapparié : demandez un nouveau code qui nomme votre service');
  });

  test('un refus EXECUTANT_INCONNU se lit sans jargon, le code reste le code technique', () {
    final l = mobDepotServiceLire({'etat': 'refusee', 'resultatCode': 'EXECUTANT_INCONNU', 'resultatMotif': 'technique', 'resultatGeste': 'x'});
    expect(l.etat, EtatDepotService.refuse);
    expect(l.code, 'EXECUTANT_INCONNU');
    expect(l.texte, contains('votre nom d’appairage ne correspond à aucun agent : contactez l’administrateur'));
    expect(l.texte, isNot(contains('technique')));
    // un autre refus garde le motif de la mère
    expect(mobDepotServiceLire({'etat': 'refusee', 'resultatCode': 'HORS_SERVICE', 'resultatMotif': 'pas votre service'}).texte, contains('pas votre service'));
  });

  test('les erreurs de synchronisation se disent sans jargon : jamais un code brut', () {
    for (final c in ['reseau', 'jeton_invalide', 'jeton_expire', 'appareil_revoque', 'epoch_inconnue', 'ecart_version', 'trou', 'authentification', 'code_invalide', 'appareil_deja_appaire', 'inconnu_du_logiciel']) {
      final t = mobTexteErreurSync(c);
      expect(t, isNotEmpty, reason: c);
      expect(t, isNot(contains(c == 'inconnu_du_logiciel' ? c : '_')), reason: 'aucun identifiant technique dans la phrase : $c');
    }
    expect(mobTexteErreurSync(null), isEmpty);
    expect(mobTexteErreurSync(''), isEmpty);
    expect(mobRefusReappairage('code_expire').motif, contains('pas valable'));
  });

  test('la dernière synchronisation réussie est datée, ou le dit quand il n\'y en a pas', () {
    final maintenant = DateTime.utc(2026, 11, 23, 15, 0);
    expect(mobPhraseDerniereSynchro(null, maintenant), contains('Aucune synchronisation réussie'));
    final p = mobPhraseDerniereSynchro(maintenant.subtract(const Duration(minutes: 12)), maintenant);
    expect(p, startsWith('Dernière synchronisation réussie : 23/11/2026'));
    expect(p, contains('il y a 12 min'));
    expect(mobPhraseDerniereSynchro(maintenant.subtract(const Duration(hours: 5)), maintenant), contains('il y a 5 h'));
  });

  test('le canal et l\'interrupteur de publication se disent', () {
    expect(mobPhraseCanal(horsLigne: false, suspendu: false), contains('connecté'));
    expect(mobPhraseCanal(horsLigne: true, suspendu: false), contains('hors ligne'));
    expect(mobPhraseCanal(horsLigne: false, suspendu: true), contains('suspendu'));
    expect(mobPhrasePublication(null), contains('ouverte'));
    expect(mobPhrasePublication(DateTime.utc(2026, 11, 23, 8, 5)), contains('suspendue'));
  });
}
