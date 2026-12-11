import 'package:sigh_domaine/sigh_domaine.dart';

/// Une ligne de signature d'une pièce. Le NOM n'est jamais écrit dans le code : une signature qui porte une [qualite] (`PaiQualite`) et pas de nom reçoit,
/// à l'aperçu et au PDF (`afficherApercu`), le nom de l'agent qui porte cette qualité au dossier du personnel ; sans titulaire, la pièce imprime une
/// ligne de signature sans nom, que l'on signe à la main.
class Signature {
  const Signature(this.role, {this.nom, this.mention = 'Signature', this.qualite, this.nomFige = false});
  final String role;
  final String? nom;
  final String mention;
  final PaiQualite? qualite;

  /// Le [nom] est celui du signataire ENREGISTRÉ sur la pièce (l'opérateur, le laborantin, celui qui a dispensé) : l'organigramme ne porte que le titulaire ACTUEL, il ne
  /// remplace donc JAMAIS ce nom, même vide (un signataire d'époque ne se devine pas : la ligne reste sans nom, à signer à la main). La [qualite] ne sert alors qu'à lire l'intitulé.
  final bool nomFige;

  /// La même signature, avec le nom lu au personnel.
  Signature avecNom(String? n) => Signature(role, nom: n, mention: mention, qualite: qualite, nomFige: nomFige);

  /// La même signature, avec l'INTITULÉ du poste lu à l'organigramme : [role] n'est alors que le repli écrit à l'appelant, remplacé par ce que l'organigramme nomme.
  Signature avecIntitule(String i) => Signature(i, nom: nom, mention: mention, qualite: qualite, nomFige: nomFige);

  /// Reste-t-il à lire le nom de cette signature au personnel ?
  bool get aResoudre => qualite != null && !nomFige && (nom == null || nom!.isEmpty);
}

/// Pièce A4 (`P.etat`) : en-tête légal UNIQUE (jamais passé par l'appelant), titre, filtres en force, contenu tabulaire dont le total est
/// calculé, lieu et date, signatures, pied normalisé (utilisateur, date/heure, identifiant). Une seule description pour l'aperçu ET le PDF.
/// Un bloc de contenu d'une pièce, dans l'ordre d'impression : le même ordre sert l'aperçu et le PDF.
sealed class BlocPiece {
  const BlocPiece();
}

class BlocTableau extends BlocPiece {
  const BlocTableau(this.tableau, {this.titre, this.alerte = false});
  final TableauEtat tableau;

  /// Intertitre (« Prestations réglées », « Reste à régler ») ; `alerte` le met en rouge.
  final String? titre;
  final bool alerte;
}

class BlocTexte extends BlocPiece {
  const BlocTexte(this.texte, {this.gras = false, this.italique = false, this.solidaire = false});
  final String texte;
  final bool gras;
  final bool italique;

  /// Vrai : intertitre ou libellé qui reste SUR LA MÊME PAGE que le bloc qui le suit (au PDF, jamais seul en bas de page) ; ignoré par l'aperçu, qui ne se coupe pas en pages.
  final bool solidaire;
}

/// Un TEXTE RICHE (introduction, conclusion d'un rapport, 23/11/2026) : les lignes typées rendues par le domaine (`texteRicheLignes`) : titres, puces, numéros, citations, gras / italique / souligné,
/// alignement. Le PDF et l'aperçu partent de la même description, sur le papier à en-tête officiel (aucune police, couleur ou taille libre : le gabarit règle la mise en forme).
class BlocRiche extends BlocPiece {
  const BlocRiche(this.lignes);
  final List<LigneRiche> lignes;
}

/// Un CODE QR imprimé (essai piloté du 25/11/2026 : le QR de la clé de la clinique sur la feuille du code d'appairage d'un téléphone). Noir sur blanc, zone de silence
/// comprise, la même matrice à l'aperçu et au PDF ; [legende] s'écrit dessous.
class BlocQr extends BlocPiece {
  const BlocQr(this.texte, {this.legende, this.coteMm = 40});
  final String texte;
  final String? legende;
  final double coteMm;
}

