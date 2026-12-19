/// LES BOUTONS D'ACCÈS RAPIDE DU HÉROS, PAR ÉCRAN (Direction, 24/11/2026 : « revoir les boutons selon l'écran, et prévoir un bouton d'IMPORTATION parmi les trois quand l'écran gère l'import »).
///
/// UNE SEULE SOURCE : cette table dit, écran par écran, la liste ORDONNÉE (au plus [boutonsHerosMax]) des boutons que le héros propose en priorité. Elle ne dit pas qui les voit : chaque bouton
/// porte son droit d'ÉCRAN (l'écran visé doit être ouvert au rôle) et son GESTE réservé éventuel ; un bouton dont le droit manque est ABSENT, jamais grisé. Aucun rôle n'est nommé ici.
///
/// Trois sortes de bouton :
///  * [TypeBoutonHero.ecran] : ouvre l'écran [BoutonHeroDef.cible] (libellé : celui du manifeste, sauf [BoutonHeroDef.libelle]) ;
///  * [TypeBoutonHero.importer] : « Importer », ouvre l'écran d'import du jeu [BoutonHeroDef.cible] (identifiant de jeu : `jeuxImport`) ; il suppose le droit d'importer ce jeu ;
///  * [TypeBoutonHero.nouveau] : la commande de création de l'écran lui-même (l'écran la déclare par `commandeNouveau`) ; sans la commande, ou sans le droit d'écrire, ABSENT.
///
/// Les actions que l'écran déclare lui-même (`actionsEntete`) passent EN PREMIER ; la table complète ce qui reste des trois places, puis, à défaut, les voisins du module dans le ruban (règle
/// de `accesRapides`). Un écran absent de la table garde cette règle seule. Un libellé déjà porté par un bouton n'est jamais reproposé.
library;

import '../droits/gestes_reserves.dart' show gesteRhAffecterPoste, gesteRhImporterGrille, gesteRhReglerGrille;

/// Le nombre maximal de boutons d'accès rapide d'un héros.
const int boutonsHerosMax = 3;

/// La sorte d'un bouton du héros.
enum TypeBoutonHero { ecran, importer, nouveau }

/// Un bouton du héros.
class BoutonHeroDef {
  const BoutonHeroDef.ecran(String this.cible, {this.libelle, this.geste}) : type = TypeBoutonHero.ecran;
  const BoutonHeroDef.importer(String this.cible, {this.geste}) : type = TypeBoutonHero.importer, libelle = 'Importer';
  const BoutonHeroDef.nouveau(String this.libelle, {this.geste})
      : type = TypeBoutonHero.nouveau,
        cible = null;

  final TypeBoutonHero type;

  /// L'écran visé (`ecran`) ou le jeu d'import (`importer`) ; `null` pour `nouveau`.
  final String? cible;

  /// Le libellé imposé ; `null` : celui de l'écran visé au manifeste.
  final String? libelle;

  /// Le geste réservé éventuel (identifiant de `gestes_reserves`) exigé EN PLUS du droit d'écran.
  final String? geste;
}

