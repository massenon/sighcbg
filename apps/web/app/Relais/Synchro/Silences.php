<?php

namespace App\Relais\Synchro;

use App\Relais\Format;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * L'ALERTE DE SILENCE PAR POSTE (Direction, 24/11/2026 ; lot G du plan ADR-0010). Un appareil (poste fileul, téléphone, mère) qui ne donne plus signe au relais au-delà du délai
 * réglé POUR SON TYPE ouvre une ligne dans `relais_silences` ; à son retour la ligne se ferme d'elle-même. La tâche planifiée (`relais:surveiller`, cron de cPanel) fait le calcul ;
 * le panneau (Alertes) montre les lignes ouvertes ; la mère les relève (`GET /mere/silences`) et prévient à sa cloche les rôles qui gèrent l'appairage.
 *
 * Le « signe » est ce que le relais voit déjà : dernier dépôt ou dernière relève d'un appareil, battement de la mère. Jamais un contenu.
 *
 * Les délais sont des RÉGLAGES DATÉS (`relais_meta`, clé `silence.<type>` : liste de versions {depuis, minutes, par, le}) : une version vaut à partir de sa date, ne se réécrit
 * pas (une nouvelle version la remplace à sa date), et à défaut de version la valeur de DEFAUTS s'applique (proposition à valider par la Direction). Bornés comme les réglages
 * de synchronisation ; chaque version posée est journalisée (RG-12).
 */
class Silences
{
    /** @var array<string, array{defaut: int, min: int, max: int, libelle: string}> */
    public const DEFAUTS = [
        'poste' => ['defaut' => 240, 'min' => 10, 'max' => 10080, 'libelle' => 'Poste fileul silencieux au-delà de'],
        'mobile' => ['defaut' => 2880, 'min' => 60, 'max' => 43200, 'libelle' => 'Téléphone silencieux au-delà de'],
        'mere' => ['defaut' => 5, 'min' => 2, 'max' => 1440, 'libelle' => 'Mère silencieuse au-delà de'],
    ];

    public const LIBELLES_TYPE = ['poste' => 'Poste fileul', 'mobile' => 'Téléphone', 'mere' => 'Mère'];

    public static function cle(string $type): string
    {
        return 'silence.'.$type;
    }

    /** Le jour civil (Africa/Porto-Novo, AAAA-MM-JJ) d'un instant en millisecondes. */
    public static function jour(int $ms): string
    {
        return Carbon::createFromTimestampMs($ms, 'UTC')->setTimezone('Africa/Porto-Novo')->format('Y-m-d');
    }

    /** @return list<array{depuis: string, minutes: int, par: string, le: int}> les versions posées, de la plus ancienne à la plus récente */
    public static function versions(string $type): array
    {
        $v = json_decode((string) DB::table('relais_meta')->where('k', self::cle($type))->value('v'), true);
        $v = is_array($v) ? array_values(array_filter($v, fn ($x) => is_array($x) && isset($x['depuis'], $x['minutes']))) : [];
        usort($v, fn ($a, $b) => [$a['depuis'], $a['le'] ?? 0] <=> [$b['depuis'], $b['le'] ?? 0]);

        return $v;
    }

    /** Le délai (minutes) EN VIGUEUR le jour [jour] pour [type] : la dernière version dont la date est atteinte, bornée ; sinon le défaut. */
    public static function seuilMinutes(string $type, ?string $jour = null): int
    {
        $d = self::DEFAUTS[$type];
        $jour ??= self::jour(Format::maintenant());
        $n = $d['defaut'];
        foreach (self::versions($type) as $v) {
            if ($v['depuis'] <= $jour) {
                $n = (int) $v['minutes'];
            }
        }

        return max($d['min'], min($d['max'], $n));
    }

    /** Le délai en millisecondes ; le banc d'essai seul peut le raccourcir (RELAIS_SILENCE_MS_BANC, honoré quand les crochets du banc sont ouverts : jamais en production). */
    public static function seuilMs(string $type, ?string $jour = null): int
    {
        $banc = (int) config('relais.silence_ms_banc');
        if ((bool) config('relais.banc') && $banc > 0) {
            return $banc;
        }

        return self::seuilMinutes($type, $jour) * 60000;
    }

