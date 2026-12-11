part of 'jeux_import.dart';

/// LE CLASSEUR DES TYPES DE PIÈCES CERTIFIANTES (Direction, 25/11/2026 : « exporter les types de pièces et leurs textes en classeur, puis VIDER le jeu livré ; le mécanisme d'importation
/// reste »). Une ligne = un type (sigle, intitulé, direction émettrice, code de grille, trame, signataire, validité, examens, à valider) et, facultatif, son TEXTE EN VIGUEUR (document riche,
/// variables du moteur `pat_certificat_variables.dart`). Le classeur exporté (`docs/donnees-livrees/types-pieces-certifiantes.xlsx`) se recharge À L'IDENTIQUE par ce jeu.
///
/// Les règles sont celles de l'écran « Types de pièces certifiantes », jamais à côté :
///  * même sigle, même intitulé, même direction : la pièce existe déjà (refus) ; même sigle, autre pièce : accepté (la collision se signale à l'écran, comme à la saisie) ;
///  * le texte se contrôle comme une nouvelle version (`patRefusModeleRiche`) : document lisible, variables du moteur seulement (`VARIABLE_INCONNUE`, avec la plus proche) ; il s'écrit comme une
///    version datée du jour de l'import (`modelesCertificat`, motif « Texte importé ») ; le poser exige le geste réservé `certificat_modeles_regler` (refus nommé sinon), comme à l'écran ;
///  * le prix ne s'importe pas ici (« Tarifs et prix » ; le code de grille rattache le type à sa prestation).
///
/// Jeu de configuration, non restreint (direct et demande, comme les natures de facture).

const String _colTypesPiece = 'typesPiece';

/// Les choix Oui / Non d'une colonne à deux valeurs.
List<ValeurListe> _ouiNon(dynamic _) => const [ValeurListe('oui', 'Oui'), ValeurListe('non', 'Non')];

/// La clé de doublon d'un type : sigle, intitulé et direction (même règle que `SigleUnique` de l'écran).
String _cleTypePiece(Object? sigle, Object? libelle, Object? direction) => '${_n(sigle)}|${_n(libelle)}|${_n(direction)}';

/// Le motif porté par la version du texte écrite à l'import.
const String motifTexteImporteTypePiece = 'Texte importé (classeur des types de pièces certifiantes)';

/// LES VALEURS D'UNE LIGNE DU CLASSEUR pour le type [t] (fiche `typesPiece`), clé de colonne vers valeur : la SEULE définition de l'export (outil `exporter_jeu_xlsx.dart`), relue par l'import.
/// [texte] : le texte en vigueur du type (version en base), `null` ou vide sans version (une trame garde alors son gabarit).
Map<String, Object?> lignesImportTypePiece(Map<String, Object?> t, {String? texte}) {
  final examens = t['examens'] is List ? (t['examens'] as List).map((x) => '$x').join(' / ') : null;
  final delai = patDelaiValiditeJours(t);
  return {
    'sigle': t['sigle'],
    'libelle': t['libelle'],
    'direction': t['direction'],
    'tarifCode': (t['tarifCode'] == null || '${t['tarifCode']}'.trim().isEmpty) ? null : t['tarifCode'],
    'trame': patTrameDuType('${t['id']}', t),
    'exigeSignataire': patExigeSignataire(t) ? 'oui' : 'non',
    'delaiValiditeJours': delai,
    'examens': (examens == null || examens.isEmpty) ? null : examens,
    'aValider': t['aValider'] == true ? 'oui' : null,
    'motifAValider': t['motifAValider'],
    'texteVigueur': (texte == null || texte.trim().isEmpty) ? null : texte,
  };
}

