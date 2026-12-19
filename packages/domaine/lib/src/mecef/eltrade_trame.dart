/// MECeF : LE CADRE DE TRAME SÉRIE ELTRADE (codec seul, sans matériel, sans commande de facturation).
///
/// Ce fichier ne porte QUE ce que deux sources écrites concordent à établir (docs/architecture/MECEF-CC300-ANALYSE-PROTOCOLE.md, DOC-12 à DOC-18) : le protocole des
/// appareils ELTRADE (document « Communication Protocol » ver. 1.3.2, pages 6 et 7) et le code du pilote communautaire du CC300. Il ne contient AUCUNE commande de
/// facturation ni aucun format de données : le protocole MCF-SFE du CC300 n'est pas en notre possession (écarts E-01 à E-09 de l'analyse). Il ne peut donc rien certifier.
///
/// Trame du logiciel vers le boîtier :  `01 LEN SEQ CMD DATA 05 BCC(4) 03`
/// Réponse du boîtier :                 `01 LEN SEQ CMD DATA 04 STATUS(6) 05 BCC(4) 03`
/// - LEN = 0x24 + longueur de DATA (octets de LEN à 05 inclus, plus 0x20).
/// - BCC = somme (16 bits) des octets de LEN à 05 inclus, chaque quartet écrit en un caractère 0x30 + quartet.
/// - Hors trame : NAK 0x15 (renvoyer à l'identique), SYN 0x16 (traitement long : patienter).
/// - Le boîtier répond sous 60 ms ; le logiciel attend 500 ms puis retransmet à l'identique (même SEQ), après plusieurs échecs il signale l'absence de liaison.
library;

import 'dart:typed_data';

import 'montants.dart' show RefusMecef;

const int eltradeSoh = 0x01;
const int eltradeBrk = 0x04;
const int eltradeAmb = 0x05;
const int eltradeEtx = 0x03;
const int eltradeNak = 0x15;
const int eltradeSyn = 0x16;
const int eltradeDecalageLen = 0x24;
const int eltradeSeqMin = 0x20;

/// Délais du protocole (document ELTRADE, p. 6) : le boîtier répond sous 60 ms, le logiciel patiente 500 ms avant de retransmettre.
const Duration eltradeDelaiReponse = Duration(milliseconds: 500);
const Duration eltradePeriodeSyn = Duration(milliseconds: 60);

/// Plus grande longueur de DATA (logiciel vers boîtier) annoncée par le document ELTRADE. L'écart sur la plage de LEN (E-06) reste ouvert : on ne dépasse pas ce plafond.
const int eltradeDataMax = 213;

const String eltradeCodeDataTrop = 'ELTRADE_DATA_TROP_LONGUE';
const String eltradeCodeCaractere = 'ELTRADE_DATA_CARACTERE_INTERDIT';
const String eltradeCodeSeq = 'ELTRADE_SEQ_HORS_PLAGE';

/// La somme de contrôle de [octets] (de LEN à 05 inclus) : quatre caractères, chacun 0x30 + un quartet (poids fort d'abord).
List<int> eltradeBcc(List<int> octets) {
  var somme = 0;
  for (final o in octets) {
    somme += o & 0xFF;
  }
  somme &= 0xFFFF;
  return [
    for (final decalage in const [12, 8, 4, 0])
      0x30 + ((somme >> decalage) & 0x0F)
  ];
}

