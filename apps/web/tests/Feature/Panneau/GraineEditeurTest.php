<?php

namespace Tests\Feature\Panneau;

use App\Models\User;
use App\Relais\GraineEditeur;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/*
| Coordonnées de l'éditeur et de la maîtrise d'œuvre au pied du panneau (décision de la Direction du 25/11/2026) : lues de la graine du paquet de déploiement,
| jamais écrites dans le code. Graine FICTIVE uniquement (le dépôt est public).
*/
class GraineEditeurTest extends TestCase
{
    use RefreshDatabase;

    private string $fichier;

    protected function setUp(): void
    {
        parent::setUp();
        $this->fichier = sys_get_temp_dir().'/graine-editeur-'.uniqid().'.json';
        config(['identite.graine_editeur' => $this->fichier]);
    }

    protected function tearDown(): void
    {
        @unlink($this->fichier);
        parent::tearDown();
    }

    private function poserGraineFictive(): void
    {
        file_put_contents($this->fichier, json_encode([
            'editeur' => ['titre' => 'ÉDITEUR', 'nom' => 'Éditeur FICTIF', 'fonction' => 'Fonction fictive', 'telephones' => ['+000 00 00 00 00'], 'courriels' => ['fictif@exemple.invalid']],
            'editeurAdditionnel' => ['titre' => 'ÉDITEUR (avec)', 'nom' => 'Second FICTIF'],
            'maitriseOeuvre' => ['titre' => 'MAÎTRISE D’ŒUVRE', 'nom' => 'Structure FICTIVE', 'description' => 'Description fictive', 'projet' => 'Projet fictif'],
        ], JSON_UNESCAPED_UNICODE));
    }

    private function admin(): User
    {
        return User::factory()->create(['email' => 'admin@clinique.test']);
    }

    public function test_sans_graine_rien_ne_s_affiche(): void
    {
        $this->assertNull(GraineEditeur::lire());
        $this->actingAs($this->admin())->get(route('panneau.tableau'))->assertOk()
            ->assertDontSee('editeur-pied', false)->assertDontSee('Éditeur et maîtrise d’œuvre');
    }

    public function test_une_graine_illisible_ou_vide_n_affiche_rien(): void
    {
        file_put_contents($this->fichier, '{pas du json');
        $this->assertNull(GraineEditeur::lire());
        file_put_contents($this->fichier, json_encode(['editeur' => ['nom' => '  ']]));
        $this->assertNull(GraineEditeur::lire());
    }

    public function test_la_graine_s_affiche_au_pied_du_panneau(): void
    {
        $this->poserGraineFictive();
        $this->actingAs($this->admin())->get(route('panneau.tableau'))->assertOk()
            ->assertSee('Éditeur et maîtrise d’œuvre')
            ->assertSee('Éditeur FICTIF')->assertSee('Fonction fictive')->assertSee('+000 00 00 00 00')->assertSee('mailto:fictif@exemple.invalid', false)
            ->assertSee('Second FICTIF')
            ->assertSee('Structure FICTIVE')->assertSee('Description fictive')->assertSee('Projet fictif');
    }

    public function test_les_titres_manquants_prennent_leur_libelle_generique(): void
    {
        file_put_contents($this->fichier, json_encode(['maitriseOeuvre' => ['nom' => 'Structure FICTIVE']]));
        $g = GraineEditeur::lire();
        $this->assertNull($g['editeur']);
        $this->assertSame('MAÎTRISE D’ŒUVRE', $g['maitriseOeuvre']['titre']);
    }

    public function test_le_chemin_par_defaut_est_hors_du_depot_versionne(): void
    {
        config(['identite.graine_editeur' => null]);
        $this->assertSame(storage_path('app/editeur.json'), (string) (require config_path('identite.php'))['graine_editeur']);
        $ignore = (string) file_get_contents(base_path('storage/app/.gitignore'));
        $this->assertStringContainsString('*', $ignore, 'storage/app est ignoré par git : la graine n’y est jamais versionnée');
    }
}
