// LE CIRCUIT DU PATIENT EN CONSULTATION (Direction, 06/12/2026) : arrivée → en attente des constantes → prêt pour le médecin → en consultation → clôture et envoi en caisse ;
// réaffectation à un autre médecin ; statut de facturation d'un rendez-vous ; box de l'écran d'appel (ticket anonyme ou nominatif).
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final maintenant = DateTime.utc(2026, 12, 6, 9, 0);
  final patients = <AgFiche>[
    {'id': 'PAT1', 'code': 'ESSAI/1/26', 'nom': 'ESSAI', 'prenom': 'Un', 'statut': 'actif'},
    {'id': 'PAT2', 'code': 'ESSAI/2/26', 'nom': 'ESSAI', 'prenom': 'Deux', 'statut': 'actif'},
  ];
  AgFiche rdv({String id = 'CON1', String statut = 'planifiee', String code = 'ESSAI/1/26', String patientId = 'PAT1', String? medecin = 'ESSAI Médecin'}) => {
        'id': id,
        'reference': 'RDV-00001',
        'patientId': patientId,
        'patientCode': code,
        'patient': 'ESSAI Un',
        'medecin': medecin,
        'motif': 'Contrôle',
        'type': 'Consultation',
        'date': '2026-12-06T09:00:00.000Z',
        'statut': statut,
      };

  RefusAg refus(void Function() f) {
    try {
      f();
    } on RefusAg catch (e) {
      return e;
    }
    fail('aucun refus');
  }

  group('enregistrer l\'arrivée', () {
    test('le ticket entre en file de consultation, en attente des constantes, rattaché au rendez-vous et à son praticien', () {
      final t = agTicketArrivee(rdv: rdv(), patients: patients, tous: const [], maintenant: maintenant);
      expect(t['poste'], 'consultation');
      expect(t['etat'], 'attente');
      expect(t['etape'], agEtapeConstantes);
      expect(t['rdvId'], 'CON1');
      expect(t['praticien'], 'ESSAI Médecin');
      expect(t['priorite'], 'rdv');
      expect(t['patientId'], 'PAT1');
      expect(agEtapeDe(t), agEtapeConstantes);
      expect(agPatchArriveeRdv(maintenant)['statut'], 'en_cours');
    });

    test('un passage sans rendez-vous garde l\'ordre d\'arrivée', () {
      final t = agTicketArrivee(rdv: {...rdv(), 'sansRendezVous': true}, patients: patients, tous: const [], maintenant: maintenant);
      expect(t['priorite'], 'ordre_arrivee');
    });

    test('refus nommés : déjà honoré, non honoré, sans dossier, arrivée déjà enregistrée', () {
      expect(refus(() => agTicketArrivee(rdv: rdv(statut: 'terminee'), patients: patients, tous: const [], maintenant: maintenant)).code, 'RDV_DEJA_HONORE');
      expect(refus(() => agTicketArrivee(rdv: rdv(statut: 'non_honore'), patients: patients, tous: const [], maintenant: maintenant)).code, 'RDV_NON_HONORE');
      final r = refus(() => agTicketArrivee(rdv: rdv(code: 'NON-PATIENT'), patients: patients, tous: const [], maintenant: maintenant));
      expect(r.code, 'DOSSIER_REQUIS');
      expect(r.motif, isNotEmpty);
      expect(r.geste, isNotEmpty);
      final t = {...agTicketArrivee(rdv: rdv(), patients: patients, tous: const [], maintenant: maintenant), 'id': 'FIL1'};
      expect(refus(() => agTicketArrivee(rdv: rdv(), patients: patients, tous: [t], maintenant: maintenant)).code, 'ARRIVEE_DEJA_ENREGISTREE');
      // Un ticket archivé ne retient pas l'arrivée (RG-14 : archivé, pas supprimé).
      expect(agTicketArrivee(rdv: rdv(), patients: patients, tous: [{...t, 'statut': 'archive'}], maintenant: maintenant)['etape'], agEtapeConstantes);
    });
  });

  group('les étapes', () {
    final t = {...agTicketArrivee(rdv: rdv(), patients: patients, tous: const [], maintenant: maintenant), 'id': 'FIL1'};

    test('un relevé de constantes postérieur à l\'arrivée rend le patient prêt ; un relevé antérieur, ou d\'un autre patient, non', () {
      AgFiche releve(String patientId, DateTime d) => {'id': 'K', 'patientId': patientId, 'dateHeure': agInstant(d), 'statut': 'actif'};
      expect(agEtapeDe(t, constantes: [releve('PAT1', maintenant.subtract(const Duration(hours: 3)))]), agEtapeConstantes);
      expect(agEtapeDe(t, constantes: [releve('PAT2', maintenant.add(const Duration(minutes: 5)))]), agEtapeConstantes);
      expect(agEtapeDe(t, constantes: [releve('PAT1', maintenant.add(const Duration(minutes: 5)))]), agEtapePret);
      expect(agEtapeDe(t, constantes: [{...releve('PAT1', maintenant.add(const Duration(minutes: 5))), 'statut': 'archive'}]), agEtapeConstantes);
    });

    test('l\'appel est refusé tant que les constantes manquent, sauf urgence ; il met le patient en consultation', () {
      final r = refus(() => agPatchAppelCircuit(t, 'ESSAI Médecin', maintenant));
      expect(r.code, 'CONSTANTES_ATTENDUES');
      expect(r.geste, contains('Constantes'));
      final p = agPatchAppelCircuit(t, 'ESSAI Médecin', maintenant, etape: agEtapePret);
      expect(p['etat'], 'servi');
      expect(p['etape'], agEtapeConsultation);
      expect(p['appelePar'], 'ESSAI Médecin');
      expect(agPatchAppelCircuit({...t, 'priorite': 'urgence_vitale'}, 'ESSAI Médecin', maintenant)['etape'], agEtapeConsultation);
      expect(refus(() => agPatchAppelCircuit({...t, 'etape': agEtapeConsultation}, 'x', maintenant)).code, 'ETAPE_INATTENDUE');
    });

    test('un ticket hors circuit s\'appelle comme avant', () {
      final ancien = {...t}..remove('etape');
      expect(agEtapeDe(ancien), isNull);
      expect(agPatchAppelCircuit(ancien, 'x', maintenant), agPatchAppel('x', maintenant));
    });

    test('« constantes saisies » à la main : tracé ; refusé hors de l\'étape', () {
      final p = agPatchPret(t, 'ESSAI Infirmier', maintenant);
      expect(p['etape'], agEtapePret);
      expect(p['pretPar'], 'ESSAI Infirmier');
      expect(refus(() => agPatchPret({...t, 'etape': agEtapePret}, 'x', maintenant)).code, 'ETAPE_INATTENDUE');
    });

    test('la consultation terminée du rendez-vous clôt le ticket ; la clôture se trace', () {
      final enCs = {...t, 'etape': agEtapeConsultation, 'etat': 'servi'};
      expect(agEtapeDe(enCs, consultations: [rdv(statut: 'en_cours')]), agEtapeConsultation);
      expect(agEtapeDe(enCs, consultations: [rdv(statut: 'terminee')]), agEtapeClos);
      expect(agPatchCloture('ESSAI Médecin', maintenant)['etape'], agEtapeClos);
    });
  });

  group('réaffecter à un autre médecin', () {
    final t = {...agTicketArrivee(rdv: rdv(), patients: patients, tous: const [], maintenant: maintenant), 'id': 'FIL1'};
    test('le motif est obligatoire, l\'ancien praticien reste écrit', () {
      expect(refus(() => agPatchReaffecter(t, 'ESSAI Autre', ' ', 'agent', maintenant)).code, 'MOTIF_REQUIS');
      expect(refus(() => agPatchReaffecter(t, 'ESSAI Médecin', 'absence', 'agent', maintenant)).code, 'MEME_PRATICIEN');
      expect(refus(() => agPatchReaffecter({...t, 'etape': agEtapeClos}, 'ESSAI Autre', 'absence', 'agent', maintenant)).code, 'CIRCUIT_CLOS');
      final p = agPatchReaffecter(t, 'ESSAI Autre', 'absence du praticien', 'agent', maintenant);
      expect(p['praticien'], 'ESSAI Autre');
      final h = (p['reaffectations'] as List).single as Map;
      expect(h['de'], 'ESSAI Médecin');
      expect(h['vers'], 'ESSAI Autre');
      expect(h['motif'], 'absence du praticien');
      expect(h['par'], 'agent');
      // Vers la file commune, puis une seconde réaffectation : l'historique s'allonge, rien n'est effacé.
      final q = agPatchReaffecter({...t, ...p}, '', 'retour en file commune', 'agent', maintenant);
      expect(q['praticien'], isNull);
      expect((q['reaffectations'] as List).length, 2);
    });
  });

  group('statut de facturation', () {
    test('rien tant que la personne n\'est pas venue ; à facturer ; envoyé en caisse ; facturé MECeF ; pris en charge M10', () {
      expect(agStatutFacturation(rdv(), const []), isNull);
      expect(agStatutFacturation(rdv(statut: 'non_honore'), const []), isNull);
      final venu = rdv(statut: 'en_cours');
      expect(agStatutFacturation(venu, const [])!.code, 'a_facturer');
      final f = <String, Object?>{'id': 'FAC1', 'patientId': 'PAT1', 'date': '2026-12-06', 'statut': 'actif', 'consultationId': 'CON1'};
      expect(agStatutFacturation(venu, [f])!.code, 'en_caisse');
      expect(agStatutFacturation(venu, [{...f, 'statutMecef': 'valide'}])!.code, 'facture_mecef');
      expect(agStatutFacturation(venu, [{...f, 'priseEnChargePersonnel': true}])!.code, 'pris_en_charge');
      // Une facture archivée ou pro forma ne compte pas ; à défaut de lien, la facture du patient à la date du rendez-vous.
      expect(agStatutFacturation(venu, [{...f, 'statut': 'archive'}])!.code, 'a_facturer');
      expect(agStatutFacturation(venu, [{...f, 'proforma': true}])!.code, 'a_facturer');
      final sansLien = {...f}..remove('consultationId');
      expect(agStatutFacturation(venu, [sansLien])!.code, 'en_caisse');
      expect(agStatutFacturation(venu, [{...sansLien, 'patientId': 'PAT2'}])!.code, 'a_facturer');
      expect(agFiltreFacturation(rdv(), 'sans_objet', const []), true);
      expect(agFiltreFacturation(venu, 'a_facturer', const []), true);
    });
  });

  group('écran d\'appel par box', () {
    AgFiche ticket(String id, String numero, {String? praticien, String etat = 'attente', String? etape, String? serviLe, String priorite = 'rdv', int minute = 0}) => {
          'id': id,
          'numero': numero,
          'poste': 'consultation',
          'patient': 'ESSAI $id',
          'patientId': id,
          'motif': 'motif confidentiel',
          'praticien': praticien,
          'priorite': priorite,
          'arriveeLe': agInstant(maintenant.add(Duration(minutes: minute))),
          'etat': etat,
          'etape': etape,
          'serviLe': serviLe,
        };

    test('un box par praticien nommé, puis la file commune ; le ticket en cours est le dernier appelé', () {
      final l = [
        ticket('A', 'C001', praticien: 'ESSAI Médecin', etat: 'servi', etape: agEtapeConsultation, serviLe: agInstant(maintenant)),
        ticket('B', 'C002', praticien: 'ESSAI Médecin', etape: agEtapeConstantes, minute: 1),
        ticket('C', 'C003', praticien: 'ESSAI Médecin', etape: agEtapePret, minute: 2),
        ticket('D', 'C004', minute: 3),
      ];
      final b = agBoxAppel(l);
      expect([for (final x in b) x.box], ['Box 1', 'File commune']);
      expect(b[0].praticien, 'ESSAI Médecin');
      expect(b[0].enCours!['numero'], 'C001');
      expect([for (final t in b[0].suivants) t['numero']], ['C002', 'C003']);
      expect(b[0].enAttente, 2);
      expect(b[1].enCours, isNull);
      expect(b[1].enAttente, 1);
      // « Suivant » saute le patient dont les constantes manquent ; un ticket hors circuit s'appelle.
      expect(agSuivantDuBox(b[0])!['numero'], 'C003');
      expect(agSuivantDuBox(b[1])!['numero'], 'C004');
    });

    test('ticket anonyme par défaut, nominatif si la clinique le règle ; jamais le motif', () {
      final t = ticket('A', 'C001');
      expect(agLibelleAppel(t, nominatif: false), 'C001');
      expect(agLibelleAppel(t, nominatif: true), 'C001 — ESSAI A');
      expect(agLibelleAppel(t, nominatif: true).contains('confidentiel'), false);
    });

    test('« répéter » trace l\'instant et l\'agent', () {
      final p = agPatchRepeterAppel(ticket('A', 'C001'), 'agent', maintenant);
      expect(p['rappels'], 1);
      expect(p['dernierRappelPar'], 'agent');
      expect(agPatchRepeterAppel({...ticket('A', 'C001'), ...p}, 'agent', maintenant)['rappels'], 2);
    });
  });
}
