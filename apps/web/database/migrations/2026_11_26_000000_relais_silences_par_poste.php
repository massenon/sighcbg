<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * ALERTE DE SILENCE PAR POSTE (Direction, 24/11/2026 ; lot G du plan ADR-0010). Une ligne par épisode de silence d'un appareil (poste fileul, téléphone, mère) : ouverte par la
 * tâche planifiée (`relais:surveiller`) quand l'appareil ne donne plus signe au-delà du délai réglé pour son type, FERMÉE d'elle-même à son retour (`fin`). Aucun contenu :
 * un identifiant d'appareil, un type, des dates, le seuil appliqué. Les seuils sont des réglages DATÉS (`relais_meta`, clés `silence.<type>`), jamais une constante.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('relais_silences', function (Blueprint $t) {
            $t->id();
            $t->string('appareil', 64);
            $t->string('type', 16);
            $t->unsignedBigInteger('dernier_signe')->nullable();
            $t->unsignedInteger('seuil_min');
            $t->unsignedBigInteger('debut');
            $t->unsignedBigInteger('fin')->nullable();
            $t->index(['appareil', 'fin']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('relais_silences');
    }
};
