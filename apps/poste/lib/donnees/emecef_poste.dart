import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:sigh_domaine/sigh_domaine.dart' as d;

import '../core/service_installation.dart';
import '../core/service_parametres.dart';
import 'config_emecef_poste.dart';
import 'journal_fiscal_poste.dart';
import 'magasin.dart';
import 'mecef_poste.dart';
import 'secrets_clinique.dart';

/// e-MECeF au poste (Direction, 02/12/2026) : le circuit de la facture NORMALISÉE par l'API e-MECeF de la DGI.
///
/// Les réglages (IFU, adresse de l'API, groupe de taxe) se LISENT du registre des paramètres (jamais d'une constante) ; le JETON (JWT du compte) vient du fichier chiffré du poste
/// ([ConfigEmecefPoste]) et ne vit qu'en mémoire, le temps d'une requête. Il n'est jamais écrit dans le magasin, le journal, un message ou une exportation : tout texte d'erreur
/// qui sort d'ici est passé par [d.epurerJeton].
///
/// REMPLACÉ le 10/12/2026 (décision de l'utilisateur) : UN SEUL JETON pour la clinique, saisi à la mère, rangé dans la configuration `secretsEmecef` (magasin, SANS journal) et diffusé
/// chiffré aux postes desktop ; le fichier chiffré du poste n'est plus lu qu'à défaut (jeton saisi avant cette décision). Jamais affiché, jamais journalisé, jamais vers un téléphone.
///
/// Création en DEUX TEMPS : `POST /api/invoice` (ouverture, rend l'uid) puis `PUT /api/invoice/{uid}/confirm` (confirmation, rend le code MECeF/DGI, le QR code, le NIM et les
/// compteurs) ; la pièce n'est « normalisée » (état `valide`, immuable) qu'à la confirmation, et porte alors ce que la DGI a rendu. En échec, la pièce reste « en attente »
/// (ou « rejetée » quand la DGI refuse) avec le motif, et se retransmet ; une demande déjà ouverte (`uidMecef`) n'est pas rouverte : on reprend à la confirmation.

/// La configuration e-MECeF en vigueur à [maintenant]. [dossier] : le dossier des données (par défaut celui du poste).
d.ConfigEmecef configEmecefDuPoste(Magasin m, DateTime maintenant, {String? dossier}) {
  final service = serviceParametres(m, auteur: () => m.utilisateur, horloge: () => maintenant);
  final jour = d.parametreDateIso(maintenant);
  String t(String cle) => '${service.valeur(cle, jour) ?? ''}'.trim();
  // Un délai réglé illisible ou non positif rend `null` : la configuration prend alors la graine de sa définition.
  int? entier(String cle) {
    final v = service.valeur(cle, jour);
    final n = v is num ? v.toInt() : int.tryParse('${v ?? ''}'.trim());
    return n == null || n <= 0 ? null : n;
  }

  final dos = dossier ?? EtatEmecefPoste.dossier;
  return d.ConfigEmecef(
    ifu: t(d.mecefCleEmecefIfu),
    adresseApi: t(d.mecefCleEmecefAdresseApi),
    groupeTaxe: t(d.mecefCleEmecefGroupeTaxe),
    groupesTaxeParCategorie: d.mecefLireGroupesTaxeParCategorie(service.valeur(d.mecefCleEmecefGroupesTaxeParCategorie, jour)),
    // UN SEUL JETON POUR LA CLINIQUE (10/12/2026) : celui reçu de la mère (configuration `secretsEmecef`) ; à défaut, le jeton rangé localement avant cette décision.
    jeton: jetonCliniqueDuPoste(m, dossier: dos),
    delaiConfirmationRegle: entier(d.mecefCleEmecefDelaiConfirmation),
    delaiReponseRegle: entier(d.mecefCleEmecefDelaiReponse),
  );
}

/// LE JETON COMMUN DE LA CLINIQUE en vigueur sur ce poste : celui de la configuration diffusée par la mère ([d.mecefColSecrets]) ; à défaut, celui rangé chiffré dans le
/// dossier de CE poste avant la décision du 10/12/2026 (compatibilité). En mémoire seulement, le temps d'une requête ; jamais affiché.
String jetonCliniqueDuPoste(Magasin m, {String? dossier}) {
  // 10/12/2026 : la fiche porte la valeur CHIFFRÉE par la clé de la clinique (`valeurChiffree`) ; elle est déchiffrée ici, en mémoire, au moment de l'usage (`SecretsClinique`).
  final commun = SecretsClinique.jetonEmecef(m);
  if (commun.isNotEmpty) return commun;
  final dos = dossier ?? EtatEmecefPoste.dossier;
  return dos == null ? '' : ConfigEmecefPoste.jeton(dos);
}

/// Le poste a-t-il le jeton de la clinique ? (« Jeton reçu de la mère : oui / non » sur un fileul.) Ne dit jamais rien du jeton lui-même.
bool jetonCliniqueRecu(Magasin m) => jetonCliniqueDuPoste(m).isNotEmpty;

