<?php

namespace Tests\Feature;

use App\Relais\Exporteur;
use App\Relais\ExportRefuse;
use App\Relais\Relecture;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

/**
 * Mise à jour du relais (BG 12, 23/11/2026) : `relais:mise-a-jour` exporte ET relit AVANT de migrer ; `relais:relire-export --restaurer` remet un export dans une base NEUVE.
 * Le relais reste opaque : on ne vérifie que la forme et les comptes, jamais un contenu.
 */
class MiseAJourRelaisTest extends TestCase
{
    use RefreshDatabase;

    private string $dossierTest;

    protected function setUp(): void
    {
        parent::setUp();
        $this->dossierTest = strtr(sys_get_temp_dir(), [chr(92) => '/']).'/relais-maj-'.uniqid();
        mkdir($this->dossierTest, 0770, true);
        $this->nettoyerExports();
    }

    protected function tearDown(): void
    {
        $this->nettoyerExports();
        foreach (glob($this->dossierTest.'/*') ?: [] as $f) {
            @unlink($f);
        }
        @rmdir($this->dossierTest);
        parent::tearDown();
    }

    private function nettoyerExports(): void
    {
        foreach (glob(Exporteur::dossier().'/relais-*.jsonl.gz') ?: [] as $f) {
            @unlink($f);
        }
    }

    private function enveloppe(string $id, int $n): void
    {
        DB::table('relais_enveloppes')->insert(['id' => $id, 'appareil' => 'm1', 'dir' => 'vers_mobile', 'n' => $n, 'nonce' => 'bm9uY2U=', 'ct' => 'Y2lwaGVydGV4dA==', 'taille' => 1000, 'recu' => 1]);
    }

    public function test_la_simulation_n_exporte_ni_ne_migre(): void
    {
        $this->artisan('relais:mise-a-jour')->expectsOutputToContain('Simulation')->assertSuccessful();
        $this->assertSame([], glob(Exporteur::dossier().'/relais-*.jsonl.gz') ?: []);
    }

    public function test_la_mise_a_jour_exporte_relit_puis_migre_et_se_journalise_sans_contenu(): void
    {
        $this->enveloppe('e1', 1);
        $this->enveloppe('e2', 2);
        $this->artisan('relais:mise-a-jour --oui')->expectsOutputToContain('Export fait et relu')->expectsOutputToContain('Mise à jour faite')->assertSuccessful();
        $fichiers = glob(Exporteur::dossier().'/relais-*-avant-migration.jsonl.gz') ?: [];
        $this->assertCount(1, $fichiers, 'l\'export est marqué « avant migration »');
        $this->assertSame(2, Relecture::lire($fichiers[0])['comptes']['relais_enveloppes']);
        $audit = DB::table('relais_audit')->where('action', 'mise_a_jour')->first();
        $this->assertNotNull($audit);
        $this->assertStringNotContainsString('Y2lwaGVydGV4dA', (string) $audit->detail, 'aucun contenu au journal');
    }

    public function test_un_export_tronque_est_refuse_nomme_et_aucune_migration_n_est_lancee(): void
    {
        $this->enveloppe('e1', 1);
        $e = Exporteur::exporter(false, 'test');
        $chemin = Exporteur::dossier().'/'.$e->fichier;
        $octets = (string) file_get_contents($chemin);
        file_put_contents($this->dossierTest.'/tronque.jsonl.gz', substr($octets, 0, (int) (strlen($octets) / 2)));
        try {
            Relecture::lire($this->dossierTest.'/tronque.jsonl.gz');
            $this->fail('un export tronqué ne doit pas se relire');
        } catch (ExportRefuse $x) {
            $this->assertContains($x->codeNomme, ['EXPORT_ILLISIBLE', 'EXPORT_LIGNE_ILLISIBLE'], 'un export tronqué est refusé, nommé');
            $this->assertNotSame('', $x->geste);
        }
        $this->artisan('relais:relire-export', ['fichier' => $this->dossierTest.'/tronque.jsonl.gz'])->expectsOutputToContain('EXPORT_')->assertFailed();
    }

    public function test_une_ligne_ou_une_table_inconnue_est_refusee_nommee(): void
    {
        $h = gzopen($this->dossierTest.'/mauvais.jsonl.gz', 'wb');
        gzwrite($h, json_encode(['t' => 'utilisateurs', 'r' => ['id' => 1]])."\n");
        gzclose($h);
        try {
            Relecture::lire($this->dossierTest.'/mauvais.jsonl.gz');
            $this->fail('table inconnue');
        } catch (ExportRefuse $x) {
            $this->assertSame('EXPORT_TABLE_INCONNUE', $x->codeNomme);
        }
        $h = gzopen($this->dossierTest.'/bruit.jsonl.gz', 'wb');
        gzwrite($h, "pas du json\n");
        gzclose($h);
        $this->expectException(ExportRefuse::class);
        Relecture::lire($this->dossierTest.'/bruit.jsonl.gz');
    }

    public function test_sans_export_le_refus_est_nomme(): void
    {
        $this->artisan('relais:relire-export')->expectsOutputToContain('EXPORT_ABSENT')->assertFailed();
    }

    public function test_relire_sans_restaurer_ne_touche_rien_et_dit_les_comptes(): void
    {
        $this->enveloppe('e1', 1);
        Exporteur::exporter(false, 'test');
        $avant = Relecture::comptesEnService();
        $this->artisan('relais:relire-export')->expectsOutputToContain('format conforme')->expectsOutputToContain('relais_enveloppes : 1')->assertSuccessful();
        $this->assertSame($avant, Relecture::comptesEnService());
    }

    public function test_restaurer_remet_l_export_dans_une_base_neuve_avec_les_memes_comptes(): void
    {
        $this->enveloppe('e1', 1);
        $this->enveloppe('e2', 2);
        DB::table('relais_audit')->insert(['quand' => 1, 'acteur' => 'test', 'action' => 'x', 'detail' => null]);
        $e = Exporteur::exporter(false, 'test');
        $cible = $this->dossierTest.'/neuve.sqlite';
        $this->artisan('relais:relire-export', ['fichier' => $e->fichier, '--restaurer' => true, '--base' => $cible])->expectsOutputToContain('base NEUVE')->assertSuccessful();
        $this->assertFileExists($cible);
        config(['database.connections.verif' => ['driver' => 'sqlite', 'database' => $cible, 'prefix' => '']]);
        $this->assertSame(2, DB::connection('verif')->table('relais_enveloppes')->count());
        $this->assertSame('ciphertext', base64_decode((string) DB::connection('verif')->table('relais_enveloppes')->where('id', 'e1')->value('ct')), 'le chiffré revient tel quel, jamais lu');
        DB::purge('verif');
        // La base en service n'a pas été touchée.
        $this->assertSame(2, DB::table('relais_enveloppes')->count());
    }

    public function test_restaurer_ne_s_ecrit_jamais_sur_une_base_existante(): void
    {
        Exporteur::exporter(false, 'test');
        $cible = $this->dossierTest.'/existe.sqlite';
        file_put_contents($cible, 'contenu');
        $this->artisan('relais:relire-export', ['--restaurer' => true, '--base' => $cible])->expectsOutputToContain('CIBLE_EXISTE')->assertFailed();
        $this->assertSame('contenu', file_get_contents($cible));
    }
}
