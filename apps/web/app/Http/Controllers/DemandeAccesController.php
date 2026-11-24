<?php

namespace App\Http\Controllers;

use Illuminate\Http\Exceptions\HttpResponseException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/**
 * LA DEMANDE D'ACCÈS PAR LE RELAIS (Direction, 24/11/2026 : « FAUT CRÉER CES ROUTES » ; canal : packages/sync_dart/lib/src/demande_acces.dart ;
 * docs/modifications/demande-acces-par-le-relais-24-11.md).
 *
 * Un poste NON rattaché (ni jeton d'appareil, ni clé de clinique) dépose au relais une enveloppe chiffrée POUR LA MÈRE avec la clé publique du canal d'accès que la mère a publiée
 * ici ; la mère la relève (secret `x-mere`) et publie une réponse chiffrée POUR CE POSTE. Le relais reste OPAQUE : il ne détient aucune clé privée, ne déchiffre rien, n'applique
 * aucune règle de gestion (identifiant pris, rôle, approbation : tout se décide à la mère). Il borne seulement : schéma FERMÉ, tailles, cadence par adresse, plafond des demandes
 * en attente, une seule demande en attente par poste, expiration, et il ne LISTE jamais une demande sans le secret de la mère (pas d'énumération : une demande inconnue et un jeton
 * faux reçoivent la même réponse).
 *
 * Les bornes viennent des RÉGLAGES DATÉS de la mère (validité, plafond, cadence, taille du chiffré), publiés avec la clé : aucune valeur de gestion n'est écrite ici. Tant que la mère
 * n'a rien publié, le canal est fermé (refus nommé `canal_acces_ferme`).
 */
class DemandeAccesController extends Controller
{
    private const B64U = '/^[A-Za-z0-9_-]+$/';

    // --- erreurs nommées ---------------------------------------------------------------------------------
    private function refus(int $statut, string $code, string $motif, string $geste): never
    {
        throw new HttpResponseException(response()->json(['code' => $code, 'motif' => $motif, 'geste' => $geste], $statut));
    }

    private function maintenant(): int
    {
        return (int) (microtime(true) * 1000);
    }

    private function exigerMere(Request $r): void
    {
        $secret = (string) config('relais.secret_mere');
        if ($secret === '' || ! hash_equals($secret, (string) $r->header('x-mere'))) {
            $this->refus(403, 'mere_requise', 'Réservé à la mère de la clinique.', 'Vérifier le secret de la mère (RELAIS_SECRET_MERE)');
        }
    }

    private function meta(string $k): ?string
    {
        return DB::table('relais_meta')->where('k', $k)->value('v');
    }

    /** La clé publiée par la mère et ses réglages (validité, plafond, cadence, taille), ou le refus nommé : sans publication, le canal est fermé. */
    public static function publication(): ?array
    {
        $brut = DB::table('relais_meta')->where('k', 'acces_publication')->value('v');
        $p = is_string($brut) ? json_decode($brut, true) : null;

        return is_array($p) ? $p : null;
    }

    private function publicationOuRefus(): array
    {
        $p = self::publication();
        if ($p === null) {
            $this->refus(503, 'canal_acces_ferme', 'La clinique n’a pas encore ouvert la demande d’accès par ce relais.', 'Demander à l’administrateur de démarrer la mère avec ce relais, ou saisir l’adresse de la mère en réseau local');
        }

        return $p;
    }

    /** Le corps, lu seulement s'il tient dans la taille maximale (réglage du relais) : un corps trop gros est refusé sans être décodé. */
    private function corps(Request $r): array
    {
        if (strlen((string) $r->getContent()) > (int) config('relais.acces_corps_octets_max')) {
            $this->refus(413, 'enveloppe_trop_grosse', 'Enveloppe de demande d’accès trop grosse.', 'Mettre le poste à jour');
        }
        $j = json_decode((string) $r->getContent(), true);
        if (! is_array($j)) {
            $this->refus(422, 'enveloppe_invalide', 'Enveloppe de demande d’accès mal formée.', 'Mettre le poste à jour');
        }

        return $j;
    }

