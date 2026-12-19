import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_sync/sigh_sync.dart';

import '../core/profil_poste.dart' show UtilisateurPosteCourant;
import 'base_portable_poste.dart';
import 'magasin.dart';

/// « PRÉPARER LA MISE À JOUR » AU POSTE (Direction de Baguidi, 17/11/2026, décision 12). Une mise à jour ne s'installe qu'avec une SAUVEGARDE VÉRIFIÉE et un EXPORT PORTABLE vérifié, tous deux de
/// moins de N heures (N : réglage daté `maj.sauvegardeMaxHeures`, jamais une valeur écrite ici). Cette préparation les déclenche s'ils manquent, juge le résultat avec les règles du domaine
/// (`majPreparation`) et, si tout est en règle, écrit le fichier d'AUTORISATION que lit l'installeur Windows (`autorisation-mise-a-jour.txt`, valable quelques heures, une mise à jour).
/// Sinon l'autorisation est RETIRÉE et la mise à jour est BLOQUÉE avec un message nommé. Le blocage ne se lève que par le geste réservé `maj_lever_blocage` (force majeure, motif écrit,
/// auteur et date au journal).
///
/// Sur la MÈRE, la sauvegarde est celle de sa base (copie chiffrée locale relue : déchiffrée, intégrité contrôlée). Un FILEUL n'a pas de sauvegarde de la mère : son export portable, qui porte
/// sa file de saisies, EN TIENT LIEU (les deux preuves sont alors la même).
class ServiceMiseAJour {
  ServiceMiseAJour({
    required this.magasin,
    required this.dossierDonnees,
    required this.base,
    required this.role,
    required this.peut,
    required this.versionCourante,
    this.mere,
    this.maxHeures,
    this.validiteHeures,
    this.dossierExports,
    this.compteSession,
    this.utilisateurAttribue,
    DateTime Function()? horloge,
  }) : horloge = horloge ?? magasin.horloge;

  final Magasin magasin;
  final String dossierDonnees;
  final ServiceBasePortable base;
  final String Function() role;
  final bool Function(String geste) peut;
  final String versionCourante;
  final Mere? Function()? mere;
  final int Function()? maxHeures;

  /// La validité de l'autorisation (heures) EN VIGUEUR : le réglage `maj.validiteAutorisationHeures` lu à la base ; absent, la valeur d'attente semée.
  final int Function()? validiteHeures;
  final String? dossierExports;
  final DateTime Function() horloge;

  /// Le COMPTE de la session (`utilisateurs.id`) ; absent : celui de l'acteur posé sur le magasin par la coque.
  final String Function()? compteSession;

  /// L'UTILISATEUR attribué au poste par le code d'appairage (vide : poste partagé) ; absent : la valeur en service ([UtilisateurPosteCourant]).
  final String? Function()? utilisateurAttribue;

  /// UNE COPIE de ce service, sur un service d'export [b] et une décision de droit [p] (parcours « Mise à jour du logiciel », un seul droit : `lancer_mise_a_jour`).
  ServiceMiseAJour avecPeut(bool Function(String geste) p, {required ServiceBasePortable b}) => ServiceMiseAJour(
      magasin: magasin,
      dossierDonnees: dossierDonnees,
      base: b,
      role: role,
      peut: p,
      versionCourante: versionCourante,
      mere: mere,
      maxHeures: maxHeures,
      validiteHeures: validiteHeures,
      dossierExports: dossierExports,
      compteSession: compteSession,
      utilisateurAttribue: utilisateurAttribue,
      horloge: horloge);

  static final Expando<ServiceMiseAJour> _installes = Expando<ServiceMiseAJour>('ServiceMiseAJour');
  static ServiceMiseAJour? de(Magasin m) => _installes[m];
  void installer() => _installes[magasin] = this;

  PreuvesPoste get preuves => PreuvesPoste(dossierDonnees);
  File get fichierAutorisation => File('$dossierDonnees/$majFichierAutorisation');
  int get heures => maxHeures?.call() ?? majHeuresDefaut;
  int get validite => validiteHeures?.call() ?? majValiditeAutorisationHeures;
  String get _dossierExports => dossierExports ?? '$dossierDonnees/exports';

  PreuveMaj? get preuveExport => preuves.preuve('export');
  PreuveMaj? get preuveSauvegarde => role() == epRoleFileul ? preuveExport : preuves.preuve('sauvegarde');

  /// Le verdict d'AUJOURD'HUI sur les preuves connues (sans rien déclencher).
  VerdictMaj verdict() => majPreparation(maintenant: horloge(), maxHeures: heures, sauvegarde: preuveSauvegarde, export: preuveExport);

  /// L'autorisation écrite est-elle encore valable pour l'installeur ? (`null` : oui ; sinon le refus nommé).
  RefusSauvegarde? autorisation() => majLireAutorisation(fichierAutorisation.existsSync() ? fichierAutorisation.readAsStringSync() : null, horloge(), validiteHeures: validite);

  void _droit(String geste) {
    if (!peut(geste)) {
      throw refusPoste('GESTE_RESERVE', 'ce geste est réservé : « ${gesteReserve(geste)?.libelle ?? geste} » est un droit de la fiche de rôle', 'Demander à un rôle qui détient ce droit.');
    }
  }

