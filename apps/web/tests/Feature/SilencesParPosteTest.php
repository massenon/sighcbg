<?php

namespace Tests\Feature;

use App\Livewire\Panneau\Alertes;
use App\Models\User;
use App\Relais\Format;
use App\Relais\Synchro\Silences;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;
use Livewire\Livewire;
use Tests\TestCase;

/**
 * ALERTE DE SILENCE PAR POSTE (Direction, 24/11/2026 ; lot G du plan ADR-0010) : la tâche planifiée ouvre une ligne par appareil (poste fileul, téléphone, mère) silencieux
 * au-delà du délai DATÉ de son type, la ferme d'elle-même à son retour ; la mère relève les lignes ouvertes ; le panneau les montre et pose les délais par versions datées.
 */
class SilencesParPosteTest extends TestCase
{
    use RefreshDatabase;

    private const SECRET = 'secret-mere-test';

    protected function setUp(): void
    {
        parent::setUp();
        config(['relais.secret_mere' => self::SECRET, 'relais.banc' => false, 'relais.debit_appareil_par_minute' => 1000]);
        $this->actingAs(User::create(['name' => 'DG', 'email' => 'dg@exemple.bj', 'password' => 'mot-de-passe-long']));
    }

    private function appairer(string $uuid, string $profil): array
    {
        $code = 'CODE-'.$uuid;
        $this->postJson('/mere/code', ['hash' => hash('sha256', $code), 'profil' => $profil, 'expire_le' => Format::maintenant() + 900000], ['x-mere' => self::SECRET])->assertOk();
        $r = $this->postJson('/appairage', ['code' => $code, 'uuid' => $uuid])->assertOk();

        return ['Authorization' => 'Bearer '.$r->json('jeton')];
    }

    private function deposer(array $jeton, string $uuid, int $n): void
    {
        $this->postJson('/depot', ['enveloppe' => ['id' => "$uuid-$n", 'appareil' => $uuid, 'dir' => 'vers_mere', 'n' => $n, 'nonce' => 'bm9uY2U=', 'ct' => 'Q09OVEVOVQ==']], $jeton)->assertOk();
    }

    public function test_relais_un_poste_silencieux_ouvre_une_ligne_et_la_ferme_a_son_retour(): void
    {
        $p = $this->appairer('poste-accueil-0001', 'poste');
        $t = $this->appairer('tel-soins-0001', 'soignant');
        $this->deposer($p, 'poste-accueil-0001', 1);
        $this->deposer($t, 'tel-soins-0001', 1);
        $this->postJson('/mere/battement', [], ['x-mere' => self::SECRET])->assertOk();
        $t0 = Format::maintenant();

        // Avant les délais : rien.
        $this->assertSame([0, 0], Silences::evaluer($t0 + 60000));
        // Au-delà du délai d'un POSTE (240 min, défaut à valider) mais pas de celui d'un TÉLÉPHONE (2880 min) : le poste et la mère (5 min) sont silencieux, pas le téléphone.
        [$ouverts] = Silences::evaluer($t0 + 241 * 60000);
        $this->assertSame(2, $ouverts);
        $o = collect(Silences::ouverts())->keyBy('appareil');
        $this->assertSame('poste', $o['poste-accueil-0001']['type']);
        $this->assertSame(240, $o['poste-accueil-0001']['seuil_min']);
        $this->assertSame('mere', $o['mere']['type']);
        $this->assertArrayNotHasKey('tel-soins-0001', $o->all());
        $this->assertDatabaseHas('relais_audit', ['action' => 'silence_ouvert']);
        // Idempotent : un second passage n'ouvre rien de plus.
        $this->assertSame([0, 0], Silences::evaluer($t0 + 242 * 60000));
        // Le téléphone passe son propre délai.
        $this->assertSame(1, Silences::evaluer($t0 + 2881 * 60000)[0]);

        // LA MÈRE relève les lignes ouvertes (identifiants et dates seulement), avec son secret.
        $this->getJson('/mere/silences')->assertStatus(403);
        $r = $this->getJson('/mere/silences', ['x-mere' => self::SECRET])->assertOk();
        $this->assertCount(3, $r->json('silences'));
        $this->assertSame(['appareil', 'type', 'dernier_signe', 'seuil_min', 'debut'], array_keys($r->json('silences.0')));
        $this->assertSame(['poste' => 240, 'mobile' => 2880, 'mere' => 5], $r->json('seuils_min'));

        // RETOUR : au passage du cron (à l'heure réelle), chaque appareil a donné signe dans son délai : les trois lignes se ferment d'elles-mêmes, sans geste.
        $this->deposer($p, 'poste-accueil-0001', 2);
        $this->postJson('/mere/battement', [], ['x-mere' => self::SECRET])->assertOk();
        [, $fermes] = Silences::evaluer(Format::maintenant());
        $this->assertSame(3, $fermes);
        $this->assertSame([], Silences::ouverts());
        $this->assertSame(3, DB::table('relais_audit')->where('action', 'silence_ferme')->count());
        $this->assertSame(3, DB::table('relais_silences')->whereNotNull('fin')->count(), 'les épisodes restent au registre (RG-14), fermés');
        // Un appareil RÉVOQUÉ ne devient pas « silencieux » : seuls le poste et la mère s'ouvrent.
        $this->postJson('/mere/revoquer', ['uuid' => 'tel-soins-0001'], ['x-mere' => self::SECRET])->assertOk();
        Silences::evaluer(Format::maintenant() + 2881 * 60000);
        $this->assertEqualsCanonicalizing(['poste-accueil-0001', 'mere'], array_column(Silences::ouverts(), 'appareil'));
    }

