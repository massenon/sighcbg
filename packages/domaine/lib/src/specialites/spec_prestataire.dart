/// LES PRESTATIONS DES SPÉCIALITÉS RÉALISÉES PAR UN PRESTATAIRE EXTERNE (Direction, 23/11/2026).
///
/// Une consultation ou une visite d'une spécialité peut être réalisée par une PERSONNE DE LA CLINIQUE (le cas ordinaire) ou par un PRESTATAIRE EXTERNE : un intervenant extérieur rémunéré à l'acte,
/// déjà référencé à l'écran « Prestataires externes » (M10, collection `prestataires`). UNE SOURCE : ce fichier ne crée aucun second modèle de prestataire ; il réutilise celui de M10 (nom,
/// spécialité, téléphone, tarif par acte, actes réalisés, IFU, facture normalisée) et son mode de rémunération, QUI EST UNIQUE : le tarif par acte. Aucune « part » en pourcentage n'existe dans
/// le modèle de M10 : aucune n'est inventée ici.
///
///  * « Autre prestataire… » (saisie libre) crée la FICHE du prestataire (tarif par acte « à fournir », jamais zéro) ; un nom déjà référencé (sans accent ni casse) la retrouve : aucun doublon ;
///  * la rémunération de la prestation est, au choix, le montant saisi pour CETTE prestation, ou le tarif par acte du prestataire ; sans l'un ni l'autre elle est « à valider » (jamais zéro) ;
///  * la prestation compte pour un acte réalisé du prestataire (M10 : montant dû = tarif par acte × actes réalisés).
///
/// Règles pures ; les écrans (`sp_prestataire_externe.dart`) les branchent sur les modales d'ajout des spécialités.
library;

import '../format/format_fr.dart';
import '../parametres/elements_reference.dart' show refCle, refLibelleSaisi;

/// Réalisée par une personne de la clinique (valeur par défaut de la liste).
const specRealiseParClinique = 'clinique';

/// Réalisée par un prestataire externe.
const specRealiseParExterne = 'externe';

/// L'option « Autre prestataire… » de la liste des prestataires : une valeur d'option, jamais un identifiant de fiche. Elle ouvre la saisie libre du nom.
const specChoixAutrePrestataire = '__autre__';

/// Un refus nommé : code, motif lisible, geste de correction.
typedef SpecRefusPrestataire = ({String code, String motif, String geste});

/// Le prestataire RETENU : une fiche existante (`id`) ou un nom libre ([nouveau] : la fiche est à créer).
class SpecPrestataireRetenu {
  const SpecPrestataireRetenu(this.id, this.nom, {this.nouveau = false, this.tarifActe, this.tarifAFournir = false});
  final String? id;
  final String nom;
  final bool nouveau;

  /// Le tarif par acte de la fiche (M10), s'il est connu.
  final num? tarifActe;

  /// Le tarif n'a pas été remis (marquage de M10) : la rémunération se dit « à valider ».
  final bool tarifAFournir;
}

/// Résout le choix du prestataire : [choix] est l'identifiant d'une fiche de [prestataires] ou [specChoixAutrePrestataire] avec le [nomLibre] saisi. Un nom libre qui est celui d'un prestataire
/// référencé (sans accent ni casse) le désigne : aucun doublon de fiche. Un prestataire archivé n'est jamais proposé ni retenu (RG-14 : il reste lisible, il ne se choisit plus).
({SpecPrestataireRetenu? prestataire, SpecRefusPrestataire? refus}) specResoudrePrestataire(Object? choix, {Object? nomLibre, required Iterable<Map<String, Object?>> prestataires}) {
  final actifs = [for (final p in prestataires) if (p['statut'] != 'archive') p];
  SpecPrestataireRetenu de(Map<String, Object?> p) => SpecPrestataireRetenu('${p['id']}', '${p['nom']}', tarifActe: _nombre(p['tarifActe']), tarifAFournir: p['tarifAFournir'] == true);
  if (choix == specChoixAutrePrestataire) {
    final nom = refLibelleSaisi(nomLibre);
    if (nom.isEmpty) {
      return (
        prestataire: null,
        refus: (code: 'PRESTATAIRE_NOM_REQUIS', motif: 'L’option « Autre prestataire… » demande le nom du prestataire.', geste: 'Saisir le nom du prestataire externe.')
      );
    }
    final connu = actifs.where((p) => refCle(p['nom']) == refCle(nom)).firstOrNull;
    return connu != null ? (prestataire: de(connu), refus: null) : (prestataire: SpecPrestataireRetenu(null, nom, nouveau: true, tarifAFournir: true), refus: null);
  }
  final p = actifs.where((x) => x['id'] == choix).firstOrNull;
  if (p == null) {
    return (
      prestataire: null,
      refus: (code: 'PRESTATAIRE_REQUIS', motif: 'Aucun prestataire externe choisi.', geste: 'Choisir le prestataire dans la liste, ou « Autre prestataire… » pour le saisir.')
    );
  }
  return (prestataire: de(p), refus: null);
}

