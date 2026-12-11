import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../impression/piece.dart';

num n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);
String m(Object? v) => money(v, avecDevise: false);

/// Le montant [cle] d'une ligne, ou « Prix à valoriser » quand elle attend son prix d'achat : JAMAIS « 0 » (Direction, 16/11/2026). Un acte assurable sans prix assuré dit
/// « Prix assuré à définir », le prix non assuré pour information (AJ, 16/11/2026).
String mLigne(Fiche l, String cle) => ligneAValoriser(l) ? libelleLigneSansMontant(l, montant: m) : m(l[cle]);

/// La mention à porter près d'un total quand la pièce a des lignes « prix à valoriser » (elles n'y entrent pas, ni pour 0), sinon vide.
String mentionAValoriser(Fiche f) {
  final k = lignesAValoriserDe(f).length;
  final assure = [for (final l in lignesAValoriserDe(f)) if (ligneAssureADefinir(l)) l].length;
  if (k == 0) return '';
  if (assure == 0) return ' (hors ${nombre(k)} ligne(s) au prix à valoriser)';
  if (assure == k) return ' (hors ${nombre(k)} ligne(s) au prix assuré à définir)';
  return ' (hors ${nombre(k - assure)} ligne(s) au prix à valoriser et ${nombre(assure)} au prix assuré à définir)';
}
String dateDe(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  return d == null ? '' : dateFR(d);
}

/// Les natures de facture proposées aux filtres et à la saisie : le réglage `listes.m8.naturesFacture` (une seule liste pour la caisse, les reliquats et le registre MECeF).
List<String> get naturesFactureListe => ListesReference.valeurs('listes.m8.naturesFacture');

/// `D.MODES_PAIEMENT` : (identifiant, libellé, icône).
const _iconesModesPaiement = {'especes': 'banknote', 'tpe': 'credit-card', 'mtn': 'smartphone', 'moov': 'smartphone', 'mobile_money': 'smartphone', 'mixte': 'layers', 'assurance': 'shield-check'};

/// L'icône d'un type de versement (un type créé par la clinique, inconnu d'ici, prend la coupure de billets).
String iconeDeMode(String code) => _iconesModesPaiement[code] ?? 'banknote';

/// Tous les modes, dans l'ordre du réglage `libelles.m8.modesPaiement` (le libellé change, le code et donc la décision non).
List<(String, String, String)> get modesPaiement => [for (final (c, l) in enumModesPaiement.paires) (c, l, _iconesModesPaiement[c] ?? 'banknote')];

/// Les modes que le PATIENT règle au guichet sont les TYPES DE VERSEMENT en service (paramètres de la caisse, `typesVersementEnService`) : plus de liste de codes écrite ici (Direction, 20/11/2026).

String modeLabel(Object? id) => enumModesPaiement.libelle(id);

/// Les types de versement à présenter dans un état par mode : ceux en service, plus tout type archivé depuis qui porte un montant sur [factures] (aucun montant n'est écarté d'un état).
List<(String, String)> typesParMode(Magasin mg, Iterable<Fiche> factures) {
  final types = mg.collection(colTypesVersement).toutes;
  final vers = mg.collection(colVersements).toutes;
  final codes = [for (final t in typesVersementEnService(types)) t.code];
  for (final k in repartitionParType(factures, vers).keys) {
    if (!codes.contains(k)) codes.add(k);
  }
  return [for (final c in codes) (c, libelleDeType(types, c, repli: modeLabel))];
}

/// Le mode d'une facture, lu par ses VERSEMENTS (Direction, 20/11/2026) : le type du versement unique, ou les types distincts joints (« Mobile Money + Espèces ») ; une pièce d'avant les
/// versements se lit par son mode unique ; une pièce sans règlement n'a pas de mode (« — »).
String modeDeFacture(Magasin mg, Fiche f) {
  final vs = versementsDeFacture(f, mg.collection(colVersements).toutes);
  if (vs.isEmpty) return f['modePaiement'] == null || f['modePaiement'] == '' ? '—' : modeLabel(f['modePaiement']);
  final types = mg.collection(colTypesVersement).toutes;
  final ordre = <String>[];
  for (final v in vs) {
    if (!ordre.contains(v.type)) ordre.add(v.type);
  }
  return [for (final t in ordre) libelleDeType(types, t, repli: modeLabel)].join(' + ');
}