  /// QUI PRÉPARE (Direction, 08/12/2026, `majControlerPreparation`) : le geste réservé `base_exporter`, OU, sur un FILEUL, l'agent connecté quand le poste lui est attribué ou partagé.
  /// `null` : la préparation est permise ; sinon le refus nommé. Lu À CHAQUE appel (la session et l'attribution changent pendant que l'application tourne).
  RefusSauvegarde? refusPreparation() => majControlerPreparation(
      aLeGeste: peut(gesteBaseExporter),
      estFileul: role() == epRoleFileul,
      compteSession: compteSession?.call() ?? magasin.acteur?.utilisateurId ?? '',
      utilisateurAttribue: utilisateurAttribue != null ? utilisateurAttribue!() : UtilisateurPosteCourant.valeur.value);

  /// La commande « Préparer la mise à jour » est-elle offerte à la session ? (absente sinon, jamais grisée).
  bool get peutPreparer => refusPreparation() == null;

  /// La sauvegarde de la mère, relue (déchiffrée, base ouverte, intégrité contrôlée) : la preuve n'est posée que si la relecture réussit.
  Future<bool> sauvegarder() async {
    _droit(gesteBaseExporter);
    final m = mere?.call();
    if (role() == epRoleFileul) return false;
    if (m == null) throw refusPoste('CONTENU_INCOMPLET', 'le service de la mère n’est pas en marche : aucune sauvegarde ne peut être faite ni relue', 'Démarrer le service de la mère.');
    await m.sauvegarderChiffre(prefixe: 'avant-maj');
    final r = await m.verifierDerniereSauvegarde();
    final ok = r['ok'] == true;
    preuves.poser('sauvegarde', horloge(), verifiee: ok, detail: '${r['fichier'] ?? r['code'] ?? ''}');
    magasin.journaliser('Sauvegarde avant mise à jour', 'CFG', 'Base', 'avant-maj', null, {'verifiee': ok, if (!ok) 'code': r['code'], 'operations': r['operations']});
    return ok;
  }

  /// PRÉPARE : sauvegarde et export manquants ou trop anciens sont refaits, puis le verdict décide de l'autorisation. Rend le verdict.
  Future<VerdictMaj> preparer() async {
    final refus = refusPreparation();
    if (refus != null) throw ErreurExport(refus);
    // L'agent du fileul SANS le geste réservé : l'export de CE parcours seulement (même service, même chiffrement, même relecture) ; tout autre geste garde son droit.
    final b = peut(gesteBaseExporter) ? base : base.avecPeut((g) => g == gesteBaseExporter || base.peut(g));
    final avant = verdict();
    final codes = avant.refus.map((r) => r.code).toSet();
    try {
      if (role() != epRoleFileul && codes.any((c) => c.startsWith('SAUVEGARDE_'))) await sauvegarder();
      if (codes.any((c) => c.startsWith('EXPORT_')) || (role() == epRoleFileul && codes.any((c) => c.startsWith('SAUVEGARDE_')))) {
        await b.exporter(dossierDestination: _dossierExports, prefixe: 'sigh-avant-maj');
      }
    } catch (_) {
      // Une préparation qui échoue ne laisse JAMAIS une autorisation d'avant : le blocage reste, la cause remonte nommée.
      retirerAutorisation();
      rethrow;
    }
    final v = verdict();
    if (v.autorisee) {
      _ecrireAutorisation(levee: false);
      magasin.journaliser('Mise à jour préparée', 'CFG', 'Base', 'maj', null, {'maxHeures': v.maxHeures, 'version': versionCourante, 'schema': schemaDonneesCourant});
    } else {
      retirerAutorisation();
      magasin.journaliser('Mise à jour bloquée', 'CFG', 'Base', 'maj', null, {'codes': [for (final r in v.refus) r.code]}, succes: false);
    }
    return v;
  }

  void _ecrireAutorisation({required bool levee}) {
    fichierAutorisation
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(majTexteAutorisation(
          maintenant: horloge(),
          validiteHeures: validite,
          versionCourante: versionCourante,
          schema: schemaDonneesCourant,
          levee: levee,
          sauvegarde: preuveSauvegarde?.date.toLocal(),
          export: preuveExport?.date.toLocal()));
  }

  void retirerAutorisation() {
    if (fichierAutorisation.existsSync()) fichierAutorisation.deleteSync();
  }

  /// LÈVE le blocage (force majeure) : geste réservé `maj_lever_blocage`, motif obligatoire ; l'autorisation est écrite avec `levee=oui` et le journal garde l'auteur, la date et le motif.
  void lever({required String motif}) {
    final refus = majControlerLevee(aLeDroit: peut(gesteMajLeverBlocage), motif: motif);
    if (refus != null) throw ErreurExport(refus);
    _ecrireAutorisation(levee: true);
    magasin.journaliser('Blocage de mise à jour levé (force majeure)', 'CFG', 'Base', 'maj', null, {'motif': motif.trim(), 'verdict': [for (final r in verdict().refus) r.code]});
  }
}
