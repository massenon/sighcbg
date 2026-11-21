# L'œil « afficher / masquer le mot de passe » (21/11/2026)

Demande de la Direction : tout champ mot de passe a une icône œil qui affiche / masque la saisie.

## Poste (Flutter)
- `apps/poste/lib/kit/oeil_mot_de_passe.dart` (nouveau, exporté par `kit.dart`) : `BasculeMotDePasse` (masqué par défaut, bouton `IconButton` œil / œil barré Lucide, infobulle et libellé « Afficher / Masquer le mot de passe », focus clavier natif, état dans le State donc perdu à la réouverture) et `cleOeilDe` (clé `<clé du champ>:oeil`).
- `kit/formulaire.dart` : tout `TypeChamp.motDePasse` reçoit l'œil (`form:<nom>:oeil`). Couvre Mon compte, mot de passe M14, phrase de passe, SMTP, pair, utilisateurs, installation (modale).
- `modules/auth/acc_gabarit.dart` : `ChampAcces(masque: true)` pose l'œil lui-même (clé par défaut `<clé>:oeil`, ou `cleOeil`). `acc_ecrans.dart` : l'œil maison de la connexion est remplacé par le composant (clé `acces:oeil` conservée). Couvre connexion, session verrouillée, réinitialisation, installation, secours.
- `cfg_base_portable.dart`, `mrd_cle_restauration.dart`, `mrc_commun.dart`, `reglages_poste.dart` (3 champs) : même composant.
- Aucun comportement de saisie, validation ou sécurité modifié ; la valeur n'est jamais lue ni affichée dans une infobulle.

## Relais web
- `resources/views/panneau/_oeil.blade.php` (bouton `type="button"`, `aria-label`, `aria-pressed`, `title`, SVG en ligne), `public/js/oeil-mdp.js` (écouteur délégué, rebascule en masqué au chargement, `pageshow` et `livewire:navigated`), CSS en fin de `public/css/panneau.css` (variables de jetons uniquement). Neuf champs enveloppés dans `<span class="mdp">` : connexion, superadmin (3), paramètres (3), consultation (2). Script chargé par `connexion.blade.php` et `layouts/panneau.blade.php`. Sans JavaScript, le bouton est caché et le champ reste masqué.
- `aria-label` ajoutés aux champs de connexion et superadmin pour que le nom du champ ne contienne pas celui du bouton.

## Tests
- Nouveaux : `apps/poste/test/oeil_mot_de_passe_test.dart` (7 passent), groupe « l'œil » dans `acces_test.dart` (connexion, session verrouillée + réouverture, réinitialisation), cas dans `reglages_poste_test.dart`, `apps/web/tests/js/oeil-mdp.test.mjs` (8 ; avec `panneau-jetons.test.mjs` : 37/37).
- Passés avant fusion : acces_test (81), installation_ecrans, cfg_compte, base_portable_ecran, demarrage_poste, reglages_poste.
- Après fusion de la branche principale : acces_test n'échoue que sur 2 cas étrangers à l'œil (« aide-apropos textes… », « plan-du-site inventaire… » : attendent FINANCIER, la branche principale a renommé en Finances).

## Limites / reste
- PHPUnit/Livewire du relais non lancé (`vendor` non installé) ; aucun test PHP ajouté. Rien vérifié dans un navigateur ni à l'écran réel du poste.
- Ecrans non rejoués individuellement : mère (mrc_commun, mrd_cle_restauration), base portable (champ secret), modale d'installation.
