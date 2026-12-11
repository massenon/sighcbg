import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final maintenant = DateTime.utc(2026, 12, 6, 9);
  test('doublons probables : nom, prénom et date de naissance (si connue)', () {
    final p = {'id': 'P1', 'nom': 'ESSAI', 'prenom': 'Un', 'dateNaissance': '1990-01-01'};
    final l = patDoublonsProbables(p, [
      p,
      {'id': 'P2', 'nom': 'essai ', 'prenom': 'un', 'dateNaissance': '1990-01-01'},
      {'id': 'P3', 'nom': 'ESSAI', 'prenom': 'Un'},
      {'id': 'P4', 'nom': 'ESSAI', 'prenom': 'Un', 'dateNaissance': '1991-01-01'},
      {'id': 'P5', 'nom': 'ESSAI', 'prenom': 'Un', 'statut': 'archive'},
    ]);
    expect([for (final x in l) x['id']], ['P2', 'P3']);
  });

  test('fusion : refus nommés ; l’absorbé porte le renvoi, le gardé la trace', () {
    final a = {'id': 'P1', 'code': 'X/1/26'}, b = {'id': 'P2', 'code': 'X/2/26'};
    expect(patFusionnerDoublons(a, a, motif: 'm', auteur: 'x', maintenant: maintenant).refus, startsWith('FUSION_MEME_DOSSIER'));
    expect(patFusionnerDoublons(a, {...b, 'statut': 'archive'}, motif: 'm', auteur: 'x', maintenant: maintenant).refus, startsWith('FUSION_DOSSIER_INACTIF'));
    expect(patFusionnerDoublons(a, b, motif: ' ', auteur: 'x', maintenant: maintenant).refus, startsWith('FUSION_MOTIF_REQUIS'));
    final r = patFusionnerDoublons(a, b, motif: 'même personne', auteur: 'admin', maintenant: maintenant);
    expect(r.refus, isNull);
    expect(r.patchAbsorbee!['fusionneDans'], 'P1');
    expect(r.patchAbsorbee!['fusionneDansCode'], 'X/1/26');
    expect((r.patchPrincipale!['dossiersAbsorbes'] as List).single, containsPair('code', 'X/2/26'));
    expect(r.patchPrincipale!.containsKey('code'), isFalse, reason: 'RG-01 : le code ne change pas');
  });

  test('signature d’une pièce : sans objet, à signer, signée ; aucun champ figé touché', () {
    expect(patStatutSignature({'exigeSignataire': false}).code, 'sans_objet');
    expect(patStatutSignature({}).code, 'a_signer');
    final s = patConstaterSignature({'id': 'PC1'}, 'agent', maintenant);
    expect(s.refus, isNull);
    expect(patStatutSignature({...s.patch!}).code, 'signee');
    expect(patConstaterSignature({'signeeLe': 'x'}, 'agent', maintenant).refus, startsWith('SIGNATURE_DEJA_CONSTATEE'));
    expect(patConstaterSignature({'exigeSignataire': false}, 'agent', maintenant).refus, startsWith('SIGNATURE_SANS_OBJET'));
    for (final k in s.patch!.keys) {
      expect(patChampsPieceFiges.contains(k), isFalse);
    }
    expect(patGardePiece('modifier', {'id': 'PC1', ...s.patch!}, {'id': 'PC1'}), isNull);
  });

  test('numérisation : scanné, indexé sur un dossier actif, rejeté avec motif', () {
    final pats = [{'id': 'P1', 'code': 'X/1/26', 'nom': 'ESSAI', 'prenom': 'Un'}, {'id': 'P9', 'statut': 'archive'}];
    expect(patStatutNumerisation({}, pats), 'scanne');
    expect(patStatutNumerisation({'patientId': 'P9'}, pats), 'scanne');
    expect(patStatutNumerisation({'patientId': 'P1'}, pats), 'indexe');
    expect(patIndexerDocument({}, pats[1], 'x', maintenant).refus, startsWith('DOSSIER_INTROUVABLE'));
    final i = patIndexerDocument({}, pats[0], 'x', maintenant);
    expect(patStatutNumerisation(i.patch!, pats), 'indexe');
    expect(patRejeterDocument({}, ' ', 'x', maintenant).refus, startsWith('MOTIF_REQUIS'));
    expect(patStatutNumerisation({'patientId': 'P1', ...patRejeterDocument({}, 'illisible', 'x', maintenant).patch!}, pats), 'rejete');
  });

  test('demande externe : enregistré, facturé, résultat remis', () {
    expect(patStatutExterne({'bloqueParPaiement': true, 'etatAnalyse': 'en_attente'}).code, 'enregistre');
    expect(patStatutExterne({'bloqueParPaiement': false, 'etatAnalyse': 'en_attente'}).code, 'facture');
    expect(patStatutExterne({'examenCode': 'E', 'statut': 'payee'}).code, 'facture');
    final pret = {'examenCode': 'E', 'statut': 'validee'};
    expect(patStatutExterne(pret).resultatPret, isTrue);
    expect(patRemettreResultat({'examenCode': 'E', 'statut': 'payee'}, 'x', maintenant).refus, startsWith('RESULTAT_NON_VALIDE'));
    final r = patRemettreResultat(pret, 'x', maintenant);
    expect(patStatutExterne({...pret, ...r.patch!}).code, 'resultat_remis');
    expect(patRemettreResultat({...pret, ...r.patch!}, 'x', maintenant).refus, startsWith('RESULTAT_DEJA_REMIS'));
  });
}
