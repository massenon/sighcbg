import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:cryptography/cryptography.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../donnees/gestes_magasin.dart';
import '../donnees/magasin.dart';
import 'service_parametres.dart';
import 'profil_poste.dart';

/// AUTHENTIFICATION LOCALE DU POSTE (A5, décision de la Direction du 31/10/2026).
///
/// Le mot de passe est haché en ARGON2ID (paquet `cryptography`, implémentation Dart pure, aucun binaire natif) avec un SEL PAR COMPTE, et le haché vit dans
/// la collection technique `identifiants` : hash, sel, paramètres du calcul, dates, compteur d'échecs. JAMAIS le mot de passe : ni dans la fiche, ni dans
/// le journal d'audit (RG-12 y inscrit le geste, jamais la valeur), ni dans le jeu de démonstration, ni dans un export.
///
/// La collection est tenue par le magasin comme les autres ; la base locale chiffrée (plan S4) viendra derrière la même interface. Tant qu'elle n'est pas
/// là, le magasin est en mémoire et les identifiants ne survivent pas au processus : le poste ré-amorce alors son administrateur au démarrage suivant.
class ServiceIdentifiants {
  ServiceIdentifiants._(this._magasin);

  final Magasin _magasin;

  static final Expando<ServiceIdentifiants> _services = Expando<ServiceIdentifiants>('ServiceIdentifiants');

  /// Le service d'un magasin (un seul par magasin).
  static ServiceIdentifiants de(Magasin m) => _services[m] ??= ServiceIdentifiants._(m);

  /// Paramètres d'Argon2id appliqués aux NOUVEAUX hachés. Une suite de tests les RÉDUIT (`AccParametresHachage.tests`) pour rester rapide ; la production
  /// garde [AccParametresHachage.production]. La fiche garde ceux de sa création : un haché ancien reste vérifiable quand on durcit les paramètres.
  static AccParametresHachage parametres = AccParametresHachage.production;

  /// Le mot de passe provisoire de l'administrateur initial, à AFFICHER sur l'écran de connexion jusqu'à ce que l'administrateur ouvre sa session (ou que
  /// le poste s'arrête). Posé par `main` après [amorcerAdministrateur] ; jamais écrit ailleurs qu'en mémoire.
  static ProvisoireAdmin? provisoireAffiche;

  /// Source d'aléa du sel et des mots de passe provisoires : cryptographiquement sûre. Un test peut y poser une graine pour rejouer un tirage.
  static math.Random Function() aleatoire = math.Random.secure;

  CollectionMagasin get _col => _magasin.collection('identifiants');

  /// Le compte possède-t-il un mot de passe défini ?
  bool possede(String utilisateurId) => _col.parId(utilisateurId) != null;

  /// La fiche (sans secret exploitable hors du poste) : pour les tests et l'administration (dates, échecs, verrou), jamais pour l'affichage du haché.
  Fiche? fiche(String utilisateurId) => _col.parId(utilisateurId);

  /// Le calcul d'Argon2id (plusieurs Mio de mémoire, en Dart pur) tourne HORS du fil de l'interface (11/12/2026) : sur un poste lent, il figeait l'écran de connexion.
  Future<List<int>> _deriver(String mot, List<int> sel, AccParametresHachage p) {
    final (memoire, iterations, parallelisme, longueur) = (p.memoireKio, p.iterations, p.parallelisme, p.longueur);
    return Isolate.run(() async {
      final algo = Argon2id(parallelism: parallelisme, memory: memoire, iterations: iterations, hashLength: longueur);
      final cle = await algo.deriveKeyFromPassword(password: mot, nonce: sel);
      return cle.extractBytes();
    });
  }

  List<int> _tirerSel() {
    final a = aleatoire();
    return [for (var i = 0; i < accLongueurSel; i++) a.nextInt(256)];
  }

  /// Comparaison en temps CONSTANT (la durée ne dit pas à partir de quel octet les deux hachés diffèrent).
  static bool _egaux(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var d = 0;
    for (var i = 0; i < a.length; i++) {
      d |= a[i] ^ b[i];
    }
    return d == 0;
  }

