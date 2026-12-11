import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/boitier_usb_poste.dart' show essaisBoitier;
import '../../donnees/config_emecef_poste.dart';
import '../../donnees/journal_fiscal_poste.dart';
import '../../donnees/magasin.dart';
import '../m8/commun.dart' show n, lignesDe;
import '../m8/impression.dart' show actionEditionTicket;

/// LA LECTURE FISCALE des écrans MECeF (Direction, 06/12/2026) : ce que les six écrans LISENT sur les pièces, le journal fiscal et le journal d'audit. Rien n'est recalculé pour être
/// présenté comme officiel : un montant hors taxes ou une TVA n'existent que si le dispositif les a RENDUS et que la pièce les garde ; sinon l'écran dit « non transmis ».

String _t(Object? v) => '${v ?? ''}'.trim();

/// Les deux types de pièce du registre fiscal : la facture de vente et la facture d'avoir.
const String typeFiscalVente = 'FV';
const String typeFiscalAvoir = 'FA';

/// Le libellé affiché quand le dispositif n'a rien rendu : jamais un zéro, jamais un recalcul.
const String libelleNonTransmis = 'Non transmis';

/// Le type fiscal d'une ligne du registre (une ligne d'avoir le porte, une facture est une vente).
String typeFiscalDe(Fiche f) => _t(f['typeFiscal']).isEmpty ? typeFiscalVente : _t(f['typeFiscal']);

/// Le code MECeF/DGI qu'une pièce porte (celui rendu par la DGI, sinon le numéro posé par le dispositif) ; vide tant que rien n'a été rendu.
String codeMecefDe(Fiche f) => _t(f['codeMecefDgi']).isNotEmpty ? _t(f['codeMecefDgi']) : _t(f['numeroMecef']);

/// Le NIM, les compteurs et l'heure tels que le dispositif les a rendus ; vides sinon.
String nimDe(Fiche f) => _t(f['nimMecef']);
String compteursDe(Fiche f) => _t(f['compteursMecef']);
String heureDgiDe(Fiche f) => _t(f['heureMecef']);

/// Le contenu du QR code rendu par le dispositif ; vide quand la pièce n'en garde pas (jamais reconstruit ici).
String qrDe(Fiche f) => _t(f['qrCode']);

/// L'agent qui a encaissé la pièce (dernier règlement), vide s'il n'est pas connu.
String encaisseParDe(Fiche f) {
  final d = f['dernierReglement'];
  return d is Map ? _t(d['encaissePar']) : '';
}

/// LE CHIFFRE D'AFFAIRES d'une pièce : son montant IMPUTÉ (le total moins la part prise en charge du personnel, dont les soins sont gratuits : Direction, 06/12/2026). Tous les
/// totaux de chiffre d'affaires des écrans fiscaux le lisent ici, jamais `montantTTC`.
num caDe(Fiche f) => montantImputeDeLaPiece(f);

/// Le montant d'une ligne qui entre au chiffre d'affaires : son montant moins sa part prise en charge du personnel.
num _montantLigne(Fiche l) {
  final brut = l['montant'] is num ? l['montant'] as num : n(l['quantite']) * n(l['prixNet'] ?? l['prixUnitaire']);
  final net = brut - n(l['partPersonnel']);
  return net > 0 ? net : 0;
}

/// La BASE PAR GROUPE DE TAXE d'une pièce : le groupe que chaque ligne porte (figé à l'émission), sinon celui de sa catégorie dans [parCategorie], sinon le groupe global
/// [groupeGlobal]. Une pièce sans ligne lisible verse son total au groupe de la pièce (ou global). La clé vide est « groupe non renseigné » : elle se dit, elle ne se devine pas.
Map<String, num> basesParGroupe(Fiche f, String groupeGlobal, [Map<String, String> parCategorie = const {}]) {
  final repli = _t(f['groupeTaxe']).isNotEmpty ? _t(f['groupeTaxe']) : groupeGlobal.trim();
  final r = <String, num>{};
  final lignes = [
    for (final l in lignesDe(f))
      if (l['designation'] != null) l
  ];
  if (lignes.isEmpty) {
    r[repli] = caDe(f);
    return r;
  }
  for (final l in lignes) {
    final g = mecefGroupeTaxeDeLigne(l, parCategorie, repli).trim();
    r[g] = (r[g] ?? 0) + _montantLigne(l);
  }
  return r;
}