    private static function b64u(mixed $v, int $min, int $max): bool
    {
        return is_string($v) && strlen($v) >= $min && strlen($v) <= $max && preg_match(self::B64U, $v) === 1;
    }

    /**
     * SCHÉMA FERMÉ d'une enveloppe de poste : exactement ces champs, chacun à sa forme ; le chiffré borné par la taille publiée par la mère. Le `kid` doit être celui de la clé publiée :
     * sinon le poste chiffre pour une autre clinique (ou une clé périmée), refus nommé `CLINIQUE_NON_RECONNUE` (le poste reprend alors la clé en vigueur).
     */
    private function enveloppePoste(array $j, array $pub): array
    {
        $attendus = ['v', 'kid', 'id', 'poste', 'cle_poste', 'iv', 'ct', 'jeton'];
        $cles = array_keys($j);
        sort($cles);
        $tries = $attendus;
        sort($tries);
        if ($cles !== $tries) {
            $this->refus(422, 'enveloppe_invalide', 'Enveloppe de demande d’accès mal formée (champs inattendus ou manquants).', 'Mettre le poste à jour');
        }
        $taille = (int) ($pub['reglages']['taille_max_chiffre'] ?? 0);
        if (is_string($j['ct']) && strlen($j['ct']) > $taille) {
            $this->refus(413, 'enveloppe_trop_grosse', 'Enveloppe de demande d’accès trop grosse.', 'Mettre le poste à jour');
        }
        $ok = $j['v'] === ($pub['v'] ?? null)
            && is_string($j['id']) && preg_match('/^[0-9a-fA-F-]{8,64}$/', $j['id']) === 1
            && is_string($j['poste']) && preg_match('/^[0-9a-zA-Z-]{8,64}$/', $j['poste']) === 1
            && self::b64u($j['cle_poste'], 43, 43) && self::b64u($j['iv'], 16, 16) && self::b64u($j['ct'], 22, $taille) && self::b64u($j['jeton'], 43, 43)
            && is_string($j['kid']);
        if (! $ok) {
            $this->refus(422, 'enveloppe_invalide', 'Enveloppe de demande d’accès mal formée.', 'Mettre le poste à jour');
        }
        if (! hash_equals((string) ($pub['kid'] ?? ''), $j['kid'])) {
            $this->refus(409, 'CLINIQUE_NON_RECONNUE', 'Cette demande est chiffrée pour une autre clé que celle de la clinique.', 'Renvoyer la demande : le poste reprend la clé en vigueur');
        }

        return $j;
    }

    /** La ligne d'une demande, seulement pour qui présente son JETON de suivi ; une demande inconnue et un jeton faux rendent le MÊME refus (pas d'énumération). */
    private function demandeDuPoste(mixed $id, mixed $jeton): object
    {
        $d = is_string($id) && strlen($id) <= 64 ? DB::table('relais_demandes_acces')->where('id', $id)->first() : null;
        $attendu = $d ? $d->jeton_hash : str_repeat('0', 64);
        $ok = hash_equals($attendu, hash('sha256', is_string($jeton) ? $jeton : ''));
        if (! $d || ! $ok) {
            $this->refus(404, 'demande_inconnue', 'Demande d’accès inconnue de ce relais.', 'Renvoyer la demande depuis le poste');
        }

        return $d;
    }

    /** Ce qui compte dans le PLAFOND : les demandes ni closes ni échues. */
    private function enAttente()
    {
        return DB::table('relais_demandes_acces')->where('finale', false)->where('expire_le', '>', $this->maintenant());
    }

    // =====================================================================================================
    // ROUTES DU POSTE (sans compte, bornées par adresse)
    // =====================================================================================================