  /// Définit (ou remplace) le mot de passe d'un compte. Aucun contrôle de politique ici : l'appelant l'applique AVANT (`accControlerNouveauMotDePasse`),
  /// parce que le mot de passe provisoire généré et la saisie d'un agent n'ont pas la même source d'erreur. Lève le verrou et remet les échecs à zéro.
  /// [doitChanger] : changement obligatoire à la première connexion (mot de passe provisoire).
  Future<void> definir(String utilisateurId, String motDePasse, {required String par, required bool doitChanger, required DateTime maintenant}) async {
    final p = parametres;
    final sel = _tirerSel();
    final hash = await _deriver(motDePasse, sel, p);
    final fiche = accFicheIdentifiant(
        utilisateurId: utilisateurId,
        hash: base64.encode(hash),
        sel: base64.encode(sel),
        parametres: p,
        maintenant: maintenant,
        definiPar: par,
        doitChanger: doitChanger,
        renouvellementJours: seuilClinique(_magasin, cleRenouvellementMotDePasse, maintenant));
    final existante = _col.parId(utilisateurId);
    if (existante == null) {
      _col.inserer(fiche, prefixe: 'IDF');
    } else {
      _col.mettreAJour(utilisateurId, fiche);
    }
    // Le compte se rouvre : le compteur d'échecs affiché à l'administrateur repart de zéro.
    final compte = _magasin.collection('utilisateurs').parId(utilisateurId);
    if (compte != null) _magasin.collection('utilisateurs').mettreAJour(utilisateurId, {'echecs': 0});
    _magasin.journaliser(existante == null ? 'Mot de passe défini' : 'Mot de passe changé', 'M14', 'Identifiant', utilisateurId, null,
        {'doitChanger': doitChanger, 'algorithme': 'argon2id'});
  }

  /// L'EMPREINTE d'un mot de passe (Argon2id, sel tiré ici, paramètres en vigueur), SANS rien ranger : ce que transporte une demande d'accès (24/11/2026). Jamais le mot de passe.
  Future<Map<String, Object?>> empreinteMotDePasse(String motDePasse) async {
    final p = parametres;
    final sel = _tirerSel();
    final hash = await _deriver(motDePasse, sel, p);
    return {...p.toJson(), 'hash': base64.encode(hash), 'sel': base64.encode(sel)};
  }

  /// Vérifie un mot de passe contre le haché du compte. `true` ou `false`, sans effet de bord (le compteur d'échecs est tenu par [verifier]).
  Future<bool> _correspond(Fiche f, String motDePasse) async {
    final p = AccParametresHachage.depuisFiche(f);
    final calcule = await _deriver(motDePasse, base64.decode('${f['sel']}'), p);
    return _egaux(calcule, base64.decode('${f['hash']}'));
  }

  /// Contrôle, SANS rien modifier, qu'un mot de passe est celui du compte (changement de mot de passe : « le mot de passe actuel est vérifié »).
  Future<bool> motDePasseActuel(String utilisateurId, String motDePasse) async {
    final f = _col.parId(utilisateurId);
    if (f == null) return false;
    return _correspond(f, motDePasse);
  }

  /// Le HACHÉ factice d'un identifiant inconnu : on dépense le même temps de calcul, pour que la durée de la réponse ne distingue pas un identifiant
  /// inconnu d'un mot de passe erroné.
  Future<void> _leurre(String motDePasse) async {
    await _deriver(motDePasse, List<int>.filled(accLongueurSel, 7), parametres);
  }

