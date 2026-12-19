// Le module d'importation rejoué sur les vecteurs de la maquette (prototype_html/build/vecteurs-import.js) :
// quarante-sept fichiers analysés sur un magasin contrôlé, dix lots appliqués puis annulés, un refus d'annulation sous un stock vivant (RG-03),
// l'atomicité d'une écriture refusée en cours de lot, les modèles téléchargeables et le CSV.
import 'dart:convert';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

/// Un magasin en mémoire qui se comporte comme celui de la maquette : insertion EN TÊTE, archivage logique, gardes d'écriture.
class MagasinMemoire extends PortImport {
  MagasinMemoire(Map<String, Object?> jeu, {this.jourFixe = '2026-11-01', this.utilisateurFixe = 'ADMIN TEST', this.profilFixe = const ProfilImport.accordeTout()}) {
    for (final e in jeu.entries) {
      _c[e.key] = [for (final f in (e.value as List).cast<Map>()) {...f.cast<String, Object?>()}];
    }
  }
  final String jourFixe, utilisateurFixe;
  final ProfilImport profilFixe;
  @override
  ProfilImport get profil => profilFixe;
  final Map<String, List<FicheImport>> _c = {};
  final Map<String, String? Function(String op, FicheImport f)> gardes = {};
  int _rang = 0;
  final journal = <String>[];

  @override
  List<FicheImport> toutes(String collection) => _c.putIfAbsent(collection, () => []);
  @override
  String get jour => jourFixe;
  @override
  String get utilisateur => utilisateurFixe;

  @override
  FicheImport inserer(String collection, FicheImport fiche) {
    final motif = gardes[collection]?.call('inserer', fiche);
    if (motif != null) throw StateError(motif);
    final f = {'statut': 'actif', ...fiche};
    f['id'] ??= 'X${++_rang}';
    toutes(collection).insert(0, f);
    return f;
  }

  @override
  void retirer(String collection, Object? id) => toutes(collection).removeWhere((f) => f['id'] == id);

  @override
  bool archiver(String collection, Object? id, String motif) {
    final f = parId(collection, id);
    if (f == null) return false;
    if (gardes[collection]?.call('archiver', f) != null) return false;
    f['statutAvantArchivage'] = f['statut'];
    f['statut'] = 'archive';
    f['_motifArchivage'] = motif;
    return true;
  }

  @override
  void restaurer(String collection, Object? id) {
    final f = parId(collection, id);
    if (f == null) return;
    f['statut'] = f.remove('statutAvantArchivage') ?? 'actif';
  }

  @override
  void mettreAJour(String collection, Object? id, FicheImport patch) => parId(collection, id)?.addAll(patch);

  @override
  void journaliser(String action, String module, String entite, String reference, Object? avant, Object? apres) => journal.add('$action|$entite|$reference');
}

Map<String, Object?> _net(Map<String, Object?> f, Map<Object?, String> idVersCode) {
  final c = {...f};
  for (final k in ['id', '_creePar', '_creeLe', '_modifiePar', '_modifieLe', 'statutAvantArchivage', '_archivePar', '_archiveLe', '_motifArchivage']) {
    c.remove(k);
  }
  if (c['produitId'] != null && idVersCode.containsKey(c['produitId'])) c['produitId'] = 'code:${idVersCode[c['produitId']]}';
  return c;
}

/// Décisions du 11/11/2026 : le modèle du répertoire patients ne porte plus le code (RG-01 : généré) ni le groupe sanguin. Les fichiers de la maquette qui les
/// portent sont rejoués SANS ces deux colonnes ; les deux cas qui testaient le code fourni par le fichier sont remplacés par un test dédié (`import_ecarts_test.dart`).
const _colonnesRetireesPatients = {'Code dossier', 'Groupe sanguin'};
const _casCodeFourni = {'pa-code-existant', 'pa-code-invalide'};

List<List<Object?>> adapter(String jeu, List<List<Object?>> lignes) {
  if (jeu != 'patients' || lignes.isEmpty) return lignes;
  final garde = [for (var i = 0; i < lignes.first.length; i++) if (!_colonnesRetireesPatients.contains('${lignes.first[i]}')) i];
  return [
    for (final l in lignes) [for (final i in garde) if (i < l.length) l[i] else '']
  ];
}

