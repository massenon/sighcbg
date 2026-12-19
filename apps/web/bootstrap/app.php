<?php

use App\Http\Middleware\EntetesSecurite;
use App\Http\Middleware\ExigerDoubleAuthentification;
use App\Http\Middleware\ExigerSuperadmin;
use App\Http\Middleware\ProxiesDeConfiance;
use App\Http\Middleware\RestreindreAdressesPanneau;
use Illuminate\Foundation\Application;
use Illuminate\Foundation\Configuration\Exceptions;
use Illuminate\Foundation\Configuration\Middleware;
use Illuminate\Http\Middleware\TrustProxies;
use Illuminate\Support\Facades\Route;

return Application::configure(basePath: dirname(__DIR__))
    ->withRouting(
        web: __DIR__.'/../routes/web.php',
        commands: __DIR__.'/../routes/console.php',
        health: '/up',
        then: function () {
            // Le relais (contrat de packages/sync/banc/relais.js) : API SANS session ni CSRF, jetons d'appareil.
            Route::middleware([])->group(base_path('routes/relais.php'));
        },
    )
    ->withMiddleware(function (Middleware $middleware): void {
        // Le panneau est le seul espace authentifié du relais.
        $middleware->redirectGuestsTo('/panneau/connexion');
        $middleware->redirectUsersTo('/panneau');
        // Lot RLS-SYNC : le panneau est réservé au superadmin (403 sinon, tentative journalisée).
        $middleware->alias(['superadmin' => ExigerSuperadmin::class, 'adresses-panneau' => RestreindreAdressesPanneau::class, 'totp' => ExigerDoubleAuthentification::class]);
        // Consignes de sécurité (b), (c), (f) du 24/11/2026 : HTTPS, en-têtes, journal d'accès du panneau ; sur TOUTES les réponses (panneau et API).
        $middleware->append(EntetesSecurite::class);
        // 09/12/2026 : seuls les proxies nommés par RELAIS_PROXIES_CONFIANCE (.env) sont crus pour l'adresse du visiteur ; aucun par défaut, jamais tous.
        $middleware->replace(TrustProxies::class, ProxiesDeConfiance::class);
    })
    ->withExceptions(function (Exceptions $exceptions): void {
        //
    })->create();