/// SAISIE DU JETON, À LA MÈRE SEULE (10/12/2026) : rangé dans la configuration [d.mecefColSecrets] SANS JOURNAL (le journal d'audit ne garde que le geste, jamais la valeur),
/// diffusé aux postes desktop par le canal de configuration (famille R, enveloppe chiffrée de la clinique), jamais vers un téléphone. Un fileul n'écrit pas : refus nommé.
/// Un jeton vide RETIRE le jeton de la clinique (la valeur est effacée ; la fiche reste).
d.RefusMecef? ecrireJetonClinique(Magasin m, String jeton, {required DateTime maintenant}) {
  if (ServiceInstallation.de(m).rattache) {
    return const d.RefusMecef('CONFIGURATION_DE_LA_MERE', 'Le jeton e-MECeF de la clinique se saisit à la mère, une seule fois : ce poste le reçoit par la synchronisation.',
        'Le saisir sur la mère (Configuration fiscale › API › carte « Compte e-MECeF »).');
  }
  final col = m.collection(d.mecefColSecrets);
  final t = jeton.trim();
  // 10/12/2026 : la valeur n'est JAMAIS écrite en clair : chiffrée par la clé de la clinique (`SecretsClinique.champsPour`) ; un retrait vide les deux champs.
  final champs = <String, Object?>{
    ...(t.isEmpty ? {SecretsClinique.champ: null, SecretsClinique.champCle: null, 'jeton': null} : SecretsClinique.champsPour(d.mecefColSecrets, d.mecefIdJetonClinique, t)),
    'saisiLe': maintenant.toIso8601String()
  };
  if (col.parId(d.mecefIdJetonClinique) == null) {
    col.ajouterSansJournal({'id': d.mecefIdJetonClinique, 'statut': 'actif', ...champs});
  } else {
    col.mettreAJour(d.mecefIdJetonClinique, champs, journaliser: false);
  }
  // RG-12 : le GESTE est tracé, jamais la valeur.
  m.journaliser(t.isEmpty ? 'Jeton e-MECeF de la clinique retiré' : 'Jeton e-MECeF de la clinique saisi', 'MECEF', 'configuration', d.mecefIdJetonClinique, null,
      {'jeton': t.isEmpty ? 'non défini' : 'défini (jamais affiché)'});
  return null;
}

/// Le transport HTTP de l'API : `Authorization: Bearer <jeton>` sur l'adresse réglée (https), `Content-Type` et `Accept` JSON ([API p. 3]). Toute erreur du réseau remonte
/// SANS le jeton. [delai] : le délai de réponse, par défaut celui du réglage `mecef.emecef.delaiReponseSecondes` ; au-delà, l'appel échoue (« injoignable »).
d.TransportMecef transportHttpEmecef(d.ConfigEmecef config, {http.Client? client, Duration? delai}) {
  final base = config.adresseApi.trim().replaceAll(RegExp(r'/+$'), '');
  final attente = delai ?? Duration(seconds: config.delaiReponseSecondes);
  return (methode, chemin, corps) async {
    final c = client ?? http.Client();
    try {
      final req = http.Request(methode, Uri.parse('$base$chemin'))
        ..headers['Authorization'] = 'Bearer ${config.jeton}'
        ..headers['Accept'] = 'application/json';
      if (corps != null) {
        req.headers['Content-Type'] = 'application/json';
        req.body = jsonEncode(corps);
      }
      // Le délai couvre l'envoi ET la lecture de la réponse.
      final r = await Future(() async => http.Response.fromStream(await c.send(req))).timeout(attente);
      Object? j;
      try {
        j = r.body.trim().isEmpty ? null : jsonDecode(r.body);
      } catch (_) {
        j = null;
      }
      return d.ReponseHttpMecef(r.statusCode, j);
    } on TimeoutException {
      throw Exception('délai de réponse dépassé (${attente.inSeconds} s)');
    } catch (e) {
      throw Exception(d.epurerJeton('$e', config.jeton));
    } finally {
      if (client == null) c.close();
    }
  };
}

/// L'adaptateur e-MCF du poste, ACTIVÉ (la configuration est complète). `null` : le référentiel e-MCF n'est pas lisible.
d.AdaptateurMecefDgi? adaptateurEmecefDuPoste(Magasin m, DateTime maintenant, d.ConfigEmecef config, {http.Client? client}) {
  final ref = d.ReferentielEmcf.enVigueur(m.collection('referentielsEmcf').actives, d.parametreDateIso(maintenant));
  if (ref == null) return null;
  return d.AdaptateurMecefEmcfRest(transport: transportHttpEmecef(config, client: client), referentiel: ref, actif: true);
}

const _refusReferentiel = d.RefusMecef('MECEF_REFERENTIEL_ABSENT', 'Le référentiel e-MCF (types, groupes de taxe, modes de paiement) n’est pas lisible en base.', 'Le rétablir dans « Configuration MECeF » (référentiel e-MCF).');

/// « Tester la configuration » : refus nommé si elle est incomplète, sinon l'état du compte rendu par `GET /api/info/status`. Le résultat (sans le jeton) est retenu au poste.
Future<d.ResultatTestEmecef> testerEmecefDuPoste(Magasin m, DateTime maintenant, {d.AdaptateurMecefDgi? adaptateur, http.Client? client}) async {
  final config = configEmecefDuPoste(m, maintenant);
  final ad = adaptateur ?? (config.complete ? adaptateurEmecefDuPoste(m, maintenant, config, client: client) : null);
  final d.ResultatTestEmecef r;
  if (config.refus != null) {
    r = d.ResultatTestEmecef.refus(config.refus!);
  } else if (ad == null) {
    r = const d.ResultatTestEmecef.refus(_refusReferentiel);
  } else {
    r = await d.mecefTesterConfiguration(config, ad);
  }
  final dos = EtatEmecefPoste.dossier;
  if (dos != null) ConfigEmecefPoste.noterTest(dos, ok: r.ok, echec: r.refus == null ? null : '${r.refus!.code} : ${d.epurerJeton(r.refus!.motif, config.jeton)}');
  return r;
}

/// « TESTER LA CONNEXION » (10/12/2026) : la configuration en service (IFU, adresse, jeton), puis `GET /api/info/status` et les trois points d'accès d'information
/// (`taxGroups`, `invoiceTypes`, `paymentTypes`) de l'API e-MCF ([d.mecefTesterConnexion]). AUCUNE facture n'est envoyée, rien n'est écrit au magasin ; le résultat (sans le jeton)
/// est retenu au poste comme celui de « Tester la configuration ».
Future<d.ResultatTestEmecef> testerConnexionEmecefDuPoste(Magasin m, DateTime maintenant, {d.AdaptateurMecefDgi? adaptateur, http.Client? client}) async {
  final config = configEmecefDuPoste(m, maintenant);
  final ad = adaptateur ?? (config.complete ? adaptateurEmecefDuPoste(m, maintenant, config, client: client) : null);
  final d.ResultatTestEmecef r;
  if (config.refus != null) {
    r = d.ResultatTestEmecef.refus(config.refus!);
  } else if (ad == null) {
    r = const d.ResultatTestEmecef.refus(_refusReferentiel);
  } else {
    r = await d.mecefTesterConnexion(config, ad);
  }
  final dos = EtatEmecefPoste.dossier;
  if (dos != null) ConfigEmecefPoste.noterTest(dos, ok: r.ok, echec: r.refus == null ? null : '${r.refus!.code} : ${d.epurerJeton(r.refus!.motif, config.jeton)}');
  return r;
}

