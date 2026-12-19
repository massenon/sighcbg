import 'dart:convert';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Contact de l'éditeur par le relais (11/12/2026) : contrôle de la pièce jointe, schéma fermé de la charge, refus définitifs ou passagers, date de construction.
void main() {
  final png = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 1, 2, 3];
  final pdf = [0x25, 0x50, 0x44, 0x46, 0x2d, 0x31, 0x2e, 0x34];

  Map<String, Object?> charge({Map<String, Object?>? piece}) => accChargeContact(
        id: 'm0123456789abcdef',
        reference: 'SUP-2026-0001',
        type: 'anomalie',
        objet: 'Anomalie — M8',
        description: 'Le reçu ne se détaille pas',
        etapes: '1. Encaisser',
        module: 'M8',
        auteur: 'Agent fictif',
        clinique: 'Clinique fictive',
        logiciel: 'SIGH',
        version: '0.1.0',
        poste: 'poste-1',
        date: '2026-12-11',
        piece: piece,
      );

  group('pièce jointe', () {
    test('PNG et PDF admis, reconnus sur les octets', () {
      expect(accControlerPieceJointe(png, 'capture.png'), isNull);
      expect(accControlerPieceJointe(pdf, 'note.pdf'), isNull);
      expect(accMimePiece(png), 'image/png');
    });
    test('refus nommés : vide, format, extension, taille', () {
      expect(accControlerPieceJointe([], 'a.png')!.code, 'PIECE_VIDE');
      expect(accControlerPieceJointe(utf8.encode('bonjour'), 'a.txt')!.code, 'PIECE_FORMAT_REFUSE');
      expect(accControlerPieceJointe(png, 'capture.pdf')!.code, 'PIECE_EXTENSION_INCOHERENTE');
      final lourd = [...png, ...List<int>.filled(accContactPieceOctetsMax, 0)];
      final r = accControlerPieceJointe(lourd, 'capture.png')!;
      expect(r.code, 'PIECE_TROP_LOURDE');
      expect(r.motif, contains('à valider'));
    });
  });

  group('charge (schéma fermé)', () {
    test('une charge bien formée passe, avec ou sans pièce', () {
      expect(accControlerChargeContact(charge()), isNull);
      expect(accControlerChargeContact(charge(piece: {'nom': 'capture.png', 'mime': 'image/png', 'b64': base64.encode(png)})), isNull);
      expect(charge().keys.toList(), accContactCles);
    });
    test('clé en trop, champ vide, type inconnu, pièce mensongère : refusés', () {
      expect(accControlerChargeContact({...charge(), 'destinataire': 'x@y.z'}), isNotNull, reason: 'le poste ne choisit jamais le destinataire');
      expect(accControlerChargeContact({...charge(), 'objet': ' '}), isNotNull);
      expect(accControlerChargeContact({...charge(), 'type': 'autre'}), isNotNull);
      expect(accControlerChargeContact(charge(piece: {'nom': 'capture.png', 'mime': 'application/pdf', 'b64': base64.encode(png)})), isNotNull);
      expect(accControlerChargeContact(charge(piece: {'nom': 'capture.png', 'mime': 'image/png', 'b64': '%%%'})), isNotNull);
    });
  });

  test('refus définitif ou passager', () {
    expect(accRefusContactDefinitif(422), isTrue);
    expect(accRefusContactDefinitif(413), isTrue);
    expect(accRefusContactDefinitif(409), isFalse, reason: 'réglage manquant au relais : on réessaie');
    expect(accRefusContactDefinitif(429), isFalse);
    expect(accRefusContactDefinitif(503), isFalse);
    expect(accRefusContactDefinitif(502), isFalse);
  });

  test('date de construction : lisible, ou dite absente', () {
    expect(accDateConstructionLisible('2026-12-11'), '11/12/2026');
    expect(accDateConstructionLisible(''), contains('non inscrite'));
    expect(accNouveautes, isNotEmpty);
  });
}
