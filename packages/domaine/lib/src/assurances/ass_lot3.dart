/// ASSURANCE ET PILOTAGE : « Accords préalables », « Extrait de compte assureur », « Statistiques des assurances » (lot 2 des écrans décidés par la Direction le
/// 08/12/2026 ; fiche : `docs/suivi/LOTS-ECRANS-2026-12-08.md`, RD-L2-09 à 11).
///
///  * Accords préalables : le registre des BONS DE PRISE EN CHARGE (`bonsPriseEnCharge`, [assColBons]) est LU, aucun second registre ; enregistrer et décider passent
///    par [assBonEnregistrer] et [assBonDecider]. S'y ajoutent l'échéance proche (délai réglé, proposition à valider par le Responsable Assurance), le renouvellement
///    (un NOUVEAU bon qui cite l'ancien ; l'ancien ne se réécrit pas) et la réponse jointe (référence de la pièce de la compagnie).
///  * Extrait de compte : [assExtraitCompte] et les lignes ouvertes (balance âgée) ; rien de neuf ici.
///  * Statistiques : une ligne par facture assurée (part de la compagnie), avec son relevé, ce qui en a été rejeté, le délai de règlement et ce qui reste échu ; les
///    indicateurs se calculent sur les lignes retenues, « non calculable » (null) quand rien ne les fonde — jamais zéro.
///
/// Fonctions PURES ; un refus se nomme (code, motif, geste). Aucun nom de compagnie n'est écrit ici.
library;

import '../caisse/axes_facture.dart' show LecteurFactures, ReferentielsFactures, cleAxeNonRenseigne, libelleAxeNonRenseigne;
import '../hospitalisation/hos_passerelles.dart' show RefusHosMat;
import 'ass_facture_compagnie.dart' show assEstBrouillonMere;
import 'ass_recouvrement.dart' show assRejetsDe;
import 'ass_regles.dart' show assReglementsDe;
import 'ass_suivi.dart' show assStatutBon, assTrancheNonEchu;

typedef FicheAss3 = Map<String, Object?>;

String _t(Object? v) => '${v ?? ''}'.trim();
bool _archive(FicheAss3 f) => f['statut'] == 'archive' || f['archive'] == true;
double _n(Object? v) => v is num ? v.toDouble() : (double.tryParse(_t(v).replaceAll(',', '.').replaceAll(' ', '')) ?? 0);
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

