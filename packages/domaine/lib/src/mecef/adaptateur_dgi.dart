/// MECeF : CONTRAT de l'adaptateur de certification (statut, ouverture, finalisation, annulation, avoir, compteurs), son implémentation SIMULÉE et le squelette
/// de l'adaptateur e-MCF (API REST publique de la DGI du Bénin), DÉSACTIVÉ par défaut.
///
/// Sources (consultées le 24/11/2026) : spécification Swagger officielle de la DGI `https://developper.impots.bj/sygmef-emcf/swagger/v1/swagger.json` et son SDK
/// `https://developper.impots.bj/sygmef-emcf/authorized/Sdk.html` (voir `docs/guides/MECEF-ELTRADE-CC300-RECHERCHES-24-11.md`). Les noms de champs et les
/// énumérations viennent de là ; rien d'autre n'est affirmé. La spécification ne définit NI liste de codes d'erreur, NI champs obligatoires, NI format du champ
/// `counters`, NI adresse de l'environnement de test : ces points restent « à valider » et le code ne les devine pas (le champ `counters` reste du texte brut).
///
/// Le boîtier physique ELTRADE CC300 n'a AUCUN protocole officiel public : aucun adaptateur de boîtier n'est écrit ici.
///
/// Pur Dart : aucune dépendance réseau ; l'adaptateur REST reçoit un transport injecté. Ne nomme ni IFU, ni jeton, ni adresse de clinique : tout vient des réglages.
/// Aucun numéro fiscal n'est jamais fabriqué : l'adaptateur simulé le marque `simulation` et préfixe ses valeurs de [mecefPrefixeSimulation].
///
/// Nom : l'interface historique `AdaptateurMecef` (mode.dart, méthode `emettre`) reste celle de l'orchestration du poste ; ce contrat plus complet s'appelle
/// [AdaptateurMecefDgi] et la remplacera à l'étape 3 du plan.
library;

import 'montants.dart' show RefusMecef;
import 'referentiel_emcf.dart';

// Les énumérations du protocole (types de facture, groupes de taxe et d'AIB, modes de paiement) ne sont PLUS des constantes : elles se lisent du référentiel e-MCF en base
// (`referentiel_emcf.dart`), injecté dans les adaptateurs (Direction, 24/11/2026).

/// Préfixe de toute valeur produite par l'adaptateur simulé.
const String mecefPrefixeSimulation = 'SIMULATION-';

/// Codes des refus nommés de l'adaptateur.
const String mecefCodeDesactive = 'MECEF_ADAPTATEUR_DESACTIVE';
const String mecefCodeJoignable = 'MECEF_NON_JOIGNABLE';
const String mecefCodeJeton = 'MECEF_JETON_REFUSE';
const String mecefCodeRefusDgi = 'MECEF_REFUS_DGI';
const String mecefCodeReponse = 'MECEF_REPONSE_ILLISIBLE';
const String mecefCodeDemande = 'MECEF_DEMANDE_INVALIDE';

/// Un refus nommé de l'adaptateur (code, motif, geste), porté par une exception pour traverser les appels asynchrones.
class ErreurMecef implements Exception {
  const ErreurMecef(this.refus, {this.codeDgi, this.descriptionDgi});
  final RefusMecef refus;

  /// Le `errorCode` / `errorDesc` rendus tels quels par la DGI (jamais interprétés : la spécification n'en donne pas la liste).
  final String? codeDgi;
  final String? descriptionDgi;
  @override
  String toString() => '${refus.code} : ${refus.motif}';
}

class LigneFacture {
  const LigneFacture({required this.nom, required this.prix, required this.quantite, required this.groupeTaxe, this.code});
  final String nom;

  /// Prix unitaire ENTIER, TTC (`price` int64 de la DGI).
  final int prix;
  final double quantite;
  final String groupeTaxe;
  final String? code;

  Map<String, Object?> toJson() => {
        if (code != null) 'code': code,
        'name': nom,
        'price': prix,
        'quantity': quantite,
        'taxGroup': groupeTaxe,
      };
}

class PaiementFacture {
  const PaiementFacture(this.mode, this.montant);
  final String mode;
  final int montant;
  Map<String, Object?> toJson() => {'name': mode, 'amount': montant};
}

