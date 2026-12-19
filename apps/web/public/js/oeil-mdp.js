/* L'œil « afficher / masquer le mot de passe » du panneau. Aucune dépendance, aucune ressource externe.
   Un seul écouteur délégué sur le document : il survit aux rendus de Livewire et d'Alpine, qui remplacent les nœuds.
   Le bouton (`[data-oeil-mdp]`) bascule le type du champ voisin (`input` du même `.mdp`) entre `password` et `text`, et tient à jour aria-pressed,
   aria-label et title. Le champ revient TOUJOURS masqué : au chargement, à la restauration depuis le cache du navigateur (pageshow) et après une navigation
   Livewire. La valeur saisie n'est jamais lue ni copiée. */
(function () {
    'use strict';
    var MONTRER = 'Afficher le mot de passe';
    var CACHER = 'Masquer le mot de passe';

    function champDe(bouton) {
        var enveloppe = bouton.closest('.mdp');
        return enveloppe ? enveloppe.querySelector('input') : null;
    }
    function regler(bouton, visible) {
        var champ = champDe(bouton);
        if (!champ) { return; }
        champ.type = visible ? 'text' : 'password';
        bouton.setAttribute('aria-pressed', visible ? 'true' : 'false');
        bouton.setAttribute('aria-label', visible ? CACHER : MONTRER);
        bouton.title = visible ? CACHER : MONTRER;
    }
    function toutMasquer() {
        Array.prototype.forEach.call(document.querySelectorAll('[data-oeil-mdp]'), function (b) { regler(b, false); });
    }
    document.addEventListener('click', function (e) {
        var bouton = e.target.closest ? e.target.closest('[data-oeil-mdp]') : null;
        if (!bouton) { return; }
        e.preventDefault();
        regler(bouton, bouton.getAttribute('aria-pressed') !== 'true');
    });
    window.addEventListener('pageshow', toutMasquer);
    document.addEventListener('livewire:navigated', toutMasquer);
    document.documentElement.classList.add('js-oeil');
})();
