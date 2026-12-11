/// e-MECeF : le PROTOCOLE DOCUMENTÉ de l'API e-MCF de la DGI du Bénin, aligné sur la documentation officielle remise par l'utilisateur le 10/12/2026 :
///  - [API] « Spécification de l'API pour l'e-MCF », version 1.0 (DGI, 15/01/2021), 24 pages ;
///  - [OAS] la spécification OpenAPI 3.0.1 « e-MCF » version 1.0 (serveur `/sygmef-emcf`) ;
///  - [SDK] la page publique `https://developper.impots.bj/sygmef-emcf/authorized/Sdk.html` (lue le 10/12/2026).
///
/// Ce que ce fichier porte : la liste des erreurs de l'annexe [API p. 24], l'EXPIRATION d'une demande non finalisée [API p. 5], le CONTRÔLE des totaux rendus avant la
/// confirmation [API p. 5], la RÉFÉRENCE d'une facture d'avoir (24 caractères du code MECeF/DGI) [API p. 9, manuel p. 9], le résumé des points d'accès d'information
/// [API p. 19-23] et le test de CONNEXION (statut, puis informations ; aucune facture n'est envoyée).
///
/// Ce qu'il ne porte PAS : aucune adresse, aucun jeton, aucun IFU, aucun taux (les taux des groupes se LISENT de `taxGroups`) ; le délai d'expiration et le délai de réponse
/// sont des RÉGLAGES datés de la clinique (graine « à valider » dans `parametres/definitions.dart`). Pur Dart, sans réseau : le transport est injecté.
library;

import 'adaptateur_dgi.dart';
import 'emecef_config.dart';
import 'montants.dart' show RefusMecef;

/// Les réglages de délai (famille `mecef`). Leurs défauts ne vivent qu'ici et dans leur définition.
const String mecefCleEmecefDelaiConfirmation = 'mecef.emecef.delaiConfirmationSecondes';
const String mecefCleEmecefDelaiReponse = 'mecef.emecef.delaiReponseSecondes';

/// [API p. 5] : « Si le SFE n'envoie pas de demande de finalisation, l'e-MCF marquera la demande de facture comme expirée après 2 minutes. » Graine du réglage, à valider.
const int mecefDelaiConfirmationDefautSecondes = 120;

/// Le délai d'attente d'une réponse HTTP : AUCUN document ne le fixe ; valeur d'attente du poste (graine du réglage, à valider).
const int mecefDelaiReponseDefautSecondes = 30;

/// [API p. 5] : « L'e-MCF peut avoir un maximum de 10 demandes de factures dans l'état en attente. » Information seulement : le poste ne la contrôle pas lui-même, la DGI
/// répond alors l'erreur « 1 ».
const int mecefMaximumDemandesEnAttenteDocumente = 10;

/// Une erreur DOCUMENTÉE de l'API e-MCF (annexe « Liste d'erreurs », [API p. 24]).
class ErreurEmcfDocumentee {
  const ErreurEmcfDocumentee(this.code, this.description, {this.reessayable = false, this.demandePerdue = false, this.fileSaturee = false});

  /// Le `errorCode` rendu par la DGI (texte).
  final String code;

  /// Le `errorDesc` documenté, recopié de l'annexe.
  final String description;

  /// Vrai quand la même demande peut aboutir plus tard sans rien corriger (file pleine, référence à revalider, erreur de traitement).
  final bool reessayable;

  /// Vrai quand la demande OUVERTE n'existe plus chez la DGI (expirée, déjà finalisée ou annulée) : la reprise doit ROUVRIR une demande, jamais reconfirmer l'ancienne.
  final bool demandePerdue;

  /// Vrai quand la FILE des demandes en attente de l'e-MCF est pleine ([API p. 5] : 10 au plus). L'e-MCF étant COMMUN à toutes les caisses (10/12/2026), plusieurs caisses
  /// peuvent la remplir : la pièce reste « en attente » (pas « rejetée ») et se retransmet quand les demandes ouvertes ont été confirmées ou ont expiré.
  final bool fileSaturee;
}

