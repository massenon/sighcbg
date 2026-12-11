<?php

namespace App\Http\Controllers;

use App\Mail\ContactEditeurMail;
use App\Relais\EnvoiEchoue;
use App\Relais\ReglagesSmtp;
use Illuminate\Http\Exceptions\HttpResponseException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Mail;
use Throwable;

/**
 * CONTACT DE L'ÉDITEUR PAR LE RELAIS (11/12/2026). La mère dépose la demande d'un poste (message ou anomalie, pièce jointe facultative) ; le relais l'envoie par courriel
 * à l'adresse de SON .env (`RELAIS_CONTACT_EDITEUR`) : ni la mère ni le poste ne choisissent le destinataire, l'adresse ne voyage jamais vers eux.
 *
 * Mêmes barrières que les SMS : le secret de la mère (`x-mere`), la taille, la SIGNATURE du corps exact (`x-signature: sha256=<HMAC-SHA256, clé = RELAIS_SECRET_MERE>`),
 * PUIS un schéma FERMÉ (réplique du domaine : `accControlerChargeContact`). Aucune règle métier : le relais transporte. Envoi par la messagerie du panneau quand elle est
 * réglée, sinon par la messagerie du .env (MAIL_*) ; `log` et `array` hors essai n'envoient rien et sont refusés en le disant.
 *
 * RIEN N'EST GARDÉ du contenu : ni objet, ni texte, ni pièce, ni adresse en clair. Le journal (`relais_audit`) porte l'identifiant de la demande, sa taille et la présence
 * d'une pièce ; il sert aussi à reconnaître un REJEU (même identifiant : réponse « déjà envoyée », aucun second courriel).
 */
class ContactEditeurController extends Controller
{
    /** Les clés EXACTES de la demande, et la longueur maximale de chaque texte (les mêmes que le domaine, `accContactLongueursMax`). */
    public const LONGUEURS = [
        'id' => 64, 'reference' => 32, 'type' => 16, 'objet' => 200, 'description' => 10000, 'etapes' => 5000, 'module' => 60,
        'auteur' => 120, 'clinique' => 200, 'logiciel' => 60, 'version' => 40, 'poste' => 80, 'date' => 10,
    ];

    public const FACULTATIFS = ['etapes', 'module'];

    /** Les formats admis pour la pièce jointe, reconnus sur les octets (signature de début de fichier). */
    public const FORMATS = ['application/pdf' => '%PDF-', 'image/jpeg' => "\xFF\xD8\xFF", 'image/png' => "\x89PNG\r\n\x1A\n"];

    private function refus(int $statut, string $code, string $motif, string $geste = ''): never
    {
        DB::table('relais_audit')->insert(['quand' => (int) (microtime(true) * 1000), 'acteur' => 'mere', 'action' => 'contact_editeur_refuse', 'detail' => $code]);
        throw new HttpResponseException(response()->json(['code' => $code, 'motif' => $motif] + ($geste !== '' ? ['geste' => $geste] : []), $statut));
    }

    /** « a***@domaine » : de quoi reconnaître la destination au journal, pas de quoi la réutiliser. */
    private static function masquer(string $a): string
    {
        return RecuperationController::masquer($a);
    }

    /** Défauts de forme de la demande (liste vide : conforme). @return list<string> */
    public static function valider(mixed $j): array
    {
        if (! is_array($j) || array_keys($j) !== ['contact'] || ! is_array($j['contact'])) {
            return ['le corps doit porter « contact » seul'];
        }
        $c = $j['contact'];
        $attendues = [...array_keys(self::LONGUEURS), 'piece'];
        $d = [];
        if (array_diff(array_keys($c), $attendues) !== [] || array_diff($attendues, array_keys($c)) !== []) {
            return ['la demande ne porte pas exactement les champs attendus'];
        }
        foreach (self::LONGUEURS as $k => $max) {
            $v = $c[$k];
            if ($v === null && in_array($k, self::FACULTATIFS, true)) {
                continue;
            }
            if (! is_string($v) || mb_strlen($v) > $max || (trim($v) === '' && ! in_array($k, [...self::FACULTATIFS, 'auteur'], true))) {
                $d[] = "champ « $k » absent, vide ou trop long";
            }
        }
        if (! is_string($c['id']) || ! preg_match('/^[A-Za-z0-9_-]{8,64}$/', $c['id'])) {
            $d[] = 'identifiant illisible';
        }
        if (! in_array($c['type'], ['message', 'anomalie'], true)) {
            $d[] = 'nature inconnue';
        }
        if (! is_string($c['date']) || ! preg_match('/^\d{4}-\d{2}-\d{2}$/', $c['date'])) {
            $d[] = 'date illisible';
        }
        $p = $c['piece'];
        if ($p !== null) {
            if (! is_array($p) || array_diff(array_keys($p), ['nom', 'mime', 'b64']) !== [] || ! is_string($p['nom'] ?? null) || ! is_string($p['mime'] ?? null) || ! is_string($p['b64'] ?? null)) {
                $d[] = 'pièce jointe mal formée';
            } elseif ($p['nom'] === '' || mb_strlen($p['nom']) > 200 || ! array_key_exists($p['mime'], self::FORMATS)) {
                $d[] = 'pièce jointe : nom ou format non admis';
            } else {
                $octets = base64_decode($p['b64'], true);
                if ($octets === false || $octets === '') {
                    $d[] = 'pièce jointe illisible';
                } elseif (strlen($octets) > (int) config('relais.contact.piece_octets_max', 2097152)) {
                    $d[] = 'pièce jointe trop lourde';
                } elseif (! str_starts_with($octets, self::FORMATS[$p['mime']])) {
                    $d[] = 'le contenu de la pièce jointe ne correspond pas à son format';
                }
            }
        }

        return $d;
    }

