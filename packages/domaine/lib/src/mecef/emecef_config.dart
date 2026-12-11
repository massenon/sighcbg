/// e-MECeF : la CONFIGURATION du compte e-MECeF de la clinique et les règles qui la protègent (Direction, 02/12/2026).
///
/// Le « jeton » est le JWT d'authentification du COMPTE e-MECeF de la clinique auprès de l'API de la DGI (en-tête `Authorization: Bearer`) : ce n'est ni un dongle, ni
/// une pièce du boîtier. Règles :
///  - il est SAISI dans les paramètres du poste, CHIFFRÉ au repos (le poste le range sous la clé locale, jamais dans le registre des paramètres ni dans la base synchronisée) ;
///  - il est MASQUÉ à l'écran ([masqueJeton]) et JAMAIS renvoyé au poste une fois saisi, ni écrit dans un journal, une exportation ou un message ([epurerJeton] retire toute
///    trace du jeton d'un texte avant qu'il ne quitte le circuit de transmission) ;
///  - l'IFU (13 chiffres) et l'adresse de l'API sont des RÉGLAGES de clinique du registre : l'IFU n'a aucune valeur par défaut ; l'adresse EN SERVICE non plus. Les deux
///    adresses gardées (essai, production) sont semées depuis la spécification de l'API v1.0 de la DGI (p. 6), « à valider » (10/12/2026).
///
/// UN SEUL e-MCF ET UN SEUL JETON POUR TOUTE LA CLINIQUE (décision de l'utilisateur, 10/12/2026, qui REMPLACE pour la diffusion la règle « jamais synchronisé » du 02/12/2026 et la
/// consigne « un jeton par caisse » du même jour) : le jeton se saisit UNE fois, à la mère ; il est rangé dans la collection de configuration [mecefColSecrets] (famille R), sans
/// journal, et diffusé aux postes desktop par le canal de configuration de la mère (enveloppe chiffrée de la clinique), jamais vers un téléphone. Chaque poste de caisse transmet
/// LUI-MÊME ses factures avec ce jeton commun. Il n'est jamais affiché ni relu en clair à l'écran : un fileul dit seulement « Jeton reçu de la mère : oui / non ».
///
/// Pur Dart : aucune dépendance réseau.
library;

import 'adaptateur_dgi.dart';
import 'emecef_protocole.dart';
import 'montants.dart' show RefusMecef;

/// La collection de configuration qui porte le jeton commun (déclarée dans `cfbConfigurationMereVague2` : famille R, diffusée aux postes, jamais vers un téléphone).
const String mecefColSecrets = 'secretsEmecef';

/// L'identifiant de la fiche unique du jeton de la clinique dans [mecefColSecrets].
const String mecefIdJetonClinique = 'JETON-EMECEF';

/// Le jeton commun porté par les fiches de [mecefColSecrets] ; `''` quand il n'est pas (encore) reçu ou a été retiré.
String mecefJetonClinique(Iterable<Map<String, Object?>> fiches) {
  for (final f in fiches) {
    if (f['id'] == mecefIdJetonClinique && f['statut'] != 'archive') return '${f['jeton'] ?? ''}'.trim();
  }
  return '';
}

/// Les clés des réglages de clinique du registre (famille `mecef`). Le jeton n'y est PAS (il vit dans [mecefColSecrets], sans journal).
const String mecefCleEmecefIfu = 'mecef.emecef.ifu';
const String mecefCleEmecefAdresseApi = 'mecef.emecef.adresseApi';
const String mecefCleEmecefGroupeTaxe = 'mecef.emecef.groupeTaxe';

/// LE GROUPE DE TAXE PAR LIGNE (Direction, 06/12/2026) : la correspondance « catégorie de prestation → groupe de taxe » du référentiel e-MCF, réglage DATÉ de la clinique
/// (texte `categorie=GROUPE` séparés par « ; », exemple de FORME seulement : `medicament=…; analyse=…`). Vide (graine) : toute ligne prend le groupe global
/// [mecefCleEmecefGroupeTaxe]. Aucune correspondance n'est supposée ici : elle est « à valider » avec la DGI et l'expert-comptable.
const String mecefCleEmecefGroupesTaxeParCategorie = 'mecef.emecef.groupesTaxeParCategorie';

