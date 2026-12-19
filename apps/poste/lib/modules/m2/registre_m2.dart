import 'package:flutter/material.dart';

import '../../core/config_poste.dart';
import 'acc_jour_ecrans.dart';
import 'img_comptes_rendus_ecran.dart';
import 'urg_sante_publique_ecrans.dart';
import 'ag_agenda.dart';
import 'ag_file.dart';
import 'ag_registres.dart';
import 'ag_rendezvous.dart';
import 'img_demandes.dart';
import 'img_galerie.dart';
import 'img_poste.dart';
import 'cr_saisie.dart';
import 'modalites_tableau.dart';
import 'cs_consultations.dart';
import 'cs_dossiers.dart';
import 'cs_fiche.dart';
import 'cs_ordonnances.dart';
import 'cs_pathologies.dart';
import 'cs_tarifs_consultation.dart';
import 'cs_prescriptions.dart';
import 'sp_repertoire.dart';
import 'sp_travail.dart';
import '../../shell/ecran_fusion_onglets.dart';

typedef ConstruireEcran = Widget Function(BuildContext contexte, ConfigPoste config);

/// Les écrans portés du module M2 : identifiant d'écran de la maquette → écran Flutter. Ce fichier est le SEUL point d'entrée du module dans
/// `registre.dart` ; on y ajoute une ligne par écran porté.
final Map<String, ConstruireEcran> ecransM2 = {
  'm2-agenda': (c, cfg) => const EcranAgenda(),
  'm2-rendezvous': (c, cfg) => const EcranRendezVous(),
  'm2-visites': (c, cfg) => const EcranVisites(),
  'm2-domicile': (c, cfg) => const EcranDomicile(),
  'm2-registre-appels': (c, cfg) => const EcranRegistreAppels(),
  'm2-file-attente': (c, cfg) => const EcranFileAttente(),
  // Lot 1 (Direction, 08/12/2026, nuit) : méga-menu « Accueil du jour ».
  'm2-venues-jour': (c, cfg) => const EcranVenuesJour(),
  'm2-tri-arrivee': (c, cfg) => const EcranTriArrivee(),
  // Suite du lot 1 (Direction, 08/12/2026) : méga-menu « Urgences & santé publique », et le registre des comptes rendus d'imagerie.
  'm2-urgences': (c, cfg) => const EcranUrgences(),
  'm2-maladies-declaration': (c, cfg) => const EcranMaladiesDeclaration(),
  'm2-vaccinations': (c, cfg) => const EcranVaccinations(),
  'm2-maladies-chroniques': (c, cfg) => const EcranMaladiesChroniques(),
  'm2-comptes-rendus-imagerie': (c, cfg) => const EcranComptesRendusImagerie(),
  'm2-affichage': (c, cfg) => const EcranAffichage(),
  'm2-file-cabinet': (c, cfg) => const EcranFileCabinet(),
  'm2-agenda-medecin': (c, cfg) => const EcranAgendaMedecin(),
  'm2-imagerie-demandes': (c, cfg) => const EcranDemandesImagerie(),
  'm2-dashboard-imagerie': (c, cfg) => const EcranPosteImagerie(),
  'm2-echographie-galerie': (c, cfg) => const EcranGalerieClichesImagerie(),
  'm2-imagerie': (c, cfg) => echographieTableau,
  'm2-imagerie-radiographie': (c, cfg) => radiographieTableau,
  'm2-imagerie-mammographie': (c, cfg) => mammographieTableau,
  'm2-imagerie-scanner': (c, cfg) => scannerTableau,
  'm2-imagerie-irm': (c, cfg) => irmTableau,
  'm2-imagerie-cr': (c, cfg) => const EcranCompteRenduImagerie(),
  'm2-consultations': (c, cfg) => const EcranConsultations(),
  // Ajouté au ruban par `DonneesNavigation.avecTarifsConsultation` (il n'est pas au manifeste de la maquette).
  'm2-tarifs-consultation': (c, cfg) => const EcranTarifsConsultation(),
  'm2-dossiers-consultation': (c, cfg) => const EcranDossiersConsultation(),
  'm2-dossier-consultation-nouveau': (c, cfg) => const EcranDossierConsultationNouveau(),
  'm2-consultation-fiche': (c, cfg) => const EcranFicheConsultation(),
  'm2-pathologies': (c, cfg) => const EcranPathologies(),
  // 08/12/2026 au soir (Direction) : « Prescriptions » est un ONGLET de « Ordonnances » (`DonneesNavigation.ecransFusionnesEnOnglets`) ; chaque onglet garde son écran et
  // ses droits ; `m2-prescriptions` reste au registre.
  'm2-ordonnances': (c, cfg) => EcranFusionOnglets(
      id: 'm2-ordonnances',
      titreFusion: 'Ordonnances & prescriptions',
      descriptionFusion: 'Les ordonnances émises (dispensation, réédition) et le registre unique des prescriptions d’ordonnance et de soins.',
      onglets: [
        OngletFusionne('m2-ordonnances', 'Ordonnances', () => const EcranOrdonnances()),
        OngletFusionne('m2-prescriptions', 'Prescriptions', () => const EcranPrescriptions()),
      ]),
  'm2-ordonnance-nouvelle': (c, cfg) => const EcranOrdonnanceNouvelle(),
  'm2-prescriptions': (c, cfg) => const EcranPrescriptions(),
  'm2-salle-soins': (c, cfg) => const EcranSalleSoins(),
  // Les spécialités : le répertoire administrable, et les trois écrans propres de la médecine du travail. Les écrans de chaque spécialité (hub, consultation,
  // agenda, statistiques) naissent des fiches : `sp_registre.dart` les résout, aucun n'est nommé ici.
  'm2-specialites': (c, cfg) => const EcranSpecialites(),
  'm2-mdt-visites': (c, cfg) => const EcranMdtVisites(),
  'm2-mdt-entreprises': (c, cfg) => const EcranMdtEntreprises(),
  'm2-mdt-conventions': (c, cfg) => const EcranMdtConventions(),
};
