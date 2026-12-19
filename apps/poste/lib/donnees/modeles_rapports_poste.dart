import 'package:sigh_domaine/sigh_domaine.dart' as d;

import 'gestes_magasin.dart';
import 'magasin.dart';

/// LES MODÈLES DE RAPPORTS ÉDITABLES, côté poste (Direction, 23/11/2026) : l'orchestration du domaine `rap_modeles.dart` sur le magasin. Les RÈGLES (graine, versions, refus, import, export) sont au
/// domaine ; ici on contrôle le GESTE RÉSERVÉ `rapports_modeles_editer` de l'auteur (refait à chaque appel, jamais mis en cache : masquer un bouton ne protège rien), on écrit la version suivante et
/// on journalise (RG-12). Une version écrite ne se réécrit jamais (garde de la collection) ; archiver = ajouter une version « archivée » (RG-14).
class ModelesRapportsPoste {
  const ModelesRapportsPoste._();

  static d.RefusRapModele _refusGeste() => const d.RefusRapModele(d.codeModeleGesteReserve, 'Votre rôle ne détient pas le geste réservé « Éditer les modèles de rapports ».',
      'Demander à la Direction d’accorder ce geste à votre rôle (« Rôles & permissions »).');

  /// Le rôle détient-il le geste ? Aucun rôle n'est écrit ici : le droit vient des fiches de rôle (défaut du référentiel des gestes).
  static bool peutEditer(Magasin m, String role) => gestesDuMagasin(m).peut(role, d.gesteRapportsModelesEditer);

  static Iterable<Fiche> _fiches(Magasin m) => m.collection(d.colModelesRapports).actives;

  /// Les modèles en vigueur (graine comprise) ; [archives] : les modèles archivés aussi.
  static List<d.RapModeleEdite> enVigueur(Magasin m, {bool archives = false}) => d.rapModelesEnVigueur(_fiches(m), avecArchives: archives);

  static List<d.RapModeleEdite> historique(Magasin m, String code) => d.rapModeleHistorique(_fiches(m), code);

  static d.RapModeleEdite? parCode(Magasin m, String code) => d.rapModeleParCode(_fiches(m), code);

  static String _jour(Magasin m) => d.iso(m.horloge());

  /// Un code de lignée NEUF : propre au poste et à l'instant, jamais déjà pris (deux créations dans la même milliseconde ne partagent pas une lignée).
  static String _codeNeuf(Magasin m) {
    final base = d.rapCodeModele(m.etiquettePoste, m.horloge());
    final pris = {for (final f in _fiches(m)) '${f['code']}'};
    var code = base;
    for (var i = 2; pris.contains(code); i++) {
      code = '$base-$i';
    }
    return code;
  }

  static d.RapModeleEdite _ecrire(Magasin m, d.RapModeleEdite v, String action, {Object? avant}) {
    final ins = m.collection(d.colModelesRapports).inserer({'statut': 'actif', ...v.versFiche(), 'creePar': m.utilisateur}, prefixe: 'MRP');
    m.journaliser(action, 'RAP', 'Modèle de rapport', '${v.nom} v${v.version}', avant, {'code': v.code, 'version': v.version, 'motif': v.motif});
    return d.RapModeleEdite.depuisFiche(ins.fiche);
  }

  /// CRÉE un modèle (première version).
  static ({d.RapModeleEdite? modele, d.RefusRapModele? refus}) creer(Magasin m,
      {required String role, required String nom, required String destinataire, required List<String> sections, String introRiche = '', String conclusionRiche = ''}) {
    if (!peutEditer(m, role)) return (modele: null, refus: _refusGeste());
    final code = _codeNeuf(m);
    final refus = d.rapRefusModele(nom: nom, sections: sections, introRiche: introRiche, conclusionRiche: conclusionRiche, code: code, fiches: _fiches(m));
    if (refus != null) return (modele: null, refus: refus);
    final v = d.rapPremiereVersion(code: code, date: _jour(m), nom: nom, destinataire: destinataire, sections: sections, introRiche: introRiche, conclusionRiche: conclusionRiche);
    return (modele: _ecrire(m, v, 'Modèle de rapport créé'), refus: null);
  }

  /// MODIFIE un modèle : ajoute la version suivante, avec son motif. La graine n'est jamais touchée : sa version 0 reste lisible.
  static ({d.RapModeleEdite? modele, d.RefusRapModele? refus}) modifier(Magasin m,
      {required String role,
      required String code,
      required String motif,
      required String nom,
      required String destinataire,
      required List<String> sections,
      String introRiche = '',
      String conclusionRiche = ''}) {
    if (!peutEditer(m, role)) return (modele: null, refus: _refusGeste());
    final courant = parCode(m, code);
    if (courant == null) return (modele: null, refus: const d.RefusRapModele(d.codeModeleIntrouvable, 'Ce modèle n’existe plus.', 'Actualiser la liste des modèles.'));
    final refus = d.rapRefusModele(nom: nom, sections: sections, introRiche: introRiche, conclusionRiche: conclusionRiche, code: code, fiches: _fiches(m), nouvelleVersion: true, motif: motif);
    if (refus != null) return (modele: null, refus: refus);
    final v = d.rapNouvelleVersion(courant,
        date: _jour(m), motif: motif, nom: nom, destinataire: destinataire, sections: sections, introRiche: introRiche, conclusionRiche: conclusionRiche, creePar: m.utilisateur);
    return (modele: _ecrire(m, v, 'Modèle de rapport modifié', avant: {'version': courant.version, 'nom': courant.nom}), refus: null);
  }

