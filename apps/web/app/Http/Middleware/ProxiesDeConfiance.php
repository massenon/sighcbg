<?php

namespace App\Http\Middleware;

use Illuminate\Http\Middleware\TrustProxies;
use Illuminate\Http\Request;

/**
 * PROXIES DE CONFIANCE (09/12/2026, suite de la consigne (a) du 24/11/2026) : remplace le TrustProxies de Laravel dans la pile globale. Quand l'hébergeur place un proxy ou
 * un CDN devant le relais, l'adresse de la connexion est celle du proxy ; seuls les proxies NOMMÉS par `RELAIS_PROXIES_CONFIANCE` (IP ou CIDR, `.env`) sont crus pour l'en-tête
 * X-Forwarded-For (et le protocole, le port). Vide (défaut) : aucun proxy cru. Jamais de confiance à tous : « * », « ** » et toute plage /0 sont écartés. L'en-tête
 * X-Forwarded-Host n'est pas cru (les adresses produites par le relais suivent APP_URL et l'hôte de la requête).
 */
class ProxiesDeConfiance extends TrustProxies
{
    protected $headers = Request::HEADER_X_FORWARDED_FOR | Request::HEADER_X_FORWARDED_PORT | Request::HEADER_X_FORWARDED_PROTO;

    /** @return list<string> */
    public static function liste(): array
    {
        return array_values(array_filter(
            RestreindreAdressesPanneau::liste((string) config('relais.proxies_confiance', '')),
            fn (string $p) => $p !== '*' && $p !== '**' && ! preg_match('#/0+$#', $p),
        ));
    }

    /** @return list<string> */
    protected function proxies()
    {
        return self::liste();
    }
}