int? _jours(String de, String a) {
  final x = DateTime.tryParse(de), y = DateTime.tryParse(a);
  return x == null || y == null ? null : y.difference(x).inDays;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// PARAMÈTRES
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String cleApEcheanceProcheJours = 'assurances.accordEcheanceProcheJours';

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 1. ACCORDS PRÉALABLES
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// L'échéance d'un accord est-elle PROCHE au [jour] : accord validé (ou facturé) dont la fin de validité tombe dans les [delaiJours] à venir (bornes incluses).
bool apEcheanceProche(FicheAss3 bon, Iterable<FicheAss3> factures, {required String jour, required int delaiJours}) {
  final s = assStatutBon(bon, factures);
  if (s != 'validee' && s != 'facturee') return false;
  final au = _jour(bon['validiteAu']);
  if (au.isEmpty) return false;
  final j = _jours(jour, au);
  return j != null && j >= 0 && j <= delaiJours;
}

/// L'accord est-il ÉCHU au [jour] (fin de validité passée) ?
bool apEchu(FicheAss3 bon, {required String jour}) {
  final au = _jour(bon['validiteAu']);
  return au.isNotEmpty && au.compareTo(jour) < 0;
}

/// Le refus de RENOUVELER, ou `null` : l'accord a été accordé (validé ou facturé) et n'a pas déjà été renouvelé ([bons] : le registre).
RefusHosMat? apRefusRenouveler(FicheAss3 bon, Iterable<FicheAss3> factures, Iterable<FicheAss3> bons) {
  final s = assStatutBon(bon, factures);
  if (s != 'validee' && s != 'facturee') {
    return const RefusHosMat('ACCORD_NON_ACCORDE', 'Seul un accord obtenu se renouvelle.', 'Enregistrer une nouvelle demande si l’accord a été refusé ou attend encore.');
  }
  if (bons.any((b) => !_archive(b) && _t(b['renouvelleDe']) == _t(bon['id']))) {
    return const RefusHosMat('ACCORD_DEJA_RENOUVELE', 'Cet accord a déjà une demande de renouvellement.', 'Suivre la nouvelle demande.');
  }
  return null;
}

/// La SAISIE PROPOSÉE d'un renouvellement : même compagnie, même patient, même objet ; le nouveau numéro et la nouvelle validité se saisissent (rien n'est inventé).
FicheAss3 apSaisieRenouvellement(FicheAss3 bon) => {
      'assureur': bon['assureur'],
      if (_t(bon['assureurNom']).isNotEmpty) 'assureurNom': bon['assureurNom'],
      'patientId': bon['patientId'],
      'patient': bon['patient'],
      'patientCode': bon['patientCode'],
      'objet': bon['objet'],
      'renouvelleDe': bon['id'],
    };

/// Le refus de JOINDRE LA RÉPONSE de la compagnie, ou `null` : la référence de la pièce est écrite.
RefusHosMat? apRefusJoindre(String reference) =>
    reference.trim().isEmpty ? const RefusHosMat('ACCORD_REPONSE_REFERENCE', 'La réponse de la compagnie n’est pas référencée.', 'Écrire la référence du courrier ou du scan classé.') : null;

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 2. STATISTIQUES DES ASSURANCES
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// LES LIGNES DES STATISTIQUES : une par facture assurée (part de la compagnie positive, non archivée, hors pro-forma) — `date`, `numero`, `compagnie` (code ou nom de la
/// facture), `services` et `service` (le SERVICE DE SOINS de ses lignes, et non la nature de la pièce : écart relevé par les manuels, 09/12/2026 ; lu par
/// [servicesDe], d'ordinaire `LecteurFactures.servicesDeFacture` sur les référentiels de la clinique, à défaut ce que les lignes portent ; un service qui ne se
/// déduit pas vaut [cleAxeNonRenseigne], dit « Non renseigné »), `partAssurance`, `releve` (« oui » si un relevé validé la réclame), `rejete` (montant rejeté sur
/// ses lignes), `delaiJours` (du dépôt du relevé, à défaut son émission, au premier règlement ; null sans règlement), `echu` (ce qui en reste ouvert et échu,
/// d'après [ouvertes]).
List<FicheAss3> assStatsLignes(
    {required Iterable<FicheAss3> factures, required Iterable<FicheAss3> meres, Iterable<FicheAss3> ouvertes = const [], List<String> Function(FicheAss3 facture)? servicesDe}) {
  final lireServices = servicesDe ?? LecteurFactures(const ReferentielsFactures()).servicesDeFacture;
  final releveDe = <String, FicheAss3>{};
  final rejeteDe = <String, double>{};
  for (final m in meres) {
    if (_archive(m) || assEstBrouillonMere(m)) continue;
    for (final n in (m['piecesFilles'] as List? ?? const [])) {
      releveDe['$n'] = m;
    }
    for (final r in assRejetsDe(m)) {
      final k = _t(r['factureNumero']);
      if (k.isNotEmpty) rejeteDe[k] = (rejeteDe[k] ?? 0) + _n(r['rejete']);
    }
  }
  final echuDe = <String, double>{};
  for (final o in ouvertes) {
    if (_t(o['tranche']) == assTrancheNonEchu) continue;
    final k = _t(o['factureNumero']);
    if (k.isNotEmpty) echuDe[k] = (echuDe[k] ?? 0) + _n(o['montant']);
  }
  return [
    for (final f in factures)
      if (!_archive(f) && f['proforma'] != true && _n(f['partAssurance']) > 0)
        () {
          final no = _t(f['numero']);
          final m = releveDe[no];
          int? delai;
          if (m != null) {
            final regs = [for (final r in assReglementsDe(m)) _jour(r['date'])]..removeWhere((x) => x.isEmpty);
            regs.sort();
            final base = _jour(m['deposeeLe']).isNotEmpty ? _jour(m['deposeeLe']) : _jour(m['dateEmission']);
            if (regs.isNotEmpty && base.isNotEmpty) delai = _jours(base, regs.first);
          }
          final services = lireServices(f);
          return <String, Object?>{
            'id': f['id'],
            'date': _jour(f['date']),
            'numero': no,
            'compagnie': _t(f['assureur']),
            'services': services,
            'service': [for (final s in services) s == cleAxeNonRenseigne ? libelleAxeNonRenseigne : s].join(', '),
            'partAssurance': _n(f['partAssurance']),
            'releve': m == null ? 'non' : 'oui',
            'releveNumero': m?['numero'],
            'rejete': rejeteDe[no] ?? 0.0,
            'delaiJours': delai,
            'echu': echuDe[no] ?? 0.0,
          };
        }()
  ];
}

/// LES INDICATEURS sur les lignes retenues : CA tiers payant ; taux de rejet (rejeté ÷ part réclamée sur les relevés, null sans relevé) ; délai moyen de règlement
/// (null sans règlement) ; créances échues.
({double ca, double? tauxRejet, double? delaiMoyen, double echues}) assStatsKpis(Iterable<FicheAss3> lignes) {
  var ca = 0.0, reclame = 0.0, rejete = 0.0, echu = 0.0;
  final delais = <int>[];
  for (final l in lignes) {
    ca += _n(l['partAssurance']);
    if (l['releve'] == 'oui') {
      reclame += _n(l['partAssurance']);
      rejete += _n(l['rejete']);
    }
    if (l['delaiJours'] is int) delais.add(l['delaiJours'] as int);
    echu += _n(l['echu']);
  }
  return (
    ca: ca,
    tauxRejet: reclame > 0 ? rejete / reclame * 100 : null,
    delaiMoyen: delais.isEmpty ? null : delais.reduce((a, b) => a + b) / delais.length,
    echues: echu,
  );
}