/// Ce que la transmission a rendu : la pièce normalisée, ou un refus nommé (la pièce reste en attente ou rejetée, motif écrit dessus).
class ResultatTransmissionEmecef {
  const ResultatTransmissionEmecef.ok(this.nim, this.code)
      : refus = null,
        ignore = false;
  const ResultatTransmissionEmecef.refus(d.RefusMecef this.refus)
      : nim = null,
        code = null,
        ignore = false;
  const ResultatTransmissionEmecef.ignoree()
      : nim = null,
        code = null,
        refus = null,
        ignore = true;
  final String? nim;
  final String? code;
  final d.RefusMecef? refus;
  final bool ignore;
  bool get ok => nim != null;
}

List<Map<String, Object?>> _lignesDe(Map<String, Object?> piece) => [
      for (final l in (piece['lignes'] as List? ?? const []))
        if (l is Map) l.cast<String, Object?>()
    ];

/// La demande e-MCF d'une facture de patient (Direction, 06/12/2026 : LA FACTURE ENTIÈRE est normalisée). Une ligne e-MCF par ligne de la pièce, pour son montant net HORS part
/// du personnel (la part du personnel reste hors base : question ouverte à la Direction), avec SON groupe de taxe : celui figé sur la ligne à l'émission (`groupeTaxe`), sinon
/// celui de sa catégorie au réglage daté, sinon le groupe global. Quand le prix unitaire entier ne redonne pas le montant de la ligne (part du personnel, remise), la ligne part
/// en quantité 1 pour son montant : jamais un prix fabriqué. LES PAIEMENTS disent comment la base est réglée : la part du patient sous son mode, la part de l'assureur en créance
/// (type `CREDIT` du référentiel e-MCF, à défaut `AUTRE`). [partPatientFinale] : pour la facture n°1 d'une double assurance, ce que le patient règle au bout de la chaîne (la
/// part patient de la facture complémentaire) ; le reste de la base est à la charge des compagnies. Lève [d.ErreurMecef] quand le référentiel n'offre aucun type pour la créance.
d.DemandeFacture demandeEmecefDeFacture(Map<String, Object?> fac, d.MontantsMecef montants, d.ConfigEmecef config, d.ReferentielEmcf ref, String operateur,
    {num? partPatientFinale, num? regleFinal}) {
  final sources = _lignesDe(fac);
  final lignes = <d.LigneFacture>[];
  for (final (i, l) in montants.lignes.indexed) {
    if (l.base <= 0) continue;
    final src = i < sources.length ? sources[i] : const <String, Object?>{};
    final groupe = d.mecefGroupeTaxeDeLigne({...src, if (l.groupeTaxe != null) 'groupeTaxe': l.groupeTaxe}, config.groupesTaxeParCategorie, config.groupeTaxe);
    final nom = l.designation ?? 'Prestation';
    final entier = (l.prixUnitaireEnvoye * l.quantite).round() == l.base;
    lignes.add(entier
        ? d.LigneFacture(nom: nom, prix: l.prixUnitaireEnvoye, quantite: l.quantite.toDouble(), groupeTaxe: groupe)
        : d.LigneFacture(nom: l.quantite == 1 ? nom : '$nom (× ${l.quantite})', prix: l.base, quantite: 1, groupeTaxe: groupe));
  }
  final patient = (partPatientFinale ?? montants.partPatient).round().clamp(0, montants.base);
  // LA FACTURE À CRÉDIT PATIENT (Direction, 06/12/2026) : seule la part ENCAISSÉE part sous le mode du patient ; ce qui n'est pas encaissé (patient ou assureur) part en CREDIT.
  // [regleFinal] : ce que le patient a réglé au bout de la chaîne d'une double assurance (sur la facture complémentaire) ; hors chaîne, le réglé de la pièce.
  final regle = (regleFinal ?? d.nombreOuZero(fac['montantPaye'])).round().clamp(0, patient);
  return d.DemandeFacture(
    ifuEmetteur: config.ifu,
    type: 'FV',
    lignes: lignes,
    paiements: d.mecefPaiementsFactureEntiere(base: montants.base, partAssureur: montants.base - regle, modePatient: fac['modePaiement'], codesDuReferentiel: ref.codesModesPaiement),
    operateur: operateur,
  );
}

/// La facture COMPLÉMENTAIRE (rang 2) active d'une facture n°1 de double assurance, ou `null`.
Map<String, Object?>? _complementaireDe(Magasin m, Map<String, Object?> fac) => d.estFactureComplementaireRang2(fac) ? null : d.factureComplementaireDe(fac, m.collection('factures').toutes);

/// Ce que le patient règle au bout de la chaîne d'une double assurance (la part patient de la facture complémentaire) ; `null` hors chaîne.
num? partPatientFinaleDeChaine(Magasin m, Map<String, Object?> fac) {
  if (d.nombreOuZero(fac['rangAssurance']) != 1) return null;
  final c = _complementaireDe(m, fac);
  return c == null ? null : d.nombreOuZero(c['partPatient']);
}

/// Ce que le patient a RÉGLÉ au bout de la chaîne d'une double assurance (le réglé de la facture complémentaire) ; `null` hors chaîne.
num? regleFinalDeChaine(Magasin m, Map<String, Object?> fac) {
  if (d.nombreOuZero(fac['rangAssurance']) != 1) return null;
  final c = _complementaireDe(m, fac);
  return c == null ? null : d.nombreOuZero(c['montantPaye']);
}

