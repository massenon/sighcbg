// LES PRIX DE DÉPART POSÉS ET VALIDÉS PAR LA DIRECTION LE 03/12/2026 (décision du décideur, qui lève pour ces prix la règle « ne rien inventer » de l'étape précédente).
//
// L'étape `sans_prix` a retiré tous les prix du jeu. Le décideur fournit lui-même, pour les lignes que le catalogue disait « sans prix en vigueur » (les trois journées d'hospitalisation, les
// analyses de laboratoire, les examens d'imagerie, les consultations, les actes, la gynéco-obstétrique, les AMI et les certificats ; AUCUN médicament : un médicament se facture au prix d'achat), des tarifs de départ plausibles, VALIDÉS et MODIFIABLES ensuite :
// chaque ligne reçoit une version 1 `valide`, décidée par la Direction, prix assuré = prix non assuré, et son motif le dit en toutes lettres. Une version ne se réécrit jamais : la clinique
// change un prix en AJOUTANT une version datée (« Tarifs et prix »).
//
// Les montants sont de la graine du jeu (des FCFA saisis ici, jamais lus du code de l'application) ; l'inventaire des valeurs en dur ne regarde pas ce dossier.
import 'contexte.dart';

const String jourDepart = '2026-12-03';
const String motifDepart = 'Prix de départ posé et validé par la Direction le 03/12/2026, modifiable (prix du jeu livré)';

