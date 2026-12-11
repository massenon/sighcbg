/// LA FACTURE À LA COMPAGNIE D'ASSURANCE (Direction, 05/12/2026) : périodiquement (par exemple chaque mois), la clinique établit pour chaque compagnie la facture des PARTS ASSUREUR de TOUS ses
/// patients assurés et l'imprime avec son détail. C'est la « facture mère » de M9. Deux temps, que rien ne confond :
///
/// 1. le BROUILLON : consultable, imprimable (marqué « BROUILLON »), modifiable (actualisé sur les factures patients du moment), archivable ; il n'a PAS de numéro, aucune date d'émission, et ne
///    se règle pas. Il RÉSERVE ses factures patients : une facture patient ne se réclame qu'une fois (ni deux brouillons, ni un brouillon et une facture émise, ni une facture à une entreprise) ;
/// 2. la VALIDATION donne le numéro et la date d'émission (la pièce n'est plus modifiable : une correction passe par un avoir). La NORMALISATION (MECeF) avec l'IFU de la compagnie comme acheteur
///    est ensuite un CHOIX : la facture validée peut aussi rester non normalisée et être réglée.
///
/// La compagnie règle sa part avec ou sans retenue d'AIB (`assReglerMere`) ; le patient, lui, ne subit jamais d'AIB.
///
/// Le DÉTAIL porte TOUT ce qui est pris en charge, quelle que soit la catégorie de la ligne (consultation, acte, analyse, imagerie, médicament, soin, hospitalisation…) : patient, facture du
/// patient, date, désignation, montant, taux et part assureur. Il est figé sur la pièce.
///
/// Fonctions PURES : elles rendent la fiche (ou le patch) à écrire, ou un refus nommé (code, motif, geste) ; elles n'écrivent rien.
library;

import '../droits/gestes_reserves.dart';
import '../format/format_fr.dart';
import '../mecef/etats.dart' show porteBlocFiscal;
import '../mecef/facture_tiers_payeur.dart' show fillesDejaReclamees, typeFactureTiersPayeur;
import '../numerotation/numerotation.dart';
import 'ass_partenaires.dart' show assRefusPiecesManquantes;
import 'ass_regles.dart';

/// L'état d'une facture à la compagnie encore modifiable.
const String assEtatMereBrouillon = 'brouillon';

/// Une facture à la compagnie validée (émise), non encore soldée.
const String assEtatMereTransmise = 'transmise';

/// Un refus nommé : le code, ce qui est refusé, et le geste qui débloque.
class RefusFactureCompagnie {
  const RefusFactureCompagnie(this.code, this.motif, this.geste);
  final String code, motif, geste;
  Map<String, Object?> toJson() => {'ok': false, 'code': code, 'motif': motif, 'geste': geste};
}

/// Le verdict : la fiche (ou le patch) à écrire, ou le refus.
class VerdictFactureCompagnie {
  const VerdictFactureCompagnie.ok(Map<String, Object?> this.donnees) : refus = null;
  const VerdictFactureCompagnie.refus(RefusFactureCompagnie this.refus) : donnees = null;
  final Map<String, Object?>? donnees;
  final RefusFactureCompagnie? refus;
  bool get ok => donnees != null;
}

VerdictFactureCompagnie _non(String code, String motif, String geste) => VerdictFactureCompagnie.refus(RefusFactureCompagnie(code, motif, geste));

num _n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);

/// La facture est-elle un brouillon ?
bool assEstBrouillonMere(Map<String, Object?> m) => m['etat'] == assEtatMereBrouillon;

/// La facture porte-t-elle sa normalisation MECeF (numéro posé) ?
bool assMereNormalisee(Map<String, Object?> m) => porteBlocFiscal(m);

