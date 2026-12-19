<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * LA DEMANDE D'ACCÈS PAR LE RELAIS (Direction, 24/11/2026 : « FAUT CRÉER CES ROUTES »). Un poste NON rattaché, qui ne joint jamais la mère en réseau local, dépose au relais une
 * enveloppe CHIFFRÉE pour la mère (X25519 + AES-256-GCM, clé publique du canal d'accès publiée par la mère) ; la mère la relève, y répond par une enveloppe chiffrée pour le poste.
 *
 * Ce que le relais garde : un identifiant de demande et un identifiant de poste OPAQUES, l'empreinte SHA-256 du jeton de suivi du poste (jamais un mot de passe : un jeton aléatoire
 * tiré par le poste pour cette seule demande), au plus UNE enveloppe de requête non relevée et UNE enveloppe de réponse, des rangs, des tailles et des dates, et la fin du cycle
 * (`finale` : la mère n'attend plus rien de ce poste, sans dire si c'est une approbation ou un refus). Jamais un nom, un identifiant de connexion, un rôle ni une empreinte de mot
 * de passe en clair. Les lignes sont du TRANSPORT (comme les enveloppes des boîtes) : `relais:nettoyer` les retire après la rétention.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('relais_demandes_acces', function (Blueprint $t) {
            $t->string('id', 64)->primary();
            $t->string('poste', 64)->index();
            $t->string('jeton_hash', 64);
            $t->text('requete')->nullable();
            $t->unsignedInteger('requete_n')->default(0);
            $t->unsignedInteger('releve_n')->default(0);
            $t->text('reponse')->nullable();
            $t->unsignedInteger('reponse_n')->default(0);
            $t->boolean('finale')->default(false);
            $t->unsignedInteger('octets')->default(0);
            $t->unsignedBigInteger('cree_le');
            $t->unsignedBigInteger('maj_le');
            $t->unsignedBigInteger('expire_le')->index();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('relais_demandes_acces');
    }
};
