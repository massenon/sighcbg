<?php

namespace Tests\Feature;

use App\Livewire\Panneau\Boites;
use App\Livewire\Panneau\Codes;
use App\Livewire\Panneau\Synchronisation;
use App\Livewire\Panneau\Tableau;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Livewire\Livewire;
use Tests\TestCase;

/**
 * Lot I (ADR-0010 ; Direction du 24/11/2026) : pages Boîtes, Synchronisation, Codes et Tableau étendues aux POSTES FILEULS et à la mère : réception, envoi, renvoi, échecs nommés,
 * retard, dernier échange, file ; codes lus et coupés (jamais créés). Métadonnées seulement : aucun contenu, aucun utilisateur, aucun rôle.
 */
class PanneauFileulsRelaisTest extends TestCase
{
    use RefreshDatabase;

    private const SECRET = 'secret-mere-test';

    private const CONTENU = 'Q09OVEVOVS1PUEFRVUUtTkUtUEFTLUFGRklDSEVS';

    protected function setUp(): void
    {
        parent::setUp();
        config(['relais.secret_mere' => self::SECRET, 'relais.banc' => false, 'relais.debit_appareil_par_minute' => 1000]);
        $this->actingAs(User::create(['name' => 'DG', 'email' => 'dg@exemple.bj', 'password' => 'mot-de-passe-long']));
    }

    private function mere(): array
    {
        return ['x-mere' => self::SECRET];
    }

    private function appairer(string $uuid, string $profil): array
    {
        $code = 'CODE-'.$uuid;
        $this->postJson('/mere/code', ['hash' => hash('sha256', $code), 'profil' => $profil, 'expire_le' => (int) (microtime(true) * 1000) + 900000], $this->mere())->assertOk();
        $r = $this->postJson('/appairage', ['code' => $code, 'uuid' => $uuid])->assertOk();

        return ['Authorization' => 'Bearer '.$r->json('jeton')];
    }

    private function env(string $id, string $appareil, string $dir, int $n, ?string $ct = null): array
    {
        return ['enveloppe' => ['id' => $id, 'appareil' => $appareil, 'dir' => $dir, 'n' => $n, 'nonce' => 'bm9uY2U=', 'ct' => $ct ?? self::CONTENU]];
    }

    /** Un poste fileul et un téléphone : la mère publie trois enveloppes au poste, il en relève une ; il dépose deux fois la même (renvoi), puis une de trop (boîte pleine). */
    private function scene(): void
    {
        config(['relais.quota_boite_octets' => 150]);
        $p = $this->appairer('poste-accueil-0001', 'poste');
        $this->appairer('tel-soins-0001', 'soignant');
        foreach ([1, 2, 3] as $n) {
            $this->postJson('/depot', $this->env("m-$n", 'poste-accueil-0001', 'vers_mobile', $n), $this->mere())->assertOk();
        }
        $this->getJson('/releve?dir=vers_mobile&appareil=poste-accueil-0001&depuis_n=0&limite=1', $p)->assertOk();
        $this->postJson('/depot', $this->env('f-1', 'poste-accueil-0001', 'vers_mere', 1), $p)->assertOk();
        $this->postJson('/depot', $this->env('f-1', 'poste-accueil-0001', 'vers_mere', 1), $p)->assertOk()->assertJson(['rejeu' => true]);
        $this->postJson('/depot', $this->env('f-2', 'poste-accueil-0001', 'vers_mere', 2, str_repeat('A', 120)), $p)->assertStatus(413)->assertJson(['code' => 'quota_depasse']);
        $this->postJson('/depot', $this->env('j-1', 'mere', 'journal', 1), $this->mere())->assertOk();
    }

