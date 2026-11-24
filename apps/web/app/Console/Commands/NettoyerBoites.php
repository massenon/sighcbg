<?php

namespace App\Console\Commands;

use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;

/**
 * ADR-0010 (postes fileuls par le relais) : NETTOIE les boîtes d'appareil (`vers_mere`, `vers_mobile`) de ce que la mère a ACCUSÉ (route `/mere/accuse`) et qui est plus vieux que la
 * rétention (`relais.retention_boites_jours`). Simulation par défaut (`--oui` pour appliquer). Planifiée chaque nuit par le cron `schedule:run` de cPanel (aucun démon, aucun SSH).
 *
 * Ce que cette commande ne touche JAMAIS : le journal chiffré de la mère (`journal`, il sert à la restaurer), les journaux pair, les copies, une enveloppe non accusée. Le PLANCHER
 * (dernier rang retiré) est noté pour qu'un lecteur ne confonde jamais nettoyage et trou. Aucun contenu n'est lu.
 */
class NettoyerBoites extends Command
{
    protected $signature = 'relais:nettoyer {--jours= : rétention (défaut : config relais.retention_boites_jours)} {--oui : appliquer (sinon simulation)}';

    protected $description = 'Retire des boîtes d\'appareil les enveloppes accusées par la mère et plus vieilles que la rétention (jamais le journal de la mère)';

    public function handle(): int
    {
        $jours = (int) ($this->option('jours') ?? config('relais.retention_boites_jours'));
        if ($jours < 0) {
            $this->error('La rétention ne peut pas être négative.');

            return self::FAILURE;
        }
        $limite = (int) (microtime(true) * 1000) - $jours * 86400 * 1000;
        $total = 0;
        foreach (DB::table('relais_accuses')->whereIn('dir', ['vers_mere', 'vers_mobile'])->get() as $a) {
            $q = DB::table('relais_enveloppes')->where('appareil', $a->appareil)->where('dir', $a->dir)->where('n', '<=', (int) $a->n)->where('recu', '<', $limite);
            $n = (clone $q)->count();
            if ($n === 0) {
                continue;
            }
            $plancher = (int) (clone $q)->max('n');
            $total += $n;
            if ($this->option('oui')) {
                DB::transaction(function () use ($q, $a, $plancher) {
                    $q->delete();
                    DB::table('relais_accuses')->where('appareil', $a->appareil)->where('dir', $a->dir)->update(['plancher_n' => max((int) $a->plancher_n, $plancher)]);
                });
            }
        }
        // Demande d'accès par le relais (24/11/2026) : une demande ÉCHUE (ou close : son échéance a été repoussée d'une validité pour que le poste lise la décision) depuis plus que la
        // rétention n'est plus que du transport périmé ; elle est retirée (enveloppes chiffrées, identifiants opaques, dates). La mère garde sa propre trace de la demande.
        $acces = DB::table('relais_demandes_acces')->where('expire_le', '<', $limite);
        $nAcces = (clone $acces)->count();
        if (! $this->option('oui')) {
            $this->info("Simulation : $total enveloppe(s) accusée(s) de plus de $jours jour(s) seraient retirées, et $nAcces demande(s) d'accès échue(s). Relancer avec --oui.");

            return self::SUCCESS;
        }
        if ($nAcces > 0) {
            $acces->delete();
        }
        DB::table('relais_audit')->insert(['quand' => (int) (microtime(true) * 1000), 'acteur' => 'console', 'action' => 'boites_nettoyees', 'detail' => "$total enveloppe(s) accusée(s) de plus de $jours jour(s), $nAcces demande(s) d'accès échue(s)"]);
        $this->info("$total enveloppe(s) retirée(s), $nAcces demande(s) d'accès échue(s) retirée(s).");

        return self::SUCCESS;
    }
}
