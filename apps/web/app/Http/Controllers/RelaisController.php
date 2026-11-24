<?php

namespace App\Http\Controllers;

use App\Relais\Synchro\Boites;
use App\Relais\Synchro\Historique;
use App\Relais\Synchro\ListeBlanche;
use App\Relais\Synchro\Reglages;
use App\Relais\Synchro\Silences;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Http\Exceptions\HttpResponseException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use App\Relais\Format;
use App\Relais\IndicateursClinique;
use Illuminate\Support\Facades\DB;

/**
 * LE RELAIS EN LIGNE — opaque (ADR-0005, spec §12-13).
 *
 * Contrat : packages/sync/banc/relais.js (implémentation de référence, éprouvée par le banc).
 * Ce contrôleur n'importe AUCUNE fonction de chiffrement et ne détient aucune clé : il stocke des enveloppes
 * dont il ne voit que l'appareil, le sens, le rang et la taille. Il ne contacte JAMAIS la mère : c'est elle
 * qui vient le relever (cPanel mutualisé : ni WebSocket, ni démon).
 */
class RelaisController extends Controller
{
    // --- erreurs nommées --------------------------------------------------------------
    private function refus(int $statut, string $code, string $motif = '', array $plus = []): never
    {
        throw new HttpResponseException(response()->json(['code' => $code, 'motif' => $motif] + $plus, $statut));
    }

    private function estMere(Request $r): bool
    {
        $secret = (string) config('relais.secret_mere');

        return $secret !== '' && hash_equals($secret, (string) $r->header('x-mere'));
    }

    private function exigerMere(Request $r): void
    {
        if (! $this->estMere($r)) {
            $this->refus(403, 'mere_requise');
        }
    }

    private function appareil(Request $r): object
    {
        if (! preg_match('/^Bearer ([^.]+)\.(.+)$/', (string) $r->header('Authorization'), $m)) {
            $this->refus(401, 'jeton_invalide', 'Jeton absent.');
        }
        $a = DB::table('relais_appareils')->where('uuid', $m[1])->first();
        if (! $a || ! hash_equals($a->jeton_hash, hash('sha256', $m[2]))) {
            $this->refus(401, 'jeton_invalide', 'Jeton invalide.');
        }
        if ($a->etat === 'revoque') {
            $this->refus(401, 'appareil_revoque', 'Appareil révoqué.');
        }

        return $a;
    }

    private function meta(string $k): ?string
    {
        return DB::table('relais_meta')->where('k', $k)->value('v');
    }

    private function poserMeta(string $k, string $v): void
    {
        DB::table('relais_meta')->updateOrInsert(['k' => $k], ['v' => $v]);
    }

    private function lister(string $dir, string $appareil, int $depuisN, int $limite): array
    {
        $rows = DB::table('relais_enveloppes')
            ->where('dir', $dir)->where('appareil', $appareil)->where('n', '>', $depuisN)
            ->orderBy('n')->limit($limite)
            ->get(['rid', 'id', 'appareil', 'dir', 'n', 'nonce', 'ct']);
        /* ADR-0010 : le PLANCHER d'une boîte nettoyée (dernier rang retiré, déjà accusé) : un lecteur qui part d'avant sait que ce n'est pas un trou. */
        $plancher = (int) DB::table('relais_accuses')->where('appareil', $appareil)->where('dir', $dir)->value('plancher_n');

        return ['env' => $rows, 'fin' => $rows->count() < $limite, 'plancher_n' => $plancher];
    }

    // --- la mère déclare un code d'appairage (par son hachage) ------------------------------
    public function code(Request $r): JsonResponse
    {
        $this->exigerMere($r);
        /* Le profil et la fonction ne sont qu'une ÉTIQUETTE d'affichage déclarée par la mère (E1600) : le relais n'en tire aucun droit et n'en contrôle
           pas la valeur. L'autorité est la table de la mère, relue à chaque dépôt. */
        $profil = $r->input('profil');
        $fonction = $r->input('fonction');
        $expire = $r->input('expire_le');
        /* 24/11/2026 : un corps sans empreinte (`{}`) répondait {ok:true} et ne posait AUCUN code utilisable : la mère croyait avoir déclaré un code que personne ne pouvait appairer. L'empreinte
           (SHA-256 du code, 64 caractères hexadécimaux) est exigée ; sinon refus nommé, rien n'est écrit. */
        $hash = $r->input('hash');
        if (! is_string($hash) || ! preg_match('/^[0-9a-f]{64}$/', $hash)) {
            $this->refus(422, 'hash_invalide', 'Le code d\'appairage doit être déclaré par son empreinte SHA-256 (64 caractères hexadécimaux).', ['geste' => 'Générer un nouveau code à la console de la mère']);
        }
        DB::table('relais_codes')->insertOrIgnore([
            'hash' => $hash, 'utilise' => false, 'cree' => (int) (microtime(true) * 1000),
            'expire_le' => is_numeric($expire) && (int) $expire > 0 ? (int) $expire : null,
            'profil' => is_string($profil) && $profil !== '' ? mb_substr($profil, 0, 32) : null,
            'fonction' => is_string($fonction) && $fonction !== '' ? mb_substr($fonction, 0, 32) : null,
        ]);

        return response()->json(['ok' => true]);
    }

