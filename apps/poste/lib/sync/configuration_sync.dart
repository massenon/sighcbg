import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:sigh_domaine/sigh_domaine.dart';

import '../donnees/magasin.dart';
import '../donnees/tarifs_poste.dart';
import 'fusion_activite.dart' show champsCompteurs;
import 'transcription_mobile.dart' show PieceSync;

/// LA CONFIGURATION DE LA CLINIQUE VOYAGE DE LA MÈRE AUX POSTES FILEULS (PRD-POSTE-premiere-installation, EF-INST-06 et 07, PLAN étape 9).
///
/// Ce que la mère diffuse : les collections ESSENTIELLES (paramétrage, référentiels, droits, modules, catalogues : `cfbEssentielles`, la même liste que le
/// vidage des jeux de test conserve) plus les COMPTES (`utilisateurs`, `identifiants`). Ce qu'elle ne diffuse pas : l'activité (patients, factures…), qui
/// reste locale en attendant le pont entre le magasin et le journal d'opérations (plan de synchronisation, S2 à S4).
///
/// Le canal est celui qui existe : la mère écrit chaque fiche au journal (`POST /admin/referentiel` de son propre service), le fileul la reçoit par la
/// synchronisation (`GET /liste`) et l'applique à son magasin. Aucun canal nouveau.
///
/// Le RÉGLAGE de la lecture OCR des scans (lot OCR-C : moteur actif, délai, activation) en fait partie : décidé à la mère, il descend aux fileuls, qui ne le modifient pas.
/// Le RÉFÉRENTIEL DE PRIX (lot T6) en fait partie aussi : `tarifs` et `versionsTarif` (une version est une fiche immuable, famille R : la mère seule écrit, un fileul reçoit et ne
/// peut pas écrire, `CONFIGURATION_DE_LA_MERE`). Un fileul ne propose ni ne décide un prix directement : il DÉPOSE une demande (`propositionsTarif`, famille B, voir
/// `pont_activite.dart`) que la mère applique. Aucun prix, aucune proposition, aucun refus ni motif ne part vers un téléphone (RG-13).
///
/// Les PARAMÈTRES (lot L0) en font partie : une fiche par version datée, famille R. Ils partent de la mère par le même canal, chiffrés de bout en bout vers le relais
/// (qui n'en lit rien), et un fileul les reçoit sans pouvoir les écrire (garde « réglé sur la mère »). La liste blanche du téléphone est tenue par la mère
/// (`Pont.diffuser`), pas ici.
///
/// MODULE RH, lot 6 (24/11/2026) : les AFFECTATIONS quittent la configuration (`rhCollectionsActivite`) : elles suivent le dossier du personnel vers la mère par le pont d'activité, et un fileul
/// qui détient le geste les écrit. Lignes de rémunération et grille restent ici (la mère seule les écrit ; un fileul les dépose).
Set<String> collectionsConfiguration() =>
    // `secretsRh` (Direction, 06/12/2026) : la clé de signature des badges, tirée par la mère, diffusée aux postes desktop ; jamais vers un téléphone (`collectionsPosteSeulement` de la mère).
    // TOUT SYNCHRONISER (10/12/2026) : les référentiels de configuration qu'aucune table ne déclarait (spécialités, fonctions, rappels) et les chambres (déjà R à la mère, jamais publiées).
    {...cfbEssentielles, 'utilisateurs', valCollectionValidations, parCollectionParametres, 'reglagesOcr', colSeriesNumerotation, colDocumentsFiscaux, ...tarCollectionsReferentiel, rhColSecretsBadges, ...cfbConfigurationMereVague2, ...syncV3ConfigurationMere}
        .difference({'rolesBase', 'modulesManifeste', 'reglages', 'audit', ...rhCollectionsActivite});

/// Les collections qu'un fileul continue d'ÉCRIRE lui-même : un agent s'y connecte, change son mot de passe, voit son compteur d'échecs monter. Elles ne sont
/// pas protégées par la garde « réglé sur la mère ».
const Set<String> collectionsLocalesDuFileul = {'utilisateurs'};

