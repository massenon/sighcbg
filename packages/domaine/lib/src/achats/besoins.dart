/// BONS D'EXPRESSION DE BESOINS (m7-besoins) — port des règles de `prototype_html/assets/js/modules/m7-achats.js`.
///
/// Quatre vues sur UNE collection (mes demandes, arbitrage de la DAF, besoins validés pour l'achat, tous les bons) ; une arbitrage à trois réponses dont
/// deux EXIGENT leur motif ; une validation qui informe DEUX postes (le comptable, le gestionnaire de stock) par une notification de poste ;
/// `rejete`, `complement` et `distribue` sont des ISSUES, pas des étapes ; la quantité accordée n'est pas la quantité demandée.
///
/// Rejoué sur `test/vecteurs/achats-besoins.json`, engendré en pilotant l'écran réel dans Chrome (`prototype_html/build/vecteurs-achats.js`).
///
/// Écarts de la maquette (voir `docs/architecture/ECARTS-MAQUETTE.md`, E70–E77) :
///   · E70 ✅ la référence venait d'un compteur de page : elle se lit désormais sur les bons existants ;
///   · E71 ✅ un bon saisi par un agent qui ne pilote pas le circuit était enregistré SANS étape (aucune vue ne le montrait) : il part SOUMIS ;
///   · E74 ✅ modifier un bon déjà validé écrasait le validateur ; E75 ✅ modifier un bon le RENUMÉROTAIT ;
///   · E73 porté fidèlement : qui pilote le circuit peut poser l'étape « Validation DA » ou « Quantité accordée » à la saisie, et la DAF est alors portée
///     validatrice sans avoir arbitré ;
///   · E77 ✅ corrigé : le validateur est le POSTE « Directrice administrative », jamais un nom de personne écrit en dur ; l'agent réel est porté par `valideeParAgent`.
library;

import '../parametres/listes_reference.dart' show ListesReference;
import '../organisation/services_clinique.dart' show ServicesClinique;
import '../format/format_fr.dart';
import '../droits/gestes_reserves.dart' show DroitsGestes, gesteReserve, gestesOrigine, gesteAchatsRegistre, gesteValiderAchats;
import 'nombres.dart';
import '../notifications/routage_notifications.dart' show DestinataireNotif, destinatairesBesoinAccordeDe, destinatairesBesoinAccordeSemence;
import '../numerotation/numerotation.dart';
import '../securite/libelles_roles.dart' show avecLibellesRoles, LibellesRoles, roleArbitreBesoins;

/// Un refus NOMMÉ : le motif est le texte affiché à l'agent, rien n'a été écrit.
class RefusAchat implements Exception {
  const RefusAchat(this.motif);
  final String motif;
  @override
  String toString() => motif;
}

/// Le POSTE qui valide (jamais une personne : le nom de l'agent qui a réellement validé est porté par `valideeParAgent`, lu de la session).
const directriceAdministrative = 'Directrice administrative';

class EtatBesoin {
  const EtatBesoin(this.id, this._gabarit, this.ton);
  final String id;
  final String _gabarit;

  /// Le libellé affiché : un rôle cité (`{role:da}`) se lit du réglage des libellés de rôle (point E, 09/12/2026), jamais écrit ici.
  String get libelle => avecLibellesRoles(_gabarit);

  /// Ton de la maquette (`neutral`, `info`, `warning`, `navy`, `success`, `danger`).
  final String ton;
}

/// Le chemin : brouillon → soumis → contrôle stock → validation DA → accordé → préparation → livré → clôturé.
const etapesBesoin = [
  EtatBesoin('brouillon', 'Brouillon', 'neutral'),
  EtatBesoin('soumis', 'Soumis', 'info'),
  EtatBesoin('controle_stock', 'Contrôle stock', 'info'),
  // « Validation <libellé du rôle qui arbitre> » (Direction, 25/11/2026, images 187 et 188 ; libellé réglable, point E du 09/12/2026) ; l'identifiant technique `validation_da` ne change pas.
  EtatBesoin('validation_da', 'Validation {role:$roleArbitreBesoins}', 'warning'),
  EtatBesoin('accorde', 'Quantité accordée', 'navy'),
  EtatBesoin('prepare', 'Préparation', 'navy'),
  EtatBesoin('livre', 'Livré', 'success'),
  EtatBesoin('cloture', 'Clôturé', 'neutral'),
];

