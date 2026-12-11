/// LA PRISE EN CHARGE DU PERSONNEL (Direction, 06/12/2026) : les soins du personnel de la clinique sont GRATUITS.
///
///  * La part prise en charge (`partPersonnel` des lignes et de l'en-tête d'une pièce, posée par la consultation, l'imagerie, le patient externe, les pièces du dossier et la
///    valorisation) N'EST PAS IMPUTÉE EN COMPTABILITÉ : ni chiffre d'affaires, ni créance, ni charge, ni écriture. L'écriture d'encaissement ne porte que ce qui est encaissé
///    (trésorerie) et la part de l'assureur (créance) ; le produit est leur somme, jamais la valeur au tarif de ce qui a été servi au personnel. Une pièce mixte n'écrit donc que
///    sa part encaissée ; une pièce entièrement prise en charge n'écrit RIEN.
///  * Le chiffre d'affaires d'une pièce est son montant IMPUTÉ ([montantImputeDeLaPiece]) : le total moins la part du personnel. Tous les états de recettes le lisent ici.
///  * Un avoir ne contre-passe que ce qui a été imputé ([refusAvoirPartPersonnel]) : la part du personnel n'a ni produit à diminuer ni crédit à rendre.
///  * Elle reste TRAÇABLE : [lignesPrisesEnChargePersonnel] liste, par période, par agent, par service et par type de prestation, ce qui a été servi gratuitement, avec sa
///    VALEUR AU TARIF (celle que la ligne porte). Une ligne servie dont le prix n'est pas encore valorisé figure sans valeur (« non calculable » n'est pas zéro).
///
/// Vecteurs : `test/vecteurs/prise_en_charge_personnel.json`.
library;

import '../format/format_fr.dart' show money;
import '../format/js.dart';
import '../stock/points.dart' show groupePrestation;

double _n(Object? v) => nombreOuZero(v).toDouble();

bool _vrai(Object? v) => !(v == null || v == false || v == '' || (v is num && (v == 0 || v.isNaN)));

/// Le code du refus d'un avoir qui toucherait la part prise en charge du personnel.
const String codeAvoirPartPersonnel = 'AVOIR_PART_PERSONNEL';

/// L'identifiant et le libellé du type de prestation d'une ligne sans secteur reconnu.
const String typePrestationAutre = 'autre';
const String libelleTypePrestationAutre = 'Autres prestations';

/// Le libellé d'un agent sans service renseigné à sa fiche.
const String libelleServiceNonRenseigne = 'Service non renseigné';

Iterable<Map<String, Object?>> _lignes(Map<String, Object?> piece) sync* {
  final ls = piece['lignes'];
  if (ls is! List) return;
  for (final l in ls) {
    if (l is Map) yield l.cast<String, Object?>();
  }
}

/// La part prise en charge du personnel sur une pièce : la somme de ses lignes (elles font foi) ; sans ligne détaillée, l'en-tête. Jamais négative.
double partPersonnelDeLaPiece(Map<String, Object?> piece) {
  var somme = 0.0, detail = false;
  for (final l in _lignes(piece)) {
    if (l['partPersonnel'] is num) {
      detail = true;
      somme += _n(l['partPersonnel']);
    }
  }
  final p = detail ? somme : _n(piece['partPersonnel']);
  return p > 0 ? p : 0;
}

/// Le montant IMPUTÉ d'une pièce (son chiffre d'affaires) : le total de la pièce moins la part prise en charge du personnel. Une pièce sans part du personnel garde son total,
/// au franc près (un avoir, de total négatif, aussi).
double montantImputeDeLaPiece(Map<String, Object?> piece) => _n(piece['montantTTC']) - partPersonnelDeLaPiece(piece);

/// Le chiffre d'affaires d'un jeu de pièces : la somme des montants imputés.
double chiffreAffairesImpute(Iterable<Map<String, Object?>> pieces) => pieces.fold(0.0, (a, f) => a + montantImputeDeLaPiece(f));

/// Le champ calculé que [avecMontantImpute] pose sur chaque pièce.
const String champMontantImpute = 'montantImpute';

/// Les pièces, chacune avec son montant imputé sous [champMontantImpute] : pour les agrégats qui somment un champ nommé (par mois, par axe). Rien n'est écrit en base.
List<Map<String, Object?>> avecMontantImpute(Iterable<Map<String, Object?>> pieces) => [
      for (final f in pieces) {...f, champMontantImpute: montantImputeDeLaPiece(f)}
    ];

