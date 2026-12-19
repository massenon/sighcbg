<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Symfony\Component\HttpFoundation\Response;

/**
 * CONSIGNES DE SÉCURITÉ (b), (c) et (f) DU RELAIS EN PRODUCTION (Direction, 24/11/2026 ; ADR-0010).
 *
 * (b) HTTPS obligatoire quand `RELAIS_HTTPS_OBLIGATOIRE=true` : une page du panneau en HTTP est REDIRIGÉE vers HTTPS ; un appel d'API en HTTP est REFUSÉ en le nommant
 *     (`https_requis`), car rediriger un POST perdrait le corps et exposerait le jeton. HSTS (`RELAIS_HSTS_SECONDES`) sur toute réponse servie en HTTPS.
 * (c) En-têtes : `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `Referrer-Policy`, et une CSP réglable (`RELAIS_CSP`) sur les pages HTML ; la page publique de satisfaction
 *     garde la sienne, plus stricte.
 * (f) Journal d'accès du panneau : chaque requête du panneau d'un compte connecté (qui, quand, adresse, méthode et chemin) quand `RELAIS_JOURNAL_ACCES_PANNEAU=true` ; jamais un corps.
 */
class EntetesSecurite
{
    public function handle(Request $request, Closure $next): Response
    {
        if (config('relais.https_obligatoire') && ! $request->isSecure()) {
            if ($request->isMethod('GET') && ! $request->expectsJson()) {
                return redirect()->secure($request->getRequestUri(), 301);
            }

            return response()->json(['code' => 'https_requis', 'motif' => 'Le relais n\'accepte que HTTPS.', 'geste' => 'Saisir l\'adresse du relais en https://'], 403);
        }
        $reponse = $next($request);
        $h = $reponse->headers;
        // Une page qui pose déjà ses en-têtes, plus stricts (questionnaire public de satisfaction), les garde.
        foreach (['X-Frame-Options' => 'DENY', 'X-Content-Type-Options' => 'nosniff', 'Referrer-Policy' => (string) config('relais.referrer_policy')] as $k => $v) {
            if (! $h->has($k)) {
                $h->set($k, $v);
            }
        }
        if ($request->isSecure() && (int) config('relais.hsts_secondes') > 0) {
            $h->set('Strict-Transport-Security', 'max-age='.(int) config('relais.hsts_secondes').'; includeSubDomains');
        }
        if (! $h->has('Content-Security-Policy') && str_contains((string) $h->get('Content-Type'), 'text/html')) {
            $h->set('Content-Security-Policy', (string) config('relais.csp'));
        }
        if (config('relais.journal_acces_panneau') && $request->is('panneau', 'panneau/*') && auth()->check()) {
            DB::table('relais_audit')->insert([
                'quand' => (int) (microtime(true) * 1000), 'acteur' => (string) auth()->user()->email, 'action' => 'panneau_acces',
                'detail' => mb_substr($request->method().' '.$request->path().' depuis '.$request->ip(), 0, 200),
            ]);
        }

        return $reponse;
    }
}
