import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/emecef_poste.dart' show transmettreAvoirEmecef;
import '../../donnees/magasin.dart';
import '../../donnees/session_caisse_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m10/rhc_assurance_m10.dart' show apOuvrirVerification, apPeutExecuterBon;
import '../m10/rhc_assurance_service.dart' show AssurancePersonnelPoste;
import '../m5/dem_commun.dart' show medecins;
import '../m8/commun.dart' show ecrireAvoirEmis, idAvoirSuivant, mecefEnService;
import 'cr_commun.dart' show modaliteDe;
import 'img_commun.dart';

/// LE PARCOURS DU POSTE D'IMAGERIE (Direction, 06/12/2026) : « Démarrer l'examen » (contrôle des contre-indications AVANT une IRM), « Vérifier un bon M10 » (la modale du module
/// M10, APPELÉE et non recopiée), examen envoyé par un bon M10, annulation d'une demande non réglée avec sa pièce (le circuit de la caisse : avoir si la pièce est normalisée,
/// « Sans objet » sinon). Les décisions sont au domaine (`imagerie/img_parcours.dart`) ; ce fichier lit le magasin et écrit ce qu'elles rendent.

/// Le lieu d'exécution nommé à la vérification d'un bon (journal M10).
const lieuExecutionImagerie = 'Imagerie';

void _refus(BuildContext ctx, RefusParcoursImagerie r) =>
    ToastsSigh.afficher(ctx, '${r.code} : ${r.motif}', type: TypeToast.erreur, detail: r.geste, duree: const Duration(seconds: 10));

/// La pièce d'une demande, si elle en porte une.
Fiche? factureDeDemande(Magasin m, Fiche d) => d['factureId'] == null ? null : m.collection('factures').parId(d['factureId']);

/// Le compte rendu d'une demande, s'il existe.
Fiche? crDeDemande(Magasin m, Fiche d) => compteRenduDeDemande(d, m.collection('resultatsImagerie').actives);

/// Les statuts de paiement d'une demande (lus sur elle et sa pièce).
Set<String> statutsPaiement(Magasin m, Fiche d) => imgStatutsPaiementDe(d, factureDeDemande(m, d));

/// Le statut d'examen d'une demande (compte rendu, clichés rattachés).
String? statutExamen(Magasin m, Fiche d) =>
    imgStatutExamenDe(d, compteRendu: crDeDemande(m, d), cliches: m.collection('clichesImagerie').actives);

/// « Vérifier un bon M10 » : la modale du module M10 (`apOuvrirVerification`), ouverte au nom du poste d'imagerie.
void verifierBonM10(BuildContext ctx) => apOuvrirVerification(ctx, ContexteEcran.of(ctx), lieu: lieuExecutionImagerie);

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Démarrer l'examen
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// « Démarrer l'examen » d'une demande réglée (ou couverte par un bon) : l'heure et l'agent sont tracés. Une IRM passe D'ABORD par le contrôle des contre-indications : une
/// contre-indication cochée bloque, seul un médecin la lève en nommant son motif (tracé sur la demande et au journal).
Future<void> demarrerExamen(BuildContext ctx, Fiche demande) async {
  final c = ContexteEcran.of(ctx);
  final m = c.magasin;
  if (!c.droit.editer) return;
  if (demande['statut'] != 'payee') {
    _refus(ctx, RefusParcoursImagerie('IMG_EXAMEN_NON_EXECUTABLE', 'La demande ${demande['reference']} n’est pas exécutable (${imgEtatAffiche(demande['statut']).libelle}).',
        demande['statut'] == 'demandee' ? 'La caisse doit encaisser la pièce ${demande['factureNumero'] ?? ''} d’abord.' : 'Aucun geste.'));
    return;
  }
  if (modaliteDe(m, demande['examenCode']) == 'irm') {
    await controleContreIndicationsIrm(ctx, c,
        sousTitre: '${demande['patient']} — ${demande['examen']} (${demande['reference']})',
        reference: '${demande['reference']}',
        siAutorise: (racine, cochees, levee) => _ecrireDemarrage(racine, c, demande, contreIndications: cochees, levee: levee));
    return;
  }
  _ecrireDemarrage(ctx, c, demande);
}

void _ecrireDemarrage(BuildContext ctx, ContexteEcran c, Fiche demande, {List<String>? contreIndications, Map<String, Object?>? levee}) {
  final instant = c.aujourdhui.toUtc().toIso8601String();
  final par = acteur(c).nom;
  c.magasin.collection('demandesImagerie').mettreAJour(demande['id'], imgPatchDemarrage(instant: instant, par: par, contreIndications: contreIndications, levee: levee));
  if (levee != null) {
    c.magasin.journaliser('Levée d’une contre-indication à l’IRM', 'M2', 'Demande d’imagerie', '${demande['reference']}', null,
        {'contreIndications': contreIndications, 'medecin': levee['par'], 'motif': levee['motif'], 'saisiPar': par});
  }
  ToastsSigh.afficher(ctx, 'Examen démarré.', type: TypeToast.succes, detail: '${demande['reference']} — ${demande['examen']}');
}