/// Les champs d'un compte que le FILEUL tient lui-même (ils changent à chaque connexion) : une fiche de compte reçue de la mère ne les remplace pas.
const Set<String> champsLocauxDuCompte = {'echecs', 'dernierAcces', 'reinitialisationDemandeeLe'};

String _empreinte(Fiche f) => jsonEncode(f);

/// Côté MÈRE : publie les fiches de configuration qui ont changé. Un geste sur une collection de configuration réarme une minuterie (1 s) ; la publication
/// n'envoie que les fiches dont le contenu a changé depuis la dernière réussie. Un échec n'est pas perdu : la fiche reste « à publier » et repart au tour suivant.
class PublicateurConfiguration {
  PublicateurConfiguration(this.magasin, this.publier, {this.delai = const Duration(seconds: 1), Set<String>? collections})
      : collections = collections ?? collectionsConfiguration();
  final Magasin magasin;
  final Future<void> Function(String collection, String fiche, Map<String, Object?> champs) publier;
  final Duration delai;
  final Set<String> collections;
  final Map<String, String> _publie = {};
  final Map<String, VoidCallback> _ecouteurs = {};
  Timer? _minuterie;
  bool _enCours = false;

  /// Le dernier échec de publication (`null` : tout va bien).
  final ValueNotifier<String?> erreur = ValueNotifier<String?>(null);

  void demarrer() {
    for (final n in collections) {
      if (_ecouteurs.containsKey(n)) continue;
      void ecoute() => _armer();
      _ecouteurs[n] = ecoute;
      magasin.collection(n).addListener(ecoute);
    }
    _armer();
  }

  void arreter() {
    _minuterie?.cancel();
    _minuterie = null;
    _ecouteurs.forEach((n, e) => magasin.collection(n).removeListener(e));
    _ecouteurs.clear();
  }

  void _armer() {
    _minuterie ??= Timer(delai, () {
      _minuterie = null;
      unawaited(pousser());
    });
  }

  /// Publie maintenant ce qui a changé. Rend le nombre de fiches publiées.
  Future<int> pousser() async {
    if (_enCours) return 0;
    _enCours = true;
    var n = 0;
    try {
      for (final nom in collections) {
        for (final f in magasin.collection(nom).toutesAvecSupprimees) {
          final id = '${f['id'] ?? ''}';
          if (id.isEmpty) continue;
          final cle = '$nom/$id';
          // RG-13 : la rémunération et les références sociales des agents (`cfbChampsDeTestConserves`) restent sur la mère, elles ne partent pas aux postes.
          final champs = <String, Object?>{...f}..removeWhere((k, _) => (cfbChampsDeTestConserves[nom] ?? const []).contains(k));
          final e = _empreinte(champs);
          if (_publie[cle] == e) continue;
          try {
            await publier(nom, id, champs);
            _publie[cle] = e;
            n++;
          } catch (err) {
            erreur.value = 'Publication de « $nom » impossible : $err';
            _armer();
            return n;
          }
        }
      }
      erreur.value = null;
    } finally {
      _enCours = false;
    }
    return n;
  }
}

/// Côté FILEUL : applique à son magasin les fiches de configuration que la mère a diffusées, et REFUSE les écritures locales de configuration (« réglé sur la
/// mère »). Deux exceptions : les comptes sont insérés mais jamais écrasés (le fileul tient ses compteurs), et un haché n'est remplacé que par un haché PLUS
/// RÉCENT (`definiLe`), de sorte qu'un mot de passe changé sur le fileul ne revienne pas à l'ancien au tour suivant.
class ApplicateurConfiguration {
  ApplicateurConfiguration(this.magasin, this.liste, {Set<String>? collections}) : collections = collections ?? collectionsConfiguration();
  final Magasin magasin;
  final Future<List<PieceSync>> Function(String collection) liste;
  final Set<String> collections;
  Timer? _minuterie;
  bool _applique = false;
  bool _gardesPosees = false;