    // --- un appareil s'appaire : code à usage unique -> jeton --------------------------------
    public function appairage(Request $r): JsonResponse
    {
        $hash = hash('sha256', (string) $r->input('code'));
        $c = DB::table('relais_codes')->where('hash', $hash)->first();
        if (! $c) {
            $this->refus(403, 'code_invalide', 'Code inconnu.');
        }
        if ($c->utilise) {
            $this->refus(403, 'code_utilise', 'Code déjà utilisé.');
        }
        if (($c->coupe_le ?? null) !== null) {
            $this->refus(403, 'code_coupe', 'Ce code a été coupé au panneau du relais.', ['geste' => 'Demander un nouveau code à la console de la mère']);
        }
        if ($c->expire_le !== null && (int) (microtime(true) * 1000) > (int) $c->expire_le) {
            $this->refus(403, 'code_expire', 'Ce code a expiré : demander un nouveau code à la console de la mère.');
        }
        $uuid = (string) $r->input('uuid');
        if ($uuid === '') {
            $this->refus(422, 'uuid_invalide', 'Identifiant d\'appareil absent.');
        }
        // Un appareil déjà appairé ne reprend pas un autre code : sa fonction ne change qu'avec un NOUVEL appareil (révocation puis nouvel appairage).
        if (DB::table('relais_appareils')->where('uuid', $uuid)->exists()) {
            $this->refus(409, 'appareil_deja_appaire', 'Cet appareil est déjà appairé : pour changer sa fonction, le révoquer puis l\'appairer avec un nouveau code.');
        }
        $secret = bin2hex(random_bytes(24));
        DB::transaction(function () use ($hash, $uuid, $secret, $c) {
            DB::table('relais_codes')->where('hash', $hash)->update(['utilise' => true, 'utilise_le' => (int) (microtime(true) * 1000)]);
            DB::table('relais_appareils')->insert(['uuid' => $uuid, 'jeton_hash' => hash('sha256', $secret), 'etat' => 'actif', 'profil' => $c->profil, 'fonction' => $c->fonction]);
        });

        return response()->json(['jeton' => $uuid.'.'.$secret]);
    }