/// L'annexe [API p. 24], recopiée telle quelle (les codes 2 et 13 à 19 n'y figurent pas).
const List<ErreurEmcfDocumentee> mecefErreursEmcf = [
  ErreurEmcfDocumentee('1', 'Le nombre maximum de factures en attente est dépassé', reessayable: true, fileSaturee: true),
  ErreurEmcfDocumentee('3', 'Type de facture n’est pas valide'),
  ErreurEmcfDocumentee('4', 'La référence de la facture originale est manquante'),
  ErreurEmcfDocumentee('5', 'La référence de la facture originale ne comporte pas 24 caractères'),
  ErreurEmcfDocumentee('6', 'La valeur de l’AIB n’est pas valide'),
  ErreurEmcfDocumentee('7', 'Le type de paiement n’est pas valide'),
  ErreurEmcfDocumentee('8', 'La facture doit contenir les articles'),
  ErreurEmcfDocumentee('9', 'Le groupe de taxation au niveau des articles n’est pas valide'),
  ErreurEmcfDocumentee('10', 'La référence de la facture originale ne peut pas être validée, veuillez réessayer plus tard', reessayable: true),
  ErreurEmcfDocumentee('11', 'La référence de la facture originale n’est pas valide (la facture originale est introuvable)'),
  ErreurEmcfDocumentee('12', 'La référence de la facture originale n’est pas valide (le montant sur la facture d’avoir dépasse le montant de la facture originale)'),
  ErreurEmcfDocumentee('20', 'La facture n’existe pas ou elle est déjà finalisée / annulée', demandePerdue: true),
  ErreurEmcfDocumentee('99', 'Erreur lors du traitement de la demande', reessayable: true),
];

/// L'erreur documentée de [code] (espaces retirés), `null` pour un code que l'annexe ne liste pas.
ErreurEmcfDocumentee? mecefErreurEmcf(Object? code) {
  final c = '${code ?? ''}'.trim();
  for (final e in mecefErreursEmcf) {
    if (e.code == c) return e;
  }
  return null;
}

/// Le refus nommé d'une réponse portant `errorCode` / `errorDesc` : toujours `MECEF_REFUS_DGI` (la DGI a répondu), le motif reprend le code et la description rendue
/// (à défaut celle de l'annexe), le geste dit quoi faire selon l'annexe. Rien n'est inventé pour un code non documenté.
RefusMecef mecefRefusErreurDgi(Object? code, Object? description) {
  final c = '${code ?? ''}'.trim();
  final rendue = '${description ?? ''}'.trim();
  final doc = mecefErreurEmcf(c);
  final desc = rendue.isNotEmpty ? rendue : (doc?.description ?? '');
  final geste = doc == null
      ? 'Code non documenté par la DGI : corriger selon son message, ou la joindre.'
      : doc.demandePerdue
          ? 'La demande ouverte n’existe plus chez la DGI (expirée, finalisée ou annulée) : « Retransmettre » en ouvre une nouvelle.'
          : doc.reessayable
              ? 'Réessayer plus tard (« Retransmettre ») : la vente reste une pro-forma.'
              : 'Corriger la pièce ou le référentiel e-MCF, puis « Retransmettre ».';
  return RefusMecef(mecefCodeRefusDgi, 'La DGI refuse : $c${desc.isEmpty ? '' : ' ($desc)'}', geste);
}

/// La demande ouverte le [ouverteLe] (ISO 8601) a-t-elle EXPIRÉ chez la DGI à [maintenant] ([API p. 5] : non finalisée après le délai réglé) ? Une date absente ou illisible
/// n'est pas présumée expirée : la confirmation est tentée, et la DGI répond « 20 » si la demande n'existe plus.
bool mecefDemandeOuverteExpiree({required Object? ouverteLe, required DateTime maintenant, required int delaiSecondes}) {
  final t = DateTime.tryParse('${ouverteLe ?? ''}'.trim());
  if (t == null || delaiSecondes <= 0) return false;
  return maintenant.difference(t).inMilliseconds >= delaiSecondes * 1000;
}

/// UNE DEMANDE OUVERTE PAR UN AUTRE POSTE (10/12/2026 : un seul e-MCF pour la clinique, chaque caisse transmet elle-même) : [fiche] `posteDemandeMecef` n'est pas [poste]. Ce poste ne
/// la confirme PAS (l'autre caisse peut être en train de le faire : deux confirmations, ou une confirmation suivie d'une réouverture, normaliseraient deux fois la même pièce) ; tant
/// qu'elle n'a pas expiré, il refuse en le nommant ([mecefCodeDemandeAutrePosteEnCours]) ; une fois expirée chez la DGI ([mecefDemandeOuverteExpiree]), il en ouvre une nouvelle.
/// Une demande sans poste noté (pièce antérieure) est réputée de ce poste.
bool mecefDemandeOuverteDUnAutrePoste(Map<String, Object?> fiche, String poste) {
  final de = '${fiche['posteDemandeMecef'] ?? ''}'.trim();
  return '${fiche['uidMecef'] ?? ''}'.isNotEmpty && fiche['etapeMecef'] == 'ouverte' && de.isNotEmpty && de != poste.trim();
}

/// Le refus nommé d'une pièce dont la demande ouverte par une autre caisse n'a pas encore expiré.
const String mecefCodeDemandeAutrePosteEnCours = 'MECEF_DEMANDE_AUTRE_POSTE_EN_COURS';

