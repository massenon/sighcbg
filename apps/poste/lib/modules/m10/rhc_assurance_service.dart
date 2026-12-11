import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/plages_codes.dart' show PlagesNumeros;
import '../../donnees/magasin.dart';
import '../../donnees/tarifs_poste.dart';
import '../m6/v2_commun.dart' show ecrireCorrectifs, ecrireMouvements;

/// L'ASSURANCE DU PERSONNEL AU MAGASIN DU POSTE (M10, Direction, 06/12/2026). Les règles sont celles du domaine (`rh/assurance_personnel.dart`) : ce service lit le
/// magasin, appelle la fonction pure et écrit ce qu'elle rend. Rien n'est supprimé (RG-14) : un ayant droit se désactive, un bon s'annule, des droits se clôturent.
/// Chaque écriture est journalisée (RG-12). AUCUNE écriture comptable, AUCUNE facture, AUCUN appel e-MCF : un bon n'écrit que dans `bonsPersonnel` et, pour ses
/// médicaments, dans le stock (fonction du stock `stkSortieDotationPersonnel`, FEFO, valorisée au PAMP).

String apIsoJour(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Le libellé du service d'une ligne dont l'origine n'en porte pas (une analyse, un produit de la pharmacie).
const String apServiceLaboratoire = 'Laboratoire';
const String apServicePharmacie = 'Pharmacie';

/// Une prestation proposée à l'émission d'un bon : un acte ou une analyse (au TARIF en vigueur), un produit de la pharmacie (au PAMP).
class PrestationM10 {
  const PrestationM10({required this.cle, required this.nature, required this.refId, required this.code, required this.designation, required this.service, required this.prixUnitaire});

  /// `acte:<code>`, `analyse:<code>` ou `produit:<id>`.
  final String cle;
  final String nature;
  final String refId;
  final String code;
  final String designation;

  /// Le service DÉDUIT de la prestation (le secteur de l'acte, le laboratoire, la pharmacie).
  final String service;

  /// `null` : pas de prix connu (« à valoriser », jamais zéro).
  final num? prixUnitaire;
}

class AssurancePersonnelPoste {
  AssurancePersonnelPoste(this.m);
  final Magasin m;

  CollectionMagasin get droits => m.collection(colDroitsAssurancePersonnel);
  CollectionMagasin get membres => m.collection(colAyantsDroitPersonnel);
  CollectionMagasin get bons => m.collection(colBonsPersonnel);
  CollectionMagasin get _patients => m.collection('patients');
  CollectionMagasin get _personnel => m.collection('personnel');

  /// Les réglages EN VIGUEUR à [date] (paramètres datés ; graine vide = aucune limite).
  ReglagesAssurancePersonnel reglages(DateTime date) {
    final fiches = m.collection(parCollectionParametres).toutes;
    final jour = apIsoJour(date);
    return ReglagesAssurancePersonnel.depuis((cle) => reglageTexteA(fiches, cle, jour));
  }

  Fiche? agent(Object? id) => _personnel.parId(id);
  Fiche? droitsDe(Object? agentId) => droits.actives.where((d) => d['agentId'] == agentId).firstOrNull;

  /// Le dossier patient LIÉ à l'agent (le dossier porte son `personnelId`).
  Fiche? dossierDe(Object? agentId) => _patients.actives.where((p) => p['personnelId'] == agentId).firstOrNull;
  List<Fiche> famille(Object? agentId) => [for (final x in membres.actives) if (x['agentId'] == agentId) x];
  Map<String, Object?> get _naissances => {for (final p in _patients.toutes) '${p['id']}': p['dateNaissance']};
  String statutMembre(Fiche membre, DateTime date) => apStatutMembre(membre, naissance: _patients.parId(membre['patientId'])?['dateNaissance'], reglages: reglages(date), date: apIsoJour(date));

  List<Fiche> repertoire(DateTime date) => apLignesRepertoire(
      personnel: _personnel.toutes.where((e) => !CollectionMagasin.archiveeParLeJeu(e)),
      droits: droits.actives,
      membres: membres.actives,
      patients: _patients.actives,
      bons: bons.actives,
      reglages: reglages(date),
      date: apIsoJour(date));

  /// LIER le dossier patient d'un agent, ou poser le début de sa couverture : la fiche de droits est créée au premier besoin.
  RefusM10? reglerDroits(String agentId, {String? patientId, String? debutCouverture, required String auteur}) {
    final a = agent(agentId);
    if (a == null) return const RefusM10('M10_AGENT_INCONNU', 'Cet agent n’est pas à la liste du personnel.', 'Choisir un agent du répertoire.');
    if (patientId != null && patientId.isNotEmpty) {
      final p = _patients.parId(patientId);
      if (p == null) return const RefusM10('M10_FAM_01_DOSSIER_REQUIS', 'Ce dossier patient n’existe pas.', 'Choisir un dossier du répertoire des patients.');
      final autre = '${p['personnelId'] ?? ''}';
      if (autre.isNotEmpty && autre != agentId) return const RefusM10('M10_DOSSIER_AUTRE_AGENT', 'Ce dossier patient est déjà lié à un autre agent.', 'Choisir le dossier de cet agent.');
      if (membres.actives.any((x) => x['patientId'] == patientId && statutMembre(x, m.horloge()) == apMembreActif)) {
        return const RefusM10('M10_FAM_04_DEJA_AYANT_DROIT', 'Ce dossier est celui d’un ayant droit actif : il ne peut pas être aussi le dossier d’un agent titulaire.', 'Désactiver d’abord le rattachement.');
      }
      final ancien = dossierDe(agentId);
      if (ancien != null && ancien['id'] != patientId) return const RefusM10('M10_DOSSIER_DEJA_LIE', 'Cet agent a déjà un dossier patient lié.', 'Le dossier lié se corrige au répertoire des patients.');
      if (autre.isEmpty) {
        _patients.mettreAJour(patientId, {'personnelId': agentId});
        m.journaliser('Dossier patient lié à l’agent', 'M10', 'Assurance du personnel', '${a['matricule'] ?? agentId}', null, {'patientId': patientId, 'par': auteur});
      }
    }
    if (debutCouverture != null) {
      final d = droitsDe(agentId);
      if (d == null) {
        droits.inserer({'agentId': agentId, 'debutCouverture': debutCouverture, 'statut': 'actif', 'creePar': auteur}, prefixe: 'DAP');
      } else if ('${d['debutCouverture'] ?? ''}' != debutCouverture) {
        droits.mettreAJour(d['id'], {'debutCouverture': debutCouverture});
      }
    }
    return null;
  }

  /// AJOUTER un ayant droit (M10-FAM-01 à 04).
  ({RefusM10? refus, List<String> avertissements, Fiche? fiche}) ajouterMembre(String agentId, Fiche saisie, {required DateTime date, required String auteur}) {
    final r = apControlerAjoutMembre(
        agentId: agentId,
        saisie: saisie,
        patient: _patients.parId(saisie['patientId']),
        membres: membres.actives,
        naissances: _naissances,
        reglages: reglages(date),
        date: apIsoJour(date),
        droits: droitsDe(agentId));
    if (r.refus != null) return (refus: r.refus, avertissements: const [], fiche: null);
    final f = membres.inserer({
      'agentId': agentId,
      'patientId': saisie['patientId'],
      'lien': saisie['lien'],
      'justificatifIntitule': '${saisie['justificatifIntitule'] ?? ''}'.trim(),
      if ('${saisie['documentId'] ?? ''}'.isNotEmpty) 'documentId': saisie['documentId'],
      'depuis': apIsoJour(date),
      'creePar': auteur,
      'statut': 'actif',
    }, prefixe: 'ADP').fiche;
    return (refus: null, avertissements: r.avertissements, fiche: f);
  }

  RefusM10? desactiverMembre(Fiche membre, {required DateTime date, required String motif, required String auteur}) {
    final r = apDesactiverMembre(membre, date: apIsoJour(date), motif: motif, auteur: auteur);
    if (r.refus != null) return r.refus;
    membres.mettreAJour(membre['id'], r.patch);
    return null;
  }

  /// DÉPART : clôture en cascade, à la date, avec motif et auteur.
  ({RefusM10? refus, int membres}) cloturer(String agentId, {required String date, required String motif, required String auteur}) {
    final a = agent(agentId);
    if (a == null) return (refus: const RefusM10('M10_AGENT_INCONNU', 'Cet agent n’est pas à la liste du personnel.', 'Choisir un agent du répertoire.'), membres: 0);
    final d = droitsDe(agentId);
    final r = apCloturerDroits(droits: d, membres: famille(agentId), date: date, motif: motif, auteur: auteur, instant: m.horloge().toIso8601String());
    if (r.refus != null) return (refus: r.refus, membres: 0);
    if (d == null) {
      droits.inserer({'agentId': agentId, 'statut': 'actif', ...r.droitsPatch}, prefixe: 'DAP');
    } else {
      droits.mettreAJour(d['id'], r.droitsPatch);
    }
    for (final x in r.membres) {
      membres.mettreAJour(x.id, x.patch);
    }
    m.journaliser('Clôture des droits (départ)', 'M10', 'Assurance du personnel', '${a['matricule'] ?? agentId}', null, {...r.droitsPatch, 'ayantsDroitClos': r.membres.length});
    return (refus: null, membres: r.membres.length);
  }

  /// Les prestations qu'un bon peut porter à [date] : actes et analyses au tarif en vigueur, produits au PAMP (coût moyen pondéré, à défaut prix d'achat ; RG-02).
  List<PrestationM10> prestations(DateTime date) {
    num? prix(Object? v) => v is num && v > 0 ? v : null;
    return [
      for (final a in TarifsPoste.actes(m, aujourdhui: date, date: apIsoJour(date)))
        PrestationM10(cle: 'acte:${a['code']}', nature: apLigneActe, refId: '${a['id'] ?? a['code']}', code: '${a['code']}', designation: '${a['libelle']}', service: '${a['secteur'] ?? ''}', prixUnitaire: prix(a['prix'])),
      for (final a in TarifsPoste.analyses(m, aujourdhui: date, date: apIsoJour(date)))
        PrestationM10(
            cle: 'analyse:${a['code']}', nature: apLigneActe, refId: '${a['id'] ?? a['code']}', code: '${a['code']}', designation: '${a['libelle'] ?? a['designation']}', service: apServiceLaboratoire, prixUnitaire: prix(a['prix'])),
      for (final p in m.collection('produits').actives)
        PrestationM10(
            cle: 'produit:${p['id']}', nature: apLigneProduit, refId: '${p['id']}', code: '${p['code'] ?? ''}', designation: '${p['designation']}', service: apServicePharmacie, prixUnitaire: prix(p['cump']) ?? prix(stkPrixAchat(p))),
    ];
  }

  /// ÉMETTRE un bon. [beneficiaire] : `null` pour l'agent lui-même, sinon la fiche de l'ayant droit ; [lignes] : `[(prestation, quantité)]`.
  /// Contrôle des droits et du plafond (domaine), puis sortie de stock des médicaments (fonction du stock ; un refus du stock n'écrit RIEN), puis le bon.
  /// AUCUNE facture, AUCUNE écriture, AUCUNE créance, AUCUN appel e-MCF.
  ({RefusM10? refus, Fiche? bon}) emettre({
    required String agentId,
    Fiche? beneficiaire,
    required List<({PrestationM10 prestation, num quantite})> lignes,
    required DateTime date,
    required String auteur,
    String? motifDerogation,
    bool peutDeroger = false,
  }) {
    final a = agent(agentId);
    final instant = date.toIso8601String();
    final lien = beneficiaire == null ? apLienAgent : '${beneficiaire['lien']}';
    final patient = beneficiaire == null ? dossierDe(agentId) : _patients.parId(beneficiaire['patientId']);
    var fiches = <Fiche>[
      for (final (i, l) in lignes.indexed)
        {
          'id': 'L${(i + 1).toString().padLeft(3, '0')}',
          'nature': l.prestation.nature,
          'refId': l.prestation.refId,
          'code': l.prestation.code,
          'designation': l.prestation.designation,
          'service': l.prestation.service,
          'quantite': l.quantite,
          'prixUnitaire': l.prestation.prixUnitaire,
        }
    ];
    final derogation = motifDerogation == null ? null : DerogationPlafond(par: auteur, le: instant, motif: motifDerogation);
    final r = apControlerEmission(
        agent: a,
        droits: droitsDe(agentId),
        lien: lien,
        statutMembre: beneficiaire == null ? apMembreActif : statutMembre(beneficiaire, date),
        patientId: '${patient?['id'] ?? ''}',
        lignes: fiches,
        reglages: reglages(date),
        bons: bons.actives,
        date: instant,
        derogation: derogation,
        peutDeroger: peutDeroger);
    if (r.refus != null) return (refus: r.refus, bon: null);
    // HORS LIGNE SANS DOUBLON (raccord du 07/12/2026) : le numéro est tiré dans la PLAGE que la mère a réservée à ce poste (même mécanisme que les bons de besoins et les
    // commandes) ; plage épuisée hors ligne, une référence provisoire de la série ; poste sans service de plage (autonome), la règle historique (plus grand rang + 1).
    final numero = PlagesNumeros.de(m).reference(colBonsPersonnel, apSerieBons, bons.toutes, date: date);
    final nomBenef = beneficiaire == null ? '${a!['nomComplet']}' : '${patient?['nom'] ?? ''} ${patient?['prenom'] ?? ''}'.trim();
    // Les médicaments sortent du stock par la fonction du stock (FEFO, PAMP) ; elle refuse AVANT toute écriture si le rayon ne couvre pas la demande (RG-03).
    final produits = [for (final f in fiches) if (f['nature'] == apLigneProduit) f];
    final mouvements = <String>[];
    if (produits.isNotEmpty) {
      try {
        final s = stkSortieDotationPersonnel(
            lignes: [for (final f in produits) {'produitId': f['refId'], 'produit': f['designation'], 'quantite': f['quantite']}],
            produits: m.collection('produits').actives,
            lots: m.collection('lots').actives,
            mouvementsExistants: m.collection('mouvements').toutes,
            beneficiaire: beneficiaire == null ? nomBenef : '$nomBenef (famille de ${a!['nomComplet']})',
            justificatif: 'Bon M10 $numero',
            instant: instant,
            utilisateur: auteur);
        ecrireCorrectifs(m.collection('produits'), s.produits);
        ecrireCorrectifs(m.collection('lots'), s.lots);
        ecrireMouvements(m, s.mouvements);
        mouvements.addAll([for (final mv in s.mouvements) '${mv['reference']}']);
        // Les lots servis s'écrivent sur les lignes du bon (traçabilité ; la valeur reste quantité × PAMP).
        fiches = [
          for (final f in fiches)
            f['nature'] != apLigneProduit ? f : {...f, 'lots': [for (final x in s.lignes) if (x['produitId'] == f['refId'] && x['lot'] != null) x['lot']]}
        ];
      } on StkRefus catch (e) {
        return (refus: RefusM10(e.code, e.motif, e.geste), bon: null);
      }
    }
    final bon = bons.inserer({
      'numero': numero,
      'date': instant,
      'agentId': agentId,
      'agent': a!['nomComplet'],
      'matricule': a['matricule'],
      'serviceAgent': a['service'],
      'lien': lien,
      if (beneficiaire != null) 'ayantDroitId': beneficiaire['id'],
      'patientId': patient?['id'],
      'patientCode': patient?['code'],
      'beneficiaire': nomBenef,
      'service': {for (final f in fiches) '${f['service']}'}.where((s) => s.isNotEmpty).join(', '),
      'lignes': fiches,
      'valeur': r.valeur,
      'statutBon': apBonValide,
      'emisPar': auteur,
      if (mouvements.isNotEmpty) 'mouvementsStock': mouvements,
      if (derogation != null && r.depassement > 0) 'derogation': {...derogation.toJson(), 'depassement': r.depassement},
      'statut': 'actif',
    }, prefixe: 'BPP').fiche;
    if (derogation != null && r.depassement > 0) {
      m.journaliser('Dérogation au plafond', 'M10', 'Bon de prise en charge', numero, null, {...derogation.toJson(), 'depassement': r.depassement});
    }
    return (refus: null, bon: bon);
  }

  /// ANNULER un bon (motif obligatoire). Un bon qui porte des médicaments demande leur réintégration au stock par la fonction du stock : tant qu'elle n'est pas
  /// livrée, le refus est NOMMÉ et rien n'est écrit (le stock ne se corrige jamais à la main depuis M10).
  RefusM10? annuler(Fiche bon, {required String motif, required String auteur}) {
    final r = apAnnulerBon(bon, motif: motif, auteur: auteur, instant: m.horloge().toIso8601String());
    if (r.refus != null) return r.refus;
    if (apValeurBon(bon, nature: apLigneProduit) > 0 || (bon['mouvementsStock'] is List && (bon['mouvementsStock'] as List).isNotEmpty)) {
      return const RefusM10('M10_BON_REINTEGRATION_STOCK', 'Ce bon porte des médicaments sortis du stock : son annulation exige leur réintégration, qui n’est pas encore ouverte depuis ce module.',
          'Faire reprendre les médicaments par la pharmacie (retour au stock), puis annuler le bon.');
    }
    bons.mettreAJour(bon['id'], r.patch);
    return null;
  }

  /// Le bon retrouvé par le contenu de son QR interne, ou par son numéro saisi.
  Fiche? bonParQr(String contenu) {
    final q = apLireQr(contenu);
    if (q.numero == null) return null;
    return bons.toutes.where((b) => '${b['numero']}' == q.numero && (q.matricule == null || '${b['matricule'] ?? ''}' == q.matricule)).firstOrNull;
  }

  /// VÉRIFIE un bon et JOURNALISE la vérification (RG-12). Avec un [lieu] (le poste qui exécute : celui que l'écran appelant nomme, sinon le profil de l'agent) : ENREGISTRE l'exécution d'un bon valide (elle s'ajoute à
  /// l'historique du bon) ; un bon annulé, expiré par le départ de l'agent ou introuvable est BLOQUÉ, refus nommé ; sans le geste réservé ([peutExecuter]), refus nommé.
  ({String statut, bool executable, String? code, String motif}) verifier(Fiche? bon, {required DateTime date, String? lieu, bool peutExecuter = false, required String auteur, String saisie = ''}) {
    final v = apVerifierBon(bon, droits: bon == null ? null : droitsDe(bon['agentId']), date: apIsoJour(date));
    final ref = '${bon?['numero'] ?? saisie}';
    if (lieu == null) {
      m.journaliser('Vérification d’un bon M10', 'M10', 'Bon de prise en charge', ref, null, {'statut': v.statut, 'par': auteur});
      return v;
    }
    if (!v.executable) {
      m.journaliser('Exécution refusée d’un bon M10', 'M10', 'Bon de prise en charge', ref, null, {'code': v.code, 'lieu': lieu, 'par': auteur});
      return v;
    }
    if (!peutExecuter) {
      m.journaliser('Exécution refusée d’un bon M10', 'M10', 'Bon de prise en charge', ref, null, {'code': apRefusExecutionReservee.code, 'lieu': lieu, 'par': auteur});
      return (statut: v.statut, executable: false, code: apRefusExecutionReservee.code, motif: '${apRefusExecutionReservee.motif} ${apRefusExecutionReservee.geste}');
    }
    final executions = [...(bon!['executions'] as List? ?? const []), {'lieu': lieu, 'le': date.toIso8601String(), 'par': auteur}];
    bons.mettreAJour(bon['id'], {'executions': executions}, journaliser: false);
    m.journaliser('Exécution enregistrée d’un bon M10', 'M10', 'Bon de prise en charge', ref, null, {'lieu': lieu, 'par': auteur});
    return v;
  }

  /// Ce que le moteur du ticket imprime ([lignesBonPersonnel]) : agent titulaire, bénéficiaire, lignes avec service et valeur statistique (médicaments au PAMP).
  EntreeBonPersonnel entree(Fiche bon, {String? operateur}) => EntreeBonPersonnel(
        numero: '${bon['numero'] ?? bon['id']}',
        date: DateTime.tryParse('${bon['date']}') ?? m.horloge(),
        agent: '${bon['agent'] ?? ''}',
        matricule: '${bon['matricule'] ?? ''}',
        serviceAgent: '${bon['serviceAgent'] ?? ''}',
        beneficiaire: bon['lien'] == apLienAgent ? null : '${bon['beneficiaire'] ?? ''}',
        lienBeneficiaire: bon['lien'] == apLienAgent ? null : apLibellesLiens['${bon['lien']}'],
        dossierBeneficiaire: bon['lien'] == apLienAgent ? null : '${bon['patientCode'] ?? ''}',
        operateur: operateur ?? '${bon['emisPar'] ?? ''}',
        lignes: [
          for (final l in (bon['lignes'] as List? ?? const []).whereType<Map>())
            LigneBonPersonnel(
                designation: '${l['designation']}',
                service: '${l['service'] ?? ''}',
                quantite: l['quantite'] is num ? l['quantite'] as num : 1,
                valeur: apValeurLigne(l.cast<String, Object?>()),
                medicament: l['nature'] == apLigneProduit)
        ],
      );
}
