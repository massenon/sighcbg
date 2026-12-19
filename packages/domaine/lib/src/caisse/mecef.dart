/// MECeF (SIMULATION) — port de `prototype_html/assets/js/modules/mecef.js` : la facturation normalisée vue du poste.
///
/// Ce qui est porté, c'est le COMPORTEMENT DE LA MAQUETTE : décomposition fiscale d'un montant selon le régime de TVA, facture normalisée imprimée,
/// code de certification, synchronisation avec le dispositif, avoir MECeF. Les échanges avec le dispositif fiscal y sont un tirage pseudo-aléatoire
/// GRAINÉ — le MODÈLE du boîtier physique est connu (ELTRADE CC300, décision de la Direction de Baguidi du 16/11/2026, réglage de clinique `mecef.modeleBoitier`), mais
/// son interface et son protocole ne sont dans aucun document du dépôt : son intégration attend l'éditeur du boîtier (ADR-0003, questions au fournisseur et à la
/// DGI ; docs/guides/MECEF-BOITIER-ELTRADE-CC300.md). Aucune de ces fonctions ne prétend certifier quoi que ce soit.
///
/// Rejoué sur `test/vecteurs/mecef.json`, engendré en pilotant le module réel de la maquette pour chaque régime de TVA.
///
/// Porté fidèlement et signalé (docs/architecture/ECARTS-MAQUETTE.md) : E13 (l'enregistrement de la configuration fiscale n'est pas relu : les
/// taux restent ceux du référentiel).
///
/// Corrigés dans la maquette PUIS portés (décision de la Direction du 31/10/2026, B10) : E14 (« IFU client » = l'IFU du CLIENT, vide si inconnu, jamais
/// celui de la clinique) ; E15 (l'avoir MECeF APPELLE le moteur unique `emettreAvoir` : plafond cumulé, montant strictement positif, ligne nommée).
library;

import '../parametres/listes_reference.dart' show ListesReference;
import '../format/format_fr.dart';
import '../format/js.dart';
import '../impression/etat.dart';
import '../paie/pai_baremes.dart';
import '../mecef/etats.dart';
import 'avoir.dart';
import 'prise_en_charge_personnel.dart' show montantImputeDeLaPiece, partPersonnelDeLaPiece;
import '../parametres/enumerations.dart';

/// Un régime de TVA du référentiel `PARAM_FISCAL.regimesTva`.
class RegimeTva {
  const RegimeTva(this.id, this.libelle, this.taux);
  final String id;
  final String libelle;
  final num taux;
}

/// Les régimes de TVA de la maquette (`D.PARAM_FISCAL.regimesTva`), SEMENCE du référentiel : le taux du régime normal en vigueur se lit au paramètre daté
/// `taux_fiscaux.tvaTauxNormal` ([ParamFiscal.aLaDate]).
const List<RegimeTva> regimesTvaSemence = [
  RegimeTva('exonere', 'Exonéré — produits et actes de santé', 0),
  RegimeTva('normal', 'Taux normal 18 %', paiTvaNormalSemence),
];

/// Un régime d'IMPOSITION (le régime sous lequel l'impôt sur le bénéfice est établi : à ne pas confondre avec le traitement de la TVA).
class RegimeImposition {
  const RegimeImposition(this.id, this.libelle);
  final String id;
  final String libelle;
}

/// Les régimes d'imposition proposés au choix : SEMENCE du référentiel (la liste officielle est à confirmer avec la DGI et l'expert-comptable ; le choix de la clinique s'enregistre à l'écran des
/// paramètres fiscaux, par version datée).
const List<RegimeImposition> regimesImpositionSemence = [
  RegimeImposition('reel_normal', 'Régime du réel normal'),
  RegimeImposition('reel_simplifie', 'Régime du réel simplifié'),
  RegimeImposition('synthetique', 'Régime synthétique'),
];

