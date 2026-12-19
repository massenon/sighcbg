/// LES FEUILLETS DE LA LIASSE CALCULÉS DEPUIS LE JOURNAL QUAND AUCUNE LIASSE N'EST DÉPOSÉE (M12, 11/12/2026).
///
/// CAUSE DES ÉCRANS VIDES : la STRUCTURE des feuillets (références AD…XI…ZH, libellés, préfixes de comptes SYSCOHADA de chaque ligne) n'était lue que dans la liasse
/// IMPORTÉE ([DocumentsFiscaux.liasse]) ; sans import, cette liasse est une structure vide (aucune ligne), si bien que même la colonne « calculée depuis le journal »
/// n'avait aucune ligne à calculer, et les écrans s'arrêtaient sur « aucune liasse importée ». Ici : le GABARIT du formulaire (mêmes références, libellés, préfixes,
/// sections, sans AUCUN montant), lu quand aucune liasse n'est déposée ; les montants viennent alors du journal seul, avec la mention [cpcMentionCalculee].
///
/// Le gabarit reprend la forme des feuillets 5 à 8/51 et de la note 11 du schéma des documents d'import (`apps/poste/tool/donnees/liasse_2025_demo.json`), montants,
/// en-tête de dépôt, écarts du document et fiche de synthèse RETIRÉS : rien de déposé n'y figure, et la fiche de synthèse (note 34), qui cite des indicateurs du document,
/// n'est pas calculable sans lui. Les règles chiffrées se rejouent sur `test/vecteurs/etats_journal.json`.
library;

import 'dart:convert';

import '../parametres/parametres_clinique.dart' show reglageBooleenA, reglageTexteA;
import '../referentiels/periodes.dart';
import '../referentiels/regles.dart' show joursEntre;
import 'cpa_referentiels.dart' show CpaFiche;
import 'cpb_donnees.dart';
import 'cpb_feuillets.dart';
import 'cpc_etats.dart';
import 'documents_fiscaux.dart';

/// La mention VISIBLE de tout état calculé faute de liasse déposée.
const String cpcMentionCalculee = 'calculé depuis le journal, non déposé';

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// LE PREMIER EXERCICE DE LA CLINIQUE (entreprise nouvelle, 11/12/2026)
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// Le réglage daté « Premier exercice de la clinique » (oui/non) et sa date de début (AAAA-MM-JJ) : paramètres de la collection `parametres`, défaut « non » (définitions).
const String cpcClePremierExercice = 'comptabilite.premierExercice';
const String cpcClePremierExerciceDebut = 'comptabilite.premierExerciceDebut';

/// Ce que dit l'écran « Exercice de référence » d'une clinique à son premier exercice (texte demandé par l'utilisateur, 11/12/2026).
const String cpcMentionPremierExercice = 'Premier exercice : aucune référence. Les comparaisons commenceront avec la liasse de cet exercice une fois déposée.';

/// Le premier exercice en vigueur à [date] : `premier` (le réglage, en version datée) et `debut` (la date de début si elle est une date réelle AAAA-MM-JJ, sinon `null` :
/// une date illisible ne s'invente pas). Aucune liasse vide n'est engendrée : ce réglage ne fait que DIRE qu'il n'y a pas de référence.
({bool premier, String? debut}) cpcPremierExercice(Iterable<Map<String, Object?>> fichesParametres, String date) {
  final premier = reglageBooleenA(fichesParametres, cpcClePremierExercice, date);
  final d = '${reglageTexteA(fichesParametres, cpcClePremierExerciceDebut, date) ?? ''}'.trim();
  final lu = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(d) ? DateTime.tryParse(d) : null;
  final valide = lu != null && '${lu.year.toString().padLeft(4, '0')}-${lu.month.toString().padLeft(2, '0')}-${lu.day.toString().padLeft(2, '0')}' == d;
  return (premier: premier, debut: valide ? d : null);
}