/// LE DÉTAIL de ce que la compagnie prend en charge : UNE LIGNE par prestation prise en charge de chaque facture patient, toutes catégories confondues, triée par patient puis par facture.
/// Une ligne sans part assureur n'y figure pas ; le total du détail est celui du contrôle de concordance (`assRapprocher`).
List<Map<String, Object?>> assDetailMere(List<AssFilleMere> filles) {
  final rows = <Map<String, Object?>>[];
  for (final g in filles) {
    for (final f in g.factures) {
      for (final x in (f['lignes'] as List? ?? const [])) {
        final l = (x as Map).cast<String, Object?>();
        if (!(_n(l['partAssureur']) > 0)) continue;
        rows.add({
          'souscripteur': g.souscripteur,
          'patientNom': '${f['patient'] ?? ''}',
          'patientCode': '${f['patientCode'] ?? ''}',
          'factureNumero': '${f['numero'] ?? f['id'] ?? ''}',
          'date': '${f['date'] ?? ''}',
          'nature': '${l['nature'] ?? ''}',
          'categorie': '${l['categorie'] ?? ''}',
          'designation': '${l['designation'] ?? ''}',
          'quantite': l['quantite'],
          'montant': _n(l['montant']),
          'taux': l['taux'],
          // Le taux SAISI à la caisse (10/12/2026) voyage avec la pièce : la part de l'assureur facturée est celle qu'il a donnée (déjà figée sur la ligne).
          if (l['tauxSaisi'] != null) 'tauxSaisi': l['tauxSaisi'],
          'partAssureur': _n(l['partAssureur']),
        });
      }
    }
  }
  rows.sort((a, b) {
    final c = '${a['patientNom']}'.compareTo('${b['patientNom']}');
    if (c != 0) return c;
    final d = '${a['factureNumero']}'.compareTo('${b['factureNumero']}');
    return d != 0 ? d : '${a['date']}'.compareTo('${b['date']}');
  });
  return rows;
}

/// Le détail d'une facture à la compagnie : celui que la pièce a FIGÉ, sinon (pièce d'avant le détail figé) reconstruit depuis les factures patients qu'elle réclame ([factures]).
List<Map<String, Object?>> assDetailDeLaMere(Map<String, Object?> mere, Iterable<Map<String, Object?>> factures) {
  final fige = mere['detail'];
  if (fige is List && fige.isNotEmpty) return [for (final x in fige) (x as Map).cast<String, Object?>()];
  final numeros = {for (final n in (mere['piecesFilles'] as List? ?? const [])) '$n'};
  final choisies = [for (final f in factures) if (numeros.contains('${f['numero'] ?? f['id']}')) f];
  final filles = <String, AssFilleMere>{};
  for (final f in choisies) {
    final s = '${f['souscripteur'] ?? 'Sans souscripteur désigné'}';
    final g = filles.putIfAbsent(s, () => AssFilleMere(s));
    g.factures.add(f);
  }
  return assDetailMere(filles.values.toList());
}

/// Le total du détail (parts assureur).
double assTotalDetailMere(Iterable<Map<String, Object?>> detail) => detail.fold(0.0, (n, r) => n + _n(r['partAssureur']));

/// Le premier champ renseigné parmi [cles] (une valeur vide n'est pas une valeur).
String _premier(Map<String, Object?> f, List<String> cles) {
  for (final k in cles) {
    final v = '${f[k] ?? ''}'.trim();
    if (v.isNotEmpty) return v;
  }
  return '';
}