/// Lit la correspondance catégorie → groupe de taxe d'un réglage texte (`categorie=GROUPE; …`, séparateurs « ; », « , » ou retour à la ligne ; « : » admis pour « = »). Les
/// catégories se comparent en minuscules, les groupes en majuscules. Une entrée illisible (sans « = », catégorie ou groupe vide) est IGNORÉE : la ligne retombe sur le groupe global.
Map<String, String> mecefLireGroupesTaxeParCategorie(Object? texte) {
  final out = <String, String>{};
  for (final brut in '${texte ?? ''}'.split(RegExp(r'[;,\n]'))) {
    final i = brut.indexOf(RegExp('[=:]'));
    if (i <= 0) continue;
    final cat = brut.substring(0, i).trim().toLowerCase(), groupe = brut.substring(i + 1).trim().toUpperCase();
    if (cat.isEmpty || groupe.isEmpty) continue;
    out[cat] = groupe;
  }
  return out;
}

/// LE GROUPE DE TAXE DE LA PRESTATION (Configuration v2, 07/12/2026) : chaque prestation tarifée (fiche `tarifs` : acte, analyse, examen d'imagerie, certificat, consultation)
/// peut porter son groupe DGI (`groupeTaxe`, un code du référentiel e-MCF en vigueur). VIDE PAR DÉFAUT, en attente du comptable : aucune valeur n'est semée. La ligne saisie
/// le recopie sous [mecefChampGroupePrestation] ; il L'EMPORTE sur la table par catégorie et sur le groupe global.
const String mecefChampGroupePrestation = 'groupeTaxePrestation';

/// Le groupe de taxe porté par une fiche de prestation (`tarifs`), `null` quand il n'est pas réglé.
String? mecefGroupeTaxeDePrestation(Map<String, Object?>? prestation) {
  final g = '${prestation?['groupeTaxe'] ?? ''}'.trim().toUpperCase();
  return g.isEmpty ? null : g;
}

/// Le groupe de taxe d'une LIGNE de facture : celui qu'elle porte déjà (figé à l'émission, jamais relu), sinon celui de SA PRESTATION ([mecefChampGroupePrestation], recopié de
/// la fiche tarifée à la saisie), sinon celui de sa catégorie de prestation (`categorie`, à défaut `nature`) dans [parCategorie], sinon le groupe global [defaut]. Vide quand
/// rien n'est réglé : la transmission le refuse alors en le nommant.
String mecefGroupeTaxeDeLigne(Map<String, Object?> ligne, Map<String, String> parCategorie, String defaut) {
  final porte = '${ligne['groupeTaxe'] ?? ''}'.trim();
  if (porte.isNotEmpty) return porte;
  final prestation = '${ligne[mecefChampGroupePrestation] ?? ''}'.trim();
  if (prestation.isNotEmpty) return prestation.toUpperCase();
  for (final k in const ['categorie', 'nature']) {
    final g = parCategorie['${ligne[k] ?? ''}'.trim().toLowerCase()];
    if (g != null && g.isNotEmpty) return g;
  }
  return defaut.trim();
}

/// FIGE le groupe de taxe sur chaque ligne (`groupeTaxe`) : une ligne qui en porte un le garde, une ligne sans groupe réglé reste sans champ (rien n'est inventé).
List<Map<String, Object?>> mecefFigerGroupesTaxe(Iterable<Map<String, Object?>> lignes, Map<String, String> parCategorie, String defaut) => [
      for (final l in lignes)
        () {
          final g = mecefGroupeTaxeDeLigne(l, parCategorie, defaut);
          return g.isEmpty ? l : {...l, 'groupeTaxe': g};
        }()
    ];

/// La longueur de l'IFU (numéro d'identifiant fiscal unique) : 13 chiffres.
const int mecefLongueurIfu = 13;

/// Les codes des refus nommés de la configuration.
const String mecefCodeConfigIncomplete = 'MECEF_CONFIG_INCOMPLETE';

/// Le refus nommé d'un poste qui n'a pas le jeton commun de la clinique (non saisi à la mère, ou pas encore reçu) : il ne transmet pas (10/12/2026).
const String mecefCodeJetonPosteAbsent = 'MECEF_JETON_POSTE_ABSENT';
const String mecefCodeIfuInvalide = 'MECEF_IFU_INVALIDE';
const String mecefCodeAdresseInvalide = 'MECEF_ADRESSE_INVALIDE';

/// L'IFU est-il lisible : exactement 13 chiffres, rien d'autre.
bool mecefIfuValide(String? ifu) => RegExp(r'^\d{13}$').hasMatch((ifu ?? '').trim());

