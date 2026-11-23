# Modale de notification avec le son, messages retirés, rappels à toute heure (23/11/2026)

Demandes de la Direction du 23/11/2026, branche `tr-ntf`.

## 1. Son + modale de notification

### Ce qui existait
Le moteur de notifications du poste (`CentreNotifications`) route les alertes par rôle et par droits ; `SonAlertes` écoute le centre et sonne (profil, temporisation,
acquittement) ; la cloche ouvre `modal_notifications.dart` ; à la connexion s'ouvre « À votre arrivée ». Rien n'ouvrait de modale au moment où une alerte sonnait,
et rien ne se passait au déverrouillage.

### Ce qui est fait
* `SonAlertes` reçoit un rappel `surNouvelles` : il donne à la modale les alertes pour lesquelles il vient de sonner. Le son n'est joué que là (la modale ne sonne
  jamais : un son par sonnerie, avec le garde `SON_NON_JOUE` de `CfbAudio` inchangé). Sans canal sonore sur le poste, la modale s'ouvre quand même.
* `apps/poste/lib/shell/file_modale_alertes.dart` : `FileModaleAlertes` (la file) et `ouvrirModaleAlertes` (la modale « Nouvelles notifications »).
  Titre, détail, gravité, heure de réception (horloge injectée), « Voir » (ouvre l'écran cible ; absent sans lien), « Acquitter », « Plus tard » (vide la file,
  les alertes restent à la cloche).
* **File** : plusieurs alertes = UNE modale à liste ; une alerte arrivée pendant que la modale est ouverte s'y ajoute ; une alerte n'entre qu'une fois dans la file
  tant que sa cause dure ; la file vide (tout acquitté, réglé ailleurs), la modale se ferme.
* **Droits et préférences** : la file ne contient que ce que le centre route pour le rôle connecté (droits, activités fermées). Respectés : le réglage
  « Notifications visuelles » (`notificationsSon.visuel`, faux = pas de modale, le son joue) et, pour les sources qui ont un événement dans la matrice
  (`stock_seuil` rupture, `lots_peremption` péremption, `mecef_rejet` mecef, `a_valider_besoins` commande), la case « application » de l'événement
  (`notificationsCanaux`). Les profils sonores (silencieux, critique seulement) et la temporisation restent ceux du service : pas de son, pas de modale.
* **Session verrouillée** : le son est joué, la modale s'ouvre par-dessus l'écran de verrouillage avec le seul texte « N nouvelle(s) notification(s) » (RG-13 :
  aucun titre, nom ou détail). Un bouton « Fermer » la range sans rien perdre (elle couvre le champ du mot de passe). Une modale déjà ouverte au moment du
  verrouillage bascule d'elle-même du détail au texte neutre.
* **Déverrouillage** : s'il y a des notifications non lues, la modale s'ouvre automatiquement avec la liste complète ; s'il n'y en a aucune, rien ne s'ouvre.
  Une nouvelle personne connectée repart d'une file vide (ce qui l'attend est dit par « À votre arrivée »).
* Coque : `_surFileAlertes` (ouverture unique, jamais sur la connexion ni sur un écran autonome hors verrouillage).

### Limites dites
* La modale est liée au son : profil silencieux ou son coupé = pas de modale (cloche et badge continuent). À arbitrer par la Direction si elle veut une modale sans son.
* Une alerte persistante qui resonne après la temporisation ne rouvre pas de modale (déjà annoncée) ; le son, lui, suit toujours la temporisation (règle existante).
* Les sources sans événement dans la matrice (échéances, laboratoire, plan de travail annuel, notifications de poste) ne sont filtrées que par « Notifications visuelles ».
* Aucune capture de l'écran réel : tests de widget seulement.

### Tests
`apps/poste/test/notifications_modale_test.dart` (horloge et lanceur de son injectés) : modale + son, une seule modale pour plusieurs alertes, Acquitter, Plus tard,
réglage visuel fermé, session verrouillée (texte neutre, aucune donnée), déverrouillage (ouverture automatique), aucune notification (pas de modale).

## 2. Messages supprimés (texte seul, la règle reste)

Retirés de `cft_tarifs.dart` (modale « Nouvelle prestation » / « Proposer un changement de prix ») : « La prestation est créée sans prix en vigueur : elle ne se facture
qu'après le Oui qui valide sa première version. » et « Deux états, visibles : « Enregistrer » dépose une proposition… ». Le circuit Enregistrer / Valider, le refus
`TARIF_A_VALIDER` et la note de prix en vigueur d'une prestation existante sont inchangés. Ajoutés à la liste datée de `messages_supprimes_test.dart`.

## 3. Rappels de rendez-vous : à tout moment, sans restriction d'heure (décision AU 3)

### La règle supprimée
Le service de la mère ne déposait les envois automatiques qu'**une fois par jour, à partir de `sms.heureExecution` (9 h par défaut)** : un rendez-vous pris après le tour
du jour pour le lendemain ne recevait son rappel de la veille qu'au tour suivant, donc trop tard. Aucune règle « 18 h » n'existe ailleurs (recherche dans le domaine,
le poste et le relais : rien).

### Ce qui change
* `smsAutoEstDu` (domaine) : le tour est dû dès qu'un envoi est ouvert, à toute heure ; `executerAutomatiques` (mère) est rejoué à chaque battement (une fois par minute au plus).
  Aucun doublon : la clé d'envoi `rappel_rdv:<patient>:<jour>` et la trace existent déjà. Un tour qui ne dépose rien et ne dit rien de nouveau n'écrase plus le bilan ni
  n'écrit au journal.
* `sms.heureExecution` : toujours lu par `smsAutoReglageA` (versions datées conservées, pas de migration), **sans effet** ; son libellé et son aide le disent. Le badge
  « Heure : N h » de l'écran de la passerelle est retiré et le texte de l'écran dit « à tout moment ».
* Défauts vérifiés : passerelle fermée (`smsActifDefaut = false`), rappel de rendez-vous et vœux fermés (`defaut: false`) ; l'ouverture est un geste réservé (`reglage_sms`).
* Fournisseurs : Twilio est déjà un fournisseur nommé (domaine `sms.dart`, pilote `PiloteTwilio` du relais, variables `RELAIS_SMS_TWILIO_*`). Rien n'a été ajouté ni
  inventé. Vonage est proposé aussi (décision du 17/11/2026) ; le choix du premier fournisseur de la recette se règle au `.env` du relais. Le relais n'a pas été touché.

### Écart daté
`sms_auto_test.dart` (domaine) et `sms_mere_test.dart` (sync_dart) : les anciens cas « avant l'heure rien ne part » et « même jour, le tour n'est plus dû » sont remplacés
par « à toute heure » et « rendez-vous pris à 22 h : rappel immédiat, sans doublon ». `mere_sms_test.dart` : le badge « Heure » est absent.