/// LE BLOC FISCAL d'une facture normalisée (Direction, 27/11/2026, d'après l'exemple du dispositif e-MECeF) : un cadre en pointillés, centré : titre, lignes (NIM, code
/// MECeF/DGI), le QR, le contenu du QR en clair, la date de normalisation. [echantillon] : un exemplaire de présentation, filigrané « ÉCHANTILLON — SANS VALEUR FISCALE ».
class BlocCadreFiscal extends BlocPiece {
  const BlocCadreFiscal({required this.titre, required this.lignes, required this.qr, this.contenuQr, this.pied, this.echantillon = false});
  final String titre;
  final List<String> lignes;
  final String qr;
  final String? contenuQr;
  final String? pied;
  final bool echantillon;
}

/// LE FORMULAIRE IMPRIMÉ (Direction, 27/11/2026 : « le format exact » des formulaires officiels fournis) : une grille de cellules bordées, chacune portant des lignes de
/// morceaux (texte, case à cocher, valeur ou pointillés à remplir). Un groupe pose, à droite de plusieurs rangées, une cellule haute (le cadre « Observations »).
/// UNE description pour l'aperçu et le PDF.
sealed class PartForm {
  const PartForm();
}

/// Un texte (gras, italique, centré selon la cellule).
class TxtForm extends PartForm {
  const TxtForm(this.texte, {this.gras = false, this.italique = false});
  final String texte;
  final bool gras, italique;
}

/// Une case à cocher avec son libellé (avant la case, ou après si [apres]) ; [cochee] la marque d'une croix.
class CaseForm extends PartForm {
  const CaseForm(this.libelle, {this.cochee = false, this.apres = false});
  final String libelle;
  final bool cochee, apres;
}

/// Une valeur à remplir : la valeur saisie (soulignée) ou, vide, des pointillés de [largeurMm].
class PointsForm extends PartForm {
  const PointsForm(this.valeur, {this.largeurMm = 40});
  final String valeur;
  final double largeurMm;
}

/// Des pointillés de [largeurMm], coupés par des espaces (un mot trop long ne se coupe pas : il dépasserait la cellule).
String pointillesForm(double largeurMm) => List.filled((largeurMm / 9).ceil().clamp(1, 40), '..........').join(' ');

class CelluleForm {
  const CelluleForm(this.lignes, {this.flex = 1, this.hauteurMm = 0, this.centre = false, this.taille});
  final List<List<PartForm>> lignes;
  final int flex;
  final double hauteurMm;
  final bool centre;

  /// Corps du texte de la cellule (points) ; vide : le corps du formulaire.
  final double? taille;
}

sealed class LigneFormulaire {
  const LigneFormulaire();
}

class RangeeForm extends LigneFormulaire {
  const RangeeForm(this.cellules);
  final List<CelluleForm> cellules;
}

class GroupeForm extends LigneFormulaire {
  const GroupeForm(this.gauche, this.droite, {this.flexGauche = 10, this.flexDroite = 3, this.avant, this.flexAvant = 4});
  final List<RangeeForm> gauche;
  final CelluleForm droite;
  final int flexGauche, flexDroite;

  /// Une cellule HAUTE posée avant les rangées (la colonne « Missions » d'une description de poste, qui couvre toutes les activités de la mission) ; `null` : pas de colonne.
  final CelluleForm? avant;
  final int flexAvant;
}

/// UN DESSIN VECTORIEL imprimé (la grille du partogramme) : des primitives en millimètres, rendues à l'identique à l'aperçu et au PDF.
sealed class PrimDessin {
  const PrimDessin();
}

class TraitD extends PrimDessin {
  const TraitD(this.x1, this.y1, this.x2, this.y2, {this.epaisseur = 0.2, this.gris = 0, this.tirets = false});
  final double x1, y1, x2, y2, epaisseur, gris;
  final bool tirets;
}

class RectD extends PrimDessin {
  const RectD(this.x, this.y, this.l, this.h, {this.epaisseur = 0.2, this.remplissage});
  final double x, y, l, h, epaisseur;

  /// 0 (noir) à 1 (blanc) ; null : pas de remplissage.
  final double? remplissage;
}

class CercleD extends PrimDessin {
  const CercleD(this.x, this.y, this.r, {this.plein = false, this.epaisseur = 0.3});
  final double x, y, r, epaisseur;
  final bool plein;
}

