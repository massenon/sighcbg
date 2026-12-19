import 'package:sigh_domaine/sigh_domaine.dart' as d;

import '../modules/m3/surv_administrations.dart' show EcranAdministrations;
import 'magasin.dart';

/// L'issue de l'application d'un dépôt « Mon service » par la mère : l'état de la fiche (`appliquee`, `sans_effet`, `refusee`) et, pour un refus ou un « sans effet », le code, le motif et le geste.
typedef IssueService = ({String etat, String? code, String? motif, String? geste});

/// « FAIT » ET « ADMINISTRER » DEPUIS LE TÉLÉPHONE D'UN SOIGNANT, côté MÈRE (Direction, 23/11/2026).
///
/// Le téléphone n'écrit rien lui-même : il dépose un geste signé (`validationsDeposees`, genres `service_soin_fait` et `service_administrer`) que la mère a déjà contrôlé à l'arrivée (rôle et service fixés à
/// l'appairage, empreinte, geste réservé, publication ouverte). Ici elle le CONTRÔLE ENCORE avec sa matrice en force et APPLIQUE par les gestes existants de l'écran du poste (la feuille de soins, les
/// administrations : mêmes règles, mêmes refus nommés), sous le nom de l'agent. Aucune règle n'est recopiée : l'administration passe par `EcranAdministrations.administrer` (`hosAdministrer`), le « Fait » pose
/// les mêmes champs que `EcranSoins.soinFait`. Cloisonnement (RG-13) : le patient du soin doit être hospitalisé EN COURS dans le SERVICE (aile) fixé au téléphone, sinon `HORS_SERVICE`. Rejouable sans effet
/// double : un soin déjà fait ou un passage déjà administré rend « sans effet ».
class ExecutionServicePoste {
  const ExecutionServicePoste._();

  static IssueService _refus(String code, String motif, String geste) => (etat: d.valDepotRefusee, code: code, motif: motif, geste: geste);

  /// Le service (aile) d'un patient hospitalisé EN COURS, `null` s'il ne l'est pas.
  static String? serviceDuPatient(Magasin m, Object? patientId) {
    for (final a in d.hosEnCours(m.collection('admissions').actives)) {
      if ('${a['patientId']}' == '$patientId' && '$patientId'.isNotEmpty) return d.hosServiceDeChambre(d.hosChambreDeAdmission(a));
    }
    return null;
  }