    // --- dépôt d'une enveloppe : idempotent par id, rang unique par (appareil, sens) -------------------
    public function depot(Request $r): JsonResponse
    {
        $e = (array) $r->input('enveloppe');
        /* L'AUTORISATION AVANT LA VALIDATION : on ne dit rien de la forme d'une enveloppe à qui n'a pas le droit
           de la déposer (le même refus, quel que soit le contenu). */
        $dir = is_string($e['dir'] ?? null) ? $e['dir'] : '';
        $appareilCible = is_string($e['appareil'] ?? null) ? $e['appareil'] : '';
        if ($this->estMere($r)) {
            /* ADR-0006 : la mère de retour publie dans SON journal pair (appareil « mere »), jamais dans celui d'un autre ; PRD relais consultable : elle publie aussi la copie consolidée (appareil « mere », sens « copie »). */
            if (! (in_array($dir, ['vers_mobile', 'journal'], true) || (in_array($dir, ['pair', 'copie'], true) && $appareilCible === 'mere'))) {
                $this->refus(403, 'depot_interdit', 'Sens inconnu.');
            }
        } else {
            $a = $this->appareil($r);
            /* ADR-0006 : un appareil dépose dans sa propre boîte vers la mère OU dans son PROPRE journal « pair » (lu par les autres appareils, jamais écrit par eux). */
            /* PRD relais consultable : la COPIE chiffrée de ses fiches (sens « copie »), lue par le seul superadmin du panneau, dans le navigateur. */
            if (! in_array($dir, ['vers_mere', 'pair', 'copie'], true) || $appareilCible !== $a->uuid) {
                $this->refus(403, 'depot_interdit', 'Un appareil ne dépose que dans sa propre boîte vers la mère, dans son propre journal pair ou dans sa propre copie.');
            }
        }
        foreach (['id', 'appareil', 'dir', 'nonce', 'ct'] as $champ) {
            if (! isset($e[$champ]) || ! is_string($e[$champ])) {
                $this->refus(422, 'enveloppe_invalide', "Champ manquant : $champ");
            }
        }
        if (! isset($e['n']) || ! is_int($e['n']) || $e['n'] < 1) {
            $this->refus(422, 'enveloppe_invalide', 'Rang invalide.');
        }
        $deja = DB::table('relais_enveloppes')->where('id', $e['id'])->first(['rid']);
        if ($deja) {
            // Lot I : un RENVOI (même id) est compté pour le panneau, sans rien écrire d'autre.
            Boites::noter($e['appareil'], $e['dir'], Boites::RENVOI);

            return response()->json(['rid' => $deja->rid, 'rejeu' => true]);
        }
        /* ADR-0010 : une enveloppe a une TAILLE MAXIMALE et une boîte un QUOTA (octets en attente, non accusés). Refus nommés, rien d'écrit : l'émetteur garde son enveloppe et
           redéposera quand la boîte se videra (un hébergement mutualisé a un espace borné). Le jugement porte sur la taille, jamais sur le contenu. */
        $taille = strlen($e['ct']);
        $boite = in_array($e['dir'], ['vers_mere', 'vers_mobile'], true); // le journal de la mère, les journaux pair et les copies ne sont pas des boîtes : jamais bornés ici
        if ($boite && $taille > (int) config('relais.enveloppe_octets_max')) {
            Boites::noter($e['appareil'], $e['dir'], 'enveloppe_trop_grosse');
            $this->refus(413, 'enveloppe_trop_grosse', 'Cette enveloppe dépasse la taille maximale acceptée par le relais.', ['geste' => 'Réduire la taille des tranches (réglage sync.trancheRelaisFileul de la mère)']);
        }
        $accuse = $boite ? (int) DB::table('relais_accuses')->where('appareil', $e['appareil'])->where('dir', $e['dir'])->value('n') : 0;
        $enAttente = $boite ? (int) DB::table('relais_enveloppes')->where('appareil', $e['appareil'])->where('dir', $e['dir'])->where('n', '>', $accuse)->sum('taille') : 0;
        if ($boite && $enAttente + $taille > (int) config('relais.quota_boite_octets')) {
            Boites::noter($e['appareil'], $e['dir'], 'quota_depasse');
            $this->refus(413, 'quota_depasse', 'La boîte de cet appareil au relais est pleine : ce qui est en attente n\'a pas encore été relevé.', ['geste' => 'Laisser l\'appareil (ou la mère) relever sa boîte ; le dépôt repartira seul']);
        }
        try {
            $rid = DB::table('relais_enveloppes')->insertGetId([
                'id' => $e['id'], 'appareil' => $e['appareil'], 'dir' => $e['dir'], 'n' => $e['n'],
                'nonce' => $e['nonce'], 'ct' => $e['ct'], 'taille' => strlen($e['ct']),
                'recu' => (int) (microtime(true) * 1000),
            ], 'rid');
        } catch (UniqueConstraintViolationException) {
            Boites::noter($e['appareil'], $e['dir'], 'rang_deja_pris');
            $this->refus(409, 'rang_deja_pris', 'Ce rang est déjà occupé par une autre enveloppe.');
        }

        return response()->json(['rid' => $rid]);
    }