/// Les groupes de taxe d'une pièce, triés.
List<String> groupesDe(Fiche f, String groupeGlobal, [Map<String, String> parCategorie = const {}]) => basesParGroupe(f, groupeGlobal, parCategorie).keys.toList()..sort();

/// « [A] », ou « Non renseigné » pour le groupe vide.
String libelleGroupe(String g) => g.trim().isEmpty ? 'Non renseigné' : '[${g.trim()}]';

/// Le hors taxes et la TVA RENDUS PAR LA DGI à l'ouverture de la demande (totaux de la réponse, quand la pièce les garde) ; `null` quand le dispositif n'a rien rendu : l'écran dit
/// alors « non transmis », il ne recalcule rien.
({num ht, num tva})? totauxDgiDe(Fiche f) {
  final t = f['totauxMecef'] ?? f['totauxDgi'];
  if (t is! Map) return null;
  const clesHt = ['taa', 'tac', 'tae', 'taf', 'hab', 'had'], clesTva = ['vab', 'vad'];
  if (!t.keys.any((k) => clesHt.contains('$k') || clesTva.contains('$k'))) return null;
  num v(String k) => t[k] is num ? t[k] as num : 0;
  return (ht: clesHt.fold<num>(0, (a, k) => a + v(k)), tva: clesTva.fold<num>(0, (a, k) => a + v(k)));
}

/// L'état de TRANSMISSION d'une pièce : succès, en file, échec, délai (réponse perdue ou demande expirée).
const List<(String, String)> etatsTransmission = [('succes', 'Succès'), ('en_file', 'En file'), ('echec', 'Échec'), ('delai', 'Délai dépassé')];

String etatTransmissionDe(Fiche f) => switch (_t(f['statutMecef'])) {
      'valide' => 'succes',
      'rejete' => 'echec',
      'a_verifier' || 'expiree' => 'delai',
      _ => 'en_file',
    };

String libelleEtatTransmission(String code) => etatsTransmission.where((e) => e.$1 == code).firstOrNull?.$2 ?? code;

/// Le statut HTTP de la dernière réponse, quand la pièce le garde ; vide sinon (jamais un « 200 » supposé).
String statutHttpDe(Fiche f) => _t(f['statutHttpMecef'] ?? f['statutHttp']);

/// Le nombre de tentatives après la première (champ `retransmissions`).
int tentativesDe(Fiche f) => n(f['retransmissions']).toInt();

/// Le contenu DÉCODÉ d'un QR code fiscal : `F;IFU émetteur;code MECeF/DGI;IFU client;AAAAMMJJHHMMSS`. Un contenu d'une autre forme est rendu tel quel.
List<(String, String)> decoderQrFiscal(String qr) {
  final p = qr.trim().split(';');
  if (p.length < 5) return [('Contenu', qr.trim())];
  final h = p[4].trim();
  final quand = RegExp(r'^\d{14}$').hasMatch(h) ? '${h.substring(6, 8)}/${h.substring(4, 6)}/${h.substring(0, 4)} ${h.substring(8, 10)}:${h.substring(10, 12)}:${h.substring(12, 14)}' : h;
  return [
    ('Type de pièce', p[0].trim()),
    ('IFU de l’émetteur', p[1].trim()),
    ('Code MECeF/DGI', p[2].trim()),
    ('IFU du client', RegExp(r'^0+$').hasMatch(p[3].trim()) ? 'Non renseigné' : p[3].trim()),
    ('Date et heure', quand),
    ('Contenu', qr.trim()),
  ];
}

// --- le journal ----------------------------------------------------------------------------------------------------------------------------

/// Les deux types que le journal des transactions ajoute à ceux du journal fiscal : l'édition d'un ticket et sa réédition, lues au journal d'audit.
const String jtEditionTicket = 'edition_ticket';
const String jtDuplicataTicket = 'duplicata_ticket';
const String jtTicketTest = 'ticket_test';

/// Ce que le journal d'audit note à l'impression d'un ticket de TEST du boîtier (non fiscal).
const String actionTicketTest = 'Ticket de test du boîtier';
const String entiteTicketTest = 'Ticket de test';

/// La mention imprimée sur un ticket de test et sur l'aperçu de la configuration : aucun des deux n'a de valeur fiscale.
const String mentionTicketTest = 'TEST — SANS VALEUR FISCALE';
const String mentionTicketExemple = 'EXEMPLE — SANS VALEUR FISCALE';

const Map<String, String> libellesTypesJournal = {
  ...jfLibellesTypes,
  jtEditionTicket: 'Édition du ticket',
  jtDuplicataTicket: 'Duplicata du ticket',
  jtTicketTest: 'Ticket de test (non fiscal)',
};