/// Une liasse déposée est-elle importée en base ?
bool get cpcLiasseDeposee => DocumentsFiscaux.importee(docFiscalLiasse);

Map<String, Object?>? _gabarit;

/// Le gabarit du formulaire (structure sans montant), mémorisé : une seule instance, que les mémos des feuillets reconnaissent (`identical`).
Map<String, Object?> get cpcGabaritLiasse => _gabarit ??= _construireGabarit();

Map<String, Object?> _construireGabarit() {
  final j = (jsonDecode(_gabaritJson) as Map).cast<String, Object?>();
  final disp = (j['DISPONIBILITES'] as Map).cast<String, Object?>();
  return {
    'DEPOT': const {
      'denomination': '',
      'ifu': '',
      'dateDepot': '',
      'code': '',
      'exerciceN': 0,
      'exerciceN1': 0,
      'administration': '',
      'source': 'Aucune liasse déposée n’est importée : les feuillets sont calculés depuis le journal.',
      'demonstration': '',
    },
    'BILAN_ACTIF': j['BILAN_ACTIF'],
    'BILAN_PASSIF': j['BILAN_PASSIF'],
    'RESULTAT': j['RESULTAT'],
    'FLUX': j['FLUX'],
    'DISPONIBILITES': {'note': disp['note'], 'lignes': disp['lignes'], 'commentaires': const <Object?>[], 'nb': ''},
    'SYNTHESE': const <Object?>[],
    'NOTES_SYNTHESE': const <Object?>[],
    'ECARTS': const <Object?>[],
  };
}

/// La liasse que lisent les feuillets : la déposée si elle est importée, sinon le GABARIT (structure seule, colonnes calculées depuis le journal).
Map<String, Object?> get cpcLiasseOuGabarit => cpcLiasseDeposee ? DocumentsFiscaux.liasse : cpcGabaritLiasse;

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// LE CONTRÔLE DU TABLEAU DES FLUX
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// Le contrôle de cohérence d'un tableau des flux CALCULÉ : la variation de trésorerie expliquée par les flux (ZG) doit égaler la trésorerie de clôture moins celle
/// d'ouverture (comptes de classe 5, hors 59). Un écart se NOMME (il vient de comptes que le tableau ne classe pas : voir `CpbFluxCalcule.nonClasses`).
class CpcControleTresorerie {
  const CpcControleTresorerie({required this.ouverture, required this.cloture, required this.variationFlux});
  final double ouverture, cloture, variationFlux;

  /// Trésorerie de clôture − trésorerie d'ouverture.
  double get variationSoldes => cloture - ouverture;

  /// Variation par les soldes − variation par les flux.
  double get ecart => variationSoldes - variationFlux;

  /// Concordant à moins d'une unité (même tolérance que le contrôle du formulaire).
  bool get concordant => ecart.abs() < 1;
}