/// LE BORDEREAU PAR PATIENT ET PAR PASSAGE (Direction, 06/12/2026) : UNE LIGNE par facture patient (un passage), avec la date des soins, le patient, son numéro de police (ou de matricule), le
/// numéro du bon de prise en charge S'IL EXISTE sur la pièce, le montant total, la part réglée par le patient et le NET À PAYER par l'assurance. C'est sur ces lignes que la compagnie accorde ou
/// rejette, et que le lettrage se fait. Le service et le caissier de la pièce y sont relevés pour les taux de rejet ; un champ absent reste vide (rien n'est inventé).
List<Map<String, Object?>> assPassagesMere(List<AssFilleMere> filles) {
  final rows = <Map<String, Object?>>[];
  for (final g in filles) {
    for (final f in g.factures) {
      final lignes = [for (final x in (f['lignes'] as List? ?? const [])) (x as Map).cast<String, Object?>()];
      var bon = _premier(f, const ['bonPriseEnCharge']);
      if (bon.isEmpty) {
        final bons = {for (final l in lignes) if (_premier(l, const ['bonPriseEnCharge']).isNotEmpty) _premier(l, const ['bonPriseEnCharge'])};
        bon = bons.join(', ');
      }
      final dernier = f['dernierReglement'] is Map ? (f['dernierReglement'] as Map).cast<String, Object?>() : const <String, Object?>{};
      var caissier = _premier(f, const ['encaissePar', 'emisePar']);
      if (caissier.isEmpty) caissier = _premier(dernier, const ['encaissePar']);
      if (caissier.isEmpty) {
        for (final l in lignes) {
          caissier = _premier(l, const ['payePar']);
          if (caissier.isNotEmpty) break;
        }
      }
      final numero = '${f['numero'] ?? f['id'] ?? ''}';
      rows.add({
        'cle': numero,
        'factureNumero': numero,
        'factureId': f['id'],
        'date': '${f['date'] ?? ''}',
        'patientId': f['patientId'],
        'patientNom': '${f['patient'] ?? ''}',
        'patientCode': '${f['patientCode'] ?? ''}',
        'souscripteur': g.souscripteur,
        'numeroPolice': _premier(f, const ['numeroPolice', 'matriculeAssure', 'matricule']),
        // Le code MECeF de la facture individuelle, signée à la caisse (Direction, 06/12/2026) : le relevé le porte, il ne se normalise pas lui-même.
        if (_premier(f, const ['numeroMecef']).isNotEmpty) 'numeroMecef': _premier(f, const ['numeroMecef']),
        if (bon.isNotEmpty) 'bonPriseEnCharge': bon,
        'service': '${f['type'] ?? ''}',
        'encaissePar': caissier,
        'montantTotal': _n(f['montantTTC']),
        'partPatient': _n(f['partPatient']),
        'net': _n(f['partAssurance']),
      });
    }
  }
  rows.sort((a, b) {
    final c = '${a['date']}'.compareTo('${b['date']}');
    if (c != 0) return c;
    final d = '${a['patientNom']}'.compareTo('${b['patientNom']}');
    return d != 0 ? d : '${a['factureNumero']}'.compareTo('${b['factureNumero']}');
  });
  return rows;
}

/// Les passages d'une facture à la compagnie : ceux que la pièce a FIGÉS, sinon (pièce d'avant le 06/12/2026) reconstruits depuis les factures patients qu'elle réclame ([factures]).
List<Map<String, Object?>> assPassagesDeLaMere(Map<String, Object?> mere, Iterable<Map<String, Object?>> factures) {
  final fige = mere['passages'];
  if (fige is List && fige.isNotEmpty) return [for (final x in fige) (x as Map).cast<String, Object?>()];
  final numeros = {for (final n in (mere['piecesFilles'] as List? ?? const [])) '$n'};
  final filles = <String, AssFilleMere>{};
  for (final f in factures) {
    if (!numeros.contains('${f['numero'] ?? f['id']}')) continue;
    final s = '${f['souscripteur'] ?? 'Sans souscripteur désigné'}';
    filles.putIfAbsent(s, () => AssFilleMere(s)).factures.add(f);
  }
  return assPassagesMere(filles.values.toList());
}

/// Les créances RE-SOUMISES que porte une facture à la compagnie (lignes rejetées d'un bordereau antérieur, parties en recours) : elles s'ajoutent au montant réclamé.
List<Map<String, Object?>> assReprisesDeLaMere(Map<String, Object?> mere) => [for (final x in (mere['reprises'] as List? ?? const [])) (x as Map).cast<String, Object?>()];

/// Le total des créances re-soumises d'une facture à la compagnie.
double assMontantReprises(Map<String, Object?> mere) => assReprisesDeLaMere(mere).fold(0.0, (n, r) => n + _n(r['net']));

/// Les factures patients déjà RÉCLAMÉES ailleurs que par la facture [saufId] (brouillon ou émise, facture à une entreprise) : numéro de la facture patient → pièce qui la réclame.
Map<String, String> assReclameesParAutres({Iterable<Map<String, Object?>> facturesTiers = const [], Iterable<Map<String, Object?>> facturesMere = const [], Object? saufId}) =>
    fillesDejaReclamees(facturesTiers: facturesTiers, facturesMere: [for (final m in facturesMere) if (saufId == null || m['id'] != saufId) m]);

/// Les factures patients encore LIBRES pour une facture à la compagnie : sans celles que réclame déjà une autre pièce.
List<Map<String, Object?>> assFacturesLibresMere(Iterable<Map<String, Object?>> factures,
    {Iterable<Map<String, Object?>> facturesTiers = const [], Iterable<Map<String, Object?>> facturesMere = const [], Object? saufId}) {
  final r = assReclameesParAutres(facturesTiers: facturesTiers, facturesMere: facturesMere, saufId: saufId);
  return [for (final f in factures) if (!r.containsKey('${f['numero'] ?? f['id']}')) f];
}