    /** GET /acces/cle : la clé PUBLIQUE du canal d'accès et l'empreinte lisible de la clinique, telles que la mère les a publiées. */
    public function cle(): JsonResponse
    {
        $p = $this->publicationOuRefus();

        return response()->json(['v' => $p['v'], 'kid' => $p['kid'], 'cle' => $p['cle'], 'empreinte' => $p['empreinte']]);
    }

    /** POST /acces : DÉPOSER une demande. Rejouée (même identifiant, même jeton) : rien n'est réécrit. */
    public function deposer(Request $r): JsonResponse
    {
        $pub = $this->publicationOuRefus();
        $j = $this->enveloppePoste($this->corps($r), $pub);
        $t = $this->maintenant();

        return DB::transaction(function () use ($j, $pub, $t) {
            $existe = DB::table('relais_demandes_acces')->where('id', $j['id'])->lockForUpdate()->first();
            if ($existe) {
                // ANTI-REJEU : la même enveloppe (ou un renvoi du même poste) ne crée rien ; un autre jeton sur cet identifiant est refusé.
                if (! hash_equals($existe->jeton_hash, hash('sha256', $j['jeton'])) || $existe->poste !== $j['poste']) {
                    $this->refus(409, 'identifiant_demande_pris', 'Cet identifiant de demande est déjà pris.', 'Déposer une nouvelle demande depuis le poste');
                }

                return response()->json(['transmis' => true, 'rejeu' => true]);
            }
            if ($this->enAttente()->where('poste', $j['poste'])->exists()) {
                $this->refus(409, 'DEMANDE_DEJA_EN_ATTENTE', 'Ce poste a déjà une demande d’accès en attente.', 'Attendre la décision, ou annuler la demande en cours');
            }
            if ($this->enAttente()->count() >= (int) $pub['reglages']['max_en_attente']) {
                $this->refus(429, 'TROP_DE_DEMANDES', 'Trop de demandes d’accès attendent déjà une décision à la clinique.', 'Réessayer plus tard, ou prévenir l’administrateur');
            }
            $env = $j;
            unset($env['jeton']);
            $texte = json_encode($env, JSON_UNESCAPED_SLASHES);
            DB::table('relais_demandes_acces')->insert([
                'id' => $j['id'], 'poste' => $j['poste'], 'jeton_hash' => hash('sha256', $j['jeton']), 'requete' => $texte, 'requete_n' => 1, 'releve_n' => 0,
                'octets' => strlen($texte), 'cree_le' => $t, 'maj_le' => $t, 'expire_le' => $t + (int) $pub['reglages']['validite_heures'] * 3600000,
            ]);

            return response()->json(['transmis' => true]);
        });
    }

    /** POST /acces/etat : où en est MA demande (jeton exigé) : relevée par la mère ou non, la dernière réponse chiffrée pour moi, échue ou non. */
    public function etat(Request $r): JsonResponse
    {
        $j = $this->corps($r);
        $d = $this->demandeDuPoste($j['id'] ?? null, $j['jeton'] ?? null);
        $reponse = $d->reponse === null ? null : json_decode($d->reponse, true);

        return response()->json([
            'transmis' => true,
            'relevee' => (int) $d->releve_n >= 1,
            'reponse' => isset($reponse['ct']) ? $reponse : null,
            'erreur' => $reponse['erreur'] ?? null,
            'finale' => (bool) $d->finale,
            'expiree' => ! $d->finale && (int) $d->expire_le <= $this->maintenant(),
            'expire_le' => (int) $d->expire_le,
        ]);
    }

