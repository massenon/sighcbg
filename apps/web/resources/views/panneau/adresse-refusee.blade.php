<!doctype html>
<html lang="fr">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <meta name="robots" content="noindex, nofollow">
    <title>Adresse non autorisée, relais</title>
    <link rel="icon" href="{{ asset('favicon.ico') }}" sizes="16x16 32x32 48x48">
    <link rel="stylesheet" href="{{ asset('css/jetons.css') }}">
    <link rel="stylesheet" href="{{ asset('css/panneau.css') }}">
</head>
<body>
<main class="accueil">
    <section class="accueil-carte" aria-labelledby="refus-titre">
        <div class="accueil-tete">
            <img src="{{ asset('img/logo.png') }}" alt="" width="72" height="72">
            <p class="marque-nom">{{ config('identite.nom') }}</p>
        </div>
        <div class="accueil-corps">
            <h1 id="refus-titre">403 : {{ $motif }}</h1>
            <p class="sous-titre">Le panneau d'administration n'est ouvert qu'aux adresses autorisées. Les postes, les téléphones et la mère ne sont pas concernés : la clinique continue de fonctionner.</p>
            <p>Votre adresse vue par le relais : <strong data-adresse>{{ $s['adresse'] }}</strong> ({{ $s['famille'] }})</p>
            @if($s['plage'])
                <p>Si votre adresse change souvent (adresse dynamique, téléphone, clé 4G), la plage correspondante est : <strong>{{ $s['plage'] }}</strong>@if($s['famille'] === 'IPv4') (plage plus large, partagée avec d'autres abonnés du fournisseur : à n'employer qu'à défaut)@endif.</p>
            @endif
            <p><strong>Que faire :</strong></p>
            <ol>
                <li>cPanel, « Gestionnaire de fichiers », dossier du relais, afficher les fichiers cachés, fichier <code>.env</code>, « Modifier ».</li>
                <li>Ajouter cette adresse (ou la plage) à la ligne <code>RELAIS_PANNEAU_ADRESSES</code>, séparée des autres par une virgule, sans espace. Enregistrer.</li>
                <li>Recharger cette page. Si le refus persiste, la configuration est en cache : créer le fichier <code>storage/app/config-recharger.txt</code> (vide) dans le dossier du relais et attendre une minute.</li>
            </ol>
            <p class="sous-titre">Code du refus : {{ $code }}. Ce refus est inscrit au journal du relais.</p>
        </div>
    </section>
</main>
</body>
</html>