  /// LA CONNEXION. Ordre des contrôles :
  ///  1. identifiant inconnu → refus générique (même message, même durée qu'un mot de passe erroné) ;
  ///  2. compte sans mot de passe défini → refus générique, motif nommé au journal ;
  ///  3. compte verrouillé → refus NOMMÉ (l'agent doit savoir pourquoi et jusqu'à quand), sans comparer le mot de passe ;
  ///  4. mot de passe erroné → échec compté ; au seuil, le verrou se pose (RG-12 : chaque tentative est écrite dans `tentativesConnexion`) ;
  ///  5. mot de passe juste → le compteur retombe, puis les contrôles d'état du compte (archivé, rôle archivé) par [accEvaluer].
  /// Rend la décision à afficher, et si le changement du mot de passe est obligatoire.
  Future<ResultatConnexion> verifier({
    required String identifiant,
    required String motDePasse,
    required Set<String> rolesArchives,
    required String Function(String role) libelleRole,
    required DateTime maintenant,
    String poste = 'Écran de connexion',
  }) async {
    final id = identifiant.trim();
    final comptes = _magasin.collection('utilisateurs').toutes;
    final decision = accEvaluer(
        identifiant: id,
        utilisateurs: comptes,
        rolesArchives: rolesArchives,
        libelleRole: libelleRole,
        personnel: _magasin.collection('personnel').actives,
        soignants: _magasin.collection('soignants').actives);
    final compte = comptes.where((u) => '${u['identifiant']}' == id).firstOrNull;
    if (compte == null) {
      await _leurre(motDePasse);
      _ecrireTentative(id, decision, maintenant, poste);
      return ResultatConnexion(decision: decision, motifJournal: decision.motif);
    }
    final cle = '${compte['id'] ?? id}';
    // LA PREMIÈRE CONNEXION PAR LE CODE D'APPAIRAGE (Direction, 24/11/2026) : sur un poste attribué, le premier secret de l'utilisateur attribué est le code d'appairage (valable
    // une fois, gardé ici sous forme d'EMPREINTE seulement). Reconnu, il ouvre le changement OBLIGATOIRE du mot de passe ; consommé, il est refusé en le nommant.
    final premiere = await _premiereConnexion(compte: compte, cle: cle, identifiant: id, saisie: motDePasse, decision: decision, maintenant: maintenant, poste: poste);
    if (premiere != null) return premiere;
    final f = _col.parId(cle);
    if (f == null) {
      await _leurre(motDePasse);
      final d = const AccDecision(AccIssue.refuse, message: accMessageRefus, motif: accMotifSansIdentifiant);
      _ecrireTentative(id, AccDecision(AccIssue.refuse, compte: decision.compte, message: d.message, motif: d.motif), maintenant, poste);
      return ResultatConnexion(decision: d, motifJournal: accMotifSansIdentifiant);
    }
    final fin = _verrouActif(maintenant) ? accVerrouJusqua(f, maintenant) : null;
    if (fin != null) {
      final d = AccDecision(AccIssue.refuse, compte: decision.compte, message: accMessageVerrou(fin), motif: accMotifCompteVerrouille);
      _ecrireTentative(id, d, maintenant, poste);
      return ResultatConnexion(decision: d, verrouJusqua: fin, motifJournal: accMotifCompteVerrouille);
    }
    final bon = await _correspond(f, motDePasse);
    if (!bon) {
      final r = accApresEchec(f, maintenant, dureeVerrou: Duration(minutes: seuilClinique(_magasin, cleDureeVerrouCompte, maintenant)));
      _col.mettreAJour(cle, r.patch);
      if (_verrouActif(maintenant)) _magasin.collection('utilisateurs').mettreAJour(cle, {'echecs': ((compte['echecs'] is num ? compte['echecs'] as num : 0).toInt()) + 1});
      final DateTime? fin2 = r.verrouille ? DateTime.parse('${r.patch['verrouJusqua']}') : null;
      final d = AccDecision(AccIssue.refuse,
          compte: decision.compte,
          message: fin2 != null ? accMessageVerrou(fin2) : accMessageRefus,
          motif: fin2 != null ? accMotifVerrouPose : accMotifMotDePasseErrone);
      _ecrireTentative(id, d, maintenant, poste);
      return ResultatConnexion(decision: d, verrouJusqua: fin2, motifJournal: d.motif);
    }
    if (accTemporairePerime(f, maintenant)) {
      // Le mot de passe est juste mais son délai de 24 h est passé : refus NOMMÉ (l'agent doit savoir quoi faire), tentative écrite (RG-12).
      const d = AccDecision(AccIssue.refuse, message: accMessageTemporairePerime, motif: accMotifTemporairePerime);
      _ecrireTentative(id, AccDecision(AccIssue.refuse, compte: decision.compte, message: d.message, motif: d.motif), maintenant, poste);
      return const ResultatConnexion(decision: d, motifJournal: accMotifTemporairePerime);
    }
    // POSTE ATTRIBUÉ (24/11/2026) : un poste dont le code d'appairage a été attribué à un utilisateur système n'ouvre de session QUE pour lui. Refus NOMMÉ, tentative écrite (RG-12) ;
    // le compteur d'échecs ne bouge pas (le mot de passe était juste).
    final horsAttribution = decision.accepte ? appRefusSessionPoste(utilisateurAttribue: UtilisateurPosteCourant.valeur.value, compteId: cle) : null;
    if (horsAttribution != null) {
      final d = AccDecision(AccIssue.refuse, compte: decision.compte, message: '${horsAttribution.motif} ${horsAttribution.geste}.', motif: 'Poste attribué à un autre utilisateur système');
      _ecrireTentative(id, d, maintenant, poste);
      return ResultatConnexion(decision: d, motifJournal: d.motif);
    }
    _col.mettreAJour(cle, accApresSucces(maintenant));
    if (decision.accepte) {
      _magasin.collection('utilisateurs').mettreAJour(cle, {'echecs': 0, 'dernierAcces': maintenant.toIso8601String().substring(0, 10)});
    } else {
      // Mot de passe juste mais compte ou rôle archivé : refus nommé (RG-14), tentative écrite.
      _ecrireTentative(id, decision, maintenant, poste);
    }
    return ResultatConnexion(
        decision: decision, doitChanger: decision.accepte && accChangementObligatoire(f, maintenant), motifJournal: decision.motif);
  }

