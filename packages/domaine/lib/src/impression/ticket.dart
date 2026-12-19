import '../format/format_fr.dart';
import 'identite.dart';

/// Une ligne du ticket 80 mm : texte seul, ou paire gauche/droite (`paire()` de `print.js`).
class LigneTicket {
  const LigneTicket.texte(this.gauche, {this.style = StyleLigne.normal})
      : droite = null,
        gras = false,
        cellules = null;
  const LigneTicket.paire(this.gauche, String this.droite, {this.gras = false})
      : style = StyleLigne.normal,
        cellules = null;

  /// Une paire DANS UN CADRE : les paires consécutives forment un tableau bordé à deux colonnes (« PART ASSUREUR » / « PART ASSURE » du ticket de caisse).
  const LigneTicket.paireCadre(this.gauche, String this.droite, {this.gras = true})
      : style = StyleLigne.paireCadre,
        cellules = null;

  /// Une ligne de TABLEAU : désignation, quantité, prix unitaire, montant (le ticket de caisse de la clinique).
  const LigneTicket.colonnes(List<String> this.cellules, {this.gras = false})
      : gauche = '',
        droite = null,
        style = StyleLigne.normal;

  final String gauche;
  final String? droite;
  final bool gras;
  final StyleLigne style;
  final List<String>? cellules;

  bool get estTableau => cellules != null;

  bool get estPaire => droite != null;

  /// Forme du vecteur de la maquette : « gauche|droite » ou texte seul.
  String get brut => estTableau ? cellules!.join('|') : (estPaire ? '$gauche|$droite' : gauche);
}

/// `grandTitre` : « FACTURE » ; `designation` : la désignation d'une ligne (retour à la ligne si elle est longue) ; `filet` : un trait fin ; `arrete` : la formule d'arrêté
/// (italique souligné) ; `paireCadre` : une paire du cadre des parts ; `pied` : la formule de la clinique (majuscules italiques) ; `duplicata` : la mention de réédition.
enum StyleLigne { normal, titre, centre, centreGras, lettres, separateur, fin, cadreTitre, cadre, entete, fiscal, qr, grandTitre, designation, filet, arrete, paireCadre, pied, duplicata }

/// La mention d'une ligne qu'une convention de compagnie exclut (actes ou produits exclus) : part assureur nulle, le patient paie tout. Imprimée sur la facture et le ticket.
const String mentionExcluCouverture = 'Exclu de la couverture';

class LigneArticle {
  const LigneArticle(
      {required this.designation,
      required this.quantite,
      required this.prixUnitaire,
      required this.montant,
      this.groupeTaxe = '',
      this.mention = ''});

  /// Une mention imprimée sous la ligne ([mentionExcluCouverture] : la convention de la compagnie exclut l'acte ou le produit, le patient le paie en entier) ; vide : rien.
  final String mention;
  final String designation;
  final num quantite;
  final num prixUnitaire;
  final num montant;

  /// Le groupe de taxe de la ligne tel que le dispositif fiscal l'a reçu (« A »…) ; vide quand la pièce n'en porte pas : le ticket imprime alors « () ».
  final String groupeTaxe;
}

class BlocMecef {
  const BlocMecef({this.nim, this.code, this.compteurs, this.heure, this.qr});

  /// Le contenu du QR code rendu par la DGI à la confirmation (la ligne `StyleLigne.qr` du ticket) ; `null` : aucun QR n'est imprimé (jamais un QR fabriqué).
  final String? qr;
  final String? nim;
  final String? code;
  final String? compteurs;
  final String? heure;
}

/// Entrée de `P.ticket(o)`. Toutes les parts sont celles que la caisse a CALCULÉES (`repartir`) ; le ticket n'en recalcule aucune,
/// sauf le total dû (reste après versement), comme la maquette.
class EntreeTicket {
  const EntreeTicket({
    required this.operateur,
    required this.numero,
    required this.date,
    this.typeVente = 'COMPTANT',
    this.assureur,
    this.assure,
    this.dossier,
    this.lignes = const [],
    this.total = 0,
    this.remise,
    this.partAssureur,
    this.partNonAssuree,
    this.partPatient = 0,
    this.regle,
    this.rendu,
    this.reste,
    this.baseMecef,
    this.mecef,
    this.service,
    this.patient,
    this.fonctionOperateur,
    this.numeroOperateur,
    this.duplicata = false,
    this.bonPriseEnCharge,
    this.modeReglement,
    this.factureParente,
    this.codeMecefParente,
    this.libellesGroupesTaxe = const {},
    this.bonPersonnel,
    this.proforma = false,
    this.mentionProForma,
  });