    /** `POST /mere/contact-editeur` : transmettre une demande par courriel. Idempotent par identifiant. */
    public function deposer(Request $r): JsonResponse
    {
        // L'autorisation précède la validation : secret, taille, signature, PUIS le JSON.
        $secret = (string) config('relais.secret_mere');
        if ($secret === '' || ! hash_equals($secret, (string) $r->header('x-mere'))) {
            throw new HttpResponseException(response()->json(['code' => 'mere_requise', 'motif' => ''], 403));
        }
        $corps = (string) $r->getContent();
        if (strlen($corps) > (int) config('relais.contact.octets_max', 3145728)) {
            $this->refus(413, 'corps_trop_gros', 'La demande dépasse la taille permise (pièce jointe trop lourde).', 'Joindre un fichier plus léger');
        }
        if (! hash_equals('sha256='.hash_hmac('sha256', $corps, $secret), (string) $r->header('x-signature'))) {
            $this->refus(401, 'signature_invalide', 'La signature du corps ne correspond pas : demande refusée.');
        }
        $json = json_decode($corps, true);
        $defauts = self::valider($json);
        if ($defauts !== []) {
            $this->refus(422, 'contact_invalide', 'Demande non conforme au schéma : '.implode(' ; ', array_slice($defauts, 0, 5)).'.', 'Mettre à jour le poste et la mère');
        }
        $c = $json['contact'];
        // Rejeu (le poste n'a pas reçu la réponse et réessaie) : déjà envoyée, rien ne repart.
        $deja = DB::table('relais_audit')->where('action', 'contact_editeur_envoye')->where('detail', 'like', $c['id'].' %')->exists();
        if ($deja) {
            return response()->json(['envoye' => true, 'rejeu' => true]);
        }
        $a = mb_strtolower(trim((string) config('relais.contact.editeur')));
        if (! filter_var($a, FILTER_VALIDATE_EMAIL)) {
            $this->refus(409, 'contact_non_configure', 'L’adresse de l’éditeur n’est pas renseignée sur le relais : la demande attend sur le poste.', 'Renseigner RELAIS_CONTACT_EDITEUR dans le .env du relais');
        }
        $octets = is_array($c['piece']) ? base64_decode($c['piece']['b64'], true) : null;
        $mail = new ContactEditeurMail($c, $octets === false ? null : $octets);
        try {
            if (ReglagesSmtp::configure()) {
                ReglagesSmtp::envoyer($a, $mail);
            } else {
                $defaut = (string) config('mail.default');
                if (in_array($defaut, ['log', ''], true)) {
                    $this->refus(409, 'smtp_non_configure', 'Aucune messagerie n’est réglée sur le relais (panneau ou MAIL_* du .env) : la demande attend sur le poste.', 'Régler la messagerie du relais');
                }
                try {
                    Mail::to($a)->sendNow($mail);
                } catch (Throwable $e) {
                    throw ReglagesSmtp::classer($e);
                }
            }
        } catch (EnvoiEchoue $e) {
            DB::table('relais_audit')->insert(['quand' => (int) (microtime(true) * 1000), 'acteur' => 'mere', 'action' => 'contact_editeur_echec', 'detail' => $c['id'].' '.$e->etape]);

            return response()->json(['code' => 'envoi_echoue', 'motif' => ReglagesSmtp::ETAPES[$e->etape] ?? 'Envoi impossible.', 'etape' => $e->etape], 502);
        }
        $piece = is_string($octets) ? 'pièce '.strlen($octets).' o' : 'sans pièce';
        DB::table('relais_audit')->insert([
            'quand' => (int) (microtime(true) * 1000), 'acteur' => 'mere', 'action' => 'contact_editeur_envoye',
            'detail' => $c['id'].' ; '.strlen($corps).' o ; '.$piece.' ; vers '.self::masquer($a),
        ]);

        return response()->json(['envoye' => true, 'rejeu' => false]);
    }
}
