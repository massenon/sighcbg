import 'package:sigh_domaine/sigh_domaine.dart' as d;

import 'gestes_magasin.dart';
import 'magasin.dart';

/// LA PROGRAMMATION DU BLOC, côté poste (Direction, 23/11/2026) : l'orchestration du domaine `bloc_programmation.dart` sur le magasin. Les RÈGLES (conflits de salle et de personne, créneaux, états,
/// consentement, empreinte) sont au domaine ; ici on lit les fiches (salles, personnel, textes), on contrôle le GESTE RÉSERVÉ de l'auteur (refait à chaque appel, jamais mis en cache), on écrit ce que le
/// domaine autorise et on journalise (RG-12). Aucune commande n'est offerte sans le droit, et le droit est REFAIT ici : masquer un bouton ne protège rien.
class BlocProgrammationPoste {
  const BlocProgrammationPoste._();

  /// Le refus du geste réservé manquant : nommé, avec son geste.
  static d.RefusProgrammationBloc _refusGeste(String libelle) => d.RefusProgrammationBloc(d.codeBlocGesteReserve,
      'Votre rôle ne détient pas le geste réservé « $libelle ».', 'Demander à la Direction d’accorder ce geste à votre rôle (« Rôles & permissions »).');

  static Fiche? salle(Magasin m, Object? id) => m.collection(d.colSallesBloc).parId(id);

  /// Le nom d'une personne du personnel (« — » si introuvable).
  static String nomPersonne(Magasin m, Object? id) {
    final p = m.collection('personnel').parId(id);
    return p == null ? '${id ?? ''}' : '${p['nomComplet'] ?? p['nom'] ?? id}';
  }

  static List<Fiche> interventions(Magasin m) => m.collection(d.colInterventionsBloc).actives;

  /// L'équipe saisie (`{personnelId, poste}`) enrichie du nom et du poste lisible, lus à la fiche du personnel.
  static List<Map<String, Object?>> _equipe(Magasin m, Object? brute) => [
        for (final x in (brute is List ? brute : const []))
          if (x is Map)
            {
              'personnelId': x['personnelId'],
              'nom': nomPersonne(m, x['personnelId']),
              'poste': x['poste'],
              'posteLibelle': d.blocPosteLibelle(x['poste']),
            }
      ];

