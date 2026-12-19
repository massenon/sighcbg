/// LA MÉDECINE DU TRAVAIL — cœur de métier de la clinique, seule spécialité aux écrans propres : visites d'embauche, périodique et de reprise, fiche
/// d'aptitude, entreprises clientes et leurs salariés, conventions de visites. Règles pures, rejouées par `test/spec_travail_test.dart`.
///
/// Trois partis pris :
///  * l'ENTREPRISE CLIENTE est un souscripteur de catégorie « entreprise » (M9) et ses SALARIÉS sont les patients qui lui sont rattachés : une seconde
///    liste divergerait de la première au premier recrutement. Les écrans de médecine du travail en sont des VUES ;
///  * la FICHE D'APTITUDE est une pièce certifiante TARIFÉE par la caisse, comme les quatorze autres : elle réutilise `patFacturerPiece` (grille MT-FAP) ;
///  * la CONVENTION de visites est la seule donnée nouvelle : période, périodicité, nombre de visites prévues — l'entreprise ne s'y recopie pas.
library;

import '../parametres/elements_reference.dart' show refCle, refCodeNature, refLibelleSaisi;
import '../parametres/listes_reference.dart' show ListesReference;
import '../format/format_fr.dart';
import '../parametres/parametres_clinique.dart' show seuilSeme;
import '../patients/pat_pieces.dart' show PatTypePiece, patTypesPieceDe;
import '../referentiels/regles.dart' show joursEntre;
import '../numerotation/numerotation.dart';

typedef FicheMdt = Map<String, Object?>;

/// Les trois visites réglementaires. `acte` et `codeTarif` renvoient au catalogue (actes MT01 à MT03, grille MT-EMB / MT-PER / MT-REP).
class MdtNature {
  const MdtNature(this.code, this.libelle, this.acte, this.codeTarif);
  final String code;
  final String libelle;
  final String acte;
  final String codeTarif;
}

const mdtNatures = <MdtNature>[
  MdtNature('embauche', 'Visite médicale d’embauche', 'MT01', 'MT-EMB'),
  MdtNature('periodique', 'Visite médicale périodique', 'MT02', 'MT-PER'),
  MdtNature('reprise', 'Visite médicale de reprise', 'MT03', 'MT-REP'),
];

MdtNature? mdtNature(Object? code) => mdtNatures.where((n) => n.code == code || n.libelle == code).firstOrNull;

/// L'option « Autre… » / « Autre entreprise… » des listes de la visite (23/11/2026) : une valeur d'option, jamais un code de nature ni un identifiant d'entreprise. Elle ouvre la saisie libre.
const mdtChoixAutre = '__autre__';

/// Un refus nommé de la visite : code, motif lisible, geste de correction.
typedef MdtRefus = ({String code, String motif, String geste});

/// La nature RETENUE pour une visite : l'une des trois réglementaires (acte et grille), ou une nature ajoutée par saisie libre (`autre-…`). Au sortir de [mdtResoudreNature] une nature ajoutée n'a pas
/// encore d'acte : l'écran lui en crée un au catalogue (voir [mdtPrestationNature]), SANS prix — le logiciel n'invente aucun tarif : la visite s'enregistre, la caisse DIT que le prix est à valider.
class MdtNatureRetenue {
  const MdtNatureRetenue(this.code, this.libelle, {this.acte, this.codeTarif, this.ajoutee = false});
  final String code;
  final String libelle;
  final String? acte;
  final String? codeTarif;

  /// Vrai quand le libellé vient d'une saisie libre (il enrichit alors le référentiel des natures).
  final bool ajoutee;
  bool get tarifee => acte != null;
}

/// UNE NATURE AJOUTÉE A SON ACTE ET SA PRESTATION AU CATALOGUE TARIFAIRE (Direction, 23/11/2026) : à l'ajout de la nature, le logiciel crée la prestation correspondante (famille
/// « consultation », secteur « Médecine du travail », comme les trois visites réglementaires) SANS PRIX : le prix est « à valider », jamais proposé ni inventé ; la Direction le pose par
/// « Tarifs et prix ». Dès qu'il est validé, la visite génère sa pièce de caisse ; d'ici là elle s'enregistre et l'écran le dit nommément ([mdtNoteNatureSansPrix]).
const mdtSecteurActesTravail = 'Médecine du travail';