/// Les issues : elles sortent du circuit, le ruban ne les affiche pas. Un bon rejeté n'est PAS archivé (le service lit le motif).
const issuesBesoin = [
  EtatBesoin('rejete', 'Rejeté', 'danger'),
  EtatBesoin('complement', 'Complément demandé', 'warning'),
  EtatBesoin('distribue', 'Distribué au service', 'success'),
];

EtatBesoin etatBesoin(Object? id) => [...etapesBesoin, ...issuesBesoin]
    .firstWhere((e) => e.id == id,
        orElse: () => EtatBesoin('$id', '$id', 'neutral'));

/// Les services demandeurs d'un besoin : LES services de la clinique (organisation + spécialités), jamais une liste propre aux achats.
List<String> get servicesDemandeurs => ServicesClinique.libelles();

/// Les familles nommées par la Direction ; un besoin qui n'entre dans aucune se dit « Autre » et se décrit.
List<String> get categoriesBesoin => ListesReference.valeurs('listes.m7.categoriesBesoin');


/// Qui voit les besoins validés et le registre complet (achat et logistique) D'ORIGINE : DÉRIVÉ du geste réservé `achats_registre` (affichage) ; la décision ([estAchat])
/// lit la matrice en force.
Set<String> get rolesAchat => {...?gesteReserve(gesteAchatsRegistre)?.rolesDefaut};

/// Qui arbitre (valider, rejeter, demander un complément) et valide une commande (RG-04) : le GESTE RÉSERVÉ `achats_valider` de la fiche RBAC (Direction de Baguidi du 16/11/2026, qui remplace
/// le réglage `achats.rolesValidateurs` de la v20). Origine : la Directrice Administrative seule ; la Direction l'étend ou le retire par rôle, décision tracée. Aucune liste de rôles ici :
/// l'appelant passe la MATRICE en force ([gestes], `DroitsGestes` lu des fiches `rbac`, rôle archivé et module fermé compris).
bool estArbitre(String role, DroitsGestes gestes) => gestes.peut(role, gesteValiderAchats);
bool estAchat(String role, {DroitsGestes? gestes}) => (gestes ?? gestesOrigine()).peut(role, gesteAchatsRegistre);

/// Le formulaire s'adapte à qui l'ouvre : seul celui qui tient le circuit (droit d'écrire ET poste d'achat) choisit l'étape. Un agent qui exprime un
/// besoin ne se place pas lui-même en « validation DA ».
bool pilotageCircuit({required String role, required bool droitEditer, DroitsGestes? gestes}) =>
    droitEditer && estAchat(role, gestes: gestes);

/// L'étape proposée à l'ouverture du formulaire de création.
String etapeParDefaut({required bool pilote}) => pilote ? 'brouillon' : 'soumis';

// ---------------------------------------------------------------------------------------------------------------------------------------
// LES QUATRE VUES D'UNE COLLECTION — des filtres, jamais des collections.
// ---------------------------------------------------------------------------------------------------------------------------------------

typedef _Bon = Map<String, Object?>;

/// « Mes demandes » : ce que CE poste a exprimé (le bon porte le demandeur par son nom).
List<_Bon> bonsMiens(Iterable<_Bon> actifs, String moi) =>
    [for (final b in actifs) if (b['demandeur'] == moi) b];

/// À arbitrer : soumis, au contrôle du stock, ou en validation DA.
List<_Bon> bonsAArbitrer(Iterable<_Bon> actifs) => [
      for (final b in actifs)
        if (const ['soumis', 'controle_stock', 'validation_da']
            .contains(b['etape']))
          b
    ];

/// Besoins validés pour l'achat : accordés, en préparation ou livrés.
List<_Bon> bonsPourAchat(Iterable<_Bon> actifs) => [
      for (final b in actifs)
        if (const ['accorde', 'prepare', 'livre'].contains(b['etape'])) b
    ];

