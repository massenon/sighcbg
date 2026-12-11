// AIDE DE TEST : le jeu livré ne porte plus AUCUN prix (décision de la Direction, 21/11/2026). Un test qui a besoin d'un prix le CRÉE ici, comme le ferait la clinique (import d'une grille,
// saisie) : une version 1 du référentiel, marquée provisoire quand elle vient d'un import ou d'une migration.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_poste/donnees/magasin.dart';

/// Pose, pour chaque code de prestation de [prix], une version 1 en vigueur (valide). [provisoire] : prix d'attente (import, migration), « à valider ». Rend le nombre de versions posées.
/// Le prix assuré vaut le non assuré quand [assure] ne le donne pas.
int semerPrix(Magasin m, Map<String, num> prix, {Map<String, num> assure = const {}, bool provisoire = true, String origine = 'import'}) {
  var n = 0;
  final versions = m.collection('versionsTarif');
  for (final e in prix.entries) {
    final p = m.collection('tarifs').toutes.where((x) => x['code'] == e.key).firstOrNull;
    if (p == null) throw StateError('Aucune prestation « ${e.key} » au référentiel du jeu : le test doit nommer un code du jeu livré.');
    // Le prix de DÉPART posé par la Direction (03/12/2026, jeu livré) cède la place au prix que le test crée : sans quoi les deux versions se disputeraient la même prestation.
    versions.remplacerContenu([for (final v in versions.toutes) if (!(v['code'] == e.key && v['decideLe'] == '2026-12-03')) v]);
    versions.ajouterSansJournal({
      'id': '${e.key}@$origine@1',
      'code': e.key,
      'version': 1,
      'prixNonAssure': e.value,
      'prixAssure': assure[e.key] ?? e.value,
      'etatAssure': 'montant',
      'origine': origine,
      'statut': 'valide',
      'motif': 'Prix posé par le test',
      if (provisoire) 'provisoire': true,
    });
    n++;
  }
  return n;
}

