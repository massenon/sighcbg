<!doctype html>
<html lang="fr">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <meta name="robots" content="noindex, nofollow">
    <title>Double authentification · Relais SIGH-CBG</title>
    <link rel="icon" href="{{ asset('favicon.ico') }}" sizes="16x16 32x32 48x48">
    <link rel="stylesheet" href="{{ asset('css/jetons.css') }}">
    <link rel="stylesheet" href="{{ asset('css/panneau.css') }}">
</head>
<body>
<main class="accueil">
    <section class="accueil-carte" aria-labelledby="totp-titre">
        <div class="accueil-tete">
            <img src="{{ asset('img/logo.png') }}" alt="" width="72" height="72">
            <p class="marque-nom">{{ config('identite.nom') }}</p>
        </div>
        <form class="accueil-corps" method="post" action="{{ route('panneau.totp.envoi') }}">
            @csrf
            <h1 id="totp-titre">Double authentification</h1>
            <p class="sous-titre">Saisir le code à six chiffres affiché par l'application d'authentification de votre téléphone, ou un de vos codes de secours.</p>
            <label class="champ" for="code"><span>Code</span>
                <input id="code" name="code" type="text" inputmode="numeric" autocomplete="one-time-code" required autofocus maxlength="12"></label>
            @error('code') <div class="erreur" role="alert">{{ $message }}</div> @enderror
            <button class="btn" type="submit">Valider</button>
        </form>
        <form class="accueil-corps" method="post" action="{{ route('panneau.deconnexion') }}">@csrf <button class="btn secondaire" type="submit">Annuler et se déconnecter</button></form>
        <p class="note">Téléphone perdu et plus aucun code de secours : la réinitialisation se fait par fichier, sur le serveur (procédure dans le guide de déploiement).</p>
    </section>
</main>
</body>
</html>
