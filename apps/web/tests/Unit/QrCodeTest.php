<?php

namespace Tests\Unit;

use App\Relais\QrCode;
use App\Relais\Totp;
use PHPUnit\Framework\TestCase;

/*
| LE CODE QR DE LA CLÉ TOTP (Direction, 24/11/2026), dessiné en PHP pur (App\Relais\QrCode). Cet essai RELIT chaque symbole comme le ferait un lecteur :
| motifs de viseur, information de format (BCH) lue aux DEUX emplacements, démasquage, lecture en zigzag, désentrelacement, syndromes de Reed-Solomon NULS
| (calculés ici avec des tables de logarithmes, indépendamment de l'encodeur), segment octet. Il doit retrouver exactement le texte d'origine ; un module
| retourné doit être détecté (mutation).
*/
class QrCodeTest extends TestCase
{
    /** @var array{0: list<int>, 1: list<int>} exp, log de GF(256), polynôme 0x11D */
    private static array $gf;

    private static function gf(): array
    {
        if (! isset(self::$gf)) {
            $exp = [];
            $log = array_fill(0, 256, 0);
            $x = 1;
            for ($i = 0; $i < 255; $i++) {
                $exp[$i] = $x;
                $log[$x] = $i;
                $x <<= 1;
                if ($x & 0x100) {
                    $x ^= 0x11D;
                }
            }
            self::$gf = [$exp, $log];
        }

        return self::$gf;
    }

    private static function mul(int $a, int $b): int
    {
        [$exp, $log] = self::gf();

        return ($a === 0 || $b === 0) ? 0 : $exp[($log[$a] + $log[$b]) % 255];
    }

    /** Relit un symbole (modules[y][x]) et rend le texte ; lève une exception sur toute incohérence. */
    private static function relire(array $m): string
    {
        $n = count($m);
        $version = intdiv($n - 17, 4);
        if ($version * 4 + 17 !== $n || $version < 1) {
            throw new \RuntimeException('taille de symbole invalide');
        }
        // Viseurs : centre 3x3 sombre, anneau clair, bord sombre.
        foreach ([[3, 3], [$n - 4, 3], [3, $n - 4]] as [$cx, $cy]) {
            for ($d = -3; $d <= 3; $d++) {
                foreach ([[$cx + $d, $cy - 3], [$cx + $d, $cy + 3], [$cx - 3, $cy + $d], [$cx + 3, $cy + $d]] as [$x, $y]) {
                    if (! $m[$y][$x]) {
                        throw new \RuntimeException('viseur abîmé');
                    }
                }
            }
            if (! $m[$cy][$cx] || $m[$cy - 2][$cx]) {
                throw new \RuntimeException('viseur abîmé');
            }
        }
        // Format, première copie puis seconde.
        $lire = function (array $positions) use ($m): int {
            $v = 0;
            foreach ($positions as $i => [$x, $y]) {
                $v |= ($m[$y][$x] ? 1 : 0) << $i;
            }

            return $v;
        };
        $p1 = [];
        for ($i = 0; $i <= 5; $i++) {
            $p1[$i] = [8, $i];
        }
        $p1[6] = [8, 7];
        $p1[7] = [8, 8];
        $p1[8] = [7, 8];
        for ($i = 9; $i < 15; $i++) {
            $p1[$i] = [14 - $i, 8];
        }
        $p2 = [];
        for ($i = 0; $i < 8; $i++) {
            $p2[$i] = [$n - 1 - $i, 8];
        }
        for ($i = 8; $i < 15; $i++) {
            $p2[$i] = [8, $n - 15 + $i];
        }
        $f1 = $lire($p1);
        $f2 = $lire($p2);
        if ($f1 !== $f2) {
            throw new \RuntimeException('les deux copies du format diffèrent');
        }
        $niveau = $masque = null;
        for ($l = 0; $l < 4; $l++) {
            for ($k = 0; $k < 8; $k++) {
                // BCH recalculé ici, indépendamment de l'encodeur.
                $d = ($l << 3) | $k;
                $r = $d << 10;
                for ($b = 14; $b >= 10; $b--) {
                    if (($r >> $b) & 1) {
                        $r ^= 0x537 << ($b - 10);
                    }
                }
                if (((($d << 10) | $r) ^ 0x5412) === $f1) {
                    [$niveau, $masque] = [$l, $k];
                }
            }
        }
        if ($niveau !== 0) {
            throw new \RuntimeException('format illisible ou niveau autre que M');
        }
        if (! $m[$n - 8][8]) {
            throw new \RuntimeException('module sombre absent');
        }
        // Lecture en zigzag des modules de données, démasqués.
        $fonction = QrCode::carteFonction($version);
        $bits = [];
        for ($droite = $n - 1; $droite >= 1; $droite -= 2) {
            if ($droite === 6) {
                $droite = 5;
            }
            for ($v = 0; $v < $n; $v++) {
                for ($j = 0; $j < 2; $j++) {
                    $x = $droite - $j;
                    $y = (($droite + 1) & 2) === 0 ? $n - 1 - $v : $v;
                    if (! $fonction[$y][$x]) {
                        $bits[] = ($m[$y][$x] xor QrCode::conditionMasque($masque, $x, $y)) ? 1 : 0;
                    }
                }
            }
        }
        [$ec, $groupes] = QrCode::blocs($version);
        $longueurs = [];
        foreach ($groupes as [$nb, $lg]) {
            for ($i = 0; $i < $nb; $i++) {
                $longueurs[] = $lg;
            }
        }
        $total = array_sum($longueurs) + $ec * count($longueurs);
        $mots = [];
        for ($i = 0; $i < $total; $i++) {
            $mots[] = (int) bindec(implode('', array_slice($bits, 8 * $i, 8)));
        }
        // Désentrelacement.
        $blocs = array_map(fn () => [], $longueurs);
        $k = 0;
        for ($i = 0; $i < max($longueurs); $i++) {
            foreach ($longueurs as $b => $lg) {
                if ($i < $lg) {
                    $blocs[$b][] = $mots[$k++];
                }
            }
        }
        for ($i = 0; $i < $ec; $i++) {
            foreach ($longueurs as $b => $_) {
                $blocs[$b][] = $mots[$k++];
            }
        }
        // Syndromes : le mot de code évalué en alpha^0 .. alpha^(ec-1) doit être nul.
        [$exp] = self::gf();
        $donnees = [];
        foreach ($blocs as $b => $c) {
            for ($j = 0; $j < $ec; $j++) {
                $s = 0;
                foreach ($c as $coef) {
                    $s = self::mul($s, $exp[$j]) ^ $coef;
                }
                if ($s !== 0) {
                    throw new \RuntimeException("syndrome non nul (bloc $b) : symbole altéré");
                }
            }
            array_push($donnees, ...array_slice($c, 0, $longueurs[$b]));
        }
        // Segment octet.
        $flux = implode('', array_map(fn ($o) => str_pad(decbin($o), 8, '0', STR_PAD_LEFT), $donnees));
        if (substr($flux, 0, 4) !== '0100') {
            throw new \RuntimeException('mode autre qu’octet');
        }
        $lc = $version <= 9 ? 8 : 16;
        $compte = (int) bindec(substr($flux, 4, $lc));
        $texte = '';
        for ($i = 0; $i < $compte; $i++) {
            $texte .= chr((int) bindec(substr($flux, 4 + $lc + 8 * $i, 8)));
        }

        return $texte;
    }