    public function test_relais_les_delais_sont_des_reglages_dates_bornes_et_journalises(): void
    {
        $aujourdhui = Silences::jour(Format::maintenant());
        $demain = Silences::jour(Format::maintenant() + 86400000);
        $this->assertSame(240, Silences::seuilMinutes('poste'), 'défaut tant qu’aucune version n’est posée');
        $this->assertSame('Type d’appareil inconnu.', Silences::poser('imprimante', 30, $aujourdhui, 'dg')[0]['motif']);
        $this->assertStringContainsString('hors des bornes', Silences::poser('poste', 5, $aujourdhui, 'dg')[0]['motif']);
        $this->assertStringContainsString('entier', Silences::poser('poste', 'beaucoup', $aujourdhui, 'dg')[0]['motif']);
        $this->assertStringContainsString('passé', Silences::poser('poste', 60, '2020-01-01', 'dg')[0]['motif']);
        $this->assertStringContainsString('pas une date', Silences::poser('poste', 60, '2026-13-45', 'dg')[0]['motif']);
        $this->assertSame([], Silences::poser('poste', 60, $aujourdhui, 'dg'));
        $this->assertSame([], Silences::poser('poste', 90, $demain, 'dg'));
        $this->assertSame(60, Silences::seuilMinutes('poste', $aujourdhui), 'la version du jour vaut aujourd’hui');
        $this->assertSame(90, Silences::seuilMinutes('poste', $demain), 'la version de demain vaut à partir de demain, sans réécrire celle du jour');
        $this->assertCount(2, Silences::versions('poste'));
        $this->assertSame(2, DB::table('relais_audit')->where('action', 'reglage_silence')->count());
        $this->assertSame(2880, Silences::seuilMinutes('mobile'), 'un type n’influe pas sur un autre');
    }

    public function test_relais_le_panneau_montre_les_silences_et_pose_une_version_datee(): void
    {
        DB::table('relais_silences')->insert(['appareil' => 'poste-pharmacie-0002', 'type' => 'poste', 'dernier_signe' => Format::maintenant() - 999999, 'seuil_min' => 240, 'debut' => Format::maintenant()]);
        $c = Livewire::test(Alertes::class)->assertSee('Silences par poste')->assertSee('Poste fileul')->assertSee('240 min');
        $c->set('silenceType', 'mobile')->set('silenceMinutes', '10')->call('poserSilence')->assertSee('hors des bornes');
        $c->set('silenceMinutes', '120')->call('poserSilence')->assertSee('Délai de silence enregistré');
        $this->assertSame(120, Silences::seuilMinutes('mobile'));
    }

    public function test_relais_la_tache_planifiee_calcule_les_silences(): void
    {
        $p = $this->appairer('poste-accueil-0003', 'poste');
        $this->deposer($p, 'poste-accueil-0003', 1);
        // Le banc d'essai seul peut raccourcir le délai (jamais en production).
        config(['relais.banc' => true, 'relais.silence_ms_banc' => 1]);
        usleep(5000);
        Artisan::call('relais:surveiller');
        $this->assertContains('poste-accueil-0003', array_column(Silences::ouverts(), 'appareil'));
        config(['relais.banc' => false]);
        $this->assertSame(240 * 60000, Silences::seuilMs('poste'), 'sans les crochets du banc, le réglage daté s’applique');
    }
}