/// La demande d'une facture normalisée. [ifuEmetteur] est l'IFU du contribuable, lu des réglages : il n'est jamais fabriqué ici.
class DemandeFacture {
  const DemandeFacture({
    required this.ifuEmetteur,
    required this.type,
    required this.lignes,
    required this.paiements,
    required this.operateur,
    this.operateurId,
    this.groupeAib,
    this.ifuClient,
    this.nomClient,
    this.reference,
  });
  final String ifuEmetteur;
  final String type;
  final List<LigneFacture> lignes;
  final List<PaiementFacture> paiements;
  final String operateur;
  final String? operateurId;
  final String? groupeAib;
  final String? ifuClient;
  final String? nomClient;

  /// L'uid de la facture d'origine, exigé pour un avoir.
  final String? reference;

  /// Le refus nommé de la demande selon le référentiel e-MCF [ref], ou `null` si elle est recevable (contrôles locaux seuls : la DGI reste juge).
  RefusMecef? refusLocalSelon(ReferentielEmcf ref) {
    RefusMecef r(String motif, String geste) => RefusMecef(mecefCodeDemande, motif, geste);
    if (ifuEmetteur.trim().isEmpty) return r('IFU de l’émetteur absent.', 'Renseigner l’IFU dans les paramètres fiscaux.');
    final rt = ref.refuserType(type);
    if (rt != null) return rt;
    if (lignes.isEmpty) return r('Une facture doit contenir au moins une ligne.', 'Ajouter une ligne.');
    for (final l in lignes) {
      final rg = ref.refuserGroupeTaxe(l.groupeTaxe);
      if (rg != null) return rg;
      if (l.prix < 0 || !(l.quantite > 0)) return r('Ligne « ${l.nom} » : prix négatif ou quantité nulle.', 'Corriger la ligne.');
    }
    if (groupeAib != null) {
      final ra = ref.refuserGroupeAib(groupeAib!);
      if (ra != null) return ra;
    }
    for (final p in paiements) {
      final rm = ref.refuserMode(p.mode);
      if (rm != null) return rm;
    }
    if (ref.estAvoir(type) && (reference == null || reference!.trim().isEmpty)) {
      return r('Un avoir exige la référence de la facture d’origine.', 'Indiquer l’uid de la facture d’origine.');
    }
    return null;
  }

  /// Le corps de `POST /api/invoice` (`InvoiceRequestDataDto`).
  Map<String, Object?> toJson() => {
        'ifu': ifuEmetteur,
        if (groupeAib != null) 'aib': groupeAib,
        'type': type,
        'items': [for (final l in lignes) l.toJson()],
        'client': {
          if (ifuClient != null) 'ifu': ifuClient,
          if (nomClient != null) 'name': nomClient,
        },
        'operator': {if (operateurId != null) 'id': operateurId, 'name': operateur},
        'payment': [for (final p in paiements) p.toJson()],
        if (reference != null) 'reference': reference,
      };
}

/// La réponse de `GET /api/info/status` et `GET /api/invoice`.
class StatutMecef {
  const StatutMecef({
    required this.actif,
    required this.simulation,
    this.version,
    this.nim,
    this.ifu,
    this.demandesEnAttente = 0,
    this.heureServeur,
    this.jetonValideJusqu,
  });
  final bool actif;
  final bool simulation;
  final String? version;
  final String? nim;
  final String? ifu;

  /// `pendingRequestsCount` : les factures ouvertes non finalisées (la DGI en limite le nombre, code « 1 » rapporté par un client tiers, à valider).
  final int demandesEnAttente;
  final String? heureServeur;
  final String? jetonValideJusqu;
}

/// La réponse de `POST /api/invoice` (`InvoiceResponseDto`) : l'uid à finaliser et les totaux calculés par la DGI.
class FactureOuverte {
  const FactureOuverte({required this.uid, required this.total, required this.simulation, this.totauxBruts = const {}});
  final String uid;
  final int total;
  final bool simulation;

  /// Les totaux par groupe (`ta`, `tb`, `taa`, `hab`, `vab`, `aib`, `ts`...), rendus tels quels.
  final Map<String, int> totauxBruts;
}

/// Les éléments de sécurité (`SecurityElementsDto`) : ce qui fait la facture normalisée, imprimé sur la pièce.
class ElementsSecurite {
  const ElementsSecurite({
    required this.codeMecefDgi,
    required this.qrCode,
    required this.nim,
    required this.dateHeure,
    required this.compteursBruts,
    required this.simulation,
  });
  final String codeMecefDgi;
  final String qrCode;
  final String nim;
  final String dateHeure;

  /// Le champ `counters` en texte brut : son format n'est pas spécifié, il n'est pas décomposé (à valider).
  final String compteursBruts;
  final bool simulation;
}

