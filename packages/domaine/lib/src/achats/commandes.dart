/// BONS DE COMMANDE (m7-commandes) — RG-04 : toute commande de stock gros est validée par la Directrice Administrative AVANT transmission.
///
/// Rejoué sur `test/vecteurs/achats-commandes.json` (écran réel piloté dans Chrome).
///
/// Écarts de la maquette portés fidèlement et signalés (E72) : le geste « Valider (DA) » est offert à tout profil qui écrit dans M7 (le gestionnaire
/// de stock compris) et le validateur était TOUJOURS une personne écrite en dur (désormais le poste « Directrice administrative ») ; surtout, choisir le statut « Validée », « Transmise », « Livrée » ou « Soldée »
/// dans le formulaire pose d'office la validation de la DAF — RG-04 est donc contournable par qui peut modifier une commande.
library;

import 'nombres.dart';
import 'besoins.dart';
import '../numerotation/numerotation.dart';
import '../securite/libelles_roles.dart' show avecLibellesRoles, LibellesRoles, roleArbitreBesoins;

class StatutCommande {
  const StatutCommande(this.valeur, this._gabarit, this.ton);
  final String valeur;
  final String _gabarit;
  final String ton;

  /// Le libellé affiché : le rôle qui valide (`{role:da}`) se lit du réglage des libellés de rôle (point E, 09/12/2026), jamais écrit ici.
  String get libelle => avecLibellesRoles(_gabarit);
}

const statutsCommande = [
  StatutCommande('brouillon', 'Brouillon', 'neutral'),
  StatutCommande('attente_validation', 'En attente de validation {role:$roleArbitreBesoins}', 'warning'),
  StatutCommande('validee', 'Validée', 'info'),
  StatutCommande('transmise', 'Transmise au fournisseur', 'navy'),
  // Livraison partielle et annulation (Direction, 06/12/2026) : une commande se livre en plusieurs bons ; une commande sans bon s'annule avec son motif.
  StatutCommande('partielle', 'Partiellement livrée', 'warning'),
  StatutCommande('livree', 'Livrée', 'success'),
  StatutCommande('soldee', 'Soldée', 'success'),
  StatutCommande('annulee', 'Annulée', 'danger'),
];

String libelleCommande(Object? s) => statutsCommande
    .firstWhere((x) => x.valeur == s,
        orElse: () => StatutCommande('$s', '$s', 'neutral'))
    .libelle;

String toneCommande(Object? s) => statutsCommande
    .where((x) => x.valeur == s)
    .map((x) => x.ton)
    .firstOrNull ??
    'neutral';

typedef _Commande = Map<String, Object?>;

num _n(Object? v) => nombreEntier(v);

List<_Commande> commandesEnAttente(Iterable<_Commande> actives) => [
      for (final c in actives)
        if (c['statutCommande'] == 'attente_validation') c
    ];

/// Les quatre indicateurs de l'écran.
({int enregistrees, int enAttente, num montant, int livrees}) indicateursCommandes(
        Iterable<_Commande> actives) =>
    (
      enregistrees: actives.length,
      enAttente: commandesEnAttente(actives).length,
      montant: actives.fold<num>(0, (a, c) => a + _n(c['montant'])),
      livrees: actives
          .where((c) => const ['livree', 'soldee'].contains(c['statutCommande']))
          .length,
    );

/// Le geste de la DAF (RG-04) : la commande devient « Validée » — elle peut alors être transmise.
_Commande validationCommande({required String jour, String validateur = directriceAdministrative}) => {
      'statutCommande': 'validee',
      'valideePar': validateur,
      'dateValidation': jour,
    };

/// Une ligne de commande : l'article, la quantité et le prix unitaire (la valeur est quantité × prix).
_Commande nouvelleLigneCommande(
    {required Map<String, Object?>? produit,
    required Object? quantite,
    required Object? prixUnitaire}) {
  final q = _n(quantite), pu = _n(prixUnitaire);
  if (produit == null || q <= 0) {
    throw const RefusAchat('Sélectionner un article et une quantité.');
  }
  return {
    'produitId': produit['id'],
    'produit': produit['designation'],
    'unite': produit['unite'],
    'quantite': q,
    'prixUnitaire': pu,
    'montant': q * pu,
  };
}

num montantCommande(Iterable<_Commande> lignes) =>
    lignes.fold<num>(0, (a, l) => a + _n(l['montant']));

/// Enregistre une commande (création ou modification) : ce que la modale de la maquette écrit.
/// [fournisseurs] = les fiches du référentiel (code, nom, délai) ; [commandes] = TOUTES les commandes (archivées comprises, pour la série).
/// Les statuts qui POSENT la validation (RG-04) quand la commande n'en porte pas encore : validée et tout ce qui suit.
const Set<String> statutsCommandeApresValidation = {'validee', 'transmise', 'livree', 'soldee'};

