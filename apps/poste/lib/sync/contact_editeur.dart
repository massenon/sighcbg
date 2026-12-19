import 'dart:convert';

import 'package:sigh_domaine/sigh_domaine.dart';

import 'file_courriels.dart';

/// LE CONTACT DE L'ÉDITEUR PAR LE RELAIS (décision de l'utilisateur du 11/12/2026).
///
/// La demande (message ou anomalie, pièce jointe facultative) est ÉCRITE dans la file `contacts-editeur.json` du dossier de données (même file que les courriels du poste :
/// écriture atomique, chiffrée par la clé locale, reprise 1 min, 5 min, 30 min, 2 h, 12 h), puis remise à la mère, qui la dépose au relais ; le relais l'envoie par SA messagerie
/// à l'adresse de SON `.env`. Le poste ne choisit jamais le destinataire : aucune adresse n'est écrite dans la file ni dans le code.
///
/// États lus par l'écran : `parti` (« Envoyée »), `en_file` ou `en_cours` (« En attente », avec le motif et l'heure du prochain essai), `echec_definitif` (« Refusée », avec le motif).
class EtatContactEditeur {
  const EtatContactEditeur._();

  /// Le dossier de données du poste (posé par `main`).
  static String? dossier;

  /// Le TRANSPORT vers la mère (posé par `main`) : poste de la mère → `POST /admin/contact-editeur` ; fileul → le moteur de synchronisation. Rend (statut, corps), jamais
  /// d'exception. `null` : ce poste n'est relié à rien, la demande attend.
  static Future<(int, Map<String, Object?>)> Function(Map<String, Object?> contact)? transport;

  static const nomFichier = 'contacts-editeur.json';

  static final Map<String, FileCourriels> _files = {};

  /// La file du dossier courant (créée au premier besoin ; `main` la DÉMARRE, les essais la pilotent à la main).
  static FileCourriels? get file {
    final d = dossier;
    if (d == null) return null;
    return _files.putIfAbsent(d, () => FileCourriels(d, nomFichier: nomFichier, envoyer: envoyer));
  }

  /// UN essai d'envoi d'un message de la file : la charge (corps JSON) et sa pièce jointe.
  static Future<IssueEnvoi> envoyer(MessageCourriel m) async {
    final t = transport;
    if (t == null) return const IssueEnvoi.echec('poste', 'Ce poste n’est relié ni à la mère ni au relais : la demande attend sur ce poste.');
    final Map<String, Object?> charge;
    try {
      charge = (jsonDecode(m.corps) as Map).cast<String, Object?>();
    } catch (_) {
      return const IssueEnvoi.refus('poste', 'La demande enregistrée sur ce poste est illisible.');
    }
    final p = m.piece;
    if (p != null && p['b64'] is String) charge['piece'] = {'nom': p['nom'], 'mime': p['mime'], 'b64': p['b64']};
    final (statut, j) = await t(charge);
    if (statut == 200 && j['envoye'] == true) return const IssueEnvoi.parti();
    final code = '${j['code'] ?? 'http_$statut'}';
    final motif = '${j['motif'] ?? ''}'.trim().isEmpty ? 'Refus ($statut).' : '${j['motif']}';
    final geste = '${j['geste'] ?? ''}'.trim();
    final detail = geste.isEmpty ? motif : '$motif $geste.';
    return accRefusContactDefinitif(statut) ? IssueEnvoi.refus(code, detail) : IssueEnvoi.echec(code, detail);
  }

  /// Le libellé de l'état d'une demande : envoyée, en attente, refusée.
  static String libelle(MessageCourriel m) => switch (m.etat) {
        'parti' => accTransmissionEnvoyee,
        'echec_definitif' => accTransmissionRefusee,
        _ => accTransmissionEnAttente,
      };

  /// Pour les essais : oublie les files en mémoire (le fichier du dossier reste).
  static void oublierFilesPourTests() {
    for (final f in _files.values) {
      f.dispose();
    }
    _files.clear();
  }
}
