<?php

namespace App\Console\Commands;

use App\Models\User;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;

/**
 * SECOURS DE LA DOUBLE AUTHENTIFICATION (consigne (e) du 24/11/2026) : un administrateur qui a perdu son téléphone ET ses codes de secours ne peut plus ouvrir le panneau.
 * Sans SSH, le secours passe par un FICHIER déposé avec le gestionnaire de fichiers de cPanel (`relais.totp_fichier_secours`, par défaut `storage/app/totp-reinitialiser.txt`),
 * contenant le courriel du compte (un par ligne). La tâche planifiée (`schedule:run`, chaque minute) lance `relais:totp-reinitialiser --fichier` : elle désactive la double
 * authentification de chaque compte nommé, EFFACE le fichier, journalise (`totp_reinitialise`, acteur « fichier de secours »). Le mot de passe reste exigé ; si la double authentification est
 * obligatoire, le compte la réactive à sa connexion suivante. Un courriel inconnu est journalisé et ignoré. Le fichier n'est jamais lu depuis le web (hors de `public/`).
 */
class ReinitialiserDoubleAuth extends Command
{
    protected $signature = 'relais:totp-reinitialiser {courriel? : compte à réinitialiser} {--fichier : lire les comptes dans le fichier de secours} {--oui : appliquer (sinon simulation)}';

    protected $description = 'Désactive la double authentification d\'un compte du panneau (secours : téléphone et codes de secours perdus)';

    public function handle(): int
    {
        $courriels = [];
        $fichier = (string) config('relais.totp_fichier_secours');
        if ($this->option('fichier')) {
            if (! is_file($fichier)) {
                return self::SUCCESS; // rien à faire : la tâche planifiée passe chaque minute
            }
            $courriels = array_values(array_filter(array_map(fn ($l) => mb_strtolower(trim($l)), file($fichier) ?: []), fn ($l) => $l !== '' && ! str_starts_with($l, '#')));
        } elseif ($this->argument('courriel')) {
            $courriels = [mb_strtolower((string) $this->argument('courriel'))];
        } else {
            $this->error('Nommer un courriel, ou --fichier.');

            return self::FAILURE;
        }
        $appliquer = $this->option('oui') || $this->option('fichier');
        foreach ($courriels as $c) {
            $u = User::where('email', $c)->first();
            if (! $u) {
                DB::table('relais_audit')->insert(['quand' => (int) (microtime(true) * 1000), 'acteur' => 'cron', 'action' => 'totp_reinitialisation_inconnue', 'detail' => mb_substr($c, 0, 120)]);
                $this->warn("Compte inconnu : $c");

                continue;
            }
            if (! $appliquer) {
                $this->line("Simulation : la double authentification de $c serait désactivée (--oui pour appliquer).");

                continue;
            }
            $u->totp_secret = null;
            $u->totp_actif = false;
            $u->totp_secours = null;
            $u->totp_dernier_pas = null;
            $u->totp_active_le = null;
            $u->save();
            DB::table('relais_audit')->insert(['quand' => (int) (microtime(true) * 1000), 'acteur' => $this->option('fichier') ? 'fichier de secours' : 'commande', 'action' => 'totp_reinitialise', 'detail' => $u->email]);
            $this->info("Double authentification désactivée : $c");
        }
        if ($this->option('fichier')) {
            @unlink($fichier);
        }

        return self::SUCCESS;
    }
}
