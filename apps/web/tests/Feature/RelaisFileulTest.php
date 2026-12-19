<?php

namespace Tests\Feature;

use App\Livewire\Panneau\Appareils;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Livewire\Livewire;
use Tests\TestCase;

/**
 * ADR-0010 : les postes fileuls par le relais. Le relais reste OPAQUE : un poste est un appareil comme un téléphone (sa boîte `vers_mere`, sa boîte privée) ; ce que ce lot ajoute
 * est borné à des TAILLES et des RANGS (taille maximale, quota, accusé de la mère, nettoyage), jamais à un contenu.
 */
class RelaisFileulTest extends TestCase
{
    use RefreshDatabase;

    private const SECRET = 'secret-mere-test';

    protected function setUp(): void
    {
        parent::setUp();
        config(['relais.secret_mere' => self::SECRET, 'relais.banc' => false]);
    }

    private function mere(): array
    {
        return ['x-mere' => self::SECRET];
    }

    private function appairer(string $uuid): array
    {
        $code = 'CODE-'.$uuid;
        $this->postJson('/mere/code', ['hash' => hash('sha256', $code), 'profil' => 'poste'], $this->mere())->assertOk();
        $r = $this->postJson('/appairage', ['code' => $code, 'uuid' => $uuid])->assertOk();

        return ['Authorization' => 'Bearer '.$r->json('jeton')];
    }

    private function enveloppe(string $id, string $appareil, string $dir, int $n, string $ct = 'AAAA'): array
    {
        return ['enveloppe' => ['id' => $id, 'appareil' => $appareil, 'dir' => $dir, 'n' => $n, 'nonce' => 'bm9uY2U=', 'ct' => $ct]];
    }

    public function test_relais_un_poste_fileul_depose_et_releve_par_le_canal_des_telephones(): void
    {
        $f = $this->appairer('poste-1');
        $this->postJson('/depot', $this->enveloppe('f-poste-1-1', 'poste-1', 'vers_mere', 1), $f)->assertOk();
        // La mère relève la boîte du poste, dépose dans la sienne ; le poste ne lit que SA boîte.
        $this->getJson('/releve?dir=vers_mere&appareil=poste-1&depuis_n=0', $this->mere())->assertOk()->assertJsonPath('env.0.id', 'f-poste-1-1');
        $this->postJson('/depot', $this->enveloppe('m-poste-1-1', 'poste-1', 'vers_mobile', 1), $this->mere())->assertOk();
        $this->getJson('/releve?dir=vers_mobile&appareil=poste-1&depuis_n=0', $f)->assertOk()->assertJsonPath('env.0.id', 'm-poste-1-1')->assertJsonPath('plancher_n', 0);
        $autre = $this->appairer('poste-2');
        $this->getJson('/releve?dir=vers_mobile&appareil=poste-1&depuis_n=0', $autre)->assertStatus(403);
        $this->postJson('/depot', $this->enveloppe('f-x-1', 'poste-1', 'vers_mere', 2), $autre)->assertStatus(403);
    }

    public function test_relais_une_enveloppe_trop_grosse_ou_une_boite_pleine_est_refusee_en_le_nommant_et_rien_n_est_ecrit(): void
    {
        config(['relais.enveloppe_octets_max' => 16, 'relais.quota_boite_octets' => 20]);
        $f = $this->appairer('poste-q');
        $this->postJson('/depot', $this->enveloppe('gros', 'poste-q', 'vers_mere', 1, str_repeat('A', 17)), $f)
            ->assertStatus(413)->assertJson(['code' => 'enveloppe_trop_grosse'])->assertJsonStructure(['geste']);
        $this->postJson('/depot', $this->enveloppe('e1', 'poste-q', 'vers_mere', 1, str_repeat('A', 12)), $f)->assertOk();
        $this->postJson('/depot', $this->enveloppe('e2', 'poste-q', 'vers_mere', 2, str_repeat('A', 12)), $f)->assertStatus(413)->assertJson(['code' => 'quota_depasse']);
        $this->assertDatabaseMissing('relais_enveloppes', ['id' => 'e2']);
        // La mère accuse le rang 1 : la place se libère (la taille comptée est celle des enveloppes NON accusées).
        $this->postJson('/mere/accuse', ['appareil' => 'poste-q', 'dir' => 'vers_mere', 'n' => 1], $this->mere())->assertOk();
        $this->postJson('/depot', $this->enveloppe('e2', 'poste-q', 'vers_mere', 2, str_repeat('A', 12)), $f)->assertOk();
        // Le journal de la mère n'est jamais borné ici.
        $this->postJson('/depot', $this->enveloppe('journal-1', 'mere', 'journal', 1, str_repeat('A', 64)), $this->mere())->assertOk();
    }

