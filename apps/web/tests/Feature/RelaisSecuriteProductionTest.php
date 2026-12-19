<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

/**
 * CONSIGNES DE SÉCURITÉ DU RELAIS EN PRODUCTION (Direction, 24/11/2026 ; ADR-0010 ; liste de contrôle : docs/guides/DEPLOIEMENT-CPANEL.md). Tout est réglable par le .env.
 */
class RelaisSecuriteProductionTest extends TestCase
{
    use RefreshDatabase;

    private const SECRET = 'secret-mere-test';

    protected function setUp(): void
    {
        parent::setUp();
        config(['relais.secret_mere' => self::SECRET, 'relais.banc' => false]);
    }

    public function test_relais_le_panneau_n_est_joignable_que_depuis_les_adresses_autorisees_et_le_refus_est_journalise(): void
    {
        config(['relais.panneau_adresses' => '10.0.0.0/8, 192.168.1.20']);
        $this->get('/panneau/connexion', ['REMOTE_ADDR' => '203.0.113.9'])->assertForbidden();
        $this->withServerVariables(['REMOTE_ADDR' => '203.0.113.9'])->get('/panneau/connexion')->assertForbidden();
        $this->assertDatabaseHas('relais_audit', ['action' => 'panneau_adresse_refusee', 'acteur' => 'adresse:203.0.113.9']);
        $this->withServerVariables(['REMOTE_ADDR' => '10.4.5.6'])->get('/panneau/connexion')->assertOk();
        $this->withServerVariables(['REMOTE_ADDR' => '192.168.1.20'])->get('/panneau/connexion')->assertOk();
    }

    public function test_relais_les_routes_des_appareils_ne_sont_pas_soumises_a_la_liste_du_panneau(): void
    {
        config(['relais.panneau_adresses' => '10.0.0.0/8']);
        $code = 'CODE-IP';
        $this->withServerVariables(['REMOTE_ADDR' => '203.0.113.9'])->postJson('/mere/code', ['hash' => hash('sha256', $code)], ['x-mere' => self::SECRET])->assertOk();
        $this->withServerVariables(['REMOTE_ADDR' => '203.0.113.9'])->postJson('/appairage', ['code' => $code, 'uuid' => 'poste-ip'])->assertOk();
    }

    public function test_relais_https_obligatoire_redirige_les_pages_refuse_l_api_en_http_et_pose_hsts_en_https(): void
    {
        config(['relais.https_obligatoire' => true, 'relais.hsts_secondes' => 600]);
        $this->get('http://localhost/panneau/connexion')->assertRedirect('https://localhost/panneau/connexion');
        $this->postJson('http://localhost/depot', [])->assertStatus(403)->assertJson(['code' => 'https_requis'])->assertJsonStructure(['geste']);
        $this->get('https://localhost/panneau/connexion')->assertOk()->assertHeader('Strict-Transport-Security', 'max-age=600; includeSubDomains');
    }

    public function test_relais_les_entetes_de_securite_sont_poses_et_reglables(): void
    {
        config(['relais.referrer_policy' => 'no-referrer']);
        $r = $this->get('/panneau/connexion')->assertOk();
        $r->assertHeader('X-Frame-Options', 'DENY')->assertHeader('X-Content-Type-Options', 'nosniff')->assertHeader('Referrer-Policy', 'no-referrer');
        $csp = (string) $r->headers->get('Content-Security-Policy');
        $this->assertStringContainsString("frame-ancestors 'none'", $csp);
        $this->assertStringNotContainsString('http', $csp, 'aucune ressource externe');
    }

    public function test_relais_les_tentatives_d_appairage_sont_limitees_et_le_blocage_est_journalise(): void
    {
        config(['relais.debit_appairage_par_minute' => 3]);
        for ($i = 0; $i < 3; $i++) {
            $this->postJson('/appairage', ['code' => 'FAUX-'.$i, 'uuid' => 'x'])->assertStatus(403);
        }
        $this->postJson('/appairage', ['code' => 'FAUX-4', 'uuid' => 'x'])->assertStatus(429)->assertJson(['code' => 'trop_de_tentatives']);
        $this->assertDatabaseHas('relais_audit', ['action' => 'tentatives_bloquees', 'detail' => 'code d\'appairage']);
    }

    public function test_relais_les_depots_d_un_appareil_sont_limites_mais_jamais_ceux_de_la_mere(): void
    {
        config(['relais.debit_appareil_par_minute' => 2]);
        for ($i = 0; $i < 4; $i++) {
            $this->getJson('/releve?dir=journal&appareil=mere&depuis_n=0', ['x-mere' => self::SECRET])->assertOk();
        }
        $this->getJson('/releve?dir=vers_mobile&appareil=a&depuis_n=0', ['Authorization' => 'Bearer a.b'])->assertStatus(401);
        $this->getJson('/releve?dir=vers_mobile&appareil=a&depuis_n=0', ['Authorization' => 'Bearer a.b'])->assertStatus(401);
        $this->getJson('/releve?dir=vers_mobile&appareil=a&depuis_n=0', ['Authorization' => 'Bearer a.b'])->assertStatus(429);
    }

    public function test_relais_la_connexion_au_panneau_est_limitee_et_journalisee(): void
    {
        config(['relais.debit_connexion_par_minute' => 2]);
        for ($i = 0; $i < 2; $i++) {
            $this->post('/panneau/connexion', ['email' => 'x@y.z', 'password' => 'faux']);
        }
        $this->post('/panneau/connexion', ['email' => 'x@y.z', 'password' => 'faux'])->assertStatus(429);
        $this->assertDatabaseHas('relais_audit', ['action' => 'tentatives_bloquees', 'detail' => 'connexion au panneau']);
    }

    public function test_relais_le_journal_d_acces_du_panneau_dit_qui_quand_d_ou_et_quoi_sans_contenu(): void
    {
        $u = User::factory()->create(['email' => 'admin@clinique.test']);
        $this->actingAs($u)->get('/panneau/appareils');
        $ligne = DB::table('relais_audit')->where('action', 'panneau_acces')->first();
        $this->assertNotNull($ligne);
        $this->assertSame('admin@clinique.test', $ligne->acteur);
        $this->assertStringContainsString('GET panneau/appareils depuis', $ligne->detail);
    }
}
