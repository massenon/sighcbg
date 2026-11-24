<?php

namespace App\Relais\Synchro;

use App\Relais\Format;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * LES BOÎTES PAR APPAREIL (lot I, panneau étendu aux postes fileuls et à la mère ; ADR-0010). Une ligne par appareil connu du relais (poste fileul ou téléphone) : ce que la mère a
 * publié pour lui, ce qu'il a relevé, ce qu'il a déposé, ce que la mère a accusé, le plancher de nettoyage, l'attente, les échecs de dépôt nommés et les renvois. Des rangs, des tailles,
 * des dates et des codes de refus : JAMAIS un contenu, un utilisateur ni un rôle (le relais ne les connaît pas). Lu par les pages Boîtes, Synchronisation et Tableau.
 */
final class Boites
{
    /** Codes d'échec de dépôt que le relais nomme (un refus de forme ou d'autorisation n'est pas compté : il ne vient pas d'un appareil de la clinique). */
    public const ECHECS = [
        'quota_depasse' => 'Boîte pleine',
        'enveloppe_trop_grosse' => 'Enveloppe trop grosse',
        'rang_deja_pris' => 'Rang déjà pris',
    ];

    /** Un dépôt reçu deux fois (même id) : un RENVOI, accepté sans doublon. Compté à part. */
    public const RENVOI = 'rejeu';

    public const TYPES = ['tous' => 'Tous', 'poste' => 'Postes fileuls', 'mobile' => 'Téléphones'];

    /** Note un échec de dépôt (ou un renvoi) : appareil, sens, code, jour ; un compteur. Jamais un contenu. Une erreur d'écriture ici ne doit pas changer la réponse au dépôt. */
    public static function noter(string $appareil, string $dir, string $code): void
    {
        if ($appareil === '' || ! in_array($dir, ['vers_mere', 'vers_mobile'], true)) {
            return;
        }
        $maintenant = Format::maintenant();
        $jour = self::jour($maintenant);
        $cle = ['appareil' => $appareil, 'dir' => $dir, 'code' => $code, 'jour' => $jour];
        try {
            $n = DB::table('relais_echecs_depot')->where($cle)->increment('nombre', 1, ['dernier' => $maintenant]);
            if ($n === 0) {
                DB::table('relais_echecs_depot')->insertOrIgnore($cle + ['nombre' => 1, 'premier' => $maintenant, 'dernier' => $maintenant]);
            }
        } catch (\Throwable) {
            // le compteur est un confort du panneau : jamais un motif de refuser un dépôt
        }
    }

    /**
     * @return list<array<string, mixed>>
     */
    /** Le jour (UTC, AAAA-MM-JJ) d'un instant en millisecondes : la clé du compteur d'échecs. */
    public static function jour(int $ms): string
    {
        return Carbon::createFromTimestampMs($ms, 'UTC')->format('Y-m-d');
    }