    // --- relève : la mère lit tout (vers_mere, journal) ; un appareil ne lit que SA boîte ---------
    public function releve(Request $r): JsonResponse
    {
        $dir = (string) $r->query('dir');
        $app = (string) $r->query('appareil');
        $n = (int) $r->query('depuis_n', 0);
        $lim = min((int) $r->query('limite', 50) ?: 50, 100);
        if ($this->estMere($r)) {
            if (! in_array($dir, ['vers_mere', 'journal', 'pair'], true)) {
                $this->refus(403, 'lecture_interdite');
            }

            return response()->json($this->lister($dir, $app, $n, $lim));
        }
        $a = $this->appareil($r);
        /* ADR-0006 : le journal « pair » de n'importe quel appareil appairé se lit par tout appareil appairé (même clinique) ; la boîte « vers_mobile » reste privée. */
        if ($dir === 'pair') {
            return response()->json($this->lister($dir, $app, $n, $lim));
        }
        if ($dir !== 'vers_mobile' || $app !== $a->uuid) {
            $this->refus(403, 'lecture_interdite', 'Un appareil ne lit que SA boîte.');
        }
        /* Lot RLS-SYNC : le relais note QUAND l'appareil a relevé sa boîte et JUSQU'À QUEL RANG il l'a relevée : le plus haut rang qu'il lui REMET (ou le `depuis_n` qu'il annonce, s'il est plus haut,
           par exemple après un retour de réseau). Un mobile qui a reçu ses enveloppes n'appelle plus la relève avant d'en attendre de nouvelles : mesurer le seul `depuis_n` laisserait
           toujours la dernière fournée « en attente ». Une heure et un rang : aucun contenu. Le rang ne recule jamais. */
        $liste = $this->lister($dir, $app, $n, $lim);
        $remis = $liste['env']->max('n');
        DB::table('relais_appareils')->where('uuid', $a->uuid)->update(['dernier_releve' => (int) (microtime(true) * 1000), 'releve_n' => max((int) $a->releve_n, $n, (int) $remis)]);

        return response()->json($liste);
    }

    /* ADR-0006 : les journaux pair existants (appareil, dernier rang), pour que chaque appareil sache quoi relever. Aucun contenu. */
    public function appareilsPair(Request $r): JsonResponse
    {
        if (! $this->estMere($r)) {
            $this->appareil($r);
        }
        $rows = DB::table('relais_enveloppes')->where('dir', 'pair')
            ->selectRaw('appareil as uuid, MAX(n) as max_n')->groupBy('appareil')->get();

        return response()->json(['appareils' => $rows]);
    }

    public function appareilsMere(Request $r): JsonResponse
    {
        $this->exigerMere($r);
        $rows = DB::table('relais_enveloppes')->where('dir', 'vers_mere')
            ->selectRaw('appareil as uuid, MAX(n) as max_n')->groupBy('appareil')->get();

        return response()->json(['appareils' => $rows]);
    }

    /** Lot G (24/11/2026) : les SILENCES OUVERTS par appareil (calculés par la tâche planifiée) et les délais en vigueur. Identifiants et dates seulement ; la mère seule. */
    public function silencesMere(Request $r): JsonResponse
    {
        $this->exigerMere($r);
        $seuils = [];
        foreach (array_keys(Silences::DEFAUTS) as $type) {
            $seuils[$type] = Silences::seuilMinutes($type);
        }

        return response()->json(['silences' => Silences::ouverts(), 'seuils_min' => $seuils]);
    }

    public function compteur(Request $r): JsonResponse
    {
        $a = $this->appareil($r);
        $max = DB::table('relais_enveloppes')->where('dir', 'vers_mobile')->where('appareil', $a->uuid)->max('n');
        // 24/11/2026 (message dédié du téléphone « mère coupée ») : un BOOLÉEN, le silence de la mère jugé sur le seuil réglé en base (le même que l'alerte « battement ») ; rien d'autre.
        $bt = DB::table('relais_meta')->where('k', 'battement')->value('v');
        $silencieuse = $bt === null || Format::maintenant() - (int) $bt > Reglages::seuilBattementMs();

        return response()->json(['max_n' => (int) $max, 'mere_silencieuse' => $silencieuse]);
    }

