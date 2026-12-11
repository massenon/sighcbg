<?php

namespace Tests\Feature;

use App\Http\Middleware\ProxiesDeConfiance;
use App\Http\Middleware\RestreindreAdressesPanneau;
use Illuminate\Console\Scheduling\Schedule;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * 09/12/2026 : le panneau répondait « 403 Adresse non autorisée » sans dire quelle adresse le relais voyait. Le refus se nomme désormais (code, motif, geste), montre au
 * visiteur SA PROPRE adresse (jamais la liste autorisée) ; IPv4 vue en IPv6, IPv6 et plages, proxies de confiance réglables (aucun par défaut, jamais tous) ; secours sans SSH
 * du cache de configuration.
 */
class PanneauAdresseRefuseeTest extends TestCase
{
    use RefreshDatabase;

    private const LISTE = '10.0.0.0/8, 192.168.1.20';

    public function test_le_refus_montre_l_adresse_du_visiteur_et_le_geste_jamais_la_liste(): void
    {
        config(['relais.panneau_adresses' => self::LISTE]);
        $r = $this->withServerVariables(['REMOTE_ADDR' => '203.0.113.9'])->get('/panneau/connexion')->assertForbidden();
        $r->assertSee('Adresse non autorisée pour le panneau du relais.');
        $r->assertSee('Votre adresse vue par le relais :', false)->assertSee('203.0.113.9')->assertSee('IPv4')->assertSee('203.0.113.0/24');
        $r->assertSee('RELAIS_PANNEAU_ADRESSES')->assertSee('storage/app/config-recharger.txt')->assertSee(RestreindreAdressesPanneau::CODE);
        $r->assertDontSee('10.0.0.0/8')->assertDontSee('192.168.1.20');
        $this->assertDatabaseHas('relais_audit', ['action' => 'panneau_adresse_refusee', 'acteur' => 'adresse:203.0.113.9']);
    }

    public function test_le_refus_en_json_est_nomme_et_ne_contient_pas_la_liste(): void
    {
        config(['relais.panneau_adresses' => self::LISTE]);
        $r = $this->withServerVariables(['REMOTE_ADDR' => '203.0.113.9'])->getJson('/panneau/connexion')->assertForbidden();
        $r->assertJson(['code' => 'adresse_non_autorisee', 'adresse' => '203.0.113.9', 'famille' => 'IPv4'])->assertJsonStructure(['code', 'motif', 'geste']);
        $this->assertStringNotContainsString('10.0.0.0', $r->getContent());
    }

    public function test_une_adresse_ipv4_vue_sous_forme_ipv6_est_reconnue(): void
    {
        config(['relais.panneau_adresses' => '192.168.1.20']);
        $this->withServerVariables(['REMOTE_ADDR' => '::ffff:192.168.1.20'])->get('/panneau/connexion')->assertOk();
        $this->withServerVariables(['REMOTE_ADDR' => '::ffff:192.168.1.21'])->get('/panneau/connexion')->assertForbidden();
    }

    public function test_une_adresse_ipv6_est_refusee_par_une_liste_ipv4_et_admise_par_sa_plage(): void
    {
        config(['relais.panneau_adresses' => '203.0.113.9']);
        $this->withServerVariables(['REMOTE_ADDR' => '2001:db8:aa:bb:1:2:3:4'])->get('/panneau/connexion')->assertForbidden()
            ->assertSee('2001:db8:aa:bb:1:2:3:4')->assertSee('IPv6')->assertSee('2001:db8:aa:bb::/64');
        config(['relais.panneau_adresses' => '203.0.113.9,2001:db8:aa:bb::/64']);
        $this->withServerVariables(['REMOTE_ADDR' => '2001:db8:aa:bb:9:9:9:9'])->get('/panneau/connexion')->assertOk();
    }

    public function test_la_liste_admet_virgules_points_virgules_blancs_crochets_et_guillemets(): void
    {
        $this->assertSame(['10.0.0.1', '10.0.0.2', '2001:db8::1', '10.0.0.0/8', '10.0.0.3'], RestreindreAdressesPanneau::liste(" 10.0.0.1;10.0.0.2 , [2001:db8::1]\n\"10.0.0.0/8\" '10.0.0.3',, "));
        $this->assertSame([], RestreindreAdressesPanneau::liste(''));
    }

    public function test_aucun_proxy_n_est_cru_par_defaut(): void
    {
        config(['relais.panneau_adresses' => '198.51.100.7', 'relais.proxies_confiance' => '']);
        $this->withServerVariables(['REMOTE_ADDR' => '10.9.9.9', 'HTTP_X_FORWARDED_FOR' => '198.51.100.7'])->get('/panneau/connexion')->assertForbidden()->assertSee('10.9.9.9');
    }

    public function test_un_proxy_nomme_est_cru_pour_l_adresse_du_visiteur(): void
    {
        config(['relais.panneau_adresses' => '198.51.100.7', 'relais.proxies_confiance' => '10.9.0.0/16']);
        $this->withServerVariables(['REMOTE_ADDR' => '10.9.9.9', 'HTTP_X_FORWARDED_FOR' => '198.51.100.7'])->get('/panneau/connexion')->assertOk();
        // Un en-tête forgé par un visiteur qui ne passe PAS par ce proxy est ignoré.
        $this->withServerVariables(['REMOTE_ADDR' => '203.0.113.9', 'HTTP_X_FORWARDED_FOR' => '198.51.100.7'])->get('/panneau/connexion')->assertForbidden();
    }

    public function test_jamais_de_confiance_a_tous_les_proxies(): void
    {
        foreach (['*', '**', '0.0.0.0/0', '::/0'] as $tous) {
            config(['relais.panneau_adresses' => '198.51.100.7', 'relais.proxies_confiance' => $tous]);
            $this->assertSame([], ProxiesDeConfiance::liste(), $tous);
            $this->withServerVariables(['REMOTE_ADDR' => '203.0.113.9', 'HTTP_X_FORWARDED_FOR' => '198.51.100.7'])->get('/panneau/connexion')->assertForbidden();
        }
    }

    public function test_le_fichier_de_secours_fait_vider_le_cache_de_configuration_puis_s_efface(): void
    {
        $fichier = storage_path('framework/testing/config-recharger-'.uniqid().'.txt');
        @mkdir(dirname($fichier), 0777, true);
        config(['relais.config_recharger_fichier' => $fichier]);

        $this->artisan('relais:config-recharger --fichier')->assertSuccessful();
        $this->assertDatabaseMissing('relais_audit', ['action' => 'config_rechargee']);

        file_put_contents($fichier, '');
        $this->artisan('relais:config-recharger --fichier')->assertSuccessful();
        $this->assertFileDoesNotExist($fichier);
        $this->assertDatabaseHas('relais_audit', ['action' => 'config_rechargee', 'acteur' => 'fichier de secours']);
    }

    public function test_la_tache_de_secours_du_cache_est_planifiee_chaque_minute(): void
    {
        $taches = collect(app(Schedule::class)->events())->filter(fn ($e) => str_contains((string) $e->command, 'relais:config-recharger --fichier'));
        $this->assertCount(1, $taches);
        $this->assertSame('* * * * *', $taches->first()->expression);
    }
}
