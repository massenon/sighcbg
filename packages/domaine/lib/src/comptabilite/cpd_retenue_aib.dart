/// LA RETENUE D'AIB SUR UNE FACTURE FOURNISSEUR (M7 → M12) : ce que la clinique retient à la source et doit reverser à l'État.
///
/// Le taux ne s'écrit nulle part ici : il vient du barème daté par situation de l'acheteur (`cpd_bareme_aib.dart`), à la date de la facture : la catégorie
/// de la retenue EST une situation (le fournisseur a un IFU actif, n'en a pas, ou la facture est une prestation retenue par le payeur). Seule une version ARRÊTÉE s'applique ;
/// sans version arrêtée en vigueur, la retenue est REFUSÉE en disant pourquoi — jamais un taux « commode ». La retenue ne réécrit pas la pièce : elle
/// s'ajoute (la facture PORTE sa retenue) et se constate par UNE pièce comptable plate, en brouillon, contrôlée équilibrée (RG-10) :
/// débit du compte fournisseur (la dette envers le fournisseur diminue), crédit du compte d'AIB retenu (la dette envers l'État naît). LES COMPTES ne sont pas
/// écrits ici : ils se lisent aux Paramètres (`cpaComptesALaDate`, rubrique `comptes`), à la date de la pièce — la graine du code ([CpdComptesAib.graine]) ne sert
/// qu'à semer la collection et de repli quand elle est vide ; une pièce déjà passée garde ses comptes d'origine.
///
/// Le reversement se fait le 10 du mois suivant, reporté au jour ouvrable suivant s'il tombe un samedi ou un dimanche — jamais avancé.
library;

import 'cpc_echeances.dart';
import 'cpd_bareme_aib.dart';
import 'cpd_parametres_aib.dart';
import 'aib_taux.dart';
import '../referentiels/versions_datees.dart';

/// Le compte fournisseur de la GRAINE (débité par la retenue) : la valeur d'amorçage de la rubrique `comptes`, jamais lue par un moteur du poste.
const String cpdCompteFournisseurRetenue = cpaCompteFournisseurGraine;

/// Le jour du mois suivant où l'AIB retenu se reverse.
const int cpdJourReversementAib = 10;

class RefusRetenueAib implements Exception {
  const RefusRetenueAib(this.motif);
  final String motif;
  @override
  String toString() => motif;
}

/// Le résultat du calcul : la situation, le taux appliqué, la base, le montant (au franc) et le motif du taux.
class CpdRetenueAib {
  const CpdRetenueAib(
      {required this.situation,
      required this.taux,
      required this.base,
      required this.montant,
      required this.motif,
      required this.dateEffet,
      this.versionId,
      this.baseSource,
      this.baseMotif,
      this.bareme});
  final String situation;
  final num taux;
  final num base;
  final int montant;
  final String motif;
  final String dateEffet;

  /// La version du barème sous laquelle la retenue a été calculée : une correction ultérieure du barème ne la réécrit pas.
  final String? versionId;

  /// D'où vient la base (`ht` ou `facture`, voir `cpaBaseRetenue`) et la phrase qui le dit (repli sur le montant facturé compris) : la pièce PORTE la base
  /// qui a servi, une validation ultérieure des Paramètres ne la réécrit pas.
  final String? baseSource;
  final String? baseMotif;

  /// Le BARÈME choisi par le comptable (`cpdBaremesAib`, compléments du 16/11/2026) : la pièce le porte avec le taux appliqué ; `null` pour une retenue antérieure.
  final String? bareme;

  Map<String, Object?> versFiche() => {
        if (bareme != null) 'bareme': bareme,
        if (bareme != null) 'baremeLibelle': cpdLibelleBareme(bareme),
        'situation': situation,
        'taux': taux,
        'base': base,
        'montant': montant,
        'motif': motif,
        'dateEffet': dateEffet,
        if (versionId != null) 'versionId': versionId,
        if (baseSource != null) 'baseSource': baseSource,
        if (baseMotif != null) 'baseMotif': baseMotif,
      };
}

/// Calcule la retenue sur [base] pour la situation [situation] à [date]. Refuse (nommément) : base nulle ou négative, aucun taux arrêté en vigueur.
CpdRetenueAib cpdCalculerRetenueAib(Iterable<CpdFiche> bareme, String situation, num base, DateTime date,
    {Iterable<CpdFiche>? situations, String? baseSource, String? baseMotif, String? baremeChoisi}) {
  if (base <= 0) throw const RefusRetenueAib('La base de la retenue doit être positive.');
  // Le barème CHOISI (compléments du 16/11/2026) : OBLIGATOIRE dès que les situations sont connues (le poste les fournit toujours) — aucun défaut silencieux : ni l'IFU du fournisseur
  // ni le barème « le plus probable » ne tiennent lieu de choix du comptable. Sans les situations (calcul de taux seul, sans pièce), le choix n'est pas contrôlé ici.
  if (situations != null) {
    final refus = cpdRefusChoixBareme(baremeChoisi, situation, situations);
    if (refus != null) throw RefusRetenueAib(refus);
  }
  final r = cpdTauxAibALaDate(bareme, situation, date, situations: situations);
  final t = r.taux;
  if (t == null || r.version == null) throw RefusRetenueAib('Retenue impossible pour « $situation » : ${r.motif}');
  return CpdRetenueAib(
      situation: situation,
      versionId: r.version!['id'] == null ? null : '${r.version!['id']}',
      taux: t,
      base: base,
      montant: cpdMontantAib(base, t),
      motif: r.motif,
      baseSource: baseSource,
      baseMotif: baseMotif,
      bareme: baremeChoisi,
      dateEffet: isoJour(r.version!['dateEffet'] ?? date));
}