    public function test_relais_l_accuse_est_reserve_a_la_mere_a_schema_ferme_et_ne_recule_jamais(): void
    {
        $f = $this->appairer('poste-a');
        $this->postJson('/mere/accuse', ['appareil' => 'poste-a', 'dir' => 'vers_mere', 'n' => 3], $f)->assertStatus(403);
        $this->postJson('/mere/accuse', ['appareil' => 'poste-a', 'dir' => 'journal', 'n' => 3], $this->mere())->assertStatus(422)->assertJson(['code' => 'accuse_invalide']);
        $this->postJson('/mere/accuse', ['appareil' => 'poste-a', 'dir' => 'vers_mere', 'n' => 3, 'nom' => 'Awa'], $this->mere())->assertStatus(422);
        $this->postJson('/mere/accuse', ['appareil' => 'poste-a', 'dir' => 'vers_mere', 'n' => 5], $this->mere())->assertOk();
        $this->postJson('/mere/accuse', ['appareil' => 'poste-a', 'dir' => 'vers_mere', 'n' => 2], $this->mere())->assertOk();
        $this->assertSame(5, (int) DB::table('relais_accuses')->where('appareil', 'poste-a')->value('n'));
    }

    public function test_relais_le_nettoyage_ne_retire_que_l_accuse_ancien_jamais_le_journal_et_note_le_plancher(): void
    {
        $f = $this->appairer('poste-n');
        for ($n = 1; $n <= 4; $n++) {
            $this->postJson('/depot', $this->enveloppe("f-n-$n", 'poste-n', 'vers_mere', $n), $f)->assertOk();
        }
        $this->postJson('/depot', $this->enveloppe('journal-1', 'mere', 'journal', 1), $this->mere())->assertOk();
        $vieux = (int) (microtime(true) * 1000) - 30 * 86400 * 1000;
        DB::table('relais_enveloppes')->update(['recu' => $vieux]);
        $this->postJson('/mere/accuse', ['appareil' => 'poste-n', 'dir' => 'vers_mere', 'n' => 2], $this->mere())->assertOk();
        $this->artisan('relais:nettoyer')->assertSuccessful(); // simulation : rien ne bouge
        $this->assertSame(4, DB::table('relais_enveloppes')->where('appareil', 'poste-n')->count());
        $this->artisan('relais:nettoyer', ['--oui' => true])->assertSuccessful();
        $this->assertSame([3, 4], DB::table('relais_enveloppes')->where('appareil', 'poste-n')->orderBy('n')->pluck('n')->map(fn ($n) => (int) $n)->all());
        $this->assertDatabaseHas('relais_enveloppes', ['id' => 'journal-1']);
        $this->getJson('/releve?dir=vers_mere&appareil=poste-n&depuis_n=0', $this->mere())->assertOk()->assertJsonPath('plancher_n', 2)->assertJsonPath('env.0.n', 3);
        $this->assertDatabaseHas('relais_audit', ['action' => 'boites_nettoyees']);
    }

    public function test_relais_le_panneau_montre_un_poste_fileul_ses_rangs_et_ses_octets_en_attente_sans_contenu(): void
    {
        $f = $this->appairer('poste-panneau');
        $this->postJson('/depot', $this->enveloppe('f-p-1', 'poste-panneau', 'vers_mere', 1, str_repeat('Q', 40)), $f)->assertOk();
        $this->postJson('/depot', $this->enveloppe('f-p-2', 'poste-panneau', 'vers_mere', 2, str_repeat('Q', 41)), $f)->assertOk();
        $this->postJson('/mere/accuse', ['appareil' => 'poste-panneau', 'dir' => 'vers_mere', 'n' => 1], $this->mere())->assertOk();
        Livewire::actingAs(User::factory()->create(['email' => 'admin@clinique.test']))->test(Appareils::class)
            ->assertSee('Poste fileul')->assertSee('Accusé par la mère')->assertSee('Octets en attente')->assertSee('41')
            ->assertDontSee('QQQQ')
            ->call('revoquer', 'poste-panneau')->assertSee('Appareil révoqué');
        $this->postJson('/depot', $this->enveloppe('f-p-3', 'poste-panneau', 'vers_mere', 3), $f)->assertStatus(401);
    }

    public function test_relais_un_poste_revoque_est_coupe(): void
    {
        $f = $this->appairer('poste-r');
        $this->postJson('/mere/revoquer', ['uuid' => 'poste-r'], $this->mere())->assertOk();
        $this->postJson('/depot', $this->enveloppe('f-r-1', 'poste-r', 'vers_mere', 1), $f)->assertStatus(401)->assertJson(['code' => 'appareil_revoque']);
        $this->getJson('/compteur', $f)->assertStatus(401);
    }
}
