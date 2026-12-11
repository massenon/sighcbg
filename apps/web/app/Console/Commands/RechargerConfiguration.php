<?php

namespace App\Console\Commands;

use Illuminate\Console\Command;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;

/**
 * SECOURS SANS SSH DU CACHE DE CONFIGURATION (09/12/2026). Si quelqu'un a lancé `config:cache` (ou `optimize`) sur le serveur, une modification du `.env` (par exemple
 * `RELAIS_PANNEAU_ADRESSES`) n'est plus lue tant que le cache existe. Sans SSH : déposer le fichier `storage/app/config-recharger.txt` (vide, par le gestionnaire de fichiers de
 * cPanel) ; la tâche planifiée `relais:config-recharger --fichier` (chaque minute) vide le cache de configuration, EFFACE le fichier et l'inscrit au journal (`config_rechargee`).
 * Sans `--fichier`, la commande vide le cache aussitôt. Le fichier n'est jamais lu depuis le web (hors de `public/`) ; son contenu est ignoré.
 */
class RechargerConfiguration extends Command
{
    protected $signature = 'relais:config-recharger {--fichier : n\'agir que si le fichier de secours existe}';

    protected $description = 'Vide le cache de configuration pour relire le .env (secours sans SSH : fichier storage/app/config-recharger.txt)';

    public function handle(): int
    {
        $fichier = (string) config('relais.config_recharger_fichier');
        if ($this->option('fichier') && ! is_file($fichier)) {
            return self::SUCCESS; // rien à faire : la tâche planifiée passe chaque minute
        }
        $enCache = app()->configurationIsCached();
        Artisan::call('config:clear');
        if ($this->option('fichier')) {
            @unlink($fichier);
        }
        DB::table('relais_audit')->insert([
            'quand' => (int) (microtime(true) * 1000), 'acteur' => $this->option('fichier') ? 'fichier de secours' : 'commande', 'action' => 'config_rechargee',
            'detail' => $enCache ? 'cache de configuration vidé' : 'aucun cache de configuration',
        ]);
        $this->info($enCache ? 'Cache de configuration vidé : le .env sera relu.' : 'Aucun cache de configuration : le .env est déjà lu à chaque requête.');

        return self::SUCCESS;
    }
}