int bonsLivres(Iterable<_Bon> actifs) =>
    actifs.where((b) => const ['livre', 'cloture'].contains(b['etape'])).length;

/// Les onglets offerts à un profil, dans l'ordre : chaque vue est gardée par CE QU'ELLE PERMET, non par un module.
/// `droitVoir` : le droit de lecture du profil sur l'écran.
/// `gestes` : la matrice des gestes réservés en force (la vue d'arbitrage suit le geste `achats_valider`).
List<String> vuesOffertes({required String role, required bool droitVoir, required DroitsGestes gestes}) => [
      'miennes',
      if (estArbitre(role, gestes)) 'arbitrage',
      if (estAchat(role, gestes: gestes)) 'achats',
      if (droitVoir && estAchat(role, gestes: gestes)) 'tous',
    ];

/// Étapes du ruban du circuit avec leur compte.
List<(EtatBesoin, int)> compteCircuit(Iterable<_Bon> actifs) => [
      for (final e in etapesBesoin)
        (e, actifs.where((b) => b['etape'] == e.id).length)
    ];

num _n(Object? v) => nombreEntier(v);

List<_Bon> _lignes(_Bon b) => [
      for (final l in (b['lignes'] as List? ?? const []))
        (l as Map).cast<String, Object?>()
    ];

/// Somme des quantités demandées.
num quantiteDemandeeTotale(_Bon b) =>
    _lignes(b).fold<num>(0, (a, l) => a + _n(l['quantiteDemandee']));

/// Somme des quantités ACCORDÉES, comptée sur les seules lignes déjà accordées (une ligne non arbitrée ne vaut pas zéro).
num quantiteAccordeeTotale(_Bon b) => _lignes(b)
    .where((l) => l['quantiteAccordee'] != null)
    .fold<num>(0, (a, l) => a + _n(l['quantiteAccordee']));

/// Total estimé d'un jeu de lignes : quantité demandée × prix d'achat.
num montantEstimeLignes(Iterable<_Bon> lignes) => lignes.fold<num>(
    0, (a, l) => a + _n(l['quantiteDemandee']) * _n(l['prixAchat']));

/// La ligne d'un bon : un article du référentiel, une quantité demandée, une quantité accordée facultative.
/// Refus nommés : article ou quantité manquants ; accordée supérieure à la demandée.
_Bon nouvelleLigneBesoin(
    {required _Bon? produit, required Object? demandee, Object? accordee}) {
  final d = _n(demandee);
  if (produit == null || d <= 0) {
    throw const RefusAchat('Sélectionner un article et une quantité.');
  }
  final vide = accordee == null || '$accordee'.isEmpty;
  final a = vide ? null : _n(accordee);
  if (a != null && a > d) {
    throw const RefusAchat(
        'La quantité accordée ne peut excéder la quantité demandée.');
  }
  return {
    'produitId': produit['id'],
    'produit': produit['designation'],
    'unite': produit['unite'],
    'quantiteDemandee': d,
    'quantiteAccordee': a,
    'quantiteLivree': null,
    'prixAchat': produit['prixAchat'],
  };
}

/// Le plus grand rang déjà écrit pour ce préfixe, plus un, lu sur les fiches EXISTANTES (archivées comprises : un numéro ne se réutilise pas).
/// Équivalent de `C.referenceSuivante` (E70/E8).
String referenceAchatSuivante(
    String prefixe, int largeur, Iterable<Map<String, Object?>> fiches) {
  var max = 0;
  for (final f in fiches) {
    final r = '${f['reference'] ?? ''}';
    if (r.startsWith(prefixe)) {
      final k = _entierJs(r.substring(prefixe.length));
      if (k > max) max = k;
    }
  }
  return '$prefixe${(max + 1).toString().padLeft(largeur, '0')}';
}

/// `parseInt(s, 10) || 0` : les chiffres de tête, sinon 0.
int _entierJs(String s) {
  final m = RegExp(r'^\s*[+-]?\d+').firstMatch(s);
  return m == null ? 0 : (int.tryParse(m.group(0)!.trim()) ?? 0);
}

