<?php

namespace Tests\Feature;

use App\Livewire\Panneau\DoubleAuthentification;
use App\Models\User;
use App\Relais\QrCode;
use App\Relais\Totp;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Livewire\Livewire;
use Tests\TestCase;

/**
 * Lot K, consigne (e) du 24/11/2026 : double authentification TOTP du panneau (RFC 6238, PHP pur, sans service externe), codes de secours, journal, secours par fichier ;
 * CSP sans 'unsafe-eval' (Livewire en version CSP).
 */
class DoubleAuthentificationTest extends TestCase
{
    use RefreshDatabase;

    private function compte(): User
    {
        return User::create(['name' => 'DG', 'email' => 'dg@exemple.bj', 'password' => 'mot-de-passe-long']);
    }

    private function activer(User $u): array
    {
        $secret = Totp::nouveauSecret();
        $codes = ['aaaa-bbbb', 'cccc-dddd'];
        $u->forceFill(['totp_secret' => $secret, 'totp_actif' => true, 'totp_secours' => array_map([Totp::class, 'empreinteSecours'], $codes)])->save();

        return [$secret, $codes];
    }

    public function test_relais_totp_suit_les_vecteurs_de_la_rfc_6238(): void
    {
        // RFC 6238, annexe B (SHA-1, secret ASCII « 12345678901234567890 ») : on garde les six derniers chiffres des codes à huit chiffres.
        $secret = Totp::base32('12345678901234567890');
        foreach ([59 => '287082', 1111111109 => '081804', 1111111111 => '050471', 1234567890 => '005924', 2000000000 => '279037'] as $t => $attendu) {
            $this->assertSame($attendu, Totp::code($secret, Totp::pas($t)), "t=$t");
        }
        $this->assertSame('12345678901234567890', Totp::debase32($secret));
        $this->assertNotNull(Totp::verifier($secret, '287082', null, 59 + 30), 'un pas de dérive est toléré');
        $this->assertNull(Totp::verifier($secret, '287082', null, 59 + 90), 'au-delà de la fenêtre : refusé');
        $this->assertNull(Totp::verifier($secret, '287082', Totp::pas(59), 59), 'un pas déjà utilisé ne se rejoue pas');
    }

    public function test_relais_le_secret_est_chiffre_en_base_et_les_codes_de_secours_ne_sont_gardes_que_par_empreinte(): void
    {
        $u = $this->compte();
        [$secret] = $this->activer($u);
        $brut = DB::table('users')->where('id', $u->id)->first();
        $this->assertStringNotContainsString($secret, (string) $brut->totp_secret, 'secret chiffré par APP_KEY');
        $this->assertStringNotContainsString('aaaa-bbbb', (string) $brut->totp_secours);
        $this->assertSame($secret, $u->fresh()->totp_secret);
    }

    public function test_relais_un_compte_a_double_authentification_n_ouvre_le_panneau_qu_apres_le_code(): void
    {
        config(['relais.debit_connexion_par_minute' => 100]); // la saisie du code partage le limiteur de la connexion
        $u = $this->compte();
        [$secret, $codes] = $this->activer($u);
        $this->post('/panneau/connexion', ['courriel' => 'dg@exemple.bj', 'mot_de_passe' => 'mot-de-passe-long'])->assertRedirect(route('panneau.totp'));
        $this->get('/panneau/appareils')->assertRedirect(route('panneau.totp'));
        $this->postJson('/livewire/update', [])->assertStatus(403);
        $this->post('/panneau/totp', ['code' => '000000'])->assertSessionHasErrors('code');
        $this->assertDatabaseHas('relais_audit', ['action' => 'totp_refuse']);
        $this->post('/panneau/totp', ['code' => Totp::code($secret, Totp::pas())])->assertRedirect();
        $this->get('/panneau/appareils')->assertOk();
        $this->assertDatabaseHas('relais_audit', ['action' => 'totp_verifie', 'acteur' => 'dg@exemple.bj']);
        // Le même code ne se rejoue pas dans une autre session.
        $this->post('/panneau/deconnexion');
        $this->post('/panneau/connexion', ['courriel' => 'dg@exemple.bj', 'mot_de_passe' => 'mot-de-passe-long']);
        $this->post('/panneau/totp', ['code' => Totp::code($secret, Totp::pas())])->assertSessionHasErrors('code');
        // Un code de secours sert une fois.
        $this->post('/panneau/totp', ['code' => 'AAAA BBBB'])->assertRedirect();
        $this->get('/panneau/appareils')->assertOk();
        $this->assertCount(1, $u->fresh()->totp_secours);
        $this->assertDatabaseHas('relais_audit', ['action' => 'totp_secours_utilise']);
        $this->post('/panneau/deconnexion');
        $this->post('/panneau/connexion', ['courriel' => 'dg@exemple.bj', 'mot_de_passe' => 'mot-de-passe-long']);
        $this->post('/panneau/totp', ['code' => 'aaaa-bbbb'])->assertSessionHasErrors('code');
    }