/// Le contrôle d'une colonne de flux CALCULÉE ; `null` pour une colonne déposée (elle se cite) ou quand le journal ne porte rien de l'exercice (non calculable : ni ouverture,
/// ni mouvement, ni trésorerie de clôture — un zéro y serait trompeur).
CpcControleTresorerie? cpcControleTresorerie(CpbColonne c) {
  if (c.depose) return null;
  if (c.nbLignes == 0 && c.val('ZA') == 0 && c.controle == 0) return null;
  return CpcControleTresorerie(ouverture: c.val('ZA'), cloture: c.controle, variationFlux: c.val('ZG'));
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// LES TOTAUX DU BILAN CALCULÉ
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// Les totaux du bilan CALCULÉ ligne à ligne ([cpcCalculActif], [cpcCalculPassif]) et le résultat EN INSTANCE (classes 6, 7 et 8 non encore soldées par la clôture).
/// Tant que l'exercice n'est pas clôturé, l'actif dépasse le passif du résultat en instance ; ce qui reste ([ecart]) vient de comptes que les lignes du formulaire ne
/// reprennent pas (amortissements, tiers du mauvais côté…) : il est NOMMÉ, jamais arbitré.
class CpcBilanCalcule {
  const CpcBilanCalcule({this.totalActif, this.totalPassif, this.resultatEnInstance});
  final double? totalActif, totalPassif, resultatEnInstance;

  /// Actif − passif − résultat en instance ; `null` quand ni l'actif ni le passif ne sont calculables.
  double? get ecart => totalActif == null && totalPassif == null ? null : (totalActif ?? 0) - (totalPassif ?? 0) - (resultatEnInstance ?? 0);
}

double? _somme(Iterable<double?> valeurs) {
  double? t;
  for (final v in valeurs) {
    if (v != null) t = (t ?? 0) + v;
  }
  return t;
}

/// Les totaux calculés : la somme des lignes de DÉTAIL (un sous-total `t` reprend ses lignes, le compter les doublerait) ; `null` quand aucune ligne n'a de valeur.
CpcBilanCalcule cpcBilanCalcule(List<CpaFiche> actif, List<CpaFiche> passif, Iterable<CpaFiche> source) => CpcBilanCalcule(
      totalActif: _somme([for (final l in actif) if (l['t'] == null) cpcCalculActif(l, source)]),
      totalPassif: _somme([for (final l in passif) if (l['t'] == null) cpcCalculPassif(l, source)]),
      resultatEnInstance: cpcSoldeDesComptes(const ['6', '7', '8'], 'credit', source),
    );

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// L'EXERCICE DE RÉFÉRENCE CALCULÉ DEPUIS LE JOURNAL (faute de classeur importé)
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// Un exercice lu dans le journal, mois par mois : chiffre d'affaires (ventes et prestations), charges (rubriques de charges du compte de résultat) et résultat net
/// (cascade des soldes de gestion, [cpbSoldesGestion]). Écritures VALIDÉES seules, pièce de clôture écartée (même filtre que les feuillets).
class CpcReferenceJournal {
  const CpcReferenceJournal(this.annee, this.chiffreAffaires, this.charges, this.resultat, this.nbLignes, this.brouillons);
  final int annee;
  final List<double> chiffreAffaires, charges, resultat;
  final int nbLignes, brouillons;
  double get totalChiffreAffaires => chiffreAffaires.fold(0.0, (a, x) => a + x);
  double get totalCharges => charges.fold(0.0, (a, x) => a + x);
  double get totalResultat => resultat.fold(0.0, (a, x) => a + x);
}

/// L'exercice [annee] calculé depuis le journal ; `null` quand le journal ne porte aucune écriture validée de cet exercice (rien à montrer, jamais des zéros).
CpcReferenceJournal? cpcReferenceDepuisJournal(Iterable<CpaFiche> ecritures, int annee) {
  final an = cpbSoldesGestion(ecritures, cpbBornesExercice(annee, null));
  if (an.nbLignes == 0) return null;
  final ca = <double>[], ch = <double>[], res = <double>[];
  final charges = [for (final r in cpbRubriquesResultat) if (r['sens'] == 'charge') '${r['id']}'];
  for (var m = 1; m <= 12; m++) {
    final debut = DateTime(annee, m, 1), fin = DateTime(annee, m + 1, 0);
    final s = cpbSoldesGestion(ecritures, Bornes(debut, fin, 'Mois $m/$annee', joursEntre(debut, fin) + 1));
    ca.add(s.chiffreAffaires);
    ch.add(charges.fold(0.0, (a, k) => a + (s.rubriques[k] ?? 0)));
    res.add(s.net);
  }
  return CpcReferenceJournal(annee, ca, ch, res, an.nbLignes, an.brouillons);
}

/// Le gabarit (structure des feuillets, sans montant), au format du schéma d'import.
const String _gabaritJson = r'''{"BILAN_ACTIF":[{"ref":"AD","libelle":"IMMOBILISATIONS INCORPORELLES","note":"3","t":"total","comptes":["21"]},{"ref":"AE","libelle":"Frais de développement et de prospection","comptes":["211"]},{"ref":"AF","libelle":"Brevets, licences, logiciels, et droits similaires","comptes":["212","213","214"]},{"ref":"AG","libelle":"Fonds commercial et droit au bail","comptes":["215","216"]},{"ref":"AH","libelle":"Autres immobilisations incorporelles","comptes":["217","218"]},{"ref":"AI","libelle":"IMMOBILISATIONS CORPORELLES","note":"3","t":"total","comptes":["22","23","24"]},{"ref":"AJ","libelle":"Terrains","comptes":["221","222","223","224","225","226","227","228"]},{"ref":"AK","libelle":"Bâtiments","comptes":["231","232","233","234"]},{"ref":"AL","libelle":"Aménagements, agencements et installations","comptes":["235","237","238"]},{"ref":"AM","libelle":"Matériel, mobilier et actifs biologiques","comptes":["241","243","244","246","247","248"]},{"ref":"AN","libelle":"Matériel de transport","comptes":["245"]},{"ref":"AP","libelle":"AVANCES ET ACOMPTES VERSÉS SUR IMMOBILISATIONS","t":"total","comptes":["251","252"]},{"ref":"AQ","libelle":"IMMOBILISATIONS FINANCIÈRES","note":"4","t":"total","comptes":["26","27"]},{"ref":"AR","libelle":"Titres de participation","comptes":["26"]},{"ref":"AS","libelle":"Autres immobilisations financières","comptes":["27"]},{"ref":"AZ","libelle":"TOTAL ACTIF IMMOBILISÉ","t":"grand"},{"ref":"BA","libelle":"ACTIF CIRCULANT HAO","note":"5","t":"total","comptes":["485","488"]},{"ref":"BB","libelle":"STOCKS ET ENCOURS","note":"6","t":"total","comptes":["3"]},{"ref":"BG","libelle":"CRÉANCES ET EMPLOIS ASSIMILÉS","t":"total"},{"ref":"BH","libelle":"Fournisseurs avances versées","note":"17","comptes":["409"]},{"ref":"BI","libelle":"Clients","note":"7","comptes":["41"]},{"ref":"BJ","libelle":"Autres créances","note":"8","comptes":["42","43","44","45","46","47"]},{"ref":"BK","libelle":"TOTAL ACTIF CIRCULANT","t":"grand"},{"ref":"BQ","libelle":"Titres de placement","note":"9","comptes":["50"]},{"ref":"BR","libelle":"Valeurs à encaisser","note":"10","comptes":["51"]},{"ref":"BS","libelle":"Banques, chèques postaux, caisse et assimilés","note":"11","comptes":["52","53","54","57"]},{"ref":"BT","libelle":"TOTAL TRÉSORERIE-ACTIF","t":"grand"},{"ref":"BU","libelle":"Écart de conversion-Actif","note":"12","comptes":["478"]},{"ref":"BZ","libelle":"TOTAL GÉNÉRAL","t":"grand"}],"BILAN_PASSIF":[{"ref":"CA","libelle":"Capital","note":"13","comptes":["101","102","103","104"]},{"ref":"CB","libelle":"Apporteurs capital non appelé (-)","note":"13","comptes":["109"]},{"ref":"CD","libelle":"Primes liées au capital social","note":"14","comptes":["105"]},{"ref":"CE","libelle":"Écarts de réévaluation","note":"3e","comptes":["106"]},{"ref":"CF","libelle":"Réserves indisponibles","note":"14","comptes":["111","112","113"]},{"ref":"CG","libelle":"Réserves libres","note":"14","comptes":["118"]},{"ref":"CH","libelle":"Report à nouveau (+ ou -)","note":"14","comptes":["12"]},{"ref":"CJ","libelle":"Résultat net de l’exercice (bénéfice + ou perte -)","comptes":["13"]},{"ref":"CL","libelle":"Subventions d’investissement","note":"15","comptes":["14"]},{"ref":"CM","libelle":"Provisions réglementées","note":"15","comptes":["15"]},{"ref":"CP","libelle":"TOTAL CAPITAUX PROPRES ET RESSOURCES ASSIMILÉES","t":"grand"},{"ref":"DA","libelle":"Emprunts et dettes financières diverses","note":"16","comptes":["16","18"]},{"ref":"DB","libelle":"Dettes de location-acquisition","note":"16","comptes":["17"]},{"ref":"DC","libelle":"Provisions pour risques et charges","note":"16","comptes":["19"]},{"ref":"DD","libelle":"TOTAL DETTES FINANCIÈRES ET RESSOURCES ASSIMILÉES","t":"total"},{"ref":"DF","libelle":"TOTAL RESSOURCES STABLES","t":"grand"},{"ref":"DH","libelle":"Dettes circulantes HAO","note":"5","comptes":["481","482"]},{"ref":"DI","libelle":"Clients, avances reçues","note":"7","comptes":["419"]},{"ref":"DJ","libelle":"Fournisseurs d’exploitation","note":"17","comptes":["40"]},{"ref":"DK","libelle":"Dettes fiscales et sociales","note":"18","comptes":["42","43","44"]},{"ref":"DM","libelle":"Autres dettes","note":"19","comptes":["45","46","47"]},{"ref":"DN","libelle":"Provisions pour risques et charges à court terme","note":"19","comptes":["499","599"]},{"ref":"DP","libelle":"TOTAL PASSIF CIRCULANT","t":"grand"},{"ref":"DQ","libelle":"Banques, crédits d’escompte","note":"20","comptes":["564"]},{"ref":"DR","libelle":"Banques, établissements financiers et crédits de trésorerie","note":"20","comptes":["561","565","566"]},{"ref":"DT","libelle":"TOTAL TRÉSORERIE-PASSIF","t":"grand"},{"ref":"DV","libelle":"Écart de conversion-Passif","note":"12","comptes":["479"]},{"ref":"DZ","libelle":"TOTAL GÉNÉRAL","t":"grand"}],"RESULTAT":[{"ref":"TA","libelle":"Ventes de marchandises","note":"21","signe":"+","repere":"A","comptes":["701"]},{"ref":"RA","libelle":"Achats de marchandises","note":"22","signe":"-","comptes":["601"]},{"ref":"RB","libelle":"Variation de stocks de marchandises","note":"6","signe":"-/+","comptes":["6031"]},{"ref":"XA","libelle":"MARGE COMMERCIALE (Somme TA à RB)","t":"total"},{"ref":"TB","libelle":"Ventes de produits fabriqués","note":"21","signe":"+","repere":"B","comptes":["702","703","704"]},{"ref":"TC","libelle":"Travaux, services vendus","note":"21","signe":"+","repere":"C","comptes":["705","706"]},{"ref":"TD","libelle":"Produits accessoires","note":"21","signe":"+","repere":"D","comptes":["707"]},{"ref":"XB","libelle":"CHIFFRE D’AFFAIRES (A + B + C + D)","t":"grand"},{"ref":"TE","libelle":"Production stockée (ou déstockage)","note":"6","signe":"-/+","comptes":["73"]},{"ref":"TF","libelle":"Production immobilisée","note":"21","signe":"+","comptes":["72"]},{"ref":"TG","libelle":"Subventions d’exploitation","note":"21","signe":"+","comptes":["71"]},{"ref":"TH","libelle":"Autres produits","note":"21","signe":"+","comptes":["75"]},{"ref":"TI","libelle":"Transferts de charges d’exploitation","note":"12","signe":"+","comptes":["781"]},{"ref":"RC","libelle":"Achats de matières premières et fournitures liées","note":"22","signe":"-","comptes":["602"]},{"ref":"RD","libelle":"Variation de stocks de matières premières et fournitures liées","note":"6","signe":"-/+","comptes":["6032"]},{"ref":"RE","libelle":"Autres achats","note":"22","signe":"-","comptes":["604","605","608"]},{"ref":"RF","libelle":"Variation de stocks d’autres approvisionnements","note":"6","signe":"-/+","comptes":["6033"]},{"ref":"RG","libelle":"Transports","note":"23","signe":"-","comptes":["61"]},{"ref":"RH","libelle":"Services extérieurs","note":"24","signe":"-","comptes":["62","63"]},{"ref":"RI","libelle":"Impôts et taxes","note":"25","signe":"-","comptes":["64"]},{"ref":"RJ","libelle":"Autres charges","note":"26","signe":"-","comptes":["65"]},{"ref":"XC","libelle":"VALEUR AJOUTÉE (XB + RA + RB) + (somme TE à RJ)","t":"grand"},{"ref":"RK","libelle":"Charges de personnel","note":"27","signe":"-","comptes":["66"]},{"ref":"XD","libelle":"EXCÉDENT BRUT D’EXPLOITATION (XC + RK)","t":"grand"},{"ref":"TJ","libelle":"Reprises d’amortissements, provisions et dépréciations","note":"28","signe":"+","comptes":["791","798","799"]},{"ref":"RL","libelle":"Dotations aux amortissements, aux provisions et dépréciations","note":"3C&28","signe":"-","comptes":["681","691"]},{"ref":"XE","libelle":"RÉSULTAT D’EXPLOITATION (XD + TJ + RL)","t":"grand"},{"ref":"TK","libelle":"Revenus financiers et assimilés","note":"29","signe":"+","comptes":["77"]},{"ref":"TL","libelle":"Reprises de provisions et dépréciations financières","note":"28","signe":"+","comptes":["797"]},{"ref":"TM","libelle":"Transferts de charges financières","note":"12","signe":"+","comptes":["787"]},{"ref":"RM","libelle":"Frais financiers et charges assimilées","note":"29","signe":"-","comptes":["67"]},{"ref":"RN","libelle":"Dotations aux provisions et aux dépréciations financières","note":"3C&28","signe":"-","comptes":["687","697"]},{"ref":"XF","libelle":"RÉSULTAT FINANCIER (somme TK à RN)","t":"grand"},{"ref":"XG","libelle":"RÉSULTAT DES ACTIVITÉS ORDINAIRES (XE + XF)","t":"grand"},{"ref":"TN","libelle":"Produits des cessions d’immobilisations","note":"3D","signe":"+","comptes":["754","82"]},{"ref":"TO","libelle":"Autres Produits HAO","note":"30","signe":"+","comptes":["84","86","88"]},{"ref":"RO","libelle":"Valeurs comptables des cessions d’immobilisations","note":"3D","signe":"-","comptes":["654","81"]},{"ref":"RP","libelle":"Autres Charges HAO","note":"30","signe":"-","comptes":["83","85"]},{"ref":"XH","libelle":"RÉSULTAT HORS ACTIVITÉS ORDINAIRES (somme TN à RP)","t":"grand"},{"ref":"RQ","libelle":"Participation des travailleurs","note":"30","signe":"-","comptes":["87"]},{"ref":"RS","libelle":"Impôts sur le résultat","note":"37","signe":"-","comptes":["89"]},{"ref":"XI","libelle":"RÉSULTAT NET (XG + XH + RQ + RS)","t":"grand"}],"FLUX":[{"ref":"ZA","libelle":"Trésorerie nette au 1er janvier (Trésorerie actif N-1 - Trésorerie passif N-1)","t":"grand","repere":"A"},{"section":"Flux de trésorerie provenant des activités opérationnelles"},{"ref":"FA","libelle":"Capacité d’Autofinancement Globale (CAFG)","t":"total"},{"ref":"FB","libelle":"- Variation d’actif circulant HAO (1)"},{"ref":"FC","libelle":"- Variation des stocks"},{"ref":"FD","libelle":"- Variation des créances"},{"ref":"FE","libelle":"+ Variation du passif circulant (1)"},{"ref":"","libelle":"Variation du BF lié aux activités opérationnelles (FB+FC+FD+FE)","t":"total","ecart":"bf"},{"ref":"ZB","libelle":"Flux de trésorerie provenant des activités opérationnelles (Somme FA à FE)","t":"grand","repere":"B"},{"section":"Flux de trésorerie provenant des activités d’Investissements"},{"ref":"FF","libelle":"- Décaissements liés aux acquisitions d’immobilisations incorporelles"},{"ref":"FG","libelle":"- Décaissements liés aux acquisitions d’immobilisations corporelles"},{"ref":"FH","libelle":"- Décaissements liés aux acquisitions d’immobilisations financières"},{"ref":"FI","libelle":"+ Encaissements liés aux cessions d’immobilisations incorporelles et corporelles"},{"ref":"FJ","libelle":"+ Encaissements liés aux cessions d’immobilisations financières"},{"ref":"ZC","libelle":"Flux de trésorerie provenant des activités d’Investissement (somme FF à FJ)","t":"grand","repere":"C"},{"section":"Flux de trésorerie provenant du financement par les capitaux propres"},{"ref":"FK","libelle":"+ Augmentations de capital par apports nouveaux"},{"ref":"FL","libelle":"+ Subventions d’investissement reçues"},{"ref":"FM","libelle":"- Prélèvements sur le capital"},{"ref":"FN","libelle":"- Dividendes versés"},{"ref":"ZD","libelle":"Flux de trésorerie provenant des capitaux propres (somme FK à FN)","t":"grand","repere":"D"},{"section":"Trésorerie provenant du financement par les capitaux étrangers"},{"ref":"FO","libelle":"+ Emprunts (2)"},{"ref":"FP","libelle":"+ Autres dettes financières diverses (3)"},{"ref":"FQ","libelle":"- Remboursements des emprunts et autres dettes financières"},{"ref":"ZE","libelle":"Flux de trésorerie provenant des capitaux étrangers (somme FO à FQ)","t":"grand","repere":"E"},{"ref":"ZF","libelle":"Flux de trésorerie provenant des activités de financement (D+E)","t":"grand","repere":"F"},{"ref":"ZG","libelle":"VARIATION DE LA TRÉSORERIE NETTE DE LA PÉRIODE (B+C+F)","t":"grand","repere":"G"},{"ref":"ZH","libelle":"Trésorerie nette au 31 Décembre (G+A)","t":"grand","repere":"H"}],"DISPONIBILITES":{"note":"NOTE 11 : DISPONIBILITÉS","lignes":[{"libelle":"Banques locales","comptes":["521","522","523","524"]},{"libelle":"Banques autres états région","comptes":["525"]},{"libelle":"Banques, dépôt à terme","comptes":["527"]},{"libelle":"Autres Banques","comptes":["526"]},{"libelle":"Banques intérêts courus","comptes":["5281"]},{"libelle":"Chèques postaux","comptes":["531"]},{"libelle":"Autres établissement financiers","comptes":["532","533"]},{"libelle":"Etablissement financiers intérêts courus","comptes":["5381"]},{"libelle":"Instruments de trésorerie","comptes":["54"]},{"libelle":"Instruments de monnaie électronique","comptes":["55"]},{"libelle":"Caisse","comptes":["57"]},{"libelle":"Régies d’avances et virements accréditifs","comptes":["58"]},{"libelle":"TOTAL BRUT DISPONIBILITÉS","t":"total"},{"libelle":"Dépréciations","comptes":["599"]},{"libelle":"TOTAL NET DE DÉPRÉCIATIONS","t":"grand"}]}}''';
