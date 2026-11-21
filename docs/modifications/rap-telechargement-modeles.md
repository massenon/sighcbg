# RAP : télécharger les modèles de rapports

## Cause

Écran « Générateur de rapports » (`rapports-generateur`). Un clic sur une carte du panneau « Modèles enregistrés » ne faisait que CHARGER le modèle dans le formulaire (titre, destinataire, sections cochées) et annoncer « Modèle … chargé. » : aucune commande ne produisait de fichier. « Prévisualiser et imprimer » n'ouvrait que l'aperçu A4. Ce comportement est celui de la maquette (cf. vecteurs `rap.json`), donc rien n'était « cassé » : la fonction de téléchargement n'existait pas.

Second défaut trouvé sur le chemin : dans l'aperçu, « Enregistrer en PDF » écrit dans le dossier TEMPORAIRE du système, sans choix d'emplacement, et son appel n'était pas protégé : une exception (génération ou écriture) était avalée, sans message.

## Ce qui a été fait

« Télécharger un modèle » = obtenir le PDF du rapport préparé avec ce modèle (titre, destinataire et sections du modèle ; période, dates et filigrane du formulaire), sur le papier à en-tête officiel, enregistré à l'emplacement CHOISI par l'agent (boîte « Enregistrer sous », mécanisme `file_selector` déjà employé par l'import).

- `apps/poste/lib/impression/apercu.dart` : `ImpressionPoste.telecharger` (injectable, boîte « Enregistrer sous » par défaut, rend le chemin ou `null` si annulé) ; `pieceComplete` (identité légale et signataires lus au magasin, extraite d'`afficherApercu`) ; `telechargerPdf` (annulation, échec de génération ou d'écriture : toujours un message à l'écran avec la cause) ; « Enregistrer en PDF » de l'aperçu protégé par un `try/catch` qui affiche « Enregistrement impossible… » (le comportement nominal est inchangé).
- `apps/poste/lib/modules/rap/rap_generateur.dart` : composition de la pièce factorisée (`_piece`, refus nommés inchangés) ; icône « Télécharger le PDF du modèle » sur chacune des quatre cartes (le clic sur la carte charge toujours le modèle) ; bouton « Télécharger le PDF » sous « Prévisualiser et imprimer » pour le rapport du formulaire.
- `apps/poste/test/rap_test.dart` : groupe « téléchargement des modèles ».

## Tests

`rap_test.dart` : pour chacun des quatre modèles, le téléchargement écrit un PDF (en-tête `%PDF`, plus de 2 000 octets, au moins une page, titre du modèle et auteur = identité légale de la clinique en métadonnées, nom `CBG-…`, message « PDF téléchargé. » avec le chemin) ; annulation dite ; échec d'écriture (accès refusé) dit avec sa cause ; bouton du formulaire (refus « Sélectionner au moins une section. » puis succès). Emplacement injecté : aucune fenêtre système.

## Limites

- La boîte « Enregistrer sous » native n'a pas été exercée sur un poste Windows réel.
- Le texte de l'en-tête dans les flux compressés du PDF n'est pas relu par les tests (métadonnées et génération seulement) ; l'en-tête visuel est celui de `pdfA4`, déjà testé ailleurs.
- Le fichier « modèle » lui-même (définition des sections) n'est pas exporté : seul le PDF l'est.
- Le cliquet `inventaire-en-dur` signale `cfb_notifications.dart:63` (valeur 125), fichier non touché ici.