/// LA FACTURE N°2 PORTE LE NUMÉRO ET LE CODE MECeF DE LA N°1 (proposition du 06/12/2026) : dès que la facture n°1 est normalisée, sa facture complémentaire (rang 2, jamais
/// normalisée) reçoit ce que l'appareil ou la DGI a rendu à la n°1. Rien n'est écrit tant que la n°1 n'est pas réellement normalisée.
void reporterMecefSurComplementaire(Magasin m, String factureId) {
  final col = m.collection('factures');
  final fac = col.parId(factureId);
  if (fac == null) return;
  final champs = d.champsMecefDeLaParente(fac);
  if (champs.isEmpty) return;
  for (final c in col.toutes.where((f) => d.estFactureComplementaireRang2(f) && f['statut'] != 'archive').toList()) {
    final liee = '${c['factureParenteId'] ?? ''}'.isNotEmpty ? c['factureParenteId'] == fac['id'] : ('${c['factureParenteNumero'] ?? ''}'.isNotEmpty && c['factureParenteNumero'] == fac['numero']);
    if (liee && c['numeroMecefParente'] != champs['numeroMecefParente']) col.mettreAJour(c['id'], champs);
  }
}

/// TRANSMET une facture à l'API e-MECeF (deux temps). Ne fait rien (`ignoree`) hors mode e-MECeF, pour une facture simple, pour un module fermé ou une pièce déjà normalisée (une facture
/// normalisée est IMMUABLE : elle ne se retransmet jamais, une erreur se corrige par un avoir). [adaptateur] : un appareil d'essai ; absent, celui du poste.
Future<ResultatTransmissionEmecef> transmettreEmecef(Magasin m, String factureId,
    {required DateTime maintenant, d.AdaptateurMecefDgi? adaptateur, http.Client? client, bool? retransmission}) async {
  final col = m.collection('factures');
  final fac = col.parId(factureId);
  if (fac == null) return const ResultatTransmissionEmecef.refus(d.RefusMecef('FACTURE_INTROUVABLE', 'La facture demandée n’existe pas.', 'Choisir une pièce du registre.'));
  if (fac['factureSimple'] == true || fac['statut'] == 'archive') return const ResultatTransmissionEmecef.ignoree();
  // La facture complémentaire d'une double assurance (rang 2) ne se transmet jamais : elle porte le numéro et le code MECeF de sa facture n°1.
  if (d.estFactureComplementaireRang2(fac)) return const ResultatTransmissionEmecef.ignoree();
  // LE BON DE PRISE EN CHARGE DU PERSONNEL n'est pas fiscalisé (06/12/2026) : aucun appel e-MCF, aucun code, NIM ni compteur consommé, rien n'est écrit.
  if (d.estBonPriseEnChargePersonnel(fac)) return const ResultatTransmissionEmecef.ignoree();
  if (!d.fermeturesEnVigueur(m.collection('modulesActifs').toutes).mecefEnService) return const ResultatTransmissionEmecef.ignoree();
  if (adaptateur == null && modeMecefDuPoste(m, maintenant) != 'emecef') return const ResultatTransmissionEmecef.ignoree();
  if (d.porteBlocFiscal(fac)) {
    return ResultatTransmissionEmecef.refus(d.RefusMecef('DEJA_NORMALISEE', 'La facture ${fac['numero']} est déjà normalisée (${fac['numeroMecef']}) : elle ne se retransmet jamais.', 'La corriger par un avoir.'));
  }
  // UNE FACTURE ANNULÉE NE SE TRANSMET PAS (Direction, 06/12/2026 : jamais normalisée puis annulée = « Sans objet ») : refus nommé, la pièce garde son état ; une demande déjà
  // OUVERTE à l'e-MCF est annulée chez elle, jamais confirmée (aucun code ni compteur consommé).
  if (fac['annulee'] == true) return _refusFactureAnnulee(m, fac, maintenant: maintenant, adaptateur: adaptateur, client: client);
  final prep = d.preparerNormalisation(fac, facturePatient: true);
  if (prep.ignore) return const ResultatTransmissionEmecef.ignoree();
  final config = configEmecefDuPoste(m, maintenant);
  // LE JOURNAL FISCAL (inaltérable) : une ligne à la demande (ou à la retransmission : la pièce a déjà connu un refus ou une demande ouverte), une ligne à l'issue.
  final reprise = retransmission ?? ('${fac['uidMecef'] ?? ''}'.isNotEmpty || fac['statutMecef'] == 'rejete' || d.nombreOuZero(fac['retransmissions']) > 0);
  final typeDemande = reprise ? jfRetransmission : jfDemandeSignature;
  final numero = '${fac['numero'] ?? fac['id']}';
  void attente(d.RefusMecef r, {String statut = 'en_attente', Map<String, Object?> en = const {}}) {
    final motif = d.epurerJeton(r.motif, config.jeton);
    col.mettreAJour(factureId, {'statutMecef': statut, 'codeRetour': r.code, 'motifRefusMecef': motif, 'modeMecef': 'emecef', ...en});
    m.journaliser('Transmission e-MECeF non aboutie', 'MECEF', 'facture', '${fac['numero']}', {'statutMecef': fac['statutMecef']}, {'statutMecef': statut, 'code': r.code, 'motif': motif});
    journaliserEvenementFiscal(m,
        type: statut == 'rejete' ? jfRejet : typeDemande, facture: numero, resultat: statut == 'rejete' ? 'rejetée : ${r.code}' : 'non aboutie : ${r.code}', detail: motif, jeton: config.jeton, maintenant: maintenant);
  }

  if (!prep.ok) {
    attente(prep.refus!, statut: 'rejete');
    return ResultatTransmissionEmecef.refus(prep.refus!);
  }
  final jour = d.parametreDateIso(maintenant);
  final ref = d.ReferentielEmcf.enVigueur(m.collection('referentielsEmcf').actives, jour);
  final refConfig = config.refus;
  if (adaptateur == null && refConfig != null) {
    attente(refConfig);
    return ResultatTransmissionEmecef.refus(refConfig);
  }
  final ad = adaptateur ?? adaptateurEmecefDuPoste(m, maintenant, config, client: client);
  if (ad == null || ref == null) {
    attente(_refusReferentiel);
    return const ResultatTransmissionEmecef.refus(_refusReferentiel);
  }
  try {
    // Une demande déjà ouverte (échec à la confirmation) n'est pas rouverte : on reprend à la confirmation — sauf si elle a EXPIRÉ chez la DGI (spécification de l'API v1.0, p. 5 :
    // non finalisée après le délai réglé), auquel cas une nouvelle demande est ouverte (l'ancienne ne consomme ni code ni compteur).
    var uid = '${fac['uidMecef'] ?? ''}';
    final expiree = uid.isNotEmpty &&
        fac['etapeMecef'] == 'ouverte' &&
        d.mecefDemandeOuverteExpiree(ouverteLe: fac['ouverteLeMecef'], maintenant: maintenant, delaiSecondes: config.delaiConfirmationSecondes);
    // UNE DEMANDE OUVERTE PAR UNE AUTRE CAISSE (10/12/2026, un seul e-MCF) : jamais confirmée ici (l'autre caisse peut être en train de le faire) ; refus nommé tant qu'elle
    // n'a pas expiré, puis nouvelle demande.
    final autrePoste = d.mecefDemandeOuverteDUnAutrePoste(fac, m.poste);
    if (autrePoste && !expiree) {
      final r = d.RefusMecef(d.mecefCodeDemandeAutrePosteEnCours,
          'La facture $numero est en cours de transmission par le poste ${fac['posteDemandeMecef']} (demande ouverte à ${fac['ouverteLeMecef'] ?? '?'}) : ce poste ne la confirme pas.',
          'Attendre la fin de cette transmission (au plus le délai d’expiration, ${config.delaiConfirmationSecondes} s), puis « Normaliser » de nouveau.');
      journaliserEvenementFiscal(m, type: jfRetransmission, facture: numero, resultat: 'non aboutie : ${r.code}', detail: r.motif, jeton: config.jeton, maintenant: maintenant);
      return ResultatTransmissionEmecef.refus(r);
    }
    if (uid.isEmpty || fac['etapeMecef'] != 'ouverte' || expiree) {
      final demande = demandeEmecefDeFacture(fac, prep.montants!, config, ref, m.utilisateur,
          partPatientFinale: partPatientFinaleDeChaine(m, fac), regleFinal: regleFinalDeChaine(m, fac));
      journaliserEvenementFiscal(m,
          type: typeDemande,
          facture: numero,
          resultat: 'demandée',
          detail: 'Facture entière : base ${prep.montants!.base} FCFA, ${demande.lignes.length} ligne(s)${expiree ? ' (la demande précédente a expiré chez la DGI : nouvelle demande)' : ''}'
              '${autrePoste ? ' (la demande expirée était celle du poste ${fac['posteDemandeMecef']})' : ''}',
          jeton: config.jeton,
          maintenant: maintenant);
      final ouverte = await ad.ouvrirFacture(demande);
      uid = ouverte.uid;
      col.mettreAJour(factureId, {'uidMecef': uid, 'etapeMecef': 'ouverte', 'ouverteLeMecef': maintenant.toIso8601String(), 'posteDemandeMecef': m.poste}, journaliser: false);
      // LE CONTRÔLE DES TOTAUX (spécification de l'API v1.0, p. 5) : des totaux rendus qui ne sont pas ceux de la pièce font ANNULER la demande, jamais la confirmer.
      final ecart = d.mecefControlerTotaux(demande, ouverte);
      if (ecart != null) {
        await _annulerDemandeOuverte(m, 'factures', factureId, uid, ad, numero: numero, jeton: config.jeton, maintenant: maintenant);
        attente(ecart, statut: 'rejete');
        return ResultatTransmissionEmecef.refus(ecart);
      }
    } else {
      journaliserEvenementFiscal(m, type: jfRetransmission, facture: numero, resultat: 'demandée', detail: 'Reprise à la confirmation de la demande déjà ouverte (aucune seconde ouverture)', jeton: config.jeton, maintenant: maintenant);
    }
    // Annulée PENDANT l'ouverture de la demande : la demande ouverte est annulée, jamais confirmée.
    if (col.parId(factureId)?['annulee'] == true) return _refusFactureAnnulee(m, col.parId(factureId)!, maintenant: maintenant, adaptateur: ad);
    final e = await ad.finaliser(uid);
    // Annulée PENDANT la confirmation : la DGI a signé, la pièce EST normalisée (elle s'écrit telle quelle, immuable) ; son annulation passe désormais par la facture d'avoir.
    final annuleeEntreTemps = col.parId(factureId)?['annulee'] == true;
    final champs = d.mecefChampsApresConfirmation(e, uid: uid, maintenantIso: maintenant.toIso8601String(), poste: m.poste, posteLibelle: m.etiquettePoste);
    // Le groupe de taxe ENVOYÉ est figé sur chaque ligne qui n'en portait pas (pièce émise avant le réglage) : le ticket lit `ligne['groupeTaxe']`.
    final avant = _lignesDe(fac);
    final figees = d.mecefFigerGroupesTaxe(avant, config.groupesTaxeParCategorie, config.groupeTaxe);
    final aFiger = [for (final (i, l) in figees.indexed) l['groupeTaxe'] != avant[i]['groupeTaxe']].contains(true);
    jfNoterNimSiChange(m, e.nim, facture: numero, jeton: config.jeton, maintenant: maintenant);
    col.mettreAJour(factureId, {
      ...champs,
      'etapeMecef': null,
      'aibMontant': prep.montants!.aib,
      'baseMecef': prep.montants!.base,
      'normalisePar': m.utilisateur,
      'modeMecef': 'emecef',
      if (aFiger) 'lignes': figees,
      if (annuleeEntreTemps) 'avoirRequis': true,
    });
    journaliserEvenementFiscal(m, type: jfValidationDgi, facture: numero, codeMecef: e.codeMecefDgi, nim: e.nim, resultat: 'validée', detail: e.simulation ? 'SIMULATION : valeurs non fiscales' : null, jeton: config.jeton, maintenant: maintenant);
    reporterMecefSurComplementaire(m, factureId);
    m.journaliser('Normalisation e-MECeF', 'MECEF', 'facture', '${fac['numero']}', {'statutMecef': fac['statutMecef']}, {'statutMecef': 'valide', 'nim': e.nim, 'code': e.codeMecefDgi, 'compteurs': e.compteursBruts});
    if (annuleeEntreTemps) {
      return ResultatTransmissionEmecef.refus(d.RefusMecef(codeMecefAnnuleeApresConfirmation,
          'La facture $numero a été annulée pendant sa transmission, mais la DGI l’a déjà signée (${e.codeMecefDgi}) : elle est normalisée et ne se réécrit plus.',
          'Émettre la facture d’avoir du total : Remboursements › Annulation (l’avoir MECeF est transmis en référence à ce code).'));
    }
    return ResultatTransmissionEmecef.ok(e.nim, e.codeMecefDgi);
  } on d.ErreurMecef catch (e) {
    // Erreur « 1 » (file des 10 demandes en attente de l'e-MCF COMMUN pleine, plusieurs caisses) : la pièce reste « en attente » et se retransmet, elle n'est pas rejetée.
    final dgi = e.refus.code == d.mecefCodeRefusDgi && !(d.mecefErreurEmcf(e.codeDgi)?.fileSaturee ?? false);
    // Erreur « 20 » (annexe de la spécification) : la demande ouverte n'existe plus chez la DGI ; la reprise en ouvrira une nouvelle au lieu de la reconfirmer.
    attente(e.refus, statut: dgi ? 'rejete' : 'en_attente', en: {if (d.mecefErreurEmcf(e.codeDgi)?.demandePerdue ?? false) 'etapeMecef': 'perdue'});
    return ResultatTransmissionEmecef.refus(e.refus);
  } catch (e) {
    final r = d.RefusMecef('MECEF_ERREUR_TRANSMISSION', d.epurerJeton('$e', config.jeton), 'Réessayer (« Retransmettre ») ; la vente reste en attente.');
    attente(r);
    return ResultatTransmissionEmecef.refus(r);
  }
}

