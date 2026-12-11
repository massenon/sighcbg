/// L'AVENANT AUTOMATIQUE À LA FACTURE MENSUELLE DE L'ASSUREUR (décision de l'utilisateur du 10/12/2026).
///
/// Une facture patient déjà reprise dans une facture mensuelle à l'assureur DÉJÀ ÉMISE (validée) ne se corrige pas derrière le dos de la compagnie. Quand elle doit être
/// régularisée (carte corrigée : un avoir, puis une nouvelle facture ; ou un avoir seul), le logiciel crée un AVENANT à cette facture mensuelle :
///
///  * l'avenant reprend l'AVOIR (la part de l'assureur qu'il annule, en moins) et la NOUVELLE facture (sa part de l'assureur, en plus) ; une nouvelle facture adressée à une
///    AUTRE compagnie n'y entre pas (elle ira à la prochaine facture mensuelle de cette compagnie) ;
///  * l'ÉCART (somme signée des lignes) dit ce qu'il faut RÉCLAMER à l'assureur (positif) ou lui RENDRE (négatif) ;
///  * il suit le cycle de la facture mensuelle : brouillon (sans numéro), « Valider » (numéro dérivé de la facture d'origine `<numéro>-AV<rang>`, date d'émission), « Transmise »
///    (dépôt), « Imprimer » ; il se règle et se lettre comme elle ;
///  * il RÉCLAME la nouvelle facture (`piecesFilles`) : elle n'entre jamais dans une autre facture mensuelle (une facture patient ne se réclame qu'une fois) ;
///  * un avenant encore en brouillon REÇOIT les régularisations suivantes de la même facture mensuelle (un seul avenant ouvert à la fois) ;
///  * il n'écrit AUCUNE écriture : l'avoir et la nouvelle facture portent les leurs, équilibrées (RG-10) ; rien n'est réécrit ni supprimé (RG-14) ; l'auteur est nommé (RG-12) ;
///  * règle pro-forma : chaque ligne garde le code MECeF de sa pièce quand elle est normalisée ; sinon elle est dite « pro-forma » (l'impression le relit).
///
/// Fonctions PURES : elles rendent la fiche (ou le patch) à écrire, ou un refus nommé. Vecteurs : `test/vecteurs/ass_avenant_mere.json`.
library;

import 'ass_facture_compagnie.dart';

typedef _F = Map<String, Object?>;

String _t(Object? v) => '${v ?? ''}'.trim();
num _n(Object? v) => v is num ? v : (num.tryParse(_t(v).replaceAll(',', '.')) ?? 0);

/// La nature d'une pièce de `facturesMere` qui est un avenant (une facture mensuelle n'en porte pas).
const String assNatureAvenant = 'avenant';

/// Le sens d'une ligne d'avenant : l'avoir (en moins) ou la nouvelle facture (en plus).
const String assLigneAvenantAvoir = 'avoir';
const String assLigneAvenantFacture = 'facture';

/// La pièce est-elle un avenant ?
bool assEstAvenant(Map<String, Object?> m) => m['nature'] == assNatureAvenant;

bool _archive(Map<String, Object?> m) => m['statut'] == 'archive';

/// Le numéro d'un avenant validé : celui de la facture mensuelle d'origine suivi de `-AV<rang>` (aucune série nouvelle).
String assNumeroAvenant(Object? numeroMere, int rang) => '${_t(numeroMere)}-AV$rang';

/// Les avenants de la facture mensuelle [mereId] (archivés compris : un rang ne se réutilise pas).
List<_F> assAvenantsDe(Object? mereId, Iterable<_F> facturesMere) => [for (final m in facturesMere) if (assEstAvenant(m) && _t(m['avenantDe']) == _t(mereId)) m];

/// LA CIBLE de l'avenant pour la facture patient [numero] : la facture mensuelle ÉMISE qui la réclame (directement, ou par un avenant qui la reprend) et l'avenant encore
/// en BROUILLON de cette facture mensuelle, s'il y en a un. `null` : la facture n'est réclamée par aucune facture mensuelle émise (rien à faire : une facture mensuelle en
/// brouillon se recalcule d'elle-même).
({_F mere, _F? avenantOuvert})? assCibleAvenant(Object? numero, Iterable<_F> facturesMere) {
  final n = _t(numero);
  if (n.isEmpty) return null;
  final toutes = facturesMere.toList();
  _F? racine;
  for (final m in toutes) {
    if (_archive(m) || !((m['piecesFilles'] as List?) ?? const []).map((x) => '$x').contains(n)) continue;
    if (assEstAvenant(m)) {
      racine = toutes.where((x) => !_archive(x) && _t(x['id']) == _t(m['avenantDe'])).firstOrNull;
    } else if (!assEstBrouillonMere(m)) {
      racine = m;
    }
    if (racine != null) break;
  }
  if (racine == null || assEstBrouillonMere(racine)) return null;
  final ouvert = assAvenantsDe(racine['id'], toutes).where((a) => !_archive(a) && assEstBrouillonMere(a)).firstOrNull;
  return (mere: racine, avenantOuvert: ouvert);
}

