/// LES PARAMÈTRES DU LOT 2 DES ÉCRANS (Direction, 08/12/2026 ; `docs/suivi/LOTS-ECRANS-2026-12-08.md`, RD-L2-01 à 12) : graines DATÉES du 09/12/2026, toutes
/// ADOPTÉES par la Direction le 09/12/2026 (L1), « à contresigner » par le professionnel nommé (ou par l'administrateur, décision I du 09/12/2026). Aucune valeur officielle n'est inventée : la composition des
/// kits est celle que la Direction a adoptée le 09/12/2026 (VM-25, `stock/kits_composition.dart`), aucune classification officielle des événements indésirables n'est déclarée.
library;

import '../assurances/ass_lot3.dart' show cleApEcheanceProcheJours;
import '../comptabilite/compta_lot3.dart' show cleCtEcheanceJours;
import '../qualite/evenements_indesirables.dart' show cleEiTypes, cleEiGravites, cleEiGravitesGraves;
import '../stock/logistique_lot3.dart' show cleRtfMotifs, cleDemUrgences, cleKitLieux, cleKitControleJours, cleRalSources;
import 'parametres.dart' show DefinitionParametre, TypeParametre, adopteALInstallation;

// L1 (Direction, 09/12/2026) : les valeurs du lot sont ADOPTÉES telles quelles, à contresigner par le professionnel nommé (l'administrateur peut aussi valider, décision I).
// RD-N77 (09/12/2026) : la date d'adoption est une donnée de la version (`adopteLe`), jamais écrite dans la source.
// Décision de l'utilisateur du 10/12/2026 : la date d'adoption est celle de l'installation (version 0 semée) ; ici, la marque seule.
const String _adopteLe = adopteALInstallation;
const String _pharmacien = 'Adopté par la Direction, à contresigner par le pharmacien (aucun document de la clinique ne fixe cette valeur)';
const String _comptable = 'Adopté par la Direction, à contresigner par le comptable (aucun document de la clinique ne fixe cette valeur)';
const String _assurance = 'Adopté par la Direction, à contresigner par le Responsable Assurance (aucun document de la clinique ne fixe cette valeur)';
const String _medecinChef = 'Adopté par la Direction, à contresigner par le médecin chef (aucune classification officielle n’a été remise)';

