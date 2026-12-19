/// LA GRILLE PROPRE D'UN ASSURÉ (décision de l'utilisateur du 11/12/2026, `docs/prd/PRD-M8-M9-grilles-par-patient.md`).
///
///  * La grille est rangée sur la COUVERTURE du patient (rang 1) et se gère à « Assurés et cartes » ; la caisse la saisit avec la couverture (« Ajouter une couverture ») ou sur une
///    couverture existante. Collection d'activité `garantiesAssure` (famille B, ajout seul) : une ligne par version, jamais réécrite, synchronisée dans les deux sens, jamais vers un
///    téléphone. Les garanties des conventions et des compagnies (`garanties`, configuration que la mère seule écrit) ne sont jamais touchées.
///  * Elle ne s'applique QUE s'il n'existe aucune autre grille (convention du souscripteur, grille de la compagnie) à la date de la pièce, et alors ENTIÈRE ([grilleAppliqueeDe]).
///  * Elle se versionne comme les garanties (T13) : une version par date d'effet ; la première ligne d'une série vaut « depuis l'ouverture » ; une date d'effet qu'une facture du patient
///    émise avec une assurance a déjà dépassée est refusée.
///  * Saisie à la caisse, elle s'applique AUSSITÔT et la couverture porte la marque « grille à vérifier par l'Assurance » ([assMarqueGrilleAVerifier]) jusqu'à la confirmation, geste
///    réservé `confirmer_grille_assure` (la caisse qui a saisi ne confirme pas sa propre saisie).
///
/// Pur : les fiches sont passées en argument ; un refus se nomme (code, motif, geste).
library;

import '../caisse/prise_en_charge.dart' show cleSerieGarantie, garantiesEnVigueur, niveauxCascade, porteeCascadeDefaut;
import '../format/format_fr.dart';
import 'ass_garanties.dart' show AssPoseGarantie;
import 'ass_regles.dart' show assCategoriesGarantie, assDate, assUnitesPlafond;

typedef _Fiche = Map<String, Object?>;

/// La collection des lignes de grille propres aux assurés.
const String colGarantiesAssure = 'garantiesAssure';

final _jourIso = RegExp(r'^\d{4}-\d{2}-\d{2}$');

num _nombre(double x) => x == x.truncateToDouble() ? x.toInt() : x;

/// Les versions d'une série de la grille de [couvertureId], de la plus ancienne à la plus récente.
List<_Fiche> assVersionsGrilleAssure(Iterable<_Fiche> lignes, Object? couvertureId, Object? categorie, Object? libelle) {
  final cle = cleSerieGarantie({'couvertureId': couvertureId, 'categorie': categorie, 'libelle': libelle});
  final rows = <_Fiche>[for (final g in lignes) if (g['statut'] != 'archive' && cleSerieGarantie(g) == cle) g];
  final avecRang = [for (var i = 0; i < rows.length; i++) (i, rows[i])]
    ..sort((a, b) {
      final c = '${a.$2['dateEffet'] ?? ''}'.compareTo('${b.$2['dateEffet'] ?? ''}');
      if (c != 0) return c;
      final ra = a.$2['version'], rb = b.$2['version'];
      if (ra is num && rb is num && ra != rb) return ra.compareTo(rb);
      return a.$1.compareTo(b.$1);
    });
  return [for (final x in avecRang) x.$2];
}

/// Les lignes de la grille propre de [couvertureId] EN VIGUEUR au [jour] (une par série).
List<_Fiche> assGrilleAssureEnVigueur(Iterable<_Fiche> lignes, Object? couvertureId, String jour) =>
    garantiesEnVigueur(lignes.where((g) => g['statut'] != 'archive' && g['couvertureId'] == couvertureId), jour);

/// La première facture NON ARCHIVÉE du patient de [couverture], émise avec une assurance, datée du [jour] ou après : une pièce émise garde son taux.
_Fiche? assFactureSousGrilleAssure(_Fiche couverture, String jour, Iterable<_Fiche> factures) {
  final trouvees = <_Fiche>[];
  for (final f in factures) {
    if (f['statut'] == 'archive' || f['patientId'] != couverture['patientId']) continue;
    if (f['assureur'] == null || f['assureur'] == '') continue;
    final date = '${f['date'] ?? ''}';
    final j = date.length >= 10 ? date.substring(0, 10) : date;
    if (j.isEmpty || j.compareTo(jour) < 0) continue;
    trouvees.add(f);
  }
  trouvees.sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
  return trouvees.firstOrNull;
}

