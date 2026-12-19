<?php

namespace App\Relais;

/**
 * DOUBLE AUTHENTIFICATION DU PANNEAU (consigne (e) de la Direction, 24/11/2026 ; plan ADR-0010, lot K).
 *
 * TOTP selon la RFC 6238 (HMAC-SHA1, pas de 30 secondes, 6 chiffres), en PHP pur : aucun service externe, aucune bibliothèque. Le secret (160 bits) est engendré au relais et
 * saisi dans l'application d'authentification du téléphone de l'administrateur (clé de configuration en base32, ou lien `otpauth://`). Il est conservé CHIFFRÉ par `APP_KEY`
 * (voir `App\Models\User`). Les codes de secours ne sont conservés que par leur empreinte SHA-256 et ne servent qu'une fois.
 *
 * Ce n'est pas une règle de gestion de la clinique : c'est la sécurité d'accès du relais lui-même (le relais reste opaque).
 */
final class Totp
{
    public const PAS_SECONDES = 30;

    public const CHIFFRES = 6;

    /** Fenêtre de tolérance (en pas) autour de l'heure du serveur : un téléphone dont l'horloge dérive d'au plus 30 s passe encore. */
    public const FENETRE = 1;

    private const ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

    public static function nouveauSecret(): string
    {
        return self::base32(random_bytes(20));
    }

    public static function base32(string $octets): string
    {
        $bits = '';
        foreach (str_split($octets) as $c) {
            $bits .= str_pad(decbin(ord($c)), 8, '0', STR_PAD_LEFT);
        }
        $sortie = '';
        foreach (str_split($bits, 5) as $bloc) {
            $sortie .= self::ALPHABET[bindec(str_pad($bloc, 5, '0'))];
        }

        return $sortie;
    }

    public static function debase32(string $texte): string
    {
        $texte = strtoupper(preg_replace('/[^A-Za-z2-7]/', '', $texte) ?? '');
        $bits = '';
        foreach (str_split($texte) as $c) {
            $bits .= str_pad(decbin((int) strpos(self::ALPHABET, $c)), 5, '0', STR_PAD_LEFT);
        }
        $sortie = '';
        foreach (str_split($bits, 8) as $octet) {
            if (strlen($octet) === 8) {
                $sortie .= chr(bindec($octet));
            }
        }

        return $sortie;
    }

    /** Le pas courant (nombre de périodes de 30 s depuis l'époque Unix). */
    public static function pas(?int $secondes = null): int
    {
        return intdiv($secondes ?? time(), self::PAS_SECONDES);
    }

    public static function code(string $secretBase32, int $pas): string
    {
        $compteur = pack('N2', ($pas >> 32) & 0xFFFFFFFF, $pas & 0xFFFFFFFF);
        $h = hash_hmac('sha1', $compteur, self::debase32($secretBase32), true);
        $decalage = ord($h[19]) & 0x0F;
        $valeur = ((ord($h[$decalage]) & 0x7F) << 24) | (ord($h[$decalage + 1]) << 16) | (ord($h[$decalage + 2]) << 8) | ord($h[$decalage + 3]);

        return str_pad((string) ($valeur % (10 ** self::CHIFFRES)), self::CHIFFRES, '0', STR_PAD_LEFT);
    }

    /**
     * Vérifie un code saisi. Rend le pas accepté, ou null. Un pas déjà utilisé (`$dernierPas`) est REFUSÉ : un code intercepté ne se rejoue pas.
     */
    public static function verifier(string $secretBase32, string $saisi, ?int $dernierPas = null, ?int $secondes = null): ?int
    {
        $saisi = preg_replace('/\s+/', '', $saisi) ?? '';
        if (! preg_match('/^\d{'.self::CHIFFRES.'}$/', $saisi)) {
            return null;
        }
        $courant = self::pas($secondes);
        for ($d = -self::FENETRE; $d <= self::FENETRE; $d++) {
            $p = $courant + $d;
            if ($dernierPas !== null && $p <= $dernierPas) {
                continue;
            }
            if (hash_equals(self::code($secretBase32, $p), $saisi)) {
                return $p;
            }
        }

        return null;
    }

    /** Lien de configuration standard (lu par les applications d'authentification). L'émetteur est le nom du relais, jamais une adresse écrite en dur. */
    public static function lien(string $emetteur, string $compte, string $secretBase32): string
    {
        $libelle = rawurlencode($emetteur.':'.$compte);

        return 'otpauth://totp/'.$libelle.'?secret='.$secretBase32.'&issuer='.rawurlencode($emetteur).'&algorithm=SHA1&digits='.self::CHIFFRES.'&period='.self::PAS_SECONDES;
    }

    /** Clé lisible : groupes de quatre caractères. */
    public static function lisible(string $secretBase32): string
    {
        return trim(chunk_split($secretBase32, 4, ' '));
    }

    /** @return list<string> codes de secours en clair (montrés UNE fois), format xxxx-xxxx */
    public static function nouveauxCodesSecours(int $nombre): array
    {
        $codes = [];
        for ($i = 0; $i < $nombre; $i++) {
            $brut = strtolower(self::base32(random_bytes(5)));
            $codes[] = substr($brut, 0, 4).'-'.substr($brut, 4, 4);
        }

        return $codes;
    }

    public static function empreinteSecours(string $code): string
    {
        return hash('sha256', strtolower(preg_replace('/[^A-Za-z0-9]/', '', $code) ?? ''));
    }
}
