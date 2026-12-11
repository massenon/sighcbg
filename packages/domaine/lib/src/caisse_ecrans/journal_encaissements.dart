/// LE JOURNAL DES ENCAISSEMENTS, LU PAR TRANSACTION (manques relevés le 06/12/2026) : une ligne PAR VERSEMENT (date ET heure, n° de reçu, facture, patient, mode,
/// référence de la transaction, montant, encaissé par), la répartition espèces / digital, les recettes par service, par type de vente et par caissier, et
/// L'ÉTAT DE CAISSE JOURNALIER (solde d'ouverture, encaissements, décaissements, solde théorique).
///
/// Rien n'est écrit : tout se DÉRIVE des journaux (`versements`, `mouvementsCaisse`, `sessionsCaisse`) et des factures. Aucun code de mode n'est écrit ici :
/// les ESPÈCES sont les types dont le compte de trésorerie est celui de la caisse ([codesTypesEspeces]) ; le crédit patient n'est pas une entrée d'argent ;
/// tout autre type (Mobile Money, TPE…) est « digital ». Une pièce d'avant les versements se lit telle quelle, par son mode unique.
library;

import '../caisse/axes_facture.dart';
import '../caisse/session_caisse.dart';
import '../caisse/versements.dart';
import '../format/js.dart' show nombreOuZero;

bool _vide(Object? v) => v == null || '$v'.trim().isEmpty || '$v' == 'null';
String _t(Object? v) => _vide(v) ? '' : '$v'.trim();
double _n(Object? v) => nombreOuZero(v);
String _jour(Object? v) {
  final s = _t(v);
  return s.length > 10 ? s.substring(0, 10) : s;
}

/// L'heure `HH:MM` d'un horodatage ISO, ou vide (une pièce d'avant les versements n'a pas d'heure : elle n'est pas inventée).
String heureDuJournal(Object? dateHeure) {
  final s = _t(dateHeure);
  final i = s.indexOf('T');
  return i < 0 || s.length < i + 6 ? '' : s.substring(i + 1, i + 6);
}

/// Une TRANSACTION : un versement du journal (ou le règlement unique d'une pièce d'avant les versements, [implicite]).
class LigneTransaction {
  const LigneTransaction({
    required this.id,
    required this.date,
    required this.heure,
    required this.numeroRecu,
    required this.factureId,
    required this.factureNumero,
    required this.patient,
    required this.patientCode,
    required this.type,
    required this.libelleMode,
    required this.modalite,
    required this.reference,
    required this.montant,
    required this.encaissePar,
    this.contrepassation = false,
    this.annulee = false,
    this.implicite = false,
  });

  final String id, date, heure, numeroRecu, factureId, factureNumero, patient, patientCode, type, libelleMode, modalite, reference, encaissePar;

  /// Le montant SIGNÉ : une contre-passation est négative.
  final num montant;
  final bool contrepassation;

  /// Le versement a reçu une contre-passation (il reste au journal, il ne compte plus).
  final bool annulee;
  final bool implicite;

  Map<String, Object?> enFiche() => {
        'id': id,
        'date': date,
        'heure': heure,
        'dateHeure': heure.isEmpty ? date : '$date $heure',
        'numeroRecu': numeroRecu,
        'factureId': factureId,
        'factureNumero': factureNumero,
        'patient': patient,
        'patientCode': patientCode,
        'type': type,
        'libelleMode': libelleMode,
        'modalite': modalite,
        'reference': reference,
        'montant': montant,
        'encaissePar': encaissePar.isEmpty ? cleAxeNonRenseigne : encaissePar,
        'nature': contrepassation ? 'contrepassation' : (annulee ? 'annulee' : (implicite ? 'ancienne' : 'versement')),
      };
}

/// Le libellé de la nature d'une ligne du journal ([LigneTransaction.enFiche], champ `nature`) : un affichage, pas une règle de clinique.
String libelleNatureTransaction(String nature) => switch (nature) {
      'versement' => 'Versement',
      'contrepassation' => 'Contre-passation',
      'annulee' => 'Versement annulé',
      'ancienne' => 'Avant les versements',
      _ => nature,
    };