  /// Nombre de fiches reçues depuis le démarrage.
  final ValueNotifier<int> recues = ValueNotifier<int>(0);
  final ValueNotifier<String?> erreur = ValueNotifier<String?>(null);

  static const String motifGarde = 'Réglé sur la mère : cette configuration se modifie sur le poste principal, puis elle est reprise ici.';

  /// Vrai quand les seules différences entre [avant] et [apres] sont des champs de [compteurs] (la fiche ne change pas autrement).
  static bool seulementLesCompteurs(Fiche avant, Map<String, Object?> apres, Set<String> compteurs) {
    for (final k in {...avant.keys, ...apres.keys}) {
      if (compteurs.contains(k)) continue;
      if (jsonEncode(avant[k]) != jsonEncode(apres[k])) return false;
    }
    return true;
  }

  /// Pose la garde « réglé sur la mère » sur chaque collection de configuration. Le geste d'import d'un fileul n'a pas besoin d'elle (son port lève les gardes de ses
  /// seules cibles, `PortMagasin.gardesLevees`) ; une autre écriture de référentiel reste refusée.
  void poserGardes() {
    if (_gardesPosees) return;
    _gardesPosees = true;
    for (final n in collections.difference(collectionsLocalesDuFileul)) {
      // `appliquerDistante` ne passe pas par les gardes : seule l'écriture de l'agent est refusée.
      final col = magasin.collection(n);
      final compteurs = champsCompteurs[n];
      col.garder((op, f) {
        // LOT IMP-E : le STOCK d'un produit est un compteur d'activité (dispensation, perte, transfert, inventaire), pas de la configuration : une modification qui ne touche QUE ses compteurs
        // passe (elle voyage par ses variations). Le reste de la fiche reste réglé sur la mère.
        if (op == 'modifier' && compteurs != null) {
          final avant = col.parId(f['id']);
          if (avant != null && seulementLesCompteurs(avant, f, compteurs)) return null;
        }
        return motifGarde;
      });
    }
  }

  void demarrer({Duration intervalle = const Duration(seconds: 3)}) {
    poserGardes();
    _minuterie?.cancel();
    _minuterie = Timer.periodic(intervalle, (_) => unawaited(tirer()));
    unawaited(tirer());
  }

  void arreter() {
    _minuterie?.cancel();
    _minuterie = null;
  }