class CompteursMecef {
  const CompteursMecef({required this.nim, required this.demandesEnAttente, required this.simulation, this.compteursBruts});
  final String? nim;
  final int demandesEnAttente;
  final String? compteursBruts;
  final bool simulation;
}

/// LE CONTRAT. Toute méthode peut lever [ErreurMecef] (refus nommé).
abstract class AdaptateurMecefDgi {
  /// Vrai quand les valeurs rendues sont de DÉMONSTRATION : elles ne se présentent jamais comme fiscales.
  bool get simulation;
  Future<StatutMecef> statut();
  Future<FactureOuverte> ouvrirFacture(DemandeFacture demande);
  Future<ElementsSecurite> finaliser(String uid);
  Future<ElementsSecurite> annuler(String uid);

  /// Ouvre un avoir (FA ou EA) : la demande porte la [DemandeFacture.reference] ; à finaliser ensuite comme une facture.
  Future<FactureOuverte> avoir(DemandeFacture demande);
  Future<CompteursMecef> lireCompteurs();
}

const ErreurMecef _avoirParAvoir = ErreurMecef(RefusMecef(mecefCodeDemande, 'Un avoir s’ouvre par avoir().', 'Appeler avoir() pour FA ou EA.'));
const ErreurMecef _avoirTypeFaux = ErreurMecef(RefusMecef(mecefCodeDemande, 'avoir() exige le type FA ou EA.', 'Choisir FA ou EA.'));
const ErreurMecef _factureInconnue = ErreurMecef(RefusMecef(mecefCodeRefusDgi, 'Facture introuvable, déjà finalisée ou annulée.', 'Rouvrir la facture.'));

/// L'adaptateur SIMULÉ des essais : déterministe, sans réseau, ses valeurs portent [mecefPrefixeSimulation].
class AdaptateurMecefSimule implements AdaptateurMecefDgi {
  AdaptateurMecefSimule({required this.referentiel, this.nim = '${mecefPrefixeSimulation}NIM'});

  /// Le référentiel e-MCF en vigueur, lu de la base et injecté.
  final ReferentielEmcf referentiel;
  final String nim;
  final Map<String, _Ouverte> _ouvertes = {};
  int _suite = 0;

  @override
  bool get simulation => true;

  int get _enAttente => _ouvertes.values.where((o) => o.etat == 'ouverte').length;

  @override
  Future<StatutMecef> statut() async =>
      StatutMecef(actif: true, simulation: true, nim: nim, version: '${mecefPrefixeSimulation}1', demandesEnAttente: _enAttente);

  @override
  Future<FactureOuverte> ouvrirFacture(DemandeFacture demande) async {
    final refus = demande.refusLocalSelon(referentiel);
    if (refus != null) throw ErreurMecef(refus);
    if (referentiel.estAvoir(demande.type)) throw _avoirParAvoir;
    return _ouvrir(demande);
  }

  @override
  Future<FactureOuverte> avoir(DemandeFacture demande) async {
    final refus = demande.refusLocalSelon(referentiel);
    if (refus != null) throw ErreurMecef(refus);
    if (!referentiel.estAvoir(demande.type)) throw _avoirTypeFaux;
    final origine = _ouvertes[demande.reference];
    if (origine == null || origine.etat != 'finalisee') {
      throw const ErreurMecef(RefusMecef(mecefCodeRefusDgi, 'Facture d’origine inconnue ou non finalisée.', 'Finaliser la facture d’origine avant l’avoir.'));
    }
    return _ouvrir(demande);
  }

  FactureOuverte _ouvrir(DemandeFacture d) {
    final uid = '$mecefPrefixeSimulation${(++_suite).toString().padLeft(6, '0')}';
    final total = d.lignes.fold<int>(0, (s, l) => s + (l.prix * l.quantite).round());
    _ouvertes[uid] = _Ouverte();
    return FactureOuverte(uid: uid, total: total, simulation: true);
  }

  @override
  Future<ElementsSecurite> finaliser(String uid) async {
    final o = _ouvertes[uid];
    if (o == null || o.etat != 'ouverte') throw _factureInconnue;
    o.etat = 'finalisee';
    return _elements(uid);
  }

  @override
  Future<ElementsSecurite> annuler(String uid) async {
    final o = _ouvertes[uid];
    if (o == null || o.etat != 'ouverte') throw _factureInconnue;
    o.etat = 'annulee';
    return _elements(uid);
  }

  ElementsSecurite _elements(String uid) => ElementsSecurite(
      codeMecefDgi: '$uid-CODE',
      qrCode: '${mecefPrefixeSimulation}QR:$uid',
      nim: nim,
      dateHeure: '${mecefPrefixeSimulation}DATE',
      compteursBruts: '${mecefPrefixeSimulation}COMPTEURS',
      simulation: true);