/// LE JOURNAL DES TRANSACTIONS : une ligne par versement écrit (une facture réglée en trois modes = trois lignes), les contre-passations en négatif, puis les
/// pièces réglées AVANT les versements (une ligne par jour de règlement, mode unique de la pièce, sans heure ni numéro de reçu). Du plus récent au plus ancien.
List<LigneTransaction> journalTransactions({
  required Iterable<Map<String, Object?>> factures,
  required Iterable<Map<String, Object?>> versements,
  Iterable<Map<String, Object?>> typesFiches = const [],
  Iterable<Map<String, Object?>> sessionsCaisse = const [],
  String Function(String code)? libelleRepli,
}) {
  // Le nom du caissier d'une session : `nomUtilisateur`, sinon `utilisateurNom` (le champ que l'ouverture de session écrit).
  final lecteur = LecteurFactures(ReferentielsFactures(versements: versements, sessionsCaisse: [
    for (final s in sessionsCaisse) _vide(s['nomUtilisateur']) && !_vide(s['utilisateurNom']) ? {...s, 'nomUtilisateur': s['utilisateurNom']} : s
  ]));
  final parId = {for (final f in factures) '${f['id']}': f};
  final vivants = [for (final v in versements) if (v['statut'] != 'archive') v];
  final versementParId = {for (final v in vivants) '${v['id']}': v};
  final annules = {for (final v in vivants) if (v['sens'] == sensContrepassation) '${v['annule']}'};
  final avecJournal = <String>{};
  final out = <LigneTransaction>[];
  for (final v in vivants) {
    final f = parId['${v['factureId']}'];
    avecJournal.add('${v['factureId']}');
    final contre = v['sens'] == sensContrepassation;
    out.add(LigneTransaction(
      id: '${v['id'] ?? v['numero']}',
      date: _jour(v['date']).isEmpty ? _jour(v['dateHeure']) : _jour(v['date']),
      heure: heureDuJournal(v['dateHeure']),
      numeroRecu: _t(v['numero']),
      factureId: _t(v['factureId']),
      factureNumero: _t(v['factureNumero']).isNotEmpty ? _t(v['factureNumero']) : _t(f?['numero']),
      patient: _t(v['patient']).isNotEmpty ? _t(v['patient']) : _t(f?['patient']),
      patientCode: _t(v['patientCode']).isNotEmpty ? _t(v['patientCode']) : _t(f?['patientCode']),
      type: _t(v['type']),
      libelleMode: _t(v['typeLibelle']).isNotEmpty ? _t(v['typeLibelle']) : libelleDeType(typesFiches, v['type'], repli: libelleRepli),
      modalite: _t(v['modaliteLibelle']),
      reference: _t(v['reference']),
      montant: contre ? -_n(v['montant']) : _n(v['montant']),
      // Une contre-passation se déduit du caissier du versement qu'elle annule (son auteur, le superviseur, n'a rien encaissé).
      encaissePar: lecteur.caissierDuVersement(contre ? (versementParId['${v['annule']}'] ?? v) : v),
      contrepassation: contre,
      annulee: !contre && annules.contains('${v['id']}'),
    ));
  }
  for (final f in factures) {
    if (f['statut'] == 'archive' || avecJournal.contains('${f['id']}')) continue;
    final caissiers = lecteur.caissiersDeFacture(f);
    for (final v in versementsDeFacture(f, const [])) {
      if (!v.implicite) continue;
      out.add(LigneTransaction(
        id: 'anc-${f['id']}-${v.date}',
        date: _jour(v.date),
        heure: '',
        numeroRecu: '',
        factureId: '${f['id']}',
        factureNumero: _t(f['numero']),
        patient: _t(f['patient']),
        patientCode: _t(f['patientCode']),
        type: v.type,
        libelleMode: libelleDeType(typesFiches, v.type, repli: libelleRepli),
        modalite: '',
        reference: v.reference,
        montant: v.montant,
        encaissePar: caissiers.length == 1 && caissiers.first != cleAxeNonRenseigne ? caissiers.first : '',
        implicite: true,
      ));
    }
  }
  out.sort((a, b) {
    final c = b.date.compareTo(a.date);
    return c != 0 ? c : b.heure.compareTo(a.heure);
  });
  return out;
}

