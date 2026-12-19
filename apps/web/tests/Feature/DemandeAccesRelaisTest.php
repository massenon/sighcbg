<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

/**
 * LA DEMANDE D'ACCÈS PAR LE RELAIS (Direction, 24/11/2026 : « FAUT CRÉER CES ROUTES »). Chaque route et chaque refus : canal fermé avant publication, schéma fermé, taille, cadence par
 * adresse, plafond des demandes en attente, une seule demande en attente par poste, rejeu, annulation, expiration et purge, énumération impossible, opacité du stockage.
 * Les enveloppes sont ici des octets au hasard : le relais n'a pas à savoir les ouvrir (la chaîne chiffrée réelle est éprouvée par l'essai Dart de bout en bout).
 */
class DemandeAccesRelaisTest extends TestCase
{
    use RefreshDatabase;

    private const SECRET = 'secret-mere-test';

    private const KID = '0123456789abcdef';

    protected function setUp(): void
    {
        parent::setUp();
        config(['relais.secret_mere' => self::SECRET, 'relais.banc' => false]);
    }

    private function mere(): array
    {
        return ['x-mere' => self::SECRET];
    }

    private static function b64u(int $octets): string
    {
        return rtrim(strtr(base64_encode(random_bytes($octets)), '+/', '-_'), '=');
    }

    private function publication(array $reglages = []): array
    {
        return [
            'v' => 'acces1', 'kid' => self::KID, 'cle' => self::b64u(32), 'empreinte' => '0123-4567-89AB-CDEF',
            'reglages' => $reglages + ['validite_heures' => 72, 'max_en_attente' => 20, 'par_minute' => 600, 'taille_max_chiffre' => 8192],
        ];
    }

    private function publier(array $reglages = []): void
    {
        $this->postJson('/mere/acces/cle', $this->publication($reglages), $this->mere())->assertOk();
    }

    private function enveloppe(string $id, string $poste, ?string $jeton = null, int $ct = 1024): array
    {
        return ['v' => 'acces1', 'kid' => self::KID, 'id' => $id, 'poste' => $poste, 'cle_poste' => self::b64u(32), 'iv' => self::b64u(12), 'ct' => self::b64u($ct), 'jeton' => $jeton ?? self::b64u(32)];
    }

    private static function id(int $i): string
    {
        return sprintf('0193a1b2-c3d4-7e5f-8a9b-%012d', $i);
    }

    public function test_canal_ferme_tant_que_la_mere_n_a_rien_publie(): void
    {
        $this->getJson('/acces/cle')->assertStatus(503)->assertJson(['code' => 'canal_acces_ferme'])->assertJsonStructure(['motif', 'geste']);
        $this->postJson('/acces', $this->enveloppe(self::id(1), 'poste-abcdef01'))->assertStatus(503)->assertJson(['code' => 'canal_acces_ferme']);
        $this->assertSame(0, DB::table('relais_demandes_acces')->count());
    }

    public function test_la_mere_publie_sa_cle_publique_avec_son_secret_et_un_schema_ferme(): void
    {
        $this->postJson('/mere/acces/cle', $this->publication())->assertStatus(403)->assertJson(['code' => 'mere_requise']);
        $this->postJson('/mere/acces/cle', $this->publication(), ['x-mere' => 'faux'])->assertStatus(403);
        $this->postJson('/mere/acces/cle', $this->publication() + ['nom_clinique' => 'x'], $this->mere())->assertStatus(422)->assertJson(['code' => 'publication_invalide']);
        $this->postJson('/mere/acces/cle', ['cle' => 'privee'] + $this->publication(), $this->mere())->assertStatus(422);
        $this->postJson('/mere/acces/cle', $this->publication(['par_minute' => 0]), $this->mere())->assertStatus(422);
        $this->postJson('/mere/acces/cle', $this->publication(['taille_max_chiffre' => 10 ** 7]), $this->mere())->assertStatus(422)->assertJson(['code' => 'taille_incompatible']);
        $p = $this->publication();
        $this->postJson('/mere/acces/cle', $p, $this->mere())->assertOk();
        $this->getJson('/acces/cle')->assertOk()->assertExactJson(['v' => 'acces1', 'kid' => self::KID, 'cle' => $p['cle'], 'empreinte' => '0123-4567-89AB-CDEF']);
        $this->assertDatabaseHas('relais_audit', ['action' => 'acces_cle_publiee']);
        // Rafraîchir à l'identique ne réécrit rien (un seul audit).
        $this->postJson('/mere/acces/cle', $p, $this->mere())->assertOk();
        $this->assertSame(1, DB::table('relais_audit')->where('action', 'acces_cle_publiee')->count());
    }