/// ANNULE à l'e-MCF une demande que le poste refuse de confirmer (totaux divergents) : `PUT /api/invoice/{uid}/cancel` (spécification de l'API v1.0, p. 4 et 14 : « Option 2 —
/// annuler la facture », aucun code MECeF/DGI rendu). L'échec de l'annulation est dit au journal fiscal : la demande expire alors d'elle-même chez la DGI.
Future<void> _annulerDemandeOuverte(Magasin m, String collection, String id, String uid, d.AdaptateurMecefDgi ad,
    {required String numero, required String jeton, required DateTime maintenant, bool avoir = false}) async {
  var issue = 'demande annulée à l’e-MCF, jamais confirmée (totaux divergents)';
  try {
    await ad.annuler(uid);
    m.collection(collection).mettreAJour(id, {'etapeMecef': 'annulee'}, journaliser: false);
  } on d.ErreurMecef catch (e) {
    issue = 'annulation de la demande non aboutie : ${e.refus.code} ; elle expire chez la DGI';
  } catch (e) {
    issue = 'annulation de la demande non aboutie : $e ; elle expire chez la DGI';
  }
  journaliserEvenementFiscal(m, type: avoir ? jfAvoir : jfRetransmission, facture: numero, resultat: 'demande annulée', detail: issue, jeton: jeton, maintenant: maintenant);
}

