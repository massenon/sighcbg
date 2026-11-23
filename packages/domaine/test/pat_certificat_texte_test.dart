import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Le texte d'un certificat (Direction, 23/11/2026) : figé une fois délivré, rédigé par un rôle autorisé seulement, modèles versionnés par date avec motif.
Map<String, Object?> piece({String statut = 'actif'}) => {
      'id': 'P1',
      'statut': statut,
      'reference': 'CRP 1/1/CBG/DG-DE/2026',
      'typeId': 'TPC17',
      'contenu': 'Texte délivré',
      'medecin': 'Dr X',
      'dateDelivrance': '2026-11-23',
      'remisA': 'L’intéressé(e)',
      'montant': 5000,
      'factureId': 'F1',
    };

Map<String, Object?> version(int n, String effet, {String corps = 'Je soussigné(e), {praticien}, certifie que {patient} doit se reposer {duree} jour(s) à compter du {dateDebut}.', String statut = 'actif'}) =>
    {'id': 'M$n', 'statut': statut, 'trame': 'repos', 'version': n, 'dateEffet': effet, 'corps': corps, 'motif': 'm', 'auteur': 'Dr Y', 'creeLe': '2026-11-01T00:00:00Z'};

void main() {
  group('une pièce délivrée est figée', () {
    test('réécrire le texte, le signataire, la date ou le destinataire est refusé (CERTIFICAT_FIGE)', () {
      final p = piece();
      for (final k in ['contenu', 'medecin', 'dateDelivrance', 'remisA', 'reference', 'typeId']) {
        final r = patGardePiece('modifier', {...p, k: 'autre'}, p);
        expect(r, isNotNull, reason: k);
        expect(r, startsWith(codeCertificatFige));
        expect(r, contains('Geste'));
      }
    });
    test('l’archivage, son motif et la pièce de remplacement restent permis ; l’insertion aussi', () {
      final p = piece();
      expect(patGardePiece('modifier', {...p, '_motifArchivage': 'erreur', 'remplaceePar': 'P2'}, p), isNull);
      expect(patGardePiece('archiver', p, p), isNull);
      expect(patGardePiece('inserer', p, null), isNull);
    });
  });

  group('le texte est réservé', () {
    test('un type à trame sans le geste : refus nommé CERTIFICAT_TEXTE_RESERVE avec motif et geste', () {
      final r = patRefusTexteReserve('repos', peutRediger: false)!;
      expect(r.code, codeCertificatTexteReserve);
      expect(r.motif, isNotEmpty);
      expect(r.geste, contains('Rédiger le texte'));
    });
    test('avec le geste, ou pour un type sans trame, aucun refus', () {
      expect(patRefusTexteReserve('repos', peutRediger: true), isNull);
      expect(patRefusTexteReserve(null, peutRediger: false), isNull);
    });
    test('gestes réservés : médecin, Directeur Médical, chirurgien rédigent ; réception, administrateur non ; une fiche accorde ou retire', () {
      final g = DroitsGestes(fiches: const []);
      for (final r in ['dm', 'medecin', 'chirurgien']) {
        expect(g.peut(r, gesteCertificatRediger), isTrue, reason: r);
      }
      for (final r in ['reception', 'admin', 'infirmier', 'caissier']) {
        expect(g.peut(r, gesteCertificatRediger), isFalse, reason: r);
      }
      expect(g.peut('dm', gesteCertificatModelesRegler), isTrue);
      expect(g.peut('direction', gesteCertificatModelesRegler), isTrue);
      expect(g.peut('medecin', gesteCertificatModelesRegler), isFalse);
      expect(DroitsGestes(fiches: [{'role': 'medecin', 'statut': 'actif', 'droitsGestes': {gesteCertificatRediger: false}}]).peut('medecin', gesteCertificatRediger), isFalse);
      expect(DroitsGestes(fiches: [{'role': 'reception', 'statut': 'actif', 'droitsGestes': {gesteCertificatRediger: true}}]).peut('reception', gesteCertificatRediger), isTrue);
    });
  });

  group('correction : un nouveau certificat qui référence l’ancien', () {
    test('refus nommés : motif, texte vide, pièce archivée, déjà remplacée', () {
      expect(patRefusCorrection(piece(), motif: ' ', contenu: 'x')!.code, codeCorrectionMotifRequis);
      expect(patRefusCorrection(piece(), motif: 'faute', contenu: ' ')!.code, codeCorrectionVide);
      expect(patRefusCorrection(piece(statut: 'archive'), motif: 'faute', contenu: 'x')!.code, codeCorrectionDejaArchive);
      expect(patRefusCorrection({...piece(), 'remplaceePar': 'P2'}, motif: 'faute', contenu: 'x')!.code, codeCorrectionDejaFaite);
      expect(patRefusCorrection(piece(), motif: 'faute', contenu: 'x'), isNull);
    });
    test('la fiche neuve reprend l’identité et le règlement, porte le renvoi et le motif, et un numéro neuf', () {
      final f = patFicheCorrection(piece(),
          contenu: 'Texte corrigé', medecin: 'Dr Z', dateDelivrance: '2026-11-24', remisA: 'Le père', motif: 'faute de frappe', numero: 2, annee: 2026, reference: 'CRP 2/2/CBG/DG-DE/2026');
      expect(f['corrige'], 'P1');
      expect(f['corrigeReference'], 'CRP 1/1/CBG/DG-DE/2026');
      expect(f['motifCorrection'], 'faute de frappe');
      expect(f['contenu'], 'Texte corrigé');
      expect(f['reference'], isNot(piece()['reference']));
      expect(f['typeId'], 'TPC17');
      expect(f['factureId'], 'F1', reason: 'la pièce de caisse reste celle de l’ancienne : rien n’est refacturé');
      expect(f['montant'], 5000);
      expect(f.containsKey('id'), isFalse);
      expect(f.containsKey('statut'), isFalse);
    });
  });

  group('modèles de texte versionnés', () {
    test('sans version en base la graine du code s’applique (version 0)', () {
      expect(patCorpsModele('repos', const [], '2026-11-23'), cfaTypeCertificat('repos')!.trame);
      expect(patVersionModele('repos', const [], '2026-11-23'), 0);
    });
    test('la version en vigueur à la date : la plus récente atteinte ; une archivée ou future est ignorée', () {
      final l = [version(1, '2026-11-01', corps: 'v1 {praticien} {patient} {duree} {dateDebut}'), version(2, '2026-12-01'), version(3, '2026-11-10', statut: 'archive')];
      expect(patModeleEnVigueur('repos', l, '2026-11-23')!['version'], 1);
      expect(patModeleEnVigueur('repos', l, '2026-12-01')!['version'], 2);
      expect(patModeleEnVigueur('repos', l, '2026-10-01'), isNull);
      expect(patModeleEnVigueur('guerison', l, '2026-12-01'), isNull, reason: 'une autre trame');
    });
    test('un modèle modifié ne change pas un certificat déjà composé : le contenu est copié à la délivrance', () {
      final avant = patComposerContenu('repos', {'duree': '3', 'dateDebut': '2026-11-23'}, praticien: 'Dr X', patient: 'A B');
      final apres = patComposerContenu('repos', {'duree': '3', 'dateDebut': '2026-11-23'},
          praticien: 'Dr X', patient: 'A B', modele: patCorpsModele('repos', [version(1, '2026-11-24', corps: 'NOUVEAU {praticien} {patient} {duree} {dateDebut}')], '2026-11-25'));
      expect(apres, startsWith('NOUVEAU'));
      expect(avant, isNot(startsWith('NOUVEAU')), reason: 'le texte déjà composé est une chaîne : aucune version ultérieure ne le touche');
    });
    test('refus nommés d’une version : motif, vide, date passée, jeton inconnu, mention manquante', () {
      final bon = 'x {praticien} {patient} {duree} {dateDebut}';
      PatRefusTexte? r({String? corps, String motif = 'm', String effet = '2026-11-23'}) =>
          patRefusModele('repos', corps: corps ?? bon, motif: motif, dateEffet: effet, aujourdhui: '2026-11-23');
      expect(r(), isNull);
      expect(r(motif: ' ')!.code, codeModeleMotifRequis);
      expect(r(corps: ' ')!.code, codeModeleVide);
      expect(r(effet: '2026-11-22')!.code, codeModeleDatePassee);
      expect(r(corps: '$bon {inconnu}')!.code, codeModeleJetonInconnu);
      expect(r(corps: 'x {praticien} {patient} {duree}')!.code, codeModeleJetonManquant);
      expect(patRefusModele('zzz', corps: 'x', motif: 'm', dateEffet: '2026-11-23', aujourdhui: '2026-11-23')!.code, codeModeleTrameInconnue);
      for (final x in [r(motif: ' '), r(effet: '2026-11-22')]) {
        expect(x!.motif, isNotEmpty);
        expect(x.geste, isNotEmpty);
      }
    });
    test('la fiche d’une version : numéro suivant (archivées comprises), auteur, motif ; la version est figée', () {
      final f = patFicheModele('repos', [version(1, '2026-11-01'), version(2, '2026-11-02', statut: 'archive')],
          corps: ' nouveau ', motif: 'Direction', dateEffet: '2026-12-01', par: 'Dr Y', le: '2026-11-23T10:00:00Z');
      expect(f['version'], 3);
      expect(f['auteur'], 'Dr Y');
      expect(f['corps'], 'nouveau');
      final v = {...f, 'id': 'M3'};
      expect(patGardeModele('modifier', {...v, 'corps': 'autre'}, v), startsWith(codeModeleFige));
      expect(patGardeModele('modifier', {...v, 'dateEffet': '2026-12-02'}, v), startsWith(codeModeleFige));
      expect(patGardeModele('modifier', {...v, 'statut': 'archive'}, v), isNull, reason: 'archiver reste permis (RG-14)');
    });
  });
}