/// La part de l'assureur qu'un avoir de [montantAvoir] annule sur [facture] : toute sa part pour un avoir total, sinon au prorata du montant (arrondie au franc).
num assPartAssureurAnnulee(_F facture, num montantAvoir) {
  final ttc = _n(facture['montantTTC']), part = _n(facture['partAssurance'] ?? facture['partAssureur']);
  if (ttc <= 0 || part <= 0 || montantAvoir <= 0) return 0;
  if (montantAvoir >= ttc) return part;
  return (part * montantAvoir / ttc).round();
}

/// La facture patient est-elle adressée à la compagnie de la facture mensuelle [mere] (par son code ou son nom) ?
bool _memeCompagnie(_F facture, _F mere) {
  final a = _t(facture['assureur']);
  return a.isNotEmpty && (a == _t(mere['compagnieCode']) || a == _t(mere['compagnie']));
}

String _jour(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

/// Les totaux d'une liste de lignes d'avenant : l'écart signé, ce qui est à réclamer, ce qui est à rendre.
({num ecart, num aReclamer, num aRendre}) assTotauxAvenant(Iterable<_F> lignes) {
  final e = lignes.fold<num>(0, (s, l) => s + _n(l['partAssureur']));
  return (ecart: e, aReclamer: e > 0 ? e : 0, aRendre: e < 0 ? -e : 0);
}

/// FAIRE (ou COMPLÉTER) L'AVENANT d'une régularisation : [ancienne] la facture patient corrigée, [avoir] l'avoir émis sur elle, [nouvelles] les nouvelles factures (vide pour un
/// avoir seul). [avenantOuvert] : l'avenant en brouillon de [mere] (il reçoit les lignes), sinon un nouvel avenant naît. Rend la fiche complète (création) ou le patch (complément).
/// Refus nommés : facture mensuelle introuvable ou archivée, facture mensuelle encore en brouillon, avoir absent, avoir déjà repris.
VerdictFactureCompagnie assAvenantMere({
  required _F? mere,
  _F? avenantOuvert,
  required _F ancienne,
  required _F? avoir,
  List<_F> nouvelles = const [],
  required String auteur,
  required String jour,
  Iterable<_F> facturesMere = const [],
}) {
  if (mere == null || _archive(mere)) {
    return const VerdictFactureCompagnie.refus(RefusFactureCompagnie('MERE_INTROUVABLE', 'La facture mensuelle de l’assureur est introuvable ou archivée.', 'Choisir une facture du registre.'));
  }
  if (assEstBrouillonMere(mere)) {
    return VerdictFactureCompagnie.refus(RefusFactureCompagnie('AVENANT_MERE_BROUILLON',
        'La facture mensuelle à ${_t(mere['compagnie'])} est encore un brouillon : elle reprendra la nouvelle facture à son prochain calcul, sans avenant.', 'Actualiser le brouillon.'));
  }
  if (avoir == null || _t(avoir['reference']).isEmpty) {
    return const VerdictFactureCompagnie.refus(RefusFactureCompagnie('AVENANT_SANS_AVOIR', 'Un avenant reprend l’avoir qui annule la facture : aucun avoir n’est donné.', 'Émettre l’avoir d’abord.'));
  }
  final deja = [for (final l in (avenantOuvert?['lignesAvenant'] as List? ?? const [])) (l as Map).cast<String, Object?>()];
  if (deja.any((l) => l['sens'] == assLigneAvenantAvoir && _t(l['piece']) == _t(avoir['reference']))) {
    return VerdictFactureCompagnie.refus(RefusFactureCompagnie('AVENANT_AVOIR_DEJA_REPRIS', 'L’avoir ${avoir['reference']} figure déjà dans cet avenant.', 'Rien à faire.'));
  }
  final ajout = <_F>[
    {
      'sens': assLigneAvenantAvoir,
      'piece': _t(avoir['reference']),
      'factureOrigine': _t(ancienne['numero']),
      'date': _jour(avoir['date'] ?? jour),
      'patientNom': _t(ancienne['patient']),
      'patientCode': _t(ancienne['patientCode']),
      if (_t(avoir['numeroMecef']).isNotEmpty) 'numeroMecef': _t(avoir['numeroMecef']),
      'partAssureur': -assPartAssureurAnnulee(ancienne, _n(avoir['montant'])),
    },
    for (final f in nouvelles)
      if (_memeCompagnie(f, mere) && _n(f['partAssurance']) > 0)
        {
          'sens': assLigneAvenantFacture,
          'piece': _t(f['numero']),
          'factureOrigine': _t(ancienne['numero']),
          'date': _jour(f['date'] ?? jour),
          'patientNom': _t(f['patient'] ?? ancienne['patient']),
          'patientCode': _t(f['patientCode'] ?? ancienne['patientCode']),
          if (_t(f['numeroMecef']).isNotEmpty) 'numeroMecef': _t(f['numeroMecef']),
          'partAssureur': _n(f['partAssurance']),
        },
  ];
  final horsAvenant = [
    for (final f in nouvelles)
      if (!_memeCompagnie(f, mere) && _n(f['partAssurance']) > 0) _t(f['numero'])
  ];
  final lignes = [...deja, ...ajout];
  final t = assTotauxAvenant(lignes);
  final filles = [
    ...((avenantOuvert?['piecesFilles'] as List?) ?? const []).map((x) => '$x'),
    for (final l in ajout)
      if (l['sens'] == assLigneAvenantFacture) '${l['piece']}'
  ];
  final hors = [...((avenantOuvert?['horsAvenant'] as List?) ?? const []).map((x) => '$x'), ...horsAvenant];
  final corps = <String, Object?>{
    'lignesAvenant': lignes,
    'piecesFilles': filles,
    'horsAvenant': hors,
    'ecart': t.ecart,
    'aReclamer': t.aReclamer,
    'aRendre': t.aRendre,
    // Le recouvrement lit `montantReclame` : ce que l'avenant réclame (un écart à rendre se déduit, il ne se recouvre pas).
    'montantReclame': t.aReclamer,
    'montantARendre': t.aRendre,
    'nbFactures': filles.length,
    // La ligne de bordereau (lettrage, recouvrement) : une seule, le net réclamé par l'avenant.
    'passages': [
      {'cle': 'AVENANT', 'factureNumero': filles.isEmpty ? '' : filles.join(', '), 'date': jour, 'patientNom': _t(ancienne['patient']), 'patientCode': _t(ancienne['patientCode']),
        'montantTotal': t.aReclamer, 'partPatient': 0, 'net': t.aReclamer}
    ],
  };
  if (avenantOuvert != null) return VerdictFactureCompagnie.ok(corps);
  final rang = assAvenantsDe(mere['id'], facturesMere).length + 1;
  return VerdictFactureCompagnie.ok({
    'nature': assNatureAvenant,
    'avenantDe': mere['id'],
    'avenantDeNumero': _t(mere['numero']),
    'rangAvenant': rang,
    for (final k in const ['compagnieCode', 'compagnie', 'periode', 'periodeLabel', 'debut', 'fin']) k: mere[k],
    'numero': null,
    'etat': assEtatMereBrouillon,
    'propose': true,
    'proposePar': auteur,
    'creeLe': jour,
    'motif': 'Régularisation d’une facture déjà reprise dans la facture mensuelle ${_t(mere['numero'])}',
    'nbSouscripteurs': 0,
    'souscripteurs': const <Object?>[],
    'detail': const <Object?>[],
    'reprises': const <Object?>[],
    'montantReprises': 0,
    ...corps,
  });
}

/// VALIDER l'avenant : il reçoit son numéro (`<numéro de la facture mensuelle>-AV<rang>`) et sa date d'émission, et ne se modifie plus. Refus nommés : introuvable, pas un
/// avenant, déjà validé.
VerdictFactureCompagnie assValiderAvenantMere(_F? avenant, {required String jour, required String validePar}) {
  if (avenant == null || _archive(avenant)) {
    return const VerdictFactureCompagnie.refus(RefusFactureCompagnie('MERE_INTROUVABLE', 'Cet avenant n’existe pas ou est archivé.', 'Choisir une pièce du registre.'));
  }
  if (!assEstAvenant(avenant)) {
    return const VerdictFactureCompagnie.refus(RefusFactureCompagnie('PAS_UN_AVENANT', 'Cette pièce n’est pas un avenant.', 'Valider la facture mensuelle par sa propre commande.'));
  }
  if (!assEstBrouillonMere(avenant)) {
    return VerdictFactureCompagnie.refus(RefusFactureCompagnie('AVENANT_DEJA_VALIDE', 'L’avenant ${avenant['numero']} est déjà validé : il ne se modifie plus.', 'Rien à faire.'));
  }
  final rang = (avenant['rangAvenant'] as num?)?.toInt() ?? 1;
  return VerdictFactureCompagnie.ok({
    'numero': assNumeroAvenant(avenant['avenantDeNumero'], rang),
    'dateEmission': jour,
    'fin': avenant['fin'] ?? jour,
    'etat': assEtatMereTransmise,
    'propose': false,
    'emisePar': validePar,
  });
}

/// Le montant CORRIGÉ d'une facture mensuelle : ce qu'elle réclame, plus l'écart signé de ses avenants VALIDÉS (non archivés).
num assMontantCorrigeMere(_F mere, Iterable<_F> facturesMere) =>
    _n(mere['montantReclame']) + assAvenantsDe(mere['id'], facturesMere).where((a) => !_archive(a) && !assEstBrouillonMere(a)).fold<num>(0, (s, a) => s + _n(a['ecart']));