/// Le code d'acte de la prochaine nature ajoutée : `MT06`, `MT07`… (le premier libre parmi [codesPris], acte ou grille, archivés compris : un code ne se réutilise jamais).
String mdtCodeActeNature(Iterable<String> codesPris) {
  final pris = {for (final c in codesPris) c.trim().toUpperCase()};
  for (var n = 6;; n++) {
    final code = 'MT${n.toString().padLeft(2, '0')}';
    if (!pris.contains(code) && !pris.contains(mdtCodeGrilleNature(code))) return code;
  }
}

/// Le code de grille de la prestation d'une nature ajoutée : `MT-N06` pour l'acte `MT06`.
String mdtCodeGrilleNature(String codeActe) => 'MT-N${codeActe.replaceFirst(RegExp(r'^MT'), '')}';

/// La prestation du catalogue tarifaire d'une nature ajoutée : identité seule, aucune version de prix (« jamais tarifé »).
Map<String, Object?> mdtPrestationNature({required String libelle, required String codeActe}) {
  final grille = mdtCodeGrilleNature(codeActe);
  return {
    'id': codeActe,
    'code': codeActe,
    'codeActe': codeActe,
    'codeGrille': grille,
    'codesAlias': [grille],
    'libelle': libelle,
    'famille': 'CONSULTATION',
    'secteur': mdtSecteurActesTravail,
    'statut': 'actif',
    'aValider': true,
    'source': 'Nature de visite de médecine du travail ajoutée le 23/11/2026 : acte créé sans prix. Prix à valider, à poser par « Tarifs et prix » (le logiciel n’en propose aucun).',
  };
}

/// Ce que dit l'écran tant que le prix de l'acte d'une nature ajoutée n'est pas validé : la visite est enregistrée, aucune pièce de caisse n'est émise, et le geste est nommé.
String mdtNoteNatureSansPrix(String libelle, String codeActe) =>
    'Nature « $libelle » : l’acte $codeActe est au catalogue tarifaire, prix à valider. Aucune pièce de caisse n’est émise pour cette visite tant que le prix n’est pas posé dans « Tarifs et prix » '
    '(secteur Médecine du travail) ; il s’appliquera aux visites suivantes de cette nature.';

/// Les natures PROPOSÉES : les trois réglementaires, puis les natures ajoutées (libellés du référentiel `elementsReference`, liste `naturesVisiteTravail`), sans doublon.
List<({String code, String libelle})> mdtNaturesProposees(Iterable<String> ajoutees) {
  final sortie = <({String code, String libelle})>[for (final n in mdtNatures) (code: n.code, libelle: n.libelle)];
  final vus = {for (final n in mdtNatures) refCle(n.libelle)};
  for (final a in ajoutees) {
    final l = refLibelleSaisi(a);
    if (l.isNotEmpty && vus.add(refCle(l))) sortie.add((code: refCodeNature(l), libelle: l));
  }
  return sortie;
}

/// Résout le choix de la nature : [choix] est le code d'une option ([mdtNatures] ou une nature ajoutée) ou [mdtChoixAutre] avec le [libelleLibre] saisi. Un libellé libre qui est celui d'une
/// nature réglementaire (ou déjà ajoutée) la désigne, sans doublon. Aucun refus tant que la nature est nommée.
({MdtNatureRetenue? nature, MdtRefus? refus}) mdtResoudreNature(Object? choix, {Object? libelleLibre, Iterable<String> ajoutees = const []}) {
  final reg = mdtNature(choix);
  if (reg != null) return (nature: MdtNatureRetenue(reg.code, reg.libelle, acte: reg.acte, codeTarif: reg.codeTarif), refus: null);
  final proposees = mdtNaturesProposees(ajoutees);
  if (choix == mdtChoixAutre) {
    final libre = refLibelleSaisi(libelleLibre);
    if (libre.isEmpty) {
      return (nature: null, refus: (code: 'NATURE_VISITE_REQUISE', motif: 'La nature « Autre… » demande son libellé.', geste: 'Saisir le libellé de la nature de la visite.'));
    }
    final reglementaire = mdtNature(libre) ?? [for (final n in mdtNatures) if (refCle(n.libelle) == refCle(libre)) n].firstOrNull;
    if (reglementaire != null) {
      return (nature: MdtNatureRetenue(reglementaire.code, reglementaire.libelle, acte: reglementaire.acte, codeTarif: reglementaire.codeTarif), refus: null);
    }
    final connue = proposees.where((p) => refCle(p.libelle) == refCle(libre)).firstOrNull;
    return (nature: MdtNatureRetenue(connue?.code ?? refCodeNature(libre), connue?.libelle ?? libre, ajoutee: connue == null), refus: null);
  }
  final connue = proposees.where((p) => p.code == '$choix').firstOrNull;
  if (connue != null) return (nature: MdtNatureRetenue(connue.code, connue.libelle), refus: null);
  return (nature: null, refus: (code: 'NATURE_VISITE_REQUISE', motif: 'Aucune nature de visite choisie.', geste: 'Choisir la nature dans la liste, ou « Autre… » pour la saisir.'));
}