/// Construit la trame logiciel vers boîtier. Rend un [RefusMecef] (jamais une trame tronquée) si DATA est trop longue, si SEQ sort de la plage, ou si DATA porte un
/// caractère de contrôle autre que la tabulation (0x09) et le saut de ligne (0x0A), seuls séparateurs que le document ELTRADE emploie. L'échappement des autres
/// caractères de contrôle n'est pas implémenté : sa règle est ambiguë dans le document (« précédé de 0x10 avec 0x40 ajouté »), donc refusée plutôt que devinée.
({Uint8List? trame, RefusMecef? refus}) eltradeConstruireTrame(
    {required int seq, required int cmd, List<int> data = const []}) {
  if (seq < eltradeSeqMin || seq > 0xFF) {
    return (
      trame: null,
      refus: const RefusMecef(
          eltradeCodeSeq,
          'Le numéro de séquence doit être entre 0x20 et 0xFF.',
          'Repartir de 0x20.')
    );
  }
  if (data.length > eltradeDataMax) {
    return (
      trame: null,
      refus: RefusMecef(
          eltradeCodeDataTrop,
          'Les données (${data.length} octets) dépassent $eltradeDataMax octets.',
          'Raccourcir le texte envoyé.')
    );
  }
  for (final o in data) {
    if (o < 0x20 && o != 0x09 && o != 0x0A) {
      return (
        trame: null,
        refus: RefusMecef(
            eltradeCodeCaractere,
            'Un caractère de contrôle (0x${o.toRadixString(16)}) ne peut pas être envoyé tel quel.',
            'Retirer ce caractère du texte.')
      );
    }
  }
  final corps = <int>[
    eltradeDecalageLen + data.length,
    seq,
    cmd,
    ...data,
    eltradeAmb
  ];
  return (
    trame: Uint8List.fromList(
        [eltradeSoh, ...corps, ...eltradeBcc(corps), eltradeEtx]),
    refus: null
  );
}

/// Le prochain numéro de séquence : on repart de 0x20 après 0xFF (plage du document ELTRADE et du pilote ; l'écart E-07 sur la borne haute 0x7F reste ouvert).
int eltradeSeqSuivant(int seq) => seq >= 0xFF ? eltradeSeqMin : seq + 1;

/// Les six octets d'état d'une réponse (document ELTRADE, p. 5 et 6). Bit 7 de chaque octet toujours à 1 ; sinon la trame n'est pas un état valide.
class EltradeEtat {
  const EltradeEtat(this.octets);
  final List<int> octets;

  bool get valide => octets.length == 6 && octets.every((o) => o & 0x80 != 0);
  bool _bit(int octet, int bit) =>
      octets.length > octet && (octets[octet] >> bit) & 1 == 1;

  bool get erreurSyntaxe => _bit(0, 0);
  bool get commandeInvalide => _bit(0, 1);
  bool get erreurGenerale => _bit(0, 5);
  bool get debordementSommes => _bit(1, 0);
  bool get commandeImpossibleDansLeMode => _bit(1, 1);
  bool get ticketFiscalOuvert => _bit(2, 3);
  bool get memoireFiscalePleine => _bit(4, 4);
  bool get erreurMemoireFiscale => _bit(5, 5);

  /// Un refus de la commande par le boîtier : syntaxe, code inconnu, ou impossible dans le mode courant.
  bool get commandeRefusee =>
      erreurSyntaxe || commandeInvalide || commandeImpossibleDansLeMode;
}

/// Une réponse décodée. [longueurCoherente] dit si LEN annonce bien la taille reçue : un écart est signalé mais ne rejette pas la trame (la plage de LEN n'est pas tranchée, E-06).
class EltradeReponse {
  const EltradeReponse(
      {required this.seq,
      required this.cmd,
      required this.data,
      required this.etat,
      required this.longueurCoherente});
  final int seq;
  final int cmd;
  final Uint8List data;
  final EltradeEtat etat;
  final bool longueurCoherente;
}

const String eltradeCodeTrameCourte = 'ELTRADE_TRAME_INCOMPLETE';
const String eltradeCodeBcc = 'ELTRADE_BCC_INVALIDE';
const String eltradeCodeForme = 'ELTRADE_FORME_INVALIDE';
const String eltradeCodeEtat = 'ELTRADE_ETAT_INVALIDE';