/// Le motif du refus d'un avoir de [montantCumule] (cet avoir plus ceux déjà émis) sur [facture], quand il dépasserait la part IMPUTÉE de la pièce ; `null` quand l'avoir tient
/// dans ce qui a été imputé, ou que la pièce ne porte aucune part du personnel (la règle générale du plafond s'applique alors).
String? refusAvoirPartPersonnel(Map<String, Object?> facture, double montantCumule) {
  final pers = partPersonnelDeLaPiece(facture);
  if (!(pers > 0)) return null;
  final impute = montantImputeDeLaPiece(facture);
  if (montantCumule <= impute) return null;
  final numero = '${facture['numero'] ?? facture['id']}';
  if (!(impute > 0)) {
    return 'La facture $numero est une prise en charge du personnel (${money(pers)} au tarif) : rien n’a été encaissé ni écrit en comptabilité, il n’y a rien à contre-passer. '
        'Elle reste lisible à l’état « Prises en charge du personnel ».';
  }
  return 'Le cumul des avoirs (${money(montantCumule)}) dépasserait la part imputée de la facture $numero (${money(impute)}) : la part prise en charge du personnel '
      '(${money(pers)}) n’est pas en comptabilité et ne se contre-passe pas. Limiter l’avoir aux lignes à la charge du patient ou de l’assureur.';
}

String _jour(Object? date) {
  final s = '${date ?? ''}';
  return s.length >= 10 ? s.substring(0, 10) : s;
}

String _nomAgent(Map<String, Object?>? agent, Map<String, Object?> piece) {
  if (agent != null) {
    if (_vrai(agent['nomComplet'])) return '${agent['nomComplet']}';
    final n = '${agent['nom'] ?? ''} ${agent['prenom'] ?? ''}'.trim();
    if (n.isNotEmpty) return n;
  }
  return _vrai(piece['patient']) ? '${piece['patient']}' : '—';
}

/// LES LIGNES DE L'ÉTAT « Prises en charge du personnel » : une par ligne de pièce servie gratuitement à un agent, la plus récente d'abord.
///
/// Sont lues les pièces de vente non archivées (ni pro-forma, ni avoir) ; une ligne y entre quand elle porte une part du personnel, ou quand la pièce est une prise en charge du
/// personnel et que la ligne attend son prix (`valeur` vaut alors `null` et `aValoriser` est vrai). Filtres, tous facultatifs : [du] et [au] (jours `AAAA-MM-JJ`, bornes
/// comprises), [agent] (identifiant de la fiche du personnel), [service] (celui de la fiche de l'agent), [type] (identifiant du type de prestation).
///
/// Chaque ligne : `id`, `date` (jour), `factureId`, `numero`, `personnelId`, `agent`, `matricule`, `service`, `type`, `typeLibelle`, `designation`, `quantite`, `valeur`
/// (la part du personnel, au tarif de la ligne), `aValoriser`.
List<Map<String, Object?>> lignesPrisesEnChargePersonnel(
  Iterable<Map<String, Object?>> factures, {
  Iterable<Map<String, Object?>> personnel = const [],
  String du = '',
  String au = '',
  String agent = '',
  String service = '',
  String type = '',
}) {
  final fiches = {for (final p in personnel) '${p['id']}': p};
  final out = <Map<String, Object?>>[];
  for (final f in factures) {
    if (f['statut'] == 'archive' || f['proforma'] == true || f['type'] == 'Avoir') continue;
    final jour = _jour(f['date']);
    if (du.isNotEmpty && jour.compareTo(du) < 0) continue;
    if (au.isNotEmpty && jour.compareTo(au) > 0) continue;
    final pieceAgent = f['priseEnChargePersonnel'] == true;
    final pid = _vrai(f['personnelId']) ? '${f['personnelId']}' : '';
    if (agent.isNotEmpty && pid != agent) continue;
    final fiche = fiches[pid];
    final svc = fiche != null && _vrai(fiche['service']) ? '${fiche['service']}' : '';
    if (service.isNotEmpty && svc != service) continue;
    for (final l in _lignes(f)) {
      final part = _n(l['partPersonnel']);
      final attente = pieceAgent && l['prixAValoriser'] == true;
      if (!(part > 0) && !attente) continue;
      final g = groupePrestation(l['categorie'], l);
      final t = g?.id ?? typePrestationAutre;
      if (type.isNotEmpty && t != type) continue;
      out.add({
        'id': '${f['id'] ?? f['numero']}:${l['id']}',
        'date': jour,
        'factureId': f['id'],
        'numero': f['numero'],
        'personnelId': pid.isEmpty ? null : pid,
        'agent': _nomAgent(fiche, f),
        'matricule': fiche?['matricule'],
        'service': svc.isEmpty ? libelleServiceNonRenseigne : svc,
        'type': t,
        'typeLibelle': g?.label ?? libelleTypePrestationAutre,
        'designation': l['designation'],
        'quantite': l['quantite'] ?? 1,
        'valeur': part > 0 ? part : null,
        'aValoriser': !(part > 0),
      });
    }
  }
  out.sort((a, b) {
    final d = '${b['date']}'.compareTo('${a['date']}');
    return d != 0 ? d : '${a['id']}'.compareTo('${b['id']}');
  });
  return out;
}