  /// TANT QUE LE MECeF N'EST PAS ACTIF, LA FACTURE ÉMISE EST UNE PRO-FORMA (règle du 10/12/2026) : le ticket s'intitule « FACTURE PRO-FORMA » et dit qu'il n'est pas une
  /// facture normalisée ([mentionProForma]). L'appelant le lit par `natureFactureImprimee` (domaine) ; faux : « FACTURE ».
  final bool proforma;
  final String? mentionProForma;

  /// LE BON DE PRISE EN CHARGE DU PERSONNEL (non fiscalisé) : quand il est porté, le ticket imprime CE bon ([lignesBonPersonnel]) et rien d'une facture.
  final EntreeBonPersonnel? bonPersonnel;

  final String operateur;
  final String numero;
  final DateTime date;
  final String typeVente;
  final String? assureur;
  final String? assure;
  final String? dossier;
  final List<LigneArticle> lignes;
  final num total;
  final num? remise;
  final num? partAssureur;
  final num? partNonAssuree;
  final num partPatient;
  final num? regle;
  final num? rendu;
  final num? reste;
  final num? baseMecef;
  final BlocMecef? mecef;

  /// Le ticket de caisse de la clinique : le service où l'acte a été fait, le nom du patient (toujours, même au comptant) et la fonction de l'agent qui encaisse.
  final String? service;
  final String? patient;
  final String? fonctionOperateur;

  /// Le numéro de l'opérateur (son matricule), imprimé devant son nom : « OPERATEUR : 12 - NOM ».
  final String? numeroOperateur;

  /// Une RÉÉDITION de la pièce (à partir de la deuxième édition) : le ticket porte la mention « DUPLICATA ».
  final bool duplicata;

  /// Le numéro du bon (accord) de prise en charge, quand la pièce le porte.
  final String? bonPriseEnCharge;

  /// Le ou les modes du règlement encaissé (« Espèces », « Mobile Money + Espèces ») : imprimés à côté du montant encaissé.
  final String? modeReglement;

  /// DOUBLE ASSURANCE : la facture complémentaire (rang 2) n'est pas normalisée ; elle porte le numéro et le code MECeF/DGI de la facture n° 1.
  final String? factureParente;
  final String? codeMecefParente;

  /// Les libellés des groupes de taxe (« A » → « Exonéré »), lus du référentiel fiscal en vigueur : le récapitulatif par groupe les imprime ; un groupe sans libellé
  /// s'imprime seul.
  final Map<String, String> libellesGroupesTaxe;
}

const _sep = '--------------------------------';

bool _vrai(num? v) => v != null && v != 0;

