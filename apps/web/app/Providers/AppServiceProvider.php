<?php

namespace App\Providers;

use App\Http\Controllers\DemandeAccesController;
use App\Http\Middleware\ExigerDoubleAuthentification;
use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\Facades\Route;
use Illuminate\Support\ServiceProvider;
use Livewire\Livewire;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register any application services.
     */
    public function register(): void
    {
        //
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        // CONSIGNE DE SÉCURITÉ (d) (Direction, 24/11/2026 ; ADR-0010) : limitation des tentatives, BLOCAGE TEMPORAIRE JOURNALISÉ (adresse ou appareil, jamais un contenu).
        // Les débits sont des réglages (`config/relais.php`, `.env`), jamais des nombres écrits ici.
        $bloque = function (string $quoi) {
            return function (Request $r, array $entetes) use ($quoi) {
                DB::table('relais_audit')->insert([
                    'quand' => (int) (microtime(true) * 1000), 'acteur' => 'adresse:'.$r->ip(), 'action' => 'tentatives_bloquees', 'detail' => $quoi,
                ]);

                return response()->json(['code' => 'trop_de_tentatives', 'motif' => 'Trop de tentatives : accès bloqué temporairement.', 'geste' => 'Réessayer dans '.($entetes['Retry-After'] ?? 60).' s'], 429, $entetes);
            };
        };
        RateLimiter::for('panneau-connexion', fn (Request $r) => Limit::perMinute(max(1, (int) config('relais.debit_connexion_par_minute')))->by('cx|'.$r->ip())->response($bloque('connexion au panneau')));
        RateLimiter::for('relais-appairage', fn (Request $r) => Limit::perMinute(max(1, (int) config('relais.debit_appairage_par_minute')))->by('ap|'.$r->ip())->response($bloque('code d\'appairage')));
        // Demande d'accès par le relais : cadence par ADRESSE, la valeur est le réglage daté `mere.demandesAccesParMinute` publié par la mère avec sa clé ; avant toute
        // publication (canal fermé), celle des codes d'appairage.
        RateLimiter::for('relais-acces', function (Request $r) use ($bloque) {
            $publie = (int) (DemandeAccesController::publication()['reglages']['par_minute'] ?? 0);

            return Limit::perMinute(max(1, $publie > 0 ? $publie : (int) config('relais.debit_appairage_par_minute')))->by('acces|'.$r->ip())->response($bloque('demande d\'accès'));
        });
        RateLimiter::for('relais-appareil', function (Request $r) use ($bloque) {
            // La MÈRE (secret valide) n'est pas limitée ici : elle relève et publie pour toute la clinique. Un appareil l'est par son identifiant, sinon par son adresse.
            $secret = (string) config('relais.secret_mere');
            if ($secret !== '' && hash_equals($secret, (string) $r->header('x-mere'))) {
                return Limit::none();
            }
            $cle = preg_match('/^Bearer ([^.]+)\./', (string) $r->header('Authorization'), $m) ? 'app|'.$m[1] : 'ip|'.$r->ip();

            return Limit::perMinute(max(1, (int) config('relais.debit_appareil_par_minute')))->by($cle)->response($bloque('dépôts et relèves d\'un appareil'));
        });

        // (a) Le canal Livewire du panneau suit la même liste d'adresses que le panneau.
        // (e) Lot K : la double authentification s'applique aussi au canal, et elle est PERSISTANTE (rejouée avec la route de la page d'origine du composant).
        Livewire::setUpdateRoute(fn ($handle) => Route::post('/livewire/update', $handle)->middleware(['web', 'adresses-panneau', 'totp']));
        Livewire::addPersistentMiddleware([ExigerDoubleAuthentification::class]);
    }
}