class CroixD extends PrimDessin {
  const CroixD(this.x, this.y, this.t, {this.epaisseur = 0.35});
  final double x, y, t, epaisseur;
}

class TexteD extends PrimDessin {
  const TexteD(this.x, this.y, this.texte, {this.taille = 6, this.gras = false, this.centre = false});
  final double x, y, taille;
  final String texte;
  final bool gras, centre;
}

class BlocDessin extends BlocPiece {
  const BlocDessin(this.largeurMm, this.hauteurMm, this.primitives);
  final double largeurMm, hauteurMm;
  final List<PrimDessin> primitives;
}

/// LE BLOC FISCAL COMPACT d'une facture normalisée, tel que le modèle de facture adressée à l'assureur le pose (10/12/2026) : le QR à gauche, « CODE MECeF/DGI » et le code,
/// puis « MECeF NIM », « MECeF Compteurs », « MECeF Heure » à droite, dans un cadre. Il n'existe que pour une pièce réellement normalisée (rien n'est fabriqué).
class MecefFacture {
  const MecefFacture({required this.qr, required this.code, this.nim = '', this.compteurs = '', this.heure = '', this.echantillon = false});
  final String qr, code, nim, compteurs, heure;

  /// Exemplaire de démonstration : filigrané « ÉCHANTILLON — SANS VALEUR FISCALE ».
  final bool echantillon;

  List<String> get lignes => ['MECeF NIM : ${nim.isEmpty ? '—' : nim}', 'MECeF Compteurs : ${compteurs.isEmpty ? '—' : compteurs}', 'MECeF Heure : ${heure.isEmpty ? '—' : heure}'];
}

/// Un cadre titré de l'en-tête d'une facture (« ASSUREUR », « ASSURÉ », « PATIENT ») : le titre en étiquette foncée, les lignes dessous.
class CadreFacture {
  const CadreFacture(this.titre, this.lignes);
  final String titre;
  final List<String> lignes;
}

/// L'EN-TÊTE D'UNE FACTURE A4 (modèle de facture adressée à l'assureur, 10/12/2026), posé sous l'en-tête légal et AVANT le titre : à gauche « OPERATEUR : » puis le bloc
/// fiscal ([mecef], facture normalisée) ou, à sa place, le cadre de la pro-forma ([avertissement]) ; à droite « DATE : » puis les cadres (assureur, assuré, patient).
/// Aucune donnée n'est écrite ici : tout vient de la pièce et de l'identité de la clinique.
class BlocEnteteFacture extends BlocPiece {
  const BlocEnteteFacture({required this.operateur, required this.date, this.mecef, this.avertissement, this.cadres = const []});
  final String operateur;
  final String date;
  final MecefFacture? mecef;
  final String? avertissement;
  final List<CadreFacture> cadres;

  List<String> get textes => [
        'OPERATEUR : $operateur',
        'DATE : $date',
        if (mecef != null) ...['CODE MECeF/DGI', mecef!.code, ...mecef!.lignes],
        if (avertissement != null) avertissement!,
        for (final c in cadres) ...[c.titre, ...c.lignes],
      ];
}

/// DEUX COLONNES côte à côte (le pied d'une facture : les parts à gauche, l'arrêté en lettres à droite) ; chaque colonne est une suite de blocs simples (texte, tableau).
class BlocColonnes extends BlocPiece {
  const BlocColonnes(this.gauche, this.droite, {this.flexGauche = 1, this.flexDroite = 1});
  final List<BlocPiece> gauche, droite;
  final int flexGauche, flexDroite;
}

/// Un saut de page (une pièce de plusieurs fiches : chacune commence sa page) ; à l'aperçu, un simple intervalle.
class SautDePage extends BlocPiece {
  const SautDePage();
}

class BlocFormulaire extends BlocPiece {
  const BlocFormulaire(this.lignes, {this.serre = false});
  final List<LigneFormulaire> lignes;

  /// Vrai : marges verticales des cellules réduites (grille longue qui doit tenir sur la page du formulaire papier).
  final bool serre;