    public function test_depot_releve_reponse_puis_lecture_par_le_seul_poste_qui_a_depose(): void
    {
        $this->publier();
        $env = $this->enveloppe(self::id(1), 'poste-abcdef01');
        $this->postJson('/acces', $env)->assertOk()->assertJson(['transmis' => true]);
        // Le poste interroge : pas encore relevée, aucune réponse.
        $this->postJson('/acces/etat', ['id' => $env['id'], 'jeton' => $env['jeton']])->assertOk()->assertJson(['relevee' => false, 'reponse' => null, 'finale' => false, 'expiree' => false]);
        // La mère relève : l'enveloppe telle que déposée, SANS le jeton du poste.
        $rel = $this->getJson('/mere/acces/releve', $this->mere())->assertOk()->json('demandes');
        $this->assertCount(1, $rel);
        $this->assertSame(1, $rel[0]['n']);
        $this->assertSame($env['ct'], $rel[0]['enveloppe']['ct']);
        $this->assertArrayNotHasKey('jeton', $rel[0]['enveloppe']);
        $rep = ['v' => 'acces1', 'kid' => self::KID, 'id' => $env['id'], 'iv' => self::b64u(12), 'ct' => self::b64u(600)];
        $this->postJson('/mere/acces/reponse', ['id' => $env['id'], 'n' => 1, 'reponse' => $rep], $this->mere())->assertOk();
        $this->assertSame([], $this->getJson('/mere/acces/releve', $this->mere())->json('demandes'));
        $this->postJson('/acces/etat', ['id' => $env['id'], 'jeton' => $env['jeton']])->assertOk()->assertJson(['relevee' => true, 'reponse' => $rep, 'finale' => false]);
        // Clôture (décision) : le relais le sait, sans savoir laquelle.
        $this->postJson('/mere/acces/reponse', ['id' => $env['id'], 'n' => 1, 'reponse' => $rep, 'finale' => true], $this->mere())->assertOk();
        $this->postJson('/acces/etat', ['id' => $env['id'], 'jeton' => $env['jeton']])->assertOk()->assertJson(['finale' => true]);
    }

    public function test_enumeration_impossible_demande_inconnue_et_jeton_faux_recoivent_le_meme_refus_et_aucune_liste_sans_le_secret(): void
    {
        $this->publier();
        $env = $this->enveloppe(self::id(1), 'poste-abcdef01');
        $this->postJson('/acces', $env)->assertOk();
        $inconnue = $this->postJson('/acces/etat', ['id' => self::id(2), 'jeton' => $env['jeton']])->assertStatus(404);
        $faux = $this->postJson('/acces/etat', ['id' => $env['id'], 'jeton' => self::b64u(32)])->assertStatus(404);
        $sans = $this->postJson('/acces/etat', ['id' => $env['id']])->assertStatus(404);
        $this->assertSame($inconnue->json(), $faux->json());
        $this->assertSame($inconnue->json(), $sans->json());
        $this->assertSame('demande_inconnue', $faux->json('code'));
        $this->getJson('/mere/acces/releve')->assertStatus(403);
        $this->getJson('/mere/acces/releve', ['x-mere' => 'faux'])->assertStatus(403);
        $this->postJson('/mere/acces/reponse', ['id' => $env['id'], 'n' => 1], ['x-mere' => 'faux'])->assertStatus(403);
        // Aucune route de liste ouverte au poste.
        $this->getJson('/acces')->assertStatus(405);
        $this->getJson('/acces/demandes')->assertStatus(404);
    }

