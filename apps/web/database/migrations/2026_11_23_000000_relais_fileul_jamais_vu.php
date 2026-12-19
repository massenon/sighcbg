<?php

use App\Relais\Synchro\Reglages;
use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

/**
 * Décision U 11 du 23/11/2026 : l'alerte d'un fileul « jamais vu » (appairé, jamais contacté) se lève après UN jour. Le réglage est semé en base avec son défaut (rejouable : une valeur
 * déjà posée n'est jamais écrasée) ; l'alerte `fileul_jamais_vu` est lue par la surveillance.
 */
return new class extends Migration
{
    public function up(): void
    {
        Reglages::semer();
    }

    public function down(): void
    {
        DB::table('relais_meta')->where('k', Reglages::cle('fileul_jamais_vu_jours'))->delete();
    }
};
