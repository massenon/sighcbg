/// LE PAPIER À EN-TÊTE PAR FORMAT (Configuration v2, 07/12/2026, écran « Papier à en-tête officiel ») : pour chaque format (A4 portrait, A4 paysage, A5, ticket 80 mm), les
/// MARGES (mm), la présence de l'EN-TÊTE et du PIED, et le FILIGRANE. Chaque format est UN paramètre daté du registre (`impression.papier.<format>`, texte
/// « haut=12; bas=12; gauche=12; droite=12; entete=oui; pied=oui; filigrane= ») : une modification ajoute une version, les pièces déjà imprimées ne changent pas.
///
/// La GRAINE reprend les valeurs que le moteur d'impression appliquait jusqu'ici (12 mm en A4, 4 mm au ticket) ; l'A5, qui n'avait pas de gabarit, reçoit celles de l'A4,
/// à valider. L'impression lit le réglage par [PapierClinique.de] (le poste y branche la lecture de sa base) ; sans branchement, la graine s'applique. Fonctions PURES.
library;

import '../parametres/parametres.dart';

const String formatA4Portrait = 'a4-portrait';
const String formatA4Paysage = 'a4-paysage';
const String formatA5 = 'a5';
const String formatTicket80 = 'ticket-80';

/// Les formats : identifiant → libellé, et dimensions (mm).
const Map<String, String> formatsPapier = {formatA4Portrait: 'A4 portrait', formatA4Paysage: 'A4 paysage', formatA5: 'A5', formatTicket80: 'Ticket 80 mm'};
const Map<String, (double, double)> dimensionsPapierMm = {formatA4Portrait: (210, 297), formatA4Paysage: (297, 210), formatA5: (148, 210), formatTicket80: (80, 200)};

/// La clé du réglage d'un format.
String clePapier(String format) => 'impression.papier.$format';

/// Le réglage d'un format.
class ReglagePapier {
  const ReglagePapier({required this.margeHaut, required this.margeBas, required this.margeGauche, required this.margeDroite, this.entete = true, this.pied = true, this.filigrane = ''});
  final double margeHaut, margeBas, margeGauche, margeDroite;
  final bool entete, pied;
  final String filigrane;

  @override
  bool operator ==(Object o) => o is ReglagePapier && texteReglagePapier(o) == texteReglagePapier(this);
  @override
  int get hashCode => texteReglagePapier(this).hashCode;
}

/// La graine d'un format (valeurs du moteur d'impression d'avant ce réglage).
ReglagePapier graineReglagePapier(String format) => format == formatTicket80
    ? const ReglagePapier(margeHaut: 4, margeBas: 4, margeGauche: 4, margeDroite: 4)
    : const ReglagePapier(margeHaut: 12, margeBas: 12, margeGauche: 12, margeDroite: 12);

String _nb(double v) => v == v.truncateToDouble() ? '${v.toInt()}' : '$v';

/// Le texte du réglage (ce que porte la version du paramètre).
String texteReglagePapier(ReglagePapier r) =>
    'haut=${_nb(r.margeHaut)}; bas=${_nb(r.margeBas)}; gauche=${_nb(r.margeGauche)}; droite=${_nb(r.margeDroite)}; entete=${r.entete ? 'oui' : 'non'}; pied=${r.pied ? 'oui' : 'non'}; filigrane=${r.filigrane}';

/// Les bornes d'une marge (mm) : hors bornes, la graine du champ s'applique.
const double margePapierMin = 0, margePapierMax = 50;

/// Lit le réglage d'un format ; un champ absent ou illisible retombe sur la graine (champ par champ).
ReglagePapier lireReglagePapier(String format, Object? texte) {
  final g = graineReglagePapier(format);
  final m = <String, String>{};
  for (final p in '${texte ?? ''}'.split(';')) {
    final i = p.indexOf('=');
    if (i <= 0) continue;
    m[p.substring(0, i).trim().toLowerCase()] = p.substring(i + 1).trim();
  }
  double marge(String k, double d) {
    final v = double.tryParse((m[k] ?? '').replaceAll(',', '.'));
    return v == null || v < margePapierMin || v > margePapierMax ? d : v;
  }

  bool oui(String k, bool d) => m[k] == null ? d : const {'oui', 'o', 'vrai', 'true', '1'}.contains(m[k]!.toLowerCase());
  return ReglagePapier(
    margeHaut: marge('haut', g.margeHaut),
    margeBas: marge('bas', g.margeBas),
    margeGauche: marge('gauche', g.margeGauche),
    margeDroite: marge('droite', g.margeDroite),
    entete: oui('entete', g.entete),
    pied: oui('pied', g.pied),
    filigrane: m['filigrane'] ?? g.filigrane,
  );
}

/// LA LECTURE PAR L'IMPRESSION : le poste branche [lecteur] sur sa base (paramètre daté en vigueur) ; sans branchement, la graine.
class PapierClinique {
  const PapierClinique._();
  static ReglagePapier Function(String format)? lecteur;
  static ReglagePapier de(String format) {
    try {
      return lecteur?.call(format) ?? graineReglagePapier(format);
    } catch (_) {
      return graineReglagePapier(format);
    }
  }
}

/// Les définitions des quatre réglages, versées au registre.
List<DefinitionParametre> papierDefinitionsParametres() => [
      for (final f in formatsPapier.entries)
        DefinitionParametre(
          cle: clePapier(f.key),
          famille: 'administration',
          type: TypeParametre.texte,
          defaut: texteReglagePapier(graineReglagePapier(f.key)),
          libelle: 'Papier à en-tête — ${f.value} : marges, en-tête, pied, filigrane',
          aide: 'Marges en millimètres (0 à 50), en-tête et pied « oui » ou « non », filigrane en texte libre (vide : aucun). Se règle à « Papier à en-tête officiel » par une nouvelle version datée.',
          source: f.key == formatA5
              ? 'Valeurs de l’A4 reprises pour l’A5 (aucun gabarit A5 n’existait) : à valider par la Direction'
              : 'Valeurs du moteur d’impression d’avant ce réglage : à valider par la Direction',
          branche: true,
          appliquePar: 'Impression des pièces (${f.value})',
        ),
    ];