  // --- LE CODE D'APPAIRAGE, PREMIER SECRET DE L'UTILISATEUR ATTRIBUÉ (Direction, 24/11/2026) ------------------------------------------------------------------------
  /// La collection LOCALE de l'empreinte du code d'appairage (une fiche `CAP-<compte>`) : jamais synchronisée (elle n'est dans aucune liste de collections qui voyagent), jamais
  /// le code en clair. Elle est retirée quand l'attribution change.
  static const String collectionCodesAppairage = 'codesAppairage';
  CollectionMagasin get _codes => _magasin.collection(collectionCodesAppairage);
  static String _idCode(String utilisateurId) => 'CAP-$utilisateurId';

  /// Le code saisi à « Rejoindre une clinique », normalisé comme la mère l'émet (majuscules, sans espaces autour).
  static String normaliserCode(String saisie) => saisie.trim().toUpperCase();

  /// Range l'EMPREINTE Argon2id du code d'appairage attribué à [utilisateurId] (au rattachement du poste). Le code lui-même n'est gardé nulle part.
  Future<void> poserCodeAppairage(String utilisateurId, String code, {required DateTime maintenant}) async {
    if (utilisateurId.isEmpty || code.trim().isEmpty) return;
    final p = parametres;
    final sel = _tirerSel();
    final hash = await _deriver(normaliserCode(code), sel, p);
    final fiche = <String, Object?>{
      'id': _idCode(utilisateurId),
      'utilisateurId': utilisateurId,
      'hash': base64.encode(hash),
      'sel': base64.encode(sel),
      'memoireKio': p.memoireKio,
      'iterations': p.iterations,
      'parallelisme': p.parallelisme,
      'longueur': p.longueur,
      'poseLe': maintenant.toIso8601String(),
      'consommeLe': null,
    };
    if (_codes.parId(fiche['id']) == null) {
      _codes.ajouterSansJournal(fiche);
    } else {
      _codes.appliquerDistante(fiche);
    }
    // Le journal dit le GESTE, jamais le code (RG-12).
    _magasin.journaliser('Code d’appairage gardé pour la première connexion', 'M14', 'Identifiant', utilisateurId, null, {'empreinte': 'argon2id'});
  }

  /// RÉATTRIBUTION DU POSTE (Direction, 24/11/2026) : range l'EMPREINTE du code de première connexion que la MÈRE a émise pour le nouvel utilisateur (elle seule a vu le code, affiché une fois à
  /// sa console). Rien n'est fait si cette empreinte est déjà rangée (même référence) : un code consommé ne redevient jamais valable. Rend vrai quand l'empreinte vient d'être rangée.
  bool poserEmpreinteCodeAppairage(Map<String, Object?> e, {required DateTime maintenant}) {
    final u = '${e['utilisateurId'] ?? ''}'.trim();
    if (u.isEmpty || '${e['hash'] ?? ''}'.isEmpty || '${e['sel'] ?? ''}'.isEmpty) return false;
    final actuelle = _codes.parId(_idCode(u));
    if (actuelle != null && '${actuelle['ref'] ?? ''}' == '${e['ref'] ?? ''}') return false;
    final fiche = <String, Object?>{
      'id': _idCode(u),
      'utilisateurId': u,
      'hash': e['hash'],
      'sel': e['sel'],
      'memoireKio': e['memoireKio'],
      'iterations': e['iterations'],
      'parallelisme': e['parallelisme'],
      'longueur': e['longueur'],
      'poseLe': e['poseLe'] ?? maintenant.toIso8601String(),
      'ref': e['ref'],
      'origine': 'reattribution',
      'consommeLe': null,
    };
    if (actuelle == null) {
      _codes.ajouterSansJournal(fiche);
    } else {
      _codes.appliquerDistante(fiche);
    }
    _magasin.journaliser('Code de première connexion reçu de la mère (réattribution du poste)', 'M14', 'Identifiant', u, null, {'empreinte': 'argon2id'});
    return true;
  }

  /// Le code d'appairage de [utilisateurId] attend-il encore la première connexion (empreinte gardée, non consommée) ?
  bool codeAppairageEnAttente(String utilisateurId) {
    final f = _codes.parId(_idCode(utilisateurId));
    return f != null && f['consommeLe'] == null;
  }

  /// Le code a servi : la première session est ouverte et le mot de passe est défini. Il ne vaudra plus (CODE_DEJA_UTILISE) ; son empreinte reste pour le reconnaître et le dire.
  void consommerCodeAppairage(String utilisateurId, {required DateTime maintenant}) {
    final f = _codes.parId(_idCode(utilisateurId));
    if (f == null || f['consommeLe'] != null) return;
    _codes.appliquerDistante({...f, 'consommeLe': maintenant.toIso8601String()});
    _magasin.journaliser('Première connexion par le code d’appairage', 'M14', 'Identifiant', utilisateurId, null, {'codeConsomme': true});
  }

