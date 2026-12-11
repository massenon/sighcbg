import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/service_installation.dart';
import 'gestes_magasin.dart';
import 'magasin.dart';

/// Un réglage de clinique qu'un FILEUL peut tenir pour lui-même : sa clé du registre des paramètres, son libellé, le geste qui le règle aujourd'hui et son type.
class ReglageSurchargeable {
  const ReglageSurchargeable(this.cle, this.libelle, this.geste, this.type, {this.min, this.max});
  final String cle;
  final String libelle;
  final String geste;

  /// `entier`, `texte` ou `booleen`.
  final String type;
  final int? min;
  final int? max;
}

/// LES SURCHARGES PROPRES À UN POSTE FILEUL (Direction, 01/12/2026). Le délai du verrou d'un poste de secours, celui d'un poste ordinaire et l'imprimante de caisse (modèle, largeur du
/// papier, interface, intégrée au boîtier) sont des réglages de la CLINIQUE (collection `parametres`, tenue par la mère et synchronisée). Un fileul peut poser, POUR LUI SEUL, une valeur
/// propre qui prime sur celle de la clinique ; elle vit dans les paramètres persistants de CE poste (`ParametresPoste.surcharges`, fichier local chiffré), jamais dans le magasin : elle ne
/// remonte ni à la mère ni aux autres postes. Sur la MÈRE, aucune surcharge ne s'applique et aucune ne se pose (refus nommé `SURCHARGE_SUR_MERE`).
///
/// Qui pose ou retire : le détenteur du geste qui règle ce réglage aujourd'hui (`reglage_verrou_secours`, `reglage_imprimante_caisse`) ou l'administrateur du système
/// (`systeme_administrer`). Aucun nom de rôle : les gestes en force (fiches `rbac`) décident. Chaque pose et chaque retrait est journalisé (RG-12) ; le journal d'audit porte la trace
/// du geste, la valeur appliquée reste locale.
class SurchargesPoste {
  SurchargesPoste(this.m, {required this.role});
  final Magasin m;
  final String role;

  /// La liste FERMÉE des réglages surchargeables (un réglage hors de cette liste est refusé : `SURCHARGE_CLE_INCONNUE`).
  static final List<ReglageSurchargeable> reglages = [
    ReglageSurchargeable(cleDelaiVerrouOrdinaire, 'Délai de verrou d’un poste ordinaire (minutes)', gesteReglageVerrouSecours, 'entier',
        min: definitionDeParametre(cleDelaiVerrouOrdinaire)?.min ?? delaiVerrouSecoursMin, max: definitionDeParametre(cleDelaiVerrouOrdinaire)?.max ?? delaiVerrouSecoursMax),
    const ReglageSurchargeable(cleDelaiVerrouSecours, 'Délai de verrou d’un poste de secours (minutes)', gesteReglageVerrouSecours, 'entier',
        min: delaiVerrouSecoursMin, max: delaiVerrouSecoursMax),
    const ReglageSurchargeable(cleImprimanteIntegree, 'Imprimante de caisse intégrée au boîtier MECeF', gesteReglageImprimanteCaisse, 'booleen'),
    const ReglageSurchargeable(cleImprimanteModele, 'Modèle de l’imprimante de caisse', gesteReglageImprimanteCaisse, 'texte'),
    const ReglageSurchargeable(cleImprimanteLargeurPapier, 'Largeur du papier de caisse (mm)', gesteReglageImprimanteCaisse, 'entier',
        min: imprimanteLargeurMinMm, max: imprimanteLargeurMaxMm),
    const ReglageSurchargeable(cleImprimanteInterface, 'Interface de l’imprimante de caisse', gesteReglageImprimanteCaisse, 'texte'),
  ];

  static ReglageSurchargeable? reglage(String cle) => reglages.where((r) => r.cle == cle).firstOrNull;

  /// La longueur maximale d'un texte (modèle, interface).
  static const int longueurTexteMax = 80;

  /// La surcharge de [cle] EN FORCE sur ce poste, `null` s'il n'y en a pas — et toujours `null` sur la mère.
  static Object? valeur(Magasin m, String cle) {
    final s = ServiceInstallation.de(m);
    if (s.estMere || reglage(cle) == null) return null;
    return s.surchargesPoste[cle];
  }

