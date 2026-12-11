/// Accueil M2 — LE CIRCUIT DU PATIENT EN CONSULTATION (Direction, 06/12/2026) :
/// « Enregistrer l'arrivée » (agenda, rendez-vous) → file d'attente, EN ATTENTE DES CONSTANTES → constantes saisies → PRÊT POUR LE MÉDECIN → EN CONSULTATION → clôture et
/// envoi en caisse.
///
/// L'étape est portée par le ticket de la file (`etape`), en plus de son état historique (`etat` : attente / servi), que rien ici ne change de sens : un ticket SANS étape
/// (autres postes, tickets d'avant le circuit) reste hors circuit et se lit comme avant. Deux étapes se DÉDUISENT de ce qui est écrit ailleurs, sans double saisie : un relevé
/// de constantes du patient postérieur à son arrivée le rend « prêt pour le médecin » ; la consultation terminée de son rendez-vous clôt le ticket.
/// Un refus se nomme : `code`, `motif`, `geste`.
library;

import 'ag_commun.dart';
import 'ag_file.dart';
import 'ag_rendezvous.dart';

const agEtapeConstantes = 'constantes';
const agEtapePret = 'pret';
const agEtapeConsultation = 'consultation';
const agEtapeClos = 'clos';

class AgEtape {
  const AgEtape(this.code, this.libelle, this.ton);
  final String code;
  final String libelle;
  final String ton;
}

const agEtapes = [
  AgEtape(agEtapeConstantes, 'En attente des constantes', 'warning'),
  AgEtape(agEtapePret, 'Prêt pour le médecin', 'info'),
  AgEtape(agEtapeConsultation, 'En consultation', 'navy'),
  AgEtape(agEtapeClos, 'Clôturé — envoyé en caisse', 'success'),
];

AgEtape? agEtapeParCode(Object? code) {
  for (final e in agEtapes) {
    if (e.code == code) return e;
  }
  return null;
}