  @override
  Future<CompteursMecef> lireCompteurs() async =>
      CompteursMecef(nim: nim, demandesEnAttente: _enAttente, compteursBruts: '${mecefPrefixeSimulation}COMPTEURS', simulation: true);
}

class _Ouverte {
  String etat = 'ouverte';
}

/// Une réponse HTTP minimale (le transport réel est du ressort de l'application).
class ReponseHttpMecef {
  const ReponseHttpMecef(this.statut, this.corps);
  final int statut;
  final Object? corps;
}

/// Le transport injecté : méthode, chemin relatif (ex. `/api/invoice`), corps JSON éventuel. Il lève toute exception réseau.
typedef TransportMecef = Future<ReponseHttpMecef> Function(String methode, String chemin, Object? corps);

/// SQUELETTE de l'adaptateur e-MCF (API REST de la DGI). DÉSACTIVÉ par défaut ([actif] faux) : tant que le réglage de clinique ne l'active pas, chaque appel
/// refuse en nommant, sans appeler le transport. Le jeton Bearer, l'adresse (test ou production) et l'IFU sont des RÉGLAGES, jamais des constantes ici.
/// Non vérifié contre le service de la DGI (aucun accès de test obtenu au 24/11/2026) : il n'a servi qu'à des vecteurs tirés de la spécification.
class AdaptateurMecefEmcfRest implements AdaptateurMecefDgi {
  AdaptateurMecefEmcfRest({required this.transport, required this.referentiel, this.actif = false});
  final TransportMecef transport;

  /// Le référentiel e-MCF en vigueur, lu de la base et injecté.
  final ReferentielEmcf referentiel;
  final bool actif;

  @override
  bool get simulation => false;

  Future<Map<String, Object?>> _appel(String methode, String chemin, [Object? corps]) async {
    final c = await _transmettre(methode, chemin, corps);
    if (c is! Map) {
      throw const ErreurMecef(RefusMecef(mecefCodeReponse, 'Réponse inattendue de la DGI (forme illisible).', 'Réessayer ; si cela persiste, joindre la DGI.'));
    }
    final j = Map<String, Object?>.from(c);
    final code = j['errorCode'];
    if (code != null && '$code'.isNotEmpty) {
      final desc = '${j['errorDesc'] ?? ''}';
      throw ErreurMecef(RefusMecef(mecefCodeRefusDgi, 'La DGI refuse : $code${desc.isEmpty ? '' : ' ($desc)'}', 'Corriger selon le message de la DGI.'),
          codeDgi: '$code', descriptionDgi: desc);
    }
    return j;
  }

  /// L'appel au transport : désactivé, injoignable, jeton refusé et statut inattendu se nomment ; rend le corps (objet ou liste).
  Future<Object> _transmettre(String methode, String chemin, [Object? corps]) async {
    if (!actif) {
      throw const ErreurMecef(RefusMecef(mecefCodeDesactive, 'L’adaptateur e-MCF est désactivé (réglage de clinique).',
          'Activer l’adaptateur après avoir obtenu le jeton et l’accès de test de la DGI. La vente reste en attente de certification.'));
    }
    final ReponseHttpMecef r;
    try {
      r = await transport(methode, chemin, corps);
    } catch (e) {
      throw ErreurMecef(RefusMecef(mecefCodeJoignable, 'Le serveur e-MCF est injoignable ($e).', 'Vérifier la connexion ; la vente reste en attente et se retransmettra.'));
    }
    if (r.statut == 401 || r.statut == 403) {
      throw const ErreurMecef(RefusMecef(mecefCodeJeton, 'Le jeton de la DGI est refusé.', 'Renouveler le jeton dans les paramètres fiscaux.'));
    }
    final c = r.corps;
    if (r.statut != 200 || c == null) {
      throw ErreurMecef(RefusMecef(mecefCodeReponse, 'Réponse inattendue de la DGI (HTTP ${r.statut}).', 'Réessayer ; si cela persiste, joindre la DGI.'));
    }
    return c;
  }