/// La répartition de l'encaissé NET entre ESPÈCES, DIGITAL (tout type hors espèces qui fait entrer de l'argent) et CRÉDIT PATIENT imputé (aucune entrée d'argent).
class RepartitionEncaisse {
  const RepartitionEncaisse({this.especes = 0, this.digital = 0, this.creditImpute = 0});
  final num especes, digital, creditImpute;
  num get total => especes + digital;
}

RepartitionEncaisse repartitionEspecesDigital(Iterable<LigneTransaction> transactions, Iterable<Map<String, Object?>> typesFiches) {
  final especes = codesTypesEspeces(typesFiches);
  num e = 0, d = 0, c = 0;
  // Tout est SIGNÉ : un versement annulé reste compté le jour où il a été reçu, sa contre-passation (négative) se déduit le jour où elle est écrite.
  for (final t in transactions) {
    if (t.type == codeTypeCreditPatient) {
      c += t.montant;
    } else if (especes.contains(t.type)) {
      e += t.montant;
    } else {
      d += t.montant;
    }
  }
  return RepartitionEncaisse(especes: e, digital: d, creditImpute: c);
}

/// Une ligne de ventilation : un libellé (service, caissier, type de vente, modalité), un nombre de transactions et un montant net.
class LigneVentilation {
  const LigneVentilation(this.cle, this.nombre, this.montant);
  final String cle;
  final int nombre;
  final num montant;
}

List<LigneVentilation> _trier(Map<String, (int, num)> m) {
  final l = [for (final e in m.entries) LigneVentilation(e.key, e.value.$1, e.value.$2)];
  l.sort((a, b) {
    final c = b.montant.compareTo(a.montant);
    return c != 0 ? c : a.cle.compareTo(b.cle);
  });
  return l;
}

/// LES RECETTES VENTILÉES d'un ensemble de transactions (montants SIGNÉS : une contre-passation se déduit de son caissier, de son service, de sa modalité ;
/// le nombre ne compte que les versements) : par caissier, par type de vente, par modalité et par
/// SERVICE. Le montant d'une transaction se répartit entre les services de la facture AU PRORATA de la part du patient de chaque ligne (arrondi au franc, le
/// reste sur la dernière ligne : la somme des services égale toujours le montant de la transaction) ; une ligne sans service compte pour « non renseigné ».
class RecettesVentilees {
  const RecettesVentilees({required this.parCaissier, required this.parService, required this.parTypeVente, required this.parModalite, required this.total, required this.nombre});
  final List<LigneVentilation> parCaissier, parService, parTypeVente, parModalite;
  final num total;
  final int nombre;
}

RecettesVentilees ventilerRecettes(Iterable<LigneTransaction> transactions, {required Iterable<Map<String, Object?>> factures, required LecteurFactures lecteur}) {
  final parId = {for (final f in factures) '${f['id']}': f};
  final caissier = <String, (int, num)>{}, service = <String, (int, num)>{}, vente = <String, (int, num)>{}, modalite = <String, (int, num)>{};
  void poser(Map<String, (int, num)> m, String cle, num montant, [int k = 1]) {
    final a = m[cle] ?? (0, 0);
    m[cle] = (a.$1 + k, a.$2 + montant);
  }

  num total = 0;
  var nombre = 0;
  for (final t in transactions) {
    final k = t.contrepassation ? 0 : 1;
    nombre += k;
    total += t.montant;
    poser(caissier, t.encaissePar.isEmpty ? cleAxeNonRenseigne : t.encaissePar, t.montant, k);
    poser(modalite, t.modalite.isEmpty ? t.libelleMode : '${t.libelleMode} — ${t.modalite}', t.montant, k);
    final f = parId[t.factureId];
    poser(vente, f == null ? cleAxeNonRenseigne : typeVenteDeFacture(f), t.montant, k);
    final parts = partsParService(f, lecteur);
    final base = parts.values.fold<num>(0, (a, v) => a + v);
    if (f == null || parts.isEmpty || base <= 0) {
      poser(service, cleAxeNonRenseigne, t.montant, k);
      continue;
    }
    num reste = t.montant;
    final cles = parts.keys.toList();
    for (final (i, cle) in cles.indexed) {
      final part = i == cles.length - 1 ? reste : (t.montant * parts[cle]! / base).roundToDouble();
      reste -= part;
      poser(service, cle, part, i == 0 ? k : 0);
    }
  }
  return RecettesVentilees(parCaissier: _trier(caissier), parService: _trier(service), parTypeVente: _trier(vente), parModalite: _trier(modalite), total: total, nombre: nombre);
}