/// Enregistre un bon (création ou modification) : ce que la modale de la maquette écrit.
/// [saisie] = valeurs du formulaire ; [existant] = le bon modifié (`null` en création) ; [bons] = TOUS les bons (archivés compris, pour la série).
/// Renvoie la fiche à insérer (création) ou le correctif à appliquer (modification).
/// Les étapes qui SUPPOSENT l'arbitrage (accordé et ce qui le suit). Un rôle sans le geste `achats_valider` ne les pose pas lui-même au formulaire (E3263) : sinon la Directrice
/// Administrative serait portée validatrice d'un bon qu'elle n'a jamais arbitré (E73 de la maquette).
const Set<String> etapesBesoinApresArbitrage = {'accorde', 'prepare', 'livre', 'cloture'};

/// Le bon porte-t-il déjà un validateur ?
bool bonDejaValide(_Bon? b) => b != null && b['valideePar'] != null && b['valideePar'] != '';

/// [peutValider] : le rôle détient-il le geste `achats_valider` ? `null` (les vecteurs de la maquette) : la règle de la maquette, la DAF est portée validatrice d'office (E73). `false` :
/// une étape de [etapesBesoinApresArbitrage] est REFUSÉE en le nommant (sauf bon déjà validé ou étape inchangée), et « Validation DA » ne porte plus personne validateur.
_Bon bonEnregistre(
    {required _Bon saisie,
    required List<_Bon> lignes,
    _Bon? existant,
    required Iterable<_Bon> bons,
    String Function()? referenceSuivante,
    String? jour,
    String validateur = directriceAdministrative,
    bool? peutValider}) {
  if (lignes.isEmpty) throw const RefusAchat('Ajouter au moins un article.');
  if (peutValider == false &&
      etapesBesoinApresArbitrage.contains(saisie['etape']) &&
      saisie['etape'] != existant?['etape'] &&
      !bonDejaValide(existant)) {
    throw RefusAchat(
        'L’étape « ${etatBesoin(saisie['etape']).libelle} » suppose l’arbitrage du bon, geste réservé « Valider les achats » (d’origine : ${LibellesRoles.libelle(roleArbitreBesoins)}) que ce rôle ne détient pas. Laisser le bon en « ${etatBesoin('validation_da').libelle} » : il s’arbitre depuis la vue d’arbitrage.');
  }
  final v = {...saisie};
  v['lignes'] = lignes;
  // E71 : le champ « étape » n'est pas offert à qui ne pilote pas le circuit — le bon part SOUMIS.
  if (existant == null && (v['etape'] == null || v['etape'] == '')) {
    v['etape'] = 'soumis';
  }
  v['montantEstime'] = montantEstimeLignes(lignes);
  // E75 : la référence est posée à la création, jamais à la modification.
  if (existant == null) {
    // 16/11/2026 : un poste rattaché prend son numéro dans SA PLAGE (deux fileuls hors ligne ne produisent plus le même BEB) ; sans plage, la règle historique (plus grand rang + 1).
    v['reference'] = referenceSuivante != null ? referenceSuivante() : numeroSuivant('achats.besoins', date: jour, existants: bons);
  }
  // E74 : un validateur déjà connu n'est jamais écrasé. E73/E77 : sinon la DAF est portée validatrice.
  const validantes = ['validation_da', 'accorde', 'prepare', 'livre', 'cloture'];
  final deja = v['valideePar'];
  if (validantes.contains(v['etape']) &&
      peutValider != false &&
      (deja == null || deja == '') &&
      !(existant != null && existant['valideePar'] != null && existant['valideePar'] != '')) {
    v['valideePar'] = validateur;
  }
  return v;
}

// ---------------------------------------------------------------------------------------------------------------------------------------
// L'ARBITRAGE DE LA DAF
// ---------------------------------------------------------------------------------------------------------------------------------------

enum Arbitrage { valider, rejeter, complement }

class ArbitrageEnregistre {
  const ArbitrageEnregistre(
      {required this.patch,
      required this.notifications,
      required this.message,
      required this.type});

