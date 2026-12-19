import 'package:sigh_domaine/sigh_domaine.dart' as d;

import 'magasin.dart';

/// LE JOURNAL FISCAL du poste (Direction, 06/12/2026) : la trace INALTÉRABLE de chaque événement de la certification MECeF. Une fiche par événement, AJOUTÉE à la collection
/// [colJournalFiscal] ; elle n'est jamais modifiée ni archivée (garde posée au moteur : masquer un bouton ne protège rien). Elle porte l'horodatage À LA SECONDE, l'utilisateur
/// de la session (et son compte nominatif) et le poste.
///
/// Le JETON du compte e-MECeF n'y entre JAMAIS : tout texte libre (résultat, détail) passe par [d.epurerJeton] avant d'être écrit, avec le jeton du poste quand l'appelant le donne
/// ([jeton]) et, dans tous les cas, le retrait de tout en-tête `Bearer`.
const colJournalFiscal = 'journalFiscal';

/// Les TYPES d'événement du journal fiscal. Un type inconnu est refusé à l'écriture ([ArgumentError]) : le journal ne porte que des événements nommés.
const jfDemandeSignature = 'demande_signature';
const jfValidationDgi = 'validation_dgi';
const jfRejet = 'rejet';
const jfRetransmission = 'retransmission';
const jfAvoir = 'avoir';
const jfChangementNim = 'changement_nim';

/// Libellés des types (écran « Journal fiscal »).
const jfLibellesTypes = <String, String>{
  jfDemandeSignature: 'Demande de signature',
  jfValidationDgi: 'Validation DGI',
  jfRejet: 'Rejet',
  jfRetransmission: 'Retransmission',
  jfAvoir: 'Avoir',
  jfChangementNim: 'Changement de NIM',
};

final Expando<bool> _gardee = Expando<bool>('journalFiscalGarde');

/// La collection du journal fiscal, GARDÉE : toute modification et tout archivage sont refusés (`JOURNAL_FISCAL_INALTERABLE`). À lire par cette fonction plutôt que par
/// `m.collection(...)` : la garde est posée au premier accès.
CollectionMagasin journalFiscal(Magasin m) {
  final col = m.collection(colJournalFiscal);
  if (_gardee[col] != true) {
    _gardee[col] = true;
    col.garder((op, f) => op == 'inserer'
        ? null
        : 'JOURNAL_FISCAL_INALTERABLE : une ligne du journal fiscal ne se modifie pas et ne s’archive pas. Geste : une correction est un NOUVEL événement (avoir, retransmission).');
  }
  return col;
}

String _seconde(DateTime t) {
  String p(int n, [int l = 2]) => n.toString().padLeft(l, '0');
  return '${p(t.year, 4)}-${p(t.month)}-${p(t.day)}T${p(t.hour)}:${p(t.minute)}:${p(t.second)}';
}

/// AJOUTE un événement au journal fiscal. [type] : un des types `jf…` ; [facture] : le numéro de la pièce (facture ou avoir) ; [codeMecef] et [nim] : ce que l'appareil ou la DGI a
/// RENDU (jamais une valeur fabriquée : absents tant que rien n'a été rendu) ; [resultat] : l'issue en clair (« demandée », « validée », code du refus…) ; [detail] : le motif ou
/// le complément. [jeton] : le jeton e-MECeF du poste, pour qu'il soit retiré de tout texte ; [maintenant] : l'instant (par défaut l'horloge du magasin).
void journaliserEvenementFiscal(Magasin m,
    {required String type, String? facture, String? codeMecef, String? nim, required String resultat, String? detail, String? jeton, DateTime? maintenant}) {
  if (!jfLibellesTypes.containsKey(type)) throw ArgumentError.value(type, 'type', 'Type d’événement fiscal inconnu');
  String? propre(String? t) {
    final s = (t ?? '').trim();
    return s.isEmpty ? null : d.epurerJeton(s, jeton);
  }

  final col = journalFiscal(m);
  final etiquette = m.etiquettePoste.trim();
  final acteur = m.acteur;
  col.inserer({
    'id': '${etiquette.isEmpty ? '' : '$etiquette-'}JF${(col.toutes.length + 1).toString().padLeft(6, '0')}',
    'dateHeure': _seconde(maintenant ?? m.horloge()),
    'type': type,
    'utilisateur': m.utilisateur,
    if (acteur != null && acteur.utilisateurId.isNotEmpty) 'utilisateurId': acteur.utilisateurId,
    'poste': m.poste,
    if (propre(facture) != null) 'facture': propre(facture),
    if (propre(codeMecef) != null) 'codeMecef': propre(codeMecef),
    if (propre(nim) != null) 'nim': propre(nim),
    'resultat': propre(resultat) ?? '—',
    if (propre(detail) != null) 'detail': propre(detail),
  });
}

/// Le dernier NIM que le journal fiscal connaît (dernière validation ou dernier changement), ou `null`. [poste] : seulement les événements de ce poste (CHAQUE CAISSE TRANSMET avec
/// son propre e-MCF, 10/12/2026 : le NIM d'une autre caisse n'est pas un changement de NIM de celle-ci).
String? jfDernierNim(Magasin m, {String? poste}) {
  for (final f in journalFiscal(m).toutes) {
    if (poste != null && '${f['poste'] ?? ''}'.isNotEmpty && f['poste'] != poste) continue;
    final n = '${f['nim'] ?? ''}';
    if (n.isNotEmpty) return n;
  }
  return null;
}

/// Note un CHANGEMENT DE NIM quand l'appareil ou la DGI rend un NIM différent du dernier connu (remplacement du boîtier, autre compte e-MECeF). Sans NIM connu jusque-là : rien
/// (le premier NIM n'est pas un changement). À appeler AVANT d'écrire la validation qui porte [nim].
void jfNoterNimSiChange(Magasin m, String? nim, {String? facture, String? jeton, DateTime? maintenant}) {
  final neuf = (nim ?? '').trim();
  if (neuf.isEmpty) return;
  final ancien = jfDernierNim(m, poste: m.poste);
  if (ancien == null || ancien == neuf) return;
  journaliserEvenementFiscal(m, type: jfChangementNim, facture: facture, nim: neuf, resultat: 'NIM changé', detail: 'Ancien NIM : $ancien', jeton: jeton, maintenant: maintenant);
}