/// Suite des lignes du rouleau de caisse, dans l'ordre exact de `P.ticket` (print.js) — vérifiée contre les vecteurs de la maquette.
/// [identite] est l'identité EN FORCE À LA DATE DE LA PIÈCE (`cfbIdentiteALaDate` sur la collection `identiteLegale`, relue par
/// [IdentiteImprimee.depuisFiche]) ; sans magasin, la semence. Le ticket ne lit aucune constante lui-même.
List<LigneTicket> lignesTicket(EntreeTicket o, {IdentiteImprimee? identite}) {
  identite ??= IdentiteImprimee.semence;
  const sep = LigneTicket.texte(_sep, style: StyleLigne.separateur);
  // L'en-tête lit l'identité EN VIGUEUR (surchargeable depuis cfg-branding) ; un champ vide n'imprime ni sa ligne ni son libellé.
  final l = <LigneTicket>[
    LigneTicket.texte(identite.nomCourt, style: StyleLigne.titre),
    if (identite.bp.isNotEmpty)
      LigneTicket.texte(identite.bp, style: StyleLigne.centre),
    if (identite.telephones.isNotEmpty)
      LigneTicket.texte('TÉL. ${identite.telephones.join(' / ')}',
          style: StyleLigne.centre),
    if (identite.ifu.isNotEmpty)
      LigneTicket.texte('IFU ${identite.ifu}', style: StyleLigne.centre),
    if (identite.rccm.isNotEmpty)
      LigneTicket.texte('RCCM ${identite.rccm}', style: StyleLigne.centre),
    sep,
  ];
  final m = o.mecef;
  if (m != null) {
    l.addAll([
      LigneTicket.texte('NIM : ${m.nim ?? '—'}'),
      LigneTicket.texte('CODE DGI : ${m.code ?? '—'}'),
      LigneTicket.texte('CPT : ${m.compteurs ?? '—'}'),
      LigneTicket.texte('HEURE : ${m.heure ?? heure(o.date)}'),
      sep,
    ]);
  }
  l.add(LigneTicket.paire('OPÉRATEUR', o.operateur));
  l.add(LigneTicket.paire('TYPE VENTE', o.typeVente));
  if (o.assureur != null) l.add(LigneTicket.paire('ASSUREUR', o.assureur!));
  if (o.assure != null) l.add(LigneTicket.paire('ASSURÉ', o.assure!));
  // Une vente au comptoir n'oblige pas à ouvrir un dossier : la pièce le dit plutôt que de laisser une ligne vide.
  l.add(LigneTicket.paire(
      'DOSSIER', o.dossier ?? 'VENTE AU COMPTOIR — sans dossier'));
  l.add(LigneTicket.paire('N° PIÈCE', o.numero));
  l.add(LigneTicket.paire('DATE', '${dateFR(o.date)} ${heure(o.date)}'));
  l.add(sep);
  for (final a in o.lignes) {
    l.add(LigneTicket.texte(a.designation));
    if (a.mention.trim().isNotEmpty) l.add(LigneTicket.texte('  ${a.mention.trim()}'));
    l.add(LigneTicket.paire(
        '  ${nombre(a.quantite)} x ${money(a.prixUnitaire, avecDevise: false)}',
        money(a.montant, avecDevise: false)));
  }
  l.add(sep);
  l.add(LigneTicket.paire('MONTANT TOTAL', money(o.total, avecDevise: false),
      gras: true));
  if (_vrai(o.remise))
    l.add(
        LigneTicket.paire('REMISE', '- ${money(o.remise, avecDevise: false)}'));
  if (_vrai(o.partAssureur))
    l.add(LigneTicket.paire(
        'PART ASSUREUR', money(o.partAssureur, avecDevise: false)));
  // La part NON assurée porte les lignes qu'AUCUNE compagnie ne couvre : elle explique au guichet pourquoi un assuré règle tout.
  if (_vrai(o.partNonAssuree))
    l.add(LigneTicket.paire(
        'DONT PART NON ASSURÉE', money(o.partNonAssuree, avecDevise: false)));
  l.add(LigneTicket.paire(o.assureur != null ? 'PART ASSURÉ' : 'NET À PAYER',
      money(o.partPatient, avecDevise: false),
      gras: true));
  if (o.regle != null)
    l.add(LigneTicket.paire('RÉGLÉ', money(o.regle, avecDevise: false)));
  if (_vrai(o.rendu))
    l.add(LigneTicket.paire('RENDU', money(o.rendu, avecDevise: false)));
  // Le TOTAL DÛ : sur un règlement partiel, son absence laissait le patient repartir sans savoir ce qu'il devait encore.
  final due = o.reste ??
      (o.regle != null
          ? (o.partPatient - o.regle!).clamp(0, double.infinity)
          : null);
  if (due != null)
    l.add(LigneTicket.paire('TOTAL DÛ', money(due, avecDevise: false),
        gras: true));
  // La base MECeF ne porte que la part réglée par le patient : l'imprimer permet de le vérifier sans ouvrir le logiciel.
  if (o.baseMecef != null)
    l.add(
        LigneTicket.paire('BASE MECeF', money(o.baseMecef, avecDevise: false)));
  l.add(sep);
  l.add(LigneTicket.texte('${identite.formuleArrete} :'));
  l.add(LigneTicket.texte(montantEnLettres(o.partPatient),
      style: StyleLigne.lettres));
  // La formule de politesse n'est imprimée que si la Direction en a choisi une : vide, ni ligne ni séparateur orphelin.
  if (identite.formulePolitesse.isNotEmpty) {
    l.add(sep);
    l.add(LigneTicket.texte(identite.formulePolitesse,
        style: StyleLigne.centreGras));
  }
  return l;
}


String _deux(int n) => n.toString().padLeft(2, '0');

/// LE MONTANT EN LETTRES DU TICKET : chaque mot en capitale initiale, sans trait d'union ni devise (« Vingt Neuf Mille Sept Cents »), comme le ticket de la clinique.
String montantEnLettresTicket(Object? v) => [
      for (final mot in nombreEnLettres(v).replaceAll('-', ' ').split(' '))
        if (mot.isNotEmpty) '${mot[0].toUpperCase()}${mot.substring(1)}'
    ].join(' ');