  Iterable<CelluleForm> get cellules sync* {
    for (final l in lignes) {
      switch (l) {
        case RangeeForm(:final cellules):
          yield* cellules;
        case GroupeForm(:final gauche, :final droite, :final avant):
          if (avant != null) yield avant;
          for (final r in gauche) {
            yield* r.cellules;
          }
          yield droite;
      }
    }
  }

  List<String> get textes => [
        for (final c in cellules)
          for (final l in c.lignes)
            for (final p in l)
              switch (p) {
                TxtForm(:final texte) => texte,
                CaseForm(:final libelle) => libelle,
                PointsForm(:final valeur) => valeur,
              }
      ];
}

/// Le bloc d'un champ passé à l'éditeur riche avec `stockageTexte` (audit du 25/11/2026) : le document `<nom>Riche` rendu en lignes typées quand la fiche le porte, sinon le texte brut d'avant
/// ([vide] quand il manque). Une fiche écrite avant l'éditeur riche s'imprime donc comme avant.
BlocPiece blocTexteOuRiche(Map<String, Object?> fiche, String nom, {String vide = '—'}) {
  final riche = '${fiche['${nom}Riche'] ?? ''}';
  if (riche.trim().isNotEmpty && !texteRicheVide(riche)) return BlocRiche(texteRicheLignes(riche));
  final t = '${fiche[nom] ?? ''}'.trim();
  return BlocTexte(t.isEmpty ? vide : t);
}

/// AUCUNE MENTION DE NOTE DE SERVICE SUR UNE PIÈCE IMPRIMÉE (Direction, 25/11/2026 : « plus aucune mention à l'écran ni sur papier ») : le titre, le sous-titre, le cartouche, les filtres et
/// les blocs de texte d'une pièce passent par `sansMentionNoteService`. Une ligne de cartouche qui ne portait que la référence d'une note disparaît. La donnée de base (référence de la note,
/// source d'un barème, journal) reste entière : seul ce qui s'imprime est épuré.
List<(String, String)> _lignesSansMentionNs(List<(String, String)> lignes) => [
      for (final (l, v) in lignes)
        if (sansMentionNoteService(v).isNotEmpty || v.trim().isEmpty) (l, sansMentionNoteService(v, siVide: v.trim().isEmpty ? v : ''))
    ];

BlocPiece _blocSansMentionNs(BlocPiece b) => switch (b) {
      BlocTexte() => BlocTexte(sansMentionNoteService(b.texte), gras: b.gras, italique: b.italique, solidaire: b.solidaire),
      BlocColonnes() => BlocColonnes([for (final x in b.gauche) _blocSansMentionNs(x)], [for (final x in b.droite) _blocSansMentionNs(x)],
          flexGauche: b.flexGauche, flexDroite: b.flexDroite),
      _ => b,
    };

/// L'EN-TÊTE DE LA LIASSE FISCALE (Direction, 27/11/2026 : les états financiers s'impriment comme les pages de la liasse déposée à la Direction Générale des Impôts) : les trois blocs du
/// formulaire (ministère, cabinet, QR du code de dépôt) puis la date de dépôt, la dénomination sociale et l'IFU. Une pièce qui le porte n'imprime pas l'en-tête de la clinique.
class EnteteLiasse {
  const EnteteLiasse({required this.code, required this.dateDepot, required this.denomination, required this.ifu});
  final String code, dateDepot, denomination, ifu;

  static const ministere = ['MINISTÈRE DE L’ÉCONOMIE', 'ET DES FINANCES', 'RÉPUBLIQUE DU BÉNIN'];
  static const cabinet = ['Cabinet', 'Secrétariat Général', 'Direction Générale des Impôts'];
  static const pied = 'Direction Générale des Impôts - Boulevard de la Marina, Cotonou - République du Bénin';

  List<(String, String)> get lignes => [('Date de dépôt :', dateDepot), ('Dénomination sociale :', denomination), ('IFU :', ifu)];
}

