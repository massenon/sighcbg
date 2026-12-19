import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_sync/sigh_sync.dart';

import '../donnees/magasin.dart';
import 'identifiants.dart';
import 'service_installation.dart';

/// Où le poste garde SA demande d'accès (un fichier du dossier de données en production ; la mémoire en essai).
abstract class StockageDemandeAcces {
  Future<Map<String, Object?>?> lire();
  Future<void> ecrire(Map<String, Object?>? demande);
}

class StockageDemandeMemoire implements StockageDemandeAcces {
  Map<String, Object?>? _d;
  @override
  Future<Map<String, Object?>?> lire() async => _d;
  @override
  Future<void> ecrire(Map<String, Object?>? demande) async => _d = demande;
}

class StockageDemandeFichier implements StockageDemandeAcces {
  StockageDemandeFichier(this.chemin);
  final String chemin;
  @override
  Future<Map<String, Object?>?> lire() async {
    final f = File(chemin);
    if (!f.existsSync()) return null;
    try {
      return (jsonDecode(await f.readAsString()) as Map).cast<String, Object?>();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> ecrire(Map<String, Object?>? demande) async {
    final f = File(chemin);
    if (demande == null) {
      // RG-14 vaut pour les données de la clinique ; ce fichier n'est qu'un état technique du poste (aucune donnée de la clinique) : il s'efface une fois le poste rattaché ou la demande abandonnée.
      if (f.existsSync()) await f.delete();
      return;
    }
    await f.parent.create(recursive: true);
    await f.writeAsString(jsonEncode(demande));
  }
}

/// LA DEMANDE D'ACCÈS DE CE POSTE (décision de la Direction du 24/11/2026). Le poste n'a AUCUNE donnée de la clinique tant que la demande n'est pas approuvée : il ne garde que sa demande
/// (identifiant, rôle souhaité, sa paire de clés du canal, l'empreinte du mot de passe tant qu'elle n'est pas arrivée). Une seule demande à la fois.
class ServiceDemandeAcces extends ChangeNotifier {
  ServiceDemandeAcces._(this._magasin);
  final Magasin _magasin;
  static final Expando<ServiceDemandeAcces> _services = Expando<ServiceDemandeAcces>('ServiceDemandeAcces');
  static ServiceDemandeAcces de(Magasin m) => _services[m] ??= ServiceDemandeAcces._(m);

  StockageDemandeAcces stockage = StockageDemandeMemoire();
  ClientDemandeAcces client = ClientDemandeAcces();

  /// L'identifiant du poste auprès de la mère (celui de son moteur de synchronisation, posé par `main`). Sans lui, la demande d'accès n'est pas disponible.
  String Function()? uuidPoste;

  /// Le nom proposé pour ce poste dans la demande (nom de la machine).
  String nomPoste = '';

  DemandeAccesLocale? _d;
  DemandeAccesLocale? get demande => _d;
  bool _charge = false;
  Timer? _sonde;

  /// Une demande vit sur ce poste (en attente, approuvée, refusée, expirée…) : l'écran d'état « En attente de rattachement » s'affiche.
  bool get enCours => _d != null && _d!.etat != daEtatRattache;

  Future<void> charger() async {
    if (_charge) return;
    _charge = true;
    final j = await stockage.lire();
    if (j != null) {
      try {
        _d = DemandeAccesLocale.depuisJson(j);
      } catch (_) {
        _d = null;
      }
    }
    notifyListeners();
  }

  Future<void> _ranger() async {
    await stockage.ecrire(_d?.versJson());
    notifyListeners();
  }

  /// Les rôles proposés : les rôles actifs de la matrice, MOINS ceux qui gèrent le système (gestion de l'appairage, administration du système : image 161), dérivés des gestes en
  /// force [gestes] ; jamais une liste écrite ici.
  static List<DaRole> rolesProposes(MatriceDroits? m, {DroitsGestes? gestes}) => m == null
      ? const []
      : daRolesDemandables(m.rolesBruts,
          archives: {for (final r in m.rolesBruts) if (m.estArchive('${r['id']}')) '${r['id']}'}, gestes: gestes ?? DroitsGestes(fiches: const [], estArchive: m.estArchive));

  /// L'adresse telle qu'on la tape : celle de la mère en réseau local (`http://192.168.1.10:9000`) ou celle du relais (comme à l'activation de la mère, `https://` ajouté).
  static String? controlerAdresse(String saisie) {
    final a = accesNormaliserAdresse(saisie);
    if (a.isEmpty) return daRefus(daAdresseCliniqueAbsente).motif;
    if (!accesAdresseValide(a)) return 'Adresse invalide : saisissez l’adresse de la mère avec son port (le port de la mère, 9000 par défaut ; ex. http://192.168.1.10:9000) ou celle du relais (ex. https://relais.exemple.bj).';
    return null;
  }

  /// DÉPOSER la demande : contrôles du domaine, hachage Argon2id SUR LE POSTE, puis envoi. La clinique injoignable laisse la demande sur le poste (« pas encore envoyée »), qui
  /// repart d'elle-même ; un refus nommé de la clinique (identifiant pris, rôle non proposé…) n'enregistre rien. Rend le refus, ou `null`.
  Future<RefusAppairage?> deposer({
    required String adresse,
    required String nom,
    required String identifiant,
    required String role,
    required String motDePasse,
    required String confirmation,
    required List<DaRole> roles,
    String empreinteClinique = '',
    bool parRelais = false,
    required DateTime maintenant,
  }) async {
    await charger();
    if (enCours && _d!.etat == daEtatEnAttente) return daRefus(daDemandeDejaEnAttente);
    if (accesNormaliserAdresse(adresse).isEmpty) return daRefus(daAdresseCliniqueAbsente);
    final refusAdresse = controlerAdresse(adresse);
    if (refusAdresse != null) return RefusAppairage(daCliniqueInjoignable, refusAdresse, 'Corriger l’adresse');
    final r = daControlerSaisie(
        nom: nom,
        identifiant: identifiant,
        role: role,
        roles: roles,
        refusMotDePasse: accControlerNouveauMotDePasse(motDePasse, confirmation, identifiant: identifiant.trim()));
    if (r != null) return r;
    final uuid = uuidPoste?.call();
    if (uuid == null || uuid.isEmpty) return const RefusAppairage('demande_indisponible', 'La demande d’accès n’est pas disponible sur ce poste.', 'Utiliser un code d’appairage');
    final d = DemandeAccesLocale(
      id: uuid7(),
      poste: uuid,
      adresse: accesNormaliserAdresse(adresse),
      parRelais: parRelais,
      nom: nom.trim(),
      identifiant: identifiant.trim(),
      role: role.trim(),
      posteNom: nomPoste,
      empreinteAttendue: empreinteClinique.trim(),
      paire: await PaireAcces.nouvelle(),
      creeLe: maintenant.millisecondsSinceEpoch,
      empreinte: await ServiceIdentifiants.de(_magasin).empreinteMotDePasse(motDePasse),
    );
    try {
      await client.operer(d, 'deposer', maintenant: maintenant);
    } on RefusDemandeAcces catch (e) {
      if (e.refus.code != daCliniqueInjoignable) return e.refus;
      // Clinique injoignable : la demande est gardée et repart d'elle-même.
    }
    _d = d;
    _magasin.journaliser('Demande d’accès déposée', 'M14', 'Poste', d.identifiant, null, {'role': d.role, 'etat': d.etat});
    await _ranger();
    return null;
  }

  /// RENVOYER (bouton « Renvoyer », et la sonde) : une demande pas encore arrivée repart ; une demande arrivée est interrogée. Une approbation rattache le poste.
  Future<RefusAppairage?> actualiser({DateTime? maintenant}) async {
    await charger();
    final d = _d;
    if (d == null || d.etat == daEtatRattache) return null;
    RefusAppairage? refus;
    try {
      await client.operer(d, d.etat == daEtatNonEnvoyee ? 'deposer' : 'etat', maintenant: maintenant);
    } on RefusDemandeAcces catch (e) {
      refus = e.refus;
    }
    // Par le relais, le code ne sert qu'avec la CLÉ D'APPAIRAGE reçue chiffrée : le poste s'appaire par le relais seul (ADR-0010), jamais en réseau local.
    final pret = d.parRelais ? (d.cleAppairage ?? '').isNotEmpty : true;
    if (d.etat == daEtatApprouvee && (d.code ?? '').isNotEmpty && pret) {
      final r = await ServiceInstallation.de(_magasin)
          .rejoindre(adresse: d.adresse, code: d.code!, cle: d.parRelais ? d.cleAppairage! : '', maintenant: maintenant ?? DateTime.now(), parDemande: true);
      if (r == null) {
        d.etat = daEtatRattache;
        d.code = null;
        d.cleAppairage = null;
        _magasin.journaliser('Poste rattaché par demande d’accès approuvée', 'M14', 'Poste', d.identifiant, null, {'role': d.roleAccorde ?? d.role, if (d.parRelais) 'chemin': 'relais'});
      } else if (r == ServiceInstallation.attenteMere) {
        // Le relais a accepté le code ; la mère validera à sa prochaine relève : rien n'est refusé, la sonde redemande.
        refus = null;
      } else {
        refus = RefusAppairage('rattachement_impossible', r, 'Réessayer : le rattachement repart à la prochaine actualisation');
      }
    }
    await _ranger();
    return refus;
  }

  /// Le délai réglé entre deux relances : celui que la mère a rendu avec l'état ; à défaut, la valeur proposée du réglage (graine du registre des paramètres).
  int delaiRelanceMs() {
    final s = _d?.relanceDelaiS;
    if (s != null && s > 0) return s * 1000;
    return ((definitionDeParametre(daCleRelanceDelaiMinutes)?.defaut as num?) ?? 0).toInt() * 60000;
  }

  /// La relance précédente (ou, à défaut, l'envoi de la demande) : le point de départ du délai.
  int? get _departRelance => _d?.relanceLe ?? _d?.envoyeeLe ?? _d?.creeLe;

  /// L'heure à partir de laquelle « Relancer l'administrateur » est de nouveau possible (`null` : tout de suite).
  DateTime? prochaineRelance(DateTime maintenant) {
    final dep = _departRelance;
    if (dep == null) return null;
    final t = dep + delaiRelanceMs();
    return t > maintenant.millisecondsSinceEpoch ? DateTime.fromMillisecondsSinceEpoch(t) : null;
  }

  /// RELANCER L'ADMINISTRATEUR : au plus une relance par délai réglé (`RELANCE_TROP_RAPPROCHEE`, contrôlé ici puis revérifié par la mère, qui en fait une notification). Une demande
  /// pas encore arrivée repart (renvoi). Rend le refus, ou `null`.
  Future<RefusAppairage?> relancer({required DateTime maintenant}) async {
    await charger();
    final d = _d;
    if (d == null) return daRefus(daDemandeClose);
    final local = daControlerRelance(etat: d.etat, derniereMs: _departRelance, maintenantMs: maintenant.millisecondsSinceEpoch, delaiMs: delaiRelanceMs());
    if (local != null) return local;
    if (d.etat == daEtatNonEnvoyee) return actualiser(maintenant: maintenant);
    RefusAppairage? refus;
    try {
      await client.operer(d, 'relancer', maintenant: maintenant);
      _magasin.journaliser('Demande d’accès relancée', 'M14', 'Poste', d.identifiant, null, {'role': d.role});
    } on RefusDemandeAcces catch (e) {
      refus = e.refus;
    }
    await _ranger();
    return refus;
  }

  /// ANNULER la demande : la clinique en est avertie si elle l'a reçue ; le poste l'oublie.
  Future<void> annuler() async {
    final d = _d;
    if (d == null) return;
    if (d.etat == daEtatEnAttente) {
      try {
        await client.operer(d, 'annuler');
      } on RefusDemandeAcces {
        // La clinique est injoignable : la demande expirera d'elle-même à la mère.
      }
    }
    _magasin.journaliser('Demande d’accès annulée sur le poste', 'M14', 'Poste', d.identifiant, null, null);
    _d = null;
    await _ranger();
  }

  /// La sonde de l'écran d'état : renvoie ou interroge à intervalle (l'écran la démarre et l'arrête).
  void sonder(Duration intervalle) {
    _sonde?.cancel();
    _sonde = Timer.periodic(intervalle, (_) {
      final e = _d?.etat;
      if (e == daEtatNonEnvoyee || e == daEtatEnAttente || e == daEtatApprouvee) unawaited(actualiser());
    });
  }

  void arreterSonde() {
    _sonde?.cancel();
    _sonde = null;
  }
}