    public function test_rejeu_meme_enveloppe_ne_cree_rien_et_un_autre_jeton_sur_cet_identifiant_est_refuse(): void
    {
        $this->publier();
        $env = $this->enveloppe(self::id(1), 'poste-abcdef01');
        $this->postJson('/acces', $env)->assertOk();
        $this->postJson('/acces', $env)->assertOk()->assertJson(['rejeu' => true]);
        $this->assertSame(1, DB::table('relais_demandes_acces')->count());
        $this->assertSame(1, (int) DB::table('relais_demandes_acces')->value('requete_n'));
        $vole = $this->enveloppe(self::id(1), 'poste-abcdef01');
        $this->postJson('/acces', $vole)->assertStatus(409)->assertJson(['code' => 'identifiant_demande_pris']);
        $autrePoste = $this->enveloppe(self::id(1), 'poste-99999999', $env['jeton']);
        $this->postJson('/acces', $autrePoste)->assertStatus(409);
    }

    public function test_un_seul_depot_en_attente_par_poste(): void
    {
        $this->publier();
        $this->postJson('/acces', $this->enveloppe(self::id(1), 'poste-abcdef01'))->assertOk();
        $this->postJson('/acces', $this->enveloppe(self::id(2), 'poste-abcdef01'))->assertStatus(409)->assertJson(['code' => 'DEMANDE_DEJA_EN_ATTENTE'])->assertJsonStructure(['motif', 'geste']);
        // Close à la mère : le poste peut redéposer.
        $this->postJson('/mere/acces/reponse', ['id' => self::id(1), 'n' => 1, 'erreur' => 'enveloppe_invalide', 'finale' => true], $this->mere())->assertOk();
        $this->postJson('/acces', $this->enveloppe(self::id(2), 'poste-abcdef01'))->assertOk();
    }

    public function test_plafond_des_demandes_en_attente_publie_par_la_mere(): void
    {
        $this->publier(['max_en_attente' => 2]);
        $this->postJson('/acces', $this->enveloppe(self::id(1), 'poste-00000001'))->assertOk();
        $this->postJson('/acces', $this->enveloppe(self::id(2), 'poste-00000002'))->assertOk();
        $this->postJson('/acces', $this->enveloppe(self::id(3), 'poste-00000003'))->assertStatus(429)->assertJson(['code' => 'TROP_DE_DEMANDES']);
        $this->assertSame(2, DB::table('relais_demandes_acces')->count());
        // Une demande ÉCHUE ne compte plus.
        DB::table('relais_demandes_acces')->where('id', self::id(1))->update(['expire_le' => 1]);
        $this->postJson('/acces', $this->enveloppe(self::id(3), 'poste-00000003'))->assertOk();
    }

    public function test_cadence_par_adresse_reglage_publie_par_la_mere_blocage_journalise(): void
    {
        $this->publier(['par_minute' => 5]);
        for ($i = 0; $i < 5; $i++) {
            $this->getJson('/acces/cle')->assertOk();
        }
        $this->getJson('/acces/cle')->assertStatus(429)->assertJson(['code' => 'trop_de_tentatives']);
        $this->postJson('/acces', $this->enveloppe(self::id(1), 'poste-abcdef01'))->assertStatus(429);
        $this->assertDatabaseHas('relais_audit', ['action' => 'tentatives_bloquees', 'detail' => 'demande d\'accès']);
        $this->assertSame(0, DB::table('relais_demandes_acces')->count());
        // La mère n'est pas bornée par cette cadence.
        $this->getJson('/mere/acces/releve', $this->mere())->assertOk();
    }

