// LA LIVRAISON SANS JEU (Direction, 23/11/2026) : l'installateur Windows ne contient AUCUNE donnée de démonstration.
//
// Un seul réglage de compilation, `SIGH_JEU` :
//  - `aucun`   : le poste ne charge que la configuration et les référentiels (ce que le vidage du jeu CONSERVE) ; l'onglet « Jeux de test », le bouton
//                « Réinitialiser le jeu de données », la carte de la console de la mère et l'étape « Jeu de départ » de la mise en service disparaissent
//                (commandes ABSENTES, jamais grisées) ;
//  - `complet` : le jeu entier (tests, développement, captures de manuel).
// Défaut : `complet` en développement et en test ; `aucun` dans un build RELEASE (un `flutter build windows --release` sans réglage ne livre donc jamais le jeu).
// `build_windows.bat` passe `--dart-define=SIGH_JEU=aucun` et retire en plus, PHYSIQUEMENT, du dossier d'assets construit les fichiers d'activité
// (`tool/preparer_jeu_livraison.dart` écrit les fichiers épurés ; une seule règle : ce que le vidage conserve, épuré comme le vidage l'épure).
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import 'cfb_systeme.dart';

const String _jeuCompilation = String.fromEnvironment('SIGH_JEU', defaultValue: kReleaseMode ? 'aucun' : 'complet');

class LivraisonJeu {
  const LivraisonJeu._();

  /// `true` : build « sans jeu ». Modifiable par un test seulement ; en production, c'est le réglage de compilation.
  static bool sansJeu = _jeuCompilation == 'aucun';

  /// Le jeu est-il livré ? C'est LA question que posent les écrans qui parlent du jeu.
  static bool get avecJeu => !sansJeu;

  /// Les collections que la livraison sans jeu embarque et charge : celles du jeu que le vidage CONSERVE (essentielles, organisation, techniques).
  static List<String> collectionsLivrees() => [for (final n in Magasin.collectionsDuJeu) if (cfbCollectionsConservees().contains(n)) n];

  /// Les collections à charger au démarrage selon le réglage.
  static List<String> collectionsAChargerAuDemarrage() => sansJeu ? collectionsLivrees() : Magasin.collectionsDuJeu;

  /// Épure les fiches des collections conservées, exactement comme le vidage du jeu ([cfbViderActivite]) : fiches fictives des référentiels, valeurs de démonstration,
  /// paiements fictifs des échéances, journal d'audit, comptes sans mot de passe ni origine « installation ». Pure et IDEMPOTENTE : appliquée à des fichiers déjà épurés, elle ne change rien.
  /// Les collections non conservées sont absentes du résultat.
  static Map<String, List<Fiche>> epurer(Map<String, List<Fiche>> brut) {
    final conservees = cfbCollectionsConservees();
    final avecMotDePasse = {for (final f in brut['identifiants'] ?? const <Fiche>[]) '${f['utilisateurId'] ?? f['id']}'};
    final sortie = <String, List<Fiche>>{};
    brut.forEach((nom, fiches) {
      if (!conservees.contains(nom)) return;
      var l = fiches;
      if (nom == 'echeancesFiscales') l = [for (final f in l) cfbRetirerPaiementDemo(f)?.fiche ?? f];
      if (cfbFichesDuJeuConservees.containsKey(nom)) l = [for (final f in l) if (!cfbEstFicheDuJeuConservee(nom, f)) f];
      final champs = cfbChampsDeTestConserves[nom];
      if (champs != null) l = [for (final f in l) {...f, for (final c in champs) c: null}];
      if (nom == 'audit') l = const [];
      // Données chiffrées de clinique (24/11/2026) : tarifs, catalogues, grilles, assureurs… vidés ; le jeu complet les garde, `docs/donnees-livrees/` en tient les classeurs.
      if (cfbCollectionsLivreesVides.contains(nom)) l = cfbCollectionsLivreesFiltrees.contains(nom) ? _gardeTarifsLivres(nom, l, brut) : const [];
      if (nom == 'utilisateurs') l = [for (final u in l) if ('${u['source']}' == 'installation' || avecMotDePasse.contains('${u['id']}')) u];
      sortie[nom] = l;
    });
    return sortie;
  }

  /// Ce que la livraison GARDE des trois collections de tarifs ([cfbCollectionsLivreesFiltrees]) : les prestations des familles de [cfbFamillesTarifLivrees], leurs versions, et toute la grille des analyses.
  static List<Fiche> _gardeTarifsLivres(String nom, List<Fiche> fiches, Map<String, List<Fiche>> brut) {
    if (nom == 'analyses') return fiches;
    final codes = {
      for (final p in brut['tarifs'] ?? const <Fiche>[])
        if (cfbFamillesTarifLivrees.contains('${p['famille']}')) '${p['code']}'
    };
    if (nom == 'tarifs') return [for (final p in fiches) if (cfbFamillesTarifLivrees.contains('${p['famille']}')) p];
    return [for (final v in fiches) if (codes.contains('${v['code']}')) v];
  }

  /// Épure le fichier `referentiels.json` : les listes statiques qui amorcent des écrans (analyses, barème de garanties) sont vidées, comme les collections ([cfbReferentielsLivresVides]).
  /// Pure et idempotente.
  static Map<String, Object?> epurerReferentiels(Map<String, Object?> brut) => {
        for (final e in brut.entries)
          if (cfbReferentielsLivresVides.contains(e.key)) ...(e.value is List ? {e.key: const <Object?>[]} : const <String, Object?>{}) else e.key: e.value
      };

  /// Épure un magasin déjà chargé (les assets d'un build sans jeu sont déjà épurés : sans effet ; garde-fou si un build embarquait trop).
  static void epurerMagasin(Magasin m) {
    // Le journal n'est pas touché ici : il est vide dans les assets épurés, et les lignes que le chargement a pu y écrire (migrations) doivent rester (RG-12).
    final noms = [for (final n in collectionsLivrees()) if (n != 'audit') n];
    // Sur les jeux de DÉPART, sans ouvrir de collection : la persistance se branche ensuite et exige un magasin encore vierge (sinon le poste reste blanc au démarrage).
    m.epurerJeuxDeDepart(epurer, noms);
    if (m.referentiels.isNotEmpty) {
      final ref = epurerReferentiels(m.referentiels);
      m.referentiels
        ..clear()
        ..addAll(ref);
    }
  }
}