String _seconde(Object? v) {
  final s = _t(v);
  return s.length >= 19 ? s.substring(0, 19) : s;
}

/// LE JOURNAL DES TRANSACTIONS FISCALES : les événements du journal fiscal (inaltérable) et les éditions de ticket du journal d'audit, du plus récent au plus ancien. Aucune ligne n'est
/// reconstruite depuis les factures.
List<Fiche> lignesJournalTransactions(Magasin m) {
  final nimParNumero = <String, String>{
    for (final f in m.collection('factures').toutes)
      if (nimDe(f).isNotEmpty) _t(f['numero']): nimDe(f)
  };
  final l = <Fiche>[
    for (final e in journalFiscal(m).toutes)
      {
        'id': e['id'],
        'dateHeure': _seconde(e['dateHeure']),
        'type': e['type'],
        'utilisateur': e['utilisateur'],
        'poste': e['poste'],
        'facture': e['facture'],
        'codeMecef': e['codeMecef'],
        'nim': e['nim'],
        'resultat': e['resultat'],
        'detail': e['detail'],
      },
    for (final a in m.collection('audit').toutes)
      if (a['action'] == actionEditionTicket || a['action'] == actionTicketTest)
        {
          'id': a['id'],
          'dateHeure': _seconde(a['dateHeure']),
          'type': a['action'] == actionTicketTest ? jtTicketTest : ((a['apres'] is Map && (a['apres'] as Map)['duplicata'] == true) ? jtDuplicataTicket : jtEditionTicket),
          'utilisateur': a['utilisateur'],
          'poste': a['poste'],
          'facture': a['action'] == actionTicketTest ? null : a['reference'],
          'codeMecef': null,
          'nim': nimParNumero[_t(a['reference'])],
          'resultat': a['succes'] == false ? 'Échec' : 'Édité',
          'detail': a['apres'] is Map ? _t((a['apres'] as Map)['sortie']) : null,
        },
  ];
  l.sort((a, b) => _t(b['dateHeure']).compareTo(_t(a['dateHeure'])));
  return l;
}

/// Le dernier NIM connu de ce poste : le plus récent du journal fiscal, sinon celui de la dernière pièce normalisée ; `null` si rien ne l'a jamais rendu.
String? dernierNimConnu(Magasin m) {
  // CHAQUE CAISSE TRANSMET avec son propre e-MCF (10/12/2026) : seuls les événements et les pièces de CE poste comptent (une pièce ou un événement sans poste noté reste lu).
  bool deCePoste(Object? poste) => _t(poste).isEmpty || _t(poste) == m.poste;
  final ev = [
    for (final e in journalFiscal(m).toutes)
      if (_t(e['nim']).isNotEmpty && deCePoste(e['poste'])) e
  ]..sort((a, b) => _t(b['dateHeure']).compareTo(_t(a['dateHeure'])));
  if (ev.isNotEmpty) return _t(ev.first['nim']);
  final pieces = [
    for (final f in m.collection('factures').toutes)
      if (nimDe(f).isNotEmpty && deCePoste(f['posteMecef'])) f
  ]..sort((a, b) => _t(b['dateTransmission'] ?? b['date']).compareTo(_t(a['dateTransmission'] ?? a['date'])));
  return pieces.isEmpty ? null : nimDe(pieces.first);
}

/// CHAQUE CAISSE TRANSMET (10/12/2026) : le poste qui a normalisé la pièce (libellé, à défaut identifiant) et le NIM de son e-MCF ; « — » quand la pièce ne le porte pas.
String posteNormalisationDe(Map<String, Object?> f) {
  final poste = _t(f['posteMecefLibelle']).isNotEmpty ? _t(f['posteMecefLibelle']) : _t(f['posteMecef']);
  if (poste.isEmpty) return '—';
  final nim = nimDe(f);
  return nim.isEmpty ? poste : '$poste (e-MCF $nim)';
}

/// Les NIM que les pièces et le journal fiscal connaissent.
List<String> nimsConnus(Magasin m) => ({
      for (final f in m.collection('factures').toutes)
        if (nimDe(f).isNotEmpty) nimDe(f),
      for (final f in m.collection('avoirs').toutes)
        if (nimDe(f).isNotEmpty) nimDe(f),
      for (final e in journalFiscal(m).toutes)
        if (_t(e['nim']).isNotEmpty) _t(e['nim']),
    }.toList()
      ..sort());