/// Écart voulu (Direction, 08/12/2026) : les modèles suivent les fiches d'aujourd'hui. Les colonnes AJOUTÉES depuis la maquette (fiche complète de la compagnie, identité du
/// fournisseur, champs du personnel…) sont DÉRIVÉES du jeu (celles que la maquette ne déclare pas) ; elles sont toutes FACULTATIVES, donc un fichier de la maquette, qui ne
/// les porte pas, s'importe encore : seul s'ajoute l'avertissement COLONNE_ABSENTE qui les nomme.
Set<String> colonnesAjoutees(JeuImport j, Map<String, Object?>? modele) =>
    modele == null ? const {} : {for (final c in j.colonnes) if (!(modele['cles'] as List).contains(c.cle) && !(j.id == 'patients' && c.cle == 'code')) c.cle};

/// Le profil des vecteurs de la maquette a le droit paie : la colonne réservée « Salaire de base » est accordée.
OptionsImport optionsDe(JeuImport j) => OptionsImport(colonnesAccordees: j.colonnesReservees);

void main() {
  // Les services viennent de l'organisation de la clinique (ServicesClinique) : le jeu d'essai porte les siens.
  setUpAll(() => ServicesClinique.brancher(() => [for (final l in ['Médecine générale', 'Maternité', 'Chirurgie', 'Laboratoire', 'Pharmacie', 'Imagerie / Échographie', 'Soins infirmiers', 'Accueil', 'Direction', 'Comptabilité']) {'libelle': l}], () => const []));
  tearDownAll(ServicesClinique.debrancher);
  sousLeSigleDeLaMaquette();
  final V = lireVecteurs('import');
  final magasinInitial = (V['magasin'] as Map).cast<String, Object?>();

  group('analyse : les fichiers de la maquette sur un magasin contrôlé', () {
    for (final c in liste(V['cas']).where((c) => !_casCodeFourni.contains(c['id']) && c['jeu'] != 'actes')) {
      final attendu = (c['attendu'] as Map).cast<String, Object?>();
      test('${c['id']}', () {
        final port = MagasinMemoire(magasinInitial);
        final jeu = jeuImportParId('${c['jeu']}')!;
        final lignes = adapter(jeu.id, [
          for (final l in (c['lignes'] as List)) [for (final x in (l as List)) x]
        ]);
        final a = analyserLignes(jeu, lignes, '${c['id']}.xlsx', port, options: optionsDe(jeu));
        expect(a.accepte, attendu['accepte'], reason: 'accepté');
        expect(a.nbLignes, attendu['nbLignes'], reason: 'lignes lues');
        memes(a.compte.versJson(), attendu['compte'], '${c['id']}.compte');
        final ajoutees = {
          for (final c in jeu.colonnes)
            if (colonnesAjoutees(jeu, (V['modeles'] as Map)[jeu.id] as Map<String, Object?>?).contains(c.cle)) c.label
        };
        // Les colonnes ajoutées depuis la maquette sont facultatives : absentes d'un fichier d'avant, elles sont seulement nommées (avertissement), jamais un refus.
        for (final p in a.problemes.where((p) => p.code == 'COLONNE_ABSENTE' && ajoutees.contains(p.colonne))) {
          expect(p.niveau, importAvertissement);
        }
        final obtenus = [
          for (final p in a.problemes)
            if (!(p.code == 'COLONNE_ABSENTE' && ajoutees.contains(p.colonne))) {'n': p.n, 'colonne': p.colonne, 'code': p.code, 'niveau': p.niveau, 'valeur': texteDe(p.valeur)}
        ];
        var problemesAttendus = attendu['problemes'];
        if (jeu.id == 'patients') {
          // Le constat de doublon se pose sur la première colonne du modèle : « Code dossier » avant, « Nom » désormais ; la valeur lue suit.
          final ecart = {for (var i = 0; i < (problemesAttendus as List).length; i++) if ((problemesAttendus[i] as Map)['colonne'] == 'Code dossier') i};
          problemesAttendus = [
            for (var i = 0; i < problemesAttendus.length; i++)
              ecart.contains(i) ? ({...(problemesAttendus[i] as Map)}..remove('colonne')..remove('valeur')) : problemesAttendus[i]
          ];
          for (final i in ecart) {
            obtenus[i]
              ..remove('colonne')
              ..remove('valeur');
          }
        }
        memes(obtenus, problemesAttendus, '${c['id']}.problemes');
        expect([for (final l in a.lignes) [l.n, l.etat]], [for (final e in (attendu['etats'] as List)) e]);
        // Un refus se NOMME : motif et geste ne sont jamais vides.
        for (final p in a.problemes) {
          expect(p.motif, isNotEmpty, reason: '${p.code} sans motif');
          expect(p.geste, isNotEmpty, reason: '${p.code} sans geste');
        }
      });
    }
  });

  group('modèles téléchargeables', () {
    final modeles = (V['modeles'] as Map).cast<String, Object?>();
    // Le modèle « actes » de la maquette d'avant est remplacé par celui de « Tarifs et prix » (rejoué dans `tarifs_import_test.dart`).
    for (final e in modeles.entries.where((e) => e.key != 'actes')) {
      test(e.key, () {
        final m = (e.value as Map).cast<String, Object?>();
        final jeu = jeuImportParId(e.key)!;
        expect(jeu.libelle, m['libelle']);
        expect(jeu.ecran, m['ecran']);
        // Écart voulu du 23/11/2026 (Direction) : plus de validation manuelle d'un jeu ; le catalogue des analyses est « supporte » (la maquette disait « proposition »).
        expect(jeu.statut, jeu.id == 'analyses' ? 'supporte' : m['statut']);
        // Écart voulu (Direction, 08/12/2026) : le catalogue des analyses s'importe dans la collection de la fiche du catalogue (`analyses`), plus `examensLabo`.
        expect(jeu.cibles, jeu.id == 'analyses' ? ['analyses'] : m['cibles']);
        expect(jeu.fichierModele, m['fichier']);
        // Décisions du 11/11/2026 : le modèle du répertoire patients ne porte plus ni le code (RG-01 : généré) ni le groupe sanguin.
        final retires = jeu.id == 'patients' ? {'code', 'groupeSanguin'} : <String>{};
        List<T> sans<T>(List<T> l) => [for (var i = 0; i < l.length; i++) if (!retires.contains((m['cles'] as List)[i])) l[i]];
        // Écart voulu (08/12/2026) : les colonnes ajoutées depuis la maquette, toutes facultatives, sont retirées de la comparaison.
        final ajoutees = colonnesAjoutees(jeu, m);
        final anciennes = [for (final c in jeu.colonnes) if (!ajoutees.contains(c.cle)) c];
        for (final c in jeu.colonnes.where((c) => ajoutees.contains(c.cle))) {
          expect(c.obligatoire, isFalse, reason: '${c.label} : une colonne ajoutée est facultative (un fichier d’avant s’importe encore)');
        }
        expect([for (final c in anciennes) c.label], sans((m['entetes'] as List).cast<String>()));
        expect([for (final c in anciennes) c.cle], sans((m['cles'] as List).cast<String>()));
        expect([for (final c in anciennes) c.obligatoire], sans((m['obligatoires'] as List).cast<bool>()));
        expect([for (final c in anciennes) c.type], sans((m['types'] as List).cast<String>()));
        // Le modèle d'un profil qui a le droit paie porte la colonne réservée ; celui des autres ne la porte pas.
        final mod = modeleImport(jeu, MagasinMemoire(magasinInitial), colonnesAccordees: jeu.colonnesReservees);
        expect(mod.donnees.length, 2);
        // Le modèle porte exactement les colonnes du jeu (celles de la fiche d'aujourd'hui).
        expect([for (final x in mod.donnees.first) '$x'], [for (final c in jeu.colonnes) c.label]);
        final garde = [for (var i = 0; i < jeu.colonnes.length; i++) if (!ajoutees.contains(jeu.colonnes[i].cle)) i];
        List<Object?> filtre(List<Object?> l) => [for (final i in garde) if (i < l.length) l[i] else ''];
        expect([for (final x in filtre(mod.donnees.first)) '$x'], sans((m['entetes'] as List).cast<String>()));
        // Un classeur ne garde pas les cellules vides de queue : on compare sans elles.
        List<String> sansQueue(Iterable<Object?> l) {
          final t = [for (final x in l) texteDe(x)];
          while (t.isNotEmpty && t.last.isEmpty) {
            t.removeLast();
          }
          return t;
        }

        // Écart voulu (Direction, 08/12/2026) : l'exemple du plan comptable est le compte de caisse validé, 571100 (la maquette dit 571000).
        expect(sansQueue(filtre(mod.donnees[1])), sansQueue([for (final x in sans(m['exemple'] as List)) jeu.id == 'plan-comptable' && '$x' == '571000' ? '571100' : '$x']));
        expect(mod.instructions.length, (m['instructions'] as int) - retires.length + ajoutees.length);
        final listesAjoutees = {for (final c in jeu.colonnes) if (ajoutees.contains(c.cle) && c.type == 'liste') c.label};
        final listesMaquette = [for (final x in (m['listes'] as List)) if (!(jeu.id == 'patients' && x == 'Groupe sanguin')) x];
        final listesPoste = [for (final x in mod.listes.first) if (!listesAjoutees.contains('$x')) '$x'];
        // Un jeu sans liste dans la maquette (« Aucune liste pour ce jeu ») en porte désormais une, ajoutée : il ne reste alors rien de la maquette à comparer.
        expect(listesPoste, listesPoste.isEmpty && listesAjoutees.isNotEmpty ? <String>[] : listesMaquette,
            reason: 'feuille Listes');
        if (listesPoste.isEmpty && listesAjoutees.isNotEmpty) expect(listesMaquette, anyOf(isEmpty, ['Aucune liste pour ce jeu']));
      });
    }
    test('Grand Stock : la ligne d\'exemple, restée telle quelle, est un fichier vide', () {
      final jeu = jeuGrandStock;
      final port = MagasinMemoire(magasinInitial);
      final mod = modeleImport(jeu, port);
      final a = analyserLignes(jeu, mod.donnees, 'modele.xlsx', port);
      expect(a.accepte, isFalse);
      expect(a.globaux.single.code, 'FICHIER_VIDE');
    });
    test('le CSV du modèle se relit', () {
      final csv = V['csv'] as Map;
      expect(modeleCsvImport(jeuGrandStock), csv['grandStock']);
      expect(importLireCsv(csv['grandStock'] as String), [
        for (final l in (csv['lignes'] as List)) [for (final x in l as List) '$x']
      ]);
    });
    test('séries Excel (système 1900)', () {
      final s = (V['lienCellules'] as Map).cast<String, Object?>();
      expect(importVersDate(1), s['serie1']);
      expect(importVersDate(61), s['serie60']);
      expect(importVersDate(45000), s['serie45000']);
      expect(importVersDate(46023), s['serie46023']);
    });
  });

  group('lots : application, annulation, atomicité', () {
    final port = MagasinMemoire(magasinInitial);
    final lots = <String, Map<String, Object?>>{};
    Map<String, AnalyseImport> analyses = {};

    AnalyseImport analyseDuCas(String id) {
      final c = liste(V['cas']).firstWhere((x) => x['id'] == id);
      final jeu = jeuImportParId('${c['jeu']}')!;
      // Le jeu « catalogue des actes » de la maquette d'avant est REMPLACÉ par « Tarifs et prix » (lot TAR) : le cas `ac-valide` tient sa place dans la série des lots (numérotation)
      // par un fichier du nouveau jeu, deux propositions sans « Oui ». Ses propres règles sont rejouées par `tarifs_import_test.dart`.
      if (id == 'ac-valide') {
        if (port.toutes('versionsTarif').isEmpty) {
          port.toutes('tarifs').add({'id': 'Z0', 'code': 'Z0', 'codeActe': 'Z0', 'libelle': 'Prestation de départ', 'famille': 'ACTE', 'statut': 'actif'});
          port.toutes('versionsTarif').add({'id': 'Z0@origine@1', 'code': 'Z0', 'version': 1, 'prixNonAssure': 1000, 'etatAssure': 'unique', 'origine': 'migration', 'statut': 'valide'});
        }
        return analyserLignes(
            jeu,
            [
              ['Code', 'Désignation', 'Famille', 'Secteur', 'Prix non assuré', 'Prix assuré', 'Prix unique', 'Couverture', 'Date d’effet', 'Valider (Oui/Non)', 'Motif', 'Source'],
              ['X1', 'Acte A', 'ACTE', 'Médecine générale', 5000, 3000, 'non', '', '2026-12-01', '', 'Création', ''],
              ['X2', 'Acte B', 'ACTE', 'Chirurgie', 8000, 'NC', 'non', '', '2026-12-01', '', 'Création', ''],
            ],
            '$id.xlsx',
            port,
            options: optionsDe(jeu));
      }
      return analyserLignes(
          jeu,
          adapter(jeu.id, [
            for (final l in (c['lignes'] as List)) [for (final x in (l as List)) x]
          ]),
          '$id.xlsx',
          port,
          options: optionsDe(jeu));
    }

    test('un fichier refusé est consigné et n\'écrit rien', () {
      final avant = {for (final n in ['produits', 'lots', 'mouvements']) n: port.toutes(n).length};
      final a = analyseDuCas('gs-quantite-negative');
      final lot = consigner(jeuGrandStock, a, port)!;
      memes({for (final k in ['reference', 'etat', 'nbLignes', 'nbAvertissements', 'nbRefus', 'erreursTotal', 'jeu', 'fichier']) k: lot[k]}, V['lotRefus'], 'lotRefus');
      expect({for (final n in ['produits', 'lots', 'mouvements']) n: port.toutes(n).length}, avant);
    });

    final ordre = ['gs-valide', 'pa-valide', 'so-valide', 'ac-valide', 'pe-valide', 'fo-valide', 'as-valide', 'sc-valide', 'pc-valide', 'an-valide'];
    for (final app in liste(V['applications'])) {
      test('application de ${app['cas']}', () {
        final id = '${app['cas']}';
        final jeu = jeuImportParId('${app['jeu']}')!;
        final a = analyseDuCas(id);
        analyses[id] = a;
        final r = appliquer(jeu, a, port);
        expect(r.ok, isTrue, reason: '${r.motif}');
        final lot = r.lot!;
        lots[id] = lot;
        expect(lot['reference'], app['reference']);
        if (id == 'ac-valide') {
          expect(jeu.id, 'tarifs');
          return;
        }
        expect((lot['ecrits'] as List).length, app['ecrits']);
        final idVersCode = {for (final p in port.toutes('produits')) p['id']: '${p['code']}'};
        final fiches = <String, List<Map<String, Object?>>>{};
        for (final e in (lot['ecrits'] as List).cast<Map>()) {
          (fiches['${e['collection']}'] ??= []).add(_net(port.parId('${e['collection']}', e['id'])!, idVersCode));
        }
        // Dans la maquette, l'ordre des fiches suit l'ordre d'écriture ; ici de même. Patients : ni code fourni ni groupe sanguin (décisions du 11/11/2026).
        if (jeu.id == 'patients') {
          for (final f in fiches['patients'] ?? const <Map<String, Object?>>[]) {
            f.remove('code');
          }
        }
        final attenduFiches = jsonDecode(jsonEncode(app['fiches'])) as Map<String, Object?>;
        // Écart voulu (Direction, 08/12/2026) : l'examen importé est la fiche du catalogue (`analyses` : catégorie en clair), plus l'entrée `examensLabo` de la maquette.
        if (jeu.id == 'analyses') {
          final libelles = {for (final s in importSectionsLabo) s[0]: s[1]};
          attenduFiches['analyses'] = [
            for (final f in (attenduFiches.remove('examensLabo') as List).cast<Map>())
              {
                for (final e in f.entries)
                  if (!const {'section', 'sectionResultat', 'sectionBulletin', 'documente'}.contains(e.key)) '${e.key}': e.value,
                'categorie': libelles[f['section']] ?? f['section'],
              }
          ];
        }
        // Écart voulu (08/12/2026) : la fiche fournisseur lit le RIB sous `rib` ; l'import l'écrit à côté de l'ancien `compte`.
        if (jeu.id == 'fournisseurs') {
          for (final f in (attenduFiches['fournisseurs'] as List).cast<Map>()) {
            if (f['compte'] != null) f['rib'] = f['compte'];
          }
        }
        if (jeu.id == 'patients') {
          for (final f in (attenduFiches['patients'] as List).cast<Map>()) {
            f.remove('code');
            f.remove('groupeSanguin');
          }
        }
        memes(fiches, attenduFiches, '${app['cas']}.fiches');
        memes({for (final k in ['etat', 'nbLignes', 'nbAvertissements', 'jeu', 'fichier', 'validePar', 'date']) k: lot[k]}, app['lot'], '${app['cas']}.lot');
      });
    }

    test('le même fichier rejoué est refusé : les articles existent maintenant', () {
      final a = analyseDuCas('gs-valide');
      final rejeu = (V['rejeu'] as Map).cast<String, Object?>();
      expect(a.accepte, rejeu['accepte']);
      expect([for (final p in a.problemes.where((p) => p.estRefus)) p.code], rejeu['codes']);
    });

    test('annulation : refusée sous un mouvement de stock postérieur (RG-03), puis réussie par archivage (RG-14)', () {
      final annulations = liste(V['annulations']);
      final prod = port.toutes('produits').firstWhere((p) => p['code'] == 'MED1');
      port.inserer('mouvements', {'reference': 'M000050', 'date': '2026-11-01', 'produitId': prod['id'], 'produit': prod['designation'], 'type': 'sortie', 'typeLabel': 'Sortie', 'quantite': 3});
      var r = annulerLot(jeuImportParId, lots['gs-valide']!['id'], 'test', port);
      expect(r.ok, annulations[0]['ok']);
      expect(r.code, annulations[0]['code']);
      expect(r.motif, contains('mouvement de stock'));
      expect(port.toutes('produits').where((p) => p['lotImport'] == 'IMP-2026-002' && p['statut'] == 'archive'), isEmpty, reason: 'rien n\'est archivé');
      port.archiver('mouvements', port.toutes('mouvements').firstWhere((m) => m['reference'] == 'M000050')['id'], 'test');
      var k = 1;
      for (final id in ordre) {
        r = annulerLot(jeuImportParId, lots[id]!['id'], 'test', port);
        final att = annulations[k++];
        expect(att['cas'], id);
        expect(r.ok, att['ok'], reason: '$id : ${r.motif}');
        if (id == 'ac-valide') {
          expect(port.parId(collectionLots, lots[id]!['id'])!['etat'], att['etatLot']);
          continue;
        }
        expect(r.archives, att['archives'], reason: id);
        final ecrits = (lots[id]!['ecrits'] as List).cast<Map>();
        expect(ecrits.where((e) => port.parId('${e['collection']}', e['id'])!['statut'] == 'archive').length, att['archivesVerifiees']);
        expect(port.parId(collectionLots, lots[id]!['id'])!['etat'], att['etatLot']);
      }
      r = annulerLot(jeuImportParId, lots['gs-valide']!['id'], 'encore', port);
      expect(r.ok, isFalse);
      expect(r.code, 'LOT_NON_APPLIQUE');
    });

    test('atomicité : une écriture refusée en cours de lot ne laisse rien, le fichier est consigné', () {
      final att = (V['atomicite'] as Map).cast<String, Object?>();
      final avantEcr = port.toutes('ecritures').length, avantLots = port.toutes(collectionLots).length;
      expect(avantEcr, att['ecrituresAvant']);
      port.gardes['ecritures'] = (op, f) => op == 'inserer' && port.toutes('ecritures').length >= avantEcr + 2 ? 'exercice clos (garde d\'essai)' : null;
      final r = appliquer(jeuSoldesOuverture, analyseDuCas('so-valide'), port);
      port.gardes.remove('ecritures');
      expect(r.ok, att['ok']);
      expect(r.code, att['code']);
      expect(port.toutes('ecritures').length, att['ecrituresApres']);
      expect(port.toutes(collectionLots).length - avantLots, att['lotsAjoutes']);
      expect(r.lot!['etat'], att['lotEtat']);
    });
  });

  test('rapport d\'erreurs : les sept colonnes du rapport téléchargeable', () {
    final r = (V['rapport'] as Map).cast<String, Object?>();
    final t = rapportImport([
      {'n': 2, 'colonne': 'Quantité', 'valeur': -5, 'niveau': 'refus', 'code': 'RG03_STOCK_NEGATIF', 'motif': 'm', 'geste': 'g'}
    ]);
    expect(t.first, r['entete']);
    expect(t.length, r['nbLignes']);
  });
}
