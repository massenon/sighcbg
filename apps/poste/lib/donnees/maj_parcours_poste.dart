import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';

import 'base_portable_poste.dart';
import 'magasin.dart';
import 'maj_poste.dart';
import 'persistance.dart';

/// LE PARCOURS GUIDÉ « MISE À JOUR DU LOGICIEL » AU POSTE (Direction de Baguidi, 23/11/2026, BG 1 à BG 16). Les règles sont celles du domaine (`maj_parcours_regles.dart`) ; ce fichier les
/// ENCHAÎNE sur le disque : journal `maj/journal.jsonl`, migration de format explicite et reprenable, retour arrière.
///
/// UN SEUL DROIT (BG 3) : `lancer_mise_a_jour`. Chaque méthode REFAIT le contrôle (un bouton masqué ne protège rien) ; les services d'export et de mise à jour qu'elle emploie reçoivent une décision
/// de droit qui ne demande que ce geste.

/// Le dossier du parcours sous le dossier des données du poste.
String dossierMaj(String dossierDonnees) => '$dossierDonnees/maj';

String _horodate(DateTime d) {
  String p(int n) => n.toString().padLeft(2, '0');
  return '${d.year}${p(d.month)}${p(d.day)}-${p(d.hour)}${p(d.minute)}${p(d.second)}';
}

/// Le refus du droit : nommé, avec le geste.
ErreurExport refusDroitMaj() => refusPoste('GESTE_RESERVE', 'lancer la mise à jour du logiciel est un geste réservé : « ${gesteReserve(gesteLancerMiseAJour)?.libelle ?? gesteLancerMiseAJour} » est un droit de la fiche de rôle',
    'Demander à un rôle qui détient ce droit (administrateur, Directrice Administrative d’origine).');

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Le journal du parcours
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// `maj/journal.jsonl` : une ligne JSON par événement, AUCUNE donnée de santé (dates, noms de copie, schémas, comptes par collection : voir `majLigneJournal`). Il est VERSÉ au journal d'audit au
/// démarrage suivant ([verser]) : le magasin n'est pas toujours ouvert quand la migration se joue (elle précède l'ouverture). Une ligne versée n'est jamais supprimée : le fichier est rangé à côté.
class JournalMaj {
  JournalMaj(this.dossierDonnees, {DateTime Function()? horloge}) : horloge = horloge ?? DateTime.now;
  final String dossierDonnees;
  final DateTime Function() horloge;

  File get fichier => File('${dossierMaj(dossierDonnees)}/journal.jsonl');

  void ecrire(Map<String, Object?> ligne) {
    if (!majLigneJournalSure(ligne)) throw StateError('Ligne de journal de mise à jour refusée : clés ou valeurs hors de la liste fermée.');
    fichier.parent.createSync(recursive: true);
    fichier.writeAsStringSync('${jsonEncode(ligne)}\n', mode: FileMode.append, flush: true);
  }

  /// Écrit un événement (raccourci de [majLigneJournal]).
  void evenement(String etape, String evenement,
          {String? copie, int? schemaAvant, int? schemaApres, int? pas, Map<String, int>? comptes, String? code, int? dureeSecondes, bool? ok}) =>
      ecrire(majLigneJournal(
          le: horloge(), etape: etape, evenement: evenement, copie: copie, schemaAvant: schemaAvant, schemaApres: schemaApres, pas: pas, comptes: comptes, code: code, dureeSecondes: dureeSecondes, ok: ok));

  static List<Map<String, Object?>> _lireFichier(File f) {
    if (!f.existsSync()) return [];
    final r = <Map<String, Object?>>[];
    for (final l in f.readAsLinesSync()) {
      if (l.trim().isEmpty) continue;
      try {
        r.add((jsonDecode(l) as Map).cast<String, Object?>());
      } catch (_) {
        // Une ligne illisible n'est pas devinée : elle est ignorée (le fichier n'est jamais réécrit).
      }
    }
    return r;
  }