/// MECeF est-il en service sur ce poste ? Lu dans les fermetures en vigueur (fiche `modulesActifs` du module MECEF, bascule de « Activité des
/// modules », PRD Baguidi P0-5), jamais dans un drapeau à part. Le résultat se PASSE aux moteurs du domaine (`emettreFacture`, `encaisser`,
/// `emettreAvoir`, `enregistrerOperation`) et aux pièces imprimées : le domaine reste pur, sans dépendance au magasin.
bool mecefEnService(Magasin m) =>
    fermeturesEnVigueur(m.collection('modulesActifs').toutes).mecefEnService;

num partNonAssuree(Iterable<Fiche> lignes) => lignes.fold<num>(0, (a, l) {
      if (n(l['partAssureur']) > 0 || ligneAValoriser(l)) return a;
      final montant = l['montant'] != null
          ? n(l['montant'])
          : n(l['quantite']) *
              (l['prixNet'] != null ? n(l['prixNet']) : n(l['prixUnitaire']));
      return a + montant;
    });

List<Fiche> lignesDe(Fiche f) {
  final l = f['lignes'];
  if (l is List && l.isNotEmpty)
    return [for (final x in l) (x as Map).cast<String, Object?>()];
  return [
    {
      'designation': 'Prestation — ${f['type']}',
      'quantite': 1,
      'prixUnitaire': f['montantTTC']
    }
  ];
}

/// Le contenu du code QR fiscal d'une facture normalisée : le QR renvoyé par le dispositif quand la fiche le porte, sinon sa forme
/// `F;IFU émetteur;code MECeF/DGI;IFU client (13 zéros s'il est inconnu);date et heure AAAAMMJJHHMMSS`. Une seule écriture pour la facture de la caisse et celle du registre MECeF.
String contenuQrFiscal(Fiche f, String code, String ifuEmetteur, String ifuClient) {
  final propre = '${f['qrCode'] ?? ''}'.trim();
  if (propre.isNotEmpty) return propre;
  final client = ifuClient.replaceAll(RegExp(r'\D'), '');
  final d = DateTime.tryParse('${f['date'] ?? ''}');
  String deux(int n) => n.toString().padLeft(2, '0');
  final quand = d == null ? '' : '${d.year}${deux(d.month)}${deux(d.day)}${deux(d.hour)}${deux(d.minute)}${deux(d.second)}';
  return 'F;$ifuEmetteur;$code;${client.isEmpty ? '0000000000000' : client};$quand';
}

/// Le bloc fiscal compact d'une pièce RÉELLEMENT normalisée (valeurs rendues par le dispositif, jamais fabriquées) ; `null` sinon. Une pièce de démonstration (numéro simulé)
/// le porte filigrané « ÉCHANTILLON ».
MecefFacture? mecefFactureDe(Fiche f, IdentiteImprimee i) {
  if (!porteBlocFiscal(f)) return null;
  String t(String k) => '${f[k] ?? ''}'.trim();
  final code = t('codeMecefDgi').isNotEmpty ? t('codeMecefDgi') : numeroMecefAffiche(f);
  final d = DateTime.tryParse(t('date'));
  final heure = t('heureMecef').isNotEmpty
      ? t('heureMecef')
      : (d == null ? '' : '${dateFR(d)} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}:${d.second.toString().padLeft(2, '0')}');
  return MecefFacture(
      qr: contenuQrFiscal(f, code, i.ifu, t('ifuClient')),
      code: code,
      nim: t('nimMecef'),
      compteurs: t('compteursMecef'),
      heure: heure,
      echantillon: numeroMecefDeDemonstration(f));
}