/// L'adresse de l'API est-elle lisible : une adresse https (ou http vers la machine locale pour un essai), avec un hôte, sans identifiant ni jeton dans l'adresse.
bool mecefAdresseApiValide(String? adresse) {
  final t = (adresse ?? '').trim();
  final u = Uri.tryParse(t);
  if (u == null || !u.hasScheme || u.host.isEmpty || u.userInfo.isNotEmpty || u.hasQuery || u.hasFragment) return false;
  if (u.scheme == 'https') return true;
  return u.scheme == 'http' && (u.host == 'localhost' || u.host == '127.0.0.1' || u.host == '::1');
}

/// Le jeton tel que l'écran le montre : jamais un caractère du jeton, seulement s'il est défini.
String masqueJeton(String? jeton) => (jeton ?? '').trim().isEmpty ? 'non défini' : '••••••••••••  (défini, jamais affiché)';

/// Retire toute trace du jeton d'un texte (message d'erreur, journal, exportation) : le jeton lui-même, et toute valeur d'un en-tête `Bearer`. Un jeton vide ne retire rien.
String epurerJeton(String texte, String? jeton) {
  var t = texte;
  final j = (jeton ?? '').trim();
  if (j.isNotEmpty) t = t.replaceAll(j, '[jeton masqué]');
  return t.replaceAllMapped(RegExp(r'(Bearer\s+)[A-Za-z0-9\-_=.+/]+', caseSensitive: false), (m) => '${m[1]}[jeton masqué]');
}

/// La configuration e-MECeF EN VIGUEUR : l'IFU et l'adresse (registre), le groupe de taxe appliqué aux lignes (registre, à valider avec la DGI), et le jeton (rangé chiffré par le
/// poste). Son texte ne porte jamais le jeton.
class ConfigEmecef {
  const ConfigEmecef({
    this.ifu = '',
    this.adresseApi = '',
    this.groupeTaxe = '',
    this.jeton = '',
    this.groupesTaxeParCategorie = const {},
    this.delaiConfirmationRegle,
    this.delaiReponseRegle,
  });
  final String ifu;

  /// L'expiration d'une demande ouverte non confirmée, telle que réglée (`mecef.emecef.delaiConfirmationSecondes`, [API p. 5]) ; `null` : la graine.
  final int? delaiConfirmationRegle;

  /// Le délai d'attente d'une réponse HTTP, tel que réglé (`mecef.emecef.delaiReponseSecondes`) ; `null` : la graine.
  final int? delaiReponseRegle;

  /// Les délais EN VIGUEUR (secondes) : le réglage, à défaut la graine de sa définition.
  int get delaiConfirmationSecondes => delaiConfirmationRegle ?? mecefDelaiConfirmationDefautSecondes;
  int get delaiReponseSecondes => delaiReponseRegle ?? mecefDelaiReponseDefautSecondes;
  final String adresseApi;
  final String groupeTaxe;
  final String jeton;

  /// La correspondance catégorie de prestation → groupe de taxe en vigueur ([mecefCleEmecefGroupesTaxeParCategorie]) ; vide : le groupe global s'applique à toute ligne.
  final Map<String, String> groupesTaxeParCategorie;

  /// Ce qui manque ou est illisible, dit en clair (liste vide : la configuration est complète).
  List<String> get manques => [
        if (ifu.trim().isEmpty) 'IFU de la clinique (13 chiffres)' else if (!mecefIfuValide(ifu)) 'IFU illisible (13 chiffres exigés)',
        if (adresseApi.trim().isEmpty) 'adresse de l’API e-MECeF' else if (!mecefAdresseApiValide(adresseApi)) 'adresse de l’API illisible (https exigé)',
        if (jeton.trim().isEmpty) 'jeton du compte e-MECeF de la clinique (saisi à la mère)',
        if (groupeTaxe.trim().isEmpty) 'groupe de taxe des lignes (correspondance à valider)',
      ];

  bool get complete => manques.isEmpty;

  /// Seul le JETON manque sur ce poste (les autres réglages de la clinique sont complets) : non saisi à la mère, ou pas encore reçu par ce poste.
  bool get seulJetonManquant => jeton.trim().isEmpty && manques.length == 1;