/// `D.PARAM_FISCAL`, tel que la maquette le déclare (document : facture SoBAPS n° 26FNA00026 certifiée MECeF).
class ParamFiscal {
  const ParamFiscal({
    this.regimeTva = 'exonere',
    this.regimes = regimesTvaSemence,
    this.libelleTva = 'TVA 18 %',
    // DÉCISION DU 01/12/2026 : l'AIB est un TAUX SAISI, aucun barème ni taux semé. La pièce n'en porte que si un taux a été saisi (`aibTaux` de la pièce) ; sans saisie, 0.
    this.tauxAib = 0,
    this.libelleAib = 'AIB',
    this.codeAib = 'AIB2',
    this.mentionExoneration =
        'Opérations exonérées de TVA — produits et actes de santé.',
    this.mentionMontant = 'Arrêté la présente facture à la somme de',
  });
  final String regimeTva;
  final List<RegimeTva> regimes;
  final String libelleTva;
  final num tauxAib;
  final String libelleAib;
  final String codeAib;
  final String mentionExoneration;
  final String mentionMontant;

  /// LE TAUX DU RÉGIME NORMAL EST DATÉ (complément du lot 1 de l'inventaire des valeurs en dur) : le référentiel garde le RÉGIME choisi (configuration fiscale) ; le
  /// taux du régime normal se lit dans le paramètre `taux_fiscaux.tvaTauxNormal` à la date de la pièce ([PaiTauxPaie.aLaDate]). Rend une copie dont le régime normal
  /// et le libellé de la TVA portent ce taux.
  ParamFiscal avecTauxNormal(num taux) {
    final t = '${taux == taux.truncateToDouble() ? taux.toInt() : taux}'.replaceAll('.', ',');
    return ParamFiscal(
      regimeTva: regimeTva,
      regimes: [for (final r in regimes) r.id == 'normal' ? RegimeTva('normal', 'Taux normal $t %', taux) : r],
      libelleTva: 'TVA $t %',
      tauxAib: tauxAib,
      libelleAib: libelleAib,
      codeAib: codeAib,
      mentionExoneration: mentionExoneration,
      mentionMontant: mentionMontant,
    );
  }

  /// Le référentiel fiscal avec le taux normal EN VIGUEUR à [date] dans les versions de la collection `parametres`.
  ParamFiscal aLaDate(Iterable<Map<String, Object?>> parametres, Object? date) => avecTauxNormal(PaiTauxPaie.aLaDate(parametres, date).tvaNormal);

  RegimeTva get regime =>
      regimes.where((r) => r.id == regimeTva).firstOrNull ?? regimes.first;
  num get tauxTva => regime.taux;

  factory ParamFiscal.depuis(Map<String, Object?> j) {
    final aib = (j['aib'] as Map?)?.cast<String, Object?>() ?? const {};
    final tva = (j['tva'] as Map?)?.cast<String, Object?>() ?? const {};
    return ParamFiscal(
      regimeTva: '${j['regimeTva'] ?? 'exonere'}',
      regimes: [
        for (final r in (j['regimesTva'] as List? ?? const []))
          RegimeTva('${(r as Map)['id']}', '${r['label']}', r['taux'] as num)
      ],
      libelleTva: '${tva['libelle'] ?? 'TVA 18 %'}',
      // Le taux et le libellé d'AIB de l'ancien référentiel (« AIB 1 % ») ne sont plus lus : l'AIB se saisit à la pièce (décision du 01/12/2026).
      tauxAib: 0,
      libelleAib: 'AIB',
      codeAib: '${aib['code'] ?? 'AIB2'}',
      mentionExoneration: '${j['mentionExoneration']}',
      mentionMontant: '${j['mentionMontant']}',
    );
  }
}

/// `decomposer(montantTTC)` : HT, TVA, AIB et net à payer selon le régime en vigueur.
class Decomposition {
  const Decomposition(this.ht, this.tva, this.aib, this.ttc, this.net);
  final double ht, tva, aib, ttc, net;
}

Decomposition decomposer(num ttc, ParamFiscal p) {
  final t = p.tauxTva;
  final ht = t != 0 ? arrondiJs(ttc * 100 / (100 + t)) : ttc.toDouble();
  final tva = ttc - ht;
  final aib = arrondiJs(ht * p.tauxAib / 100);
  return Decomposition(ht, tva, aib, ttc.toDouble(), ttc + aib);
}

/// La TVA d'un montant TTC telle que les REGISTRES la calculent (`colTVA`, KPI) : elle diffère parfois de 1 FCFA de `decomposer().tva`.
double tvaRegistre(num ttc, ParamFiscal p) =>
    arrondiJs(ttc * p.tauxTva / (100 + p.tauxTva));

