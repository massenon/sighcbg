<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Mail\SentMessage;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Symfony\Component\Mime\Email;
use Tests\TestCase;

/**
 * Contact de l'éditeur par le relais (11/12/2026) : la demande déposée par la mère arrive, un courriel part par la messagerie d'essai (transport `array` de Laravel : le
 * message est construit et rendu comme pour un vrai serveur SMTP, puis gardé en mémoire) vers l'adresse du .env, avec sa pièce jointe ; le journal ne garde aucun contenu ;
 * barrières (secret, signature, schéma fermé), rejeu sans second courriel, adresse non renseignée refusée en le disant. Adresses et noms : fictifs (domaine .invalid).
 */
class ContactEditeurTest extends TestCase
{
    use RefreshDatabase;

    private const SECRET = 'secret-mere-essai-contact';

    private const DESTINATAIRE = 'editeur-fictif@exemple.invalid';

    private const PNG = "\x89PNG\r\n\x1A\n".'contenu-fictif-de-capture';

    protected function setUp(): void
    {
        parent::setUp();
        config(['relais.secret_mere' => self::SECRET, 'relais.contact.editeur' => self::DESTINATAIRE, 'mail.default' => 'array']);
    }

    private function demande(array $plus = []): array
    {
        return ['contact' => array_merge([
            'id' => 'c18f2a0b-SUP-2026-0001', 'reference' => 'SUP-2026-0001', 'type' => 'anomalie', 'objet' => 'Anomalie : M8',
            'description' => 'Texte confidentiel du formulaire', 'etapes' => '1. Encaisser 2. Imprimer', 'module' => 'M8',
            'auteur' => 'Agent fictif', 'clinique' => 'Clinique fictive', 'logiciel' => 'SIGH', 'version' => '0.1.0', 'poste' => 'P1', 'date' => '2026-12-11',
            'piece' => ['nom' => 'capture.png', 'mime' => 'image/png', 'b64' => base64_encode(self::PNG)],
        ], $plus)];
    }

    private function signe(array $corps, ?string $secret = null, ?string $signature = null)
    {
        $brut = json_encode($corps, JSON_UNESCAPED_UNICODE);
        $secret ??= self::SECRET;

        return $this->call('POST', '/mere/contact-editeur', [], [], [], [
            'HTTP_X_MERE' => $secret,
            'HTTP_X_SIGNATURE' => $signature ?? 'sha256='.hash_hmac('sha256', $brut, $secret),
            'CONTENT_TYPE' => 'application/json',
            'HTTP_ACCEPT' => 'application/json',
        ], $brut);
    }

    /** @return list<SentMessage> */
    private function envoyes(): array
    {
        return app('mail.manager')->mailer('array')->getSymfonyTransport()->messages()->all();
    }

    public function test_la_demande_arrive_et_part_par_courriel_vers_l_adresse_du_env_avec_la_piece_jointe(): void
    {
        $this->signe($this->demande())->assertOk()->assertJson(['envoye' => true, 'rejeu' => false]);
        $messages = $this->envoyes();
        $this->assertCount(1, $messages);
        /** @var Email $m */
        $m = $messages[0]->getOriginalMessage();
        $this->assertSame([self::DESTINATAIRE], array_map(fn ($a) => $a->getAddress(), $m->getTo()));
        $this->assertStringContainsString('SUP-2026-0001', $m->getSubject());
        $this->assertStringContainsString('Texte confidentiel du formulaire', $m->getTextBody());
        $this->assertStringContainsString('1. Encaisser 2. Imprimer', $m->getTextBody());
        $pieces = $m->getAttachments();
        $this->assertCount(1, $pieces);
        $this->assertSame('capture.png', $pieces[0]->getFilename());
        $this->assertSame('image/png', $pieces[0]->getMediaType().'/'.$pieces[0]->getMediaSubtype());
        $this->assertSame(self::PNG, $pieces[0]->getBody());
    }

    public function test_le_journal_ne_garde_aucun_contenu_et_rien_n_est_stocke(): void
    {
        $this->signe($this->demande())->assertOk();
        $tout = json_encode(DB::table('relais_audit')->get(), JSON_UNESCAPED_UNICODE);
        $this->assertStringContainsString('contact_editeur_envoye', $tout);
        foreach (['Texte confidentiel', 'Encaisser', 'Anomalie : M8', 'capture.png', base64_encode(self::PNG), self::DESTINATAIRE, 'Agent fictif'] as $secret) {
            $this->assertStringNotContainsString($secret, $tout, $secret);
        }
        // Aucune autre table ne reçoit la demande (le relais n'a pas de table de contact).
        foreach (['relais_meta', 'relais_enveloppes'] as $t) {
            if (Schema::hasTable($t)) {
                $this->assertStringNotContainsString('Texte confidentiel', json_encode(DB::table($t)->get(), JSON_UNESCAPED_UNICODE), $t);
            }
        }
    }

    public function test_un_rejeu_ne_renvoie_pas_de_second_courriel(): void
    {
        $this->signe($this->demande())->assertOk();
        $this->signe($this->demande())->assertOk()->assertJson(['envoye' => true, 'rejeu' => true]);
        $this->assertCount(1, $this->envoyes());
    }

    public function test_sans_piece_jointe(): void
    {
        $this->signe($this->demande(['piece' => null, 'type' => 'message', 'module' => null, 'etapes' => null, 'id' => 'c18f2a0c-SUP-2026-0002']))->assertOk();
        $this->assertCount(0, $this->envoyes()[0]->getOriginalMessage()->getAttachments());
    }

    public function test_barrieres_secret_signature_schema(): void
    {
        $this->signe($this->demande(), 'mauvais')->assertStatus(403);
        $this->signe($this->demande(), null, 'sha256=00')->assertStatus(401)->assertJson(['code' => 'signature_invalide']);
        $this->signe($this->demande(['destinataire' => 'autre@exemple.invalid']))->assertStatus(422)->assertJson(['code' => 'contact_invalide']);
        $this->signe($this->demande(['piece' => ['nom' => 'x.png', 'mime' => 'image/png', 'b64' => base64_encode('pas une image')]]))->assertStatus(422);
        $this->signe($this->demande(['piece' => ['nom' => 'x.exe', 'mime' => 'application/x-msdownload', 'b64' => base64_encode('MZ')]]))->assertStatus(422);
        $this->assertCount(0, $this->envoyes());
    }

    public function test_adresse_non_renseignee_refusee_en_le_disant(): void
    {
        config(['relais.contact.editeur' => '']);
        $this->signe($this->demande())->assertStatus(409)->assertJson(['code' => 'contact_non_configure']);
        $this->assertCount(0, $this->envoyes());
    }

    public function test_messagerie_log_refusee(): void
    {
        config(['mail.default' => 'log']);
        $this->signe($this->demande())->assertStatus(409)->assertJson(['code' => 'smtp_non_configure']);
    }

    public function test_aucune_adresse_reelle_dans_les_exemples_de_configuration(): void
    {
        foreach (['.env.example', 'production.env.exemple'] as $f) {
            $this->assertMatchesRegularExpression('/^RELAIS_CONTACT_EDITEUR=\s*$/m', file_get_contents(base_path($f)), $f);
        }
    }
}