/// Pose la GRILLE D'ATTENTE de la référence de test (`test/fixtures/jeu_reference`, ancien jeu pseudonymisé) sur un magasin construit du jeu livré SANS prix : les versions de prix
/// (provisoires, origine migration) des prestations que le magasin connaît, les prix des fiches de lecture (actes, analyses, catalogue, types de chambre). Pour un test qui exerce un
/// moteur ou un écran qui a besoin d'une grille complète ; un test qui n'a besoin que de quelques prix préfère [semerPrix]. Rend le nombre de versions posées.
int semerGrilleDeReference(Magasin m, {bool provisoire = true}) {
  const dossier = Magasin.dossierJeuDeTest;
  List<Map<String, Object?>> lire(String nom) => [
        for (final f in jsonDecode(File('$dossier/$nom.json').readAsStringSync()) as List) (f as Map).cast<String, Object?>()
      ];
  final codes = {for (final p in m.collection('tarifs').toutes) '${p['code']}'};
  var n = 0;
  final versions = m.collection('versionsTarif');
  // Cette grille d'attente MODÈLE l'ancien jeu : les prix de DÉPART posés et validés par la Direction le 03/12/2026 (206 versions du jeu livré) en sont retirés, sans quoi ils s'empileraient sur la grille.
  versions.remplacerContenu([for (final v in versions.toutes) if (v['decideLe'] != '2026-12-03') v]);
  for (final v in lire('versionsTarif')) {
    if (!codes.contains('${v['code']}')) continue;
    versions.ajouterSansJournal({...v, 'provisoire': provisoire});
    n++;
  }
  // Les fiches de lecture : le prix et le marquage d'attente, rapprochés par code.
  void lecture(String collection, List<String> champs, {String cle = 'code'}) {
    final ref = {for (final f in lire(collection)) '${f[cle]}': f};
    final col = m.collection(collection);
    // `remplacerContenu` : la garde des fiches de lecture (le prix ne s'y modifie plus à la main) ne s'applique pas à la FABRICATION du jeu d'un test.
    col.remplacerContenu([
      for (final f in col.toutes)
        () {
          final r = ref['${f[cle]}'];
          if (r == null) return f;
          return {
            ...f,
            for (final k in champs)
              if (r.containsKey(k)) k: r[k],
            // La grille d'attente est marquée provisoire de bout en bout (comme l'était le jeu livré avant le 21/11/2026).
            if (champs.contains('tarifProvisoire')) 'tarifProvisoire': provisoire,
            if (champs.contains('prixAValider')) 'prixAValider': provisoire,
          };
        }()
    ]);
  }

  lecture('analyses', ['prix', 'tarifProvisoire', 'motifPrix']);
  // Le catalogue se rapproche par IDENTIFIANT : les lignes de la médecine du travail (absentes de la référence) portent leurs montants de démonstration, et la ligne « CERT-APT » à 5 000 reste
  // en DOUBLON de celle à 7 000 de la référence (le doublon que la clinique aurait après un import).
  lecture('catalogueTarifs', ['prixNonAssure', 'prixAssure', 'tarifProvisoire', 'motifPrix', 'prixAValider'], cle: 'id');
  lecture('actes', ['prix', 'prixNonAssure', 'prixAssure', 'tarifProvisoire', 'motifPrix']);
  {
    const catalogueMt = {'MT-EMB': 'MT01', 'MT-PER': 'MT02', 'MT-REP': 'MT03', 'MT-FAP': 'MT04', 'CERT-APT': 'MT05'};
    final mt = {for (final v in versionsDeTestMedecineTravail()) '${v['code']}': v};
    final idsReference = {for (final f in lire('catalogueTarifs')) '${f['id']}'};
    final cat = m.collection('catalogueTarifs');
    cat.remplacerContenu([
      for (final f in cat.toutes)
        () {
          final v = idsReference.contains('${f['id']}') ? null : mt[catalogueMt['${f['code']}']];
          return v == null ? f : {...f, 'prixNonAssure': v['prixNonAssure'], 'prixAssure': v['prixAssure'], 'prixAValider': true, 'tarifProvisoire': provisoire};
        }()
    ]);
    final act = m.collection('actes');
    act.remplacerContenu([
      for (final f in act.toutes)
        () {
          final v = mt['${f['code']}'];
          return v == null ? f : {...f, 'prix': v['prixNonAssure'], 'prixNonAssure': v['prixNonAssure'], 'prixAssure': v['prixAssure'], 'tarifProvisoire': provisoire};
        }()
    ]);
  }
  final chambres = {
    for (final t in (jsonDecode(File('$dossier/referentiels.json').readAsStringSync()) as Map)['typesChambre'] as List) '${(t as Map)['id']}': t
  };
  m.referentiels['typesChambre'] = [
    for (final t in (m.referentiels['typesChambre'] as List).cast<Map>())
      {...t, if (chambres['${t['id']}'] != null) 'tarif': (chambres['${t['id']}'] as Map)['tarif']}
  ];
  // Les cinq prestations de médecine du travail du jeu livré (montants de démonstration), quand le magasin les connaît.
  for (final v in versionsDeTestMedecineTravail()) {
    if (!codes.contains('${v['code']}')) continue;
    versions.ajouterSansJournal({...v, 'provisoire': provisoire});
    n++;
  }
  return n;
}

/// Le jeu LIVRÉ (sans aucun prix) à qui la grille d'attente de la référence de test est posée ([semerGrilleDeReference]) : le magasin de départ des tests de tarification.
Magasin jeuLivreAvecGrille({bool provisoire = true}) {
  final m = Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');
  semerGrilleDeReference(m, provisoire: provisoire);
  return m;
}

/// Les versions de prix de la médecine du travail (visites 10 000, 8 000, 8 000 et pièces d'aptitude 5 000), que le jeu livré ne porte plus : montants de DÉMONSTRATION des tests de la
/// consultation de médecine du travail (assuré à 60 % pour les visites, prix unique pour les certificats).
List<Map<String, Object?>> versionsDeTestMedecineTravail() => [
      for (final (code, na, pa) in const [('MT01', 10000, 6000), ('MT02', 8000, 4800), ('MT03', 8000, 4800), ('MT04', 5000, 5000), ('MT05', 5000, 5000)])
        {'id': '$code@origine@1', 'code': code, 'version': 1, 'prixNonAssure': na, 'prixAssure': pa, 'etatAssure': 'montant', 'origine': 'migration', 'statut': 'valide', 'provisoire': true},
    ];

/// Les versions de la grille d'attente de la référence de test, toutes (sans passer par un magasin).
List<Map<String, Object?>> versionsDeReference() => [
      for (final f in jsonDecode(File('${Magasin.dossierJeuDeTest}/versionsTarif.json').readAsStringSync()) as List) (f as Map).cast<String, Object?>()
    ];