/// Le HT des registres (`Math.round(ttc * 100 / (100 + taux))`, y compris à taux 0).
double htRegistre(num ttc, ParamFiscal p) =>
    arrondiJs(ttc * 100 / (100 + p.tauxTva));

// --- le tirage graine de la maquette (`C.seeded`, `C.between`, `C.pick`) ------------------------------------------------
/// `C.seeded(graine)` : `s = (s * 9301 + 49297) % 233280`, `s / 233280`. Une graine nulle vaut 42.
double Function() tirage(int graine) {
  var s = graine == 0 ? 42 : graine;
  return () {
    s = (s * 9301 + 49297) % 233280;
    return s / 233280;
  };
}

int _entre(double Function() rnd, int a, int b) =>
    (rnd() * (b - a + 1)).floor() + a;

/// L'identifiant MECeF simulé : `MECEF` + sept chiffres tirés d'une graine (l'appelant la tire de son horloge, comme la maquette de `Date.now()`).
String numeroMecefSimule(int graine) =>
    'MECEF${_entre(tirage(graine), 1000000, 9999999)}';

/// Mention portée PARTOUT où un numéro MECeF fabriqué est montré (écran, tiroir, pièce imprimée) : un poste de production ne présente jamais un
/// numéro de démonstration comme un numéro fiscal (E5252). Le numéro réel ne vient que du boîtier / de l'e-MECeF et ne porte jamais `mecefSimule`.
const mentionMecefDemonstration = 'exemple de démonstration — numéro non fiscal';

/// Cette pièce porte-t-elle un numéro MECeF FABRIQUÉ (jeu de démonstration, simulation) plutôt qu'un numéro certifié par l'appareil ?
bool numeroMecefDeDemonstration(Map<String, Object?> piece) => piece['mecefSimule'] == true;

/// Le numéro MECeF tel qu'on le LIT : le numéro seul s'il est réel, suivi de la mention « exemple de démonstration » s'il est fabriqué,
/// [vide] s'il n'y en a pas (une pièce sans certification réelle n'affiche aucun numéro comme réel).
String numeroMecefAffiche(Map<String, Object?> piece, [String vide = '—']) {
  final n = '${piece['numeroMecef'] ?? ''}';
  if (n.isEmpty) return vide;
  return numeroMecefDeDemonstration(piece) ? '$n ($mentionMecefDemonstration)' : n;
}

/// Code de certification MECeF/DGI : six groupes de quatre caractères.
String codeMecef(int graine) {
  const alphabet = '0123456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  final rnd = tirage(graine == 0 ? 1 : graine);
  return [
    for (var g = 0; g < 6; g++)
      [for (var i = 0; i < 4; i++) alphabet[(rnd() * alphabet.length).floor()]]
          .join()
  ].join('-');
}

/// La graine d'une pièce : les six derniers chiffres de son identifiant MECeF (à défaut, de son numéro) ; 1 si aucun.
int graineDe(Map<String, Object?> f) {
  final chiffres = '${f['numeroMecef'] ?? f['numero']}'.replaceAll(RegExp(r'\D'), '');
  final fin = chiffres.length > 6 ? chiffres.substring(chiffres.length - 6) : chiffres;
  final n = int.tryParse(fin) ?? 0;
  return n == 0 ? 1 : n;
}

/// Les compteurs imprimés (« MECeF Compteurs : 4386/04506 »).
String compteurs(int graine) {
  final a = graine % 9999;
  return '${a.toString().padLeft(4, '0')}/${(a + 120).toString().padLeft(5, '0')}';
}

// --- facture normalisée imprimée --------------------------------------------------------------------------------------
class FactureNormalisee {
  const FactureNormalisee(
      {required this.lignes,
      required this.taxes,
      required this.totaux,
      required this.netAPayer,
      required this.enLettres,
      required this.codeDgi,
      required this.nim,
      required this.compteurs,
      required this.mentionExoneration,
      this.bandeau = const []});
  final TableauEtat lignes;
  final TableauEtat taxes;
  final TableauEtat totaux;
  final double netAPayer;
  final String enLettres;
  final String codeDgi;
  final String nim;
  final String compteurs;

  /// Présente seulement au régime exonéré.
  final String? mentionExoneration;

