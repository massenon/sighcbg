<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * ADR-0010 (postes fileuls par le relais) : la mère ANNONCE jusqu'à quel rang une boîte d'appareil a été relevée et appliquée (sens `vers_mere` : par elle ; sens `vers_mobile` : par
 * l'appareil, qui le lui a dit). Le nettoyage planifié ne retire que ce qui est accusé ET plus vieux que la rétention ; il garde le PLANCHER (dernier rang retiré) pour qu'un lecteur ne
 * confonde jamais nettoyage et trou. Aucun contenu : un appareil, un sens, deux rangs.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('relais_accuses', function (Blueprint $t) {
            $t->string('appareil', 64);
            $t->string('dir', 16);
            $t->unsignedBigInteger('n')->default(0);
            $t->unsignedBigInteger('plancher_n')->default(0);
            $t->unsignedBigInteger('maj')->default(0);
            $t->primary(['appareil', 'dir']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('relais_accuses');
    }
};