/// Un regroupement de l'état : la clé, son libellé, le nombre de lignes et la valeur au tarif (les lignes sans prix n'y ajoutent rien et se comptent dans [aValoriser]).
class GroupePecPersonnel {
  const GroupePecPersonnel(this.cle, this.libelle, this.lignes, this.valeur, this.aValoriser);
  final String cle;
  final String libelle;
  final int lignes;
  final double valeur;
  final int aValoriser;

  Map<String, Object?> versJson() => {'cle': cle, 'libelle': libelle, 'lignes': lignes, 'valeur': valeur, 'aValoriser': aValoriser};
}

/// Les axes de regroupement de l'état : (champ de la clé, champ du libellé).
const Map<String, (String, String)> axesPecPersonnel = {
  'agent': ('personnelId', 'agent'),
  'service': ('service', 'service'),
  'type': ('type', 'typeLibelle'),
};

/// Les lignes de l'état regroupées selon [axe] (`agent`, `service` ou `type`), de la plus forte valeur à la plus faible, puis par libellé.
List<GroupePecPersonnel> groupesPecPersonnel(Iterable<Map<String, Object?>> lignes, String axe) {
  final champs = axesPecPersonnel[axe] ?? axesPecPersonnel['agent']!;
  final ordre = <String>[];
  final lib = <String, String>{}, nb = <String, int>{}, att = <String, int>{};
  final val = <String, double>{};
  for (final l in lignes) {
    final k = '${l[champs.$1] ?? l[champs.$2] ?? ''}';
    if (!lib.containsKey(k)) {
      ordre.add(k);
      lib[k] = '${l[champs.$2] ?? '—'}';
    }
    nb[k] = (nb[k] ?? 0) + 1;
    val[k] = (val[k] ?? 0) + _n(l['valeur']);
    if (l['aValoriser'] == true) att[k] = (att[k] ?? 0) + 1;
  }
  final g = [for (final k in ordre) GroupePecPersonnel(k, lib[k]!, nb[k]!, val[k]!, att[k] ?? 0)];
  g.sort((a, b) {
    final v = b.valeur.compareTo(a.valeur);
    return v != 0 ? v : a.libelle.compareTo(b.libelle);
  });
  return g;
}

/// Les totaux de l'état : lignes, pièces, agents, valeur au tarif, lignes en attente de prix.
class TotauxPecPersonnel {
  const TotauxPecPersonnel(this.lignes, this.pieces, this.agents, this.valeur, this.aValoriser);
  final int lignes;
  final int pieces;
  final int agents;
  final double valeur;
  final int aValoriser;

  Map<String, Object?> versJson() => {'lignes': lignes, 'pieces': pieces, 'agents': agents, 'valeur': valeur, 'aValoriser': aValoriser};
}

TotauxPecPersonnel totauxPecPersonnel(Iterable<Map<String, Object?>> lignes) {
  final l = lignes.toList();
  return TotauxPecPersonnel(
    l.length,
    {for (final x in l) '${x['factureId'] ?? x['numero']}'}.length,
    {for (final x in l) '${x['personnelId'] ?? x['agent']}'}.length,
    l.fold(0.0, (a, x) => a + _n(x['valeur'])),
    l.where((x) => x['aValoriser'] == true).length,
  );
}