  /// Le refus nommé tant que la configuration n'est pas complète ; `null` quand elle l'est. Quand seul le jeton de ce poste manque, le refus le dit avec son geste propre
  /// ([mecefCodeJetonPosteAbsent]) : ce poste ne transmet pas, ses factures restent des pro-forma.
  RefusMecef? get refus => complete
      ? null
      : seulJetonManquant
          ? const RefusMecef(mecefCodeJetonPosteAbsent, 'Ce poste n’a pas le jeton e-MECeF de la clinique : il ne transmet pas, ses factures restent des pro-forma.',
              'Saisir le jeton à la mère (Configuration fiscale › API › carte « Compte e-MECeF ») ; sur un poste de caisse, attendre de le recevoir de la mère (synchronisation).')
          : RefusMecef(mecefCodeConfigIncomplete, 'e-MECeF non configuré : ${manques.join(' ; ')}.',
              'Renseigner ces réglages (Configuration MECeF), puis « Tester la configuration ». La vente reste une pro-forma.');

  @override
  String toString() => 'ConfigEmecef(ifu: $ifu, adresseApi: $adresseApi, groupeTaxe: $groupeTaxe, jeton: ${masqueJeton(jeton)})';
}

/// Le résultat de « Tester la configuration » : un compte joint et son état, ou un refus nommé. Le compte-rendu ne porte jamais le jeton.
class ResultatTestEmecef {
  const ResultatTestEmecef.ok(this.statut)
      : refus = null,
        compteRendu = '',
        informations = null;
  const ResultatTestEmecef.refus(RefusMecef this.refus)
      : statut = null,
        compteRendu = '',
        informations = null;

  /// Un compte joint, avec le compte rendu lisible du test de connexion (`mecefTesterConnexion`, emecef_protocole.dart), jamais le jeton.
  const ResultatTestEmecef.compteRendu(StatutMecef this.statut, this.compteRendu, {this.informations}) : refus = null;
  final StatutMecef? statut;
  final RefusMecef? refus;
  final String compteRendu;

  /// Ce que les points d'accès d'information ont rendu (test de connexion seulement).
  final InformationsEmcf? informations;
  bool get ok => statut != null;
}

/// TESTE la configuration : refus nommé si elle est incomplète, sinon `GET /api/info/status` par [adaptateur]. Toute erreur rendue est épurée du [config] jeton.
Future<ResultatTestEmecef> mecefTesterConfiguration(ConfigEmecef config, AdaptateurMecefDgi adaptateur) async {
  final r = config.refus;
  if (r != null) return ResultatTestEmecef.refus(r);
  try {
    final s = await adaptateur.statut();
    if (s.ifu != null && s.ifu!.trim().isNotEmpty && s.ifu!.trim() != config.ifu.trim()) {
      return ResultatTestEmecef.refus(const RefusMecef(mecefCodeIfuInvalide, 'L’IFU rendu par la DGI pour ce compte n’est pas celui des réglages.', 'Corriger l’IFU ou le jeton (compte d’une autre entité).'));
    }
    return ResultatTestEmecef.ok(s);
  } on ErreurMecef catch (e) {
    return ResultatTestEmecef.refus(RefusMecef(e.refus.code, epurerJeton(e.refus.motif, config.jeton), epurerJeton(e.refus.geste, config.jeton)));
  }
}

/// Le mode de paiement e-MCF d'une pièce : le code du référentiel lu de la pièce (lettres seules, majuscules), `AUTRE` s'il n'y en a pas de reconnu.
String mecefModePaiementEmcf(Object? modePiece, List<String> codesDuReferentiel) {
  final c = '${modePiece ?? ''}'.toUpperCase().replaceAll(RegExp(r'[^A-Z]'), '');
  if (codesDuReferentiel.contains(c)) return c;
  if (c == 'ESPECE') return codesDuReferentiel.contains('ESPECES') ? 'ESPECES' : 'AUTRE';
  return codesDuReferentiel.contains('AUTRE') ? 'AUTRE' : (codesDuReferentiel.isEmpty ? 'AUTRE' : codesDuReferentiel.first);
}