/// Les derniers compteurs rendus par le dispositif pour une collection de pièces (factures : FV, avoirs : FA) ; vide si aucune pièce n'en garde.
String derniersCompteurs(Magasin m, String collection) {
  final pieces = [
    for (final f in m.collection(collection).toutes)
      if (compteursDe(f).isNotEmpty) f
  ]..sort((a, b) => _t(b['dateTransmission'] ?? b['date']).compareTo(_t(a['dateTransmission'] ?? a['date'])));
  return pieces.isEmpty ? '' : compteursDe(pieces.first);
}

// --- l'état de la connexion ----------------------------------------------------------------------------------------------------------------

/// Le DERNIER TEST RÉEL d'une liaison : quand, son issue, ce qu'il a dit. `quand` vide : jamais testée (l'écran le dit, il n'écrit pas « Aujourd'hui »).
class DernierTestFiscal {
  const DernierTestFiscal({required this.quand, required this.ok, required this.detail});
  const DernierTestFiscal.jamais()
      : quand = '',
        ok = null,
        detail = '';
  final String quand;
  final bool? ok;
  final String detail;

  bool get jamais => quand.isEmpty;

  /// « 06/12/2026 à 14h05 » ou « Jamais testé ».
  String get libelleDate {
    final d = DateTime.tryParse(quand);
    return jamais ? 'Jamais testé' : (d == null ? quand : dateHeure(d));
  }

  String get libelleIssue => jamais ? 'Jamais testé' : (ok == true ? 'Joint' : 'Échec');
}

/// Le dernier test du compte e-MECeF (« Tester la configuration »), retenu au poste sans le jeton.
DernierTestFiscal dernierTestEmecef() {
  final dos = EtatEmecefPoste.dossier;
  if (dos == null) return const DernierTestFiscal.jamais();
  final b = ConfigEmecefPoste.lireBrut(dos);
  if (_t(b['testeLe']).isEmpty) return const DernierTestFiscal.jamais();
  return DernierTestFiscal(quand: _t(b['testeLe']), ok: b['testeOk'] == true, detail: _t(b['testeEchec']));
}

/// Le dernier essai du boîtier (« Tester le boîtier »), lu au journal des essais.
DernierTestFiscal dernierTestBoitier(Magasin m) {
  final essais = essaisBoitier(m);
  if (essais.isEmpty) return const DernierTestFiscal.jamais();
  final e = essais.first;
  final apres = e['apres'] is Map ? e['apres'] as Map : const {};
  return DernierTestFiscal(quand: _t(e['dateHeure']), ok: e['succes'] == true, detail: _t(apres['libelle'] ?? e['reference']));
}

/// Le rapport fiscal MENSUEL : une ligne par mois du registre (ventes normalisées, bases par groupe de taxe, avoirs, pièces en attente et en erreur).
List<Fiche> rapportFiscalMensuel(List<Fiche> ventes, List<Fiche> avoirs, String groupeGlobal, Map<String, String> parCategorie, List<String> groupes) {
  String mois(Fiche f) => _t(f['date']).length >= 7 ? _t(f['date']).substring(0, 7) : '';
  final cles = {for (final f in ventes) mois(f), for (final a in avoirs) mois(a)}.where((k) => k.isNotEmpty).toList()..sort();
  return [
    for (final k in cles)
      () {
        final v = ventes.where((f) => mois(f) == k).toList();
        final ok = v.where((f) => f['statutMecef'] == 'valide').toList();
        final av = avoirs.where((a) => mois(a) == k).toList();
        final bases = <String, num>{};
        for (final f in ok) {
          basesParGroupe(f, groupeGlobal, parCategorie).forEach((g, b) => bases[g] = (bases[g] ?? 0) + b);
        }
        return <String, Object?>{
          'id': k,
          'mois': k,
          'fv': ok.length,
          'ca': ok.fold<num>(0, (a, f) => a + caDe(f)),
          for (final g in groupes) 'base:$g': bases[g] ?? 0,
          'partAssureur': ok.fold<num>(0, (a, f) => a + n(f['partAssurance'])),
          'partAssure': ok.fold<num>(0, (a, f) => a + n(f['partPatient'])),
          'fa': av.length,
          'avoirs': av.fold<num>(0, (a, x) => a + n(x['montant'])),
          'attente': v.where((f) => f['statutMecef'] == 'en_attente').length,
          'erreur': v.where((f) => const ['rejete', 'a_verifier', 'expiree'].contains(f['statutMecef'])).length,
        };
      }(),
  ];
}