  /// DUPLIQUE un modèle sous un nom « Copie de … » : un modèle neuf, première version.
  static ({d.RapModeleEdite? modele, d.RefusRapModele? refus}) dupliquer(Magasin m, {required String role, required String code}) {
    if (!peutEditer(m, role)) return (modele: null, refus: _refusGeste());
    final src = parCode(m, code);
    if (src == null) return (modele: null, refus: const d.RefusRapModele(d.codeModeleIntrouvable, 'Ce modèle n’existe plus.', 'Actualiser la liste des modèles.'));
    return creer(m,
        role: role, nom: d.rapNomDuplication(src.nom, _fiches(m)), destinataire: src.destinataire, sections: List<String>.of(src.sections), introRiche: src.introRiche, conclusionRiche: src.conclusionRiche);
  }

  /// ARCHIVE un modèle (RG-14) : ajoute une version « archivée », avec son motif ; rien n'est supprimé.
  static ({d.RapModeleEdite? modele, d.RefusRapModele? refus}) archiver(Magasin m, {required String role, required String code, required String motif}) {
    if (!peutEditer(m, role)) return (modele: null, refus: _refusGeste());
    final courant = parCode(m, code);
    if (courant == null) return (modele: null, refus: const d.RefusRapModele(d.codeModeleIntrouvable, 'Ce modèle n’existe plus.', 'Actualiser la liste des modèles.'));
    final refus = d.rapRefusArchivage(courant, motif);
    if (refus != null) return (modele: null, refus: refus);
    final v = d.rapVersionArchivage(courant, date: _jour(m), motif: motif, archive: true, creePar: m.utilisateur);
    return (modele: _ecrire(m, v, 'Modèle de rapport archivé', avant: {'version': courant.version, 'archive': false}), refus: null);
  }

  /// RÉTABLIT un modèle archivé : ajoute une version « active ».
  static ({d.RapModeleEdite? modele, d.RefusRapModele? refus}) retablir(Magasin m, {required String role, required String code, required String motif}) {
    if (!peutEditer(m, role)) return (modele: null, refus: _refusGeste());
    final courant = parCode(m, code);
    if (courant == null) return (modele: null, refus: const d.RefusRapModele(d.codeModeleIntrouvable, 'Ce modèle n’existe plus.', 'Actualiser la liste des modèles.'));
    if (motif.trim().isEmpty) return (modele: null, refus: const d.RefusRapModele(d.codeModeleRapportMotifRequis, 'Rétablir un modèle se dit avec son motif.', 'Dire pourquoi le modèle est rétabli.'));
    final nomPris = enVigueur(m).any((x) => x.code != code && x.nom.trim().toLowerCase() == courant.nom.trim().toLowerCase());
    if (nomPris) return (modele: null, refus: d.RefusRapModele(d.codeModeleNomEnDouble, 'Un modèle « ${courant.nom} » existe déjà.', 'Renommer l’un des deux modèles avant de rétablir.'));
    final v = d.rapVersionArchivage(courant, date: _jour(m), motif: motif, archive: false, creePar: m.utilisateur);
    return (modele: _ecrire(m, v, 'Modèle de rapport rétabli', avant: {'version': courant.version, 'archive': true}), refus: null);
  }

  /// IMPORTE un modèle depuis le contenu d'un fichier JSON du logiciel : un modèle NEUF (le fichier ne choisit pas l'identité). Refus nommés du domaine.
  static ({d.RapModeleEdite? modele, d.RefusRapModele? refus}) importer(Magasin m, {required String role, required String contenu}) {
    if (!peutEditer(m, role)) return (modele: null, refus: _refusGeste());
    final r = d.rapModeleImporter(contenu, code: _codeNeuf(m), date: _jour(m), creePar: m.utilisateur);
    if (r.refus != null) return (modele: null, refus: r.refus);
    final v = r.modele!;
    final refus = d.rapRefusModele(
        nom: v.nom, sections: v.sections, introRiche: v.introRiche, conclusionRiche: v.conclusionRiche, code: v.code, fiches: _fiches(m));
    if (refus != null) return (modele: null, refus: refus);
    return (modele: _ecrire(m, v, 'Modèle de rapport importé'), refus: null);
  }
}