/// `etatFacture(f, {proforma})` : la facture imprimable de la caisse, AU FORMAT DU MODÈLE DE FACTURE ADRESSÉE À L'ASSUREUR (10/12/2026) : sous l'en-tête légal, l'opérateur et
/// le bloc fiscal à gauche, la date et les cadres « ASSUREUR » / « ASSURÉ » (ou « PATIENT ») à droite ; le titre et « REF N° » ; le tableau des lignes (référence, désignation,
/// quantité, prix unitaire, remise, prix net, et pour une pièce assurée le taux, la part de l'assurance et la part du patient, puis le montant), le « MONTANT TOTAL » ; à
/// gauche les parts, à droite l'arrêté en lettres ; les mentions ; la signature du caissier, son nom sous la ligne. Le total des colonnes est REFAIT depuis les lignes.
///
/// TANT QUE LE MECeF N'EST PAS ACTIF, LA PIÈCE EST UNE PRO-FORMA (règle du 10/12/2026, `natureFactureImprimee`) : titre « Facture pro-forma », cadre et mention « n'est pas une
/// facture normalisée », filigrane « Pro-forma », ni bloc fiscal, ni base MECeF. [mecefActif] : l'état du module (bascule P0-5) ; l'IFU et le RCCM de l'en-tête légal restent.
/// [operateur] : « matricule - nom » de l'agent qui édite (défaut : [utilisateur]) ; [nomAssureur] : le nom de la compagnie (la pièce ne porte que son code).
PieceA4 pieceFacture(Fiche f,
    {bool proforma = false,
    bool mecefActif = true,
    Fiche? jumelle,
    required String utilisateur,
    required DateTime edite,
    required String reference,
    IdentiteImprimee? identite,
    String? operateur,
    String? nomAssureur}) {
  final i = identite ?? IdentiteImprimee.semence;
  final nature = proforma ? NatureFactureImprimee.proFormaDevis : natureFactureImprimee(f, mecefEnService: mecefActif);
  final normalisee = nature == NatureFactureImprimee.normalisee;
  final lignes = lignesDe(f);
  final avecAssurance =
      lignes.any((l) => n(l['partAssureur']) > 0) || f['assureur'] != null;
  num montantLigne(Fiche l) => l['montant'] != null
      ? n(l['montant'])
      : n(l['quantite']) * n(l['prixUnitaire']);
  num partPat(Fiche l) => l['partPatient'] != null
      ? n(l['partPatient'])
      : n(l['quantite']) *
          (l['prixNet'] != null ? n(l['prixNet']) : n(l['prixUnitaire']));
  // Le prix NET d'une unité : celui que la ligne porte, ou, quand une remise globale ou conventionnelle a réduit son montant, le montant net divisé par la quantité (comme le ticket).
  num puNet(Fiche l) => n(l['remiseGlobale']) + n(l[champRemiseConventionnelle]) > 0 && n(l['quantite']) > 0
      ? montantLigne(l) / n(l['quantite'])
      : (l['prixNet'] != null ? n(l['prixNet']) : n(l['prixUnitaire']));
  num remiseUnitaire(Fiche l) {
    final r = n(l['prixUnitaire']) - puNet(l);
    return r > 0 ? r : 0;
  }

  String taux(Fiche l) => n(l['taux']) > 0 ? '${texteTaux(n(l['taux']))} %' : '—';
  final colonnes = [
    ColonneEtat(
        libelle: 'Référence',
        valeur: (l) => l['acteCode'] ?? l['produitId'] ?? l['nature'] ?? '—'),
    // « Taux saisi » à la caisse (10/12/2026) : la pièce le dit sur la ligne, avec le taux du barème qu'il a remplacé.
    ColonneEtat(
        libelle: 'Désignation',
        valeur: (l) => l['exclu'] == true
            ? '${l['designation']} — $mentionExcluCouverture'
            : (mentionTauxSaisi(l) != null ? '${l['designation']} — ${mentionTauxSaisi(l)}' : l['designation'])),
    ColonneEtat(
        libelle: 'Qté',
        valeur: (l) => l['quantite'],
        droite: true,
        somme: (l) => n(l['quantite'])),
    ColonneEtat(
        libelle: 'P.U', valeur: (l) => mLigne(l, 'prixUnitaire'), droite: true),
    ColonneEtat(libelle: 'Remise', valeur: (l) => ligneAValoriser(l) ? '—' : m(remiseUnitaire(l)), droite: true),
    ColonneEtat(libelle: 'P.U net', valeur: (l) => ligneAValoriser(l) ? libelleLigneSansMontant(l, montant: m) : m(puNet(l)), droite: true),
    if (avecAssurance) ColonneEtat(libelle: 'Taux', valeur: taux, droite: true),
    if (avecAssurance)
      ColonneEtat(
          libelle: 'Part ass.',
          valeur: (l) => ligneAValoriser(l) ? libelleLigneSansMontant(l, montant: m) : m(l['partAssureur'] ?? 0),
          droite: true,
          somme: (l) => n(l['partAssureur'])),
    if (avecAssurance)
      ColonneEtat(
          libelle: 'Part pat.',
          valeur: (l) => ligneAValoriser(l) ? libelleLigneSansMontant(l, montant: m) : m(partPat(l)),
          droite: true,
          somme: (l) => ligneAValoriser(l) ? 0 : partPat(l)),
    ColonneEtat(
        libelle: 'Montant',
        valeur: (l) => ligneAValoriser(l) ? libelleLigneSansMontant(l, montant: m) : m(montantLigne(l)),
        droite: true,
        somme: (l) => ligneAValoriser(l) ? 0 : montantLigne(l)),
  ];
  final horsTotal = mentionAValoriser(f);
  final remises = n(f['montantRemises']);
  final assure = f['assureur'] != null;
  final reste = n(f['reliquat']);
  // LES PARTS (à gauche du pied, comme le modèle) : le brut et les remises s'il y en a, le total, PART ASSUREUR / PART ASSURÉ, ce qui reste dû, la base MECeF d'une pièce normalisée.
  final rep = TableauEtat(colonnes: [
    ColonneEtat(libelle: 'Rubrique', valeur: (r) => r['k']),
    ColonneEtat(libelle: 'Montant', valeur: (r) => r['v'], droite: true),
  ], lignes: [
    if (remises > 0) {'k': 'Montant brut', 'v': m(n(f['montantTTC']) + remises)},
    // VD-03 (Direction, 08/12/2026) : la remise de la convention de la compagnie se lit à part, sous son libellé (« Remise conventionnelle x % »).
    if (remises - n(f[champRemiseConventionnelle]) > 0) {'k': 'Remises accordées', 'v': '- ${m(remises - n(f[champRemiseConventionnelle]))}'},
    if (n(f[champRemiseConventionnelle]) > 0) {'k': '${f[champLibelleRemiseConventionnelle] ?? 'Remise conventionnelle'} (part assureur)', 'v': '- ${m(f[champRemiseConventionnelle])}'},
    {'k': 'Montant total de la facture$horsTotal', 'v': m(f['montantTTC'])},
    {'k': 'PART ASSUREUR', 'v': m(f['partAssurance'] ?? 0)},
    {'k': 'PART ASSURÉ$horsTotal', 'v': m(f['partPatient'])},
    // La part NON ASSURÉE n'est pas le ticket modérateur : elle porte les lignes qu'AUCUNE compagnie ne couvre.
    if (assure && partNonAssuree(lignes) > 0) {'k': 'dont part NON ASSURÉE (aucune couverture)', 'v': m(partNonAssuree(lignes))},
    if (reste > 0) {'k': 'Montant réglé', 'v': m(f['montantPaye'])},
    if (reste > 0) {'k': 'Reste à payer$horsTotal', 'v': m(reste)},
    // Seule une pièce NORMALISÉE porte une rubrique fiscale (P0-5, règle du 10/12/2026).
    if (normalisee) {'k': 'Base normalisée MECeF', 'v': m(f['baseMecef'] ?? f['montantTTC'])},
  ]);
  final dossier = f['operationDissociee'] == true ? 'opération détachée du dossier' : '${f['patientCode'] ?? '—'}';
  final compagnie = (nomAssureur ?? '').trim().isNotEmpty ? nomAssureur!.trim() : '${f['assureur'] ?? ''}';
  String? sinon(Object? v, String libelle) => '${v ?? ''}'.trim().isEmpty ? null : '$libelle : ${'$v'.trim()}';
  final cadres = [
    if (assure) ...[
      CadreFacture('Assureur', [
        compagnie,
        if (sinon(f['numeroPolice'], 'N° de police') != null) sinon(f['numeroPolice'], 'N° de police')!,
        if (sinon(f['bonPriseEnCharge'], 'Bon de prise en charge') != null) sinon(f['bonPriseEnCharge'], 'Bon de prise en charge')!,
      ]),
      CadreFacture('Assuré', [
        '${f['patient'] ?? ''}',
        'Dossier : $dossier',
        if (sinon(f['souscripteur'], 'Souscripteur') != null) sinon(f['souscripteur'], 'Souscripteur')!,
        if ('${f['type'] ?? ''}'.trim().isNotEmpty) 'Nature : ${f['type']}',
      ]),
    ] else
      CadreFacture('Patient', [
        '${f['patient'] ?? ''}',
        'Dossier : $dossier',
        if ('${f['type'] ?? ''}'.trim().isNotEmpty) 'Nature : ${f['type']}',
      ]),
  ];
  final mention = proforma ? mentionFactureProFormaDevis : mentionFactureImprimee(f, mecefEnService: mecefActif);
  return PieceA4(
    titre: titreFactureImprimee(nature),
    sousTitre: 'REF N° : ${f['numero']}${normalisee && f['numeroMecef'] != null ? ' — ${numeroMecefAffiche(f)}' : ''}',
    // Une pro-forma (devis, ou facture émise non normalisée) se voit sur toute la page.
    filigrane: nature == NatureFactureImprimee.normalisee || nature == NatureFactureImprimee.bonPersonnel ? null : 'Pro-forma',
    reference: reference,
    utilisateur: utilisateur,
    edite: edite,
    identite: i,
    lieuDate: false,
    blocsAvantTitre: [
      BlocEnteteFacture(
          operateur: (operateur ?? '').trim().isEmpty ? utilisateur : operateur!.trim(),
          date: dateLong(DateTime.tryParse('${f['date'] ?? ''}') ?? edite),
          mecef: normalisee ? mecefFactureDe(f, i) : null,
          // L'avertissement rouge « FACTURE PRO-FORMA — n’est pas une facture normalisée » est retiré de l'impression (utilisateur, 11/12/2026) : le titre et le filigrane
          // disent déjà « pro-forma ». Le devis garde le sien.
          avertissement: nature == NatureFactureImprimee.proFormaDevis ? 'FACTURE PRO-FORMA — estimation, non fiscale' : null,
          cadres: cadres),
    ],
    blocs: [
      if (f['libelleVolet'] != null)
        BlocTexte(
            '${f['libelleVolet']}${jumelle != null ? ' — pièce jumelle : ${jumelle['numero']}' : ''}',
            gras: true),
      BlocTableau(TableauEtat(colonnes: colonnes, lignes: lignes, libelleTotal: 'MONTANT TOTAL')),
      if (horsTotal.isNotEmpty)
        const BlocTexte(
            'Une ligne « prix à valoriser » n’a pas encore de prix d’achat : elle n’entre dans aucun total (jamais pour zéro) et se règle dès que son prix est fixé.',
            italique: true),
      // Le pied du modèle : les parts à gauche, l'arrêté en lettres (le MONTANT TOTAL de la facture, comme le modèle et le ticket) à droite.
      BlocColonnes([
        BlocTableau(rep)
      ], [
        BlocTexte('${i.formuleArrete} :', gras: true),
        BlocTexte(montantEnLettres(f['montantTTC']).toUpperCase(), italique: true),
      ], flexGauche: 1, flexDroite: 1),
      // DÉCISION DE LA DIRECTION (20/11/2026, §13) : la facture (normalisée ou non) ne mentionne NI les versements NI les modes de règlement — le montant total, le libellé d'arrêté et
      // le montant en lettres seulement. Le détail des versements (mode, modalité, référence, montant) n'est que sur le REÇU DÉTAILLÉ.
      // Le paragraphe « FACTURE PRO-FORMA : ce document n’est pas une facture normalisée (…) » n'est plus imprimé sur la pièce A4 (utilisateur, 11/12/2026) ; le ticket garde
      // sa mention courte. Les autres natures gardent leur mention.
      if (nature != NatureFactureImprimee.proFormaNonNormalisee) BlocTexte(mention, italique: true),
      if (normalisee && f['numeroMecef'] != null && numeroMecefDeDemonstration(f))
        const BlocTexte('EXEMPLE DE DÉMONSTRATION : le numéro MECeF de cette pièce n’est pas un numéro fiscal.', gras: true),
      if (normalisee && f['numeroMecef'] != null)
        BlocTexte(
            'Identifiant fiscal MECeF : ${numeroMecefAffiche(f)} — IFU : ${i.ifu} — RCCM : ${i.rccm} — Statut de transmission : validée par l’administration fiscale'),
      if (i.formulePolitesse.isNotEmpty) BlocTexte(i.formulePolitesse, gras: true),
    ],
    // Pas de signature patient sur une pièce de caisse : c'est la caisse qui atteste l'encaissement. Le NOM du signataire (l'agent qui édite) s'écrit sous la ligne.
    signatures: [
      Signature('Le Caissier', nom: utilisateur, nomFige: true, mention: 'Signature et cachet')
    ],
  );
}