/// Le refus nommé d'une référence d'avoir qui ne compte pas 24 caractères sans tirets ([API p. 9]).
const String mecefCodeReferenceAvoirInvalide = 'MECEF_REFERENCE_AVOIR_INVALIDE';

/// Le refus nommé quand les totaux rendus par la DGI ne sont pas ceux de la pièce.
const String mecefCodeTotauxDivergents = 'MECEF_TOTAUX_DIVERGENTS';

/// LE CONTRÔLE DES TOTAUX avant la confirmation ([API p. 5] : « Le SFE doit vérifier les totaux retournés par l'API avec son propre calcul afin de s'assurer qu'il n'y a pas eu
/// d'erreur dans la préparation des données ») : pour chaque groupe de taxe X des lignes envoyées, le montant total rendu `taX` (s'il est rendu) vaut la somme prix × quantité de
/// ses lignes ; l'AIB rendu est nul quand aucun groupe d'AIB n'est demandé ; la taxe spécifique rendue est nulle (la pièce n'en envoie jamais) ; le `total` rendu vaut la somme des
/// lignes plus l'AIB rendu. L'arrondi de la DGI n'étant pas documenté, un écart d'au plus un demi-franc par ligne est admis. `null` : rien à redire.
RefusMecef? mecefControlerTotaux(DemandeFacture demande, FactureOuverte ouverte) {
  final parGroupe = <String, double>{};
  final lignesParGroupe = <String, int>{};
  var somme = 0.0;
  for (final l in demande.lignes) {
    final g = l.groupeTaxe.trim().toLowerCase();
    final m = l.prix * l.quantite;
    parGroupe[g] = (parGroupe[g] ?? 0) + m;
    lignesParGroupe[g] = (lignesParGroupe[g] ?? 0) + 1;
    somme += m;
  }
  final ecarts = <String>[];
  bool hors(num rendu, double attendu, int lignes) => (rendu - attendu).abs() > 0.5 * (lignes < 1 ? 1 : lignes) + 1e-9;
  for (final e in parGroupe.entries) {
    final rendu = ouverte.totauxBruts['ta${e.key}'];
    if (rendu != null && hors(rendu, e.value, lignesParGroupe[e.key]!)) ecarts.add('groupe ${e.key.toUpperCase()} : rendu $rendu, attendu ${e.value.round()}');
  }
  final aib = ouverte.totauxBruts['aib'] ?? 0;
  if (demande.groupeAib == null && aib != 0) ecarts.add('AIB rendu $aib sans groupe d’AIB demandé');
  final ts = ouverte.totauxBruts['ts'] ?? 0;
  if (ts != 0) ecarts.add('taxe spécifique rendue $ts, aucune envoyée');
  if (ouverte.totalRendu && hors(ouverte.total, somme + aib + ts, demande.lignes.length)) ecarts.add('total : rendu ${ouverte.total}, attendu ${(somme + aib + ts).round()}');
  if (ecarts.isEmpty) return null;
  return RefusMecef(mecefCodeTotauxDivergents, 'Les totaux calculés par la DGI ne sont pas ceux de la pièce (${ecarts.join(' ; ')}) : la demande est annulée, jamais confirmée.',
      'Vérifier les lignes et le groupe de taxe de la pièce, puis « Retransmettre ».');
}

/// [API p. 9] et [manuel p. 9] : la référence d'une facture d'avoir est le code MECeF/DGI de la facture d'origine, sur 24 caractères (le code rendu par la confirmation en compte
/// 29 avec ses tirets, [API p. 14-15]).
const int mecefLongueurReferenceAvoir = 24;

/// La référence d'avoir tirée du code MECeF/DGI rendu ([codeMecefDgi], tirets et espaces retirés), `null` quand elle ne compte pas [mecefLongueurReferenceAvoir] caractères.
String? mecefReferenceAvoirEmcf(Object? codeMecefDgi) {
  final r = '${codeMecefDgi ?? ''}'.replaceAll(RegExp(r'[\s-]'), '');
  return r.length == mecefLongueurReferenceAvoir ? r : null;
}

/// Ce que les points d'accès d'INFORMATION rendent ([API p. 21-23]) : les valeurs des groupes de taxe et d'AIB (`taxGroups`, en %), les types de facture, les types de paiement.
class InformationsEmcf {
  const InformationsEmcf({required this.groupes, required this.groupesAib, required this.typesFacture, required this.typesPaiement});

  /// Groupe de taxe (lettre majuscule) → valeur rendue (en %).
  final Map<String, num> groupes;

  /// Groupe d'AIB (lettre majuscule, depuis `aibA`, `aibB`) → valeur rendue (en %).
  final Map<String, num> groupesAib;
  final List<String> typesFacture;
  final List<String> typesPaiement;