/// LE TICKET DE CAISSE DE LA CLINIQUE (modèle remis par la Direction le 06/12/2026 : deux tickets normalisés du système existant), centré sur le rouleau, dans cet ordre :
///  - l'EN-TÊTE, lu en entier dans l'identité de la clinique : le nom, l'activité en sous-titre, « RCCM : », « IFU : », la boîte postale et les téléphones ;
///  - le BLOC FISCAL d'une pièce RÉELLEMENT normalisée seulement : le QR code à gauche, « MECeF NIM », « MECeF Compteurs » et « MECeF Heure » à droite, puis
///    « CODE MECeF/DGI » et le code ; une pièce non normalisée n'en imprime aucun (rien n'est fabriqué) et dit sa date ;
///  - « OPERATEUR : » (numéro - nom), « TYPE VENTE : », « ASSUREUR : » (la compagnie, ou PARTICULIER), « ASSURE : » (le patient) ;
///  - « FACTURE », « N° : », et « DUPLICATA » à partir de la deuxième édition ;
///  - les lignes : la désignation en majuscules et son groupe de taxe entre parenthèses, « quantité x prix unitaire » et le montant, un filet entre deux lignes ;
///  - « MONTANT TOTAL », la formule d'arrêté de l'identité et le total en lettres ;
///  - le cadre « PART ASSUREUR » / « PART ASSURE » ;
///  - « MONTANT ENCAISSE (mode) » et « RESTE A PAYER PATIENT », quand la pièce dit ce qui a été réglé ;
///  - en plus du modèle (Direction, 06/12/2026) : le bon de prise en charge et le service s'ils sont sur la pièce, le récapitulatif par groupe de taxe avant le total,
///    et, pour la facture complémentaire d'une double assurance, le numéro et le code MECeF/DGI de la facture n° 1 ;
///  - au pied, la formule de la clinique (identité), en majuscules.
/// Une remise accordée (Direction, 08/12/2026) s'imprime en « TOTAL BRUT » et « REMISE ACCORDÉE » avant le total ; sans remise, rien. Chaque champ vide de l'identité n'imprime ni sa ligne ni son libellé.
List<LigneTicket> lignesTicketCaisse(EntreeTicket o, {IdentiteImprimee? identite}) {
  // Un bon de prise en charge du personnel n'est pas une facture : son gabarit propre, sans aucun champ fiscal.
  if (o.bonPersonnel != null) return lignesBonPersonnel(o.bonPersonnel!, identite: identite);
  identite ??= IdentiteImprimee.semence;
  String t(String? v) => (v ?? '').trim();
  String sansDevise(num? v) => money(v ?? 0, avecDevise: false);
  const filet = LigneTicket.texte('', style: StyleLigne.filet);
  final tel = [for (final x in identite.telephones) if (x.trim().isNotEmpty) x.trim()].join(' / ');
  final bp = t(identite.bp);
  final l = <LigneTicket>[
    LigneTicket.texte(identite.nomCourt, style: StyleLigne.titre),
    if (t(identite.activite).isNotEmpty) LigneTicket.texte(t(identite.activite), style: StyleLigne.centre),
    if (t(identite.rccm).isNotEmpty) LigneTicket.texte('RCCM : ${t(identite.rccm)}', style: StyleLigne.centre),
    if (t(identite.ifu).isNotEmpty) LigneTicket.texte('IFU : ${t(identite.ifu)}', style: StyleLigne.centre),
    if (bp.isNotEmpty || tel.isNotEmpty)
      LigneTicket.texte([if (bp.isNotEmpty) bp.toUpperCase().contains('BP') ? bp : 'BP : $bp', if (tel.isNotEmpty) 'Tél. : $tel'].join(' - '), style: StyleLigne.centre),
    filet,
  ];
  final m = o.mecef;
  if (m != null) {
    // Le QR code précède ses trois lignes : le rendu le pose à leur gauche.
    if (t(m.qr).isNotEmpty) l.add(LigneTicket.texte(m.qr!, style: StyleLigne.qr));
    l.addAll([
      LigneTicket.texte('MECeF NIM : ${m.nim ?? '—'}', style: StyleLigne.fiscal),
      LigneTicket.texte('MECeF Compteurs : ${m.compteurs ?? '—'}', style: StyleLigne.fiscal),
      LigneTicket.texte('MECeF Heure : ${t(m.heure).isEmpty ? _horodatage(o.date) : m.heure}', style: StyleLigne.fiscal),
      const LigneTicket.texte('CODE MECeF/DGI', style: StyleLigne.centreGras),
      LigneTicket.texte(m.code ?? '—', style: StyleLigne.centreGras),
      filet,
    ]);
  }
  final patient = t(o.patient).isNotEmpty ? t(o.patient) : t(o.assure);
  l.addAll([
    LigneTicket.texte('OPERATEUR : ${[t(o.numeroOperateur), t(o.operateur)].where((x) => x.isNotEmpty).join(' - ')}', style: StyleLigne.entete),
    LigneTicket.texte('TYPE VENTE : ${o.typeVente}', style: StyleLigne.entete),
    LigneTicket.texte('ASSUREUR : ${t(o.assureur).isEmpty ? 'PARTICULIER' : t(o.assureur)}', style: StyleLigne.entete),
    if (patient.isNotEmpty) LigneTicket.texte('ASSURE : $patient', style: StyleLigne.entete),
    if (t(o.bonPriseEnCharge).isNotEmpty) LigneTicket.texte('BON DE PRISE EN CHARGE : ${t(o.bonPriseEnCharge)}', style: StyleLigne.entete),
    if (t(o.service).isNotEmpty) LigneTicket.texte('SERVICE : ${t(o.service)}', style: StyleLigne.entete),
    LigneTicket.texte(o.proforma ? 'FACTURE PRO-FORMA' : 'FACTURE', style: StyleLigne.grandTitre),
    LigneTicket.texte('N° : ${o.numero}', style: StyleLigne.centreGras),
    // Une facture émise non normalisée le dit sous son numéro (règle du 10/12/2026).
    if (o.proforma && t(o.mentionProForma).isNotEmpty) LigneTicket.texte(t(o.mentionProForma), style: StyleLigne.centre),
    // Une pièce émise ne se réécrit pas : sa réédition le dit.
    if (o.duplicata) const LigneTicket.texte('DUPLICATA', style: StyleLigne.duplicata),
    // La facture complémentaire d'une double assurance renvoie à la facture n° 1, seule normalisée.
    if (t(o.factureParente).isNotEmpty) LigneTicket.texte('Complément de la facture N° ${t(o.factureParente)}', style: StyleLigne.centre),
    if (t(o.codeMecefParente).isNotEmpty) LigneTicket.texte('CODE MECeF/DGI : ${t(o.codeMecefParente)}', style: StyleLigne.centre),
    // Sans bloc fiscal, rien d'autre ne date la pièce.
    if (m == null) LigneTicket.texte('Date : ${_horodatage(o.date)}', style: StyleLigne.centre),
    filet,
  ]);
  for (final a in o.lignes) {
    l.add(LigneTicket.texte('${a.designation.toUpperCase()} (${t(a.groupeTaxe)})', style: StyleLigne.designation));
    if (t(a.mention).isNotEmpty) l.add(LigneTicket.texte(t(a.mention)));
    l.add(LigneTicket.paire('${nombre(a.quantite)} x ${sansDevise(a.prixUnitaire)}', sansDevise(a.montant)));
    l.add(filet);
  }
  // Le récapitulatif par groupe de taxe : ce que la pièce porte, rien d'autre (une pièce sans groupe n'en imprime pas).
  final parGroupe = <String, num>{};
  for (final a in o.lignes) {
    if (t(a.groupeTaxe).isNotEmpty) parGroupe[t(a.groupeTaxe)] = (parGroupe[t(a.groupeTaxe)] ?? 0) + a.montant;
  }
  if (parGroupe.isNotEmpty) {
    for (final g in parGroupe.keys.toList()..sort()) {
      l.add(LigneTicket.paire(['[$g]', t(o.libellesGroupesTaxe[g])].where((x) => x.isNotEmpty).join(' '), sansDevise(parGroupe[g])));
    }
    l.add(filet);
  }
  // LA REMISE ACCORDÉE (Direction, 08/12/2026) : les lignes portent déjà leur montant net ; le ticket dit le brut et la remise avant le total net (celui qui est normalisé).
  if (_vrai(o.remise) && (o.remise ?? 0) > 0) {
    l.add(LigneTicket.paire('TOTAL BRUT', sansDevise(o.total + o.remise!)));
    l.add(LigneTicket.paire('REMISE ACCORDÉE', '- ${sansDevise(o.remise)}'));
  }
  l.add(LigneTicket.paire('MONTANT TOTAL', sansDevise(o.total), gras: true));
  l.add(LigneTicket.texte('${identite.formuleArrete} :', style: StyleLigne.arrete));
  l.add(LigneTicket.texte(montantEnLettresTicket(o.total), style: StyleLigne.lettres));
  l.add(LigneTicket.paireCadre('PART ASSUREUR', sansDevise(o.partAssureur)));
  l.add(LigneTicket.paireCadre('PART ASSURE', sansDevise(o.partPatient)));
  if (o.regle != null) l.add(LigneTicket.paire('MONTANT ENCAISSE${t(o.modeReglement).isEmpty ? '' : ' (${t(o.modeReglement)})'}', sansDevise(o.regle)));
  final rendu = o.rendu ?? (o.regle != null ? (o.regle! - o.partPatient).clamp(0, double.infinity) : null);
  if (rendu != null && rendu > 0) l.add(LigneTicket.paire('MONNAIE RENDUE', sansDevise(rendu)));
  final due = o.reste ?? (o.regle != null ? (o.partPatient - o.regle!).clamp(0, double.infinity) : null);
  if (due != null) l.add(LigneTicket.paire('RESTE A PAYER PATIENT', sansDevise(due), gras: true));
  if (t(identite.formulePolitesse).isNotEmpty) l.add(LigneTicket.texte(t(identite.formulePolitesse).toUpperCase(), style: StyleLigne.pied));
  return l;
}

