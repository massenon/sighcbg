# Configuration, finitions du chantier 9 (07/12/2026)

Suite de `configuration-v2-07-12.md`. Le même code est porté dans l'autre installation (seule l'identité diffère).

## Ce qui change

| N° | Écran | Changement | Fichiers |
|---|---|---|---|
| 5 | Fiche acte (`cfg-acte-fiche`) | Durée estimée (minutes) et catégorie de la cascade des taux d'assurance, choisie parmi les catégories de garantie existantes (`libelles.m9.categoriesGarantie`) ; « Dupliquer » ouvre le circuit ordinaire de création d'une prestation (code, libellé, prix) puis reprend les caractéristiques en version 1 de la copie. Toute modification est une nouvelle version datée (date d'effet ≥ aujourd'hui, motif obligatoire), historique affiché. | `domaine/.../configuration/cfg_finitions.dart`, `cfg/cfg_fiches_catalogue.dart`, `fiches/fiches.dart` |
| 6 | Fiche analyse (`cfg-analyse-fiche`) | Paillasse (saisie libre, suggestions : sections du bulletin et paillasses déjà saisies), réactif consommé par test (produit de catégorie réactif ou consommable de laboratoire, quantité par test), valeurs de référence par sexe (tous, masculin, féminin) et par tranche d'âge (âge maximal exclu ; tranches qui se chevauchent refusées). Aucune borne proposée : une borne absente reste vide et s'affiche « À valider par le biologiste ». Ajouter, modifier, retirer une ligne = une nouvelle version datée. | mêmes fichiers |
| 1 | Notifications (`cfg-notifications`) | Colonnes Module, Niveau (information, avertissement, alerte bloquante) et Rôle destinataire, trois filtres ; « Classer » enregistre module et niveau en version datée (réglage `notificationsClassement`, historique en ajout seul). Le niveau réglé remplace la priorité de la source au centre de notifications (alerte bloquante = critique) pour les quatre événements que le poste produit (rupture, péremption, MECeF rejetée, commande à valider) ; ailleurs, « sans effet : non produit sur ce poste ». | `cfg/cfb_notifications.dart`, `shell/centre_notifications.dart` |
| 2 | Mon compte (`cfg-compte`) | Carte « Historique des connexions » : date, poste, réussie ou échec, motif d'un échec ; lue au registre des sessions, aux tentatives refusées et au journal (« Connexion », « Connexion refusée »), sans doublon. Aucun mot de passe ni jeton lu. | `cfg/cfb_compte.dart` |
| 3 | Échanges entre postes (`cfg-pair`) | Carte « Postes connus » (postes présents au journal d'audit, dernière activité, nombre d'entrées), « Tester la liaison » (lit l'état du moteur pair, journalisé), « Journal des échanges » (réglages du mode pair, tests, conflits marqués ou tranchés). Aucun service réseau créé ; non disponible et dit à l'écran : la détection automatique des postes, les cycles d'envoi et de réception (le moteur ne les journalise pas). | `cfg/cfg_pair.dart` |
| 4 | Paramètres de ce poste | Carte « Imprimante A4 et douchette » : imprimante choisie parmi celles du système (`Get-Printer` sous Windows, `lpstat` ailleurs ; le paquet `printing` n'est pas une dépendance du poste), défaut = imprimante par défaut du système ; l'impression A4 la suit (`PrintTo`, `lp -d`). Douchette : préfixe, suffixe, champ de test (refus nommés `PREFIXE_ABSENT`, `SUFFIXE_ABSENT`, `LECTURE_VIDE`). Réglages propres au poste (`peripheriques.json`, jamais synchronisé), versionnés par date. Commande « Régler » absente sans le geste de l'imprimante de caisse ou l'administration du système. | `core/peripheriques_poste.dart`, `impression/apercu.dart`, `cfg/cfg_parametres_poste.dart` |
| 7 | Activité des modules (`cfg-modules`) | Carte « Usage des modules » : pièces créées par module sur 7, 30, 90 jours ou 12 mois, lues au journal d'audit (action « Création »). Les ouvertures d'écran ne sont pas journalisées : colonne « non disponible ». Le journal du poste est plafonné (date de début affichée). | `cfg/cfb_modules.dart` |

## Le rôle destinataire des notifications

L'en-tête de `cfb_notifications.dart` disait de ne pas toucher au destinataire. La contrainte est réelle : le routage est tenu par les gestes réservés de la fiche de rôle (décision du 16/11/2026, aucune liste de rôles écrite dans le code). Le régler dans cet écran créerait une seconde source. Le rôle destinataire est donc **lu** dans la matrice en force (détenteurs du geste) et se règle à la fiche de rôle ; le filtre « Rôle destinataire » s'appuie sur cette lecture. Les huit événements que le poste ne produit pas gardent leur texte indicatif, marqué comme tel.

## Branchements (07/12/2026, après la fin du chantier des réactifs)

| Branchement | Effet | Fichiers |
|---|---|---|
| Valeurs de référence à la saisie des résultats | La saisie (badge d'écart, liste des anomalies) et le compte rendu imprimé comparent la valeur aux bornes réglées pour le sexe et la tranche d'âge du patient sur la fiche analyse, version en vigueur à la date de la demande (`variableAuPatient`) ; une borne non réglée garde l'ancienne référence (lot en service, sinon variable). Une ligne dont une borne est vide affiche « À valider par le biologiste » en petit sous la référence. Rien n'est réécrit : un résultat validé passe toujours par la rectification. | `cfg_finitions.dart`, `m5/res_resultats.dart`, `m5/res_commun.dart` |
| Catégorie de la cascade à la caisse | `ligneSaisie` reçoit `categorieCascade` ; la facturation la lit sur la fiche acte à la date de la pièce (`categorieCascadeReglee`) et elle l'emporte ; non réglée, la déduction par le secteur et le libellé reste. | `caisse/emission.dart` (insertion minimale), `m8/facturation.dart` |

## Nouvelle collection

- `caracteristiquesCatalogue` (configuration, la mère écrit, ajout seul) : déclarée dans `cfbConfigurationMereVague2` (`cfb_donnees.dart`), reprise côté mère par la table des familles (famille R) et exclue des téléphones par la même liste ; libellé dans `cfbLibellesCollections`.

Réglages locaux (pas de collection) : `notificationsClassement` (collection `reglages`), `peripheriques.json` (dossier des données du poste).

## Fichiers partagés touchés

`fiches/fiches.dart` (sept insertions ciblées), `configuration/cfb_donnees.dart` (deux), `sigh_domaine.dart` (un export), `shell/centre_notifications.dart` (priorité réglée), `impression/apercu.dart` (imprimante choisie).

## Reste à faire

- **Sonorisation (8)** : non fait. Le format nominatif est exclu définitivement par l'invariant S-1 (`PRD-sonorisation.md`, « Prononcer un nom… : hors périmètre définitif ») : la commande restera absente. L'appel « Ticket numéro X, cabinet Y » attend la question Q3 de la Direction. Le poste ne livre aucune mélodie (seulement des clips de voix dans `assets/audio/voix`) : il n'y a rien à choisir tant qu'aucun son d'appel n'est fourni.
- `m5/cat_valeurs.dart` n'affiche pas les lignes par sexe et âge (elles se lisent et se règlent sur la fiche analyse).
- La durée estimée n'est lue par aucun agenda.

## Valeurs à valider

| Valeur | Qui tranche |
|---|---|
| Bornes de référence par sexe et âge (toutes vides par défaut) | Biologiste |
| Paillasse et réactif consommé par test de chaque analyse (vides) | Biologiste |
| Durée estimée et catégorie de la cascade de chaque acte (vides : catégorie déduite du secteur) | Direction (et Comptable pour la catégorie) |
| Module et niveau de chaque notification (vides : la source décide) | Direction |
| Appel sonore par numéro de ticket (Q3) | Direction |