  /// Lit les trois réponses ; `null` quand l'une est illisible ou vide (rien n'est deviné).
  static InformationsEmcf? lire({required Object? taxGroups, required Object? invoiceTypes, required Object? paymentTypes}) {
    if (taxGroups is! Map) return null;
    final groupes = <String, num>{}, aib = <String, num>{};
    for (final e in taxGroups.entries) {
      final cle = '${e.key}';
      final v = e.value;
      if (v is! num) continue;
      final a = RegExp(r'^aib([A-Za-z])$').firstMatch(cle);
      if (a != null) {
        aib[a.group(1)!.toUpperCase()] = v;
      } else if (RegExp(r'^[A-Za-z]$').hasMatch(cle)) {
        groupes[cle.toUpperCase()] = v;
      }
    }
    List<String> codes(Object? o) => [
          if (o is List)
            for (final x in o)
              if (x is Map && '${x['type'] ?? ''}'.trim().isNotEmpty) '${x['type']}'.trim()
        ];
    final types = codes(invoiceTypes), modes = codes(paymentTypes);
    if (groupes.isEmpty || types.isEmpty || modes.isEmpty) return null;
    return InformationsEmcf(groupes: groupes, groupesAib: aib, typesFacture: types, typesPaiement: modes);
  }

  /// Le résumé lisible (valeurs telles que rendues par la DGI).
  String get resume {
    String taux(Map<String, num> m) => [for (final e in m.entries) '${e.key} ${e.value} %'].join(', ');
    return 'groupes de taxe ${taux(groupes)}${groupesAib.isEmpty ? '' : ' ; AIB ${taux(groupesAib)}'} ; types de facture ${typesFacture.join(', ')} ; '
        'types de paiement ${typesPaiement.join(', ')}';
  }
}

/// Le statut de l'e-MCF documenté comme ACTIF ([API p. 19] : « Enregistré », « Actif », « Désactivé ») ; seul « Actif » peut enregistrer de nouvelles factures.
const String mecefEtatEmcfActif = 'Actif';

/// Les refus nommés du test de connexion.
const String mecefCodeApiIndisponible = 'MECEF_API_INDISPONIBLE';
const String mecefCodeEmcfInactif = 'MECEF_EMCF_INACTIF';

/// LE TEST DE CONNEXION (« Tester la connexion ») : la configuration doit être complète ; puis `GET /api/info/status` ([API p. 19] : API opérationnelle, IFU du compte,
/// NIM, validité du jeton, état de l'e-MCF) ; puis, pour l'adaptateur REST, les trois points d'accès d'information ([API p. 21-23]). AUCUNE facture n'est envoyée. Le compte
/// rendu ne porte jamais le jeton.
Future<ResultatTestEmecef> mecefTesterConnexion(ConfigEmecef config, AdaptateurMecefDgi adaptateur) async {
  final r = await mecefTesterConfiguration(config, adaptateur);
  if (!r.ok) return r;
  final s = r.statut!;
  RefusMecef epure(RefusMecef x) => RefusMecef(x.code, epurerJeton(x.motif, config.jeton), epurerJeton(x.geste, config.jeton));
  if (!s.actif) {
    return ResultatTestEmecef.refus(const RefusMecef(mecefCodeApiIndisponible, 'L’API e-MCF répond, mais se déclare non opérationnelle (status = false).', 'Réessayer plus tard.'));
  }
  if (s.etatEmcf != null && s.etatEmcf != mecefEtatEmcfActif) {
    return ResultatTestEmecef.refus(RefusMecef(mecefCodeEmcfInactif, 'L’e-MCF ${s.nim ?? ''} est « ${s.etatEmcf} » : il ne peut pas enregistrer de factures.',
        'Attendre son activation par la DGI, ou utiliser le jeton d’un e-MCF actif.'));
  }
  InformationsEmcf? infos;
  if (adaptateur is AdaptateurMecefEmcfRest) {
    try {
      infos = await adaptateur.lireInformations();
    } on ErreurMecef catch (e) {
      return ResultatTestEmecef.refus(epure(e.refus));
    }
  }
  final morceaux = [
    'API e-MCF joignable${s.version == null ? '' : ' (version ${s.version})'}',
    if (s.ifu != null) 'IFU du compte conforme aux réglages',
    if (s.nim != null) 'NIM ${s.nim}',
    if (s.etatEmcf != null) 'e-MCF « ${s.etatEmcf} »',
    if (s.jetonValideJusqu != null) 'jeton valide jusqu’au ${s.jetonValideJusqu}',
    '${s.demandesEnAttente} demande(s) en attente',
    if (infos != null) 'informations lues : ${infos.resume}',
    'aucune facture envoyée',
  ];
  return ResultatTestEmecef.compteRendu(s, epurerJeton('${morceaux.join(' ; ')}.', config.jeton), informations: infos);
}