/// « jj/mm/aaaa hh:mm:ss ».
String _horodatage(DateTime d) => '${dateFR(d)} ${_deux(d.hour)}:${_deux(d.minute)}:${_deux(d.second)}';

// --- LE BON DE PRISE EN CHARGE DU PERSONNEL (Direction, 06/12/2026) -------------------------------------------------------
// Gabarit 80 mm remis par la Direction le 06/12/2026. Un avantage INTERNE (assurance du personnel, module M10) : pas une vente. INTERDITS sur ce bon : NIM, compteurs,
// code MECeF/DGI, groupe de taxe, toute mention « normalisée ». Tout ce qui nomme la clinique est lu dans son identité (jamais écrit ici).

/// Le bandeau du bon : UNE ligne, encadrée (correction de la Direction du 06/12/2026 : ni « ASSURANCE DU PERSONNEL (MODULE M10) », ni « NON FISCALISÉ - HORS COMPTABILITÉ »).
const List<String> bandeauBonPersonnel = ['BON DE PRISE EN CHARGE INTERNE'];

/// La marque d'un médicament sur le bon, et la note qui l'explique (valorisation au prix d'achat moyen pondéré, RG-02).
const String marqueMedicamentBonPersonnel = '*';
const String noteMedicamentsBonPersonnel = '* Médicaments valorisés au PAMP (prix d’achat, sans marge). Hors recettes et hors comptabilité SYSCOHADA.';

