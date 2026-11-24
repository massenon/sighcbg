<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Lot K (consigne (e) du 24/11/2026) : double authentification TOTP du panneau. Le secret est CHIFFRÉ par `APP_KEY` (cast `encrypted`), les codes de secours ne sont gardés que par
 * leur empreinte, le dernier pas accepté interdit le rejeu d'un code.
 *
 * Lot I : coupure d'urgence d'un code par le panneau (`relais_codes.coupe_le`).
 *
 * Lot I (panneau étendu aux postes fileuls et à la mère) : ÉCHECS DE DÉPÔT nommés, comptés par appareil, sens, code et jour. Aucun contenu : un identifiant d'appareil, un sens,
 * un code de refus (`quota_depasse`, `enveloppe_trop_grosse`, `rang_deja_pris`), un compteur, deux dates.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('users', function (Blueprint $t) {
            $t->text('totp_secret')->nullable();
            $t->boolean('totp_actif')->default(false);
            $t->text('totp_secours')->nullable();
            $t->unsignedBigInteger('totp_dernier_pas')->nullable();
            $t->unsignedBigInteger('totp_active_le')->nullable();
        });
        // Lot I : le relais LIT les codes (créés à la mère) et peut en COUPER un d'urgence (décision du 24/11/2026) : la date de coupure suffit, jamais de création ici.
        Schema::table('relais_codes', function (Blueprint $t) {
            $t->unsignedBigInteger('coupe_le')->nullable();
        });
        Schema::create('relais_echecs_depot', function (Blueprint $t) {
            $t->string('appareil', 64);
            $t->string('dir', 16);
            $t->string('code', 32);
            $t->string('jour', 10);
            $t->unsignedInteger('nombre')->default(0);
            $t->unsignedBigInteger('premier');
            $t->unsignedBigInteger('dernier');
            $t->primary(['appareil', 'dir', 'code', 'jour']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('relais_echecs_depot');
        Schema::table('relais_codes', function (Blueprint $t) {
            $t->dropColumn('coupe_le');
        });
        Schema::table('users', function (Blueprint $t) {
            $t->dropColumn(['totp_secret', 'totp_actif', 'totp_secours', 'totp_dernier_pas', 'totp_active_le']);
        });
    }
};