  /// Les lignes pas encore versées au journal d'audit.
  List<Map<String, Object?>> enAttente() => _lireFichier(fichier);

  /// Toutes les lignes (versées comprises, anciennes d'abord) : ce que l'écran affiche.
  List<Map<String, Object?>> toutes() {
    final d = Directory(dossierMaj(dossierDonnees));
    if (!d.existsSync()) return [];
    final fichiers = d.listSync().whereType<File>().where((f) => RegExp(r'journal(\.verse-[0-9-]+)?\.jsonl$').hasMatch(f.path)).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    final courant = fichiers.where((f) => f.path == fichier.path);
    return [for (final f in fichiers.where((f) => f.path != fichier.path)) ..._lireFichier(f), for (final f in courant) ..._lireFichier(f)];
  }

  /// VERSE les lignes en attente au journal d'audit du magasin (RG-12) puis range le fichier (`journal.verse-<horodate>.jsonl`). Une ligne qui ne passe pas le contrôle de la liste fermée est
  /// COMPTÉE et écartée (un fichier altéré n'entre pas au journal d'audit). Rend le nombre de lignes versées.
  int verser(Magasin magasin) {
    final lignes = enAttente();
    if (lignes.isEmpty) return 0;
    var versees = 0, ecartees = 0;
    for (final l in lignes) {
      if (!majLigneJournalSure(l)) {
        ecartees++;
        continue;
      }
      magasin.journaliser('Mise à jour du logiciel : ${l['etape']} (${l['evenement']})', 'CFG', 'Base', 'maj', null, {
        'quand': l['le'],
        for (final e in l.entries)
          if (!const {'le', 'etape', 'evenement'}.contains(e.key)) e.key: e.value
      }, succes: l['ok'] != false);
      versees++;
    }
    if (ecartees > 0) magasin.journaliser('Mise à jour du logiciel : lignes de journal écartées', 'CFG', 'Base', 'maj', null, {'ecartees': ecartees}, succes: false);
    fichier.renameSync('${fichier.parent.path}/journal.verse-${_horodate(horloge())}.jsonl');
    return versees;
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// La migration de format EXPLICITE
// ---------------------------------------------------------------------------------------------------------------------------------------------

class RapportMigrationMaj {
  RapportMigrationMaj({required this.schemaAvant, required this.schemaApres, required this.pasFaits, required this.comptesAvant, required this.comptesApres, required this.ecarts, this.duree = Duration.zero, this.alerteArret, this.agentsAAffecter = const []});
  final int schemaAvant;

  /// Les agents actifs SANS affectation après la migration (poste du dossier non reconnu à l'organigramme : rien n'a été créé) : la liste « à affecter à la main » de l'écran. Affichée, jamais journalisée.
  final List<String> agentsAAffecter;
  final int schemaApres;

  /// Les numéros de migration jouées dans CET appel (une migration déjà faite par un appel interrompu n'y figure pas : elle est reprise, jamais rejouée).
  final List<int> pasFaits;
  final Map<String, int> comptesAvant;
  final Map<String, int> comptesApres;

  /// Les écarts de comptes (vide : aucune fiche perdue).
  final Map<String, List<int>> ecarts;
  bool get controleOk => ecarts.isEmpty;

  /// La durée MESURÉE de la migration (de la lecture au contrôle) et, si elle dépasse l'arrêt maximal toléré, l'alerte nommée `ARRET_TROP_LONG` (non bloquante).
  final Duration duree;
  final RefusSauvegarde? alerteArret;
}

/// LA MIGRATION DE FORMAT, lancée EXPLICITEMENT (BG 4 : le démarrage ne migre jamais seul). Elle travaille sur la [Persistance] du magasin AVANT son ouverture, UN PAS À LA FOIS (un pas = une
/// migration de la chaîne) : après chaque pas, le schéma et le journal de la méta avancent et la forme d'origine des collections touchées est rangée à part (`migrations/avant-<n>/`).
/// Une migration INTERROMPUE est donc REPRENABLE : on relance, le schéma écrit dit où l'on en est. Chaque pas est écrit à `maj/journal.jsonl`.
///
/// Refus nommés : droit (`GESTE_RESERVE`), copie absente / trop ancienne / non vérifiée (`COPIE_*`), export absent / trop ancien / non vérifié (`EXPORT_*`), format plus récent que le logiciel
/// (`SCHEMA_PLUS_RECENT`), méta illisible (`META_ILLISIBLE`).
class MigrationExplicite {
  MigrationExplicite({
    required this.persistance,
    required this.dossierDonnees,
    required this.ageMaxHeures,
    required this.copieEstExport,
    List<MigrationDonnees>? chaine,
    DateTime Function()? horloge,
    this.apresMigration,
    this.arretMaxMinutes,
    this.reference = const {},
  })  : chaine = chaine ?? migrationsDonnees,
        horloge = horloge ?? DateTime.now;

  /// Les collections du jeu livré que la chaîne peut LIRE (jamais écrire) quand le disque ne les porte pas (l'organigramme des postes pour la migration n° 3).
  final Map<String, List<Map<String, Object?>>> reference;

  final Persistance persistance;
  final String dossierDonnees;

  /// Le réglage `maj.ageMaxCopieHeures` EN VIGUEUR (lu à la base par l'appelant ; jamais écrit ici).
  final int Function() ageMaxHeures;

  /// Un fileul n'a pas de sauvegarde de la mère : son export tient lieu de copie.
  final bool copieEstExport;
  final List<MigrationDonnees> chaine;
  final DateTime Function() horloge;

  /// Appelé une fois la chaîne finie et le contrôle réussi (la mère y pose le format de sa base).
  final Future<void> Function(int schema)? apresMigration;

  /// Le réglage `maj.arretMaxMinutes` EN VIGUEUR (lu à la base par l'appelant ; jamais écrit ici). Absent : pas de comparaison.
  final int Function()? arretMaxMinutes;

  PreuvesPoste get preuves => PreuvesPoste(dossierDonnees);
  JournalMaj get journal => JournalMaj(dossierDonnees, horloge: horloge);
  int get cible => chaine.length;
  File get _etat => File('${dossierMaj(dossierDonnees)}/migration-etat.json');

  Future<ContenuDonnees> _lire() async => ContenuDonnees(await persistance.lireTout(), await persistance.lireMeta());

  static Map<String, int> comptes(Map<String, List<Map<String, Object?>>> c) => {for (final e in c.entries) e.key: e.value.length};

  /// Le format écrit sur le disque (refus nommé si plus récent ou illisible) ; ne modifie rien.
  Future<int> schemaActuel() async => garderSchema(await _lire(), cible: cible);

  Future<bool> necessaire() async => await schemaActuel() < cible;

  /// Une migration a été commencée et pas finie : l'écran le dit et propose de la REPRENDRE.
  bool get interrompue => _etat.existsSync();

  /// Ce qui manque avant de pouvoir migrer (copie et export : liste vide = on peut).
  List<RefusSauvegarde> refusAvant() {
    final copie = preuves.preuve(copieEstExport ? 'export' : 'sauvegarde');
    return majControlerAvantMigration(maintenant: horloge(), ageMaxHeures: ageMaxHeures(), copie: copie, export: preuves.preuve('export'));
  }

  Future<RapportMigrationMaj> migrer({required bool aLeDroit}) async {
    if (!aLeDroit) throw refusDroitMaj();
    final contenu = await _lire();
    final depart = garderSchema(contenu, cible: cible);
    final avant = comptes(contenu.collections);
    if (depart >= cible) {
      return RapportMigrationMaj(schemaAvant: depart, schemaApres: depart, pasFaits: const [], comptesAvant: avant, comptesApres: avant, ecarts: const {});
    }
    final refus = refusAvant();
    final debutMesure = horloge();
    if (refus.isNotEmpty) {
      journal.evenement('migration', 'refusee', schemaAvant: depart, schemaApres: cible, code: refus.first.code, ok: false);
      throw ErreurExport(refus.first);
    }
    final reprise = interrompue;
    _etat
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode({'depart': reprise ? (jsonDecode(_etat.readAsStringSync()) as Map)['depart'] : depart, 'cible': cible, 'debut': horloge().toUtc().toIso8601String()}));
    journal.evenement('migration', reprise ? 'reprise' : 'debut', schemaAvant: depart, schemaApres: cible, comptes: avant);
    final faits = <int>[];
    for (var n = depart + 1; n <= cible; n++) {
      // Chaque pas relit le disque : c'est ce qui rend la migration reprenable après une coupure.
      final c = await _lire();
      try {
        final r = migrerDonnees(c, chaine: chaine, cible: n, horloge: horloge, objet: 'Le magasin de ce poste', reference: reference);
        for (final e in r.formesAvant.entries) {
          await persistance.conserverAvantMigration(e.key, e.value);
        }
        for (final e in r.modifiees.entries) {
          await persistance.ecrire(e.key, e.value);
        }
        await persistance.ecrireMeta({...metaMigree(c.meta, r), 'formeConstantes': Magasin.formeConstantes});
        faits.add(n);
        journal.evenement('migration', 'pas', pas: n, schemaAvant: n - 1, schemaApres: n, comptes: {for (final e in r.modifiees.entries) e.key: e.value.length}, ok: true);
      } catch (e) {
        journal.evenement('migration', 'pas', pas: n, schemaAvant: n - 1, schemaApres: n, code: e is ErreurSchemaDonnees ? e.code : 'ERREUR_PAS', ok: false);
        rethrow;
      }
    }
    // La durée MESURÉE (sans le contrôle) contre l'arrêt maximal toléré : écrite au journal seulement quand le réglage est branché.
    final duree = horloge().difference(debutMesure);
    final alerte = arretMaxMinutes == null ? null : majAlerteArret(duree: duree, minutesMax: arretMaxMinutes!(), operation: 'La migration');
    if (arretMaxMinutes != null) journal.evenement('migration', alerte == null ? 'duree' : 'duree_trop_longue', dureeSecondes: duree.inSeconds, code: alerte?.code, ok: alerte == null);
    // LE CONTRÔLE après migration : le format atteint est le bon, et AUCUNE fiche n'a disparu (archivées comprises, RG-14).
    final apres = await _lire();
    final cApres = comptes(apres.collections);
    // Une migration qui AJOUTE des fiches (n° 3 : affectations et lignes reprises du dossier) déclare ses collections : une HAUSSE y est attendue, une baisse jamais ; partout ailleurs, le compte est égal.
    final ajoutees = collectionsAjouteesEntre(chaine, depart, cible);
    final ecarts = {
      for (final e in majEcartsDeComptes(avant, cApres).entries)
        if (!(ajoutees.contains(e.key) && e.value[1] > e.value[0])) e.key: e.value
    };
    final schemaFinal = garderSchema(apres, cible: cible);
    final ok = ecarts.isEmpty && schemaFinal == cible;
    journal.evenement('controle', ok ? 'conforme' : 'ecart', schemaAvant: depart, schemaApres: schemaFinal, comptes: cApres, code: ok ? null : 'CONTROLE_MIGRATION_ECART', ok: ok);
    if (ok) {
      if (_etat.existsSync()) _etat.deleteSync();
      await apresMigration?.call(schemaFinal);
    }
    final aAffecter = faits.contains(3) || cible >= 3
        ? agentsSansAffectation(personnel: apres.collections['personnel'] ?? const [], affectations: apres.collections[colAffectations] ?? const [])
        : const <String>[];
    return RapportMigrationMaj(schemaAvant: depart, schemaApres: schemaFinal, pasFaits: faits, comptesAvant: avant, comptesApres: cApres, ecarts: ecarts, duree: duree, alerteArret: alerte, agentsAAffecter: aAffecter);
  }

  /// « FAIRE UNE COPIE MAINTENANT » avant l'ouverture du magasin (le service d'export n'est pas encore là) : les fichiers du magasin sont copiés tels quels (déjà chiffrés) dans
  /// `maj/copies/<horodate>/`, puis RELUS par une persistance neuve sur la copie (mêmes comptes par collection). La preuve n'est posée que si la relecture réussit. Rend le nom de la copie.
  Future<String> copierMagasin({required bool aLeDroit, required String dossierMagasin, List<int>? cleStockage}) async {
    if (!aLeDroit) throw refusDroitMaj();
    final src = Directory(dossierMagasin);
    final nom = 'copie-${_horodate(horloge())}';
    final dst = Directory('${dossierMaj(dossierDonnees)}/copies/$nom')..createSync(recursive: true);
    if (src.existsSync()) {
      for (final f in src.listSync(recursive: true).whereType<File>()) {
        final rel = f.path.substring(src.path.length).replaceAll('\\', '/');
        if (rel.contains('/migrations/')) continue;
        final cible = File('${dst.path}$rel')..parent.createSync(recursive: true);
        f.copySync(cible.path);
      }
    }
    var ok = false;
    try {
      final copie = PersistanceFichiers(dst.path, cle: cleStockage);
      final relue = comptes(await copie.lireTout());
      ok = copie.problemes.isEmpty && relue.toString() == comptes(await persistance.lireTout()).toString();
    } catch (_) {
      ok = false;
    }
    preuves.poser(copieEstExport ? 'export' : 'sauvegarde', horloge(), verifiee: ok, detail: nom);
    journal.evenement('copie', ok ? 'faite' : 'non_verifiee', copie: nom, ok: ok);
    if (!ok) {
      throw refusPoste('COPIE_NON_VERIFIEE', 'la copie du magasin ne se relit pas à l’identique : elle ne vaut pas garantie', 'Libérer de l’espace ou choisir un autre disque, puis refaire la copie.');
    }
    return nom;
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Le parcours dans l'application (magasin ouvert)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Ce que l'écran « Mise à jour du logiciel » affiche.
class EtatParcours {
  EtatParcours({required this.etapes, required this.refusAvant, required this.schemaMagasin, required this.schemaCible, required this.peutLancer, required this.retourEnAttente, required this.journal, this.copie, this.export, required this.ageMaxHeures, required this.retourMinutes, required this.arretMaxMinutes});
  final List<EtapeMaj> etapes;
  final List<RefusSauvegarde> refusAvant;
  final int schemaMagasin;
  final int schemaCible;
  final bool peutLancer;

  /// Un retour arrière a été restauré dans un dossier neuf et attend la bascule (dossier neuf), sinon `null`.
  final String? retourEnAttente;
  final List<Map<String, Object?>> journal;
  final PreuveMaj? copie;
  final PreuveMaj? export;
  final int ageMaxHeures;
  final int retourMinutes;

  /// Le réglage `maj.arretMaxMinutes` (arrêt maximal toléré), dit à l'écran avant de lancer.
  final int arretMaxMinutes;
}

class RapportRetourArriere {
  RapportRetourArriere({required this.dossierNeuf, required this.verdict, required this.fiches, this.alerteArret});
  final String dossierNeuf;
  final VerdictRetourArriere verdict;
  final int fiches;

  /// Alerte `ARRET_TROP_LONG` si la restauration a duré plus que l'arrêt maximal toléré (non bloquante).
  final RefusSauvegarde? alerteArret;
}

class ParcoursMiseAJour {
  ParcoursMiseAJour({
    required this.magasin,
    required this.dossierDonnees,
    required ServiceBasePortable base,
    required ServiceMiseAJour prep,
    required this.role,
    required this.peut,
    required this.ageMaxHeures,
    required this.retourArriereMinutes,
    required this.arretMaxMinutes,
    this.schemaCible = schemaDonneesCourant,
    DateTime Function()? horloge,
  })  : horloge = horloge ?? magasin.horloge,
        base = base.avecPeut(_pourParcours(peut)),
        prep = prep.avecPeut(_pourParcours(peut), b: base.avecPeut(_pourParcours(peut)));

  /// UN SEUL DROIT : les gestes d'export, d'import et de levée que les services sous-jacents demandent sont décidés par `lancer_mise_a_jour`.
  static bool Function(String) _pourParcours(bool Function(String) peut) =>
      (g) => const {gesteBaseExporter, gesteBaseImporter, gesteMajLeverBlocage}.contains(g) ? peut(gesteLancerMiseAJour) : peut(g);

  final Magasin magasin;
  final String dossierDonnees;
  final ServiceBasePortable base;
  final ServiceMiseAJour prep;
  final String Function() role;
  final bool Function(String geste) peut;
  final int Function() ageMaxHeures;
  final int Function() retourArriereMinutes;
  final int Function() arretMaxMinutes;
  final int schemaCible;
  final DateTime Function() horloge;

  static final Expando<ParcoursMiseAJour> _installes = Expando<ParcoursMiseAJour>('ParcoursMiseAJour');
  static ParcoursMiseAJour? de(Magasin m) => _installes[m];
  void installer() => _installes[magasin] = this;

  JournalMaj get journal => JournalMaj(dossierDonnees, horloge: horloge);
  File get _retour => File('${dossierMaj(dossierDonnees)}/retour-arriere.json');
  bool get _fileul => role() == epRoleFileul;

  void _droit() {
    if (!peut(gesteLancerMiseAJour)) throw refusDroitMaj();
  }

  PreuveMaj? get preuveCopie => _fileul ? prep.preuveExport : prep.preuveSauvegarde;

  List<RefusSauvegarde> refusAvant() => majControlerAvantMigration(maintenant: horloge(), ageMaxHeures: ageMaxHeures(), copie: preuveCopie, export: prep.preuveExport);

  EtatParcours etat() {
    final schema = magasin.schemaDesDonnees ?? schemaDonneesCourant;
    final refus = refusAvant();
    final tout = journal.toutes();
    return EtatParcours(
        etapes: majEtapes(refusAvant: refus, schemaMagasin: schema, schemaCible: schemaCible, controleFait: tout.any((l) => l['etape'] == 'controle' && l['ok'] == true)),
        refusAvant: refus,
        schemaMagasin: schema,
        schemaCible: schemaCible,
        peutLancer: peut(gesteLancerMiseAJour),
        retourEnAttente: _retour.existsSync() ? '${(jsonDecode(_retour.readAsStringSync()) as Map)['neuf']}' : null,
        journal: tout.length > 60 ? tout.sublist(tout.length - 60) : tout,
        copie: preuveCopie,
        export: prep.preuveExport,
        ageMaxHeures: ageMaxHeures(),
        retourMinutes: retourArriereMinutes(),
        arretMaxMinutes: arretMaxMinutes());
  }

  /// « FAIRE UNE COPIE MAINTENANT » : sur la mère, la sauvegarde chiffrée de sa base, RELUE ; sur un fileul, l'export portable relu (il tient lieu de copie).
  Future<void> faireCopie() async {
    _droit();
    try {
      if (_fileul) {
        final r = await base.exporter(dossierDestination: '${dossierMaj(dossierDonnees)}/copies', prefixe: 'sigh-copie');
        journal.evenement('copie', r.verifie ? 'faite' : 'non_verifiee', copie: r.chemin, comptes: r.manifeste.compteurs, ok: r.verifie);
      } else {
        final ok = await prep.sauvegarder();
        journal.evenement('copie', ok ? 'faite' : 'non_verifiee', copie: prep.preuveSauvegarde?.detail, ok: ok);
        if (!ok) throw refusPoste('COPIE_NON_VERIFIEE', 'la copie de la base de la mère ne se relit pas : elle ne vaut pas garantie', 'Libérer de l’espace, vérifier le service de la mère, puis refaire la copie.');
      }
    } on ErreurExport catch (e) {
      journal.evenement('copie', 'refusee', code: e.code, ok: false);
      rethrow;
    }
  }

  /// L'EXPORT PORTABLE chiffré par la clé de la clinique : jamais lisible sans elle (`.sghx`, AES-256-GCM), relu avant d'être déclaré fait.
  Future<RapportExportPoste> exporter() async {
    _droit();
    try {
      final r = await base.exporter(dossierDestination: '${dossierMaj(dossierDonnees)}/exports', prefixe: 'sigh-maj');
      journal.evenement('export', r.verifie ? 'fait' : 'non_verifie', copie: r.chemin, comptes: r.manifeste.compteurs, schemaAvant: r.manifeste.schema, ok: r.verifie);
      return r;
    } on ErreurExport catch (e) {
      journal.evenement('export', 'refuse', code: e.code, ok: false);
      rethrow;
    }
  }

  /// LE RETOUR ARRIÈRE, première moitié : la copie vérifiée (le dernier export relu) est RESTAURÉE dans un dossier NEUF, dans son format d'origine (sans migration), et la durée est MESURÉE contre le
  /// réglage `maj.retourArriereMinutes`. Rien n'est remplacé : la bascule est le second geste ([basculerRetourArriere]).
  Future<RapportRetourArriere> preparerRetourArriere({String? exportChemin}) async {
    _droit();
    final debut = horloge();
    final nom = exportChemin ?? _dernierExport();
    if (nom == null) throw refusPoste('COPIE_ABSENTE', 'aucune copie vérifiée (export portable) n’est connue de ce poste : il n’y a rien à restaurer', majBoutonFaireCopie);
    final neuf = '${dossierMaj(dossierDonnees)}/retour-${_horodate(debut)}';
    final r = await base.importer(chemin: nom, dossierNeuf: neuf, migrer: false);
    final duree = horloge().difference(debut);
    final v = majMesurerRetourArriere(duree: duree, minutesVisees: retourArriereMinutes());
    final alerteArret = majAlerteArret(duree: duree, minutesMax: arretMaxMinutes(), operation: 'Le retour arrière');
    _retour
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode({'neuf': neuf, 'copie': nom.split(RegExp(r'[\\/]')).last, 'le': debut.toUtc().toIso8601String()}));
    journal.evenement('retour', 'restauree', copie: nom, schemaApres: r.manifeste.schema, dureeSecondes: duree.inSeconds, ok: v.dansLeDelai && alerteArret == null, code: v.alerte?.code ?? alerteArret?.code);
    return RapportRetourArriere(dossierNeuf: neuf, verdict: v, fiches: r.fiches, alerteArret: alerteArret);
  }

  /// LE RETOUR ARRIÈRE, seconde moitié : la bascule guidée. L'ancien magasin est RENOMMÉ au prochain démarrage (jamais supprimé) ; il faut ensuite réinstaller la version d'avant du logiciel
  /// (le format restauré est celui d'avant la migration : la version actuelle demanderait de migrer de nouveau).
  Future<void> basculerRetourArriere({required String motif}) async {
    _droit();
    if (!_retour.existsSync()) {
      throw refusPoste('RETOUR_NON_PREPARE', 'aucune restauration n’attend la bascule', 'Lancer d’abord « Restaurer la copie vérifiée ».');
    }
    final neuf = '${(jsonDecode(_retour.readAsStringSync()) as Map)['neuf']}';
    await base.programmerMiseEnService(dossierNeuf: neuf, motif: motif);
    journal.evenement('retour', 'bascule_programmee', ok: true);
    _retour.deleteSync();
  }

  String? _dernierExport() {
    for (final d in ['${dossierMaj(dossierDonnees)}/exports', '$dossierDonnees/exports']) {
      final dir = Directory(d);
      if (!dir.existsSync()) continue;
      final f = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.sghx')).toList()..sort((a, b) => a.path.compareTo(b.path));
      if (f.isNotEmpty) return f.last.path;
    }
    return null;
  }

  /// Verse au journal d'audit les lignes écrites pendant que le magasin n'était pas ouvert (au démarrage suivant).
  int verserJournal() => journal.verser(magasin);
}