/// Reçu de paiement : détaille les PRESTATIONS réglées ET celles qui restent dues (quel examen précis a été payé, lequel attend).
PieceA4 pieceRecu(Fiche f,
    {Fiche? versement,
    List<VersementLu> versements = const [],
    String Function(String)? libelleType,
    required String utilisateur,
    required DateTime edite,
    required String reference,
    IdentiteImprimee? identite}) {
  final i = identite ?? IdentiteImprimee.semence;
  final lignes = lignesDe(f).where((l) => l['designation'] != null).toList();
  final payees = lignes.where((l) => l['statutPaiement'] == 'paye').toList();
  final dues = lignes.where((l) => l['statutPaiement'] != 'paye').toList();
  const categories = {
    'analyse': 'Analyse',
    'medicament': 'Médicament',
    'acte': 'Acte',
    'consultation': 'Consultation',
    'hospitalisation': 'Hospitalisation'
  };
  TableauEtat tl(List<Fiche> rows) => TableauEtat(colonnes: [
        ColonneEtat(
            libelle: 'Nature',
            valeur: (l) =>
                categories['${l['categorie']}'] ?? l['categorie'] ?? '—'),
        ColonneEtat(libelle: 'Prestation', valeur: (l) => l['designation']),
        ColonneEtat(
            libelle: 'Qté',
            valeur: (l) => nombre(l['quantite'] ?? 1),
            droite: true,
            somme: (l) => n(l['quantite'] ?? 1)),
        ColonneEtat(
            libelle: 'P.U.', valeur: (l) => mLigne(l, 'prixUnitaire'), droite: true),
        ColonneEtat(
            libelle: 'Part assureur',
            valeur: (l) => ligneAValoriser(l)
                ? libelleLigneSansMontant(l, montant: m)
                : (n(l['partAssureur']) > 0 ? m(l['partAssureur']) : '—'),
            droite: true,
            somme: (l) => n(l['partAssureur'])),
        ColonneEtat(
            libelle: 'À la charge du patient',
            valeur: (l) => mLigne(l, 'partPatient'),
            droite: true,
            somme: (l) => n(l['partPatient'])),
      ], lignes: rows, libelleTotal: 'TOTAL');
  TableauEtat rub(List<Fiche> r) => TableauEtat(colonnes: [
        ColonneEtat(libelle: 'Rubrique', valeur: (x) => x['k']),
        ColonneEtat(libelle: 'Montant', valeur: (x) => x['v'], droite: true),
      ], lignes: r);
  final encaisse = versement != null
      ? n(versement['montant'])
      : n(f['dernierReglement'] is Map
          ? (f['dernierReglement'] as Map)['montant']
          : f['montantPaye']);
  final mode = versement?['modePaiement'] ?? f['modePaiement'];
  String typeDe(VersementLu v) => v.libelleType ?? (libelleType ?? modeLabel)(v.type);
  final unique = versements.length == 1 ? versements.first : null;
  final TableauEtat? tableauVersements = versements.isEmpty
      ? null
      : TableauEtat(colonnes: [
          ColonneEtat(libelle: 'Date', valeur: (v) => dateDe((v['v'] as VersementLu).date)),
          ColonneEtat(libelle: 'Mode', valeur: (v) => typeDe(v['v'] as VersementLu)),
          ColonneEtat(libelle: 'Modalité', valeur: (v) => (v['v'] as VersementLu).modalite ?? '—'),
          ColonneEtat(libelle: 'Référence', valeur: (v) => (v['v'] as VersementLu).reference.isEmpty ? '—' : (v['v'] as VersementLu).reference),
          ColonneEtat(libelle: 'Montant', valeur: (v) => m((v['v'] as VersementLu).montant), droite: true, somme: (v) => n((v['v'] as VersementLu).montant)),
        ], lignes: [
          for (final v in versements) {'v': v}
        ], libelleTotal: 'TOTAL VERSÉ');
  return PieceA4(
    titre: 'Reçu de paiement',
    sousTitre: '${f['numero']}',
    reference: reference,
    utilisateur: utilisateur,
    edite: edite,
    cartouche: [
      ('Facture', '${f['numero']}'),
      ('Patient', '${f['patient'] ?? ''}'),
      ('Dossier', '${f['patientCode'] ?? ''}'),
      ('Date', dateFR(edite)),
      ('Mode de règlement', versements.length > 1 ? 'Plusieurs modes (voir les versements)' : (unique != null ? typeDe(unique) : modeLabel(mode))),
      ('Encaissé par', utilisateur),
      ('Référence transaction', versements.length > 1 ? 'Voir les versements' : '${unique != null && unique.reference.isNotEmpty ? unique.reference : (versement?['reference'] ?? f['referenceTransaction'] ?? '—')}'),
      ('RCCM', i.rccm),
    ],
    identite: i,
    blocs: [
      if (payees.isNotEmpty)
        BlocTableau(tl(payees), titre: 'Prestations réglées'),
      if (tableauVersements != null) BlocTableau(tableauVersements, titre: 'Versements'),
      if (f['lignes'] is! List || (f['lignes'] as List).isEmpty)
        BlocTableau(rub([
          {'k': 'Montant total de la facture', 'v': m(f['montantTTC'])},
          {'k': 'Part à la charge du patient', 'v': m(f['partPatient'])},
          {'k': 'Montant encaissé ce jour', 'v': m(encaisse)},
        ])),
      if (dues.isNotEmpty && (f['lignes'] is List)) ...[
        BlocTableau(tl(dues), titre: 'Reste à régler', alerte: true),
        const BlocTexte(
            'Ces prestations ne sont pas exécutées tant qu’elles ne sont pas réglées. Le patient peut revenir les acquitter : ce reçu en fait foi.',
            italique: true),
      ],
      BlocTableau(rub([
        {'k': 'Montant total de la facture${mentionAValoriser(f)}', 'v': m(f['montantTTC'])},
        if (n(f['partAssurance']) > 0)
          {
            'k': 'Part assureur — ${f['assureur'] ?? ''}',
            'v': m(f['partAssurance'])
          },
        {'k': 'Part à la charge du patient${mentionAValoriser(f)}', 'v': m(f['partPatient'])},
        {'k': 'ENCAISSÉ CE JOUR', 'v': m(encaisse)},
        {'k': 'Total réglé à ce jour', 'v': m(f['montantPaye'])},
        {'k': 'RESTE À PAYER${mentionAValoriser(f)}', 'v': m(f['reliquat'])},
      ])),
      BlocTexte(
          '${i.formuleArrete} : ${montantEnLettres(f['montantPaye'] ?? 0)}.'),
      // L'identité se LIT sur l'identité en force à la date de la pièce, jamais recopiée (PRD Baguidi, P0-2) : la forme juridique, vide tant que la
      // Direction ne l'a pas renseignée, n'imprime rien.
      BlocTexte(
          'Reçu délivré par la caisse de la ${[i.nom, i.forme].where((x) => x.isNotEmpty).join(' ')}. À conserver et à présenter à la pharmacie.',
          italique: true),
    ],
    // La signature du patient n'a pas lieu d'être : un encaissement est attesté par celui qui encaisse, pas par celui qui paie.
    signatures: [
      Signature('Le Caissier', nom: utilisateur, mention: 'Signature et cachet')
    ],
  );
}

