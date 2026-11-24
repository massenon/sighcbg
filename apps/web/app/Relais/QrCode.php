<?php

namespace App\Relais;

/**
 * UN CODE QR, DESSINÉ ICI EN PHP PUR (Direction, 24/11/2026 : « QR code de la clé TOTP du panneau », sans service externe ni bibliothèque à téléverser).
 *
 * Périmètre volontairement étroit, celui du lien de configuration `otpauth://` : mode OCTET, niveau de correction M (15 %), versions 1 à 10 (jusqu'à 213 octets),
 * masque choisi par les quatre pénalités de la norme ISO/IEC 18004. Le dessin est un SVG en ligne (aucune image externe, rien à charger : compatible avec la CSP).
 * Écrit d'après la norme ; un essai (`tests/Unit/QrCodeTest.php`) RELIT chaque symbole produit (information de format, démasquage, lecture en zigzag, syndromes de
 * Reed-Solomon nuls, segment octet) et doit retrouver exactement le texte d'origine.
 *
 * Ce n'est pas une règle de gestion : le relais reste opaque.
 */
final class QrCode
{
    /** Codes de correction par bloc et répartition des blocs (nombre, octets de données) au niveau M, versions 1 à 10. */
    private const BLOCS_M = [
        1 => [10, [[1, 16]]],
        2 => [16, [[1, 28]]],
        3 => [26, [[1, 44]]],
        4 => [18, [[2, 32]]],
        5 => [24, [[2, 43]]],
        6 => [16, [[4, 27]]],
        7 => [18, [[4, 31]]],
        8 => [22, [[2, 38], [2, 39]]],
        9 => [22, [[3, 36], [2, 37]]],
        10 => [26, [[4, 43], [1, 44]]],
    ];

    /** Centres des motifs d'alignement. */
    private const ALIGNEMENTS = [
        1 => [], 2 => [6, 18], 3 => [6, 22], 4 => [6, 26], 5 => [6, 30], 6 => [6, 34],
        7 => [6, 22, 38], 8 => [6, 24, 42], 9 => [6, 26, 46], 10 => [6, 28, 50],
    ];

    /** Bits de format du niveau M (norme : L=01, M=00, Q=11, H=10). */
    public const NIVEAU_M = 0;

    public const VERSION_MAX = 10;

    /** @var list<list<bool>> modules[y][x] : vrai = sombre */
    public array $modules = [];

    /** @var list<list<bool>> */
    private array $fonction = [];

    public int $taille;

    public int $masque = 0;

    private function __construct(public readonly int $version)
    {
        $this->taille = $version * 4 + 17;
        $ligne = array_fill(0, $this->taille, false);
        $this->modules = array_fill(0, $this->taille, $ligne);
        $this->fonction = array_fill(0, $this->taille, $ligne);
    }

    /** Encode [texte] (octets UTF-8). Refus nommé (exception) au-delà de la version 10. */
    public static function encoder(string $texte): self
    {
        $octets = array_values(unpack('C*', $texte) ?: []);
        $version = null;
        foreach (self::BLOCS_M as $v => $_) {
            if (4 + self::bitsCompte($v) + 8 * count($octets) <= 8 * self::octetsDonnees($v)) {
                $version = $v;
                break;
            }
        }
        if ($version === null) {
            throw new \InvalidArgumentException('Texte trop long pour un code QR de version '.self::VERSION_MAX.' (niveau M) : '.count($octets).' octets.');
        }
        $q = new self($version);
        $q->dessinerFonctions();
        $q->placer(self::entrelacer($version, self::donnees($version, $octets)));
        // Le masque de plus faible pénalité.
        $meilleur = null;
        $penaliteMin = PHP_INT_MAX;
        for ($m = 0; $m < 8; $m++) {
            $q->appliquerMasque($m);
            $q->dessinerFormat($m);
            $p = $q->penalite();
            if ($p < $penaliteMin) {
                $penaliteMin = $p;
                $meilleur = $m;
            }
            $q->appliquerMasque($m); // le masque est une inversion : l'appliquer deux fois l'ôte
        }
        $q->masque = (int) $meilleur;
        $q->appliquerMasque($q->masque);
        $q->dessinerFormat($q->masque);

        return $q;
    }