    public function test_relais_activation_desactivation_et_nouveaux_codes_sont_journalises_et_exigent_un_code(): void
    {
        $u = $this->compte();
        $this->actingAs($u);
        $c = Livewire::test(DoubleAuthentification::class)->call('commencer');
        $secret = (string) session('totp_secret_en_attente');
        $this->assertNotSame('', $secret);
        // Le CODE QR du lien de configuration (24/11/2026) : dessiné par le relais (SVG en ligne, aucun service externe), il porte EXACTEMENT le lien `otpauth://` (relu par QrCodeTest).
        $lien = Totp::lien((string) config('identite.nom', 'Relais'), (string) $u->email, $secret);
        $c->assertSeeHtml(QrCode::encoder($lien)->svg(4, 'Code QR de la clé de configuration'));
        $c->assertDontSeeHtml('<img src="http');
        $c->assertSee(Totp::lisible($secret))->set('code', '000000')->call('activer')->assertSee('Code refusé');
        $this->assertFalse($u->fresh()->totp_actif);
        $c->set('code', Totp::code($secret, Totp::pas()))->call('activer');
        $u->refresh();
        $this->assertTrue($u->totp_actif);
        $this->assertCount(10, $c->get('codesMontres'));
        $this->assertDatabaseHas('relais_audit', ['action' => 'totp_active']);
        // Désactiver sans code valide : refusé.
        $c->set('code', '123')->call('desactiver')->assertSee('Code refusé');
        $this->assertTrue($u->fresh()->totp_actif);
        $c->set('code', $c->get('codesMontres')[0])->call('nouveauxCodes');
        $this->assertDatabaseHas('relais_audit', ['action' => 'totp_secours_renouveles']);
        $c->set('code', $c->get('codesMontres')[0])->call('desactiver');
        $this->assertFalse($u->fresh()->totp_actif);
        $this->assertNull($u->fresh()->totp_secret);
        $this->assertDatabaseHas('relais_audit', ['action' => 'totp_desactive']);
    }

    public function test_relais_double_authentification_obligatoire_renvoie_a_l_activation(): void
    {
        config(['relais.totp_obligatoire' => true]);
        $u = $this->compte();
        $this->actingAs($u)->get('/panneau/appareils')->assertRedirect(route('panneau.securite'));
        $this->get('/panneau/securite')->assertOk()->assertSee('obligatoire');
    }

    public function test_relais_reinitialisation_par_fichier_de_secours(): void
    {
        $u = $this->compte();
        $this->activer($u);
        $fichier = storage_path('framework/testing/totp-secours-'.uniqid().'.txt');
        @mkdir(dirname($fichier), 0777, true);
        config(['relais.totp_fichier_secours' => $fichier]);
        $this->artisan('relais:totp-reinitialiser --fichier')->assertSuccessful(); // pas de fichier : rien
        $this->assertTrue($u->fresh()->totp_actif);
        file_put_contents($fichier, "# secours\nDG@exemple.bj\ninconnu@exemple.bj\n");
        $this->artisan('relais:totp-reinitialiser --fichier')->assertSuccessful();
        $this->assertFalse($u->fresh()->totp_actif);
        $this->assertFileDoesNotExist($fichier);
        $this->assertDatabaseHas('relais_audit', ['action' => 'totp_reinitialise', 'acteur' => 'fichier de secours', 'detail' => 'dg@exemple.bj']);
        $this->assertDatabaseHas('relais_audit', ['action' => 'totp_reinitialisation_inconnue']);
    }

    public function test_relais_csp_sans_unsafe_eval_et_livewire_en_version_csp(): void
    {
        $u = $this->compte();
        $r = $this->actingAs($u)->get('/panneau/appareils')->assertOk();
        $csp = (string) $r->headers->get('Content-Security-Policy');
        $this->assertStringNotContainsString('unsafe-eval', $csp);
        $this->assertTrue((bool) config('livewire.csp_safe'));
        $this->assertMatchesRegularExpression('/livewire[^"]*csp/', $r->getContent(), 'Livewire sert sa version CSP');
        // Aucune vue du panneau ne fait appel à un objet global dans une expression Alpine (refusé par la version CSP).
        foreach (glob(resource_path('views/livewire/panneau/*.blade.php')) as $f) {
            preg_match_all('/(?:x-[a-z.:-]+|@[a-z.]+|:[a-z-]+)="([^"]*)"/', file_get_contents($f), $m);
            foreach ($m[1] as $expr) {
                $this->assertDoesNotMatchRegularExpression('/\b(Math|window|document)\./', $expr, basename($f).' : '.$expr);
            }
        }
    }
}