  /// Applique le dépôt [depot] ; [gestes] : les gestes réservés EN FORCE de la mère ; [maintenant] : l'heure de la mère.
  static IssueService appliquer(Magasin m, Map<String, Object?> depot, {required d.DroitsGestes gestes, required DateTime maintenant, String Function()? auteurMere}) {
    final role = '${depot['demandeRole'] ?? ''}';
    final controle = d.mobDepotServiceControler(depot, fonctionAppairee: role, peutExecuter: d.mobPeutExecuterService(gestes, role));
    if (controle != null) return _refus(controle.code, controle.motif, controle.geste);
    final service = '${depot['serviceAppareil'] ?? ''}';
    if (service.isEmpty) return _refus(d.mobRefusServiceNonAffecte.code, d.mobRefusServiceNonAffecte.motif, d.mobRefusServiceNonAffecte.geste);
    // L'UTILISATEUR ATTRIBUÉ au téléphone (24/11/2026, fixé par la mère sur le dépôt, jamais déclaré par le téléphone) : le geste est fait EN SON NOM.
    final attribue = '${depot[d.mobChampUtilisateurAppareil] ?? ''}';
    final compteAttribue = attribue.isEmpty ? null : m.collection('utilisateurs').parId(attribue);
    final agentAttribue = compteAttribue == null ? null : d.agentDepuisCompte(compteAttribue, personnel: m.collection('personnel').actives, soignants: m.collection('soignants').actives);
    final auteur = agentAttribue?.nom ?? '${depot['demandePar']}';
    final cible = '${depot['cible']}';
    final iso = maintenant.toUtc().toIso8601String();
    final mere = (auteurMere ?? () => 'Poste mère')();

    if (depot['genre'] == d.mobGenreServiceFait) {
      final taches = m.collection('taches');
      final tache = taches.parId(cible);
      if (tache == null || tache['type'] != 'acte') {
        return _refus('SOIN_INTROUVABLE', 'Cet ordre n’existe plus (ou n’est pas un acte à exécuter) à la feuille de soins de la clinique.', 'Rafraîchir « Mon service »');
      }
      final svc = serviceDuPatient(m, tache['patientId']);
      if (svc != service) {
        final r = d.mobRefusHorsService(service);
        return _refus(r.code, r.motif, r.geste);
      }
      if (tache['statut'] == 'fait') {
        return (etat: d.valDepotSansEffet, code: 'SOIN_DEJA_FAIT', motif: 'Cet ordre était déjà marqué fait par ${tache['faitPar'] ?? 'un autre agent'}.', geste: null);
      }
      final ord = m.collection('ordonnances');
      if (ord.parId(tache['ordonnanceId']) != null) {
        ord.mettreAJour(tache['ordonnanceId'], {'statutActes': 'fait', 'actesFaitsLe': iso, 'actesFaitsPar': auteur}, journaliser: false);
      }
      taches.mettreAJour(tache['id'], {'statut': 'fait', 'faitLe': iso, 'faitPar': auteur}, journaliser: false);
      m.journaliser('Soins : ordre exécuté depuis un téléphone', 'M3', 'Tâche', '${tache['reference'] ?? tache['id']}', {'statut': tache['statut']},
          {'statut': 'fait', 'fait par': auteur, 'appliqué par': mere, 'dépôt': depot['id'], 'service': service});
      return (etat: d.valDepotAppliquee, code: null, motif: null, geste: null);
    }

    // Administrer : la cible est « prescription|ligne ».
    final p = cible.lastIndexOf('|');
    final ligneIndex = p < 0 ? null : int.tryParse(cible.substring(p + 1));
    if (p < 0 || ligneIndex == null) return _refus('DEPOT_INCOMPLET', 'Le dépôt ne désigne pas une ligne de prescription.', 'Refaire le geste depuis « Mon service »');
    final prescriptionId = cible.substring(0, p);
    final pres = m.collection('prescriptions').parId(prescriptionId);
    if (pres == null) return _refus('SOIN_INTROUVABLE', 'Cette prescription n’existe plus à la clinique.', 'Rafraîchir « Mon service »');
    final svc = serviceDuPatient(m, pres['patientId']);
    if (svc != service) {
      final r = d.mobRefusHorsService(service);
      return _refus(r.code, r.motif, r.geste);
    }
    final due = EcranAdministrations.lignesDues(m).where((l) => (l['prescription'] as Map)['id'] == prescriptionId && l['ligneIndex'] == ligneIndex).firstOrNull;
    if (due == null) {
      final nb = ((pres['lignes'] as List?)?.length ?? 0);
      final faites = m.collection('administrations').actives.where((a) => a['prescriptionId'] == prescriptionId && a['ligneIndex'] == ligneIndex).length;
      if (ligneIndex < nb && pres['statut'] != 'en_cours') {
        return (etat: d.valDepotSansEffet, code: 'ADMINISTRATION_DEJA_FAITE', motif: 'Cette prescription est servie en entier ($faites passage(s) enregistré(s)).', geste: null);
      }
      return _refus('ADMINISTRATION_NON_DUE', 'Ce passage n’est pas dû au service d’hospitalisation (le rang du passage décide du secteur).', 'Rafraîchir « Mon service »');
    }
    // Téléphone ATTRIBUÉ : l'exécutant est le soignant rattaché au compte attribué (dossier du personnel, sinon son nom), plus le nom saisi à l'appairage. Sans rattachement, le refus
    // est nommé `AGENT_NON_RATTACHE` : `EXECUTANT_INCONNU` ne vaut que pour un téléphone non attribué.
    if (attribue.isNotEmpty) {
      final soignants = m.collection('soignants').actives.where((x) => x['execute'] == true);
      final execA = agentAttribue == null
          ? null
          : (soignants.where((x) => agentAttribue.personnelId != null && '${x['personnelId']}' == agentAttribue.personnelId).firstOrNull ??
              soignants.where((x) => '${x['nomComplet']}'.trim().toLowerCase() == agentAttribue.nom.trim().toLowerCase()).firstOrNull);
      if (execA == null) {
        return _refus('AGENT_NON_RATTACHE', 'Le compte attribué à ce téléphone n’est rattaché à aucun soignant qui exécute les soins à la clinique.',
            'Rattacher le compte à son dossier du personnel (Utilisateurs), puis refaire le geste');
      }
      return _administrer(m, due, pres, prescriptionId, execA, auteur, depot, maintenant, mere, service);
    }
    // L'exécutant est l'agent du téléphone, retrouvé par son NOM dans les soignants qui exécutent les soins (jamais une identité choisie sur le téléphone).
    final nom = auteur.trim().toLowerCase();
    final exec = m.collection('soignants').actives.where((x) => '${x['nomComplet']}'.trim().toLowerCase() == nom && x['execute'] == true).firstOrNull;
    if (exec == null) {
      // L'exécutant est retrouvé par le NOM d'appairage, sinon refus nommé ; la phrase se lit sans jargon sur le téléphone (Direction, 23/11/2026).
      return _refus(d.mobCodeExecutantInconnu, '${d.mobTexteExecutantInconnu} (nom reçu : « $auteur », aucun soignant qui exécute les soins ne le porte à la clinique).', d.mobGesteExecutantInconnu);
    }
    return _administrer(m, due, pres, prescriptionId, exec, auteur, depot, maintenant, mere, service);
  }

  /// L'administration elle-même, par le geste de l'écran du poste (`hosAdministrer`), au nom de [auteur] (l'utilisateur attribué, ou le nom d'appairage d'un téléphone non attribué).
  static IssueService _administrer(Magasin m, Map<String, Object?> due, Map<String, Object?> pres, String prescriptionId, Map<String, Object?> exec, String auteur,
      Map<String, Object?> depot, DateTime maintenant, String mere, String service) {
    try {
      final res = EcranAdministrations.administrer(m, due, {'executantId': exec['id'], 'observation': '${depot['observation'] ?? ''}'}, maintenant);
      if (!res.ok) return _refus('ADMINISTRATION_REFUSEE', '${res.motif}', 'Corriger la cause à la clinique, puis refaire le geste');
      m.journaliser('Soins : administration depuis un téléphone', 'M3', 'Administration', '${pres['reference'] ?? prescriptionId}', null,
          {'rang': res.rang, 'exécutant': auteur, 'appliqué par': mere, 'dépôt': depot['id'], 'service': service});
      return (etat: d.valDepotAppliquee, code: null, motif: null, geste: null);
    } on d.HosErreur catch (e) {
      return _refus('ADMINISTRATION_REFUSEE', e.message, 'Rafraîchir « Mon service »');
    }
  }
}