  /// UN POSTE ATTRIBUÉ NE GARDE QUE LE COMPTE DE SON UTILISATEUR (Direction, 24/11/2026) : les fiches de compte, les empreintes de mot de passe et les codes d'appairage d'un autre
  /// compte quittent le poste (reçus avant ce lot, ou avant un changement d'attribution). Retrait LOCAL, sans opération de synchronisation : la mère garde tout. Rend le nombre de fiches
  /// retirées ; rien pour un poste partagé.
  int retirerComptesEtrangers(String? utilisateurAttribue) {
    final a = (utilisateurAttribue ?? '').trim();
    if (a.isEmpty) return 0;
    var n = 0;
    for (final (nom, garder) in [
      (uaCollectionComptes, (Fiche f) => '${f['id']}' == a),
      (uaCollectionEmpreintes, (Fiche f) => '${f['id']}' == a),
      (collectionCodesAppairage, (Fiche f) => '${f['id']}' == _idCode(a)),
    ]) {
      final col = _magasin.collection(nom);
      final gardees = [for (final f in col.toutes) if (garder(f)) f];
      if (gardees.length == col.toutes.length) continue;
      n += col.toutes.length - gardees.length;
      col.remplacerContenu(gardees);
    }
    if (n > 0) _magasin.journaliser('Comptes étrangers retirés du poste attribué', 'M14', 'Poste', a, null, {'fichesRetirees': n});
    return n;
  }

  /// Le chemin du code d'appairage à la connexion : `null` quand le chemin ordinaire s'applique (poste partagé, autre compte, code absent, saisie qui n'est pas le code alors
  /// qu'un mot de passe existe) ; sinon la décision à rendre (première connexion, ou refus nommé écrit dans `tentativesConnexion`).
  /// Le verrou après échecs est-il en vigueur ? Non quand la durée réglée est 0 : un verrou posé avant ce réglage est alors ignoré.
  bool _verrouActif(DateTime maintenant) => seuilClinique(_magasin, cleDureeVerrouCompte, maintenant) > 0;

  Future<ResultatConnexion?> _premiereConnexion(
      {required Map<String, Object?> compte, required String cle, required String identifiant, required String saisie, required AccDecision decision, required DateTime maintenant, required String poste}) async {
    final attribue = UtilisateurPosteCourant.valeur.value;
    if (attribue == null || attribue != cle) return null;
    final fc = _codes.parId(_idCode(cle));
    if (fc == null) return null;
    final fin = _verrouActif(maintenant) ? accVerrouJusqua(fc, maintenant) : null;
    if (fin != null && fc['consommeLe'] == null) {
      final d = AccDecision(AccIssue.refuse, compte: decision.compte, message: accMessageVerrou(fin), motif: accMotifCompteVerrouille);
      _ecrireTentative(identifiant, d, maintenant, poste);
      return ResultatConnexion(decision: d, verrouJusqua: fin, motifJournal: accMotifCompteVerrouille);
    }
    final p = AccParametresHachage.depuisFiche(fc);
    final calcule = await _deriver(normaliserCode(saisie), base64.decode('${fc['sel']}'), p);
    final correspond = _egaux(calcule, base64.decode('${fc['hash']}'));
    final issue = uaIssueCode(codeConnu: true, consomme: fc['consommeLe'] != null, correspond: correspond, motDePasseDefini: _col.parId(cle) != null);
    switch (issue) {
      case UaIssueCode.cheminOrdinaire:
        return null;
      case UaIssueCode.premiereConnexion:
        if (!decision.accepte) {
          // Le code est juste, mais le compte ou son rôle est archivé : le refus de l'état du compte s'applique (RG-14), nommé.
          _ecrireTentative(identifiant, decision, maintenant, poste);
          return ResultatConnexion(decision: decision, motifJournal: decision.motif);
        }
        _codes.appliquerDistante({...fc, ...accApresSucces(maintenant)});
        return ResultatConnexion(decision: decision, doitChanger: true, premiereConnexion: true, motifJournal: 'Première connexion par le code d’appairage');
      case UaIssueCode.dejaUtilise:
        final r = uaRefus(uaCodeDejaUtilise);
        final d = AccDecision(AccIssue.refuse, compte: decision.compte, message: '${r.motif} ${r.geste}.', motif: r.code);
        _ecrireTentative(identifiant, d, maintenant, poste);
        return ResultatConnexion(decision: d, motifJournal: r.code);
      case UaIssueCode.invalide:
        final ap = accApresEchec(fc, maintenant, dureeVerrou: Duration(minutes: seuilClinique(_magasin, cleDureeVerrouCompte, maintenant)));
        _codes.appliquerDistante({...fc, ...ap.patch});
        final r = uaRefus(uaCodeAppairageInvalide);
        final DateTime? fin2 = ap.verrouille ? DateTime.parse('${ap.patch['verrouJusqua']}') : null;
        final d = AccDecision(AccIssue.refuse, compte: decision.compte, message: fin2 != null ? accMessageVerrou(fin2) : '${r.motif} ${r.geste}.', motif: fin2 != null ? accMotifVerrouPose : r.code);
        _ecrireTentative(identifiant, d, maintenant, poste);
        return ResultatConnexion(decision: d, verrouJusqua: fin2, motifJournal: d.motif);
    }
  }

