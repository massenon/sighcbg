/// F5 — LES NOTIFICATIONS NE NOMMENT PERSONNE (VD-17 suite, Direction, 09/12/2026).
///
/// Une NOTIFICATION (la cloche, vue par d'autres que l'auteur du geste) dit le NOMBRE seul et « Voir » ouvre l'écran, filtré quand l'écran porte le filtre : jamais le nom d'un
/// patient ni celui d'un agent, même seul (« 1 sortie proposée », pas « Sortie proposée — NOM Prénom »). Les TOASTS de confirmation montrés à l'AUTEUR du geste gardent le nom.
///
/// Ce fichier porte le texte (un seul endroit) et le contrôle : [notifRefusNominative] refuse une notification dont le texte contient un nom connu (refus nommé).
library;

/// « 1 sortie proposée », « 3 sorties proposées » : le nombre, puis le libellé au singulier ou au pluriel.
String notifCompte(int n, String singulier, String pluriel) => '$n ${n > 1 ? pluriel : singulier}';

/// Les champs d'une notification qui portent du TEXTE lu par d'autres.
const List<String> notifChampsTexte = ['libelle', 'detail', 'titre', 'message'];

/// Les clés de fiche qui portent un NOM de personne (patient ou agent) : leur valeur ne s'écrit jamais dans le texte d'une notification.
const List<String> notifClesNominatives = [
  'patient',
  'nomPatient',
  'medecin',
  'prescripteur',
  'visiteur',
  'agent',
  'nomComplet',
  'nom',
  'prenom',
  'auteur',
  'declarePar',
  'publiePar',
];

/// Les noms d'une fiche (patient, agent…) que le texte d'une notification ne doit pas contenir.
List<String> notifNomsDe(Map<String, Object?> fiche) => [
      for (final k in notifClesNominatives)
        if ('${fiche[k] ?? ''}'.trim().length >= 3) '${fiche[k]}'.trim(),
    ];

String _plat(Object? v) => '${v ?? ''}'.toLowerCase();

/// Le refus NOMMÉ d'une notification dont le texte (libellé, détail, titre, message) contient l'un des [noms] (insensible à la casse ; un nom de moins de 3 caractères n'est pas
/// cherché) : `NOTIFICATION_NOMINATIVE`. `null` : la notification ne nomme personne.
({String code, String motif, String geste})? notifRefusNominative(Map<String, Object?> notification, Iterable<Object?> noms) {
  for (final n in noms) {
    final nom = '${n ?? ''}'.trim();
    if (nom.length < 3) continue;
    for (final champ in notifChampsTexte) {
      if (_plat(notification[champ]).contains(nom.toLowerCase())) {
        return (
          code: 'NOTIFICATION_NOMINATIVE',
          motif: 'La notification nomme une personne (« $nom », champ $champ) : une notification ne dit que le nombre.',
          geste: 'Écrire le nombre seul (« 1 … ») et laisser « Voir » ouvrir l’écran filtré ; le nom ne figure que dans le toast montré à l’auteur.',
        );
      }
    }
  }
  return null;
}