/// Les refus nommés d'une facture annulée pendant ou avant sa transmission (07/12/2026).
const String codeMecefFactureAnnulee = 'MECEF_FACTURE_ANNULEE';
const String codeMecefAnnuleeApresConfirmation = 'MECEF_ANNULEE_APRES_CONFIRMATION';

/// LA FACTURE ANNULÉE AVANT SA NORMALISATION : rien n'est transmis ni confirmé. Une demande déjà ouverte à l'e-MCF ([fac] `etapeMecef` = `ouverte`) y est ANNULÉE (l'e-MCF ne
/// consomme alors ni code ni compteur) ; l'échec de cette annulation se dit au journal fiscal, la demande ouverte expire d'elle-même chez la DGI. La pièce garde son état fiscal
/// (« Sans objet », posé par l'annulation) : jamais « Rejeté », réservé à un refus de la DGI.
Future<ResultatTransmissionEmecef> _refusFactureAnnulee(Magasin m, Map<String, Object?> fac,
    {required DateTime maintenant, d.AdaptateurMecefDgi? adaptateur, http.Client? client}) async {
  final numero = '${fac['numero'] ?? fac['id']}';
  final uid = '${fac['uidMecef'] ?? ''}';
  final config = configEmecefDuPoste(m, maintenant);
  if (uid.isNotEmpty && fac['etapeMecef'] == 'ouverte' && !d.mecefDemandeOuverteDUnAutrePoste(fac, m.poste)) {
    final ad = adaptateur ?? (config.refus == null ? adaptateurEmecefDuPoste(m, maintenant, config, client: client) : null);
    var issue = 'demande ouverte non annulée (aucun adaptateur) : elle expire chez la DGI';
    if (ad != null) {
      try {
        await ad.annuler(uid);
        m.collection('factures').mettreAJour(fac['id'], {'etapeMecef': 'annulee'}, journaliser: false);
        issue = 'demande ouverte annulée à l’e-MCF, jamais confirmée';
      } on d.ErreurMecef catch (e) {
        issue = 'annulation de la demande ouverte non aboutie : ${e.refus.code}';
      } catch (e) {
        issue = 'annulation de la demande ouverte non aboutie : $e';
      }
    }
    journaliserEvenementFiscal(m, type: jfRetransmission, facture: numero, resultat: 'facture annulée', detail: issue, jeton: config.jeton, maintenant: maintenant);
  }
  return ResultatTransmissionEmecef.refus(d.RefusMecef(codeMecefFactureAnnulee,
      'La facture $numero est annulée avant sa normalisation : elle ne se transmet pas à la DGI (statut fiscal « Sans objet »).',
      'Rien à faire ; pour une nouvelle vente, émettre une nouvelle facture.'));
}