class PieceA4 {
  PieceA4({
    required String titre,
    required this.reference,
    required this.utilisateur,
    required this.edite,
    String? sousTitre,
    List<TableauEtat> tableaux = const [],
    List<BlocPiece> blocs = const [],
    List<(String, String)> cartouche = const [],
    List<(String, String)> filtres = const [],
    this.signatures = const [],
    this.lieuDate = true,
    this.filigrane,
    this.identite,
    this.paysage = false,
    this.liasse,
    List<BlocPiece> blocsAvantTitre = const [],
  })  : titre = sansMentionNoteService(titre, siVide: titre),
        blocsAvantTitre = [for (final b in blocsAvantTitre) _blocSansMentionNs(b)],
        sousTitre = sousTitre == null || sansMentionNoteService(sousTitre).isEmpty ? null : sansMentionNoteService(sousTitre),
        cartouche = _lignesSansMentionNs(cartouche),
        filtres = _lignesSansMentionNs(filtres),
        blocs = [for (final b in blocs) _blocSansMentionNs(b), for (final t in tableaux) BlocTableau(t)];

  /// Les TEXTES que la pièce imprime (titre, sous-titre, cartouche, filtres, blocs de texte, lignes riches, en-têtes et cellules des tableaux, signatures) : ce que les tests relisent pour
  /// refuser une mention de note de service sur le papier.
  List<String> get textesImprimes => [
        titre,
        if (sousTitre != null) sousTitre!,
        for (final (l, v) in [...cartouche, ...filtres]) ...[l, v],
        for (final b in blocsTousNiveaux)
          ...switch (b) {
            BlocTexte(:final texte) => [texte],
            BlocRiche(:final lignes) => [for (final l in lignes) l.texte],
            // Le QR imprime un code, jamais une phrase : seule sa légende est un texte.
            BlocQr(:final legende) => [if (legende != null) legende],
            BlocFormulaire() => b.textes,
            SautDePage() => const <String>[],
            BlocDessin(:final primitives) => [for (final p in primitives) if (p is TexteD) p.texte],
            BlocCadreFiscal(:final titre, :final lignes, :final contenuQr, :final pied) => [titre, ...lignes, if (contenuQr != null) contenuQr, if (pied != null) pied],
            BlocEnteteFacture() => b.textes,
            BlocColonnes() => const <String>[],
            BlocTableau(:final tableau, :final titre) => [
                if (titre != null) titre,
                for (final c in tableau.colonnes) c.libelle,
                for (final r in tableau.lignes)
                  for (final c in tableau.colonnes) '${c.valeur(r) ?? ''}',
              ],
          },
        for (final s in signatures) ...[s.role, s.nom ?? '', s.mention],
        if (liasse != null) ...[...EnteteLiasse.ministere, ...EnteteLiasse.cabinet, EnteteLiasse.pied, for (final (l, v) in liasse!.lignes) ...[l, v]],
      ];

  /// Non nul : la pièce porte l'en-tête et le pied de la liasse fiscale, pas ceux de la clinique.
  final EnteteLiasse? liasse;

  /// A4 en PAYSAGE (297 × 210 mm) pour un état dont les colonnes ne tiennent pas en portrait (le plan de travail annuel, lot PTA, 17/11/2026). Même en-tête légal unique,
  /// même pied normalisé : seule l'orientation de la feuille change, à l'aperçu comme au PDF.
  final bool paysage;

  /// L'IDENTITÉ LÉGALE que la pièce imprime (en-tête et pied) : la version en force À LA DATE DE LA PIÈCE (`P.etat({date})`, Direction 06/11/2026). Une
  /// facture, un avoir ou un reçu la fixent à leur date ; `null` : l'aperçu la résout à la date d'édition depuis le magasin (sans magasin, la semence).
  final IdentiteImprimee? identite;

  /// La même pièce, avec son identité fixée.
  PieceA4 avecIdentite(IdentiteImprimee i) => PieceA4(
      titre: titre,
      reference: reference,
      utilisateur: utilisateur,
      edite: edite,
      sousTitre: sousTitre,
      blocs: blocs,
      blocsAvantTitre: blocsAvantTitre,
      cartouche: cartouche,
      filtres: filtres,
      signatures: signatures,
      lieuDate: lieuDate,
      filigrane: filigrane,
      identite: i,
      paysage: paysage,
      liasse: liasse);