/// Pose une VERSION d'une ligne de la grille propre d'un assuré. [spec] : `{couvertureId, categorie, libelle, taux, plafond, unitePlafond, dateEffet, sansDate?, source?, motif?}`.
/// [couvertures] : les couvertures (la couverture visée doit exister, active, de rang 1) ; [lignes] : les lignes de grille d'assuré existantes ; [factures] : pour la garde des pièces émises.
/// [saisiePar], [saisieLe] : l'auteur (RG-12).
AssPoseGarantie assPoserGrilleAssure(
  Map<String, Object?> spec, {
  required List<_Fiche> couvertures,
  required List<_Fiche> lignes,
  required Iterable<_Fiche> factures,
  String saisiePar = '',
  String saisieLe = '',
  bool essai = false,
}) {
  AssPoseGarantie refus(String code, String motif, String geste) => AssPoseGarantie.refus(code, motif, geste);
  final cou = couvertures.where((c) => c['id'] == spec['couvertureId']).firstOrNull;
  if (cou == null || cou['statut'] == 'archive') {
    return refus('COUVERTURE_INCONNUE', 'aucune couverture active ne porte cette identité', 'Ajoutez d’abord la couverture du patient (« Ajouter une couverture »).');
  }
  if (cou['rang'] == 2 || cou['rang'] == '2') {
    return refus('GRILLE_COMPLEMENTAIRE', 'une grille propre ne se saisit pas pour l’assurance complémentaire', 'Saisissez la grille sur l’assurance principale du patient.');
  }
  final niveau = niveauxCascade.where((n) => n.portee != null && n.portee == spec['categorie']).firstOrNull;
  if (niveau == null && !assCategoriesGarantie.any((c) => c.$1 == spec['categorie'])) {
    return refus('CATEGORIE_INCONNUE', 'la catégorie « ${spec['categorie']} » n’est pas une catégorie de garantie', 'Choisissez une catégorie de la liste.');
  }
  final libelle = spec['categorie'] == porteeCascadeDefaut ? niveau!.libelle : '${spec['libelle'] ?? ''}'.trim();
  if (libelle.isEmpty) {
    return refus('GARANTIE_SANS_LIBELLE', 'la ligne n’a pas de libellé : la série ne se distinguerait pas des autres lignes de la famille', 'Saisissez le libellé de la ligne.');
  }
  final t = spec['taux'];
  final taux = t == null || t == '' ? double.nan : (t is num ? t.toDouble() : (double.tryParse('$t'.replaceAll(',', '.')) ?? double.nan));
  if (!taux.isFinite || taux < 0 || taux > 100) {
    return refus('TAUX_INVALIDE', 'le taux doit être un nombre de 0 à 100', 'Saisissez un pourcentage entre 0 et 100.');
  }
  final pl = spec['plafond'];
  final double? plafond = pl == null || pl == '' ? null : (pl is num ? pl.toDouble() : (double.tryParse('$pl'.replaceAll(RegExp(r'\s'), '')) ?? double.nan));
  if (plafond != null && (!plafond.isFinite || plafond < 0 || plafond.floorToDouble() != plafond)) {
    return refus('PLAFOND_INVALIDE', 'le plafond doit être un montant entier de francs, zéro ou plus', 'Saisissez un montant entier, ou laissez vide pour « sans plafond ».');
  }
  final unite = plafond == null ? null : (spec['unitePlafond'] == null || spec['unitePlafond'] == '' ? null : '${spec['unitePlafond']}');
  if (plafond != null && !assUnitesPlafond.containsKey(unite)) {
    return refus('UNITE_PLAFOND_REQUISE', 'un plafond se dit toujours « par quoi » (acte, jour, an…)', 'Choisissez l’unité du plafond.');
  }
  final sansDate = spec['sansDate'] == true;
  final de = '${spec['dateEffet'] ?? ''}';
  final jour = sansDate ? null : (_jourIso.hasMatch(de) ? de : '');
  if (!sansDate && (jour == null || jour.isEmpty)) {
    return refus('DATE_EFFET_REQUISE', 'la date d’effet est obligatoire : sans elle, la nouvelle version ne se distinguerait pas de l’ancienne sur les pièces déjà émises', 'Saisissez la date à laquelle la grille change.');
  }
  final rows = assVersionsGrilleAssure(lignes, cou['id'], spec['categorie'], libelle);
  if (sansDate) {
    if (rows.isNotEmpty) {
      return refus('SERIE_EXISTANTE', 'la ligne « $libelle » existe déjà dans la grille de cet assuré : elle ne se redéfinit pas « depuis l’ouverture »', 'Posez une nouvelle version avec sa date d’effet.');
    }
  } else {
    final j = jour!;
    final enForce = garantiesEnVigueur(rows, j).firstOrNull;
    final identique = enForce != null &&
        (enForce['taux'] as num?)?.toDouble() == taux &&
        (enForce['plafond'] == null ? null : (enForce['plafond'] as num).toDouble()) == plafond &&
        (plafond == null || enForce['unitePlafond'] == unite);
    if (identique) {
      return refus('GARANTIE_INCHANGEE', 'la ligne « $libelle » porte déjà ce taux et ce plafond à cette date', 'Rien à faire : aucune version n’est créée.');
    }
    final plusRecente = rows.where((g) => '${g['dateEffet'] ?? ''}'.compareTo(j) > 0).firstOrNull;
    if (plusRecente != null) {
      return refus('VERSION_ANTERIEURE', 'une version plus récente de « $libelle » prend effet le ${dateFR(assDate(plusRecente['dateEffet']))} : on ne glisse pas une version dans le passé d’une série',
          'Choisissez une date d’effet postérieure à la dernière version.');
    }
    if (rows.isNotEmpty) {
      final fac = assFactureSousGrilleAssure(cou, j, factures);
      if (fac != null) {
        return refus('FACTURE_DEJA_EMISE', 'la facture ${fac['numero']} du ${dateFR(assDate(fac['date']))} a été émise avec l’assurance de ce patient : une pièce émise garde son taux',
            'Choisissez une date d’effet postérieure à la dernière facture émise (${dateFR(assDate(fac['date']))}).');
      }
    }
  }
  final ancienne = rows.isEmpty ? null : (garantiesEnVigueur(rows, jour ?? '9999-12-31').firstOrNull ?? rows.last);
  if (essai) return AssPoseGarantie.ok(ancienne: ancienne, version: rows.length + 1);
  final fiche = <String, Object?>{
    'couvertureId': cou['id'],
    'patientId': cou['patientId'],
    'assureur': cou['assureur'],
    'libelle': libelle,
    'categorie': spec['categorie'],
    'taux': _nombre(taux),
    'plafond': plafond == null ? null : _nombre(plafond),
    'unitePlafond': unite,
    'dateEffet': sansDate ? null : jour,
    'version': rows.length + 1,
    if (ancienne != null && '${ancienne['dateEffet'] ?? ''}' == jour && jour != null) 'corrige': ancienne['id'],
    'motif': spec['motif'],
    'source': spec['source'],
    if (saisiePar.isNotEmpty) 'saisiePar': saisiePar,
    if (saisieLe.isNotEmpty) 'saisieLe': saisieLe,
  };
  return AssPoseGarantie.ok(ancienne: ancienne, version: rows.length + 1, fiche: fiche);
}