  void _ecrireTentative(String identifiant, AccDecision d, DateTime maintenant, String poste) {
    _magasin.utilisateur = identifiant;
    _magasin
        .collection('tentativesConnexion')
        .inserer({...accTentative(identifiant: identifiant, decision: d, maintenant: maintenant), 'poste': poste}, prefixe: 'TNT');
  }

  /// BOOTSTRAP. À la première mise en service (aucun identifiant défini), le compte administrateur reçoit un mot de passe PROVISOIRE ALÉATOIRE, avec
  /// changement obligatoire. Il est rendu UNE fois à l'appelant, qui l'affiche à l'écran : il n'est ni dans le dépôt, ni dans un fichier, ni au journal.
  /// Rend `null` si le poste a déjà des identifiants, ou si le compte administrateur n'existe pas.
  Future<ProvisoireAdmin?> amorcerAdministrateur({required DateTime maintenant}) async {
    if (_col.toutes.isNotEmpty) return null;
    final admin = _magasin.collection('utilisateurs').toutes.where((u) => '${u['role']}' == 'admin' && '${u['statut'] ?? 'actif'}' == 'actif').firstOrNull;
    if (admin == null) return null;
    final mot = accGenererMotDePasseProvisoire(aleatoire());
    final cle = '${admin['id'] ?? admin['identifiant']}';
    await definir(cle, mot, par: 'Mise en service', doitChanger: true, maintenant: maintenant);
    return ProvisoireAdmin(identifiant: '${admin['identifiant']}', motDePasse: mot);
  }
}

/// LE CODE DE SECOURS DE L'ADMINISTRATEUR (PRD-POSTE-premiere-installation, EF-INST-09). Règles pures : `packages/domaine/lib/src/acces/acc_secours.dart`.
/// Seule l'EMPREINTE du code est gardée (collection `codesSecours`), jamais le code : un code perdu ne se retrouve pas.
extension SecoursAdministrateur on ServiceIdentifiants {
  CollectionMagasin get _codes => _magasin.collection('codesSecours');
  CollectionMagasin get _etatChemin => _magasin.collection('etatSecours');

  /// Le compte a-t-il un code de secours utilisable ?
  bool secoursDisponible(String utilisateurId) => accSecoursUtilisable(_codes.parId('SEC-$utilisateurId'));

  /// Engendre un NOUVEAU code de secours pour l'administrateur (le précédent, s'il y en avait un, cesse de valoir) et le rend à l'affichage, groupé par cinq.
  /// Il ne sera plus jamais relisible : l'appelant l'affiche UNE fois.
  Future<String> genererCodeSecours(String utilisateurId, {required String par, required DateTime maintenant}) async {
    final code = accGenererCodeSecours(ServiceIdentifiants.aleatoire());
    final sel = _tirerSel();
    final hash = await _deriver(code, sel, ServiceIdentifiants.parametres);
    final fiche = accFicheSecours(
        utilisateurId: utilisateurId,
        hash: base64.encode(hash),
        sel: base64.encode(sel),
        parametres: ServiceIdentifiants.parametres,
        maintenant: maintenant,
        creePar: par);
    if (_codes.parId(fiche['id']) == null) {
      _codes.inserer(fiche, prefixe: 'SEC');
    } else {
      _codes.mettreAJour(fiche['id'], fiche);
    }
    // Le journal dit le GESTE, jamais le code (RG-12).
    _magasin.journaliser('Code de secours généré', 'M14', 'Identifiant', utilisateurId, null, null);
    return accFormaterCodeSecours(code);
  }