    /**
     * ADR-0010 : la mère ANNONCE jusqu'à quel rang une boîte a été relevée et appliquée (`vers_mere` : par elle ; `vers_mobile` : par l'appareil). Schéma fermé : un appareil, un sens
     * parmi deux, un rang entier ; le rang ne recule jamais. Le nettoyage planifié (`relais:nettoyer`) ne retire que ce qui est accusé.
     */
    public function accuse(Request $r): JsonResponse
    {
        $this->exigerMere($r);
        $appareil = $r->input('appareil');
        $dir = $r->input('dir');
        $n = $r->input('n');
        if (! is_string($appareil) || $appareil === '' || strlen($appareil) > 64 || ! in_array($dir, ['vers_mere', 'vers_mobile'], true) || ! is_int($n) || $n < 0
            || array_diff(array_keys($r->all()), ['appareil', 'dir', 'n']) !== []) {
            $this->refus(422, 'accuse_invalide', 'Un accusé porte un appareil, un sens (vers_mere ou vers_mobile) et un rang entier, rien d\'autre.');
        }
        $actuel = DB::table('relais_accuses')->where('appareil', $appareil)->where('dir', $dir)->first();
        if (! $actuel) {
            DB::table('relais_accuses')->insert(['appareil' => $appareil, 'dir' => $dir, 'n' => $n, 'plancher_n' => 0, 'maj' => (int) (microtime(true) * 1000)]);
        } elseif ($n > (int) $actuel->n) {
            DB::table('relais_accuses')->where('appareil', $appareil)->where('dir', $dir)->update(['n' => $n, 'maj' => (int) (microtime(true) * 1000)]);
        }

        return response()->json(['ok' => true]);
    }

    public function revoquer(Request $r): JsonResponse
    {
        $this->exigerMere($r);
        DB::table('relais_appareils')->where('uuid', (string) $r->input('uuid'))->update(['etat' => 'revoque']);

        return response()->json(['ok' => true]);
    }

    /**
     * UNE SEULE MÈRE PAR CLINIQUE (30/10/2026). Le poste qui s'active en mode mère se déclare ici ; une seconde déclaration
     * est REFUSÉE en nommant la première. Une mère silencieuse depuis plus que le seuil de battement peut être remplacée
     * explicitement (reprise après sinistre) ; une mère vivante, jamais.
     */
    public function activerMere(Request $r): JsonResponse
    {
        $this->exigerMere($r);
        $uuid = trim((string) $r->input('uuid'));
        if ($uuid === '') {
            $this->refus(422, 'uuid_requis', 'Identifiant du poste requis.');
        }
        $etiquette = mb_substr(trim((string) $r->input('etiquette', 'Poste mère')), 0, 80);
        $remplacer = (bool) $r->input('remplacer', false);
        $actuelle = json_decode((string) $this->meta('mere_active'), true);
        $maintenant = (int) (microtime(true) * 1000);

        if (is_array($actuelle) && ($actuelle['uuid'] ?? null) !== $uuid) {
            $bt = $this->meta('battement');
            $age = $bt ? $maintenant - (int) $bt : null;
            $silencieuse = $age === null || $age > Reglages::seuilBattementMs();
            $ancienne = (string) ($actuelle['etiquette'] ?? '?');
            // REMPLACEMENT DE LA MÈRE (essai piloté du 24/11/2026) : le refus dit au poste le NOM de l'ancienne mère et si elle est silencieuse, pour que le dialogue n'offre
            // « Remplacer la mère » qu'à bon escient et exige la saisie de ce nom (confirmation renforcée).
            $plus = ['etiquette_actuelle' => $ancienne, 'silencieuse' => $silencieuse, 'geste' => $silencieuse
                ? 'L’ancienne mère ne bat plus : la remplacer (reprise après réinstallation) en saisissant son nom, ou l’arrêter proprement'
                : 'Arrêter d’abord l’ancienne mère (Désactiver le mode mère sur ce poste), puis recommencer'];
            if (! $remplacer) {
                $this->refus(409, 'mere_deja_active', 'Une mère est déjà active : « '.$ancienne.' » depuis le '.date('d/m/Y H:i', (int) (($actuelle['depuis'] ?? 0) / 1000)).'. Il ne peut y avoir qu\'un seul poste mère par clinique.', $plus);
            }
            if (! $silencieuse) {
                DB::table('relais_audit')->insert(['quand' => $maintenant, 'acteur' => 'mere:'.$uuid, 'action' => 'mere_remplacement_refuse', 'detail' => 'mere_vivante : '.$ancienne]);
                $this->refus(409, 'mere_vivante', 'La mère « '.$ancienne.' » a battu il y a '.round($age / 1000).' s : elle ne peut pas être remplacée tant qu\'elle est vivante. Arrêtez-la d\'abord.', $plus);
            }
            // La saisie du nom de l'ancienne mère est vérifiée ICI aussi (pas seulement à l'écran) : un remplacement sans elle est refusé en le nommant.
            if (mb_strtolower(trim((string) $r->input('confirmation', ''))) !== mb_strtolower(trim($ancienne))) {
                DB::table('relais_audit')->insert(['quand' => $maintenant, 'acteur' => 'mere:'.$uuid, 'action' => 'mere_remplacement_refuse', 'detail' => 'confirmation_invalide : '.$ancienne]);
                $this->refus(422, 'confirmation_remplacement_invalide', 'Le nom saisi n’est pas celui de l’ancienne mère (« '.$ancienne.' ») : rien n’a changé.', ['geste' => 'Saisir exactement le nom de l’ancienne mère, puis confirmer'] + $plus);
            }
            DB::table('relais_audit')->insert(['quand' => $maintenant, 'acteur' => 'mere:'.$uuid, 'action' => 'mere_remplacee', 'detail' => $ancienne.' → '.$etiquette]);
            // La nouvelle mère n'a pas encore battu : le battement de l'ancienne ne doit pas la faire passer pour silencieuse (remplacements croisés).
            $this->poserMeta('battement', (string) $maintenant);
        } elseif (! is_array($actuelle)) {
            DB::table('relais_audit')->insert(['quand' => $maintenant, 'acteur' => 'mere:'.$uuid, 'action' => 'mere_activee', 'detail' => $etiquette]);
        }
        $this->poserMeta('mere_active', json_encode(['uuid' => $uuid, 'etiquette' => $etiquette, 'depuis' => $maintenant], JSON_UNESCAPED_UNICODE));

        return response()->json(['ok' => true]);
    }