/// [peutValider] : le rôle détient-il le geste `achats_valider` ? `null` (les vecteurs de la maquette) : la règle de la maquette (E72, la validation posée d'office par le statut). `false` :
/// un statut de [statutsCommandeApresValidation] sur une commande non encore validée est REFUSÉ en le nommant (E3263) — RG-04 n'est plus contournable par le formulaire.
_Commande commandeEnregistree(
    {required _Commande saisie,
    required List<_Commande> lignes,
    _Commande? existante,
    required Iterable<_Commande> fournisseurs,
    required Iterable<_Commande> commandes,
    required String jour,
    String Function()? referenceSuivante,
    String validateur = directriceAdministrative,
    bool? peutValider}) {
  if (lignes.isEmpty) throw const RefusAchat('Ajouter au moins un article.');
  final dejaValideeAvant = existante != null && existante['valideePar'] != null && existante['valideePar'] != '';
  if (peutValider == false &&
      statutsCommandeApresValidation.contains(saisie['statutCommande']) &&
      saisie['statutCommande'] != existante?['statutCommande'] &&
      !dejaValideeAvant) {
    throw RefusAchat(
        'Le statut « ${libelleCommande(saisie['statutCommande'])} » suppose la validation de la commande, geste réservé « Valider les achats » (d’origine : ${LibellesRoles.libelle(roleArbitreBesoins)}) que ce rôle ne détient pas. Laisser la commande « ${libelleCommande('attente_validation')} ».');
  }
  final v = {...saisie};
  final four =
      fournisseurs.where((x) => x['code'] == v['fournisseur']).firstOrNull;
  v['fournisseurNom'] = four != null ? four['nom'] : v['fournisseur'];
  v['delaiLivraison'] = four?['delai'];
  v['lignes'] = lignes;
  v['montant'] = montantCommande(lignes);
  if (existante == null) {
    v['empreinte'] = commandeEmpreinte(fournisseur: v['fournisseur'], jour: v['date'] ?? jour, lignes: lignes);
    v['reference'] = referenceSuivante != null ? referenceSuivante() : numeroSuivant('achats.commandes', date: jour, existants: commandes);
  }
  // E72/E74 : le statut choisi pose la validation de la DAF d'office, sauf si un validateur est déjà connu.
  final dejaValidee = existante != null &&
      existante['valideePar'] != null &&
      existante['valideePar'] != '';
  final dejaPose = v['valideePar'];
  if (const ['validee', 'transmise', 'livree', 'soldee']
          .contains(v['statutCommande']) &&
      (dejaPose == null || dejaPose == '') &&
      !dejaValidee) {
    v['valideePar'] = validateur;
    v['dateValidation'] = jour;
  }
  return v;
}

/// Les commandes à réceptionner : validées ou transmises (jamais avant la validation de la DAF).
List<_Commande> commandesAReceptionner(Iterable<_Commande> actives) => [
      for (final c in actives)
        if (const ['validee', 'transmise', 'partielle'].contains(c['statutCommande'])) c
    ];

/// Les quatre indicateurs de l'écran des réceptions.
({int aReceptionner, int realisees, num valeurAttendue, int fournisseurs})
    indicateursReceptions(Iterable<_Commande> actives) {
  final a = commandesAReceptionner(actives);
  return (
    aReceptionner: a.length,
    realisees: actives
        .where((c) => const ['livree', 'soldee'].contains(c['statutCommande']))
        .length,
    valeurAttendue: a.fold<num>(0, (s, c) => s + _n(c['montant'])),
    fournisseurs: {for (final c in a) '${c['fournisseur']}'}.length,
  );
}

// --------------------------------------------------------------------------------------------------------------------------------------------
// LE RANG DÉFINITIF D'UNE COMMANDE (Direction, 23/11/2026, BB 1-3) : la MÈRE numérote aussi par le service
// --------------------------------------------------------------------------------------------------------------------------------------------

/// Une référence de commande PROVISOIRE (plage épuisée hors ligne) : la place du rang porte `PROV-…` (`BC-2026-PROV-K3F9`). Aucun numéro définitif ne lui ressemble.
/// Deux formes : l'ancienne (`BC-2026-PROV-K3F9`) et celle du fileul (Direction, 23/11/2026, BB 1-2) `BC-<année>-P<poste>-nnnn` (`BC-2026-PPF1-0001`). Une référence définitive (`BC-2026-0012`) n'a jamais de lettre à la place du rang.
final RegExp _reCommandeProvisoire = RegExp(r'^[A-Z]+-(\d{4})-(?:PROV-|P[A-Z0-9]+-\d{4,}$)');
bool commandeReferenceProvisoire(Object? reference) => _reCommandeProvisoire.hasMatch('${reference ?? ''}');

/// L'année d'une référence provisoire (celle de la PIÈCE, jamais celle de la synchronisation) ; `null` si la référence n'est pas provisoire.
int? commandeAnneeProvisoire(Object? reference) {
  final m = _reCommandeProvisoire.firstMatch('${reference ?? ''}');
  return m == null ? null : int.parse(m.group(1)!);
}