    /** POST /acces/annuler : une enveloppe `annuler` chiffrée pour la mère (jeton exigé). Jamais relevée : la demande se clôt ici, la mère n'en saura rien. */
    public function annuler(Request $r): JsonResponse
    {
        $pub = $this->publicationOuRefus();
        $j = $this->enveloppePoste($this->corps($r), $pub);
        $d = $this->demandeDuPoste($j['id'], $j['jeton']);
        if ($d->poste !== $j['poste']) {
            $this->refus(404, 'demande_inconnue', 'Demande d’accès inconnue de ce relais.', 'Renvoyer la demande depuis le poste');
        }
        if ($d->finale) {
            $this->refus(409, 'DEMANDE_CLOSE', 'Cette demande d’accès est déjà close.', 'Déposer une nouvelle demande');
        }
        $t = $this->maintenant();
        if ((int) $d->releve_n === 0) {
            DB::table('relais_demandes_acces')->where('id', $d->id)->update(['requete' => null, 'finale' => true, 'maj_le' => $t, 'octets' => 0]);

            return response()->json(['transmis' => true, 'annulee' => true]);
        }
        $env = $j;
        unset($env['jeton']);
        $texte = json_encode($env, JSON_UNESCAPED_SLASHES);
        if ($d->requete !== null && hash_equals($d->requete, $texte)) {
            return response()->json(['transmis' => true, 'rejeu' => true]);
        }
        DB::table('relais_demandes_acces')->where('id', $d->id)->update([
            'requete' => $texte, 'requete_n' => (int) $d->requete_n + 1, 'maj_le' => $t, 'octets' => strlen($texte) + strlen((string) $d->reponse),
        ]);

        return response()->json(['transmis' => true]);
    }

    // =====================================================================================================
    // ROUTES DE LA MÈRE (x-mere)
    // =====================================================================================================

    /** POST /mere/acces/cle : la mère publie (ou rafraîchit) la clé PUBLIQUE du canal, son empreinte lisible et les réglages datés en vigueur. Schéma fermé. */
    public function publier(Request $r): JsonResponse
    {
        $this->exigerMere($r);
        $j = $this->corps($r);
        $g = $j['reglages'] ?? null;
        $entiers = ['validite_heures', 'max_en_attente', 'par_minute', 'taille_max_chiffre'];
        $ok = is_array($g) && count(array_diff(array_keys($j), ['v', 'kid', 'cle', 'empreinte', 'reglages'])) === 0 && count($j) === 5
            && is_string($j['v']) && preg_match('/^[a-z0-9]{1,16}$/', $j['v']) === 1
            && is_string($j['kid']) && preg_match('/^[0-9a-f]{16}$/', $j['kid']) === 1
            && self::b64u($j['cle'], 43, 43)
            && is_string($j['empreinte']) && preg_match('/^[0-9A-F]{4}(-[0-9A-F]{4}){3}$/', $j['empreinte']) === 1
            && count(array_diff(array_keys($g), $entiers)) === 0 && count($g) === count($entiers);
        foreach ($entiers as $k) {
            $ok = $ok && is_int($g[$k] ?? null) && $g[$k] >= 1;
        }
        if ($ok && $g['taille_max_chiffre'] > (int) config('relais.acces_corps_octets_max')) {
            $this->refus(422, 'taille_incompatible', 'La taille maximale du chiffré dépasse la taille maximale d’un corps admise par ce relais.', 'Augmenter RELAIS_ACCES_CORPS_OCTETS_MAX dans le .env du relais');
        }
        if (! $ok) {
            $this->refus(422, 'publication_invalide', 'Publication de la clé du canal d’accès mal formée.', 'Mettre la mère à jour');
        }
        $texte = json_encode($j, JSON_UNESCAPED_SLASHES);
        $avant = $this->meta('acces_publication');
        if ($avant !== $texte) {
            DB::table('relais_meta')->updateOrInsert(['k' => 'acces_publication'], ['v' => $texte]);
            DB::table('relais_audit')->insert(['quand' => $this->maintenant(), 'acteur' => 'mere', 'action' => 'acces_cle_publiee', 'detail' => 'empreinte '.$j['empreinte']]);
        }

        return response()->json(['ok' => true, 'empreinte' => $j['empreinte']]);
    }