/// Engagement de paiement : reconnaissance de dette écrite, échéancier par tranches espacées de `caisse.pasEcheancierReliquatJours` jours (30 d'attente).
PieceA4 pieceEngagement(Fiche f,
    {required String utilisateur,
    required DateTime edite,
    required String reference,
    int? joursEntreTranches,
    IdentiteImprimee? identite}) {
  final e = (f['engagement'] as Map?)?.cast<String, Object?>() ?? const {};
  final montant = n(e['montant'] ?? f['reliquat']);
  final pasJours = joursEntreTranches ?? seuilSeme('caisse.pasEcheancierReliquatJours');
  final tr = (n(e['tranches']).toInt()).clamp(1, 12);
  final part = (montant / tr).round();
  final d0 = DateTime.tryParse('${e['date']}') ?? edite;
  // L'échéancier SAISI échéance par échéance (06/12/2026) s'imprime tel quel ; sans lui, les tranches égales d'avant.
  final saisies = echeancesDeFacture(f);
  final lignes = saisies.isNotEmpty
      ? [
          for (final (i, x) in saisies.indexed) {'tranche': 'Échéance ${i + 1} sur ${saisies.length}', 'echeance': dateDe(x.date), 'montant': x.montant}
        ]
      : [
    for (var i = 0; i < tr; i++)
      {
        'tranche': 'Tranche ${i + 1} sur $tr',
        'echeance': dateFR(d0.add(Duration(days: pasJours * i))),
        'montant': i == tr - 1 ? montant - part * (tr - 1) : part,
      }
  ];
  return PieceA4(
    identite: identite,
    titre: 'Engagement de paiement',
    sousTitre: '${f['numero']} — ${f['patient']}',
    reference: reference,
    utilisateur: utilisateur,
    edite: edite,
    cartouche: [
      ('Facture', '${f['numero']}'),
      ('Patient', '${f['patient'] ?? ''}'),
      ('Dossier', '${f['patientCode'] ?? '—'}'),
      ('Montant dû', money(montant)),
      (
        'Modalité',
        e['modalite'] == 'echeancier' ? 'Échéancier' : 'Tranche unique'
      ),
      ('Reçu par', '${e['recuPar'] ?? '—'}'),
    ],
    blocs: [
      BlocTexte(
          'Je soussigné(e) ${f['patient']}, reconnais devoir à la ${IdentiteClinique.nom} la somme de ${montantEnLettres(montant)}, au titre de la facture ${f['numero']}, et m’engage à en effectuer le règlement selon l’échéancier ci-dessous.'),
      BlocTableau(TableauEtat(colonnes: [
        ColonneEtat(libelle: 'Échéance', valeur: (r) => r['tranche']),
        ColonneEtat(libelle: 'Date promise', valeur: (r) => r['echeance']),
        ColonneEtat(
            libelle: 'Montant',
            valeur: (r) => m(r['montant']),
            droite: true,
            somme: (r) => n(r['montant'])),
      ], lignes: lignes)),
      if ('${e['observation'] ?? ''}'.isNotEmpty)
        BlocTexte('Observation : ${e['observation']}'),
    ],
    signatures: [
      Signature('Le patient',
          nom: '${f['patient'] ?? ''}', mention: 'Lu et approuvé'),
      Signature('Le comptable', nom: '${e['recuPar'] ?? ''}', nomFige: true, qualite: PaiQualite.comptable)
    ],
  );
}