    public function test_relais_boites_par_appareil_rangs_attente_renvois_et_echecs_nommes_sans_contenu(): void
    {
        $this->scene();
        $c = Livewire::test(Boites::class)->assertOk()
            ->assertSee('Poste fileul')->assertSee('Téléphone')->assertSee('publié par la mère')->assertSee('Accusé par la mère')->assertSee('Plancher')
            ->assertSee('Boîte pleine : 1')->assertSee('Renvois (7 j)')->assertSee('Journal chiffré de la mère')
            ->assertDontSee(self::CONTENU);
        $ligne = collect(\App\Relais\Synchro\Boites::parAppareil())->firstWhere('uuid', 'poste-accueil-0001');
        $this->assertSame(3, $ligne['publie_n']);
        $this->assertSame(1, $ligne['releve_n']);
        $this->assertSame(2, $ligne['retard']);
        $this->assertSame(1, $ligne['renvois']);
        $this->assertSame(1, $ligne['echecs']['quota_depasse']);
        $this->assertSame(1, $ligne['retard_mere']);
        // Filtres : un type, puis « seulement en attention ».
        $c->set('type', 'mobile')->assertDontSee('poste-accueil')->assertSee('tel-soins');
        $c->set('type', 'tous')->set('attention', true)->assertSee('poste-accueil');
    }

    public function test_relais_boites_etat_vide(): void
    {
        Livewire::test(Boites::class)->assertSee('Aucune boîte : aucun appareil n’est encore appairé au relais.', false)->assertSee('la mère n’a encore rien publié', false);
    }

    public function test_relais_synchronisation_montre_postes_et_telephones_par_le_relais_et_le_journal_de_la_mere(): void
    {
        $this->scene();
        Livewire::test(Synchronisation::class)->assertOk()
            ->assertSee('Par le relais : postes fileuls et téléphones')->assertSee('poste-accueil')->assertSee('Retard (enveloppes non relevées)')
            ->assertSee('Journal chiffré au relais : rang 1', false)->assertSee('Boîte pleine : 1')->assertDontSee(self::CONTENU)
            ->set('nature', 'mobile')->assertDontSee('poste-accueil');
    }

    public function test_relais_codes_lus_filtres_et_coupes_jamais_crees(): void
    {
        $this->postJson('/mere/code', ['hash' => hash('sha256', 'CODE-POSTE'), 'profil' => 'poste', 'expire_le' => (int) (microtime(true) * 1000) + 900000], $this->mere())->assertOk();
        $this->postJson('/mere/code', ['hash' => hash('sha256', 'CODE-TEL'), 'profil' => 'reception'], $this->mere())->assertOk();
        $c = Livewire::test(Codes::class)->assertSee('Poste fileul')->assertSee('Réception de secours')->assertDontSee('CODE-POSTE');
        $c->set('type', 'poste')->assertDontSee('Réception de secours');
        $c->call('couper', hash('sha256', 'CODE-POSTE'))->assertSee('Code coupé');
        $this->assertDatabaseHas('relais_audit', ['action' => 'code_coupe']);
        $this->postJson('/appairage', ['code' => 'CODE-POSTE', 'uuid' => 'poste-x'])->assertStatus(403)->assertJson(['code' => 'code_coupe'])->assertJsonStructure(['geste']);
        $c->set('type', 'tous')->set('etat', 'coupe')->assertSee('Coupé')->assertDontSee('Réception de secours');
        // Aucune création de code au panneau : ni méthode, ni bouton.
        $this->assertFalse(method_exists(Codes::class, 'creer'));
        $this->assertFalse(method_exists(Codes::class, 'nouveau'));
        $this->assertStringNotContainsString('Créer', file_get_contents(resource_path('views/livewire/panneau/codes.blade.php')));
    }

    public function test_relais_tableau_compte_postes_telephones_retards_et_echecs_du_jour(): void
    {
        $this->scene();
        Livewire::test(Tableau::class)->assertOk()->assertSee('1 poste(s) fileul(s) relié(s), 1 téléphone(s)', false)->assertSee('Échecs de dépôt')->assertSee('1 renvoi(s)', false);
    }

    public function test_relais_opacite_aucune_colonne_utilisateur_ni_role_dans_les_tables_du_relais(): void
    {
        $tables = collect(DB::select("SELECT name FROM sqlite_master WHERE type='table' AND name LIKE 'relais_%'"))->pluck('name');
        $this->assertContains('relais_echecs_depot', $tables->all());
        foreach ($tables as $t) {
            foreach (Schema::getColumnListing($t) as $col) {
                $this->assertDoesNotMatchRegularExpression('/^(utilisateur.*|role|roles|nom|patient.*)$/', $col, "$t.$col");
            }
        }
    }
}