/// Décode une réponse COMPLÈTE (de 01 à 03). Vérifie la forme, la somme de contrôle (le pilote communautaire ne le fait pas : nous, si) et les six octets d'état.
({EltradeReponse? reponse, RefusMecef? refus}) eltradeDecoderReponse(
    List<int> t) {
  // 01 LEN SEQ CMD [DATA] 04 STATUS(6) 05 BCC(4) 03 : au moins 1+1+1+1+0+1+6+1+4+1 = 17 octets.
  if (t.length < 17)
    return (
      reponse: null,
      refus: const RefusMecef(eltradeCodeTrameCourte,
          'Réponse trop courte pour être une trame.', 'Renvoyer la commande.')
    );
  if (t.first != eltradeSoh || t.last != eltradeEtx) {
    return (
      reponse: null,
      refus: const RefusMecef(
          eltradeCodeForme,
          'La réponse ne commence pas par 01 ou ne finit pas par 03.',
          'Renvoyer la commande.')
    );
  }
  final iAmb = t.length - 6, iBrk = t.length - 13;
  if (t[iAmb] != eltradeAmb || t[iBrk] != eltradeBrk) {
    return (
      reponse: null,
      refus: const RefusMecef(
          eltradeCodeForme,
          'Les séparateurs 04 et 05 ne sont pas où le protocole les place.',
          'Renvoyer la commande.')
    );
  }
  final recu = t.sublist(t.length - 5, t.length - 1);
  final calcule = eltradeBcc(t.sublist(1, iAmb + 1));
  for (var i = 0; i < 4; i++) {
    if (recu[i] != calcule[i])
      return (
        reponse: null,
        refus: const RefusMecef(
            eltradeCodeBcc,
            'La somme de contrôle de la réponse ne correspond pas.',
            'Renvoyer la commande à l’identique.')
      );
  }
  final etat = EltradeEtat(t.sublist(iBrk + 1, iAmb));
  if (!etat.valide)
    return (
      reponse: null,
      refus: const RefusMecef(
          eltradeCodeEtat,
          'Les octets d’état n’ont pas leur bit 7 à 1.',
          'Renvoyer la commande.')
    );
  final annonce = t[1] - 0x20, reel = iAmb + 1 - 1; // octets de LEN à 05 inclus
  return (
    reponse: EltradeReponse(
        seq: t[2],
        cmd: t[3],
        data: Uint8List.fromList(t.sublist(4, iBrk)),
        etat: etat,
        longueurCoherente: annonce == reel),
    refus: null,
  );
}

/// Ce que le lecteur a reconnu dans le flux d'octets reçus.
sealed class EltradeEvenement {
  const EltradeEvenement();
}

/// Le boîtier refuse la trame (somme ou forme) : renvoyer à l'identique, avec le même SEQ.
class EltradeNakRecu extends EltradeEvenement {
  const EltradeNakRecu();
}

/// Le boîtier travaille encore : patienter, ne pas renvoyer.
class EltradeSynRecu extends EltradeEvenement {
  const EltradeSynRecu();
}

/// Une trame complète (de 01 à 03), à décoder par [eltradeDecoderReponse].
class EltradeTrameRecue extends EltradeEvenement {
  const EltradeTrameRecue(this.octets);
  final List<int> octets;
}

/// Le lecteur incrémental : les octets arrivent par morceaux ; il isole NAK, SYN (hors trame) et les trames complètes. Les octets parasites avant un 01 sont ignorés.
/// Pur : pas d'horloge, pas de port ; le délai de 500 ms et la retransmission appartiennent à l'appelant.
class EltradeLecteur {
  final List<int> _tampon = [];

  /// Octets ignorés depuis la création (hors trame et ni NAK ni SYN) : un compteur utile au diagnostic.
  int ignores = 0;

  List<EltradeEvenement> alimenter(List<int> octets) {
    final evenements = <EltradeEvenement>[];
    for (final o in octets) {
      if (_tampon.isEmpty) {
        if (o == eltradeSyn) {
          evenements.add(const EltradeSynRecu());
        } else if (o == eltradeNak) {
          evenements.add(const EltradeNakRecu());
        } else if (o == eltradeSoh) {
          _tampon.add(o);
        } else {
          ignores++;
        }
        continue;
      }
      _tampon.add(o);
      // Dans une trame, 03 ne figure pas dans DATA (valeurs 0x20 à 0xFF) : il ferme la trame. Le BCC (0x30 à 0x3F) ne peut pas non plus le contenir.
      if (o == eltradeEtx) {
        evenements.add(EltradeTrameRecue(List<int>.unmodifiable(_tampon)));
        _tampon.clear();
      }
    }
    return evenements;
  }

  /// Vrai si une trame est commencée mais pas finie.
  bool get enCours => _tampon.isNotEmpty;
}