  /// La valeur EFFECTIVE sur ce poste : la surcharge du poste, sinon [clinique].
  static Object? effective(Magasin m, String cle, Object? clinique) => valeur(m, cle) ?? clinique;

  bool get _surMere => ServiceInstallation.de(m).estMere;

  /// Ce profil pose-t-il ou retire-t-il la surcharge de [cle] ? (Commande ABSENTE sinon.)
  bool peut(String cle) {
    final r = reglage(cle);
    if (r == null || _surMere) return false;
    final g = gestesDuMagasin(m);
    return g.peut(role, r.geste) || g.peut(role, gesteSystemeAdministrer);
  }

  static Map<String, Object?> _refus(String code, String motif, String geste) => {'ok': false, 'code': code, 'motif': motif, 'geste': geste};

  Map<String, Object?>? _controler(String cle) {
    final r = reglage(cle);
    if (r == null) return _refus('SURCHARGE_CLE_INCONNUE', 'Ce réglage n’est pas de ceux qu’un poste tient pour lui-même.', 'Le régler sur la mère, pour toute la clinique.');
    if (_surMere) return _refus('SURCHARGE_SUR_MERE', 'La mère tient la valeur de la clinique : elle n’a pas de valeur propre.', 'Régler la valeur de la clinique à son écran.');
    if (!peut(cle)) {
      return _refus('SURCHARGE_RESERVEE', 'Ce réglage de poste est réservé au détenteur du droit qui le règle, ou à l’administrateur du système.', 'Demander à l’administrateur.');
    }
    return null;
  }

  /// La valeur saisie, mise en forme, ou un refus nommé (`SURCHARGE_INVALIDE`).
  static ({Object? valeur, Map<String, Object?>? refus}) normaliser(ReglageSurchargeable r, Object? saisie) {
    switch (r.type) {
      case 'booleen':
        if (saisie is bool) return (valeur: saisie, refus: null);
        return (valeur: null, refus: _refus('SURCHARGE_INVALIDE', '« ${r.libelle} » vaut oui ou non.', 'Choisir oui ou non.'));
      case 'entier':
        final n = saisie is num ? saisie : num.tryParse('${saisie ?? ''}'.trim().replaceAll(',', '.'));
        if (n == null || n != n.roundToDouble() || (r.min != null && n < r.min!) || (r.max != null && n > r.max!)) {
          return (valeur: null, refus: _refus('SURCHARGE_INVALIDE', '« ${r.libelle} » est un nombre entier de ${r.min} à ${r.max}.', 'Saisir un nombre entier de ${r.min} à ${r.max}.'));
        }
        return (valeur: n.toInt(), refus: null);
      default:
        final t = '${saisie ?? ''}'.trim();
        if (t.isEmpty || t.length > longueurTexteMax) {
          return (valeur: null, refus: _refus('SURCHARGE_INVALIDE', '« ${r.libelle} » est un texte de 1 à $longueurTexteMax caractères.', 'Saisir le texte, ou retirer la valeur propre pour suivre la clinique.'));
        }
        return (valeur: t, refus: null);
    }
  }

  /// Pose la valeur propre à ce poste. Journalisé avec l'ancienne et la nouvelle valeur (RG-12).
  Future<Map<String, Object?>> poser(String cle, Object? saisie) async {
    final refus = _controler(cle);
    if (refus != null) return refus;
    final n = normaliser(reglage(cle)!, saisie);
    if (n.refus != null) return n.refus!;
    final avant = valeur(m, cle);
    await ServiceInstallation.de(m).poserSurchargePoste(cle, n.valeur);
    m.journaliser('Réglage propre à ce poste', 'M14', 'reglagePoste', cle, {'valeur': avant}, {'valeur': n.valeur});
    return {'ok': true, 'valeur': n.valeur, 'avant': avant};
  }

  /// Retire la valeur propre : le poste suit de nouveau la clinique. Journalisé (RG-12).
  Future<Map<String, Object?>> retirer(String cle) async {
    final refus = _controler(cle);
    if (refus != null) return refus;
    final avant = valeur(m, cle);
    await ServiceInstallation.de(m).poserSurchargePoste(cle, null);
    m.journaliser('Réglage propre à ce poste retiré', 'M14', 'reglagePoste', cle, {'valeur': avant}, {'valeur': null, 'suit': 'clinique'});
    return {'ok': true, 'avant': avant};
  }
}