    public function test_relais_le_qr_du_lien_otpauth_se_relit_a_l_identique(): void
    {
        $lien = Totp::lien('Relais de la clinique', 'admin@exemple.bj', Totp::nouveauSecret());
        $this->assertStringStartsWith('otpauth://totp/', $lien);
        $q = QrCode::encoder($lien);
        $this->assertSame($lien, self::relire($q->modules));
        $this->assertGreaterThanOrEqual(5, $q->version);
    }

    public function test_relais_les_dix_versions_se_relisent_a_pleine_capacite(): void
    {
        $vus = [];
        // La capacité exacte de chaque version (octets, niveau M).
        foreach ([14, 26, 42, 62, 84, 106, 122, 152, 180, 213] as $longueur) {
            $texte = substr(str_repeat('otpauth://totp/Relais:dg%40exemple.bj?secret=JBSWY3DPEHPK3PXP&é', 10), 0, $longueur);
            $q = QrCode::encoder($texte);
            $this->assertSame($texte, self::relire($q->modules), "longueur $longueur, version {$q->version}");
            $vus[$q->version] = true;
        }
        $this->assertCount(10, $vus, 'les dix versions sont éprouvées');
    }

    public function test_relais_un_module_retourne_est_detecte(): void
    {
        $q = QrCode::encoder('otpauth://totp/x?secret=ABC');
        $fonction = QrCode::carteFonction($q->version);
        $m = $q->modules;
        // Le premier module de DONNÉES en bas à droite.
        $x = $q->taille - 1;
        $y = $q->taille - 1;
        $this->assertFalse($fonction[$y][$x]);
        $m[$y][$x] = ! $m[$y][$x];
        $this->expectException(\RuntimeException::class);
        self::relire($m);
    }

    public function test_relais_texte_trop_long_refuse_en_le_nommant(): void
    {
        $this->expectException(\InvalidArgumentException::class);
        $this->expectExceptionMessage('Texte trop long');
        QrCode::encoder(str_repeat('a', 214));
    }

    public function test_relais_le_svg_est_autonome_et_accessible(): void
    {
        $svg = QrCode::encoder('otpauth://totp/x?secret=ABC')->svg(4, 'Code QR de la clé');
        $this->assertStringStartsWith('<svg xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Code QR de la clé"', $svg);
        $this->assertStringNotContainsString('href', $svg, 'aucune ressource externe');
        $this->assertStringNotContainsString('<script', $svg);
    }
}
