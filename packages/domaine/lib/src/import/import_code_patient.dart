/// RG-01 À LA REPRISE DU RÉPERTOIRE PAPIER (décision de l'utilisateur du 09/12/2026, point F) : le modèle d'import des patients porte une colonne FACULTATIVE
/// « Code patient », en PREMIÈRE position. Un code fourni est GARDÉ TEL QUEL, après contrôle de sa forme (`<sigle>/<numéro>/<AA>`, sigle de la clinique) et de son
/// unicité par rang et année (comme [lireCodePatient] : `…/7/26` et `…/007/26` sont le même dossier) ; une case vide reçoit le code de la série
/// `patients.dossiers`, qui reprend APRÈS le plus grand rang de l'année, codes importés compris. Un refus se nomme (code, motif, geste).
library;

import '../impression/identite.dart' show IdentiteClinique;
import '../referentiels/regles.dart' show codePatient, lireCodePatient;

/// La forme d'un code fourni par le fichier : sigle en capitales, barre, rang, barre, année sur deux chiffres. Plus stricte que la lecture d'un code déjà
/// attribué (l'ancienne forme sans barre n'entre pas par un fichier).
final RegExp reCodePatientImporte = RegExp(r'^([A-Z]{2,6})/(\d+)/(\d{2})$');

typedef RefusCodeImporte = ({String code, String motif, String geste});

/// La clé d'unicité d'un code : rang et année (`7/26`), quel que soit le sigle et la largeur du rang ; `null` si le code ne se lit pas.
String? cleCodePatient(Object? code) {
  final l = lireCodePatient('${code ?? ''}'.trim().toUpperCase());
  return l == null ? null : '${l.rang}/${l.annee}';
}

/// Le refus d'un code fourni par une ligne d'import, ou `null` s'il est recevable.
/// [existants] : clé d'unicité ([cleCodePatient]) → code déjà attribué au magasin (archivés compris : un code ne se réutilise jamais) ;
/// [dejaVus] : clé → rang de la ligne du MÊME fichier qui le porte déjà ; [jour] : `AAAA-MM-JJ` ; [sigle] : celui de la clinique (par défaut [IdentiteClinique.sigle]).
RefusCodeImporte? importRefusCodePatient(String code, {Map<String, String> existants = const {}, Map<String, int> dejaVus = const {}, required String jour, String? sigle}) {
  final s = sigle ?? IdentiteClinique.sigle;
  final exemple = codePatient(1, int.parse(jour.substring(0, 4)));
  final m = reCodePatientImporte.firstMatch(code);
  if (m == null || int.parse(m.group(2)!) == 0) {
    return (
      code: 'CODE_PATIENT_FORME',
      motif: 'le code « $code » n’a pas la forme sigle/numéro/année sur deux chiffres (par exemple $exemple)',
      geste: 'Corrigez le code tel qu’il figure au registre, ou laissez la case vide : le logiciel attribuera le code suivant.',
    );
  }
  if (s.isNotEmpty && m.group(1) != s) {
    return (
      code: 'CODE_PATIENT_SIGLE',
      motif: 'le code « $code » ne porte pas le sigle de la clinique ($s)',
      geste: 'Corrigez le sigle, ou laissez la case vide : le logiciel attribuera le code suivant.',
    );
  }
  if (m.group(3)!.compareTo(jour.substring(2, 4)) > 0) {
    return (
      code: 'CODE_PATIENT_ANNEE_FUTURE',
      motif: 'le code « $code » porte une année à venir (20${m.group(3)})',
      geste: 'Corrigez l’année du code, ou laissez la case vide.',
    );
  }
  final cle = cleCodePatient(code)!;
  final pris = existants[cle];
  if (pris != null) {
    return (
      code: 'CODE_PATIENT_DEJA_ATTRIBUE',
      motif: 'le code « $code » est déjà attribué au dossier $pris (même numéro, même année)',
      geste: 'Un code ne s’attribue jamais deux fois : corrigez le code, ou laissez la case vide.',
    );
  }
  final ligne = dejaVus[cle];
  if (ligne != null) {
    return (
      code: 'CODE_PATIENT_DOUBLON_FICHIER',
      motif: 'le code « $code » est déjà porté par la ligne $ligne du même fichier',
      geste: 'Corrigez l’un des deux codes, ou laissez l’une des deux cases vide.',
    );
  }
  return null;
}

/// Les codes ATTRIBUÉS aux lignes d'un import, dans l'ordre : un code fourni est gardé tel quel ; une case vide (`null` ou blanc) reçoit le code suivant de la
/// série de son année ([annees] : l'année sur quatre chiffres de l'ouverture de chaque dossier), APRÈS le plus grand rang de l'année parmi [existants] (codes
/// déjà attribués, archivés compris) ET les codes fournis par le fichier.
List<String> importCodesAttribues(List<String?> fournis, List<int> annees, Iterable<Object?> existants) {
  final rangs = <String, int>{};
  void noter(Object? code) {
    final l = lireCodePatient('${code ?? ''}'.trim().toUpperCase());
    if (l != null && l.rang > (rangs[l.annee] ?? 0)) rangs[l.annee] = l.rang;
  }

  existants.forEach(noter);
  for (final c in fournis) {
    if (c != null && c.trim().isNotEmpty) noter(c);
  }
  return [
    for (var i = 0; i < fournis.length; i++)
      if (fournis[i] != null && fournis[i]!.trim().isNotEmpty)
        fournis[i]!.trim()
      else
        () {
          final an = '${annees[i]}'.substring('${annees[i]}'.length - 2);
          rangs[an] = (rangs[an] ?? 0) + 1;
          return codePatient(rangs[an]!, annees[i]);
        }()
  ];
}