Map<String, Object?> _corps({
  required String code,
  required String nom,
  required String periode,
  required List<AssFilleMere> filles,
  required AssRapprochement rap,
  required String depuis,
  required DateTime auj,
  List<Map<String, Object?>> reprises = const [],
}) {
  final label = assPeriodesMere.firstWhere((p) => p.$1 == periode).$2;
  final montantReprises = reprises.fold(0.0, (n, r) => n + _n(r['net']));
  return {
    'compagnieCode': code,
    'compagnie': nom,
    'periode': periode,
    'periodeLabel': label,
    'debut': depuis,
    'fin': iso(auj),
    'nbSouscripteurs': filles.length,
    'nbFactures': rap.nbFactures,
    'montantReclame': rap.totalFilles + montantReprises,
    'souscripteurs': [
      for (final g in filles)
        {'souscripteur': g.souscripteur, 'nbFactures': g.factures.length, 'montant': g.montant, 'assureur': g.assureur, 'patient': g.patient}
    ],
    'piecesFilles': [
      for (final g in filles) for (final f in g.factures) f['numero']
    ],
    'detail': assDetailMere(filles),
    'passages': assPassagesMere(filles),
    'reprises': reprises,
    'montantReprises': montantReprises,
    'controle': {'totalFilles': rap.totalFilles, 'totalFactures': rap.totalFactures, 'totalLignes': rap.totalLignes, 'concordant': true},
  };
}

RefusFactureCompagnie? _refusPrealable(AssRapprochement rap, List<AssFilleMere> filles, Map<String, String> reclamees,
    {bool avecReprises = false, Iterable<Map<String, Object?>> assureurs = const [], Iterable<Map<String, Object?>> pointages = const []}) {
  // PIÈCES EXIGÉES (Direction, 08/12/2026) : un dossier « Pièce manquante » n'entre pas dans la facture à la compagnie (refus nommé ; une fiche sans exigence n'exige rien).
  if (assureurs.isNotEmpty) {
    final p = assRefusPiecesManquantes([for (final g in filles) ...g.factures], assureurs, pointages: pointages);
    if (p != null) return p;
  }
  // Un bordereau qui ne porte QUE des créances re-soumises (aucune facture patient nouvelle sur la période) est permis : le recours ne doit pas attendre un nouveau passage.
  if ((rap.vide || filles.isEmpty) && avecReprises) return null;
  if (rap.vide || filles.isEmpty) {
    return const RefusFactureCompagnie('MERE_RELEVE_VIDE', 'Aucune facture patient prise en charge par cette compagnie sur la période : il n’y a rien à facturer.', 'Choisir une autre compagnie ou une autre périodicité.');
  }
  if (!rap.concorde) {
    return RefusFactureCompagnie('MERE_NE_CONCORDE_PAS', 'Le relevé ne se recoupe pas avec les factures patients : ${rap.ecarts.join(' ')}', 'Corriger les pièces en cause avant de facturer la compagnie.');
  }
  final deja = [for (final g in filles) for (final f in g.factures) if (reclamees.containsKey('${f['numero'] ?? f['id']}')) '${f['numero']} (${reclamees['${f['numero'] ?? f['id']}']})'];
  if (deja.isNotEmpty) {
    return RefusFactureCompagnie('FILLE_DEJA_FACTUREE', 'Des factures patients sont déjà réclamées : ${deja.join(', ')}. Une facture patient ne se réclame qu’une fois.', 'Retirer la pièce qui les réclame (archiver le brouillon ou la contre-passer), ou choisir une autre période.');
  }
  return null;
}

