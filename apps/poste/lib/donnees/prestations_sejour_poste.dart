import 'package:sigh_domaine/sigh_domaine.dart';

import 'magasin.dart';
import 'tarifs_poste.dart';

/// LES PRESTATIONS D'UN SÉJOUR au poste (Direction, 02/12/2026) : la colle entre les enregistrements du séjour (soins, administrations, examens, dispensations, visites, bloc, maternité) et la
/// règle PURE du domaine (`hos_prestations_sejour.dart`). Ce fichier LIT les collections et les range en prestations candidates ; il ne décide de rien (les refus, le regroupement, les exclusions
/// « déjà réglé » sont au domaine) et ne porte AUCUN prix : le résolveur passe par le moteur de prix unique ([TarifsPoste]).
///
/// Chaque enregistrement porte (facultativement, rétro-compatible) son `admissionId` et le code de sa prestation tarifée (`codePrestation`). Absent : la ligne est signalée « sans prix » avec
/// son refus nommé, jamais à zéro. Quand une ligne passe sur une facture, l'enregistrement est marqué (`factureId`) pour ne jamais être refacturé ; une pièce archivée libère la ligne (RG-14).
///
/// L'identité d'une source est `{collection, id}` ; un enregistrement qui porte plusieurs prestations (intervention : acte, anesthésie, consommables) marque la pièce dans un champ distinct
/// par prestation : l'`id` s'écrit alors `ID#champ` (le champ qui reçoit le `factureId`).
class PrestationsSejourPoste {
  const PrestationsSejourPoste._();

  static const _produit = 'produit:';

  /// Le résolveur de prix : le MOTEUR UNIQUE ([TarifsPoste]), au jour de la consommation. Un code inconnu rend `null` ; un prix absent rend un montant `null` (jamais un zéro).
  static HosResolveurPrix resolveur(Magasin m, DateTime aujourdhui) => (code, date) {
        if (code.startsWith(_produit)) {
          final prod = m.collection('produits').parId(code.substring(_produit.length));
          if (prod == null) return null;
          final p = TarifsPoste.prixProduit(m, prod, aujourdhui: aujourdhui, date: date);
          return (montant: p.absent ? null : p.vente, libelle: '${prod['designation'] ?? prod['code'] ?? ''}', secteur: null);
        }
        final h = TarifsPoste.lire(m);
        final p = h.parCode[code] ?? h.parActe[code] ?? h.parGrille[code] ?? h.parAnalyse[code];
        if (p == null) return null;
        final r = TarifsPoste.prix(m, p['code'], date, false, aujourdhui: aujourdhui);
        return (montant: r.montant, libelle: r.libelle, secteur: p['secteur'] as String?);
      };

  /// Pour chaque demande (analyse, imagerie), la pièce ACTIVE qui la porte par ses lignes (`demandeId`, `demandeImagerieId`) : le modèle « caisse d'abord » lie la demande à sa facture
  /// par la LIGNE. Une pièce active l'emporte sur une pièce archivée.
  static Map<String, String> _piecesDesDemandes(Iterable<Map<String, Object?>> factures) {
    final out = <String, String>{};
    final vus = <String, bool>{};
    for (final f in factures) {
      final archive = f['statut'] == 'archive' || f['archive'] == true;
      for (final l in ((f['lignes'] as List?) ?? const [])) {
        if (l is! Map) continue;
        for (final k in const ['demandeId', 'demandeImagerieId']) {
          final id = '${l[k] ?? ''}';
          if (id.isEmpty) continue;
          if (out.containsKey(id) && vus[id] == false) continue; // déjà portée par une pièce active
          out[id] = '${f['id']}';
          vus[id] = archive;
        }
      }
    }
    return out;
  }

  static Map<String, Object?> _base(String collection, Map<String, Object?> r, String service, {String champ = 'factureId'}) => {
        'collection': collection,
        'id': champ == 'factureId' ? '${r['id']}' : '${r['id']}#$champ',
        'service': service,
        'admissionId': r['admissionId'],
        'patientId': r['patientId'],
        'factureId': r[champ],
      };

  /// TOUTES les prestations candidates du magasin (le domaine filtre par séjour ou par patient). Lecture seule. Le FORFAIT d'accouchement ne se facture qu'une fois
  /// (Direction, 07/12/2026, INT-MAT-02) : la césarienne liée à une intervention du bloc porte le forfait césarienne, l'acte de l'intervention est écarté ; un forfait saisi
  /// en acte associé est écarté (`hosSansDoubleForfait`). [ecartees] reçoit, s'il est donné, ce qui a été écarté et pourquoi.
  static List<Map<String, Object?>> candidats(Magasin m, {DateTime? aujourdhui, List<HosPrestationDoublon>? ecartees}) {
    final r = hosSansDoubleForfait(_candidatsBruts(m, aujourdhui: aujourdhui));
    ecartees?.addAll(r.ecartees);
    return r.retenues;
  }