/// La référence PROVISOIRE d'une commande créée sur le fileul [poste] (`BC-<année>-P<poste>-nnnn`) : l'année est celle de la DATE de la commande, le rang suit les provisoires de CE poste déjà écrites
/// (archivées comprises). Le fileul n'attribue que cela ; la mère donne le rang définitif (BB 1-3), le poste le garde à l'écran et à l'impression tant que la mère est coupée.
String commandeReferenceProvisoirePoste({required Object? date, required String poste, required Iterable<Map<String, Object?>> commandes}) {
  final cle = poste.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
  final k = cle.isEmpty ? 'X' : cle;
  final an = anneeDePiece(date) ?? DateTime.now().year;
  var max = 0;
  for (final c in commandes) {
    final m = RegExp('^[A-Z]+-$an-P$k-(\\d+)\$').firstMatch('${c['reference'] ?? ''}');
    if (m != null) {
      final n = int.parse(m.group(1)!);
      if (n > max) max = n;
    }
  }
  return Numerotation.serie('achats.commandes', date: date).formater(an: an, rang: 'P$k-${(max + 1).toString().padLeft(4, '0')}');
}

/// La référence telle qu'on la LIT à l'écran et à l'impression : une référence provisoire se dit « provisoire » (le rang définitif vient de la mère).
String commandeReferenceAffichee(Object? reference) => commandeReferenceProvisoire(reference) ? '$reference (provisoire)' : '${reference ?? ''}';

// --------------------------------------------------------------------------------------------------------------------------------------------
// L'IDENTITÉ PAR LE CONTENU (Direction, 23/11/2026, BB 1-2) : fournisseur, jour, lignes
// --------------------------------------------------------------------------------------------------------------------------------------------

/// L'empreinte d'une commande : le fournisseur, le jour et les lignes (article, quantité, prix unitaire ; un même article au même prix compte une fois, quantités additionnées ; l'ordre des lignes est sans effet).
/// Deux commandes de même empreinte sont UNE commande.
String commandeEmpreinte({required Object? fournisseur, required Object? jour, required Iterable<Map<String, Object?>> lignes}) {
  final cumul = <String, num>{};
  for (final l in lignes) {
    final cle = '${l['produitId'] ?? l['produit'] ?? ''}~${_n(l['prixUnitaire'])}';
    cumul[cle] = (cumul[cle] ?? 0) + _n(l['quantite']);
  }
  final cles = cumul.keys.toList()..sort();
  return '${fournisseur ?? ''}|${'${jour ?? ''}'.length >= 10 ? '${jour}'.substring(0, 10) : jour ?? ''}|${[for (final k in cles) '$k~${cumul[k]}'].join(';')}';
}

/// L'identifiant de fiche déduit de l'empreinte (`COM` + 16 chiffres hexadécimaux) : deux postes qui écrivent la même commande écrivent la même fiche.
String commandeIdContenu(String empreinte) {
  var h1 = 0x811c9dc5, h2 = 0x01000193 ^ 0x5bd1e995;
  for (final u in empreinte.codeUnits) {
    h1 = ((h1 ^ u) * 0x01000193) & 0xFFFFFFFF;
    h2 = ((h2 ^ u) * 0x85ebca6b) & 0xFFFFFFFF;
    h2 = (h2 ^ (h2 >> 13)) & 0xFFFFFFFF;
  }
  String x(int v) => v.toRadixString(16).padLeft(8, '0').toUpperCase();
  return 'COM${x(h1)}${x(h2)}';
}

/// Cet identifiant de fiche est-il déduit du contenu ? (`COM` + 16 chiffres hexadécimaux) : il est le MÊME sur tous les postes, le pont ne le préfixe pas de l'étiquette du poste.
bool commandeIdEstContenu(Object? id) => RegExp(r'^COM[0-9A-F]{16}$').hasMatch('${id ?? ''}');

/// La commande déjà écrite de même empreinte (non archivée), s'il y en a une : la création n'en fait pas une seconde, elle se fusionne avec elle.
Map<String, Object?>? commandeDeMemeContenu(Iterable<Map<String, Object?>> commandes, String empreinte) {
  for (final c in commandes) {
    if (c['statut'] != 'archive' && c['empreinte'] == empreinte) return c;
  }
  return null;
}

/// Le plus petit rang que la mère peut donner à une commande de l'année [annee] : le plus grand rang DÉFINITIF déjà écrit dans la série `achats.commandes` + 1. Le rang réellement donné est le plus
/// grand de celui-ci et du compteur du carnet `commandes` de la mère (jamais un rang d'une plage déjà allouée à un poste) : le rang définitif est UNIQUE PAR CONSTRUCTION, aucun marquage de doublon.
int commandeRangMinimalDefinitif(int annee, Iterable<Object?> references, {Object? date}) =>
    rangMaximal('achats.commandes', date: date ?? '$annee', annee: annee, existants: [
      for (final r in references)
        if (!commandeReferenceProvisoire(r)) r
    ]) +
    1;

/// La référence DÉFINITIVE de rang [rang] pour une commande de l'année [annee] (format de la version de la série en vigueur à [date]).
String commandeReferenceDefinitive(int annee, int rang, {Object? date}) => numeroFormate('achats.commandes', date: date ?? '$annee', annee: annee, rang: rang);