/// Les champs d'une ligne posée : elle explique des pièces émises, elle ne se réécrit pas (une correction AJOUTE une version).
const assChampsImmuablesGrilleAssure = ['couvertureId', 'patientId', 'assureur', 'categorie', 'libelle', 'taux', 'plafond', 'unitePlafond', 'dateEffet', 'version'];

bool _meme(Object? a, Object? b) {
  final va = (a == null || a == '') ? null : a, vb = (b == null || b == '') ? null : b;
  if (va == null || vb == null) return va == vb;
  if (va is num && vb is num) return va.toDouble() == vb.toDouble();
  return va == vb;
}

/// Le motif du refus d'une écriture sur `garantiesAssure`, ou `null` (tenu AU MOTEUR du magasin : masquer un bouton ne protège rien). Une ligne est immuable ; une version ne s'ajoute qu'à la
/// fin de sa série ; une ligne ne s'archive pas sous une version plus récente.
String? assGardeGrilleAssure(String operation, _Fiche apres, _Fiche? avant, {required Iterable<_Fiche> lignes}) {
  final toutes = [for (final g in lignes) if (g['id'] != apres['id']) g];
  if (operation == 'modifier') {
    if (avant == null) return null;
    for (final k in assChampsImmuablesGrilleAssure) {
      if (!_meme(avant[k], apres[k])) {
        return 'Une ligne de la grille d’un assuré est IMMUABLE (champ « $k ») : elle explique des pièces déjà émises. Une correction AJOUTE une version avec sa date d’effet (« Nouvelle version de la grille »).';
      }
    }
    return null;
  }
  final ref = operation == 'archiver' ? (avant ?? apres) : apres;
  final rows = assVersionsGrilleAssure(toutes, ref['couvertureId'], ref['categorie'], ref['libelle']);
  final d = '${ref['dateEffet'] ?? ''}';
  if (operation == 'archiver') {
    final post = rows.where((g) => '${g['dateEffet'] ?? ''}'.compareTo(d) > 0).firstOrNull;
    if (post != null) {
      return 'Une version plus récente de « ${ref['libelle']} » prend effet le ${dateFR(assDate(post['dateEffet']))} : on n’archive pas une version sous la suivante.';
    }
    return null;
  }
  if (operation != 'inserer' || rows.isEmpty) return null;
  if (d.isEmpty) {
    return 'La ligne « ${apres['libelle']} » existe déjà dans la grille de cet assuré : elle ne se redéfinit pas « depuis l’ouverture ». Poser une nouvelle version avec sa date d’effet.';
  }
  final plus = rows.where((g) => '${g['dateEffet'] ?? ''}'.compareTo(d) > 0).firstOrNull;
  if (plus != null) {
    return 'Une version plus récente de « ${apres['libelle']} » prend effet le ${dateFR(assDate(plus['dateEffet']))} : on ne glisse pas une version dans le passé d’une série.';
  }
  return null;
}

