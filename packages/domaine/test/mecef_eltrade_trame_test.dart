import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Les vecteurs viennent des DOCUMENTS (somme 0x1AE3 du protocole ELTRADE, trame d'état du pilote communautaire). Les réponses du boîtier sont ici
/// SYNTHÉTIQUES (fabriquées par l'essai selon le format écrit) : aucune capture d'un boîtier réel n'existe encore.
List<int> reponseSynthetique({int seq = 0x20, int cmd = 0xC1, List<int> data = const [], List<int> etat = const [0x80, 0x80, 0x80, 0x80, 0x80, 0x80]}) {
  final corps = <int>[eltradeDecalageLen + data.length + 7, seq, cmd, ...data, eltradeBrk, ...etat, eltradeAmb];
  return [eltradeSoh, ...corps, ...eltradeBcc(corps), eltradeEtx];
}

void main() {
  group('somme de contrôle', () {
    test('l’exemple du document ELTRADE : 0x1AE3 s’écrit 31 3A 3E 33', () {
      // 26 x 0xFF + 0xFD = 0x1AE3.
      final octets = [...List.filled(26, 0xFF), 0xFD];
      expect(octets.fold<int>(0, (a, b) => a + b), 0x1AE3);
      expect(eltradeBcc(octets), [0x31, 0x3A, 0x3E, 0x33]);
    });
    test('la somme est tronquée à 16 bits', () {
      // 300 x 0xFF = 0x12AD4 : seuls les 16 bits de poids faible (0x2AD4) comptent.
      expect(eltradeBcc(List.filled(300, 0xFF)), [0x32, 0x3A, 0x3D, 0x34]);
    });
  });

  group('trame du logiciel vers le boîtier', () {
    test('état sans données, SEQ 0x20 : 01 24 20 C1 05 30 31 30 3A 03', () {
      final r = eltradeConstruireTrame(seq: 0x20, cmd: 0xC1);
      expect(r.refus, isNull);
      expect(r.trame, [0x01, 0x24, 0x20, 0xC1, 0x05, 0x30, 0x31, 0x30, 0x3A, 0x03]);
    });
    test('LEN = 0x24 + longueur de DATA', () {
      final r = eltradeConstruireTrame(seq: 0x21, cmd: 0xC2, data: [0x49, 0x30]);
      expect(r.trame![1], 0x26);
    });
    test('tabulation et saut de ligne passent, les autres contrôles sont refusés', () {
      expect(eltradeConstruireTrame(seq: 0x20, cmd: 0x31, data: [0x41, 0x09, 0x42, 0x0A]).refus, isNull);
      expect(eltradeConstruireTrame(seq: 0x20, cmd: 0x31, data: [0x41, 0x02]).refus?.code, eltradeCodeCaractere);
    });
    test('données trop longues et séquence hors plage', () {
      expect(eltradeConstruireTrame(seq: 0x20, cmd: 0x31, data: List.filled(eltradeDataMax + 1, 0x41)).refus?.code, eltradeCodeDataTrop);
      expect(eltradeConstruireTrame(seq: 0x1F, cmd: 0xC1).refus?.code, eltradeCodeSeq);
    });
    test('la séquence repart de 0x20 après 0xFF', () {
      expect(eltradeSeqSuivant(0x20), 0x21);
      expect(eltradeSeqSuivant(0xFF), 0x20);
    });
  });

  group('réponse du boîtier (synthétique)', () {
    test('décode la commande, la séquence, les données et l’état', () {
      final r = eltradeDecoderReponse(reponseSynthetique(seq: 0x22, cmd: 0xC1, data: 'ED04000623,3201910768821'.codeUnits));
      expect(r.refus, isNull);
      expect(r.reponse!.seq, 0x22);
      expect(r.reponse!.cmd, 0xC1);
      expect(String.fromCharCodes(r.reponse!.data), 'ED04000623,3201910768821');
      expect(r.reponse!.longueurCoherente, isTrue);
      expect(r.reponse!.etat.commandeRefusee, isFalse);
    });
    test('une somme de contrôle fausse est refusée (le pilote communautaire ne la vérifie pas)', () {
      final t = reponseSynthetique(data: [0x41]);
      t[t.length - 2] ^= 0x01;
      expect(eltradeDecoderReponse(t).refus?.code, eltradeCodeBcc);
    });
    test('trame courte, forme fausse, état sans bit 7', () {
      expect(eltradeDecoderReponse([1, 2, 3]).refus?.code, eltradeCodeTrameCourte);
      final t = reponseSynthetique();
      t[0] = 0x02;
      expect(eltradeDecoderReponse(t).refus?.code, eltradeCodeForme);
      expect(eltradeDecoderReponse(reponseSynthetique(etat: const [0x00, 0x80, 0x80, 0x80, 0x80, 0x80])).refus?.code, eltradeCodeEtat);
    });
    test('les bits d’état du document : syntaxe, commande invalide, erreur générale, ticket ouvert', () {
      final e = EltradeEtat(const [0x80 | 0x01 | 0x02 | 0x20, 0x80 | 0x02, 0x80 | 0x08, 0x80, 0x80, 0x80]);
      expect(e.erreurSyntaxe, isTrue);
      expect(e.commandeInvalide, isTrue);
      expect(e.erreurGenerale, isTrue);
      expect(e.commandeImpossibleDansLeMode, isTrue);
      expect(e.ticketFiscalOuvert, isTrue);
      expect(e.commandeRefusee, isTrue);
      expect(const EltradeEtat([0x80, 0x80, 0x80, 0x80, 0x80, 0x80]).commandeRefusee, isFalse);
    });
  });

  group('lecteur du flux', () {
    test('isole SYN et NAK hors trame, ignore les octets parasites', () {
      final l = EltradeLecteur();
      final ev = l.alimenter([0x00, eltradeSyn, eltradeSyn, eltradeNak, 0x7F]);
      expect(ev.map((e) => e.runtimeType).toList(), [EltradeSynRecu, EltradeSynRecu, EltradeNakRecu]);
      expect(l.ignores, 2);
    });
    test('assemble une trame reçue par morceaux', () {
      final t = reponseSynthetique(data: 'ABC'.codeUnits);
      final l = EltradeLecteur();
      expect(l.alimenter(t.sublist(0, 5)), isEmpty);
      expect(l.enCours, isTrue);
      final ev = l.alimenter(t.sublist(5));
      expect(ev, hasLength(1));
      expect((ev.single as EltradeTrameRecue).octets, t);
      expect(l.enCours, isFalse);
    });
    test('un SYN puis la trame : le SYN est vu, la trame suit', () {
      final t = reponseSynthetique();
      final ev = EltradeLecteur().alimenter([eltradeSyn, ...t]);
      expect(ev.map((e) => e.runtimeType).toList(), [EltradeSynRecu, EltradeTrameRecue]);
    });
  });
}