/// Code de la prestation de prix → prix de départ en FCFA (prix assuré = prix non assuré).
const Map<String, int> prixDepart = {
  // Journée d'hospitalisation, par type de chambre.
  'HO01': 10000, // Standard
  'HO02': 20000, // VIP
  'HO03': 30000, // VVIP
  // Analyses de laboratoire (L01 à L48, la bandelette urinaire du dépistage et le Widal de la grille).
  'L01': 2500, 'L02': 3500, 'L03': 2000, 'L04': 3000, 'L05': 1000, 'L06': 2500, 'L07': 2500, 'L08': 3000, 'L09': 2000, 'L10': 3500,
  'L11': 10000, 'L12': 4000, 'L13': 7000, 'L14': 1500, 'L15': 1000, 'L16': 1500, 'L17': 2000, 'L18': 1000, 'L19': 3000, 'L20': 4000,
  'L21': 2000, 'L22': 7500, 'L23': 3000, 'L24': 3500, 'L25': 4500, 'L26': 4500, 'L27': 9000, 'L28': 2000, 'L29': 11000, 'L30': 11000,
  'L31': 2500, 'L32': 7000, 'L33': 9000, 'L34': 10000, 'L35': 12000, 'L36': 1500, 'L37': 4500, 'L38': 2000, 'L39': 4500, 'L40': 2500,
  'L41': 2500, 'L42': 2500, 'L43': 3000, 'L44': 2500, 'L45': 1500, 'L46': 2500, 'L47': 1500, 'L48': 2000,
  'MA18': 1000, 'LAB-SDW': 2500,
  // Imagerie : électrocardiogramme, MAPA, échographies.
  'MG03': 6000, 'MG04': 25000, 'IM01': 10000, 'IM02': 10000, 'IM03': 12000, 'IM04': 15000, 'IM05': 12000,
  // Imagerie : radiographies, mammographies, scanners, IRM.
  'IMG-RX-THO': 12000, 'IMG-RX-BAS': 15000, 'IMG-RX-RAC': 18000, 'IMG-RX-MEM': 12000, 'IMG-RX-CRA': 15000, 'IMG-RX-ASP': 12000,
  'IMG-MAM-DEP': 30000, 'IMG-MAM-DIA': 35000,
  'IMG-TDM-CER': 80000, 'IMG-TDM-THO': 90000, 'IMG-TDM-ABP': 110000, 'IMG-TDM-RAC': 90000,
  'IMG-IRM-CER': 150000, 'IMG-IRM-RAC': 150000, 'IMG-IRM-GEN': 140000, 'IMG-IRM-PEL': 160000,
  // Consultations (grille de départ : généraliste, spécialiste, prénatale, médecine du travail, domicile).
  'MG01': 3000, 'CH01': 5000, 'MA01': 3000, 'MT01': 10000, 'MT02': 8000, 'MT03': 5000, 'CONS-DOM-GEN': 10000, 'CONS-DOM-SPE': 15000, 'CONS-SPE-SRV': 7000,
  // Actes courants, petite chirurgie, actes techniques, soins et observation, maternité (acte).
  'MG02': 10000, 'MG05': 15000, 'MG06': 5000, 'CH02': 15000, 'CH03': 60000, 'CH04': 3000, 'CH05': 25000, 'CH07': 40000, 'CH08': 20000, 'CH09': 15000,
  'CH10': 10000, 'CH11': 15000, 'CH12': 15000, 'MA02': 60000, 'MA03': 8000, 'MA11': 25000, 'MA12': 30000, 'MA14': 8000, 'MA16': 10000, 'MA17': 5000,
  'IM06': 10000, 'SO03': 1000, 'SO04': 1000, 'SO05': 3000, 'SO06': 4000, 'SO07': 4000, 'SO10': 20000, 'SO11': 10000, 'SO12': 5000, 'SO14': 10000,
  'SO15': 5000, 'SO16': 10000, 'SO18': 3000, 'SO19': 15000, 'SO20': 5000, 'SO22': 10000, 'SO23': 1500, 'SO24': 1500, 'SO25': 5000, 'SO26': 10000,
  'SO27': 5000, 'GY-SAA': 30000, 'MT05': 5000,
  // Gynécologie-obstétrique.
  'CH06': 15000, 'MA04': 3000, 'MA05': 5000, 'MA06': 5000, 'MA07': 3000, 'MA08': 5000, 'MA09': 3000, 'MA10': 25000, 'MA13': 15000, 'MA15': 5000,
  'ACCDC': 200000, 'ACCDL': 100000, 'ACCDM': 80000, 'ACCD': 80000, 'ACCE': 50000, 'ACCS1': 15000, 'ACCS2': 25000, 'BARI': 15000, 'DECG': 10000, 'DECP': 5000,
  'DEG': 15000, 'DEM': 10000, 'DEP': 5000, 'EPG': 10000, 'EPM': 7500, 'EPP': 5000, 'EXAS': 3000, 'EXPU': 10000, 'PCGJ': 3000, 'POSJ': 2000, 'RETJ': 2000,
  // Actes médicaux infirmiers (AMI).
  'SO01': 1000, 'SO02': 1500, 'SO08': 3000, 'SO09': 1500, 'SO13': 2500, 'SO17': 3000, 'SO21': 5000, 'ABCG': 5000, 'ABCM': 3500, 'ABCP': 2500,
  'ABCTP': 1500, 'DEPM': 1000, 'EXTN': 3000, 'INFG': 5000, 'INFM': 3500, 'INFP': 2500, 'LAVO': 1500, 'OXY1-3': 2000, 'OXY4-6': 3000, 'OXY7-12': 4000,
  'OXY13-24': 5000, 'PANG': 3000, 'PANM': 2000, 'PANP': 1000, 'PANTG': 4000, 'PANTP': 500, 'PONA': 5000, 'PONG': 5000, 'PONLA': 5000, 'PONLE': 5000,
  'PONS': 2000, 'POSC': 2500, 'PSP': 1000, 'POT': 3000, 'PSE': 1500, 'SDI': 1500, 'SIM': 500, 'SC': 500, 'SNG': 3000, 'SV': 3000,
  // Certificats (même prix que le reste de la famille).
  'MT04': 5000, 'CERT-DPS': 5000, 'CERT-ATG': 5000, 'CERT-DEC': 5000, 'CERT-CBV': 5000, 'CERT-VC': 5000, 'CERT-APT': 5000,
};

void generer(Contexte ctx) {
  final codes = {for (final p in ctx.collection('tarifs').toutes) '${p['code']}'};
  final versions = <Map<String, Object?>>[];
  for (final e in prixDepart.entries) {
    // Une prestation absente du référentiel n'est pas inventée : la table ne sert que des lignes qui existent.
    if (!codes.contains(e.key)) throw StateError('prix_depart : la prestation « ${e.key} » n\'existe pas dans le référentiel du jeu');
    versions.add({
      'id': '${e.key}@$jourDepart@1',
      'code': e.key,
      'version': 1,
      'prixNonAssure': e.value,
      'prixAssure': e.value,
      'etatAssure': 'montant',
      'origine': 'proposition',
      'statut': 'valide',
      'dateEffet': jourDepart,
      'motif': motifDepart,
      'decidePar': 'Direction',
      'decideLe': jourDepart,
      'roleDecision': 'direction',
    });
  }
  ctx.remplacer('versionsTarif', versions);
  ctx.note('prix_depart : ${versions.length} prix de départ posés et validés par la Direction le 03/12/2026 (3 journées d\'hospitalisation, analyses, imagerie, consultations, actes, gynéco-obstétrique, AMI, certificats), modifiables ; aucun médicament');
}