List<DefinitionParametre> lot3DefinitionsParametres() => const [
      DefinitionParametre(
        cle: cleRtfMotifs,
        famille: 'listes_m7',
        type: TypeParametre.texte,
        defaut: 'perime=Périmé; non_conforme=Non conforme à la commande; rappel=Rappel de lot; avarie=Avarié au transport; erreur=Erreur de livraison',
        libelle: 'Retours fournisseurs : motifs',
        aide: 'Les motifs proposés à la préparation d’un retour, entrées « code=Libellé » séparées par un point-virgule. Adopté par la Direction, à contresigner par le pharmacien.',
        source: _pharmacien,
        adopteLe: _adopteLe,
        branche: true,
        appliquePar: 'Retours fournisseurs (Achats & Fournisseurs)',
      ),
      DefinitionParametre(
        cle: cleDemUrgences,
        famille: 'listes_m6',
        type: TypeParametre.texte,
        defaut: 'normale=Normale; urgente=Urgente',
        libelle: 'Demandes des services : degrés d’urgence',
        aide: 'Les degrés d’urgence proposés à une demande des services (dotation), entrées « code=Libellé » séparées par un point-virgule. Adopté par la Direction, à contresigner par le pharmacien.',
        source: _pharmacien,
        adopteLe: _adopteLe,
        branche: true,
        appliquePar: 'Demandes des services (Pharmacie & Stocks)',
      ),
      DefinitionParametre(
        cle: cleKitLieux,
        famille: 'listes_m6',
        type: TypeParametre.texte,
        defaut: 'Urgences; Bloc opératoire; Maternité',
        libelle: 'Kits d’urgence : lieux',
        aide: 'Les lieux où un kit d’urgence est rangé, valeurs séparées par un point-virgule. Adopté par la Direction, à contresigner par le pharmacien et le Responsable Bloc Opératoire.',
        source: _pharmacien,
        adopteLe: _adopteLe,
        branche: true,
        appliquePar: 'Kits d’urgence (Pharmacie & Stocks)',
      ),
      DefinitionParametre(
        cle: cleKitControleJours,
        famille: 'stock',
        type: TypeParametre.entier,
        defaut: 30,
        min: 1,
        max: 365,
        libelle: 'Kits d’urgence : contrôle en retard après (jours)',
        aide: 'Un kit jamais contrôlé, ou dont le dernier contrôle date de plus de ce nombre de jours, est « en retard ». Adopté par la Direction, à contresigner par le pharmacien.',
        source: _pharmacien,
        adopteLe: _adopteLe,
        branche: true,
        appliquePar: 'Kits d’urgence (Pharmacie & Stocks)',
      ),
      DefinitionParametre(
        cle: cleRalSources,
        famille: 'listes_m6',
        type: TypeParametre.texte,
        defaut: 'fabricant=Fabricant; autorite=Autorité de réglementation pharmaceutique; fournisseur=Fournisseur; interne=Décision interne',
        libelle: 'Rappels de lots : sources',
        aide: 'Les sources proposées à la déclaration d’un rappel, entrées « code=Libellé » séparées par un point-virgule. Adopté par la Direction, à contresigner par le pharmacien.',
        source: _pharmacien,
        adopteLe: _adopteLe,
        branche: true,
        appliquePar: 'Rappels de lots (Pharmacie & Stocks)',
      ),
      DefinitionParametre(
        cle: cleCtEcheanceJours,
        famille: 'comptabilite',
        type: TypeParametre.entier,
        defaut: 30,
        min: 0,
        max: 365,
        libelle: 'Comptes de tiers : échéance d’une ligne sans échéance (jours après sa date)',
        aide: 'Une ligne de compte de tiers qui ne porte pas d’échéance est échue ce nombre de jours après sa date (non lettrée, au débit). Adopté par la Direction, à contresigner par le comptable.',
        source: _comptable,
        adopteLe: _adopteLe,
        branche: true,
        appliquePar: 'Comptes de tiers & lettrage (Comptabilité courante)',
      ),
      DefinitionParametre(
        cle: cleApEcheanceProcheJours,
        famille: 'assurances',
        type: TypeParametre.entier,
        defaut: 7,
        min: 1,
        max: 90,
        libelle: 'Accords préalables : échéance proche (jours)',
        aide: 'Un accord obtenu dont la fin de validité tombe dans ce nombre de jours est signalé « échéance proche » (renouvellement à demander). Adopté par la Direction, à contresigner par le Responsable Assurance.',
        source: _assurance,
        adopteLe: _adopteLe,
        branche: true,
        appliquePar: 'Accords préalables (Assurances & Créances)',
      ),
      DefinitionParametre(
        cle: cleEiTypes,
        famille: 'listes_m13',
        type: TypeParametre.texte,
        defaut: 'medicament=Médicament; chute=Chute; infection=Infection associée aux soins; identification=Erreur d’identification; materiel=Matériel; soins=Soins; autre=Autre',
        libelle: 'Événements indésirables : types',
        aide: 'Les types proposés à la déclaration, entrées « code=Libellé » séparées par un point-virgule. Adopté par la Direction, à contresigner par le médecin chef.',
        source: _medecinChef,
        adopteLe: _adopteLe,
        branche: true,
        appliquePar: 'Événements indésirables (Direction & secrétariat)',
      ),
      DefinitionParametre(
        cle: cleEiGravites,
        famille: 'listes_m13',
        type: TypeParametre.texte,
        defaut: 'mineur=Mineur; modere=Modéré; grave=Grave; critique=Critique',
        libelle: 'Événements indésirables : gravités',
        aide: 'L’échelle de gravité proposée à la déclaration, entrées « code=Libellé » séparées par un point-virgule. Adopté par la Direction, à contresigner par le médecin chef.',
        source: _medecinChef,
        adopteLe: _adopteLe,
        branche: true,
        appliquePar: 'Événements indésirables (Direction & secrétariat)',
      ),
      DefinitionParametre(
        cle: cleEiGravitesGraves,
        famille: 'qualite',
        type: TypeParametre.texte,
        defaut: 'grave; critique',
        libelle: 'Événements indésirables : gravités comptées « graves »',
        aide: 'Les codes de gravité (séparés par un point-virgule) qui comptent dans l’indicateur « graves » et rendent la notification prioritaire. Adopté par la Direction, à contresigner par le médecin chef.',
        source: _medecinChef,
        adopteLe: _adopteLe,
        branche: true,
        appliquePar: 'Événements indésirables (Direction & secrétariat)',
      ),
    ];