  /// MISE À JOUR du référentiel e-MCF depuis les points d'accès `taxGroups`, `invoiceTypes` et `paymentTypes` : rend la version PROPOSÉE à la date [dateEffet] (à écrire par la mère dans la
  /// collection `referentielsEmcf`, à valider). Fonction du contrat, NON BRANCHÉE tant que le jeton de la DGI n'est pas fourni : désactivée, elle refuse en nommant (`MECEF_ADAPTATEUR_DESACTIVE`).
  /// La forme exacte des réponses n'est pas fixée par la spécification : une réponse illisible ou vide refuse (`MECEF_REPONSE_ILLISIBLE`) et rien n'est écrit.
  Future<ReferentielEmcf> lireReferentiel({required String dateEffet}) async {
    final taxes = await _transmettre('GET', '/api/info/taxGroups');
    final types = await _transmettre('GET', '/api/info/invoiceTypes');
    final modes = await _transmettre('GET', '/api/info/paymentTypes');
    final r = ReferentielEmcf.depuisReponsesApi(taxGroups: taxes, invoiceTypes: types, paymentTypes: modes, dateEffet: dateEffet, base: referentiel);
    if (r == null) {
      throw const ErreurMecef(RefusMecef(mecefCodeReponse, 'Le référentiel rendu par la DGI est illisible ou vide.', 'Ne rien écrire ; réessayer ou joindre la DGI.'));
    }
    return r;
  }

  StatutMecef _statut(Map<String, Object?> j) => StatutMecef(
      actif: j['status'] == true,
      simulation: false,
      version: j['version'] as String?,
      nim: j['nim'] as String?,
      ifu: j['ifu'] as String?,
      demandesEnAttente: (j['pendingRequestsCount'] as num?)?.toInt() ?? 0,
      heureServeur: j['serverDateTime'] as String?,
      jetonValideJusqu: j['tokenValid'] as String?);

  @override
  Future<StatutMecef> statut() async => _statut(await _appel('GET', '/api/info/status'));

  @override
  Future<FactureOuverte> ouvrirFacture(DemandeFacture demande) async {
    final refus = demande.refusLocalSelon(referentiel);
    if (refus != null) throw ErreurMecef(refus);
    if (referentiel.estAvoir(demande.type)) throw _avoirParAvoir;
    return _ouverte(await _appel('POST', '/api/invoice', demande.toJson()));
  }

  @override
  Future<FactureOuverte> avoir(DemandeFacture demande) async {
    final refus = demande.refusLocalSelon(referentiel);
    if (refus != null) throw ErreurMecef(refus);
    if (!referentiel.estAvoir(demande.type)) throw _avoirTypeFaux;
    return _ouverte(await _appel('POST', '/api/invoice', demande.toJson()));
  }

  FactureOuverte _ouverte(Map<String, Object?> j) {
    final uid = j['uid'];
    if (uid is! String || uid.isEmpty) {
      throw const ErreurMecef(RefusMecef(mecefCodeReponse, 'La DGI n’a pas rendu d’uid.', 'Réessayer.'));
    }
    final totaux = <String, int>{
      for (final e in j.entries)
        if (e.value is num && e.key != 'total') e.key: (e.value as num).toInt()
    };
    return FactureOuverte(uid: uid, total: (j['total'] as num?)?.toInt() ?? 0, simulation: false, totauxBruts: totaux);
  }

  ElementsSecurite _elements(Map<String, Object?> j) {
    String? t(String k) {
      final v = j[k];
      return v is String && v.isNotEmpty ? v : null;
    }

    final code = t('codeMECeFDGI'), qr = t('qrCode'), nim = t('nim');
    if (code == null || qr == null || nim == null) {
      throw const ErreurMecef(RefusMecef(mecefCodeReponse, 'Éléments de sécurité incomplets (code, QR ou NIM absent).', 'Ne pas imprimer ; réessayer la finalisation.'));
    }
    return ElementsSecurite(codeMecefDgi: code, qrCode: qr, nim: nim, dateHeure: t('dateTime') ?? '', compteursBruts: t('counters') ?? '', simulation: false);
  }

  String _uid(String uid) {
    if (uid.trim().isEmpty) {
      throw const ErreurMecef(RefusMecef(mecefCodeDemande, 'uid invalide.', 'Fournir l’uid rendu par l’ouverture.'));
    }
    return Uri.encodeComponent(uid);
  }

  @override
  Future<ElementsSecurite> finaliser(String uid) async => _elements(await _appel('PUT', '/api/invoice/${_uid(uid)}/confirm'));

  @override
  Future<ElementsSecurite> annuler(String uid) async => _elements(await _appel('PUT', '/api/invoice/${_uid(uid)}/cancel'));

  @override
  Future<CompteursMecef> lireCompteurs() async {
    final s = _statut(await _appel('GET', '/api/invoice'));
    return CompteursMecef(nim: s.nim, demandesEnAttente: s.demandesEnAttente, simulation: false);
  }
}