  /// Ce qu'il faut écrire sur le bon.
  final _Bon patch;

  /// Les notifications de poste à insérer (vide sauf validation) : le comptable ET le gestionnaire de stock.
  final List<_Bon> notifications;

  /// Le message affiché à l'agent, et son ton (`success` | `warning`).
  final String message;
  final String type;
}

/// Trois réponses ; rejeter et demander un complément EXIGENT leur motif (un refus sans motif se représente à l'identique).
/// [maintenant] : instant du geste (ISO 8601) ; [utilisateur] : l'agent qui arbitre.
ArbitrageEnregistre arbitrerBon(
    {required _Bon bon,
    required Arbitrage quoi,
    String motif = '',
    required String utilisateur,
    required String maintenant,
    List<DestinataireNotif>? destinataires}) {
  final m = motif.trim();
  if (quoi != Arbitrage.valider && m.isEmpty) {
    throw const RefusAchat('Le motif est obligatoire.');
  }
  final etape = switch (quoi) {
    Arbitrage.valider => 'accorde',
    Arbitrage.rejeter => 'rejete',
    Arbitrage.complement => 'complement',
  };
  final patch = <String, Object?>{
    'etape': etape,
    'arbitreLe': maintenant,
    'arbitrePar': utilisateur,
    'motifArbitrage': m.isEmpty ? null : m,
    'valideePar': quoi == Arbitrage.valider ? utilisateur : null,
  };
  final ref = '${bon['reference']}';
  if (quoi != Arbitrage.valider) {
    return ArbitrageEnregistre(
        patch: patch,
        notifications: const [],
        message: 'Besoin $ref — ${etatBesoin(etape).libelle.toLowerCase()}.',
        type: 'warning');
  }
  final detail =
      '${bon['service']} — ${nombre(_lignes(bon).length)} article(s), ${money(bon['montantEstime'], avecDevise: false)}${m.isEmpty ? '' : ' · $m'}';
  final defaut = destinatairesBesoinAccordeDe(destinatairesBesoinAccordeSemence);
  final postes = destinataires ?? defaut;
  final identiquesAuDefaut = postes.length == defaut.length && [for (var i = 0; i < postes.length; i++) postes[i] == defaut[i]].every((x) => x);
  return ArbitrageEnregistre(
      patch: patch,
      notifications: [
        // Les postes informés viennent du RÉGLAGE de clinique `notifications.destinatairesBesoinAccorde` (le poste appelant le lit) ; sans réglage, la valeur d'attente.
        for (final d in postes)
          {
            'type': 'besoin_accorde',
            'poste': d.poste,
            'libelle': 'Besoin accordé — $ref',
            'detail': d.mention.isEmpty ? detail : '$detail · ${d.mention}',
            'reference': ref,
            'priorite': 'important',
          }
      ],
      // Le message d'attente nomme le comptable et le stock ; une clinique qui a réglé d'autres postes lit la liste réellement informée, jamais un message qui mentirait.
      message: identiquesAuDefaut
          ? 'Besoin $ref accordé — le comptable et le gestionnaire de stock sont informés.'
          : 'Besoin $ref accordé — ${postes.isEmpty ? 'aucun poste n’est informé' : 'poste(s) informé(s) : ${[for (final d in postes) d.poste].join(', ')}'}.',
      type: 'success');
}

/// Le besoin accordé passe en PRÉPARATION (puis l'écran des commandes : RG-04 veut la validation de la DAF sur la commande elle-même).
_Bon versCommandeBesoin(
        {required String utilisateur, required String maintenant}) =>
    {'etape': 'prepare', 'prepareLe': maintenant, 'preparePar': utilisateur};

/// Le message affiché après une distribution.
String messageDistribution(Map<String, Object?> bon) =>
    'Besoin ${bon['reference']} distribué à ${bon['service']}.';

/// Le service a reçu les articles : le bon sort du circuit d'achat.
_Bon distribuerBesoin(
        {required String utilisateur, required String maintenant}) =>
    {'etape': 'distribue', 'distribueLe': maintenant, 'distribuePar': utilisateur};