/// Le libellé d'une nature lue sur la fiche d'une visite : la réglementaire, sinon le libellé gardé sur la visite (`natureLibelle`), sinon la valeur brute.
String mdtLibelleNature(Map<String, Object?> visite) =>
    mdtNature(visite['natureVisite'])?.libelle ?? ('${visite['natureLibelle'] ?? ''}'.isNotEmpty ? '${visite['natureLibelle']}' : '${visite['natureVisite'] ?? ''}');

/// L'entreprise RETENUE pour une visite : une entreprise cliente existante (`id`), ou un nom libre ([nouvelle] : la fiche est à créer).
class MdtEntrepriseRetenue {
  const MdtEntrepriseRetenue(this.id, this.nom, {this.nouvelle = false});
  final String? id;
  final String nom;
  final bool nouvelle;
}

/// Résout le choix de l'entreprise : [choix] est l'identifiant d'une entreprise cliente de [entreprises] ou [mdtChoixAutre] avec le [nomLibre] saisi. Un nom libre qui est celui d'une
/// entreprise existante (sans accent ni casse) la désigne : aucun doublon de fiche. Aucun refus tant que l'entreprise est nommée.
({MdtEntrepriseRetenue? entreprise, MdtRefus? refus}) mdtResoudreEntreprise(Object? choix, {Object? nomLibre, required Iterable<Map<String, Object?>> entreprises}) {
  if (choix == mdtChoixAutre) {
    final nom = refLibelleSaisi(nomLibre);
    if (nom.isEmpty) {
      return (entreprise: null, refus: (code: 'ENTREPRISE_NOM_REQUIS', motif: 'L’option « Autre entreprise… » demande le nom de l’entreprise.', geste: 'Saisir le nom de l’entreprise.'));
    }
    final connue = entreprises.where((e) => refCle(e['nom']) == refCle(nom)).firstOrNull;
    return connue != null
        ? (entreprise: MdtEntrepriseRetenue('${connue['id']}', '${connue['nom']}'), refus: null)
        : (entreprise: MdtEntrepriseRetenue(null, nom, nouvelle: true), refus: null);
  }
  final e = entreprises.where((x) => x['id'] == choix).firstOrNull;
  if (e == null) {
    return (entreprise: null, refus: (code: 'ENTREPRISE_REQUISE', motif: 'Aucune entreprise cliente choisie.', geste: 'Choisir l’entreprise dans la liste, ou « Autre entreprise… » pour la saisir.'));
  }
  return (entreprise: MdtEntrepriseRetenue('${e['id']}', '${e['nom']}'), refus: null);
}

/// Les avis d'aptitude. Les trois premiers sont ceux que porte le registre des visites ; l'inaptitude définitive les complète.
List<String> get mdtAptitudes => ListesReference.valeurs('listes.m2.aptitudesMedecineTravail');

/// Périodicité des visites périodiques par défaut, en mois (la convention la fixe pour l'entreprise).
const mdtPeriodiciteDefaut = 12;

/// La fiche d'aptitude est une pièce certifiante COMME LES AUTRES : son type se LIT de la collection `typesPiece` (Direction, 25/11/2026 : aucune liste de types en dur ; le jeu livré n'en
/// porte plus). Le type retenu est celui que la clinique tarife par la prestation de la fiche d'aptitude de la grille ([mdtCodeTarifFicheAptitude]) ; sans lui, la fiche ne se délivre pas et
/// le refus le dit ([mdtRefusTypeFicheAptitude]) : rien n'est inventé.
const mdtCodeTarifFicheAptitude = 'MT-FAP';

/// Le type de pièce de la fiche d'aptitude parmi [types] (fiches de `typesPiece`, archivées ignorées), ou `null`.
PatTypePiece? mdtTypePieceFicheAptitude(Iterable<Map<String, Object?>> types) =>
    patTypesPieceDe(types).where((t) => t.tarifCode == mdtCodeTarifFicheAptitude).firstOrNull;