  static List<Map<String, Object?>> _candidatsBruts(Magasin m, {DateTime? aujourdhui}) {
    final out = <Map<String, Object?>>[];
    final factures = m.collection('factures').toutes;
    final pieceDemande = _piecesDesDemandes(factures);
    final actes = TarifsPoste.actes(m, aujourdhui: aujourdhui ?? m.horloge());

    // Soins : réalisés seulement (un soin planifié n'est pas encore consommé).
    for (final r in m.collection('soins').actives) {
      out.add({
        ..._base('soins', r, 'soin'),
        'code': r['codePrestation'],
        'designation': '${r['acte'] ?? ''}',
        'quantite': r['quantiteFacturee'],
        'date': r['date'],
        'realisee': r['etat'] == 'realise',
      });
    }

    // Administrations : l'admission et le code viennent de l'administration, à défaut de la prescription (ancienne forme). Une prescription réglée à la caisse est « déjà réglée ».
    final prescriptions = m.collection('prescriptions');
    for (final a in m.collection('administrations').actives) {
      final pres = prescriptions.parId(a['prescriptionId']);
      String? code = '${a['codePrestation'] ?? ''}'.isEmpty ? null : '${a['codePrestation']}';
      if (code == null && pres != null) {
        final lignes = (pres['lignes'] as List?) ?? const [];
        final i = a['ligneIndex'];
        if (i is int && i >= 0 && i < lignes.length && lignes[i] is Map) code = '${(lignes[i] as Map)['acteCode'] ?? ''}'.isEmpty ? null : '${(lignes[i] as Map)['acteCode']}';
      }
      out.add({
        ..._base('administrations', a, 'administration'),
        'admissionId': a['admissionId'] ?? pres?['admissionId'],
        'code': code,
        'designation': '${a['libelle'] ?? ''}',
        'date': a['dateHeure'],
        'reglee': pres?['statutPaiement'] == 'payee',
      });
    }

    // Examens de laboratoire et d'imagerie : la pièce vient de la demande, sinon de la ligne de pièce qui la désigne.
    for (final d in m.collection('demandesAnalyses').actives) {
      out.add({
        ..._base('demandesAnalyses', d, 'examen'),
        'factureId': d['factureId'] ?? pieceDemande['${d['id']}'],
        'code': d['analyseCode'],
        'designation': '${d['analyse'] ?? ''}',
        'date': d['dateHeure'],
        'reglee': d['bloqueParPaiement'] == false && d['statutPaiement'] == 'soldee',
      });
    }
    for (final d in m.collection('demandesImagerie').actives) {
      out.add({
        ..._base('demandesImagerie', d, 'examen'),
        'factureId': d['factureId'] ?? pieceDemande['${d['id']}'],
        'code': d['examenCode'],
        'designation': '${d['examen'] ?? ''}',
        'date': d['dateHeure'],
        'reglee': d['bloqueParPaiement'] == false && d['statutPaiement'] == 'soldee',
      });
    }

    // Médicaments dispensés : une ligne par produit délivré ; l'ordonnance réglée à la caisse (sa pièce) la rend « déjà réglée ». Le produit se tarife par le moteur de prix des produits.
    final ordonnances = m.collection('ordonnances');
    for (final d in m.collection('dispensations').actives) {
      final ord = ordonnances.parId(d['ordonnanceId']);
      final piece = ord == null ? null : factureDeLOrdonnance(ord, factures);
      for (final (i, l) in ((d['lignes'] as List?) ?? const []).indexed) {
        if (l is! Map) continue;
        out.add({
          'collection': 'dispensations',
          'id': '${d['id']}',
          'service': 'medicament',
          'admissionId': d['admissionId'] ?? ord?['admissionId'],
          'patientId': d['patientId'],
          'factureId': d['factureId'] ?? piece?['id'],
          'code': '${l['produitId'] ?? ''}'.isEmpty ? null : '$_produit${l['produitId']}',
          'designation': '${l['produit'] ?? ''}',
          'quantite': l['quantite'],
          'date': d['date'],
          'nature': 'medicament',
          'ligne': i,
        });
      }
    }

    // Visites du personnel traitant (les visites de la famille ne se facturent pas) et consultations rattachées au séjour.
    for (final v in m.collection('visitesHospi').actives) {
      if (v['type'] != 'Personnel traitant') continue;
      out.add({..._base('visitesHospi', v, 'visite'), 'code': v['codePrestation'], 'designation': 'Visite — ${v['visiteur'] ?? ''}', 'date': v['date']});
    }
    // Une consultation rattachée au séjour reste une « visite » ; une consultation SANS admission est l'acte de la consultation seule ou des urgences (service « consultation »), reprise
    // seulement une fois TERMINÉE, au code de son tarif (`tarifCode`, posé par « Consultations » : le type de consultation choisi). Sans code : ligne sans code, refus nommé.
    for (final c in m.collection('consultations').actives) {
      final sejour = '${c['admissionId'] ?? ''}'.isNotEmpty;
      final code = c['codePrestation'] ?? c['acteCode'] ?? (sejour ? null : c['tarifCode']);
      out.add({
        ..._base('consultations', c, sejour ? 'visite' : 'consultation'),
        'code': code,
        'designation': '${c['motif'] ?? 'Consultation'}',
        'date': c['date'] ?? c['dateHeure'],
        if (!sejour) 'realisee': c['statut'] == 'terminee',
      });
    }

    // Bloc opératoire : une intervention TERMINÉE porte son acte, son anesthésie et ses consommables, chacun marqué dans son champ.
    for (final i in m.collection(colInterventionsBloc).actives) {
      if (i['etat'] != blocEtatTerminee) continue;
      out.add({
        ..._base(colInterventionsBloc, i, 'bloc', champ: 'factureIdActe'),
        'code': i['codePrestation'],
        'designation': '${i['acte'] ?? 'Intervention'}',
        'date': i['date'],
        if ('${i['accouchementId'] ?? ''}'.isNotEmpty) 'accouchementId': i['accouchementId'],
      });
      if ('${i['codeAnesthesie'] ?? ''}'.isNotEmpty) {
        out.add({..._base(colInterventionsBloc, i, 'bloc', champ: 'factureIdAnesthesie'), 'code': i['codeAnesthesie'], 'designation': 'Anesthésie — ${i['acte'] ?? ''}', 'date': i['date']});
      }
      for (final c in ((i['consommables'] as List?) ?? const [])) {
        if (c is! Map) continue;
        out.add({
          ..._base(colInterventionsBloc, i, 'bloc', champ: 'factureIdConsommables'),
          'code': c['code'],
          'designation': '${c['designation'] ?? c['code'] ?? 'Consommable'}',
          'quantite': c['quantite'],
          'date': i['date'],
          'nature': c['nature'] ?? 'consommable',
        });
      }
    }

    // Maternité : l'acte de l'accouchement (code porté, sinon lu au référentiel d'actes par le TYPE), ses actes associés, puis le nouveau-né s'il porte une prestation tarifée.
    final accouchements = m.collection('accouchements').actives;
    for (final a in accouchements) {
      final code = '${a['codePrestation'] ?? ''}'.isNotEmpty ? '${a['codePrestation']}' : hosCodeActeAccouchement('${a['type'] ?? a['voie'] ?? ''}', actes);
      final cesarienne = '${a['voie'] ?? ''}' == 'Césarienne' || '${a['type'] ?? ''}' == 'Césarienne';
      out.add({
        ..._base('accouchements', a, 'maternite', champ: 'factureIdAccouchement'),
        'code': code,
        'designation': 'Accouchement ${'${a['type'] ?? ''}'.toLowerCase()}'.trim(),
        'date': a['dateHeure'],
        'cesarienne': cesarienne,
        if ('${a['interventionId'] ?? ''}'.isNotEmpty) 'interventionId': a['interventionId'],
      });
      for (final x in ((a['actes'] as List?) ?? const [])) {
        final lib = '$x';
        final trouve = actes.where((t) => '${t['libelle']}'.toLowerCase() == lib.toLowerCase() || '${t['code']}' == lib).firstOrNull;
        out.add({
          ..._base('accouchements', a, 'maternite', champ: 'factureIdActes'),
          'code': trouve?['code'],
          'designation': lib,
          'date': a['dateHeure'],
          // Un acte associé qui est lui-même un forfait d'accouchement (voie basse, césarienne) ne double jamais le forfait de l'accouchement.
          if (hosEstForfaitAccouchement(trouve?['libelle'] ?? lib)) 'forfait': true,
        });
      }
    }
    // Maternité ambulatoire (Direction, 07/12/2026, « Envoyer en caisse ») : chaque visite CPN TARIFÉE (son code, ou celui de la grossesse suivie), et les soins curatifs de la
    // maternité tarifés. Sans code, rien n'est repris (aucune ligne « sans prix » ne s'ajoute aux parcours d'avant).
    for (final g in m.collection('grossesses').actives) {
      for (final v in ((g['visites'] as List?) ?? const [])) {
        if (v is! Map) continue;
        final code = '${v['codePrestation'] ?? g['codePrestation'] ?? ''}';
        if (code.isEmpty) continue;
        out.add({..._base('grossesses', g, 'maternite', champ: 'factureIdCpn${v['n']}'), 'code': code, 'designation': 'CPN ${v['n'] ?? ''}'.trim(), 'date': v['date']});
      }
    }
    for (final sc in m.collection('soinsCuratifsMaternite').actives) {
      if ('${sc['codePrestation'] ?? ''}'.isEmpty) continue;
      out.add({..._base('soinsCuratifsMaternite', sc, 'maternite'), 'code': sc['codePrestation'], 'designation': '${sc['motif'] ?? sc['diagnostic'] ?? 'Soins curatifs de maternité'}', 'date': sc['date'] ?? sc['dateHeure']});
    }
    for (final n in m.collection('naissances').actives) {
      if ('${n['codePrestation'] ?? ''}'.isEmpty) continue;
      final a = accouchements.where((x) => x['id'] == n['accouchementId']).firstOrNull;
      if (a == null) continue;
      out.add({
        ..._base('naissances', n, 'naissance'),
        'admissionId': n['admissionId'] ?? a['admissionId'],
        'patientId': a['patientId'],
        'code': n['codePrestation'],
        'designation': 'Nouveau-né',
        'date': n['dateHeure'],
      });
    }
    return out;
  }