/// FAIRE LE BROUILLON de la facture à la compagnie : sans numéro, sans date d'émission. [filles] et [rap] sont ceux du relevé LIBRE (sans les factures déjà réclamées) ; [reclamees] :
/// `assReclameesParAutres`, le dernier contrôle. Refus nommés : relevé vide, relevé qui ne concorde pas, facture patient déjà réclamée.
VerdictFactureCompagnie assProposerBrouillonMere({
  required String code,
  required String nom,
  required String periode,
  required List<AssFilleMere> filles,
  required AssRapprochement rap,
  required String depuis,
  required DateTime auj,
  required String auteur,
  Map<String, String> reclamees = const {},
  String? note,
  List<Map<String, Object?>> reprises = const [],
  Iterable<Map<String, Object?>> assureurs = const [],
  Iterable<Map<String, Object?>> pointages = const [],
}) {
  final r = _refusPrealable(rap, filles, reclamees, avecReprises: reprises.isNotEmpty, assureurs: assureurs, pointages: pointages);
  if (r != null) return VerdictFactureCompagnie.refus(r);
  return VerdictFactureCompagnie.ok({
    ..._corps(code: code, nom: nom, periode: periode, filles: filles, rap: rap, depuis: depuis, auj: auj, reprises: reprises),
    'numero': null,
    'etat': assEtatMereBrouillon,
    'propose': true,
    'proposePar': auteur,
    if ((note ?? '').trim().isNotEmpty) 'note': note!.trim(),
  });
}

RefusFactureCompagnie? _refusPasBrouillon(Map<String, Object?>? mere, String action) {
  if (mere == null || mere['statut'] == 'archive') {
    return const RefusFactureCompagnie('MERE_INTROUVABLE', 'Cette facture à la compagnie n’existe pas ou est archivée.', 'Choisir une facture du registre.');
  }
  if (!assEstBrouillonMere(mere)) {
    return RefusFactureCompagnie('MERE_DEJA_VALIDEE', 'La facture ${mere['numero']} est validée : elle ne se $action plus (une pièce émise se corrige par un avoir).', 'La corriger par un avoir, puis refaire la facture.');
  }
  return null;
}

/// ACTUALISER le brouillon (le modifier) : le relevé est relu sur les factures patients du moment (et, au choix, une autre périodicité) ; [note] remplace la note. Le brouillon reste sans numéro.
/// Refus nommés : pièce introuvable ou déjà validée, relevé vide ou non concordant, facture patient déjà réclamée par une AUTRE pièce.
VerdictFactureCompagnie assActualiserBrouillonMere(
  Map<String, Object?>? brouillon, {
  required String periode,
  required List<AssFilleMere> filles,
  required AssRapprochement rap,
  required String depuis,
  required DateTime auj,
  Map<String, String> reclamees = const {},
  String? note,
  List<Map<String, Object?>>? reprises,
  Iterable<Map<String, Object?>> assureurs = const [],
  Iterable<Map<String, Object?>> pointages = const [],
}) {
  final p = _refusPasBrouillon(brouillon, 'modifie');
  if (p != null) return VerdictFactureCompagnie.refus(p);
  // Sans [reprises], le brouillon garde celles qu'il porte ; avec, il prend la file du moment.
  final rep = reprises ?? assReprisesDeLaMere(brouillon!);
  final r = _refusPrealable(rap, filles, reclamees, avecReprises: rep.isNotEmpty, assureurs: assureurs, pointages: pointages);
  if (r != null) return VerdictFactureCompagnie.refus(r);
  final c = _corps(code: '${brouillon!['compagnieCode']}', nom: '${brouillon['compagnie']}', periode: periode, filles: filles, rap: rap, depuis: depuis, auj: auj, reprises: rep);
  return VerdictFactureCompagnie.ok({...c, if (note != null) 'note': note.trim()});
}