// --- la marque « grille à vérifier » (sur la couverture, famille A) ------------------------------------------------------------

/// La marque posée sur la couverture quand la caisse saisit ou versionne sa grille.
Map<String, Object?> assMarqueGrilleAVerifier({required String par, required String le, required bool nouvelle}) => {
      'grilleAVerifier': true,
      'grilleAVerifierDepuis': le,
      'grilleAVerifierPar': par,
      'grilleAVerifierMotif': nouvelle ? 'Grille saisie à la caisse' : 'Nouvelle version de la grille saisie à la caisse',
    };

/// La confirmation de la grille : la marque tombe, qui et quand restent.
Map<String, Object?> assConfirmationGrille({required String par, required String le}) => {'grilleAVerifier': false, 'grilleVerifieePar': par, 'grilleVerifieeLe': le};

/// La couverture porte-t-elle la marque « grille à vérifier » ?
bool assGrilleAVerifier(Map<String, Object?>? couverture) => couverture != null && couverture['grilleAVerifier'] == true;

/// LE REFUS de confirmer sa propre saisie (Q8, 11/12/2026) : celui qui a saisi la grille ne la confirme pas ; `null` si la confirmation est permise.
({String code, String motif, String geste})? assRefusConfirmerGrille(Map<String, Object?> couverture, String par) {
  if (!assGrilleAVerifier(couverture)) {
    return (code: 'GRILLE_DEJA_CONFIRMEE', motif: 'La grille de cet assuré ne porte pas de marque « à vérifier ».', geste: 'Rien à confirmer.');
  }
  if (par.isNotEmpty && '${couverture['grilleAVerifierPar'] ?? ''}' == par) {
    return (
      code: 'GRILLE_CONFIRMEE_PAR_SON_AUTEUR',
      motif: 'La grille a été saisie par $par : on ne confirme pas sa propre saisie.',
      geste: 'Demandez la confirmation à un autre agent du service Assurance.'
    );
  }
  return null;
}
