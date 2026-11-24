<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Symfony\Component\HttpFoundation\IpUtils;
use Symfony\Component\HttpFoundation\Response;

/**
 * CONSIGNE DE SÉCURITÉ (a) DU RELAIS EN PRODUCTION (Direction, 24/11/2026 ; ADR-0010) : le PANNEAU d'administration n'est joignable que depuis les adresses autorisées
 * (IP ou plages CIDR, IPv4 ou IPv6), réglées par `RELAIS_PANNEAU_ADRESSES` dans le `.env` (modifiable sans SSH, par le gestionnaire de fichiers de cPanel : procédure de secours
 * dans `docs/guides/DEPLOIEMENT-CPANEL.md`). Liste vide : aucune restriction (essai) ; la page Hébergement le signale. Les routes de synchronisation des appareils et de la mère
 * ne passent PAS par ce filtre : elles s'authentifient par jeton ou par secret. Un refus est journalisé (adresse, chemin), sans rien d'autre.
 */
class RestreindreAdressesPanneau
{
    public function handle(Request $request, Closure $next): Response
    {
        $liste = self::adresses();
        if ($liste !== [] && ! IpUtils::checkIp((string) $request->ip(), $liste)) {
            DB::table('relais_audit')->insert([
                'quand' => (int) (microtime(true) * 1000), 'acteur' => 'adresse:'.$request->ip(), 'action' => 'panneau_adresse_refusee', 'detail' => mb_substr($request->path(), 0, 120),
            ]);
            abort(403, 'Adresse non autorisée pour le panneau du relais.');
        }

        return $next($request);
    }

    /** @return list<string> */
    public static function adresses(): array
    {
        $brut = (string) config('relais.panneau_adresses', '');

        return array_values(array_filter(array_map('trim', preg_split('/[,;\s]+/', $brut) ?: []), fn ($a) => $a !== ''));
    }
}
