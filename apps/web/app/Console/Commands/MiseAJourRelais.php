<?php

namespace App\Console\Commands;

use App\Relais\Exporteur;
use App\Relais\ExportRefuse;
use App\Relais\Format;
use App\Relais\Relecture;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;

/**
 * Mise à jour du relais (Direction de Baguidi, 23/11/2026, BG 12) : EXPORTE la base, RELIT l'export, et seulement alors MIGRE. Un export qui ne se relit pas, ou dont les comptes ne sont pas ceux de la
 * base, arrête tout AVANT la migration (code `EXPORT_NON_RELU`, `EXPORT_COMPTES_DIFFERENTS`). Simulation par défaut (`--oui` pour appliquer). Le relais reste opaque : rien n'est déchiffré.
 *
 * Le retour arrière est `relais:relire-export --restaurer` sur l'export fait ici (nom affiché).
 */
class MiseAJourRelais extends Command
{
    protected $signature = 'relais:mise-a-jour {--oui : appliquer (sinon simulation)}';

    protected $description = 'Exporte la base du relais, relit l\'export, puis migre (jamais l\'inverse)';

    public function handle(): int
    {
        if (! $this->option('oui')) {
            $this->info('Simulation : la commande exporterait la base (marquée « avant migration »), relirait l\'export (forme et comptes par table), puis lancerait les migrations. Relancer avec --oui.');

            return self::SUCCESS;
        }
        try {
            // Les comptes de la base sont pris AVANT l'export (l'export écrit lui-même une ligne d'audit après avoir relu les tables).
            $service = Relecture::comptesEnService();
            $e = Exporteur::exporter(true, 'console');
            $chemin = Exporteur::dossier().'/'.$e->fichier;
            try {
                $lu = Relecture::lire($chemin);
            } catch (ExportRefuse $x) {
                throw new ExportRefuse('EXPORT_NON_RELU', 'l\'export fait avant la migration ne se relit pas ('.$x->getMessage().')', 'Aucune migration n\'a été lancée. '.$x->geste);
            }
            if ($lu['comptes'] !== $service) {
                throw new ExportRefuse('EXPORT_COMPTES_DIFFERENTS', 'les comptes de l\'export relu ne sont pas ceux de la base', 'Aucune migration n\'a été lancée. Vérifier qu\'aucun échange n\'était en cours, puis relancer.');
            }
        } catch (ExportRefuse $x) {
            $this->error($x->texte());

            return self::FAILURE;
        }
        $this->info('Export fait et relu : '.$e->fichier.' ('.$lu['lignes'].' ligne(s)). Migration en cours.');
        Artisan::call('migrate', ['--force' => true]);
        $this->line(trim(Artisan::output()));
        DB::table('relais_audit')->insert(['quand' => Format::maintenant(), 'acteur' => 'console', 'action' => 'mise_a_jour', 'detail' => 'export relu avant migration : '.$e->fichier]);
        $this->info('Mise à jour faite. Retour arrière : php artisan relais:relire-export '.$e->fichier.' --restaurer --base=<fichier neuf>');

        return self::SUCCESS;
    }
}