  /// Le bandeau DEMO d'une pièce non normalisée (E2299) ; vide sur une pièce normalisée. Le bloc fiscal (code, NIM, compteurs) n'est imprimé que
  /// quand il est vide : toute vente est normalisée, il n'existe pas de facture simple.
  final List<String> bandeau;

  /// Vrai quand la pièce porte le bloc fiscal imprimé.
  bool get blocFiscal => bandeau.isEmpty;
}

/// La facture de vente normalisée, d'après la facture SoBAPS n° 26FNA00026 : colonnes HT/TTC, TVA, AIB, montant en toutes lettres, bloc de certification.
///
/// [facturePatient] (décision de la Direction de Baguidi du 16/11/2026, E3772) : la facture d'un PATIENT ne porte pas d'AIB — aucune ligne d'AIB aux taxes, le
/// net à payer est le TTC, quel que soit le taux que la pièce porterait encore. Faux par défaut : la pièce de la maquette (AIB du régime ou choisi), rejouée par
/// les vecteurs `mecef.json`, qui reste celle d'une vente à un tiers payeur.
FactureNormalisee factureNormalisee(Map<String, Object?> f, ParamFiscal p, {bool facturePatient = false}) {
  // LA PART DU PERSONNEL (soins gratuits, hors chiffre d'affaires, décision du 06/12/2026) n'entre ni dans le total ni dans le net à payer de la pièce normalisée : la base
  // est la facture entière HORS part du personnel. Une pièce sans part du personnel garde son total, au franc près.
  final personnel = partPersonnelDeLaPiece(f);
  final impute = personnel > 0 ? montantImputeDeLaPiece(f) : nombreOuZero(f['montantTTC']);
  var dec = decomposer(impute, p);
  // Le taux d'AIB choisi à l'encaissement gouverne la pièce ; sans choix, celui du régime (E2299). Facture patient : aucun AIB (E3772).
  final aibChoisi = f['aibTaux'];
  final surcharge = !facturePatient && aibChoisi is num && aibChoisi > 0 && aibChoisi != p.tauxAib;
  if (facturePatient) dec = Decomposition(dec.ht, dec.tva, 0, dec.ttc, dec.ttc);
  if (surcharge) {
    final aib = arrondiJs(dec.ht * aibChoisi / 100);
    dec = Decomposition(dec.ht, dec.tva, aib, dec.ttc, dec.ttc + aib);
  }
  final detail = (f['lignes'] as List?) ?? const [];
  final lignes = detail.isNotEmpty
      ? [for (final l in detail) (l as Map).cast<String, Object?>()]
      : [
          {
            'designation': 'Prestation — ${f['type']}',
            'quantite': 1,
            'prixUnitaire': f['montantTTC']
          }
        ];
  num q(Map l) => nombreOuZero(l['quantite']);
  num pu(Map l) => nombreOuZero(l['prixUnitaire']);
  String m(num v) => money(v, avecDevise: false);
  final graine = graineDe(f);
  return FactureNormalisee(
    lignes: TableauEtat(colonnes: [
      ColonneEtat(libelle: 'Désignation', valeur: (l) => l['designation']),
      ColonneEtat(libelle: 'Qté', valeur: (l) => l['quantite'], droite: true),
      ColonneEtat(
          libelle: 'P.U. HT',
          valeur: (l) => m(decomposer(pu(l), p).ht),
          droite: true),
      ColonneEtat(
          libelle: 'P.U. TTC', valeur: (l) => m(pu(l)), droite: true),
      ColonneEtat(
          libelle: 'Montant HT',
          valeur: (l) => m(decomposer(q(l) * pu(l), p).ht),
          droite: true,
          somme: (l) => decomposer(q(l) * pu(l), p).ht),
      ColonneEtat(
          libelle: 'Montant TTC',
          valeur: (l) => m(q(l) * pu(l)),
          droite: true,
          somme: (l) => q(l) * pu(l)),
    ], lignes: lignes),
    taxes: TableauEtat(colonnes: [
      ColonneEtat(libelle: 'Taxe', valeur: (r) => r['k']),
      ColonneEtat(libelle: 'Montant', valeur: (r) => r['v'], droite: true),
    ], lignes: [
      {'k': p.libelleTva, 'v': m(dec.tva)},
      // L'AIB ne s'imprime que s'il a été SAISI sur la pièce (jamais un taux figé, décision du 01/12/2026).
      if (!facturePatient && surcharge)
        {
          'k': 'AIB $aibChoisi % (${p.codeAib})',
          'v': m(dec.aib)
        },
    ]),
    totaux: TableauEtat(colonnes: [
      ColonneEtat(libelle: 'Rubrique', valeur: (r) => r['k']),
      ColonneEtat(libelle: 'Montant', valeur: (r) => r['v'], droite: true),
    ], lignes: [
      {'k': 'TOTAL HT', 'v': m(dec.ht)},
      if (personnel > 0) {'k': 'Prise en charge du personnel (gratuite, hors base)', 'v': '− ${m(personnel)}'},
      {'k': 'TOTAL TTC', 'v': m(impute)},
      {'k': 'NET À PAYER', 'v': m(dec.net)},
    ]),
    netAPayer: dec.net,
    enLettres: montantEnLettres(dec.net),
    codeDgi: codeMecef(graine),
    nim: f['numeroMecef'] != null && '${f['numeroMecef']}'.isNotEmpty
        ? '${f['numeroMecef']}'
        : 'en attente d’attribution',
    compteurs: compteurs(graine),
    mentionExoneration: p.tauxTva == 0 ? p.mentionExoneration : null,
    bandeau: bandeauDemoMecef(f),
  );
}