/// LE RÈGLEMENT DE LA PART ASSUREUR dit à l'e-MCF (Direction, 06/12/2026 : la facture ENTIÈRE est normalisée, la part de l'assureur devient une créance sur la compagnie) :
/// le type de paiement `CREDIT` du référentiel e-MCF (liste `paymentTypes` de la spécification de la DGI) ; à défaut `AUTRE`. `null` quand le référentiel ne porte ni l'un ni
/// l'autre : la transmission refuse alors en le nommant ([mecefCodeModeAssureurAbsent]), aucun code n'est inventé. Correspondance « à valider » avec la DGI.
String? mecefModePartAssureurEmcf(List<String> codesDuReferentiel) {
  for (final c in const ['CREDIT', 'AUTRE']) {
    if (codesDuReferentiel.contains(c)) return c;
  }
  return null;
}

const String mecefCodeModeAssureurAbsent = 'MECEF_MODE_PART_ASSUREUR_ABSENT';

/// LES PAIEMENTS d'une facture normalisée ENTIÈRE : la part réglée par le patient sous SON mode ([modePatient], traduit au référentiel), la part de l'assureur en créance
/// ([mecefModePartAssureurEmcf]). Leur somme est la base. Lève [ErreurMecef] (`MECEF_MODE_PART_ASSUREUR_ABSENT`) quand le référentiel n'offre aucun type pour la créance.
List<PaiementFacture> mecefPaiementsFactureEntiere({required int base, required int partAssureur, required Object? modePatient, required List<String> codesDuReferentiel}) {
  final ass = partAssureur < 0 ? 0 : (partAssureur > base ? base : partAssureur);
  final pat = base - ass;
  final modeAss = mecefModePartAssureurEmcf(codesDuReferentiel);
  if (ass > 0 && modeAss == null) {
    throw const ErreurMecef(RefusMecef(mecefCodeModeAssureurAbsent, 'Le référentiel e-MCF ne porte aucun type de paiement pour la part de l’assureur (ni « CREDIT » ni « AUTRE »).',
        'Mettre à jour le référentiel e-MCF (Configuration MECeF) ; la vente reste en attente et se retransmet.'));
  }
  return [
    if (pat > 0) PaiementFacture(mecefModePaiementEmcf(modePatient, codesDuReferentiel), pat),
    if (ass > 0) PaiementFacture(modeAss!, ass),
    // Une base sans aucun montant réglé ni créance (cas impossible : la base est leur somme) n'envoie pas de paiement vide.
  ];
}

/// Ce que la confirmation d'une facture écrit SUR LA PIÈCE : tout ce que la DGI a rendu (QR code, NIM, code MECeF/DGI, compteurs, heure), et rien d'inventé. La pièce devient
/// immuable (état `valide`, `porteBlocFiscal`). [uid] est l'identifiant de la demande ouverte (conservé pour l'audit).
///
/// CHAQUE CAISSE TRANSMET (10/12/2026) : [poste] et [posteLibelle] disent SUR QUEL POSTE la pièce a été normalisée (avec le NIM de son e-MCF, `nimMecef`).
Map<String, Object?> mecefChampsApresConfirmation(ElementsSecurite e, {required String uid, required String maintenantIso, String? poste, String? posteLibelle}) => {
      if (poste != null && poste.isNotEmpty) 'posteMecef': poste,
      if (posteLibelle != null && posteLibelle.isNotEmpty) 'posteMecefLibelle': posteLibelle,
      'statutMecef': 'valide',
      'numeroMecef': e.codeMecefDgi,
      'codeMecefDgi': e.codeMecefDgi,
      'nimMecef': e.nim,
      'qrCode': e.qrCode,
      'compteursMecef': e.compteursBruts,
      'heureMecef': e.dateHeure,
      'uidMecef': uid,
      'codeRetour': 'OK-200',
      'motifRefusMecef': null,
      'dateTransmission': maintenantIso,
      'mecefSimule': false,
    };

/// Le bloc fiscal du ticket d'une pièce NORMALISÉE : les valeurs rendues par la DGI (`nimMecef`, `codeMecefDgi`, `compteursMecef`, `heureMecef`) ; `null` quand la pièce n'est pas
/// réellement normalisée (aucune valeur n'est fabriquée pour un ticket).
({String nim, String code, String compteurs, String heure})? mecefBlocTicketDeFiche(Map<String, Object?> f) {
  String t(String k) => '${f[k] ?? ''}'.trim();
  if (f['statutMecef'] != 'valide' || f['mecefSimule'] == true || t('codeMecefDgi').isEmpty || t('nimMecef').isEmpty) return null;
  return (nim: t('nimMecef'), code: t('codeMecefDgi'), compteurs: t('compteursMecef'), heure: t('heureMecef'));
}
