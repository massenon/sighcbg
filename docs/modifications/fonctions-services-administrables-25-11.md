# Fonctions et services administrables (25/11/2026)

**Demande de la Direction** : les postes RH, assurance et radiologie manquaient à l'enregistrement des agents ; les listes de services et de fonctions étaient trop limitées ; il faut pouvoir créer les postes et les fonctions.

## Cause
- La fonction d'un agent venait d'une constante du domaine (`admFonctions`, 15 entrées, tirée de la note des primes) : ni ressources humaines, ni assurance, ni radiologie, ni bloc opératoire.
- Les services venaient déjà de la collection `secteurs` (administrable), mais le jeu livré n'en portait que six.

## Correction
- Domaine : `FonctionsClinique` (`packages/domaine/lib/src/organisation/fonctions_clinique.dart`), semence de 23 fonctions complétée, renommée ou archivée par la collection `fonctions`. Un code archivé quitte la liste ; son libellé reste lisible chez l'agent qui le porte.
- Poste : onglet « Fonctions » de l'Organisation (créer, renommer, archiver, « Charger les fonctions de départ ») ; le champ « Fonction » du Personnel et son filtre lisent cette source.
- Jeu livré : 14 secteurs (+ Radiologie, Assurance, Laboratoire, Maternité, Échographie, Bloc opératoire, Facturation et caisse, Informatique), sans responsable nommé.
- Schéma : `packages/schema/postgres/0007_fonctions.sql`.

## Vérifié
`fonctions_clinique_test` (domaine), `cfg_fonctions_test` (poste), suite complète du domaine (6 147 tests, TZ=UTC).