    public function test_tailles_et_schema_ferme_refuses_en_le_nommant_sans_rien_ecrire(): void
    {
        $this->publier(['taille_max_chiffre' => 2048]);
        $this->postJson('/acces', $this->enveloppe(self::id(1), 'poste-abcdef01', null, 2000))->assertStatus(413)->assertJson(['code' => 'enveloppe_trop_grosse']);
        $corps = json_encode($this->enveloppe(self::id(1), 'poste-abcdef01') + ['bourre' => str_repeat('A', 20000)]);
        $this->call('POST', '/acces', [], [], [], ['CONTENT_TYPE' => 'application/json'], $corps)->assertStatus(413);
        $this->postJson('/acces', $this->enveloppe(self::id(1), 'poste-abcdef01') + ['nom' => 'Jean'])->assertStatus(422)->assertJson(['code' => 'enveloppe_invalide']);
        $e = $this->enveloppe(self::id(1), 'poste-abcdef01');
        unset($e['jeton']);
        $this->postJson('/acces', $e)->assertStatus(422);
        $this->postJson('/acces', ['iv' => 'x!'] + $this->enveloppe(self::id(1), 'poste-abcdef01'))->assertStatus(422);
        $this->postJson('/acces', ['id' => 'pas un uuid'] + $this->enveloppe(self::id(1), 'poste-abcdef01'))->assertStatus(422);
        $this->postJson('/acces', ['kid' => 'ffffffffffffffff'] + $this->enveloppe(self::id(1), 'poste-abcdef01'))->assertStatus(409)->assertJson(['code' => 'CLINIQUE_NON_RECONNUE']);
        $this->assertSame(0, DB::table('relais_demandes_acces')->count());
        // Réponse de la mère : même schéma fermé, même borne.
        $this->postJson('/acces', $this->enveloppe(self::id(1), 'poste-abcdef01'))->assertOk();
        $this->postJson('/mere/acces/reponse', ['id' => self::id(1), 'n' => 1, 'reponse' => ['v' => 'acces1', 'kid' => self::KID, 'id' => self::id(1), 'iv' => self::b64u(12), 'ct' => self::b64u(4000)]], $this->mere())->assertStatus(422);
        $this->postJson('/mere/acces/reponse', ['id' => self::id(1), 'n' => 1, 'reponse' => ['v' => 'acces1', 'kid' => self::KID, 'id' => self::id(2), 'iv' => self::b64u(12), 'ct' => self::b64u(40)]], $this->mere())->assertStatus(422);
        $this->postJson('/mere/acces/reponse', ['id' => self::id(1), 'n' => 7], $this->mere())->assertStatus(422)->assertJson(['code' => 'rang_invalide']);
        $this->postJson('/mere/acces/reponse', ['id' => self::id(9), 'n' => 0], $this->mere())->assertStatus(404);
    }