    public static function bitsCompte(int $version): int
    {
        return $version <= 9 ? 8 : 16;
    }

    public static function octetsDonnees(int $version): int
    {
        $n = 0;
        foreach (self::BLOCS_M[$version][1] as [$nb, $donnees]) {
            $n += $nb * $donnees;
        }

        return $n;
    }

    /** Correction par bloc et blocs [[nombre, octets de données], ...] de la version (pour la relecture). */
    public static function blocs(int $version): array
    {
        return self::BLOCS_M[$version];
    }

    /** La carte des modules de FONCTION (motifs, format, version) d'une version : la relecture les saute. */
    public static function carteFonction(int $version): array
    {
        $q = new self($version);
        $q->dessinerFonctions();

        return $q->fonction;
    }

    /** Le SVG du symbole, zone calme de quatre modules, [module] pixels par module. Couleurs : `currentColor` sur fond blanc (lisible en thème sombre aussi). */
    public function svg(int $module = 4, string $titre = 'Code QR'): string
    {
        $bord = 4;
        $cote = ($this->taille + 2 * $bord) * $module;
        $chemin = '';
        for ($y = 0; $y < $this->taille; $y++) {
            for ($x = 0; $x < $this->taille; $x++) {
                if ($this->modules[$y][$x]) {
                    $chemin .= 'M'.($x + $bord).' '.($y + $bord).'h1v1h-1z';
                }
            }
        }
        $n = $this->taille + 2 * $bord;

        return '<svg xmlns="http://www.w3.org/2000/svg" role="img" aria-label="'.htmlspecialchars($titre, ENT_QUOTES).'" width="'.$cote.'" height="'.$cote.'" viewBox="0 0 '.$n.' '.$n.'" shape-rendering="crispEdges">'
            .'<title>'.htmlspecialchars($titre, ENT_QUOTES).'</title><rect width="'.$n.'" height="'.$n.'" fill="#ffffff"/><path d="'.$chemin.'" fill="#000000"/></svg>';
    }

    // --- données ----------------------------------------------------------------------------------------------------------------------

    /** @param list<int> $octets @return list<int> les octets de données (mode, compte, données, terminaison, bourrage) */
    private static function donnees(int $version, array $octets): array
    {
        $bits = [];
        $ajouter = function (int $valeur, int $n) use (&$bits): void {
            for ($i = $n - 1; $i >= 0; $i--) {
                $bits[] = ($valeur >> $i) & 1;
            }
        };
        $ajouter(0b0100, 4);
        $ajouter(count($octets), self::bitsCompte($version));
        foreach ($octets as $o) {
            $ajouter($o, 8);
        }
        $capacite = 8 * self::octetsDonnees($version);
        $ajouter(0, min(4, $capacite - count($bits)));
        $ajouter(0, (8 - count($bits) % 8) % 8);
        $sortie = [];
        foreach (array_chunk($bits, 8) as $b) {
            $sortie[] = (int) bindec(implode('', $b));
        }
        for ($pad = 0xEC; count($sortie) < self::octetsDonnees($version); $pad ^= 0xEC ^ 0x11) {
            $sortie[] = $pad;
        }

        return $sortie;
    }

    /** Découpe en blocs, ajoute la correction de Reed-Solomon de chacun, entrelace. @return list<int> */
    private static function entrelacer(int $version, array $donnees): array
    {
        [$ec, $groupes] = self::BLOCS_M[$version];
        $diviseur = self::diviseurRs($ec);
        $blocs = [];
        $k = 0;
        foreach ($groupes as [$nb, $longueur]) {
            for ($i = 0; $i < $nb; $i++) {
                $d = array_slice($donnees, $k, $longueur);
                $k += $longueur;
                $blocs[] = [$d, self::resteRs($d, $diviseur)];
            }
        }
        $sortie = [];
        $max = max(array_map(fn ($b) => count($b[0]), $blocs));
        for ($i = 0; $i < $max; $i++) {
            foreach ($blocs as [$d]) {
                if ($i < count($d)) {
                    $sortie[] = $d[$i];
                }
            }
        }
        for ($i = 0; $i < $ec; $i++) {
            foreach ($blocs as [, $c]) {
                $sortie[] = $c[$i];
            }
        }

        return $sortie;
    }