/// LA DEMANDE e-MCF D'UN AVOIR (Direction, 06/12/2026) : une FACTURE D'AVOIR (type `FA` du référentiel) dont la RÉFÉRENCE est le code MECeF/DGI de la facture de vente d'origine.
/// Une ligne par ligne annulée, au groupe de taxe de la ligne d'origine de même désignation (à défaut le groupe en vigueur). Le paiement dit comment l'avoir est rendu :
/// sous le mode de la facture quand il est remboursé en espèces, en créance (`CREDIT`, à défaut `AUTRE`) sinon. Lève [d.ErreurMecef] quand un montant n'est pas entier.
d.DemandeFacture demandeEmecefDAvoir(Map<String, Object?> avoir, Map<String, Object?> fac, d.ConfigEmecef config, d.ReferentielEmcf ref, String operateur) {
  final origine = {for (final l in _lignesDe(fac)) '${l['designation']}': l};
  final lignes = <d.LigneFacture>[];
  var total = 0;
  for (final l in [for (final x in (avoir['lignesAnnulees'] as List? ?? const [])) if (x is Map) x.cast<String, Object?>()]) {
    final montant = d.nombreOuZero(l['montant']);
    if (montant != montant.roundToDouble() || montant <= 0) {
      throw d.ErreurMecef(d.RefusMecef('MONTANT_DECIMAL', 'Le montant de « ${l['designation']} » ($montant) n’est pas un nombre entier de FCFA strictement positif.', 'Corriger par un nouvel avoir : un montant normalisé est un entier.'));
    }
    total += montant.round();
    lignes.add(d.LigneFacture(
        nom: '${l['designation'] ?? 'Avoir'}',
        prix: montant.round(),
        quantite: 1,
        groupeTaxe: d.mecefGroupeTaxeDeLigne(origine['${l['designation']}'] ?? const {}, config.groupesTaxeParCategorie, config.groupeTaxe)));
  }
  final especes = avoir['remboursement'] == 'especes';
  return d.DemandeFacture(
    ifuEmetteur: config.ifu,
    type: 'FA',
    lignes: lignes,
    paiements: d.mecefPaiementsFactureEntiere(base: total, partAssureur: especes ? 0 : total, modePatient: fac['modePaiement'], codesDuReferentiel: ref.codesModesPaiement),
    operateur: operateur,
    reference: '${fac['codeMecefDgi'] ?? ''}'.isEmpty ? null : '${fac['codeMecefDgi']}',
  );
}

