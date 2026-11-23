<?php

namespace App\Relais;

use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;

/**
 * Relecture et restauration d'un EXPORT de la base du relais (Direction de Baguidi, 23/11/2026, BG 12).
 *
 * Le relais reste OPAQUE : l'export contient des enveloppes déjà chiffrées de bout en bout, des codes hachés et de l'audit ; cette classe ne déchiffre rien et n'interprète aucune ligne. Elle ne
 * vérifie que la FORME : fichier gzip lisible jusqu'au bout, une ligne JSON par enregistrement, table connue (liste fermée de l'Exporteur), et compte les lignes par table. Aucune ligne n'est jamais
 * journalisée ni affichée.
 *
 * `restaurer` remet un export dans une base NEUVE (jamais dans la base en service) : le fichier cible ne doit pas exister, le schéma y est créé par les migrations, puis les lignes y sont insérées et
 * recomptées. Ce qui n'est pas égal au compte de l'export est une erreur nommée.
 */
class Relecture
{
    /** Le dernier export du dossier des exports (le plus récent par nom), ou null. */
    public static function dernier(): ?string
    {
        $fichiers = glob(Exporteur::dossier().'/relais-*.jsonl.gz') ?: [];
        sort($fichiers);

        return $fichiers === [] ? null : end($fichiers);
    }

    /** Un nom de fichier (du dossier des exports) ou un chemin ; sans argument, le dernier export. */
    public static function chemin(?string $arg): string
    {
        if ($arg === null || $arg === '') {
            $d = self::dernier();
            if ($d === null) {
                throw new ExportRefuse('EXPORT_ABSENT', 'aucun export n\'existe dans '.Exporteur::dossier(), 'Lancer « php artisan relais:exporter » puis recommencer.');
            }

            return $d;
        }
        foreach ([$arg, Exporteur::dossier().'/'.basename($arg)] as $c) {
            if (is_file($c)) {
                return $c;
            }
        }
        throw new ExportRefuse('EXPORT_ABSENT', 'le fichier d\'export est introuvable', 'Donner le nom d\'un fichier du dossier des exports, ou un chemin complet.');
    }

    /**
     * Relit l'export de bout en bout et compte les lignes par table. Refus nommés : EXPORT_ILLISIBLE (gzip tronqué ou illisible), EXPORT_LIGNE_ILLISIBLE, EXPORT_TABLE_INCONNUE.
     *
     * @return array{comptes: array<string,int>, lignes: int}
     */
    public static function lire(string $chemin): array
    {
        $h = @gzopen($chemin, 'rb');
        if ($h === false) {
            throw new ExportRefuse('EXPORT_ILLISIBLE', 'le fichier d\'export ne s\'ouvre pas', 'Refaire l\'export (« php artisan relais:exporter »).');
        }
        $comptes = array_fill_keys(Exporteur::TABLES, 0);
        $n = 0;
        try {
            while (! gzeof($h)) {
                $l = gzgets($h);
                if ($l === false) {
                    break;
                }
                if (trim($l) === '') {
                    continue;
                }
                $n++;
                $j = json_decode($l, true);
                if (! is_array($j) || ! isset($j['t']) || ! is_array($j['r'] ?? null)) {
                    throw new ExportRefuse('EXPORT_LIGNE_ILLISIBLE', "la ligne $n de l'export n'a pas la forme attendue", 'Refaire l\'export ; ne pas utiliser ce fichier.');
                }
                if (! array_key_exists($j['t'], $comptes)) {
                    throw new ExportRefuse('EXPORT_TABLE_INCONNUE', "la ligne $n de l'export porte une table inconnue du relais", 'Refaire l\'export avec la version courante du relais.');
                }
                $comptes[$j['t']]++;
            }
            if (! gzeof($h)) {
                throw new ExportRefuse('EXPORT_ILLISIBLE', 'l\'export s\'arrête avant sa fin (fichier tronqué)', 'Refaire l\'export (« php artisan relais:exporter »).');
            }
        } finally {
            gzclose($h);
        }

        return ['comptes' => $comptes, 'lignes' => $n];
    }

    /** Les comptes actuels de la base en service, pour la même liste de tables. */
    public static function comptesEnService(): array
    {
        $r = [];
        foreach (Exporteur::TABLES as $t) {
            $r[$t] = (int) DB::table($t)->count();
        }

        return $r;
    }

    /**
     * Remet l'export dans une base SQLITE NEUVE à [$cible]. Rend les comptes restaurés. Refus nommés : CIBLE_EXISTE, RESTAURATION_ECART (un compte restauré diffère du compte de l'export).
     *
     * @return array{comptes: array<string,int>, cible: string}
     */
    public static function restaurer(string $chemin, string $cible): array
    {
        $lu = self::lire($chemin);
        if (file_exists($cible)) {
            throw new ExportRefuse('CIBLE_EXISTE', 'la base de destination existe déjà : une restauration n\'écrit jamais sur une base existante', 'Choisir un chemin neuf (option --base).');
        }
        $dossier = dirname($cible);
        if (! is_dir($dossier)) {
            mkdir($dossier, 0770, true);
        }
        touch($cible);
        config(['database.connections.restauration' => ['driver' => 'sqlite', 'database' => $cible, 'prefix' => '', 'foreign_key_constraints' => false]]);
        DB::purge('restauration');
        try {
            Artisan::call('migrate', ['--database' => 'restauration', '--force' => true]);
            $conn = DB::connection('restauration');
            // Les migrations sèment quelques lignes (méta) : la base neuve prend EXACTEMENT le contenu de l'export, ni plus ni moins.
            foreach (Exporteur::TABLES as $t) {
                $conn->table($t)->delete();
            }
            $lot = [];
            $vider = function () use (&$lot, $conn) {
                foreach ($lot as $table => $lignes) {
                    foreach (array_chunk($lignes, 200) as $morceau) {
                        $conn->table($table)->insert($morceau);
                    }
                }
                $lot = [];
            };
            $h = gzopen($chemin, 'rb');
            $dans = 0;
            while (! gzeof($h)) {
                $l = gzgets($h);
                if ($l === false || trim($l) === '') {
                    continue;
                }
                $j = json_decode($l, true);
                $lot[$j['t']][] = $j['r'];
                if (++$dans % 1000 === 0) {
                    $vider();
                }
            }
            gzclose($h);
            $vider();
            $restaure = [];
            foreach (Exporteur::TABLES as $t) {
                $restaure[$t] = (int) $conn->table($t)->count();
            }
            if ($restaure !== $lu['comptes']) {
                throw new ExportRefuse('RESTAURATION_ECART', 'les comptes restaurés diffèrent de ceux de l\'export', 'Ne pas utiliser cette base : refaire l\'export puis la restauration.');
            }
        } finally {
            DB::purge('restauration');
        }

        return ['comptes' => $restaure, 'cible' => $cible];
    }
}