/// L'identifiant d'un avoir à émettre : la suite de la collection `avoirs` (les écritures de contre-passation le portent comme `pieceId`).
String idAvoirSuivant(Magasin m) =>
    'AVR${(m.collection('avoirs').toutes.length + 1).toString().padLeft(5, '0')}';

/// Écrit un avoir émis par le MOTEUR UNIQUE (`emettreAvoir`, décision B10 du 31/10/2026) : la fiche dans `avoirs`, ses deux écritures de
/// contre-passation en BROUILLON (RG-10), le cumul que la facture PORTE (elle n'est jamais réécrite), le journal (RG-12). [complement] s'ajoute à la
/// fiche (la transmission MECeF y pose son identifiant). Rend la fiche écrite et les gestes d'annulation (archivage, jamais suppression, RG-14).
({Fiche fiche, List<VoidCallback> annulations}) ecrireAvoirEmis(
    Magasin m, Fiche fac, AvoirEmis r, String idAvoir,
    {Fiche complement = const {}}) {
  final avoirs = m.collection('avoirs');
  final annulations = <VoidCallback>[];
  final ins = avoirs.inserer(
      {...r.avoir, ...complement, 'id': idAvoir, 'statut': 'actif'},
      prefixe: 'AVR');
  annulations.add(ins.annuler);
  final ecr = m.collection('ecritures');
  final ids = <String>[];
  for (final e in r.ecritures) {
    final x = ecr.inserer({...e, 'statut': 'brouillon'}, prefixe: 'ECR');
    ids.add('${x.fiche['id']}');
    annulations.add(x.annuler);
  }
  avoirs.mettreAJour(idAvoir, {'ecritureIds': ids});
  annulations.add(m.collection('factures').mettreAJour(fac['id'], {
    'avoirIds': [...((fac['avoirIds'] as List?) ?? const []), idAvoir],
    'montantAvoirs': r.montantAvoirs,
    // L'avoir solde d'abord le reste dû (07/12/2026) : la pièce porte son nouveau reliquat.
    if (r.reliquatApres != null) 'reliquat': r.reliquatApres,
  }));
  m.journaliser('Facture d’avoir émise', 'M8', 'Avoir',
      '${r.avoir['reference']}', null, {
    'facture': fac['numero'],
    'montant': r.avoir['montant'],
    'motif': r.avoir['motif'],
    'origine': r.avoir['origine'],
  });
  return (fiche: ins.fiche, annulations: annulations);
}