    /** Fenêtre (jours) des échecs et renvois montrés : réglage `relais.echecs_jours` (.env), jamais une constante ici. */
    public static function parAppareil(?int $maintenant = null, ?int $joursEchecs = null): array
    {
        $maintenant ??= Format::maintenant();
        $r = Reglages::toutes();
        $env = DB::table('relais_enveloppes')->whereIn('dir', ['vers_mere', 'vers_mobile'])
            ->selectRaw('appareil, dir, COUNT(*) as nb, MAX(n) as max_n, SUM(taille) as octets, MAX(recu) as dernier, MIN(recu) as ancienne')
            ->groupBy('appareil', 'dir')->get()->groupBy('appareil');
        $acc = DB::table('relais_accuses')->get()->groupBy('appareil');
        $joursEchecs ??= (int) config('relais.echecs_jours');
        $depuisJour = Carbon::createFromTimestampMs($maintenant, 'UTC')->subDays($joursEchecs)->format('Y-m-d');
        $echecs = DB::table('relais_echecs_depot')->where('jour', '>=', $depuisJour)
            ->selectRaw('appareil, code, SUM(nombre) as nombre, MAX(dernier) as dernier')->groupBy('appareil', 'code')->get()->groupBy('appareil');
        $appareils = DB::table('relais_appareils')->orderBy('uuid')->get()->keyBy('uuid');
        $uuids = $appareils->keys()->merge($env->keys())->unique()->sort()->values();
        $out = [];
        foreach ($uuids as $uuid) {
            $a = $appareils->get($uuid);
            $e = ($env->get($uuid) ?? collect())->keyBy('dir');
            $ac = ($acc->get($uuid) ?? collect())->keyBy('dir');
            $releveN = (int) ($a->releve_n ?? 0);
            $accMere = (int) ($ac->get('vers_mere')->n ?? 0);
            $accApp = (int) ($ac->get('vers_mobile')->n ?? 0);
            $publie = (int) ($e->get('vers_mobile')->max_n ?? 0);
            $depose = (int) ($e->get('vers_mere')->max_n ?? 0);
            $releveEff = max($releveN, $accApp);
            $attVers = DB::table('relais_enveloppes')->where('appareil', $uuid)->where('dir', 'vers_mobile')->where('n', '>', $releveEff)
                ->selectRaw('COUNT(*) as nb, COALESCE(SUM(taille), 0) as octets')->first();
            $attenteMere = DB::table('relais_enveloppes')->where('appareil', $uuid)->where('dir', 'vers_mere')->where('n', '>', $accMere)
                ->selectRaw('COUNT(*) as nb, COALESCE(SUM(taille), 0) as octets')->first();
            $dernierDepot = $e->get('vers_mere')->dernier ?? null;
            $dernierReleve = $a->dernier_releve ?? null;
            $dernier = max((int) ($dernierDepot ?? 0), (int) ($dernierReleve ?? 0)) ?: null;
            $poste = ($a->profil ?? null) === 'poste';
            $age = $dernier === null ? null : max(0, $maintenant - $dernier);
            $etat = $a === null ? Etat::INCONNU : ($a->etat === 'revoque' ? Etat::REVOQUE
                : Etat::juger($age, $poste ? $r['fileul_en_retard_min'] : $r['mobile_en_retard_min'], $poste ? $r['fileul_silencieux_min'] : $r['mobile_silencieux_min']));
            $ech = ($echecs->get($uuid) ?? collect())->keyBy('code');
            $parCode = [];
            foreach (array_keys(self::ECHECS) as $code) {
                $parCode[$code] = (int) ($ech->get($code)->nombre ?? 0);
            }
            $out[] = [
                'uuid' => $uuid, 'type' => $poste ? 'poste' : 'mobile', 'profil' => $a->profil ?? null, 'fonction' => $a->fonction ?? null,
                'actif' => ($a->etat ?? null) === 'actif', 'connu' => $a !== null, 'etat' => $etat,
                // Sens mère vers appareil
                'publie_n' => $publie, 'releve_n' => $releveN, 'accuse_appareil_n' => $accApp, 'plancher_vers' => (int) ($ac->get('vers_mobile')->plancher_n ?? 0),
                'retard' => max(0, $publie - $releveEff), 'attente_vers' => (int) ($attVers->nb ?? 0), 'attente_vers_octets' => (int) ($attVers->octets ?? 0),
                // Sens appareil vers mère
                'depose_n' => $depose, 'accuse_mere_n' => $accMere, 'plancher_mere' => (int) ($ac->get('vers_mere')->plancher_n ?? 0),
                'retard_mere' => max(0, $depose - $accMere), 'attente_mere' => (int) ($attenteMere->nb ?? 0), 'attente_mere_octets' => (int) ($attenteMere->octets ?? 0),
                'dernier_depot' => $dernierDepot === null ? null : (int) $dernierDepot, 'dernier_releve' => $dernierReleve === null ? null : (int) $dernierReleve,
                'dernier' => $dernier, 'age' => $age, 'ancienne' => $e->min('ancienne') === null ? null : (int) $e->min('ancienne'),
                'echecs' => $parCode, 'echecs_total' => array_sum($parCode), 'renvois' => (int) ($ech->get(self::RENVOI)->nombre ?? 0),
                'dernier_echec' => $ech->filter(fn ($x, $k) => $k !== self::RENVOI)->max('dernier'),
            ];
        }

        return $out;
    }

    /** Le journal chiffré de la mère (sens `journal`) : nombre d'enveloppes, dernier rang, dernière publication. Aucune lecture de contenu. */
    public static function journalMere(): array
    {
        $j = DB::table('relais_enveloppes')->where('dir', 'journal')->selectRaw('COUNT(*) as nb, MAX(n) as max_n, SUM(taille) as octets, MAX(recu) as dernier')->first();

        return ['nb' => (int) ($j->nb ?? 0), 'max_n' => $j->max_n === null ? null : (int) $j->max_n, 'octets' => (int) ($j->octets ?? 0), 'dernier' => $j->dernier === null ? null : (int) $j->dernier];
    }

    /** Filtre commun : type d'appareil et « seulement ceux qui demandent attention ». */
    public static function filtrer(array $lignes, string $type, bool $attention): array
    {
        return array_values(array_filter($lignes, function ($l) use ($type, $attention) {
            if ($type !== 'tous' && $l['type'] !== $type) {
                return false;
            }

            return ! $attention || $l['echecs_total'] > 0 || in_array($l['etat'], [Etat::EN_RETARD, Etat::SILENCIEUX, Etat::JAMAIS_VU], true) || $l['retard'] > 0 || $l['retard_mere'] > 0;
        }));
    }
}