/// Le refus nommé d'une fiche d'aptitude sans type de pièce (`null` : un type existe).
({String code, String motif, String geste})? mdtRefusTypeFicheAptitude(Iterable<Map<String, Object?>> types) => mdtTypePieceFicheAptitude(types) != null
    ? null
    : (
        code: 'TYPE_FICHE_APTITUDE_ABSENT',
        motif: 'Aucun type de pièce certifiante n’est tarifé par la prestation $mdtCodeTarifFicheAptitude (fiche d’aptitude) : la fiche ne peut pas être numérotée.',
        geste: 'Créer ou importer ce type à « Types de pièces certifiantes » (code de grille $mdtCodeTarifFicheAptitude), ou enregistrer la visite sans fiche.'
      );

/// `valableJusqua` d'une fiche : douze mois après la visite, sauf inaptitude définitive (aucune validité : le salarié n'est pas apte à ce poste).
String? mdtValiditeFiche(DateTime visite, String aptitude) {
  if (aptitude == 'Inapte définitif') return null;
  return iso(DateTime(visite.year + 1, visite.month, visite.day));
}

/// `FA-0007/26` : la série annuelle des fiches d'aptitude (celle de l'année de la visite), archivées comprises — une fiche archivée garde son numéro.
String mdtReferenceFiche(Iterable<FicheMdt> consultations, DateTime date) => numeroSuivant('mdt.fiches-aptitude', date: date, existants: [
      for (final c in consultations)
        if (c['ficheAptitude'] is Map) (c['ficheAptitude'] as Map)['reference']
    ]);

/// L'état d'un salarié au regard de ses visites. Trois réponses, et la dernière n'est pas un retard : un salarié JAMAIS vu attend sa visite d'embauche.
enum MdtEtat {
  aJour('a_jour', 'À jour'),
  aPlanifier('a_planifier', 'À planifier'),
  enRetard('en_retard', 'En retard'),
  jamaisVu('jamais_vu', 'Jamais vu');

  const MdtEtat(this.code, this.libelle);
  final String code;
  final String libelle;
}

({MdtEtat etat, String? echeance, int? jours}) mdtEtatSalarie(DateTime? derniereVisite, DateTime aujourdhui,
    {int periodiciteMois = mdtPeriodiciteDefaut, int? preavisJours}) {
  final preavis = preavisJours ?? seuilSeme('specialites.preavisVisiteMedecineTravailJours');
  if (derniereVisite == null) return (etat: MdtEtat.jamaisVu, echeance: null, jours: null);
  final due = DateTime(derniereVisite.year, derniereVisite.month + periodiciteMois, derniereVisite.day);
  final jours = joursEntre(DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day), due);
  final etat = jours < 0 ? MdtEtat.enRetard : (jours <= preavis ? MdtEtat.aPlanifier : MdtEtat.aJour);
  return (etat: etat, echeance: iso(due), jours: jours);
}

/// Une convention est EN VIGUEUR à [jour] (`aaaa-mm-jj`) : non archivée, commencée, et soit sans fin (reconduction), soit non échue.
bool mdtConventionEnVigueur(FicheMdt conv, String jour) {
  if (conv['statut'] == 'archive') return false;
  final debut = '${conv['dateDebut'] ?? ''}';
  if (debut.isNotEmpty && debut.compareTo(jour) > 0) return false;
  final fin = '${conv['dateFin'] ?? ''}';
  return fin.isEmpty || fin.compareTo(jour) >= 0;
}

/// Le décompte d'une convention : visites PRÉVUES à l'année (convention) contre visites RÉALISÉES depuis le début de l'année [annee] pour l'entreprise.
({int prevues, int realisees, int reste}) mdtDecompteConvention(FicheMdt conv, Iterable<FicheMdt> consultations, int annee) {
  final prevues = (conv['visitesAnnuellesPrevues'] as num?)?.toInt() ?? 0;
  final realisees = [
    for (final c in consultations)
      if (c['statut'] == 'terminee' &&
          c['entrepriseId'] == conv['entrepriseId'] &&
          (c['type'] == 'Médecine du travail' || c['specialite'] == 'medecine-travail') &&
          '${c['date']}'.startsWith('$annee'))
        c
  ].length;
  return (prevues: prevues, realisees: realisees, reste: prevues > realisees ? prevues - realisees : 0);
}
