<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * CONSIGNE (e) DU 24/11/2026 : double authentification du panneau (TOTP, `App\Relais\Totp`).
 *
 * - Un compte dont la double authentification est ACTIVE n'ouvre aucune page du panneau (ni le canal Livewire) tant que le code du téléphone (ou un code de secours) n'a pas été saisi
 *   dans cette session : il est renvoyé à la page de saisie.
 * - Quand `RELAIS_TOTP_OBLIGATOIRE=true` (production), un compte sans double authentification est renvoyé à la page « Double authentification » pour l'activer ; il n'ouvre rien d'autre.
 * - Pages toujours permises : la saisie, la page d'activation, la déconnexion.
 * - Canal Livewire : ce filtre est PERSISTANT (`Livewire::addPersistentMiddleware`) : il est rejoué avec la route de la page d'origine du composant, et une redirection y devient
 *   un refus. Sur le canal lui-même (sans route du panneau), un compte non validé est refusé.
 */
class ExigerDoubleAuthentification
{
    private const ROUTES_PERMISES = ['panneau.totp', 'panneau.totp.envoi', 'panneau.securite', 'panneau.deconnexion'];

    public function handle(Request $request, Closure $next): Response
    {
        $u = $request->user();
        if ($u === null) {
            return $next($request);
        }
        $route = $request->route()?->getName();
        // Le canal Livewire (`/livewire/update`) n'a pas de nom de route du panneau : seule la page « Double authentification » peut y répondre avant validation.
        $livewire = $request->is('livewire/update');
        if ($u->totp_actif && ! session('panneau_totp_ok')) {
            if (in_array($route, ['panneau.totp', 'panneau.totp.envoi', 'panneau.deconnexion'], true)) {
                return $next($request);
            }
            if ($livewire || $request->expectsJson()) {
                abort(403, 'Double authentification requise.');
            }

            return redirect()->route('panneau.totp');
        }
        if (! $u->totp_actif && config('relais.totp_obligatoire')) {
            if (in_array($route, self::ROUTES_PERMISES, true) || $livewire) {
                return $next($request);
            }

            return redirect()->route('panneau.securite');
        }

        return $next($request);
    }
}