/// Une prestation servie sur un bon du personnel. [valeur] : sa valorisation STATISTIQUE (tarif de l'acte, PAMP du médicament) ; `null` : pas encore valorisée (elle se dit
/// « à valoriser », jamais comptée pour zéro). [medicament] : valorisé au PAMP, marqué « * ».
class LigneBonPersonnel {
  const LigneBonPersonnel({required this.designation, this.service = '', this.quantite = 1, this.valeur, this.medicament = false});
  final String designation;
  final String service;
  final num quantite;
  final num? valeur;
  final bool medicament;
}

/// Ce que le bon de prise en charge du personnel imprime.
class EntreeBonPersonnel {
  const EntreeBonPersonnel({
    required this.numero,
    required this.date,
    required this.agent,
    required this.matricule,
    this.serviceAgent,
    this.beneficiaire,
    this.lienBeneficiaire,
    this.dossierBeneficiaire,
    this.operateur,
    this.numeroOperateur,
    this.lignes = const [],
  });

  /// Le N° du bon M10 : sa série PROPRE, numérotée par l'appelant sur une série paramétrée de la numérotation (jamais la série des factures).
  final String numero;
  final DateTime date;

  /// L'agent TITULAIRE : nom, matricule, service.
  final String agent;
  final String matricule;
  final String? serviceAgent;

  /// LE BÉNÉFICIAIRE SOIGNÉ quand ce n'est pas l'agent (un ayant droit) : nom complet, lien (« Conjoint », « Enfant »…), n° de dossier. `null` ou vide : « Lui-même (Titulaire) ».
  final String? beneficiaire;
  final String? lienBeneficiaire;
  final String? dossierBeneficiaire;
  final String? operateur;
  final String? numeroOperateur;
  final List<LigneBonPersonnel> lignes;

  /// LA VALORISATION STATISTIQUE : la somme des prestations valorisées (une prestation « à valoriser » n'y entre pas).
  num get valeurStatistique => lignes.fold<num>(0, (a, l) => a + (l.valeur ?? 0));
}

/// LE QR DE CONTRÔLE INTERNE du bon : `M10|<code de la clinique>|<n° du bon>|<matricule de l'agent>|<date ISO>|<montant statistique>`. [codeClinique] est le sigle LU dans
/// l'identité de la clinique. Ce n'est JAMAIS un code MECeF. Une barre verticale dans une valeur est retirée (le séparateur reste lisible).
String qrBonPersonnel({required String codeClinique, required String numero, required String matricule, required DateTime date, required num montant}) {
  String p(String v) => v.replaceAll('|', ' ').trim();
  final iso = '${date.year.toString().padLeft(4, '0')}-${_deux(date.month)}-${_deux(date.day)}';
  final m = montant == montant.roundToDouble() ? '${montant.round()}' : '$montant';
  return 'M10|${p(codeClinique)}|${p(numero)}|${p(matricule)}|$iso|$m';
}

/// Le nom proposé au téléchargement du bon en PDF (sans l'extension) : `Bon_M10_<n°>`.
String nomFichierBonPersonnel(String numero) => 'Bon_M10_${numero.replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '-')}';