    /** Multiplication dans GF(2^8), polynôme 0x11D. */
    public static function mulGf(int $x, int $y): int
    {
        $z = 0;
        for ($i = 7; $i >= 0; $i--) {
            $z = ($z << 1) ^ (($z >> 7) * 0x11D);
            $z ^= (($y >> $i) & 1) * $x;
        }

        return $z & 0xFF;
    }

    /** Polynôme générateur de degré [degre] (coefficients sans le terme de tête). @return list<int> */
    private static function diviseurRs(int $degre): array
    {
        $r = array_fill(0, $degre, 0);
        $r[$degre - 1] = 1;
        $racine = 1;
        for ($i = 0; $i < $degre; $i++) {
            for ($j = 0; $j < $degre; $j++) {
                $r[$j] = self::mulGf($r[$j], $racine);
                if ($j + 1 < $degre) {
                    $r[$j] ^= $r[$j + 1];
                }
            }
            $racine = self::mulGf($racine, 0x02);
        }

        return $r;
    }

    /** @return list<int> */
    private static function resteRs(array $donnees, array $diviseur): array
    {
        $r = array_fill(0, count($diviseur), 0);
        foreach ($donnees as $b) {
            $facteur = $b ^ array_shift($r);
            $r[] = 0;
            foreach ($diviseur as $i => $c) {
                $r[$i] ^= self::mulGf($c, $facteur);
            }
        }

        return $r;
    }

    // --- dessin -----------------------------------------------------------------------------------------------------------------------

    private function poser(int $x, int $y, bool $sombre): void
    {
        $this->modules[$y][$x] = $sombre;
        $this->fonction[$y][$x] = true;
    }

    private function dessinerFonctions(): void
    {
        for ($i = 0; $i < $this->taille; $i++) {
            $this->poser(6, $i, $i % 2 === 0);
            $this->poser($i, 6, $i % 2 === 0);
        }
        foreach ([[3, 3], [$this->taille - 4, 3], [3, $this->taille - 4]] as [$cx, $cy]) {
            for ($dy = -4; $dy <= 4; $dy++) {
                for ($dx = -4; $dx <= 4; $dx++) {
                    $x = $cx + $dx;
                    $y = $cy + $dy;
                    if ($x >= 0 && $x < $this->taille && $y >= 0 && $y < $this->taille) {
                        $d = max(abs($dx), abs($dy));
                        $this->poser($x, $y, $d !== 2 && $d !== 4);
                    }
                }
            }
        }
        $pos = self::ALIGNEMENTS[$this->version];
        $n = count($pos);
        for ($i = 0; $i < $n; $i++) {
            for ($j = 0; $j < $n; $j++) {
                if (($i === 0 && $j === 0) || ($i === 0 && $j === $n - 1) || ($i === $n - 1 && $j === 0)) {
                    continue;
                }
                for ($dy = -2; $dy <= 2; $dy++) {
                    for ($dx = -2; $dx <= 2; $dx++) {
                        $this->poser($pos[$i] + $dx, $pos[$j] + $dy, max(abs($dx), abs($dy)) !== 1);
                    }
                }
            }
        }
        $this->dessinerFormat(0); // réserve les modules de format (réécrits après le choix du masque)
        if ($this->version >= 7) {
            $r = $this->version;
            for ($i = 0; $i < 12; $i++) {
                $r = ($r << 1) ^ (($r >> 11) * 0x1F25);
            }
            $bits = ($this->version << 12) | $r;
            for ($i = 0; $i < 18; $i++) {
                $b = (($bits >> $i) & 1) === 1;
                $a = $this->taille - 11 + $i % 3;
                $c = intdiv($i, 3);
                $this->poser($a, $c, $b);
                $this->poser($c, $a, $b);
            }
        }
    }

    /** Les 15 bits de format (niveau, masque, BCH, XOR 0x5412). */
    public static function bitsFormat(int $niveau, int $masque): int
    {
        $d = ($niveau << 3) | $masque;
        $r = $d;
        for ($i = 0; $i < 10; $i++) {
            $r = ($r << 1) ^ (($r >> 9) * 0x537);
        }

        return (($d << 10) | $r) ^ 0x5412;
    }