final JeuImport jeuTypesPiece = JeuImport(
  id: 'types-piece',
  octetsMaxDefaut: octetsMaxImportCourt,
  ecran: 'imp-types-piece',
  libelle: 'Importation des types de pièces certifiantes',
  module: 'CFG',
  statut: 'supporte',
  description: 'Types de pièces certifiantes (certificats, attestations) : sigle, intitulé, direction émettrice, code de grille, trame, signataire, validité et texte en vigueur.',
  source: 'Écran « Types de pièces certifiantes » (configuration) : les types que « Certificats & attestations » délivre. Classeur de sauvegarde : docs/donnees-livrees/types-pieces-certifiantes.xlsx.',
  limite:
      'Une pièce déjà tenue (même sigle, même intitulé, même direction) refuse la ligne. Le texte en vigueur est un document riche dont les variables sont celles du moteur ; il devient une version datée du jour de l’import et exige le geste « Régler les modèles de texte des certificats ». Le prix se règle à « Tarifs et prix ».',
  cibles: const [_colTypesPiece, colModelesCertificat],
  fichierModele: 'modele-import-types-piece',
  gesteExiste: 'Retirez la ligne : un type tenu se modifie à l’écran « Types de pièces certifiantes » (« Modifier »).',
  colonnes: [
    _oblig('sigle', 'Sigle de référence', 'texte', longueurMax: 20, exemple: 'CRP', aide: 'Repris dans le numéro de la pièce. Un sigle partagé par deux pièces est accepté et signalé (collision).'),
    _oblig('libelle', 'Intitulé de la pièce', 'texte', longueurMax: 160, exemple: 'Certificat de repos'),
    _oblig('direction', 'Direction émettrice', 'texte', longueurMax: 30, exemple: 'DG/DE', aide: 'Le segment du numéro de référence : DG/DE, DIR, CN, DM/DIR…'),
    _col('tarifCode', 'Code de grille (tarif)', 'texte', longueurMax: 40, exemple: 'CERT-REP', aide: 'La prestation de « Tarifs et prix » qui tarife la pièce. Vide : non tarifée.'),
    _col('trame', 'Trame (gabarit de texte)', 'liste', liste: (_) => [for (final t in patTramesProposees()) ValeurListe(t.$1, t.$2)], exemple: '', aide: 'Facultatif : les mentions saisies au cabinet (durée, terme…).'),
    _col('exigeSignataire', 'Exige un médecin signataire', 'liste', liste: _ouiNon, exemple: 'Oui', aide: 'Vide : Oui.'),
    _col('delaiValiditeJours', 'Délai de validité (jours)', 'entier', min: 1, max: 3650, exemple: '', aide: 'Vide : la pièce n’expire pas.'),
    _col('examens', 'Examens (codes séparés par « / »)', 'texte', longueurMax: 400, exemple: '', aide: 'Pour une pièce remplie depuis des résultats validés (prénuptial).'),
    _col('aValider', 'À valider', 'liste', liste: _ouiNon, exemple: '', aide: 'Oui : le type reste marqué « à valider » par la Direction.'),
    _col('motifAValider', 'Ce qui reste à valider', 'texte', longueurMax: 400, exemple: ''),
    _col('texteVigueur', 'Texte en vigueur (document riche)', 'texte', exemple: '',
        aide: 'Document riche exporté par le logiciel (format Delta). Variables du moteur seulement, écrites {{nom}} : voir « Variables à utiliser » sous le texte à l’écran.'),
  ],
  contexte: (port) => {
    'types': {for (final x in port.actives(_colTypesPiece)) _cleTypePiece(x['sigle'], x['libelle'], x['direction']): x},
    'peutTexte': port.profil.geste(gesteCertificatModelesRegler),
    'jour': port.jour,
  },
  cle: (v) => [_cleTypePiece(v['sigle'], v['libelle'], v['direction'])],
  existe: (v, ctx) {
    final t = (ctx['types'] as Map)[_cleTypePiece(v['sigle'], v['libelle'], v['direction'])] as _V?;
    return t == null ? null : 'la pièce « ${t['libelle']} » (${t['sigle']}, ${t['direction']}) existe déjà';
  },
  regles: (v, ctx, sc, n) {
    final texte = '${v['texteVigueur'] ?? ''}';
    if (texte.trim().isEmpty) return const [];
    if (ctx['peutTexte'] != true) {
      return [
        _refus('Texte en vigueur (document riche)', '', 'GESTE_RESERVE', 'poser le texte en vigueur d’un certificat est réservé (« Régler les modèles de texte des certificats »)',
            'Videz la colonne pour importer le type sans texte, ou demandez ce geste à la Direction (fiche de rôle).')
      ];
    }
    final jour = '${ctx['jour']}';
    final trame = v['trame'] == null ? null : patTrameDuType('', {'trame': v['trame']});
    final r = patRefusModeleRiche(trameId: trame, corps: texte, motif: motifTexteImporteTypePiece, dateEffet: jour, aujourdhui: jour);
    return r == null ? const [] : [_refus('Texte en vigueur (document riche)', '', r.code, r.motif, r.geste)];
  },
  ecrire: (lignes, ecrireFiche, lot, ctx, port) {
    for (final l in lignes) {
      final v = l.v;
      final examens = '${v['examens'] ?? ''}'.trim();
      final type = ecrireFiche(_colTypesPiece, {
        'sigle': '${v['sigle']}'.trim(),
        'libelle': '${v['libelle']}'.trim(),
        'direction': '${v['direction']}'.trim(),
        if (v['tarifCode'] != null && '${v['tarifCode']}'.trim().isNotEmpty) 'tarifCode': '${v['tarifCode']}'.trim(),
        if (v['trame'] != null) 'trame': v['trame'],
        'exigeSignataire': v['exigeSignataire'] != 'non',
        if (v['delaiValiditeJours'] != null) 'delaiValiditeJours': v['delaiValiditeJours'],
        if (examens.isNotEmpty) 'examens': [for (final x in examens.split('/')) if (x.trim().isNotEmpty) x.trim()],
        if (v['aValider'] == 'oui') 'aValider': true,
        if (v['motifAValider'] != null) 'motifAValider': v['motifAValider'],
      });
      final texte = '${v['texteVigueur'] ?? ''}';
      if (texte.trim().isEmpty) continue;
      final cle = patCleModele('${type['id']}', patTrameDuType('${type['id']}', type));
      ecrireFiche(colModelesCertificat,
          patFicheModele(cle, port.toutes(colModelesCertificat), corps: texte, motif: motifTexteImporteTypePiece, dateEffet: port.jour, par: port.utilisateur, le: port.jour));
    }
  },
  dependances: (lot, port) {
    final ids = {for (final id in _ecritsDe(lot, _colTypesPiece)) id};
    final p = port.toutes('pieces').where((x) => ids.contains(x['typeId'])).firstOrNull;
    return p == null
        ? null
        : DependanceImport('TYPE_PIECE_UTILISE', 'la pièce ${p['reference'] ?? p['id']} a déjà été délivrée sous un type de ce lot', 'Archivez le type à l’écran « Types de pièces certifiantes » plutôt que d’annuler son lot.');
  },
);