/// LE BON, PRÊT À ÊTRE IMPRIMÉ PAR LE CIRCUIT DU TICKET : une [EntreeTicket] qui porte le bon ([EntreeTicket.bonPersonnel]) ; [lignesTicketCaisse] rend alors les lignes du bon
/// ([lignesBonPersonnel]) et non une facture. L'aperçu et le PDF du ticket de caisse s'y appliquent tels quels.
EntreeTicket entreeBonPersonnel(EntreeBonPersonnel bon) => EntreeTicket(
    operateur: bon.operateur ?? '', numeroOperateur: bon.numeroOperateur, numero: bon.numero, date: bon.date, typeVente: bandeauBonPersonnel.first, total: 0, partPatient: 0, bonPersonnel: bon);

/// LE BON CONSTRUIT DEPUIS UNE PIÈCE de prise en charge du personnel ([piece] : ses `lignes` portent `designation`, `quantite`, `partPersonnel` ou `montant`, `categorie`,
/// `secteur` ou `service`). La valeur d'une ligne est sa part du personnel (à défaut son montant) ; une ligne « prix à valoriser » reste sans valeur. Est un médicament la ligne
/// de catégorie ou de nature `medicament`. [numero] : le N° du bon M10 (série propre) ; [agent] : la fiche du personnel du titulaire ; [beneficiaire] : le dossier patient de
/// l'ayant droit soigné (`null` : l'agent lui-même) et son [lien].
EntreeBonPersonnel bonPersonnelDePiece(Map<String, Object?> piece,
    {required String numero, required DateTime date, required Map<String, Object?> agent, Map<String, Object?>? beneficiaire, String? lien, String? operateur, String? numeroOperateur}) {
  String t(Object? v) => '${v ?? ''}'.trim();
  num n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);
  String nom(Map<String, Object?> f) => t(f['nomComplet']).isNotEmpty ? t(f['nomComplet']) : '${t(f['nom'])} ${t(f['prenom'])}'.trim();
  return EntreeBonPersonnel(
    numero: numero,
    date: date,
    agent: nom(agent),
    matricule: t(agent['matricule']),
    serviceAgent: t(agent['service']),
    beneficiaire: beneficiaire == null ? null : nom(beneficiaire),
    lienBeneficiaire: lien,
    dossierBeneficiaire: beneficiaire == null ? null : t(beneficiaire['code']),
    operateur: operateur,
    numeroOperateur: numeroOperateur,
    lignes: [
      for (final x in (piece['lignes'] as List? ?? const []))
        if (x is Map)
          () {
            final l = x.cast<String, Object?>();
            final aValoriser = l['prixAValoriser'] == true && l['montant'] == null && !(n(l['partPersonnel']) > 0);
            final valeur = n(l['partPersonnel']) > 0 ? n(l['partPersonnel']) : (l['montant'] != null ? n(l['montant']) : n(l['quantite'] ?? 1) * n(l['prixUnitaire']));
            return LigneBonPersonnel(
                designation: t(l['designation']),
                service: t(l['secteur']).isNotEmpty ? t(l['secteur']) : t(l['service']),
                quantite: l['quantite'] == null ? 1 : n(l['quantite']),
                valeur: aValoriser ? null : valeur,
                medicament: t(l['categorie']) == 'medicament' || t(l['nature']) == 'medicament');
          }()
    ],
  );
}