/// LE CONTRÔLE DES CONTRE-INDICATIONS AVANT UNE IRM (Direction, 06/12/2026) : la liste est un réglage daté (`listes.m2.contreIndicationsIrm`, graine à valider) ; l'attestation est
/// obligatoire ; une contre-indication cochée BLOQUE (refus nommé `IRM_CONTRE_INDICATION`, tentative journalisée) sauf levée par un médecin nommé avec son motif. [siAutorise] reçoit
/// les contre-indications constatées et la levée (tracées par l'appelant sur la demande ou le compte rendu).
Future<void> controleContreIndicationsIrm(BuildContext ctx, ContexteEcran c,
    {required String sousTitre, required String reference, required void Function(BuildContext racine, List<String> cochees, Map<String, Object?>? levee) siAutorise}) {
  final m = c.magasin;
  final liste = ListesReference.valeurs(imgCleContreIndicationsIrm);
  final docteurs = medecins(m);
  final ctl = ControleurFormulaire([
    const ChampDef(
        nom: 'verifie',
        libelle: 'J’ai vérifié chaque contre-indication avec le patient (ou son accompagnant)',
        type: TypeChamp.case_,
        col: ColChamp.plein),
    ChampDef(
        nom: 'contreIndications',
        libelle: 'Contre-indications constatées',
        type: TypeChamp.multiselect,
        col: ColChamp.plein,
        aide: 'Ne rien cocher si aucune n’est constatée. Liste réglable (Paramètres : « IRM : contre-indications à vérifier avant l’examen »), à valider par le radiologue.',
        options: [for (final x in liste) OptionChamp(x)]),
    const ChampDef.section('Levée par un médecin — seulement si une contre-indication est cochée'),
    ChampDef(
        nom: 'medecin',
        libelle: 'Médecin qui lève le blocage',
        type: TypeChamp.select,
        sansPreselection: true,
        aide: docteurs.isEmpty ? 'Aucun médecin au personnel actif : la levée est impossible tant qu’un médecin n’est pas saisi en Ressources humaines.' : null,
        options: docteurs),
    const ChampDef(nom: 'motif', libelle: 'Motif de la levée', type: TypeChamp.textarea, col: ColChamp.plein, lignes: 2),
  ], {'verifie': false});
  final BuildContext racine = ctx.getElementForInheritedWidgetOfExactType<ContexteEcran>() ?? ctx;
  return afficherModale<void>(ctx,
      titre: 'IRM — contre-indications avant l’examen',
      sousTitre: sousTitre,
      taille: TailleModale.lg,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('img:irm:demarrer'),
                libelle: 'Démarrer l’examen',
                icone: LucideIcons.play,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  if (v['verifie'] != true) {
                    _refus(racine, const RefusParcoursImagerie('IRM_CONTROLE_NON_FAIT', 'Le contrôle des contre-indications n’est pas attesté.', 'Vérifier chaque contre-indication, puis cocher l’attestation.'));
                    return;
                  }
                  final cochees = [for (final x in (v['contreIndications'] as List? ?? const [])) '$x'];
                  final medecin = '${v['medecin'] ?? ''}'.trim();
                  final motif = '${v['motif'] ?? ''}'.trim();
                  final nomMedecin = docteurs.where((o) => o.valeur == medecin).firstOrNull?.libelle ?? medecin;
                  final levee = medecin.isEmpty || motif.isEmpty ? null : <String, Object?>{'par': nomMedecin, 'motif': motif, 'le': c.aujourdhui.toUtc().toIso8601String(), 'saisiPar': acteur(c).nom};
                  final refus = imgRefusContreIndicationsIrm(cochees, levee: levee);
                  if (refus != null) {
                    // Le blocage est TRACÉ : la tentative et les contre-indications constatées restent au journal.
                    m.journaliser('Examen d’IRM bloqué', 'M2', 'Demande d’imagerie', reference, null, {'contreIndications': cochees, 'par': acteur(c).nom});
                    _refus(racine, refus);
                    return;
                  }
                  fermer();
                  siAutorise(racine, cochees, levee);
                }),
          ]);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Bon M10 : l'examen envoyé sans facture
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le bon M10 lu au QR ou au numéro, VÉRIFIÉ par le service du module M10 (statut, droits, exécution enregistrée au nom de l'imagerie), puis contrôlé pour l'examen. Rend le
/// bon et sa ligne, ou `null` après avoir dit le refus.
({Fiche bon, Fiche ligne})? bonPourExamen(BuildContext ctx, ContexteEcran c, {required String saisie, required String? patientId, required Fiche examen, bool executer = true}) {
  final m = c.magasin;
  final svc = AssurancePersonnelPoste(m);
  final bon = svc.bonParQr(saisie);
  final refus = imgRefusBonPourExamen(bon: bon, patientId: patientId, examen: examen, demandes: m.collection('demandesImagerie').actives);
  if (refus != null) {
    _refus(ctx, refus);
    return null;
  }
  final v = svc.verifier(bon, date: c.aujourdhui, lieu: executer ? lieuExecutionImagerie : null, peutExecuter: apPeutExecuterBon(c), auteur: acteur(c).nom, saisie: saisie.trim());
  if (!v.executable) {
    _refus(ctx, RefusParcoursImagerie(v.code ?? 'M10_BON_NON_EXECUTABLE', v.motif, 'Le patient revient au parcours ordinaire : facture à la caisse.'));
    return null;
  }
  final lignes = imgLignesBonPourExamen(bon!, examen);
  final ligne = imgLigneLibreDuBon(bon, lignes, m.collection('demandesImagerie').actives)!;
  return (bon: bon, ligne: ligne);
}

/// La demande d'un examen porté par un bon M10 : née réglée, sans facture ni tâche de caisse (le bon n'est pas une facture, aucun appel e-MCF).
Fiche ecrireDemandeParBon(ContexteEcran c, {required Fiche bon, required Fiche ligne, required Fiche examen, required Fiche? patient, String? prescripteur, String? indication, bool urgent = false}) {
  final m = c.magasin;
  final demandes = m.collection('demandesImagerie');
  final instant = c.aujourdhui.toIso8601String();
  final fiche = demandes.inserer({
    'id': nouvelIdImagerie('IME'),
    'reference': numeroSuivant('imagerie.demandes', date: instant, existants: demandes.toutes),
    'dateHeure': instant,
    'patientId': patient?['id'] ?? bon['patientId'],
    'patientCode': patient?['code'] ?? bon['patientCode'],
    'patient': patient != null ? '${patient['nom']} ${patient['prenom']}' : '${bon['beneficiaire'] ?? ''}',
    'examenCode': examen['code'],
    'examen': '${examen['label']}',
    'modalite': modaliteDemandeDeExamen(catalogueExamens(m), examen['code']),
    'prescripteur': (prescripteur ?? '').isEmpty ? '—' : prescripteur,
    'indication': indication ?? '',
    'urgent': urgent,
    'origine': 'bon_m10',
    'prix': ligne['prixUnitaire'],
    ...imgPatchDemandeParBon(bon, ligne, instant: instant),
  }, prefixe: 'IME').fiche;
  m.journaliser('Demande d’imagerie par bon M10', 'M2', 'Demande d’imagerie', '${fiche['reference']}', null, {'bon': bon['numero'], 'examen': examen['label']});
  return fiche;
}

/// Depuis la file du poste : l'examen d'un bon M10 valide qui n'a pas encore sa demande. Le bon est re-vérifié (exécution enregistrée), la demande naît réglée, l'examen démarre.
Future<void> demarrerDepuisBon(BuildContext ctx, Fiche bon, Fiche ligne, Fiche examen) async {
  final c = ContexteEcran.of(ctx);
  if (!c.droit.editer) return;
  final patient = bon['patientId'] == null ? null : c.magasin.collection('patients').parId(bon['patientId']);
  final r = bonPourExamen(ctx, c, saisie: '${bon['numero']}', patientId: patient?['id'] as String?, examen: examen);
  if (r == null) return;
  final d = ecrireDemandeParBon(c, bon: r.bon, ligne: r.ligne, examen: examen, patient: patient, prescripteur: 'Bon M10 ${bon['numero']}');
  if (!ctx.mounted) return;
  await demarrerExamen(ctx, d);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Annuler une demande non réglée, avec sa pièce
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// ANNULER une demande NON RÉGLÉE avec sa pièce, par le circuit de la caisse (`enregistrerOperation`, nature « Annulation ») : une pièce NORMALISÉE s'annule par un AVOIR (transmis à
/// l'e-MCF), une pièce jamais normalisée passe « Sans objet » (Direction, 06/12/2026 : « Rejeté » est réservé aux refus de la DGI). Toutes les demandes que la pièce porte sont annulées
/// avec elle, les tâches de caisse et du poste se ferment. Motif obligatoire, journalisé. Rien n'est supprimé (RG-14).
Future<void> annulerDemandeImagerie(BuildContext ctx, Fiche demande) async {
  final c = ContexteEcran.of(ctx);
  final m = c.magasin;
  final fac = factureDeDemande(m, demande);
  final refus = imgRefusAnnulationDemande(demande, fac);
  if (refus != null) {
    _refus(ctx, refus);
    return;
  }
  final demandes = m.collection('demandesImagerie');
  final soeurs = fac == null ? [demande] : [for (final d in demandes.actives) if (d['factureId'] == fac['id']) d];
  final motif = await confirmerAvecMotif(ctx,
      titre: 'Annuler la demande ${demande['reference']} ?',
      message: fac == null
          ? 'La demande sera annulée (elle reste au registre, marquée annulée).'
          : 'La pièce ${fac['numero']} est annulée avec ${soeurs.length > 1 ? 'les ${soeurs.length} examens qu’elle porte' : 'la demande'} : ${soeurs.map((d) => d['examen']).join(', ')}. '
              '${imgPieceNormalisee(fac) ? 'Elle est normalisée : un avoir est émis et transmis.' : 'Elle n’a jamais été normalisée : son statut fiscal passe « Sans objet ».'}',
      libelleOk: 'Annuler la demande',
      dangereux: true);
  if (motif == null || !ctx.mounted) return;
  final instant = c.aujourdhui.toUtc().toIso8601String();
  String? avoirId;
  if (fac != null) {
    final mecef = mecefEnService(m);
    final OperationEnregistree op;
    try {
      op = enregistrerOperation(
          saisie: {
            'factureId': fac['id'],
            'nature': 'Annulation',
            'date': iso(c.aujourdhui),
            'montant': fac['montantTTC'],
            'motif': 'Demande d’imagerie annulée : $motif',
            'autorisePar': acteur(c).nom,
          },
          facture: fac,
          remboursements: m.collection('remboursements').actives,
          avoirs: m.collection('avoirs').actives,
          facturesMere: m.collection('facturesMere').actives,
          idAvoir: idAvoirSuivant(m),
          jour: iso(c.aujourdhui),
          utilisateur: acteur(c).nom,
          mecefActif: mecef,
          compteCreance: SessionCaissePoste.comptes(m, c.aujourdhui).creditPatient);
    } on RefusOperation catch (e) {
      ToastsSigh.afficher(ctx, 'Annulation impossible : ${e.motif}', type: TypeToast.erreur);
      return;
    }
    if (op.avoir != null) {
      final ecrit = ecrireAvoirEmis(m, fac, op.avoir!, '${op.remboursement['avoirId']}');
      avoirId = '${ecrit.fiche['id']}';
    }
    m.collection('remboursements').inserer({...op.remboursement, 'statut': 'actif', 'origine': 'imagerie'}, prefixe: 'RBT');
    if (op.patchFacture != null) {
      // Une pièce JAMAIS normalisée puis annulée est « Sans objet » (Direction, 06/12/2026) : le moteur de la caisse (`enregistrerOperation`) le pose déjà ; la ligne reste en garde.
      final patch = {...op.patchFacture!};
      if (op.avoir == null && mecef) patch['statutMecef'] = 'sans_objet';
      m.collection('factures').mettreAJour(fac['id'], patch);
    }
    for (final t in m.collection('taches').actives.where((t) => t['factureId'] == fac['id'] && (t['statut'] == 'en_attente' || t['statut'] == 'bloque'))) {
      m.collection('taches').mettreAJour(t['id'], {'statut': 'annulee', 'annuleeLe': instant});
    }
  }
  for (final d in soeurs) {
    demandes.mettreAJour(d['id'], {'statut': imgEtatAnnulee, 'bloqueParPaiement': false, 'annuleeLe': instant, 'annuleePar': acteur(c).nom, 'motifAnnulation': motif});
  }
  m.journaliser('Annulation d’une demande d’imagerie', 'M2', 'Demande d’imagerie', '${demande['reference']}', null,
      {'motif': motif, 'piece': fac?['numero'], 'demandes': [for (final d in soeurs) d['reference']], if (avoirId != null) 'avoir': avoirId});
  if (avoirId != null) unawaited(transmettreAvoirEmecef(m, avoirId, maintenant: c.aujourdhui));
  if (ctx.mounted) {
    ToastsSigh.afficher(ctx, 'Demande annulée.', type: TypeToast.succes,
        detail: fac == null ? '${demande['reference']}' : 'Pièce ${fac['numero']} : ${avoirId != null ? 'avoir émis' : 'statut fiscal « Sans objet »'}.');
  }
}