/// La part du PATIENT de chaque service d'une facture (dans l'ordre des lignes) : la base du prorata de [ventilerRecettes].
Map<String, num> partsParService(Map<String, Object?>? f, LecteurFactures lecteur) {
  final out = <String, num>{};
  if (f == null) return out;
  for (final l in (f['lignes'] as List? ?? const [])) {
    if (l is! Map) continue;
    final ligne = l.cast<String, Object?>();
    final s = lecteur.serviceDeLigne(ligne, facture: f);
    final part = ligne['partPatient'] != null ? _n(ligne['partPatient']) : (ligne['montant'] != null ? _n(ligne['montant']) : _n(ligne['quantite'] ?? 1) * _n(ligne['prixUnitaire']));
    if (part <= 0) continue;
    final cle = s.isEmpty ? cleAxeNonRenseigne : s;
    out[cle] = (out[cle] ?? 0) + part;
  }
  return out;
}

/// L'ÉTAT DE CAISSE D'UN JOUR : le solde d'ouverture (les fonds déclarés des sessions ouvertes ce jour-là), les encaissements en espèces et hors espèces, les
/// décaissements (remboursements et sorties), les entrées (approvisionnements, trop-perçus conservés) et le SOLDE THÉORIQUE des espèces.
class EtatCaisseJournalier {
  const EtatCaisseJournalier({
    required this.jour,
    required this.soldeOuverture,
    required this.encaissementsEspeces,
    required this.encaissementsDigital,
    required this.creditImpute,
    required this.entrees,
    required this.decaissements,
    required this.nombreSessions,
    required this.recettes,
  });

  final String jour;
  final num soldeOuverture, encaissementsEspeces, encaissementsDigital, creditImpute, entrees, decaissements;
  final int nombreSessions;
  final RecettesVentilees recettes;

  num get encaissements => encaissementsEspeces + encaissementsDigital;

  /// Ouverture + espèces encaissées + entrées − décaissements : ce que les tiroirs doivent contenir (le digital n'est pas au tiroir).
  num get soldeTheorique => soldeOuverture + encaissementsEspeces + entrees - decaissements;
}

EtatCaisseJournalier etatCaisseJournalier({
  required String jour,
  required Iterable<Map<String, Object?>> factures,
  required Iterable<Map<String, Object?>> versements,
  Iterable<Map<String, Object?>> mouvements = const [],
  Iterable<Map<String, Object?>> sessions = const [],
  Iterable<Map<String, Object?>> typesFiches = const [],
  LecteurFactures? lecteur,
  String Function(String code)? libelleRepli,
}) {
  final tr = [
    for (final t in journalTransactions(factures: factures, versements: versements, typesFiches: typesFiches, sessionsCaisse: sessions, libelleRepli: libelleRepli))
      if (t.date == jour) t
  ];
  final rep = repartitionEspecesDigital(tr, typesFiches);
  num ouverture = 0, entrees = 0, sorties = 0;
  var k = 0;
  for (final s in sessions) {
    if (s['statut'] == 'archive' || _jour(s['date'] ?? s['ouvreLe']) != jour) continue;
    k++;
    ouverture += _n(s['montantOuverture']);
  }
  for (final x in mouvements) {
    if (x['statut'] == 'archive' || _jour(x['date'] ?? x['dateHeure']) != jour) continue;
    if (x['sens'] == sensRemboursement) sorties += _n(x['montant']);
    if (x['sens'] == sensAlimentation || x['sens'] == sensTropPercu) entrees += _n(x['montant']);
  }
  return EtatCaisseJournalier(
    jour: jour,
    soldeOuverture: ouverture,
    encaissementsEspeces: rep.especes,
    encaissementsDigital: rep.digital,
    creditImpute: rep.creditImpute,
    entrees: entrees,
    decaissements: sorties,
    nombreSessions: k,
    recettes: ventilerRecettes(tr, factures: factures, lecteur: lecteur ?? LecteurFactures(ReferentielsFactures(versements: versements, sessionsCaisse: sessions))),
  );
}