  /// « J'ai perdu mon mot de passe administrateur » : identifiant + code de secours + nouveau mot de passe. Un essai faux (identifiant inconnu, compte qui n'est
  /// pas administrateur, code faux ou déjà consommé) coûte le même temps de calcul, compte pareil, et reçoit LE MÊME message. Au cinquième, le chemin est
  /// bloqué quinze minutes. La politique du mot de passe est contrôlée AVANT de consommer le code : un mot de passe refusé ne brûle pas le code.
  Future<ResultatSecours> recuperer({
    required String identifiant,
    required String code,
    required String nouveau,
    required String confirmation,
    required DateTime maintenant,
  }) async {
    final etat = _etatChemin.parId('CHEMIN') ?? <String, Object?>{};
    final bloque = accSecoursBloqueJusqua(etat, maintenant);
    if (bloque != null) {
      return ResultatSecours.refus(accMessageSecoursBloque(bloque), bloqueJusqua: bloque);
    }
    final id = identifiant.trim();
    final compte = _magasin.collection('utilisateurs').toutes.where((u) => '${u['identifiant']}' == id && '${u['statut'] ?? 'actif'}' == 'actif').firstOrNull;
    final fiche = compte == null ? null : _codes.parId('SEC-${compte['id'] ?? id}');
    final valide = compte != null &&
        accSecoursPourRole('${compte['role']}') &&
        accSecoursUtilisable(fiche) &&
        accCodeSecoursBienForme(code);
    var bon = false;
    if (valide) {
      final p = AccParametresHachage.depuisFiche(fiche!);
      final calcule = await _deriver(accNormaliserCodeSecours(code), base64.decode('${fiche['sel']}'), p);
      bon = ServiceIdentifiants._egaux(calcule, base64.decode('${fiche['hash']}'));
    } else {
      await _leurre(code); // même durée qu'un vrai contrôle
    }
    if (!bon) {
      final dureeBlocage = Duration(minutes: seuilClinique(_magasin, cleDureeBlocageSecours, maintenant));
      final r = accSecoursApresEchec(etat, maintenant, dureeBlocage: dureeBlocage);
      _ecrireEtat({...etat, ...r.patch});
      _magasin.utilisateur = id.isEmpty ? 'Inconnu' : id;
      _magasin.collection('tentativesConnexion').inserer({
        'identifiant': id,
        'nom': '${compte?['nomComplet'] ?? id}',
        'role': '${compte?['role'] ?? '—'}',
        'motif': 'Code de secours refusé',
        'horodatage': maintenant.toIso8601String(),
        'poste': 'Récupération administrateur',
        'traitee': false,
      }, prefixe: 'TNT');
      final fin = r.bloque ? maintenant.add(dureeBlocage) : null;
      return ResultatSecours.refus(fin != null ? accMessageSecoursBloque(fin) : accMessageSecoursRefus, bloqueJusqua: fin);
    }
    final refusPolitique = accControlerNouveauMotDePasse(nouveau, confirmation, identifiant: id);
    if (refusPolitique != null) return ResultatSecours.refus(refusPolitique, codeBon: true);
    final cle = '${compte!['id'] ?? id}';
    await definir(cle, nouveau, par: 'Code de secours', doitChanger: false, maintenant: maintenant);
    _codes.mettreAJour(fiche!['id'], {'consommeLe': maintenant.toIso8601String()});
    _ecrireEtat({...etat, ...accSecoursApresSucces()});
    _magasin.journaliser('Récupération administrateur', 'M14', 'Identifiant', cle, null, {'codeConsomme': true});
    final nouveauCode = await genererCodeSecours(cle, par: 'Récupération administrateur', maintenant: maintenant);
    return ResultatSecours.ok(nouveauCode);
  }


  /// RÉINITIALISATION PAR UN ADMINISTRATEUR (EF-INST-09). Le moteur décide qui peut ([accRefusReinitialisation]) : masquer un bouton ne protège rien. Rend le mot
  /// de passe TEMPORAIRE (14 caractères, valable 24 h), à afficher UNE fois ; le compte devra le remplacer à sa prochaine connexion, et ses sessions ouvertes
  /// sont CLÔTURÉES (la clôture se voit au registre des sessions). Le journal dit le geste (qui, quel compte, quand), jamais le mot de passe. Le haché de l'ancien
  /// mot de passe est gardé pour refuser qu'il soit remis tel quel (`precedentHash`) ; il disparaît au prochain changement.
  Future<ResultatReinit> reinitialiser({
    required String cibleId,
    required String acteurRole,
    required String acteurId,
    required String acteurNom,
    required DateTime maintenant,
    bool acteurSuper = false,
    bool cibleSuper = false,
  }) async {
    final refus = accRefusReinitialisation(
        acteurRole: acteurRole, acteurId: acteurId, cibleId: cibleId, acteurSuper: acteurSuper, cibleSuper: cibleSuper, gestes: gestesDuMagasin(_magasin));
    if (refus != null) return ResultatReinit.refus(refus);
    final compte = _magasin.collection('utilisateurs').parId(cibleId);
    if (compte == null || '${compte['statut'] ?? 'actif'}' != 'actif') {
      return const ResultatReinit.refus(RefusReinit('reinit_compte_inconnu', 'Ce compte n’existe pas ou est archivé.', 'Actualiser la liste des comptes.'));
    }
    // Copie AVANT `definir` : la fiche du magasin est mise à jour sur place, le haché d'avant serait perdu.
    final ancienne = _col.parId(cibleId);
    final ancien = ancienne == null ? null : <String, Object?>{...ancienne};
    final temporaire = accGenererMotDePasseTemporaire(ServiceIdentifiants.aleatoire());
    final validiteTemporaire = Duration(hours: seuilClinique(_magasin, cleValiditeMotDePasseTemporaire, maintenant));
    await definir(cibleId, temporaire, par: acteurNom, doitChanger: true, maintenant: maintenant);
    _col.mettreAJour(cibleId, {
      'temporaireJusqua': accEcheanceTemporaire(maintenant, validite: validiteTemporaire).toIso8601String(),
      if (ancien != null) ...{
        'precedentHash': ancien['hash'],
        'precedentSel': ancien['sel'],
        'precedentParametres': {for (final k in ['memoireKio', 'iterations', 'parallelisme', 'longueur']) k: ancien[k]},
      },
    });
    var fermees = 0;
    final sessions = _magasin.collection('sessionsUtilisateur');
    for (final f in sessions.actives.where((f) => '${f['identifiant']}' == '${compte['identifiant']}' && '${f['etat']}' != 'cloturee').toList()) {
      sessions.mettreAJour(f['id'], {
        'etat': 'cloturee',
        'clotureLe': maintenant.toIso8601String(),
        'cloturePar': acteurNom,
        'clotureParIdentifiant': acteurId,
        'clotureMotif': 'Mot de passe réinitialisé',
        'cloturePropre': false,
      });
      fermees++;
    }
    _magasin.journaliser('Mot de passe réinitialisé', 'M14', 'Identifiant', cibleId, null, {'par': acteurNom, 'sessionsFermees': fermees});
    return ResultatReinit.ok(temporaire, accEcheanceTemporaire(maintenant, validite: validiteTemporaire));
  }