/// `IFU client` imprimé (E14, corrigé le 31/10/2026) : celui du CLIENT, porté par la pièce (`ifuClient`) ou par son dossier (`ifu`), et VIDE s'il est
/// inconnu. Jamais celui de la clinique : une pièce fiscale qui désigne le mauvais identifiant est un défaut réel.
///
/// UN PATIENT N'A PAS D'IFU (décision du 01/12/2026 : ni IFU ni AIB pour un patient, interne ou externe) : le dossier du patient n'est plus lu ; seule une pièce
/// qui porte elle-même un acheteur (`ifuClient`) en imprime un. [patient] reste accepté pour les appelants, il n'est plus consulté.
String ifuClientDe(Map<String, Object?> facture, [Map<String, Object?>? patient]) => '${facture['ifuClient'] ?? ''}';

// --- synchronisation --------------------------------------------------------------------------------------------------
List<(String, String)> get codesRejet => enumCodesRejet.paires;

/// La réponse du dispositif pour une facture : ce qu'il faut écrire dessus.
class ReponseDispositif {
  const ReponseDispositif(this.statutMecef, this.numeroMecef, this.codeRetour,
      this.dateTransmission);
  final String statutMecef;
  final String? numeroMecef;
  final String codeRetour;
  final String dateTransmission;
  Map<String, Object?> get patch => {
        'statutMecef': statutMecef,
        'numeroMecef': numeroMecef,
        'codeRetour': codeRetour,
        'dateTransmission': dateTransmission,
      };
}

/// « Synchroniser maintenant » : transmet UN LOT. Le tirage est graine par la taille du lot (`n * 7 + 13`) : 88 % acceptées, les autres refusées
/// avec un code de retour. [jour] : `YYYY-MM-DD`.
///
/// Depuis E2299 : chaque facture consomme TROIS tirages dans l'ordre (acceptation, numéro, code), le numéro étant tiré même pour une refusée ; un
/// numéro DÉJÀ PORTÉ ([numerosPortes], dans l'ordre du lot) n'est jamais réécrit, et un tirage déjà pris ([pris], augmenté au fil du lot) est
/// écarté en avançant d'un numéro : le numéro d'une pièce ne se reprend jamais.
List<ReponseDispositif> synchroniser(int enAttente, String jour,
    {List<String?>? numerosPortes, Set<String> pris = const {}}) {
  final rnd = tirage(enAttente * 7 + 13);
  final dejaPris = {...pris};
  return [
    for (var i = 0; i < enAttente; i++)
      () {
        final accepte = rnd() > 0.12;
        final tireN = _entre(rnd, 1000000, 9999999);
        final code = accepte
            ? 'OK-200'
            : codesRejet[(rnd() * codesRejet.length).floor() % codesRejet.length].$1;
        final porte = numerosPortes != null && i < numerosPortes.length
            ? numerosPortes[i]
            : null;
        String? numero;
        if (porte != null && porte.isNotEmpty) {
          numero = porte;
        } else if (accepte) {
          var n = tireN;
          while (dejaPris.contains('MECEF$n')) {
            n++;
          }
          numero = 'MECEF$n';
          dejaPris.add(numero);
        }
        return ReponseDispositif(
            accepte ? 'valide' : 'rejete', numero, code, jour);
      }()
  ];
}