  /// Un tour : lit chaque collection de configuration et applique ce qui a changé. Rend le nombre de fiches appliquées.
  Future<int> tirer() async {
    if (_applique) return 0;
    _applique = true;
    var n = 0;
    try {
      // AJ (16/11/2026) : au changement de jour, le FILEUL projette lui aussi ses listes de prix au prix du jour (mère coupée comprise).
      final maintenant = magasin.horloge();
      TarifsPoste.projeterSiNouveauJour(magasin, maintenant);
      for (final nom in collections) {
        final col = magasin.collection(nom);
        for (final p in await liste(nom)) {
          final f = <String, Object?>{...p.data, 'id': p.data['id'] ?? p.id, if (p.archive) 'statut': 'archive'};
          final local = col.parId(f['id']);
          // UN COMPTE MODIFIÉ PAR LA MÈRE SE SYNCHRONISE (Direction, 24/11/2026) : la fiche reçue remplace la locale, sauf les champs que ce poste tient lui-même (compteur
          // d'échecs, dernier accès, demande de réinitialisation). Avant ce lot, un compte n'était jamais écrasé : un rôle ou un nom changé à la mère n'arrivait pas.
          if (nom == 'utilisateurs' && local != null) {
            final fusion = <String, Object?>{...f, for (final k in champsLocauxDuCompte) if (local.containsKey(k)) k: local[k]};
            if (col.appliquerDistante(fusion)) n++;
            continue;
          }
          if (nom == 'identifiants' && local != null) {
            final distant = DateTime.tryParse('${f['definiLe'] ?? ''}');
            final ici = DateTime.tryParse('${local['definiLe'] ?? ''}');
            if (distant == null || (ici != null && !distant.isAfter(ici))) continue;
          }
          // Les VERSIONS DATÉES de l'AIB (paramètres décidés, barème arrêté) ne s'écrasent jamais : une version déjà décidée ou arrêtée ici garde son contenu,
          // seul son ARCHIVAGE (RG-14) passe. Une correction est une AUTRE fiche (une version de plus) : la fusion garde donc toutes les versions, et la
          // lecture à une date prend la plus récente par date d'effet (`cpaFicheALaDate`, `cpdTauxAibALaDate`).
          if (local != null && _versionFigee(nom, local)) {
            if (f['statut'] == 'archive' && local['statut'] != 'archive') {
              if (col.appliquerDistante({...local, 'statut': 'archive'})) n++;
            }
            continue;
          }
          // LOT IMP-E : la valeur d'un compteur que la mère publie (le stock du jour, que les téléphones continuent de recevoir) n'est JAMAIS celle qu'un fileul adopte : un compteur voyage par ses
          // variations (`PontActivite`). Une fiche que ce poste tient déjà garde SES compteurs (ses sorties n'ont pas encore atteint la mère : la valeur de la mère les effacerait, puis une
          // variation en trop les rétablirait) ; une fiche nouvelle née d'une demande d'import prend sa valeur de DÉPART, commune à tous les postes, et les variations s'y ajoutent.
          final compteurs = champsCompteurs[nom];
          if (compteurs != null) {
            final depart = f[champDepartCompteurs];
            // AB / R 1 : la cause d'un stock initial pas encore publié est un marqueur LOCAL au poste : la fiche de la mère ne l'efface pas.
            if (local != null && local[champCauseCompteur] != null) f[champCauseCompteur] = local[champCauseCompteur];
            for (final k in compteurs) {
              if (local != null && local.containsKey(k)) {
                f[k] = local[k];
              } else if (depart is Map && depart[k] is num) {
                f[k] = depart[k];
              } else {
                // Aucun compteur chez ce poste (fiche nouvelle, ou créée sans compteur par le pont) : la valeur de la mère n'est pas adoptée, les variations s'y additionneront depuis zéro.
                f.remove(k);
              }
            }
          }
          // Une liste de prix reçue garde le prix DU JOUR que ce poste a projeté (la mère peut n'avoir pas encore changé de jour) : aucun va-et-vient d'un tour à l'autre.
          if (col.appliquerDistante(TarifsPoste.auPrixDuJour(magasin, nom, f, maintenant))) n++;
        }
      }
      erreur.value = null;
    } catch (e) {
      erreur.value = 'Configuration de la mère illisible : $e';
    } finally {
      _applique = false;
    }
    recues.value += n;
    return n;
  }
}

/// Une version déjà DÉCIDÉE (paramètre portant son décideur) ou ARRÊTÉE (barème) : elle ne se réécrit pas sous l'effet d'une fiche distante.
bool _versionFigee(String collection, Fiche local) =>
    (collection == cpaCollection && '${local['decideur'] ?? ''}'.isNotEmpty) || (collection == 'baremeAib' && cpdEstArretee(local));

/// La publication réelle : le service de la mère du MÊME processus, par son point d'entrée d'administration (`POST /admin/referentiel`).
Future<void> Function(String, String, Map<String, Object?>) publierVersMereLocale({required int port, required String admin, http.Client? client}) {
  final c = client ?? http.Client();
  return (collection, fiche, champs) async {
    final r = await c
        .post(Uri.parse('http://127.0.0.1:$port/admin/referentiel'),
            headers: {'content-type': 'application/json', 'x-admin': admin}, body: jsonEncode({'collection': collection, 'fiche': fiche, 'champs': champs}))
        .timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) throw StateError('la mère a répondu ${r.statusCode} : ${r.body}');
    // Un refus de la mère revient en 200 avec un statut : il est NOMMÉ, jamais avalé.
    final corps = jsonDecode(r.body);
    if (corps is Map && corps['statut'] == 'refusee') throw StateError('${corps['motif'] ?? corps['code']}');
  };
}