    public function test_annulation_avant_releve_close_ici_apres_releve_transmise_a_la_mere_apres_cloture_refusee(): void
    {
        $this->publier();
        $a = $this->enveloppe(self::id(1), 'poste-00000001');
        $this->postJson('/acces', $a)->assertOk();
        $this->postJson('/acces/annuler', ['jeton' => self::b64u(32)] + $this->enveloppe(self::id(1), 'poste-00000001'))->assertStatus(404);
        $this->postJson('/acces/annuler', $this->enveloppe(self::id(1), 'poste-00000001', $a['jeton']))->assertOk()->assertJson(['annulee' => true]);
        $this->assertSame([], $this->getJson('/mere/acces/releve', $this->mere())->json('demandes'), 'la mère n’en saura rien');
        $this->postJson('/acces/annuler', $this->enveloppe(self::id(1), 'poste-00000001', $a['jeton']))->assertStatus(409)->assertJson(['code' => 'DEMANDE_CLOSE']);
        // Après la relève : l'enveloppe d'annulation part à la mère au rang suivant, rejouée à l'identique elle ne crée rien.
        $b = $this->enveloppe(self::id(2), 'poste-00000002');
        $this->postJson('/acces', $b)->assertOk();
        $this->getJson('/mere/acces/releve', $this->mere());
        $this->postJson('/mere/acces/reponse', ['id' => self::id(2), 'n' => 1], $this->mere())->assertOk();
        $an = $this->enveloppe(self::id(2), 'poste-00000002', $b['jeton']);
        $this->postJson('/acces/annuler', $an)->assertOk()->assertJsonMissing(['annulee' => true]);
        $this->postJson('/acces/annuler', $an)->assertOk()->assertJson(['rejeu' => true]);
        $rel = $this->getJson('/mere/acces/releve', $this->mere())->json('demandes');
        $this->assertCount(1, $rel);
        $this->assertSame(2, $rel[0]['n']);
        $this->assertSame($an['ct'], $rel[0]['enveloppe']['ct']);
    }

    public function test_expiration_puis_purge_par_la_tache_planifiee(): void
    {
        $this->publier(['validite_heures' => 1]);
        $env = $this->enveloppe(self::id(1), 'poste-abcdef01');
        $this->postJson('/acces', $env)->assertOk();
        $d = DB::table('relais_demandes_acces')->first();
        $this->assertEqualsWithDelta($d->cree_le + 3600000, $d->expire_le, 1, 'la validité vient du réglage publié par la mère');
        DB::table('relais_demandes_acces')->update(['expire_le' => (int) (microtime(true) * 1000) - 1000]);
        $this->postJson('/acces/etat', ['id' => $env['id'], 'jeton' => $env['jeton']])->assertOk()->assertJson(['expiree' => true]);
        // Échue : le poste peut redéposer (elle ne compte plus comme « en attente »).
        $this->postJson('/acces', $this->enveloppe(self::id(2), 'poste-abcdef01'))->assertOk();
        // La simulation ne retire rien ; l'application retire l'échue (rétention 0 ici), jamais celle qui court.
        $this->artisan('relais:nettoyer', ['--jours' => 0])->assertSuccessful();
        $this->assertSame(2, DB::table('relais_demandes_acces')->count());
        $this->artisan('relais:nettoyer', ['--jours' => 0, '--oui' => true])->assertSuccessful();
        $this->assertSame([self::id(2)], DB::table('relais_demandes_acces')->pluck('id')->all());
        $this->postJson('/acces/etat', ['id' => $env['id'], 'jeton' => $env['jeton']])->assertStatus(404);
    }

    public function test_opacite_le_relais_ne_garde_ni_jeton_en_clair_ni_contenu_lisible_et_le_controleur_ne_chiffre_rien(): void
    {
        $this->publier();
        $env = $this->enveloppe(self::id(1), 'poste-abcdef01');
        $this->postJson('/acces', $env)->assertOk();
        $ligne = (array) DB::table('relais_demandes_acces')->first();
        $tout = json_encode($ligne);
        $this->assertStringNotContainsString($env['jeton'], $tout, 'le jeton de suivi n’est gardé que par son empreinte');
        $this->assertSame(hash('sha256', $env['jeton']), $ligne['jeton_hash']);
        $this->assertSame(['cle_poste', 'ct', 'id', 'iv', 'kid', 'poste', 'v'], collect(array_keys(json_decode($ligne['requete'], true)))->sort()->values()->all());
        $src = file_get_contents(app_path('Http/Controllers/DemandeAccesController.php'));
        $this->assertDoesNotMatchRegularExpression('/openssl_|sodium_|Crypt::|Crypto|encrypt\(|decrypt\(|AES|GCM/i', $src);
    }
}