/// « Transmettre » (une facture) et « Corriger et réémettre » : acceptation d'office, identifiant tiré de l'horloge (les graines `% 99999`
/// et `% 88888` de la maquette sont celles de l'appelant, qui connaît son horloge).
ReponseDispositif transmettreUne(int graine, String jour) => ReponseDispositif(
    'valide', numeroMecefSimule(graine), 'OK-200', jour);

// --- avoir MECeF -------------------------------------------------------------------------------------------------------
class RefusAvoirMecef implements Exception {
  const RefusAvoirMecef(this.motif);
  final String motif;
  @override
  String toString() => motif;
}

List<String> get motifsAvoirMecef => ListesReference.valeurs('listes.mecef.motifsAvoir');

/// Un avoir MECeF émis : l'avoir du moteur unique (fiche, contre-passation, cumul de la facture) et la fiche marquée `mecef: true`. UNE PIÈCE NON TRANSMISE NE SE DIT JAMAIS
/// « TRANSMISE » (Direction, 06/12/2026) : la fiche garde le statut que le moteur lui a donné (`en_attente` pour une facture normalisée) ; elle ne devient `valide` qu'avec le
/// code que l'appareil ou la DGI lui REND (transmission de la facture d'avoir par le poste). La maquette la disait `valide` d'office : écart corrigé.
class AvoirMecefEmis {
  const AvoirMecefEmis({required this.emission, required this.fiche});
  final AvoirEmis emission;
  final Map<String, Object?> fiche;
}

/// L'avoir MECeF : il APPELLE le moteur unique `emettreAvoir` (collection `avoirs`, origine `mecef`) ; la transmission au dispositif (simulation) en
/// est la SUITE. Le formulaire porte `factureId, date, montant, motif, observations`. Lève [RefusAvoirMecef] (un refus du moteur est repris, nommé).
AvoirMecefEmis avoirMecef({
  required Map<String, Object?>? facture,
  required Map<String, Object?> saisie,
  required List<Map<String, Object?>> avoirs,
  List<Map<String, Object?>> facturesMere = const [],
  String idAvoir = 'AVR-NOUVEAU',
  String jour = '',
  String utilisateur = '',
  String? horodatage,
  String compteCreance = '411000',
}) {
  bool vide(String k) => '${saisie[k] ?? ''}'.trim().isEmpty;
  if (['factureId', 'date', 'montant', 'motif'].any(vide)) {
    throw const RefusAvoirMecef('Le formulaire comporte des erreurs.');
  }
  final montant = nombreOuZero(saisie['montant']);
  if (!(montant > 0)) {
    throw const RefusAvoirMecef(
        'Le montant doit être strictement supérieur à 0 FCFA.');
  }
  if (facture == null) {
    throw const RefusAvoirMecef('Choisir la facture à rectifier.');
  }
  try {
    final e = emettreAvoir(
      facture: facture,
      idAvoir: idAvoir,
      lignes: [
        {
          'designation':
              'Rectification de la facture ${facture['numero']} : ${saisie['motif']}',
          'montant': montant,
        }
      ],
      motif: '${saisie['motif']}',
      observations: '${saisie['observations'] ?? ''}',
      // Un client libre n'a pas de crédit patient (RL-CL-09) : remboursement direct en caisse.
      remboursement: facture['clientLibre'] == true ? 'especes' : 'creance',
      origine: 'mecef',
      date: '${saisie['date']}',
      horodatage: horodatage,
      jour: jour.isEmpty ? '${saisie['date']}' : jour,
      utilisateur: utilisateur,
      facturesMere: facturesMere,
      avoirs: avoirs,
      compteCreance: compteCreance,
    );
    return AvoirMecefEmis(
        emission: e, fiche: {...e.avoir, 'mecef': true});
  } on RefusAvoir catch (r) {
    throw RefusAvoirMecef(r.motif);
  }
}