  /// La même pièce, avec ses signatures lues au dossier du personnel et à l'organigramme (voir [Signature.qualite]) : le NOM d'un signataire vient du dossier du personnel
  /// (le titulaire courant), son INTITULÉ du poste de l'organigramme ([postes], collection `postes`) quand celui-ci en nomme un, jamais du code. L'organigramme ne porte que le
  /// titulaire ACTUEL : une pièce rééditée plus tard porte l'intitulé en vigueur, jamais un signataire d'époque deviné. Sans poste lisible, l'intitulé écrit à l'appelant reste le repli.
  PieceA4 avecSignatures(Iterable<Map<String, Object?>> personnel, {Iterable<Map<String, Object?>> postes = const []}) => !signatures.any((s) => s.qualite != null)
      ? this
      : PieceA4(
          titre: titre,
          reference: reference,
          utilisateur: utilisateur,
          edite: edite,
          sousTitre: sousTitre,
          blocs: blocs,
          blocsAvantTitre: blocsAvantTitre,
          cartouche: cartouche,
          filtres: filtres,
          signatures: [
            for (final s in signatures)
              () {
                if (s.qualite == null) return s;
                // La signature de la direction administrative s'écrit « La Direction » sur toute pièce (Direction, 27/11/2026) : l'intitulé du poste ne la remplace pas, le NOM du titulaire reste lu au dossier.
                final intitule = postes.isEmpty || s.qualite == PaiQualite.daf ? null : paiIntituleSignataire(postes, s.qualite!);
                final avecIntitule = intitule == null ? s : s.avecIntitule(intitule);
                return avecIntitule.aResoudre ? avecIntitule.avecNom(paiSignataire(personnel, s.qualite!)) : avecIntitule;
              }()
          ],
          lieuDate: lieuDate,
          filigrane: filigrane,
          identite: identite,
          paysage: paysage,
          liasse: liasse);

  /// L'identité effectivement imprimée : celle fixée, sinon la semence.
  IdentiteImprimee get identiteImprimee => identite ?? IdentiteImprimee.semence;

  final String titre;
  final String? sousTitre;
  final List<BlocPiece> blocs;

  /// Les blocs posés SOUS l'en-tête légal et AVANT le titre (l'en-tête d'une facture : opérateur, bloc fiscal, date, cadres de l'assureur et de l'assuré).
  final List<BlocPiece> blocsAvantTitre;

  /// Tous les blocs de la pièce, à plat : ceux d'avant le titre, ceux du corps, et le contenu des colonnes ([BlocColonnes]) ; ce que les essais relisent.
  List<BlocPiece> get blocsTousNiveaux {
    final r = <BlocPiece>[];
    void ajouter(BlocPiece b) {
      r.add(b);
      if (b is BlocColonnes) {
        for (final x in [...b.gauche, ...b.droite]) {
          ajouter(x);
        }
      }
    }

    for (final b in [...blocsAvantTitre, ...blocs]) {
      ajouter(b);
    }
    return r;
  }

  /// Cartouche d'en-tête de pièce : (libellé, valeur), sur deux colonnes.
  final List<(String, String)> cartouche;

  /// Filtres appliqués à l'état, (libellé, valeur) : un état tiré d'un écran filtré ne montre qu'une PARTIE des données, et doit le dire.
  final List<(String, String)> filtres;
  final List<Signature> signatures;
  final bool lieuDate;
  final String? filigrane;
  final String reference;
  final String utilisateur;
  final DateTime edite;