/// LES LIGNES DU BON (gabarit de la Direction, 06/12/2026), dans l'ordre : identité de la clinique ; bandeau encadré d'astérisques ; N° du bon, date et heure, opérateur ;
/// agent titulaire puis bénéficiaire soigné ; tableau DÉSIGNATION, SERVICE, QTÉ, VAL. STAT. (médicaments marqués « * ») ; valorisation statistique, prise en charge clinique
/// (100 %), net à payer par le bénéficiaire : 0 FCFA, note des médicaments ; contrôle interne M10 (QR interne et son identifiant en clair) ; formule de pied de l'identité.
List<LigneTicket> lignesBonPersonnel(EntreeBonPersonnel o, {IdentiteImprimee? identite}) {
  identite ??= IdentiteImprimee.semence;
  String t(String? v) => (v ?? '').trim();
  String sansDevise(num? v) => money(v ?? 0, avecDevise: false);
  const filet = LigneTicket.texte('', style: StyleLigne.filet);
  const etoiles = LigneTicket.texte('********************************', style: StyleLigne.centre);
  final tel = [for (final x in identite.telephones) if (x.trim().isNotEmpty) x.trim()].join(' / ');
  final bp = t(identite.bp);
  final operateur = [t(o.numeroOperateur), t(o.operateur)].where((x) => x.isNotEmpty).join(' - ');
  final qr = qrBonPersonnel(codeClinique: identite.sigle, numero: o.numero, matricule: o.matricule, date: o.date, montant: o.valeurStatistique);
  final aValoriser = o.lignes.where((l) => l.valeur == null).length;
  final soigne = t(o.beneficiaire);
  return [
    // Bloc 1 : l'identité (le logo, s'il existe, est posé par le rendu).
    LigneTicket.texte(identite.nomCourt, style: StyleLigne.titre),
    if (t(identite.activite).isNotEmpty) LigneTicket.texte(t(identite.activite), style: StyleLigne.centre),
    if (t(identite.rccm).isNotEmpty) LigneTicket.texte('RCCM : ${t(identite.rccm)}', style: StyleLigne.centre),
    if (t(identite.ifu).isNotEmpty) LigneTicket.texte('IFU : ${t(identite.ifu)}', style: StyleLigne.centre),
    if (bp.isNotEmpty || tel.isNotEmpty)
      LigneTicket.texte([if (bp.isNotEmpty) bp.toUpperCase().contains('BP') ? bp : 'BP : $bp', if (tel.isNotEmpty) 'Tél. : $tel'].join(' - '), style: StyleLigne.centre),
    filet,
    // Bloc 2 : le bandeau.
    etoiles,
    for (final b in bandeauBonPersonnel) LigneTicket.texte(b, style: StyleLigne.centreGras),
    etoiles,
    // Bloc 3.
    LigneTicket.texte('N° Bon M10 : ${o.numero}', style: StyleLigne.entete),
    LigneTicket.texte('Date/Heure : ${_horodatage(o.date)}', style: StyleLigne.entete),
    if (operateur.isNotEmpty) LigneTicket.texte('Opérateur : $operateur', style: StyleLigne.entete),
    filet,
    // Bloc 4.
    const LigneTicket.texte('AGENT TITULAIRE', style: StyleLigne.centreGras),
    LigneTicket.texte('Nom : ${t(o.agent)}', style: StyleLigne.entete),
    LigneTicket.texte('Matricule : ${t(o.matricule).isEmpty ? '—' : t(o.matricule)}', style: StyleLigne.entete),
    if (t(o.serviceAgent).isNotEmpty) LigneTicket.texte('Service : ${t(o.serviceAgent)}', style: StyleLigne.entete),
    const LigneTicket.texte('BÉNÉFICIAIRE SOIGNÉ', style: StyleLigne.centreGras),
    if (soigne.isEmpty)
      const LigneTicket.texte('Lui-même (Titulaire)', style: StyleLigne.entete)
    else ...[
      LigneTicket.texte('Nom : $soigne', style: StyleLigne.entete),
      if (t(o.lienBeneficiaire).isNotEmpty) LigneTicket.texte('Lien : ${t(o.lienBeneficiaire)}', style: StyleLigne.entete),
      if (t(o.dossierBeneficiaire).isNotEmpty) LigneTicket.texte('N° de dossier : ${t(o.dossierBeneficiaire)}', style: StyleLigne.entete),
    ],
    filet,
    // Bloc 5 : désignation, quantité, service, valeur statistique (l'ordre des cellules est celui du tableau du rouleau : la colonne étroite porte la quantité).
    const LigneTicket.colonnes(['DÉSIGNATION', 'QTÉ', 'SERVICE', 'VAL. STAT.'], gras: true),
    for (final a in o.lignes)
      LigneTicket.colonnes([
        '${a.designation.toUpperCase()}${a.medicament ? ' $marqueMedicamentBonPersonnel' : ''}',
        nombre(a.quantite),
        t(a.service).isEmpty ? '—' : t(a.service),
        a.valeur == null ? 'à valoriser' : sansDevise(a.valeur),
      ]),
    filet,
    // Bloc 6.
    LigneTicket.paire('VALORISATION STATISTIQUE', sansDevise(o.valeurStatistique), gras: true),
    if (aValoriser > 0) LigneTicket.texte('$aValoriser prestation(s) à valoriser : non comptée(s) pour zéro', style: StyleLigne.centre),
    const LigneTicket.paireCadre('Prise en charge Clinique', '100 %'),
    const LigneTicket.paireCadre('NET À PAYER PAR LE BÉNÉFICIAIRE', '0 FCFA'),
    if (o.lignes.any((l) => l.medicament)) const LigneTicket.texte(noteMedicamentsBonPersonnel, style: StyleLigne.centre),
    filet,
    // Bloc 7 : le contrôle interne.
    const LigneTicket.texte('[ CONTRÔLE INTERNE M10 ]', style: StyleLigne.centreGras),
    LigneTicket.texte(qr, style: StyleLigne.qr),
    LigneTicket.texte('ID : $qr', style: StyleLigne.centre),
    const LigneTicket.texte('Valable pour exécution : Labo / Pharmacie', style: StyleLigne.centre),
    // Bloc 8 : la formule de pied de l'identité, jamais un texte écrit ici.
    if (t(identite.formulePolitesse).isNotEmpty) LigneTicket.texte(t(identite.formulePolitesse).toUpperCase(), style: StyleLigne.pied),
  ];
}