    /**
     * Pose une NOUVELLE VERSION datée. Rend la liste des refus nommés (vide : posée). Une date passée est refusée (une version ne réécrit pas ce qui a déjà valu).
     *
     * @return list<array{cle: string, motif: string, geste: string}>
     */
    public static function poser(string $type, mixed $minutes, string $depuis, string $acteur): array
    {
        $d = self::DEFAUTS[$type] ?? null;
        if ($d === null) {
            return [['cle' => $type, 'motif' => 'Type d’appareil inconnu.', 'geste' => 'Choisir poste fileul, téléphone ou mère.']];
        }
        if (is_string($minutes) && preg_match('/^\s*\d+\s*$/', $minutes)) {
            $minutes = (int) $minutes;
        }
        if (! is_int($minutes)) {
            return [['cle' => $type, 'motif' => $d['libelle'].' : un nombre entier de minutes est attendu.', 'geste' => 'Saisir un entier en minutes.']];
        }
        if ($minutes < $d['min'] || $minutes > $d['max']) {
            return [['cle' => $type, 'motif' => $d['libelle'].' : '.$minutes.' min est hors des bornes ('.$d['min'].' à '.$d['max'].').', 'geste' => 'Saisir une valeur de '.$d['min'].' à '.$d['max'].' min.']];
        }
        if (! preg_match('/^\d{4}-\d{2}-\d{2}$/', $depuis) || ! checkdate((int) substr($depuis, 5, 2), (int) substr($depuis, 8, 2), (int) substr($depuis, 0, 4))) {
            return [['cle' => $type, 'motif' => 'La date d’effet « '.$depuis.' » n’est pas une date.', 'geste' => 'Saisir une date au format AAAA-MM-JJ.']];
        }
        $aujourdhui = self::jour(Format::maintenant());
        if ($depuis < $aujourdhui) {
            return [['cle' => $type, 'motif' => 'Une version ne prend pas effet dans le passé ('.$depuis.').', 'geste' => 'Choisir aujourd’hui ('.$aujourdhui.') ou une date à venir.']];
        }
        $avant = self::seuilMinutes($type, $depuis);
        $versions = self::versions($type);
        $versions[] = ['depuis' => $depuis, 'minutes' => $minutes, 'par' => $acteur, 'le' => Format::maintenant()];
        DB::table('relais_meta')->updateOrInsert(['k' => self::cle($type)], ['v' => json_encode($versions)]);
        DB::table('relais_audit')->insert(['quand' => Format::maintenant(), 'acteur' => $acteur, 'action' => 'reglage_silence',
            'detail' => $type.' : '.$avant.' → '.$minutes.' min à partir du '.$depuis]);

        return [];
    }

    /**
     * Le dernier signe de chaque appareil ACTIF connu du relais, et celui de la mère. `null` : jamais vu (l'alerte « fileul jamais vu » s'en charge, pas celle-ci).
     *
     * @return list<array{appareil: string, type: string, dernier: ?int}>
     */
    public static function signes(?int $maintenant = null): array
    {
        $out = [];
        foreach (Boites::parAppareil($maintenant) as $l) {
            if ($l['actif']) {
                $out[] = ['appareil' => (string) $l['uuid'], 'type' => $l['type'] === 'poste' ? 'poste' : 'mobile', 'dernier' => $l['dernier']];
            }
        }
        $bt = DB::table('relais_meta')->where('k', 'battement')->value('v');
        if ($bt !== null) {
            $out[] = ['appareil' => 'mere', 'type' => 'mere', 'dernier' => (int) $bt];
        }

        return $out;
    }

    /** Ouvre les silences nouveaux, FERME ceux des appareils revenus (ou révoqués). Idempotent : rappelé chaque minute par le cron. Rend [ouverts, fermés]. */
    public static function evaluer(?int $maintenant = null): array
    {
        $maintenant ??= Format::maintenant();
        $jour = self::jour($maintenant);
        $ouvertes = DB::table('relais_silences')->whereNull('fin')->get()->keyBy('appareil');
        $vus = [];
        $ouverts = $fermes = 0;
        foreach (self::signes($maintenant) as $s) {
            $vus[$s['appareil']] = true;
            $seuil = self::seuilMs($s['type'], $jour);
            $silencieux = $s['dernier'] !== null && $maintenant - $s['dernier'] > $seuil;
            $ligne = $ouvertes->get($s['appareil']);
            if ($silencieux && ! $ligne) {
                DB::table('relais_silences')->insert(['appareil' => $s['appareil'], 'type' => $s['type'], 'dernier_signe' => $s['dernier'],
                    'seuil_min' => intdiv($seuil + 59999, 60000), 'debut' => $maintenant]);
                DB::table('relais_audit')->insert(['quand' => $maintenant, 'acteur' => 'système', 'action' => 'silence_ouvert',
                    'detail' => self::LIBELLES_TYPE[$s['type']].' '.$s['appareil'].' : silence de '.Format::duree($maintenant - $s['dernier'])]);
                $ouverts++;
            } elseif (! $silencieux && $ligne) {
                self::fermer($ligne->id, $maintenant, 'retour');
                $fermes++;
            }
        }
        // Un appareil révoqué (ou disparu) ne reste pas « silencieux » : sa ligne se ferme.
        foreach ($ouvertes as $appareil => $ligne) {
            if (! isset($vus[$appareil])) {
                self::fermer($ligne->id, $maintenant, 'revoque');
                $fermes++;
            }
        }

        return [$ouverts, $fermes];
    }

    private static function fermer(int $id, int $maintenant, string $raison): void
    {
        $l = DB::table('relais_silences')->where('id', $id)->first();
        DB::table('relais_silences')->where('id', $id)->update(['fin' => $maintenant]);
        DB::table('relais_audit')->insert(['quand' => $maintenant, 'acteur' => 'système', 'action' => 'silence_ferme',
            'detail' => (self::LIBELLES_TYPE[$l->type] ?? $l->type).' '.$l->appareil.' : '.($raison === 'retour' ? 'de retour' : 'révoqué ou retiré')]);
    }

    /** Les silences OUVERTS (les plus anciens d'abord) : identifiant d'appareil, type, dernier signe, seuil, début. @return list<array<string, mixed>> */
    public static function ouverts(): array
    {
        return DB::table('relais_silences')->whereNull('fin')->orderBy('debut')->get()
            ->map(fn ($l) => ['appareil' => $l->appareil, 'type' => $l->type, 'dernier_signe' => $l->dernier_signe === null ? null : (int) $l->dernier_signe,
                'seuil_min' => (int) $l->seuil_min, 'debut' => (int) $l->debut])->all();
    }
}