  /// Référence `CBG-AAAAMMJJ-NNNN`, préfixée du sigle de la clinique (`compteur` s'incrémente à chaque édition, comme la maquette).
  static String reference_(DateTime d, int compteur) =>
      '${IdentiteClinique.sigle}-${iso(d).replaceAll('-', '')}-${compteur.toString().padLeft(4, '0')}';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// FICHE DOCUMENTAIRE PAYSAGE : le gabarit des fiches de la clinique qui ne sont pas des états tabulaires (organigramme, procédures, fiches de poste…).
// Cartouche à quatre cases (logo · titre en deux étages · référence/date/version/page), contenu libre, pied normalisé. Une seule description pour l'aperçu
// (`FeuilleFichePaysage`) ET le PDF (`pdfFichePaysage`) : ni l'un ni l'autre ne porte une cote, elles sont toutes ici.
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Une page de fiche paysage.
sealed class PageFiche {
  const PageFiche();
}

/// Le graphe de l'organigramme, dessiné depuis la scène que le domaine a bâtie sur les fiches de postes.
class PageGraphe extends PageFiche {
  const PageGraphe(this.scene);
  final SceneOrganigramme scene;
}

/// Une page de légende : une ligne par abréviation, le code en gras suivi de son sens.
class PageLegende extends PageFiche {
  const PageLegende(this.lignes);
  final List<LigneLegende> lignes;
}

/// Les cotes du gabarit paysage (A4 297 × 210 mm), en millimètres. UN seul jeu pour les deux rendus.
class GabaritFichePaysage {
  const GabaritFichePaysage();
  double get largeur => 297;
  double get hauteur => 210;
  double get margeHaut => 8;
  double get margeCote => 6;
  double get margeBas => 7;

  /// Cartouche : largeur centrée, hauteur, part des trois colonnes (logo, titre, références) et parts des deux étages du titre / des quatre lignes de droite.
  double get cartoucheLargeur => 213;
  double get cartoucheHauteur => 21;
  List<int> get colonnes => const [12, 69, 19];
  List<int> get etagesTitre => const [55, 45];
  List<int> get lignesDroite => const [34, 26, 23, 24];

  /// Écart entre le cartouche et le contenu ; hauteur réservée au pied (deux lignes d'adresse, la mention, la ligne de traçabilité).
  double get ecartContenu => 3;
  double get hauteurPied => 17;

  /// La zone du graphe : sous le cartouche, au-dessus du pied.
  double get zoneLargeur => largeur - 2 * margeCote;
  double get zoneHauteur => hauteur - margeHaut - cartoucheHauteur - ecartContenu - hauteurPied - margeBas;

  /// Habillage des cases : marges du libellé clair dans la case foncée, en unités de grille, épaisseur du bord ; trait fin du graphe en millimètres.
  double get insetX => 12;
  double get insetY => 6;
  double get bordUnites => 4;
  double get traitMm => 0.22;

  /// Légende : retrait gauche (aligné sur le cartouche), haut, hauteur de ligne, corps (points).
  double get legendeGauche => (largeur - cartoucheLargeur) / 2;
  double get legendeHaut => 9;
  double get legendeLigne => 7.4;
  double get legendeCorps => 11;
}

class FichePaysage {
  FichePaysage({
    required this.fiche,
    required this.pages,
    required this.reference,
    required this.utilisateur,
    required this.edite,
    required this.identite,
  });

  /// Les paramètres de la fiche, lus en base (référence, date, version, titres, mention).
  final ParametresFiche fiche;
  final List<PageFiche> pages;

  /// Identifiant unique de l'édition (`CBG-AAAAMMJJ-NNNN`).
  final String reference;
  final String utilisateur;
  final DateTime edite;
  final IdentiteImprimee identite;

  String get titre => '${fiche.titreHaut} — ${fiche.titre}';

  /// Les quatre lignes du cartouche pour la page [i] (0 = première) : « Page n sur N » vient du nombre RÉEL de pages.
  List<String> cartouche(int i) => fiche.lignesCartouche(i + 1, pages.length);

  /// Les deux lignes d'identité du pied, lues de l'IDENTITÉ de la clinique, jamais recopiées : dénomination, boîte postale, téléphones / IFU, e-mail.
  List<String> get pied {
    final tel = identite.telephones.isEmpty ? '' : 'TEL : ${identite.telephones.join(' / ')}';
    return [
      [identite.nom, identite.bp, tel].where((p) => p.trim().isNotEmpty).join(' - '),
      [if (identite.ifu.isNotEmpty) 'IFU : ${identite.ifu}', if (identite.email.isNotEmpty) 'Email : ${identite.email}'].join(' - '),
    ];
  }

  /// La ligne de traçabilité (utilisateur, date et heure, identifiant) : la mention normalisée de toute pièce éditée.
  String get tracabilite => 'Document généré par $utilisateur le ${dateHeure(edite)} — Réf. document : $reference — ${EnteteTroisZones.depuis(identite).editeDepuis}';
}