/// La table : écran vers boutons ordonnés (trois au plus).
const Map<String, List<BoutonHeroDef>> boutonsHerosParEcran = {
  // Pièces certifiantes : le registre, ses types, ses tarifs.
  // 08/12/2026 : `cfg-certificats` s'appelle « Registre des certificats délivrés » (l'identifiant ne change pas).
  'm1-pieces': [BoutonHeroDef.ecran('cfg-types-piece'), BoutonHeroDef.ecran('cfg-certificats', libelle: 'Certificats délivrés'), BoutonHeroDef.nouveau('Nouvelle pièce')],
  'cfg-types-piece': [BoutonHeroDef.ecran('m1-pieces'), BoutonHeroDef.ecran('cfg-certificats', libelle: 'Certificats délivrés')],
  'cfg-certificats': [BoutonHeroDef.ecran('cfg-types-piece')],
  // Écrans qui gèrent un import : « Importer » parmi les trois.
  'cfg-tarifs': [BoutonHeroDef.importer('tarifs')],
  'cfg-catalogue': [BoutonHeroDef.importer('tarifs')],
  'cfg-imagerie-catalogue': [BoutonHeroDef.importer('catalogue-imagerie')],
  'cfg-natures-facture': [BoutonHeroDef.importer('natures-facture')],
  'cfg-centres-couts': [BoutonHeroDef.importer('centres-couts')],
  'm1-patients': [BoutonHeroDef.importer('patients')],
  'm5-catalogue': [BoutonHeroDef.importer('analyses')],
  'm5-unites': [BoutonHeroDef.importer('unites-labo')],
  'm6-produits': [BoutonHeroDef.importer('produits')],
  'm6-stock-gros': [BoutonHeroDef.importer('grand-stock')],
  'm6-stock-detail': [BoutonHeroDef.importer('stock-detail')],
  'm6-transferts': [BoutonHeroDef.importer('transferts')],
  'm6-inventaire': [BoutonHeroDef.importer('inventaire')],
  'm6-etiquetage': [BoutonHeroDef.importer('emplacements')],
  'm7-fournisseurs': [BoutonHeroDef.importer('fournisseurs')],
  'm9-compagnies': [BoutonHeroDef.importer('assureurs')],
  'm9-conventions': [BoutonHeroDef.importer('souscripteurs')],
  'm9-assures': [BoutonHeroDef.importer('couvertures-assurance')],
  'm10-personnel': [BoutonHeroDef.importer('personnel'), BoutonHeroDef.ecran('cfg-organisation', libelle: 'Fonctions, postes et services')],
  // Primes diverses : accès direct à la création des fonctions (une fonction créée peut recevoir une prime), Direction 26/11/2026.
  'm10-primes': [BoutonHeroDef.ecran('cfg-organisation', libelle: 'Fonctions, postes et services')],
  'm10-prestataires': [BoutonHeroDef.importer('prestataires')],
  // Affectation de poste (module RH, lot 3, 24/11/2026) : affecter (geste réservé), le dossier du personnel, l'organigramme de la configuration.
  'm10-affectations': [
    BoutonHeroDef.nouveau('Affecter à un poste', geste: gesteRhAffecterPoste),
    BoutonHeroDef.ecran('m10-personnel'),
    BoutonHeroDef.ecran('cfg-organisation', libelle: 'Organigramme'),
  ],

  // Statistiques RH (ruban Pilotage, 24/11/2026) : le dossier du personnel, les affectations, le tableau de bord RH. Chaque bouton n'apparaît que si l'écran visé est ouvert au rôle (jamais grisé).
  'pil-stats-rh': [BoutonHeroDef.ecran('m10-personnel'), BoutonHeroDef.ecran('m10-affectations'), BoutonHeroDef.ecran('dash-rh', libelle: 'Pilotage RH')],

  // Rémunération et grille salariale (module RH, lot 4, 24/11/2026) : le dossier du personnel et les écrans voisins de la rangée ; la grille propose sa nouvelle version (geste réservé) et
  // l'import de son classeur.
  'm10-remunerations-a-valider': [BoutonHeroDef.ecran('m10-personnel'), BoutonHeroDef.ecran('m10-grille-salariale'), BoutonHeroDef.ecran('m10-affectations')],
  'm10-grille-salariale': [
    BoutonHeroDef.nouveau('Ajouter une grille salariale', geste: gesteRhReglerGrille),
    BoutonHeroDef.importer('grille-salariale', geste: gesteRhImporterGrille),
    BoutonHeroDef.ecran('m10-remunerations-a-valider'),
  ],
  // Personnel de soins (ruban RH, 24/11/2026) : le dossier du personnel, les comptes utilisateurs, les habilitations (rôles).
  'm14-soignants': [BoutonHeroDef.ecran('m10-personnel'), BoutonHeroDef.ecran('m14-utilisateurs'), BoutonHeroDef.ecran('m14-roles', libelle: 'Habilitations')],
  'm14-soignant-fiche': [BoutonHeroDef.ecran('m10-personnel'), BoutonHeroDef.ecran('m14-utilisateurs'), BoutonHeroDef.ecran('m14-roles', libelle: 'Habilitations')],
  // Dossier opératoire (24/11/2026) : l'accueil du patient, le service qui le suit, la programmation du bloc.
  'm3-bloc-dossier': [BoutonHeroDef.ecran('m3-admissions'), BoutonHeroDef.ecran('m3-poste-soins'), BoutonHeroDef.ecran('m3-bloc-programmation')],
  'm12-plan-comptable': [BoutonHeroDef.importer('plan-comptable')],
  'm12-budgets': [BoutonHeroDef.importer('budgets')],
  'm12-immobilisations': [BoutonHeroDef.importer('immobilisations')],
  'm12-ouverture': [BoutonHeroDef.importer('soldes-ouverture')],
  'm13-courriers': [BoutonHeroDef.importer('courriers')],
};

/// Les boutons que la table déclare pour [ecranId] (vide : l'écran n'a pas de déclaration).
List<BoutonHeroDef> boutonsHerosEcran(String ecranId) => boutonsHerosParEcran[ecranId] ?? const [];