  /// Le mot de passe proposé est-il celui d'AVANT la réinitialisation ? (refusé au changement obligatoire.) Faux si aucun précédent n'est gardé.
  Future<bool> memeQuePrecedent(String utilisateurId, String motDePasse) async {
    final f = _col.parId(utilisateurId);
    if (f == null || f['precedentHash'] == null || f['precedentSel'] == null) return false;
    final pr = (f['precedentParametres'] is Map) ? (f['precedentParametres'] as Map).cast<String, Object?>() : <String, Object?>{};
    final calcule = await _deriver(motDePasse, base64.decode('${f['precedentSel']}'), AccParametresHachage.depuisFiche(pr));
    return ServiceIdentifiants._egaux(calcule, base64.decode('${f['precedentHash']}'));
  }

  void _ecrireEtat(Map<String, Object?> e) {
    if (_etatChemin.parId('CHEMIN') == null) {
      _etatChemin.inserer({'id': 'CHEMIN', ...e}, prefixe: 'CHEMIN');
    } else {
      _etatChemin.mettreAJour('CHEMIN', e);
    }
  }
}

/// Le résultat d'une réinitialisation : le mot de passe temporaire et son échéance, ou le refus nommé.
class ResultatReinit {
  const ResultatReinit.ok(String this.temporaire, DateTime this.jusqua) : refus = null;
  const ResultatReinit.refus(RefusReinit this.refus)
      : temporaire = null,
        jusqua = null;
  final String? temporaire;
  final DateTime? jusqua;
  final RefusReinit? refus;
  bool get ok => temporaire != null;
}

/// Le résultat de la récupération : le nouveau code (affiché une fois), ou un refus NOMMÉ.
class ResultatSecours {
  const ResultatSecours.ok(String this.nouveauCode)
      : message = null,
        bloqueJusqua = null,
        codeBon = true;
  const ResultatSecours.refus(String this.message, {this.bloqueJusqua, this.codeBon = false}) : nouveauCode = null;
  final String? nouveauCode;
  final String? message;
  final DateTime? bloqueJusqua;

  /// Le code était bon mais le nouveau mot de passe a été refusé : le code n'est pas consommé.
  final bool codeBon;
  bool get ok => nouveauCode != null;
}

/// Le mot de passe provisoire de l'administrateur initial. À afficher UNE fois, jamais à écrire.
class ProvisoireAdmin {
  const ProvisoireAdmin({required this.identifiant, required this.motDePasse});
  final String identifiant;
  final String motDePasse;
}

class ResultatConnexion {
  const ResultatConnexion({required this.decision, this.doitChanger = false, this.verrouJusqua, this.motifJournal, this.premiereConnexion = false});
  final AccDecision decision;

  /// La saisie était le CODE D'APPAIRAGE de l'utilisateur attribué (24/11/2026) : la première session s'ouvre après la DÉFINITION du mot de passe, qui consomme le code.
  final bool premiereConnexion;

  /// Le mot de passe est juste mais son changement est obligatoire (première connexion, mot de passe provisoire ou renouvellement échu).
  final bool doitChanger;
  final DateTime? verrouJusqua;
  final String? motifJournal;
  bool get accepte => decision.accepte;
}
