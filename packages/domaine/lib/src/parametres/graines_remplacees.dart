/// LES GRAINES REMPLACÉES (validations de l'utilisateur du 10/12/2026) : un défaut semé qui a changé APRÈS l'installation d'un poste. Le semis ne réécrit jamais une version 0
/// déjà en base ; sans ce relevé, un poste déjà installé garderait l'ancienne graine. Au démarrage de la mère ([ServiceParametres.semerDefauts]), une clé dont la SEULE
/// version est la version 0 semée, portant encore l'ancienne graine, reçoit une NOUVELLE VERSION datée du jour avec le nouveau défaut (journalisée, auteur nommé) ; une valeur
/// réglée par la clinique (une version de plus) n'est jamais touchée. Rien n'est réécrit ni supprimé (RG-14).
library;

import '../labo/labo_st_suites.dart' show cleStCompteCharge, cleStCompteFournisseur;
import '../maternite/mat_specification.dart' show cleMatComptesProduits, cleMatPfDurees, matComptesProduitsGraineAvant7061, matPfDureesGraineAvant1012;

/// Une graine remplacée : la clé, l'ANCIENNE valeur semée, le motif écrit sur la nouvelle version.
class GraineRemplacee {
  const GraineRemplacee(this.cle, this.ancienne, this.motif);
  final String cle;
  final Object? ancienne;
  final String motif;
}

/// Le relevé, dans l'ordre des décisions.
const List<GraineRemplacee> grainesRemplacees = [
  // Sous-traitance du laboratoire : la graine était VIDE (refus `ST_COMPTES_A_RENSEIGNER`) ; comptes validés le 10/12/2026.
  GraineRemplacee(cleStCompteCharge, '', 'Mise à jour : compte de charge validé (605800), modifiable par le comptable'),
  GraineRemplacee(cleStCompteFournisseur, '', 'Mise à jour : compte du fournisseur validé (401100), modifiable par le comptable'),
  // Planification familiale : le Noristérat devient une méthode à part, à 2 mois.
  GraineRemplacee(cleMatPfDurees, matPfDureesGraineAvant1012, 'Mise à jour : Noristérat à 2 mois (méthode à part)'),
  // Maternité : les sous-comptes passent sous le 7061 (706110, 706120, 706130 au lieu de 706300, 706310, 706320).
  GraineRemplacee(cleMatComptesProduits, matComptesProduitsGraineAvant7061, 'Mise à jour : sous-comptes de la maternité sous le 7061 (706110, 706120, 706130), modifiables par le comptable'),
];