/// VALIDER le brouillon : la pièce reçoit son numéro (le plus grand rang porté, archivées comprises, plus un) et sa date d'émission ; elle ne se modifie plus. Le contrôle est refait sur le
/// relevé du moment : un brouillon DEVENU PÉRIMÉ (une facture patient ajoutée, retirée, ou dont la part a changé) est refusé, il faut l'actualiser d'abord.
VerdictFactureCompagnie assValiderBrouillonMere(
  Map<String, Object?>? brouillon, {
  required List<AssFilleMere> filles,
  required AssRapprochement rap,
  required DateTime auj,
  required Iterable<Object?> existantes,
  required String validePar,
  Map<String, String> reclamees = const {},
  Iterable<Map<String, Object?>> assureurs = const [],
  Iterable<Map<String, Object?>> pointages = const [],
}) {
  final p = _refusPasBrouillon(brouillon, 'valide');
  if (p != null) return VerdictFactureCompagnie.refus(p);
  final montantReprises = assMontantReprises(brouillon!);
  final r = _refusPrealable(rap, filles, reclamees, avecReprises: montantReprises > 0, assureurs: assureurs, pointages: pointages);
  if (r != null) return VerdictFactureCompagnie.refus(r);
  final actuelles = {for (final g in filles) for (final f in g.factures) '${f['numero']}'};
  final portees = {for (final n in (brouillon['piecesFilles'] as List? ?? const [])) '$n'};
  // Les créances re-soumises s'ajoutent au relevé : le contrôle de péremption porte sur la part des factures patients.
  if (actuelles.length != portees.length || !actuelles.containsAll(portees) || (_n(brouillon['montantReclame']) - montantReprises - rap.totalFilles).abs() > 0.001) {
    return _non('BROUILLON_PERIME', 'Le brouillon ne correspond plus aux factures patients du moment (${portees.length} pièce(s) au brouillon, ${actuelles.length} aujourd’hui ; ${money(_n(brouillon['montantReclame']) - montantReprises)} au brouillon, ${money(rap.totalFilles)} aujourd’hui).',
        'Actualiser le brouillon, le relire, puis le valider.');
  }
  return VerdictFactureCompagnie.ok({
    'numero': numeroSuivant('assurances.factures-meres', date: auj, existants: existantes),
    'dateEmission': iso(auj),
    'fin': iso(auj),
    'etat': assEtatMereTransmise,
    'propose': false,
    'emisePar': validePar,
  });
}

/// Le refus de toute normalisation d'une facture à la compagnie (Direction, 06/12/2026).
const String codeMereNonNormalisee = 'MERE_NON_NORMALISEE';

/// La normalisation (MECeF) d'une facture à la compagnie est-elle ouverte ? NON depuis la décision de la Direction du 06/12/2026 (la facture entière de chaque patient est normalisée à la
/// caisse). Le code de la normalisation reste en place, fermé : la rouvrir ne demanderait qu'une nouvelle décision.
const bool assNormalisationMereOuverte = false;

/// L'IFU lu d'une saisie : sans espace.
String assIfuCompagnie(Object? v) => v == null ? '' : '$v'.replaceAll(RegExp(r'[\s  ]'), '');