/// LA RETENUE AU TAUX SAISI (décision du 01/12/2026) : plus de barème ni de situation ; l'agent saisit le taux (proposé d'office : le taux général des prestations de service,
/// `aib.tauxPrestations`), décimal permis. Refus nommés : taux illisible ou hors de 0 à 100, taux nul (une retenue nulle ne se constate pas), base nulle ou négative.
CpdRetenueAib cpdRetenueAibAuTauxSaisi({required Object? taux, required num base, required DateTime date, String? baseSource, String? baseMotif}) {
  if (base <= 0) throw const RefusRetenueAib('La base de la retenue doit être positive.');
  final refus = aibControlerTaux(taux);
  if (refus != null) throw RefusRetenueAib(refus);
  final t = aibLireTaux(taux)!;
  if (t == 0) throw const RefusRetenueAib('AIB_TAUX_NUL : un taux de 0 % ne retient rien — saisir le taux de l’AIB de cette prestation.');
  return CpdRetenueAib(
      situation: 'prestation_service',
      taux: t,
      base: base,
      montant: aibMontant(base, t),
      motif: 'Taux saisi à l’opération : ${aibLibelleTaux(t)}.',
      baseSource: baseSource,
      baseMotif: baseMotif,
      dateEffet: isoJour(date));
}

/// La date de reversement : le 10 du mois suivant la retenue, reporté au jour ouvrable suivant.
DateTime cpdEcheanceReversementAib(DateTime retenue) =>
    cpcJourOuvrableSuivant(DateTime(retenue.year, retenue.month + 1, cpdJourReversementAib));

/// Les deux lignes plates de la pièce de retenue (brouillon). L'équilibre est CONSTRUIT puis contrôlé (RG-10) : refus nommé sinon.
List<Map<String, Object?>> cpdEcrituresRetenueAib({
  required CpdRetenueAib retenue,
  required String numero,
  required String date,
  required String reference,
  required String fournisseur,
  required String pieceId,
  CpdComptesAib comptes = CpdComptesAib.graine,
}) {
  if (retenue.montant <= 0) throw const RefusRetenueAib('Une retenue nulle ne se constate pas.');
  final libelle = 'Retenue AIB ${retenue.taux} % — facture $reference — $fournisseur';
  final base = <String, Object?>{
    'numero': numero,
    'date': date,
    'journal': 'ACH',
    'journalLibelle': 'Journal des achats',
    'libelle': libelle,
    'pieceId': pieceId,
    'pieceNumero': reference,
    'origine': 'Automatique — Retenue AIB',
    'statut': 'brouillon',
  };
  final lignes = [
    {...base, 'compte': comptes.fournisseur, 'compteLibelle': 'Fournisseurs', 'debit': retenue.montant, 'credit': 0},
    {...base, 'compte': comptes.retenu, 'compteLibelle': 'AIB retenu à reverser à l\'État', 'debit': 0, 'credit': retenue.montant},
  ];
  final d = lignes.fold<num>(0, (s, l) => s + (l['debit'] as num));
  final c = lignes.fold<num>(0, (s, l) => s + (l['credit'] as num));
  if (d != c) throw RefusRetenueAib('Écriture déséquilibrée (débit $d ≠ crédit $c) : retenue refusée.');
  return lignes;
}

/// Le contrôle AVANT retenue : une facture ne porte qu'UNE retenue ; une facture archivée n'en reçoit pas.
String? cpdControlerRetenueFacture(Map<String, Object?> facture) {
  if ('${facture['statut'] ?? 'actif'}' != 'actif') return 'Une facture archivée ne reçoit pas de retenue.';
  if (facture['retenueAib'] is Map) return 'Cette facture porte déjà une retenue d\'AIB : la corriger se fait par une nouvelle pièce, jamais en la réécrivant.';
  return null;
}

/// Le registre des retenues : une ligne par facture retenue, avec la date de reversement, et les totaux par mois de retenue.
class CpdRegistreRetenues {
  const CpdRegistreRetenues({required this.lignes, required this.parMois, required this.total});
  final List<Map<String, Object?>> lignes;
  final Map<String, int> parMois;
  final int total;
}

CpdRegistreRetenues cpdRegistreRetenuesAib(Iterable<Map<String, Object?>> factures) {
  final lignes = <Map<String, Object?>>[];
  final parMois = <String, int>{};
  var total = 0;
  for (final f in factures) {
    if ('${f['statut'] ?? 'actif'}' != 'actif') continue;
    final r = f['retenueAib'];
    if (r is! Map) continue;
    final date = DateTime.tryParse('${r['date'] ?? f['date'] ?? ''}');
    final m = (r['montant'] as num?)?.round() ?? 0;
    final mois = date == null ? '—' : isoJour(date).substring(0, 7);
    parMois[mois] = (parMois[mois] ?? 0) + m;
    total += m;
    lignes.add({
      'reference': f['reference'],
      'fournisseur': f['fournisseurNom'],
      'date': date == null ? null : isoJour(date),
      'situation': r['situation'] ?? r['code'],
      'taux': r['taux'],
      'base': r['base'],
      'montant': m,
      'reversement': date == null ? null : isoJour(cpdEcheanceReversementAib(date)),
    });
  }
  lignes.sort((a, b) => '${b['date']}'.compareTo('${a['date']}'));
  return CpdRegistreRetenues(lignes: lignes, parMois: parMois, total: total);
}