    /** GET /mere/acces/releve : les requêtes non relevées (dépôts, annulations), les plus anciennes d'abord, bornées. */
    public function releve(Request $r): JsonResponse
    {
        $this->exigerMere($r);
        $limite = max(1, min(50, (int) $r->query('limite', 20)));
        $rows = DB::table('relais_demandes_acces')->whereNotNull('requete')->whereColumn('requete_n', '>', 'releve_n')->orderBy('maj_le')->limit($limite)
            ->get(['id', 'poste', 'requete_n', 'requete']);

        return response()->json(['demandes' => $rows->map(fn ($d) => ['id' => $d->id, 'poste' => $d->poste, 'n' => (int) $d->requete_n, 'enveloppe' => json_decode($d->requete, true)])->values()]);
    }

    /** POST /mere/acces/reponse : la mère accuse la requête de rang `n` et publie une réponse chiffrée POUR LE POSTE (ou un code de refus du canal), et dit si le cycle est clos. */
    public function repondre(Request $r): JsonResponse
    {
        $this->exigerMere($r);
        $pub = $this->publicationOuRefus();
        $j = $this->corps($r);
        $d = is_string($j['id'] ?? null) ? DB::table('relais_demandes_acces')->where('id', $j['id'])->first() : null;
        if (! $d) {
            $this->refus(404, 'demande_inconnue', 'Demande d’accès inconnue de ce relais.', 'Rien à faire : elle a été nettoyée');
        }
        $n = $j['n'] ?? 0;
        if (! is_int($n) || $n < 0 || $n > (int) $d->requete_n) {
            $this->refus(422, 'rang_invalide', 'Rang de requête invalide.', 'Mettre la mère à jour');
        }
        $maj = ['releve_n' => max((int) $d->releve_n, $n), 'maj_le' => $this->maintenant()];
        if ($maj['releve_n'] >= (int) $d->requete_n) {
            $maj['requete'] = null;
        }
        if (array_key_exists('reponse', $j)) {
            $e = $j['reponse'];
            $taille = (int) $pub['reglages']['taille_max_chiffre'];
            $ok = is_array($e) && count($e) === 5 && count(array_diff(array_keys($e), ['v', 'kid', 'id', 'iv', 'ct'])) === 0
                && $e['id'] === $d->id && is_string($e['v']) && is_string($e['kid']) && self::b64u($e['iv'], 16, 16) && self::b64u($e['ct'], 22, $taille);
            if (! $ok) {
                $this->refus(422, 'enveloppe_invalide', 'Réponse de la mère mal formée.', 'Mettre la mère à jour');
            }
            $maj['reponse'] = json_encode($e, JSON_UNESCAPED_SLASHES);
            $maj['reponse_n'] = (int) $d->reponse_n + 1;
        } elseif (array_key_exists('erreur', $j)) {
            if (! is_string($j['erreur']) || preg_match('/^[A-Za-z_]{1,40}$/', $j['erreur']) !== 1) {
                $this->refus(422, 'enveloppe_invalide', 'Code de refus mal formé.', 'Mettre la mère à jour');
            }
            $maj['reponse'] = json_encode(['erreur' => $j['erreur']]);
            $maj['reponse_n'] = (int) $d->reponse_n + 1;
        }
        if (($j['finale'] ?? false) === true) {
            $maj['finale'] = true;
            // Le poste a encore le temps de LIRE la décision (et de s'appairer) : la ligne vit au moins une validité de plus.
            $maj['expire_le'] = max((int) $d->expire_le, $this->maintenant() + (int) $pub['reglages']['validite_heures'] * 3600000);
        }
        $maj['octets'] = strlen((string) (array_key_exists('requete', $maj) ? $maj['requete'] : $d->requete)) + strlen((string) ($maj['reponse'] ?? $d->reponse));
        DB::table('relais_demandes_acces')->where('id', $d->id)->update($maj);

        return response()->json(['ok' => true]);
    }
}
