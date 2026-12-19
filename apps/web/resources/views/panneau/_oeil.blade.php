{{-- L'œil « afficher / masquer le mot de passe » : à poser juste après un <input type="password"> dans un <span class="mdp">.
     Le comportement est dans public/js/oeil-mdp.js (aucune ressource externe) ; sans JavaScript, le champ reste masqué et le bouton est caché par la feuille. --}}
<button type="button" class="oeil-mdp" data-oeil-mdp aria-pressed="false" aria-label="Afficher le mot de passe" title="Afficher le mot de passe">
    <svg class="icone oeil-ouvert" aria-hidden="true" focusable="false" viewBox="0 0 24 24"><path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7-10-7-10-7z"/><circle cx="12" cy="12" r="3"/></svg>
    <svg class="icone oeil-barre" aria-hidden="true" focusable="false" viewBox="0 0 24 24"><path d="M9.9 4.2A10 10 0 0 1 12 4c6.4 0 10 8 10 8a17 17 0 0 1-2.2 3.2"/><path d="M6.6 6.6A17 17 0 0 0 2 12s3.6 8 10 8a9.7 9.7 0 0 0 5.4-1.6"/><path d="M14.1 14.1a3 3 0 1 1-4.2-4.2"/><path d="M2 2l20 20"/></svg>
</button>