  /// PROGRAMME (ou MODIFIE, si [modifierId]) une intervention. Rend la fiche écrite, ou les refus nommés ; les signalements (urgence hors créneau) accompagnent un succès.
  static ({Fiche? fiche, List<d.RefusProgrammationBloc> refus, List<d.RefusProgrammationBloc> alertes}) programmer(Magasin m,
      {required String role, required Map<String, Object?> saisie, String? modifierId}) {
    if (!gestesDuMagasin(m).peut(role, d.gesteBlocProgrammer)) {
      return (fiche: null, refus: [_refusGeste('Programmer une intervention au bloc')], alertes: const []);
    }
    final col = m.collection(d.colInterventionsBloc);
    final existante = modifierId == null ? null : col.parId(modifierId);
    if (modifierId != null && existante == null) {
      return (fiche: null, refus: [const d.RefusProgrammationBloc(d.codeBlocFigee, 'Cette intervention n’existe plus.', 'Rouvrir le programme.')], alertes: const []);
    }
    if (existante != null && (existante['etat'] == d.blocEtatTerminee || existante['etat'] == d.blocEtatAnnulee)) {
      return (
        fiche: null,
        refus: [d.RefusProgrammationBloc(d.codeBlocFigee, 'L’intervention est ${d.blocEtatLibelle(existante['etat']).toLowerCase()} : elle ne se réécrit plus.', 'Programmer une nouvelle intervention si besoin.')],
        alertes: const <d.RefusProgrammationBloc>[]
      );
    }
    final patient = m.collection('patients').actives.where((p) => p['code'] == saisie['patientCode']).firstOrNull;
    final s = salle(m, saisie['salleId']);
    final equipe = _equipe(m, saisie['equipe']);
    final v = <String, Object?>{
      ...saisie,
      'patientId': patient?['id'],
      'patient': patient != null ? '${patient['nom']} ${patient['prenom']}' : saisie['patientCode'],
      'equipe': equipe,
      'urgence': saisie['urgence'] == true,
    };
    final r = d.blocControlerProgrammation(v,
        salle: s, existantes: interventions(m), ignorerId: modifierId, nomPersonne: (p) => nomPersonne(m, p));
    if (r.refus.isNotEmpty) return (fiche: null, refus: r.refus, alertes: r.alertes);
    final maintenant = m.horloge();
    final champs = <String, Object?>{
      'patientId': v['patientId'],
      'patientCode': v['patientCode'],
      'patient': v['patient'],
      'acte': '${v['acte']}'.trim(),
      'salleId': v['salleId'],
      'salle': '${s?['libelle'] ?? s?['code'] ?? ''}',
      'date': v['date'],
      'heure': v['heure'],
      'dureeMinutes': d.blocDuree(v['dureeMinutes']),
      'urgence': v['urgence'],
      'equipe': equipe,
      'remarques': '${v['remarques'] ?? ''}'.trim(),
    };
    if (existante != null) {
      col.mettreAJour(existante['id'], champs);
      m.journaliser('Bloc : intervention modifiée', 'M3', 'Intervention', '${existante['reference']}', null, {'salle': champs['salle'], 'date': champs['date'], 'heure': champs['heure']});
      return (fiche: col.parId(existante['id']), refus: const [], alertes: r.alertes);
    }
    final ins = col.inserer({
      'statut': 'actif',
      'etat': d.blocEtatProgrammee,
      'reference': d.numeroSuivant('bloc.interventions', date: maintenant, existants: col.toutes),
      ...champs,
      'programmePar': m.utilisateur,
    }, prefixe: 'INT');
    m.journaliser('Bloc : intervention programmée', 'M3', 'Intervention', '${ins.fiche['reference']}', null, {'salle': champs['salle'], 'date': champs['date'], 'heure': champs['heure'], 'patient': champs['patientCode']});
    return (fiche: ins.fiche, refus: const [], alertes: r.alertes);
  }

  /// Le consentement valable de l'intervention, `null` s'il n'y en a pas.
  static Fiche? consentementValable(Magasin m, Object? interventionId) => d.blocConsentementValable('$interventionId', m.collection(d.colConsentementsBloc).actives);

  /// DÉMARRE, TERMINE ou ANNULE une intervention. L'annulation relève du geste réservé « Annuler une intervention » et se motive ; démarrer sans consentement signé est refusé (sauf urgence).
  static d.RefusProgrammationBloc? changerEtat(Magasin m, Fiche intervention, String vers, {required String role, String? motif}) {
    if (vers == d.blocEtatAnnulee && !gestesDuMagasin(m).peut(role, d.gesteBlocAnnuler)) return _refusGeste('Annuler une intervention programmée');
    final refus = d.blocRefusTransition(intervention, vers, motif: motif, consentementSigne: consentementValable(m, intervention['id']) != null);
    if (refus != null) return refus;
    final maintenant = m.horloge().toIso8601String();
    m.collection(d.colInterventionsBloc).mettreAJour(intervention['id'], {
      'etat': vers,
      if (vers == d.blocEtatEnCours) 'demarreLe': maintenant,
      if (vers == d.blocEtatTerminee) 'termineLe': maintenant,
      if (vers == d.blocEtatAnnulee) ...{'motifAnnulation': '${motif ?? ''}'.trim(), 'annuleLe': maintenant, 'annulePar': m.utilisateur},
    });
    m.journaliser('Bloc : intervention ${d.blocEtatLibelle(vers).toLowerCase()}', 'M3', 'Intervention', '${intervention['reference']}', {'etat': intervention['etat']},
        {'etat': vers, if (vers == d.blocEtatAnnulee) 'motif': '${motif ?? ''}'.trim()});
    return null;
  }

  /// Le texte du consentement en vigueur pour l'acte de l'intervention, à la date du jour.
  static Fiche? texteEnVigueur(Magasin m, Fiche intervention) =>
      d.blocTexteConsentement(m.collection(d.colTextesConsentementBloc).actives, date: d.iso(m.horloge()), acte: '${intervention['acte'] ?? ''}');