/// Un refus du circuit : ce qui est refusé, pourquoi, et le geste qui corrige.
class RefusAg implements Exception {
  const RefusAg(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;

  String get message => '$motif $geste ($code)';

  @override
  String toString() => message;
}

bool _archive(AgFiche f) => f['statut'] == 'archive';

bool _memePatient(AgFiche a, AgFiche t) =>
    (agVrai(t['patientId']) && a['patientId'] == t['patientId']) || (agVrai(t['patientCode']) && a['patientCode'] == t['patientCode']);

/// Le relevé de constantes qui rend le patient prêt : le plus récent du patient, pris à l'arrivée ou après. `null` : aucun.
AgFiche? agConstantesDepuisArrivee(AgFiche ticket, Iterable<AgFiche> constantes) {
  final arrivee = agDate(ticket['arriveeLe']);
  AgFiche? dernier;
  DateTime? quand;
  for (final c in constantes) {
    if (_archive(c) || !_memePatient(c, ticket)) continue;
    final d = agDate(c['dateHeure'] ?? c['date']);
    if (d == null) continue;
    if (arrivee != null && d.isBefore(arrivee)) continue;
    if (quand == null || d.isAfter(quand)) {
      dernier = c;
      quand = d;
    }
  }
  return dernier;
}

/// L'étape d'un ticket ; `null` pour un ticket hors circuit. [constantes] et [consultations] : les collections actives, d'où deux étapes se déduisent.
String? agEtapeDe(AgFiche ticket, {Iterable<AgFiche> constantes = const [], Iterable<AgFiche> consultations = const []}) {
  final e = agEtapeParCode(ticket['etape'])?.code;
  if (e == null) return null;
  if (e == agEtapeClos) return e;
  if (agVrai(ticket['rdvId'])) {
    for (final c in consultations) {
      if (c['id'] == ticket['rdvId'] && !_archive(c) && agEstApure(c)) return agEtapeClos;
    }
  }
  if (e == agEtapeConstantes && agConstantesDepuisArrivee(ticket, constantes) != null) return agEtapePret;
  return e;
}

/// « Enregistrer l'arrivée » d'un rendez-vous : le ticket de la file de consultation, à l'étape « en attente des constantes », rattaché au rendez-vous et à son praticien.
/// Refus : rendez-vous déjà honoré, non honoré, sans dossier (les constantes s'écrivent au dossier), arrivée déjà enregistrée.
AgFiche agTicketArrivee(
    {required AgFiche rdv, required Iterable<AgFiche> patients, required Iterable<AgFiche> tous, required DateTime maintenant, String poste = 'consultation'}) {
  if (agEstApure(rdv)) {
    throw const RefusAg('RDV_DEJA_HONORE', 'Ce rendez-vous est déjà honoré : la consultation a eu lieu.', 'Prendre un nouveau rendez-vous, ou enregistrer un passage sans rendez-vous.');
  }
  if (rdv['statut'] == 'non_honore') {
    throw const RefusAg('RDV_NON_HONORE', 'Ce rendez-vous est constaté non honoré.', 'Enregistrer un passage sans rendez-vous si la personne se présente.');
  }
  final code = '${rdv['patientCode'] ?? ''}';
  final aDossier = patients.any((p) => p['code'] == code && !_archive(p));
  if (!aDossier) {
    throw const RefusAg('DOSSIER_REQUIS', 'Cette venue n’est rattachée à aucun dossier du répertoire : les constantes ne peuvent pas être écrites.',
        'Ouvrir le dossier au répertoire des patients, puis le rattacher au rendez-vous.');
  }
  for (final t in tous) {
    if (!_archive(t) && t['rdvId'] == rdv['id'] && agVrai(rdv['id'])) {
      throw RefusAg('ARRIVEE_DEJA_ENREGISTREE', 'L’arrivée de ce rendez-vous est déjà enregistrée (numéro ${t['numero']}).', 'Suivre le patient à la file d’attente.');
    }
  }
  final priorite = agEstUrgent(rdv) ? 'urgence' : (rdv['sansRendezVous'] == true ? 'ordre_arrivee' : 'rdv');
  return {
    ...agTicket(
        poste: poste,
        patientCode: code,
        priorite: priorite,
        motif: '${rdv['motif'] ?? ''}',
        praticien: agVrai(rdv['medecin']) ? '${rdv['medecin']}' : null,
        patients: patients,
        tous: tous,
        maintenant: maintenant),
    'etape': agEtapeConstantes,
    'rdvId': rdv['id'],
    'rdvReference': rdv['reference'],
  };
}

/// Ce que l'arrivée écrit sur le rendez-vous : il est EN COURS, à l'heure d'arrivée tracée.
AgFiche agPatchArriveeRdv(DateTime maintenant) => {'statut': 'en_cours', 'heureArrivee': agInstant(maintenant)};

/// « Constantes saisies » à la main (le relevé a été pris sur papier ou sur un autre poste) : le ticket devient prêt, l'agent et l'instant sont tracés.
AgFiche agPatchPret(AgFiche ticket, String agent, DateTime maintenant, {String? etape}) {
  final e = etape ?? agEtapeParCode(ticket['etape'])?.code;
  if (e != agEtapeConstantes) {
    throw RefusAg('ETAPE_INATTENDUE', 'Ce patient n’est pas en attente des constantes (${agEtapeParCode(e)?.libelle ?? 'hors circuit'}).', 'Aucun geste : l’étape est déjà franchie.');
  }
  return {'etape': agEtapePret, 'pretLe': agInstant(maintenant), 'pretPar': agent};
}

/// L'appel par le médecin : le patient entre EN CONSULTATION. Refusé tant que les constantes manquent — sauf urgence, qui passe devant tout (elle se prend d'abord).
AgFiche agPatchAppelCircuit(AgFiche ticket, String agent, DateTime maintenant, {String? etape}) {
  final e = etape ?? agEtapeParCode(ticket['etape'])?.code;
  if (e == null) return agPatchAppel(agent, maintenant);
  if (e == agEtapeConsultation || e == agEtapeClos) {
    throw RefusAg('ETAPE_INATTENDUE', 'Ce patient est déjà ${e == agEtapeClos ? 'sorti du circuit' : 'en consultation'}.', 'Aucun geste : l’étape est déjà franchie.');
  }
  final urgent = agPriorite(ticket['priorite']).rang <= 2;
  if (e == agEtapeConstantes && !urgent) {
    throw const RefusAg('CONSTANTES_ATTENDUES', 'Les constantes de ce patient ne sont pas encore saisies.',
        'Saisir ses constantes (écran « Constantes »), ou relever sa priorité en urgence avec un motif.');
  }
  return {...agPatchAppel(agent, maintenant), 'etape': agEtapeConsultation};
}

/// La clôture : la consultation est terminée, le patient est envoyé en caisse.
AgFiche agPatchCloture(String agent, DateTime maintenant) => {'etape': agEtapeClos, 'closLe': agInstant(maintenant), 'closPar': agent};

/// Réaffecter le patient à un autre médecin (ou à la file commune, [praticien] vide) : motif obligatoire, l'ancien praticien reste écrit (RG-12, rien n'est effacé).
AgFiche agPatchReaffecter(AgFiche ticket, String? praticien, String motif, String agent, DateTime maintenant, {String? etape}) {
  final e = etape ?? agEtapeParCode(ticket['etape'])?.code;
  if (e == agEtapeClos || ticket['etat'] == 'clos') {
    throw const RefusAg('CIRCUIT_CLOS', 'Ce patient est sorti du circuit : il ne se réaffecte plus.', 'Prendre un nouveau rendez-vous si un autre médecin doit le voir.');
  }
  final nouveau = agVrai(praticien) ? praticien!.trim() : '';
  final ancien = agVrai(ticket['praticien']) ? '${ticket['praticien']}' : '';
  if (nouveau == ancien) {
    throw const RefusAg('MEME_PRATICIEN', 'Le patient est déjà affecté à ce praticien.', 'Choisir un autre praticien, ou la file commune.');
  }
  if (motif.trim().isEmpty) {
    throw const RefusAg('MOTIF_REQUIS', 'La réaffectation demande un motif.', 'Écrire pourquoi le patient change de médecin.');
  }
  final historique = [
    ...((ticket['reaffectations'] as List?) ?? const []),
    {'de': ancien.isEmpty ? null : ancien, 'vers': nouveau.isEmpty ? null : nouveau, 'motif': motif.trim(), 'par': agent, 'le': agInstant(maintenant)},
  ];
  return {'praticien': nouveau.isEmpty ? null : nouveau, 'reaffectations': historique};
}

// --- le statut de facturation d'un rendez-vous ou d'une visite ------------------------------------------------------------------------------

class AgFacturation {
  const AgFacturation(this.code, this.libelle, this.ton);
  final String code;
  final String libelle;
  final String ton;
}

const agFacturations = [
  AgFacturation('a_facturer', 'À facturer', 'warning'),
  AgFacturation('en_caisse', 'Envoyé en caisse', 'info'),
  AgFacturation('facture_mecef', 'Facturé MECeF', 'success'),
  AgFacturation('pris_en_charge', 'Pris en charge M10', 'navy'),
];

/// Les factures actives d'un rendez-vous : celle qui le désigne (`consultationId`, ou `factureId` de la fiche), à défaut celles du patient à la date du rendez-vous.
List<AgFiche> agFacturesDe(AgFiche rdv, Iterable<AgFiche> factures) {
  final actives = [for (final f in factures) if (!_archive(f) && f['proforma'] != true) f];
  final liees = [
    for (final f in actives)
      if ((agVrai(rdv['id']) && f['consultationId'] == rdv['id']) || (agVrai(rdv['factureId']) && f['id'] == rdv['factureId'])) f
  ];
  if (liees.isNotEmpty) return liees;
  final jour = agJour(rdv['date']);
  return [
    for (final f in actives)
      if (agVrai(rdv['patientId']) && f['patientId'] == rdv['patientId'] && agDebutTexte(f['date'], 10) == jour) f
  ];
}

/// Le statut de facturation : `null` tant que la personne n'est pas venue (planifié, reporté, non honoré : rien à facturer). Lu sur les factures, jamais saisi.
AgFacturation? agStatutFacturation(AgFiche rdv, Iterable<AgFiche> factures) {
  if (rdv['statut'] != 'en_cours' && !agEstApure(rdv)) return null;
  final l = agFacturesDe(rdv, factures);
  if (l.isEmpty) return agFacturations[0];
  if (l.any((f) => agVrai(f['priseEnChargePersonnel']))) return agFacturations[3];
  if (l.any((f) => f['statutMecef'] == 'valide' || agVrai(f['numeroMecef']))) return agFacturations[2];
  return agFacturations[1];
}

bool agFiltreFacturation(AgFiche rdv, String valeur, Iterable<AgFiche> factures) => (agStatutFacturation(rdv, factures)?.code ?? 'sans_objet') == valeur;

// --- l'écran d'appel par box -------------------------------------------------------------------------------------------------------------

/// Un box de l'écran d'appel : le praticien (ou la file commune), le ticket en cours, les suivants. [nominatif] : le réglage de la clinique — ANONYME par défaut (un numéro,
/// jamais un nom ni un motif), nominatif si elle le décide.
class AgBoxAppel {
  const AgBoxAppel(this.box, this.praticien, this.enCours, this.suivants, this.enAttente);
  final String box;
  final String? praticien;
  final AgFiche? enCours;
  final List<AgFiche> suivants;
  final int enAttente;
}

/// Ce que l'écran d'appel écrit pour un ticket : le numéro seul, ou le numéro et le nom si le réglage le veut. Jamais le motif.
String agLibelleAppel(AgFiche t, {required bool nominatif}) =>
    nominatif && agVrai(t['patient']) ? '${t['numero']} — ${t['patient']}' : '${t['numero']}';

/// Les box de la consultation : un par praticien nommé (ordre alphabétique), puis la file commune. Le ticket en cours est le DERNIER appelé du box.
List<AgBoxAppel> agBoxAppel(Iterable<AgFiche> tickets, {String poste = 'consultation'}) {
  final actifs = [for (final t in tickets) if (!_archive(t) && t['poste'] == poste) t];
  final file = agFileTriee(actifs, poste);
  final noms = <String>{
    for (final t in actifs)
      if (agVrai(t['praticien']) && (t['etat'] == 'attente' || t['etat'] == 'servi')) '${t['praticien']}'
  }.toList()
    ..sort();
  AgBoxAppel box(String libelle, String? praticien) {
    bool du(AgFiche t) => praticien == null ? !agVrai(t['praticien']) : t['praticien'] == praticien;
    final servis = agTrierTexte(actifs.where((t) => t['etat'] == 'servi' && du(t) && agEtapeParCode(t['etape'])?.code != agEtapeClos),
        (t) => agVrai(t['serviLe']) ? '${t['serviLe']}' : '');
    final attente = [for (final t in file) if (du(t)) t];
    return AgBoxAppel(libelle, praticien, servis.isEmpty ? null : servis.last, attente.take(3).toList(), attente.length);
  }

  return [
    for (final (i, n) in noms.indexed) box('Box ${i + 1}', n),
    box('File commune', null),
  ];
}

/// « Suivant » : le premier ticket en attente du box qui peut être appelé (prêt, urgent, ou hors circuit). `null` : personne.
AgFiche? agSuivantDuBox(AgBoxAppel b, {Iterable<AgFiche> constantes = const [], Iterable<AgFiche> consultations = const []}) {
  for (final t in b.suivants) {
    final e = agEtapeDe(t, constantes: constantes, consultations: consultations);
    if (e == null || e == agEtapePret || agPriorite(t['priorite']).rang <= 2) return t;
  }
  return null;
}

/// « Répéter » : l'appel est redit, l'instant et l'agent sont tracés (le compteur ne sert qu'à l'affichage).
AgFiche agPatchRepeterAppel(AgFiche ticket, String agent, DateTime maintenant) =>
    {'rappels': ((ticket['rappels'] as num?) ?? 0) + 1, 'dernierRappelLe': agInstant(maintenant), 'dernierRappelPar': agent};