    private function dessinerFormat(int $masque): void
    {
        $bits = self::bitsFormat(self::NIVEAU_M, $masque);
        $b = fn (int $i) => (($bits >> $i) & 1) === 1;
        for ($i = 0; $i <= 5; $i++) {
            $this->poser(8, $i, $b($i));
        }
        $this->poser(8, 7, $b(6));
        $this->poser(8, 8, $b(7));
        $this->poser(7, 8, $b(8));
        for ($i = 9; $i < 15; $i++) {
            $this->poser(14 - $i, 8, $b($i));
        }
        for ($i = 0; $i < 8; $i++) {
            $this->poser($this->taille - 1 - $i, 8, $b($i));
        }
        for ($i = 8; $i < 15; $i++) {
            $this->poser(8, $this->taille - 15 + $i, $b($i));
        }
        $this->poser(8, $this->taille - 8, true); // le module sombre
    }

    /** Place les octets en zigzag, de droite à gauche, par paires de colonnes. */
    private function placer(array $octets): void
    {
        $i = 0;
        $total = count($octets) * 8;
        for ($droite = $this->taille - 1; $droite >= 1; $droite -= 2) {
            if ($droite === 6) {
                $droite = 5;
            }
            for ($v = 0; $v < $this->taille; $v++) {
                for ($j = 0; $j < 2; $j++) {
                    $x = $droite - $j;
                    $montant = (($droite + 1) & 2) === 0;
                    $y = $montant ? $this->taille - 1 - $v : $v;
                    if (! $this->fonction[$y][$x] && $i < $total) {
                        $this->modules[$y][$x] = (($octets[$i >> 3] >> (7 - ($i & 7))) & 1) === 1;
                        $i++;
                    }
                }
            }
        }
    }

    public static function conditionMasque(int $m, int $x, int $y): bool
    {
        return match ($m) {
            0 => ($x + $y) % 2 === 0,
            1 => $y % 2 === 0,
            2 => $x % 3 === 0,
            3 => ($x + $y) % 3 === 0,
            4 => (intdiv($x, 3) + intdiv($y, 2)) % 2 === 0,
            5 => ($x * $y) % 2 + ($x * $y) % 3 === 0,
            6 => (($x * $y) % 2 + ($x * $y) % 3) % 2 === 0,
            default => ((($x + $y) % 2) + ($x * $y) % 3) % 2 === 0,
        };
    }

    private function appliquerMasque(int $m): void
    {
        for ($y = 0; $y < $this->taille; $y++) {
            for ($x = 0; $x < $this->taille; $x++) {
                if (! $this->fonction[$y][$x] && self::conditionMasque($m, $x, $y)) {
                    $this->modules[$y][$x] = ! $this->modules[$y][$x];
                }
            }
        }
    }

    /** Les quatre pénalités de la norme (suites, blocs 2x2, motifs de type viseur, proportion de sombre). */
    private function penalite(): int
    {
        $n = $this->taille;
        $p = 0;
        $lignes = [];
        for ($y = 0; $y < $n; $y++) {
            $lignes[] = $this->modules[$y];
        }
        for ($x = 0; $x < $n; $x++) {
            $lignes[] = array_column($this->modules, $x);
        }
        foreach ($lignes as $l) {
            $suite = 1;
            for ($i = 1; $i <= $n; $i++) {
                if ($i < $n && $l[$i] === $l[$i - 1]) {
                    $suite++;
                } else {
                    if ($suite >= 5) {
                        $p += 3 + $suite - 5;
                    }
                    $suite = 1;
                }
            }
            $texte = implode('', array_map(fn ($b) => $b ? '1' : '0', $l));
            $p += 40 * (substr_count($texte, '10111010000') + substr_count($texte, '00001011101'));
        }
        $sombres = 0;
        for ($y = 0; $y < $n; $y++) {
            for ($x = 0; $x < $n; $x++) {
                $sombres += $this->modules[$y][$x] ? 1 : 0;
                if ($x + 1 < $n && $y + 1 < $n) {
                    $c = $this->modules[$y][$x];
                    if ($c === $this->modules[$y][$x + 1] && $c === $this->modules[$y + 1][$x] && $c === $this->modules[$y + 1][$x + 1]) {
                        $p += 3;
                    }
                }
            }
        }
        $p += 10 * intdiv(abs(intdiv(100 * $sombres, $n * $n) - 50), 5);

        return $p;
    }
}