  /// Marque `factureId` sur les enregistrements dont les lignes passent sur la pièce [factureId] : ils ne se refactureront jamais. Rend les annulations (le geste s'annule). Une source
  /// introuvable est ignorée. Jamais de suppression (RG-14).
  static List<void Function()> marquer(Magasin m, Iterable<Map<String, Object?>> lignes, Object? factureId) {
    final annuler = <void Function()>[];
    final faits = <String>{};
    for (final l in lignes) {
      for (final s in hosSourcesDeLigne(l)) {
        if (!faits.add('${s.collection}/${s.id}')) continue;
        final i = s.id.indexOf('#');
        final id = i < 0 ? s.id : s.id.substring(0, i);
        final champ = i < 0 ? 'factureId' : s.id.substring(i + 1);
        final col = m.collection(s.collection);
        if (col.parId(id) == null) continue;
        annuler.add(col.mettreAJour(id, {champ: factureId}));
      }
    }
    return annuler;
  }

  /// Propose la facture d'un patient HORS admission pour les [services] donnés (bloc, urgences, consultation avec observation, ambulatoire) : les prestations non facturées de ses parcours.
  static HosResultatFacturePrestations proposerAmbulatoire(Magasin m, Object? patientId, {required DateTime jour, Set<String>? services}) {
    final c = candidats(m, aujourdhui: jour);
    // Sans borne, tous les services SAUF la consultation ambulatoire : elle n'entre que par les commandes « Facturer la consultation / les urgences » (proposerFinPriseEnCharge).
    return hosFacturePrestations(
        prestations: hosPrestationsAmbulatoires(patientId, c, services: services ?? hosServicesHorsConsultation()), factures: m.collection('factures').toutes, prix: resolveur(m, jour));
  }

  /// Propose la facture de FIN DE PRISE EN CHARGE d'un patient sans admission (consultation seule, urgences, ambulatoire : voir `hosFactureFinPriseEnCharge`), pour le parcours du [jour] (le jour de la consultation, de la venue ou du passage ; `null` : tout le parcours).
  /// Même moteur de prix et mêmes pièces que la facture de sortie ; rien ne s'écrit avant l'émission.
  static HosResultatFacturePrestations proposerFinPriseEnCharge(Magasin m, HosTypePriseEnCharge type, Object? patientId, {required DateTime aujourdhui, DateTime? jour}) => hosFactureFinPriseEnCharge(
      type: type,
      patientId: patientId,
      prestations: candidats(m, aujourdhui: aujourdhui),
      factures: m.collection('factures').toutes,
      prix: resolveur(m, aujourdhui),
      jour: jour);
}
