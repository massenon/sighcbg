import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// L'utilisateur attribué sur son appareil : comptes reçus par poste, refus à l'arrivée, première connexion par le code d'appairage (Direction, 24/11/2026).
void main() {
  UaFicheCompte f(String id, {String statut = 'actif', bool archive = false}) => (id: id, data: {'id': id, 'statut': statut, 'role': 'caissier'}, archive: archive);
  final comptes = [f('USR001'), f('USR002'), f('USR003', statut: 'archive'), f('USR004'), f('USR005', archive: true)];

  group('comptes reçus par un poste fileul', () {
    test('un poste ATTRIBUÉ ne reçoit que SON compte et SON empreinte', () {
      final r = uaComptesDuPoste(utilisateurAttribue: 'USR002', comptes: comptes, attribuesAilleurs: {'USR004'});
      expect(r.comptes, {'USR002'});
      expect(r.empreintes, {'USR002'});
    });
    test('un poste attribué à un compte révoqué reçoit la fiche, jamais l’empreinte', () {
      final r = uaComptesDuPoste(utilisateurAttribue: 'USR003', comptes: comptes, attribuesAilleurs: const {});
      expect(r.comptes, {'USR003'});
      expect(r.empreintes, isEmpty);
    });
    test('un poste PARTAGÉ reçoit les comptes, mais pas l’empreinte des comptes qui n’ouvrent pas de session sur lui', () {
      final r = uaComptesDuPoste(utilisateurAttribue: '', comptes: comptes, attribuesAilleurs: {'USR004'});
      expect(r.comptes, {'USR001', 'USR002', 'USR003', 'USR004', 'USR005'});
      // USR003 archivé, USR005 archivé au journal, USR004 attribué à un autre poste.
      expect(r.empreintes, {'USR001', 'USR002'});
    });
  });

  group('refus à l’arrivée', () {
    test('le poste refuse toute fiche de compte étrangère ; un poste partagé n’en a pas', () {
      expect(uaFicheEtrangere(collection: 'identifiants', ficheId: 'USR001', utilisateurAttribue: 'USR002'), isTrue);
      expect(uaFicheEtrangere(collection: 'utilisateurs', ficheId: 'USR001', utilisateurAttribue: 'USR002'), isTrue);
      expect(uaFicheEtrangere(collection: 'utilisateurs', ficheId: 'USR002', utilisateurAttribue: 'USR002'), isFalse);
      expect(uaFicheEtrangere(collection: 'patients', ficheId: 'P1', utilisateurAttribue: 'USR002'), isFalse);
      expect(uaFicheEtrangere(collection: 'identifiants', ficheId: 'USR001', utilisateurAttribue: null), isFalse);
    });
    test('la mère refuse l’empreinte d’un autre compte que l’utilisateur attribué, ou d’un compte révoqué', () {
      final actif = {'id': 'USR002', 'statut': 'actif'};
      expect(uaRefusEmpreinteDuPoste(utilisateurAttribue: 'USR002', compteId: 'USR002', compte: actif), isNull);
      expect(uaRefusEmpreinteDuPoste(utilisateurAttribue: 'USR002', compteId: 'USR001', compte: actif)?.code, uaPosteAttribueAUnAutre);
      expect(uaRefusEmpreinteDuPoste(utilisateurAttribue: 'USR002', compteId: 'USR002', compte: {'statut': 'archive'})?.code, uaCompteRevoque);
      expect(uaRefusEmpreinteDuPoste(utilisateurAttribue: 'USR002', compteId: 'USR002', compte: actif, compteArchive: true)?.code, uaCompteRevoque);
      expect(uaRefusEmpreinteDuPoste(utilisateurAttribue: 'USR002', compteId: 'USR002', compte: null)?.code, uaCompteRevoque);
      // Poste partagé : un compte inconnu de la mère n'est pas jugé ici ; un compte révoqué l'est.
      expect(uaRefusEmpreinteDuPoste(utilisateurAttribue: null, compteId: 'USR009', compte: null), isNull);
      expect(uaRefusEmpreinteDuPoste(utilisateurAttribue: '', compteId: 'USR001', compte: {'actif': false})?.code, uaCompteRevoque);
    });
  });

  group('première connexion par le code d’appairage', () {
    test('code valable : première connexion ; code consommé : déjà utilisé ; autre saisie sans mot de passe : code invalide', () {
      expect(uaIssueCode(codeConnu: true, consomme: false, correspond: true, motDePasseDefini: false), UaIssueCode.premiereConnexion);
      expect(uaIssueCode(codeConnu: true, consomme: false, correspond: true, motDePasseDefini: true), UaIssueCode.premiereConnexion);
      expect(uaIssueCode(codeConnu: true, consomme: true, correspond: true, motDePasseDefini: true), UaIssueCode.dejaUtilise);
      expect(uaIssueCode(codeConnu: true, consomme: false, correspond: false, motDePasseDefini: false), UaIssueCode.invalide);
      expect(uaIssueCode(codeConnu: true, consomme: false, correspond: false, motDePasseDefini: true), UaIssueCode.cheminOrdinaire);
      expect(uaIssueCode(codeConnu: true, consomme: true, correspond: false, motDePasseDefini: true), UaIssueCode.cheminOrdinaire);
      expect(uaIssueCode(codeConnu: false, consomme: false, correspond: false, motDePasseDefini: false), UaIssueCode.cheminOrdinaire);
    });
    test('le mot de passe défini suit la politique : MOT_DE_PASSE_FAIBLE nomme la règle manquante', () {
      final r = uaRefusNouveauMotDePasse('court', 'court', identifiant: 'awa.caisse');
      expect(r?.code, uaMotDePasseFaible);
      expect(r!.motif, isNotEmpty);
      expect(uaRefusNouveauMotDePasse('Baguidi#2026Fort', 'Baguidi#2026Fort', identifiant: 'awa.caisse'), isNull);
      expect(uaRefusNouveauMotDePasse('Baguidi#2026Fort', 'autre', identifiant: 'awa.caisse')?.code, uaMotDePasseFaible);
    });
    test('les cinq refus sont nommés (code, motif, geste) sans secret', () {
      for (final c in [uaCodeAppairageInvalide, uaCodeDejaUtilise, uaMotDePasseFaible, uaCompteRevoque, uaPosteAttribueAUnAutre]) {
        final r = uaRefus(c);
        expect(r.code, c);
        expect(r.motif, isNotEmpty);
        expect(r.geste, isNotEmpty);
      }
      expect(uaLibelleMotDePasseDefini(1), 'Oui');
      expect(uaLibelleMotDePasseDefini(null), 'Non');
    });
  });

  test('notification « première connexion de X », sans le code ni le mot de passe', () {
    final n = appNotification({'type': appEvtPremiereConnexion, 'etiquette': 'Caisse 2', 'role': 'fileul', 'utilisateur_libelle': 'Awa Caisse (Caissier)', 'code': 'ABCD2345'});
    expect(n.titre, 'Première connexion : « Caisse 2 »');
    expect(n.detail, contains('Première connexion de Awa Caisse (Caissier)'));
    expect(n.detail, isNot(contains('ABCD2345')));
  });
}