/// TRANSMET UN AVOIR comme FACTURE D'AVOIR à l'API e-MECeF (deux temps) : l'avoir d'une facture NORMALISÉE reçoit SON PROPRE code MECeF/DGI. Tant que rien n'est rendu, l'avoir
/// reste « en attente » (ou « rejeté » quand la DGI refuse), avec le motif : il ne se dit jamais « transmis ». Ne fait rien (`ignoree`) pour un avoir hors registre fiscal
/// (`sans_objet`), déjà certifié, archivé, module fermé ou hors mode e-MECeF. Chaque étape s'écrit au journal fiscal (type « avoir »).
Future<ResultatTransmissionEmecef> transmettreAvoirEmecef(Magasin m, String avoirId, {required DateTime maintenant, d.AdaptateurMecefDgi? adaptateur, http.Client? client}) async {
  final col = m.collection('avoirs');
  final avoir = col.parId(avoirId);
  if (avoir == null) return const ResultatTransmissionEmecef.refus(d.RefusMecef('AVOIR_INTROUVABLE', 'L’avoir demandé n’existe pas.', 'Choisir un avoir du registre.'));
  if (avoir['statut'] == 'archive' || !const ['en_attente', 'rejete'].contains(avoir['statutMecef']) || '${avoir['numeroMecef'] ?? ''}'.isNotEmpty) return const ResultatTransmissionEmecef.ignoree();
  if (!d.fermeturesEnVigueur(m.collection('modulesActifs').toutes).mecefEnService) return const ResultatTransmissionEmecef.ignoree();
  if (adaptateur == null && modeMecefDuPoste(m, maintenant) != 'emecef') return const ResultatTransmissionEmecef.ignoree();
  final config = configEmecefDuPoste(m, maintenant);
  final reference = '${avoir['reference'] ?? avoir['id']}';
  void attente(d.RefusMecef r, {String statut = 'en_attente'}) {
    final motif = d.epurerJeton(r.motif, config.jeton);
    col.mettreAJour(avoirId, {'statutMecef': statut, 'codeRetour': r.code, 'motifRefusMecef': motif, 'modeMecef': 'emecef'});
    m.journaliser('Transmission e-MECeF de l’avoir non aboutie', 'MECEF', 'avoir', reference, {'statutMecef': avoir['statutMecef']}, {'statutMecef': statut, 'code': r.code, 'motif': motif});
    journaliserEvenementFiscal(m, type: jfAvoir, facture: reference, resultat: statut == 'rejete' ? 'rejeté : ${r.code}' : 'non abouti : ${r.code}', detail: motif, jeton: config.jeton, maintenant: maintenant);
  }

  final fac = m.collection('factures').parId(avoir['factureId']) ?? m.collection('factures').toutes.where((f) => f['numero'] == avoir['factureNumero']).firstOrNull;
  if (fac == null || !d.porteBlocFiscal(fac) || '${fac['codeMecefDgi'] ?? ''}'.isEmpty) {
    final r = d.RefusMecef('AVOIR_SANS_REFERENCE_MECEF', 'La facture ${avoir['factureNumero'] ?? ''} de l’avoir $reference ne porte pas de code MECeF/DGI : la facture d’avoir ne peut pas la référencer.',
        'Normaliser d’abord la facture (« Retransmettre »), puis retransmettre l’avoir.');
    attente(r);
    return ResultatTransmissionEmecef.refus(r);
  }
  final ref = d.ReferentielEmcf.enVigueur(m.collection('referentielsEmcf').actives, d.parametreDateIso(maintenant));
  final refConfig = config.refus;
  if (adaptateur == null && refConfig != null) {
    attente(refConfig);
    return ResultatTransmissionEmecef.refus(refConfig);
  }
  final ad = adaptateur ?? adaptateurEmecefDuPoste(m, maintenant, config, client: client);
  if (ad == null || ref == null) {
    attente(_refusReferentiel);
    return const ResultatTransmissionEmecef.refus(_refusReferentiel);
  }
  try {
    var uid = '${avoir['uidMecef'] ?? ''}';
    final expiree = uid.isNotEmpty &&
        avoir['etapeMecef'] == 'ouverte' &&
        d.mecefDemandeOuverteExpiree(ouverteLe: avoir['ouverteLeMecef'], maintenant: maintenant, delaiSecondes: config.delaiConfirmationSecondes);
    if (d.mecefDemandeOuverteDUnAutrePoste(avoir, m.poste) && !expiree) {
      final r = d.RefusMecef(d.mecefCodeDemandeAutrePosteEnCours, 'L’avoir $reference est en cours de transmission par le poste ${avoir['posteDemandeMecef']} : ce poste ne le confirme pas.',
          'Attendre la fin de cette transmission (au plus ${config.delaiConfirmationSecondes} s), puis retransmettre.');
      return ResultatTransmissionEmecef.refus(r);
    }
    if (uid.isEmpty || avoir['etapeMecef'] != 'ouverte' || expiree) {
      final demande = demandeEmecefDAvoir(avoir, fac, config, ref, m.utilisateur);
      journaliserEvenementFiscal(m,
          type: jfAvoir,
          facture: reference,
          resultat: 'demandé',
          detail: 'Facture d’avoir de ${fac['numero']} (référence ${fac['codeMecefDgi']})${expiree ? ' (la demande précédente a expiré chez la DGI : nouvelle demande)' : ''}',
          jeton: config.jeton,
          maintenant: maintenant);
      final ouverte = await ad.avoir(demande);
      uid = ouverte.uid;
      col.mettreAJour(avoirId, {'uidMecef': uid, 'etapeMecef': 'ouverte', 'ouverteLeMecef': maintenant.toIso8601String(), 'posteDemandeMecef': m.poste}, journaliser: false);
      final ecart = d.mecefControlerTotaux(demande, ouverte);
      if (ecart != null) {
        await _annulerDemandeOuverte(m, 'avoirs', avoirId, uid, ad, numero: reference, jeton: config.jeton, maintenant: maintenant, avoir: true);
        attente(ecart, statut: 'rejete');
        return ResultatTransmissionEmecef.refus(ecart);
      }
    }
    final e = await ad.finaliser(uid);
    final champs = d.mecefChampsApresConfirmation(e, uid: uid, maintenantIso: maintenant.toIso8601String(), poste: m.poste, posteLibelle: m.etiquettePoste);
    jfNoterNimSiChange(m, e.nim, facture: reference, jeton: config.jeton, maintenant: maintenant);
    col.mettreAJour(avoirId, {...champs, 'mecefSimule': e.simulation, 'etapeMecef': null, 'referenceMecefOrigine': fac['codeMecefDgi'], 'normalisePar': m.utilisateur, 'modeMecef': 'emecef'});
    m.journaliser('Avoir normalisé e-MECeF', 'MECEF', 'avoir', reference, {'statutMecef': avoir['statutMecef']}, {'statutMecef': 'valide', 'nim': e.nim, 'code': e.codeMecefDgi, 'referenceOrigine': fac['codeMecefDgi']});
    journaliserEvenementFiscal(m, type: jfAvoir, facture: reference, codeMecef: e.codeMecefDgi, nim: e.nim, resultat: 'validé', detail: 'Avoir de ${fac['numero']}${e.simulation ? ' — SIMULATION : valeurs non fiscales' : ''}', jeton: config.jeton, maintenant: maintenant);
    return ResultatTransmissionEmecef.ok(e.nim, e.codeMecefDgi);
  } on d.ErreurMecef catch (e) {
    attente(e.refus, statut: e.refus.code == d.mecefCodeRefusDgi && !(d.mecefErreurEmcf(e.codeDgi)?.fileSaturee ?? false) ? 'rejete' : 'en_attente');
    // Erreur « 20 » : la demande ouverte n'existe plus chez la DGI ; la reprise en ouvrira une nouvelle.
    if (d.mecefErreurEmcf(e.codeDgi)?.demandePerdue ?? false) col.mettreAJour(avoirId, {'etapeMecef': 'perdue'}, journaliser: false);
    return ResultatTransmissionEmecef.refus(e.refus);
  } catch (e) {
    final r = d.RefusMecef('MECEF_ERREUR_TRANSMISSION', d.epurerJeton('$e', config.jeton), 'Réessayer : l’avoir reste pro-forma.');
    attente(r);
    return ResultatTransmissionEmecef.refus(r);
  }
}

/// Transmet TOUS les avoirs en attente de certification (rattrapage : après la normalisation d'une facture, à l'ouverture du registre des avoirs). Rend le nombre d'avoirs certifiés.
Future<int> transmettreAvoirsEnAttente(Magasin m, {required DateTime maintenant, d.AdaptateurMecefDgi? adaptateur, http.Client? client}) async {
  var n = 0;
  final ids = [
    for (final a in m.collection('avoirs').actives)
      if (a['statutMecef'] == 'en_attente' && '${a['numeroMecef'] ?? ''}'.isEmpty) '${a['id']}'
  ];
  for (final id in ids) {
    if ((await transmettreAvoirEmecef(m, id, maintenant: maintenant, adaptateur: adaptateur, client: client)).ok) n++;
  }
  return n;
}