/// Le contrôle qui PRÉCÈDE la normalisation (MECeF) d'une facture à la compagnie avec l'IFU de la compagnie comme acheteur. La normalisation est un CHOIX : sans elle, la facture validée reste
/// réglable. Ordre des refus : poste, geste réservé, pièce, brouillon, déjà normalisée, archivée, contre-passée, montant, IFU de la compagnie (13 chiffres), une facture patient réclamée AILLEURS.
/// [longueurIfu] : lu des Paramètres de l'AIB (13 sans réglage). `null` : permis.
RefusFactureCompagnie? assRefusNormalisationMere(
  Map<String, Object?>? mere, {
  required String role,
  DroitsGestes? gestes,
  bool fileul = false,
  required Object? ifu,
  int longueurIfu = 13,
  Iterable<Map<String, Object?>> facturesTiers = const [],
  Iterable<Map<String, Object?>> facturesMere = const [],
}) {
  // DÉCISION DE LA DIRECTION DU 06/12/2026 : chaque facture individuelle est normalisée sur son montant TOTAL au passage en caisse ; la facture à la compagnie est un RELEVÉ RÉCAPITULATIF de
  // créances (numéros et codes MECeF des factures déjà signées), jamais une seconde normalisation du même chiffre d'affaires. Le refus passe avant tout autre ; les contrôles d'avant restent
  // écrits ci-dessous (une pièce normalisée avant cette date reste lisible, rien n'est réécrit).
  if (!assNormalisationMereOuverte) {
    return const RefusFactureCompagnie(codeMereNonNormalisee, 'La facture à la compagnie ne se normalise plus : c’est un relevé récapitulatif de créances, dont chaque facture patient est déjà normalisée (MECeF) à la caisse.',
        'Rien à normaliser : déposer la facture auprès de la compagnie, puis enregistrer son règlement.');
  }
  if (fileul) {
    return const RefusFactureCompagnie('FILEUL_LECTURE_SEULE', 'Ce poste est un fileul : la normalisation se fait depuis le poste mère, où le boîtier est branché.', 'Normaliser depuis le poste mère.');
  }
  if (role.isEmpty || !(gestes ?? gestesOrigine()).peut(role, gesteEmettreFactureTiers)) {
    return const RefusFactureCompagnie('MERE_NORMALISATION_RESERVEE', 'Normaliser la facture à la compagnie est un geste réservé (« Émettre une facture à un tiers payeur ») que votre rôle ne détient pas.',
        'Demander au comptable ou à la Direction, ou faire accorder le geste au rôle dans « Rôles et permissions › Gestes réservés ».');
  }
  if (mere == null || mere['statut'] == 'archive') {
    return const RefusFactureCompagnie('MERE_INTROUVABLE', 'Cette facture à la compagnie n’existe pas ou est archivée.', 'Choisir une facture du registre.');
  }
  if (assEstBrouillonMere(mere)) {
    return const RefusFactureCompagnie('MERE_BROUILLON', 'Le brouillon ne se normalise pas : la facture doit d’abord être validée (numéro, date d’émission).', 'Valider le brouillon, puis normaliser.');
  }
  if (assMereNormalisee(mere)) {
    return RefusFactureCompagnie('DEJA_NORMALISEE', 'La facture ${mere['numero']} est déjà normalisée (${mere['numeroMecef']}) : elle ne se renormalise jamais.', 'La corriger par un avoir.');
  }
  if (!(_n(mere['montantReclame']) > 0)) {
    return RefusFactureCompagnie('MONTANT_NUL', 'La facture ${mere['numero']} est à zéro franc : il n’y a rien à normaliser.', 'Choisir une autre facture.');
  }
  final i = assIfuCompagnie(ifu);
  if (i.isEmpty) {
    return const RefusFactureCompagnie('IFU_COMPAGNIE_ABSENT', 'L’IFU de la compagnie est nécessaire pour normaliser : la facture normalisée porte la compagnie comme acheteur.',
        'Saisir l’IFU de la compagnie (fiche de la compagnie ou fenêtre de normalisation), ou laisser la facture non normalisée.');
  }
  if (!RegExp('^\\d{$longueurIfu}\$').hasMatch(i)) {
    return RefusFactureCompagnie('IFU_INVALIDE', 'L’IFU de la compagnie (« $i ») doit comporter exactement $longueurIfu chiffres.', 'Corriger l’IFU de la compagnie.');
  }
  final reclamees = assReclameesParAutres(facturesTiers: facturesTiers, facturesMere: facturesMere, saufId: mere['id']);
  final deja = [for (final n in (mere['piecesFilles'] as List? ?? const [])) if (reclamees.containsKey('$n')) '$n (${reclamees['$n']})'];
  if (deja.isNotEmpty) {
    return RefusFactureCompagnie('FILLE_DEJA_FACTUREE', 'Des factures patients de cette facture sont aussi réclamées ailleurs : ${deja.join(', ')}. Une facture patient ne se réclame qu’une fois.', 'Retirer l’autre pièce par un avoir.');
  }
  return null;
}

/// La pièce telle que la normalisation et le moteur MECeF la lisent : une facture à un acheteur (la compagnie, par son IFU), un seul montant (la part réclamée), AUCUNE AIB à la facture (l'AIB se
/// décide au RÈGLEMENT : la compagnie la retient ou non). [ifu] : l'IFU contrôlé par [assRefusNormalisationMere].
Map<String, Object?> assFicheFiscaleMere(Map<String, Object?> mere, {required Object? ifu}) => {
      ...mere,
      'type': typeFactureTiersPayeur,
      'origine': 'releve',
      'statut': 'actif',
      'acheteurIfu': assIfuCompagnie(ifu),
      'acheteurNom': '${mere['compagnie'] ?? mere['compagnieCode'] ?? ''}',
      'aibTaux': 0,
      'montantTTC': _n(mere['montantReclame']),
      'designation': 'Prise en charge des soins — ${mere['compagnie'] ?? mere['compagnieCode']}, ${mere['periodeLabel'] ?? mere['periode']} du ${mere['debut']} au ${mere['fin']} (${mere['nbFactures']} facture(s) patient)',
      'statutMecef': mere['statutMecef'] ?? 'en_attente',
    };

/// Une facture à la compagnie réclame-t-elle ces factures patients (pour le contrôle d'une facture patient) : brouillon ou émise, non archivée.
bool assMereReclame(Map<String, Object?> mere, Object? numeroFacturePatient) =>
    mere['statut'] != 'archive' && (mere['piecesFilles'] as List? ?? const []).contains(numeroFacturePatient);