  /// FAIT SIGNER le consentement : le patient ou son représentant (nom, qualité, lien). Le texte lu et son empreinte sont COPIÉS sur la pièce. Geste réservé requis.
  static ({Fiche? fiche, d.RefusProgrammationBloc? refus}) signer(Magasin m, Fiche intervention,
      {required String role, required String signataire, required String qualite, String lien = ''}) {
    if (!gestesDuMagasin(m).peut(role, d.gesteBlocSignerConsentement)) return (fiche: null, refus: _refusGeste('Faire signer le consentement éclairé d’une intervention'));
    final texte = texteEnVigueur(m, intervention);
    final refus = d.blocRefusSignature(
        intervention: intervention, texte: texte, signataire: signataire, qualite: qualite, lien: lien, dejaSigne: consentementValable(m, intervention['id']) != null);
    if (refus != null) return (fiche: null, refus: refus);
    final col = m.collection(d.colConsentementsBloc);
    final maintenant = m.horloge();
    final fiche = d.blocFicheConsentement(
        intervention: intervention,
        texte: texte!,
        signataire: signataire,
        qualite: qualite,
        lien: lien,
        signeLe: maintenant.toIso8601String(),
        par: m.utilisateur,
        reference: d.numeroSuivant('bloc.consentements', date: maintenant, existants: col.toutes));
    final ins = col.inserer({'statut': 'actif', ...fiche}, prefixe: 'CSE');
    m.journaliser('Bloc : consentement signé', 'M3', 'Consentement', '${ins.fiche['reference']}', null,
        {'intervention': intervention['reference'], 'signataire': signataire.trim(), 'qualite': qualite, 'empreinte': ins.fiche['empreinte']});
    return (fiche: ins.fiche, refus: null);
  }

  /// Le texte en vigueur est-il un brouillon (existant, mais non validé) ? L'écran le DIT au lieu de proposer la signature.
  static bool texteEnVigueurNonValide(Magasin m, Fiche intervention) {
    final t = texteEnVigueur(m, intervention);
    return t != null && !d.blocTexteEstValide(t);
  }

  /// VALIDE un texte de consentement (geste réservé du médecin responsable, refait à chaque appel) : statut « validé », nom, date et empreinte du texte lu. Un texte validé ne se réécrit plus.
  static d.RefusProgrammationBloc? validerTexte(Magasin m, Fiche texte, {required String role}) {
    if (!gestesDuMagasin(m).peut(role, d.gesteBlocValiderTexteConsentement)) return _refusGeste('Valider un texte de consentement éclairé');
    final col = m.collection(d.colTextesConsentementBloc);
    final courant = col.parId(texte['id']) ?? texte;
    final refus = d.blocRefusValidationTexte(courant);
    if (refus != null) return refus;
    final maintenant = m.horloge().toUtc().toIso8601String();
    col.mettreAJour(courant['id'], d.blocFicheValidationTexte(courant, par: m.utilisateur, le: maintenant));
    m.journaliser('Bloc : texte de consentement validé', 'M3', 'Texte de consentement', '${courant['code']} v${courant['version']}', {'validation': courant['validation'] ?? d.blocTexteBrouillon},
        {'validation': d.blocTexteValide, 'validePar': m.utilisateur});
    return null;
  }

  /// RÉVOQUE un consentement signé (le patient retire son accord) : motif obligatoire, la pièce est gardée.
  static d.RefusProgrammationBloc? revoquer(Magasin m, Fiche consentement, {required String role, required String motif}) {
    if (!gestesDuMagasin(m).peut(role, d.gesteBlocSignerConsentement)) return _refusGeste('Faire signer le consentement éclairé d’une intervention');
    final refus = d.blocRefusRevocation(consentement, motif);
    if (refus != null) return refus;
    m.collection(d.colConsentementsBloc).mettreAJour(consentement['id'], {'etat': 'revoque', 'motifRevocation': motif.trim(), 'revoqueLe': m.horloge().toIso8601String(), 'revoquePar': m.utilisateur});
    m.journaliser('Bloc : consentement révoqué', 'M3', 'Consentement', '${consentement['reference']}', {'etat': 'signe'}, {'etat': 'revoque', 'motif': motif.trim()});
    return null;
  }
}