num? _nombre(Object? v) {
  if (v is num) return v;
  final t = '${v ?? ''}'.replaceAll(RegExp(r'[\s  ]'), '').replaceAll(',', '.');
  return t.isEmpty ? null : num.tryParse(t);
}

/// La rémunération de la prestation : le montant [saisi] pour CETTE prestation, sinon le tarif par acte du prestataire ; sinon « à valider » ([montant] nul : jamais un zéro qui se lirait comme
/// une prestation gratuite). Un montant saisi illisible ou négatif est refusé et nommé.
({num? montant, bool aValider, String source, SpecRefusPrestataire? refus}) specRemunerationExterne(SpecPrestataireRetenu p, Object? saisi) {
  final brut = '${saisi ?? ''}'.trim();
  if (brut.isNotEmpty) {
    final n = _nombre(brut);
    if (n == null || n.isNaN || n < 0) {
      return (
        montant: null,
        aValider: true,
        source: '',
        refus: (code: 'REMUNERATION_INVALIDE', motif: '« $brut » n’est pas un montant de rémunération valable.', geste: 'Saisir un montant en FCFA (zéro ou plus), ou le laisser vide pour appliquer le tarif par acte du prestataire.')
      );
    }
    return (montant: n, aValider: false, source: 'montant saisi pour cette prestation', refus: null);
  }
  final t = p.tarifActe;
  if (t != null && t > 0 && !p.tarifAFournir) return (montant: t, aValider: false, source: 'tarif par acte du prestataire', refus: null);
  return (montant: null, aValider: true, source: 'à valider', refus: null);
}

/// Ce qui s'écrit SUR la fiche de la prestation (consultation ou visite) réalisée par un prestataire externe. [prestataireId] : l'identifiant de la fiche (celle d'un nouveau prestataire est connue
/// une fois créée). La personne de la clinique n'écrit rien de plus que `realisePar`.
Map<String, Object?> specChampsPrestationExterne({
  required SpecPrestataireRetenu prestataire,
  required String prestataireId,
  required ({num? montant, bool aValider, String source, SpecRefusPrestataire? refus}) remuneration,
  Object? reference,
}) =>
    {
      'realisePar': specRealiseParExterne,
      'prestataireId': prestataireId,
      'prestataireNom': prestataire.nom,
      'remunerationPrestataire': remuneration.montant,
      'remunerationAValider': remuneration.aValider,
      if ('${reference ?? ''}'.trim().isNotEmpty) 'referencePrestataire': '${reference}'.trim(),
    };

/// La fiche d'un prestataire créé par « Autre prestataire… » (modèle de M10) : tarif par acte « à fournir » (jamais zéro, jamais inventé), aucun acte réalisé, facture normalisée non fournie.
Map<String, Object?> specFichePrestataireNouveau(String nom, {required String reference, required String specialiteClinique}) => {
      'statut': 'actif',
      'reference': reference,
      'nom': nom,
      'specialite': 'Autre',
      'telephone': '',
      'tarifActe': 0,
      'tarifAFournir': true,
      'actesRealises': 0,
      'factureNormalisee': false,
      'source': 'Créé le 23/11/2026 depuis une prestation externe de la spécialité « $specialiteClinique » : tarif par acte à fournir par la Direction, spécialité et IFU à compléter à l’écran « Prestataires externes ».',
    };

/// La ligne de lecture d'une prestation réalisée par un prestataire externe (détail, impression) : « Prestataire externe — NOM » avec la rémunération, ou « à valider ». `null` pour une
/// prestation de la clinique.
String? specLibelleRealisePar(Map<String, Object?> f) {
  if (f['realisePar'] != specRealiseParExterne) return null;
  final nom = '${f['prestataireNom'] ?? ''}';
  final m = f['remunerationPrestataire'];
  final r = m == null || f['remunerationAValider'] == true ? 'rémunération à valider' : 'rémunération ${money(m)}';
  final ref = '${f['referencePrestataire'] ?? ''}'.trim();
  return 'Prestataire externe — $nom ($r${ref.isEmpty ? '' : ', pièce $ref'})';
}