    public function desactiverMere(Request $r): JsonResponse
    {
        $this->exigerMere($r);
        $actuelle = json_decode((string) $this->meta('mere_active'), true);
        if (is_array($actuelle) && ($actuelle['uuid'] ?? null) === (string) $r->input('uuid')) {
            DB::table('relais_meta')->where('k', 'mere_active')->delete();
            DB::table('relais_audit')->insert(['quand' => (int) (microtime(true) * 1000), 'acteur' => 'mere:'.$actuelle['uuid'], 'action' => 'mere_desactivee', 'detail' => $actuelle['etiquette'] ?? '']);
        }

        return response()->json(['ok' => true]);
    }

    public function battement(Request $r): JsonResponse
    {
        $this->exigerMere($r);
        $this->poserMeta('battement', (string) (int) (microtime(true) * 1000));

        return response()->json(['ok' => true]);
    }

    /**
     * Agrégats SANS nom de patient : le seul contenu en clair que le relais accepte de la mère. Lot RLS-SYNC : la partie « synchronisation » (tableau `fileuls`, version `protocole`) passe
     * d'abord par la LISTE BLANCHE : une clé inconnue ou une valeur qui n'est pas un nombre est REFUSÉE en la nommant, et rien n'est enregistré d'un envoi refusé.
     */
    public function indicateurs(Request $r): JsonResponse
    {
        $this->exigerMere($r);
        $ind = $r->input('indicateurs', []);
        $ind = is_array($ind) ? $ind : [];
        $refus = ListeBlanche::verifier($ind);
        if ($refus !== null) {
            $this->refus(422, $refus['code'], $refus['motif'], ['geste' => $refus['geste'], 'chemin' => $refus['chemin']]);
        }
        $maintenant = (int) (microtime(true) * 1000);
        $this->poserMeta('indicateurs', json_encode($ind, JSON_UNESCAPED_UNICODE));
        $this->poserMeta('indicateurs_le', (string) $maintenant);
        // Historique (24 h affichées au panneau, 48 h conservées) : les compteurs de l'envoi, sans le tableau des fileuls (il a son historique à part, purgé à la durée réglée).
        $legacy = $ind;
        unset($legacy['fileuls']);
        DB::table('relais_indicateurs_historique')->insert(['quand' => $maintenant, 'charge' => json_encode($legacy, JSON_UNESCAPED_UNICODE)]);
        if (isset($ind['fileuls']) && is_array($ind['fileuls'])) {
            Historique::echantillonnerFileuls($ind['fileuls'], $maintenant);
        }

        return response()->json(['ok' => true]);
    }

