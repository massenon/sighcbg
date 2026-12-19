<?php

namespace App\Console\Commands;

use App\Relais\ExportRefuse;
use App\Relais\Relecture;
use Illuminate\Console\Command;

/**
 * Relit un export de la base du relais (forme, comptes par table) et, avec `--restaurer`, le remet dans une base NEUVE (jamais la base en service). Le relais reste opaque : rien n'est déchiffré,
 * aucune ligne n'est affichée (BG 12, 23/11/2026).
 */
class RelireExport extends Command
{
    protected $signature = 'relais:relire-export {fichier? : nom (dossier des exports) ou chemin ; défaut : le dernier export} {--restaurer : remettre l\'export dans une base neuve} {--base= : chemin de la base SQLite neuve (défaut : storage/app/restauration/)}';

    protected $description = 'Relit un export du relais (comptes par table) ; --restaurer le remet dans une base neuve';

    public function handle(): int
    {
        try {
            $chemin = Relecture::chemin($this->argument('fichier'));
            $lu = Relecture::lire($chemin);
            $this->info(basename($chemin).' : '.$lu['lignes'].' ligne(s) relue(s), format conforme.');
            foreach ($lu['comptes'] as $t => $n) {
                $this->line("  $t : $n");
            }
            if (! $this->option('restaurer')) {
                return self::SUCCESS;
            }
            $cible = (string) ($this->option('base') ?: storage_path('app/restauration/relais-'.date('Ymd-His').'.sqlite'));
            $r = Relecture::restaurer($chemin, $cible);
            $this->info('Export restauré dans une base NEUVE : '.$r['cible'].' (comptes identiques à ceux de l\'export). La base en service n\'a pas été touchée.');
        } catch (ExportRefuse $e) {
            $this->error($e->texte());

            return self::FAILURE;
        }

        return self::SUCCESS;
    }
}
