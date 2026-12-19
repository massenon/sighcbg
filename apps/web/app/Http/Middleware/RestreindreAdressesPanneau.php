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
 *
 * 09/12/2026 : le refus se nomme (code, motif, geste) et montre au visiteur SA PROPRE adresse telle que le relais la voit (jamais la liste autorisée), pour qu'il sache quoi
 * ajouter ; une adresse IPv4 vue sous sa forme IPv6 (`::ffff:a.b.c.d`) est comparée aussi sous sa forme IPv4 ; les crochets et guillemets d'une entrée sont ignorés.
 */
class RestreindreAdressesPanneau
{
    public const CODE = 'adresse_non_autorisee';

    public const MOTIF = 'Adresse non autorisée pour le panneau du relais.';

    public const GESTE = 'Ajouter cette adresse (ou sa plage) à RELAIS_PANNEAU_ADRESSES dans le fichier .env du relais, par le gestionnaire de fichiers de cPanel, puis vider le cache de configuration s\'il existe (docs/guides/DEPLOIEMENT-CPANEL.md, procédure de secours (a)).';

    public function handle(Request $request, Closure $next): Response
    {
        $liste = self::adresses();
        $ip = (string) $request->ip();
        if ($liste !== [] && ! self::autorisee($ip, $liste)) {
            DB::table('relais_audit')->insert([
                'quand' => (int) (microtime(true) * 1000), 'acteur' => 'adresse:'.$ip, 'action' => 'panneau_adresse_refusee', 'detail' => mb_substr($request->path(), 0, 120),
            ]);

            return self::refus($request, $ip);
        }

        return $next($request);
    }

    /** @return list<string> */
    public static function adresses(): array
    {
        return self::liste((string) config('relais.panneau_adresses', ''));
    }

    /**
     * Lit une liste d'adresses ou de plages séparées par des virgules, des points-virgules ou des blancs ; crochets et guillemets ignorés.
     *
     * @return list<string>
     */
    public static function liste(string $brut): array
    {
        $morceaux = preg_split('/[,;\s]+/', $brut) ?: [];

        return array_values(array_filter(array_map(fn ($a) => trim(str_replace(['[', ']', '"', "'"], '', $a)), $morceaux), fn ($a) => $a !== ''));
    }

    /** @param  list<string>  $liste */
    public static function autorisee(string $ip, array $liste): bool
    {
        if ($ip === '') {
            return false;
        }
        if (IpUtils::checkIp($ip, $liste)) {
            return true;
        }
        // Une adresse IPv4 présentée sous sa forme IPv6 (serveur à double pile) : comparée aussi en IPv4.
        if (preg_match('/^::ffff:(\d{1,3}(?:\.\d{1,3}){3})$/i', $ip, $m)) {
            return IpUtils::checkIp($m[1], $liste);
        }

        return false;
    }

    /**
     * Ce qu'on suggère d'ajouter : l'adresse elle-même et, pour une adresse qui change, sa plage usuelle (IPv6 : le /64 du foyer ; IPv4 : le /24, plus large, à n'employer
     * qu'en connaissance de cause). Rien d'autre que l'adresse du visiteur lui-même n'est montré.
     *
     * @return array{adresse: string, famille: string, plage: ?string}
     */
    public static function suggestion(string $ip): array
    {
        if (preg_match('/^::ffff:(\d{1,3}(?:\.\d{1,3}){3})$/i', $ip, $m)) {
            $ip = $m[1];
        }
        if (filter_var($ip, FILTER_VALIDATE_IP, FILTER_FLAG_IPV4)) {
            $o = explode('.', $ip);

            return ['adresse' => $ip, 'famille' => 'IPv4', 'plage' => $o[0].'.'.$o[1].'.'.$o[2].'.0/24'];
        }
        if (filter_var($ip, FILTER_VALIDATE_IP, FILTER_FLAG_IPV6)) {
            $octets = (string) inet_pton($ip);
            $plage = inet_ntop(substr($octets, 0, 8).str_repeat("\0", 8));

            return ['adresse' => $ip, 'famille' => 'IPv6', 'plage' => $plage === false ? null : $plage.'/64'];
        }

        return ['adresse' => $ip, 'famille' => 'inconnue', 'plage' => null];
    }

    private static function refus(Request $request, string $ip): Response
    {
        $s = self::suggestion($ip);
        if ($request->expectsJson() && ! $request->hasHeader('X-Livewire')) {
            return response()->json(['code' => self::CODE, 'motif' => self::MOTIF, 'geste' => self::GESTE, 'adresse' => $s['adresse'], 'famille' => $s['famille']], 403);
        }

        return response()->view('panneau.adresse-refusee', ['s' => $s, 'motif' => self::MOTIF, 'code' => self::CODE], 403);
    }
}