    /**
     * Instantané d'indicateurs AGRÉGÉS NON NOMINATIFS (ADR-0007). Trois barrières, dans cet ordre : la mère (secret), l'intégrité du corps (signature
     * HMAC-SHA256 sur le corps exact, clé = secret de la mère), puis le schéma FERMÉ (nombres et formes imposées ; tout autre champ est refusé). Un
     * refus journalise la cause, jamais le contenu reçu.
     */
    public function indicateursClinique(Request $r): JsonResponse
    {
        $this->exigerMere($r);
        $corps = (string) $r->getContent();
        if (strlen($corps) > (int) config('relais.indicateurs_clinique_octets_max')) {
            $this->refusIndicateurs(413, 'corps_trop_gros', 'Un instantané est petit : ce corps dépasse la taille permise.');
        }
        $attendue = 'sha256='.hash_hmac('sha256', $corps, (string) config('relais.secret_mere'));
        if (! hash_equals($attendue, (string) $r->header('x-signature'))) {
            $this->refusIndicateurs(401, 'signature_invalide', 'La signature du corps ne correspond pas : instantané refusé.');
        }
        $json = json_decode($corps, true);
        if (! is_array($json) || array_keys($json) !== ['instantane']) {
            $this->refusIndicateurs(422, 'instantane_invalide', 'Le corps doit porter un seul objet « instantane ».');
        }
        $defauts = IndicateursClinique::valider($json['instantane']);
        if ($defauts !== []) {
            $this->refusIndicateurs(422, 'instantane_invalide', 'Instantané non conforme au schéma : '.implode(' ; ', array_slice($defauts, 0, 5)));
        }
        $i = $json['instantane'];
        if ($i['genere_le'] > Format::maintenant() + 600000) {
            $this->refusIndicateurs(422, 'instantane_invalide', 'genere_le est dans le futur : horloge de la mère à vérifier.');
        }
        $dernier = (int) DB::table('indicateurs_clinique')->max('genere_le');
        if ($i['genere_le'] <= $dernier) {
            $this->refusIndicateurs(409, $i['genere_le'] === $dernier ? 'instantane_deja_recu' : 'instantane_perime', 'Un instantané plus récent est déjà enregistré : celui-ci est ignoré.');
        }
        IndicateursClinique::enregistrer($i);

        return response()->json(['ok' => true]);
    }

    private function refusIndicateurs(int $statut, string $code, string $motif): never
    {
        DB::table('relais_audit')->insert(['quand' => Format::maintenant(), 'acteur' => 'mère', 'action' => 'indicateurs_clinique_refuse', 'detail' => $code]);
        $this->refus($statut, $code, $motif);
    }

    public function etat(Request $r): JsonResponse
    {
        $this->exigerMere($r);
        $bt = $this->meta('battement');
        $age = $bt === null ? null : (int) (microtime(true) * 1000) - (int) $bt;
        $ind = json_decode($this->meta('indicateurs') ?? '{}', true) ?: [];

        return response()->json([
            'age_battement_ms' => $age,
            'alerte_battement' => $age === null || $age > Reglages::seuilBattementMs(),
            'indicateurs' => (object) $ind,
            'nb_enveloppes' => DB::table('relais_enveloppes')->count(),
        ]);
    }

    // --- crochets du banc (config relais.banc) : jamais en production --------------------------------
    private function exigerBanc(): void
    {
        if (! config('relais.banc')) {
            $this->refus(404, 'route_inconnue');
        }
    }

    public function bancAlterer(Request $r): JsonResponse
    {
        $this->exigerBanc();
        $ct = DB::table('relais_enveloppes')->where('id', (string) $r->input('id'))->value('ct');
        $octets = base64_decode((string) $ct, true) ?: '';
        $octets[0] = chr(ord($octets[0]) ^ 1);
        DB::table('relais_enveloppes')->where('id', (string) $r->input('id'))->update(['ct' => base64_encode($octets)]);

        return response()->json(['ok' => true]);
    }

    public function bancRetirer(Request $r): JsonResponse
    {
        $this->exigerBanc();
        DB::table('relais_enveloppes')->where('id', (string) $r->input('id'))->delete();

        return response()->json(['ok' => true]);
    }

    public function bancTout(): JsonResponse
    {
        $this->exigerBanc();

        return response()->json([
            'lignes' => DB::table('relais_enveloppes')->get(),
            'codes' => DB::table('relais_codes')->get(),
            'appareils' => DB::table('relais_appareils')->get(['uuid']),
            'meta' => DB::table('relais_meta')->get()->map(fn ($m) => ['k' => $m->k, 'v' => $m->v]),
        ]);
    }

    public function bancIds(Request $r): JsonResponse
    {
        $this->exigerBanc();

        return response()->json(['ids' => DB::table('relais_enveloppes')->where('dir', (string) $r->query('dir'))->orderBy('rid')->get(['id', 'appareil', 'dir', 'n'])]);
    }
}
