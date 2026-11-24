<?php

namespace App\Livewire\Panneau;

use App\Relais\Format;
use Illuminate\Support\Facades\DB;
use Livewire\Attributes\Layout;
use Livewire\Component;

/**
 * Codes d'appairage déclarés par la mère (postes fileuls et téléphones). Seul le HACHAGE existe ici : le code en clair n'est jamais conservé. Décision du 24/11/2026 : les codes se CRÉENT
 * à la mère ; le relais les LIT et peut en COUPER un d'urgence (un code coupé est refusé à l'appairage, `code_coupe`). Aucune création ici, jamais l'utilisateur ni le rôle.
 */
#[Layout('layouts.panneau')]
class Codes extends Component
{
    public const ETATS = ['tous' => 'Tous', 'valide' => 'Valides', 'utilise' => 'Utilisés', 'expire' => 'Expirés', 'coupe' => 'Coupés'];

    public const TYPES = ['tous' => 'Tous', 'poste' => 'Postes fileuls', 'mobile' => 'Téléphones'];

    public string $etat = 'tous';

    public string $type = 'tous';

    public ?string $message = null;

    public static function etatDe(object $c, int $maintenant): string
    {
        if (($c->coupe_le ?? null) !== null && ! $c->utilise) {
            return 'coupe';
        }
        if ($c->utilise) {
            return 'utilise';
        }

        return $c->expire_le && (int) $c->expire_le < $maintenant ? 'expire' : 'valide';
    }

    /** Coupure d'urgence : un code encore valide ne servira plus. Journalisée ; la mère garde sa fiche et en crée un nouveau si besoin. */
    public function couper(string $hash): void
    {
        $n = DB::table('relais_codes')->where('hash', $hash)->where('utilise', false)->whereNull('coupe_le')->update(['coupe_le' => Format::maintenant()]);
        if ($n === 0) {
            $this->message = 'Code inconnu, déjà utilisé ou déjà coupé.';

            return;
        }
        DB::table('relais_audit')->insert(['quand' => Format::maintenant(), 'acteur' => (string) optional(auth()->user())->email, 'action' => 'code_coupe', 'detail' => substr($hash, 0, 4).'…'.substr($hash, -4)]);
        $this->message = 'Code coupé : il sera refusé à l’appairage. Un nouveau code se crée à la console de la mère.';
    }

    public function render()
    {
        $maintenant = Format::maintenant();
        $depuis30j = $maintenant - 30 * 86400 * 1000;
        $tous = DB::table('relais_codes')->orderBy('utilise')->orderByDesc('cree')->orderBy('hash')->get();
        foreach ($tous as $c) {
            $c->etat = self::etatDe($c, $maintenant);
            $c->type = $c->profil === 'poste' ? 'poste' : 'mobile';
        }
        $etat = array_key_exists($this->etat, self::ETATS) ? $this->etat : 'tous';
        $type = array_key_exists($this->type, self::TYPES) ? $this->type : 'tous';
        $codes = $tous->filter(fn ($c) => ($etat === 'tous' || $c->etat === $etat) && ($type === 'tous' || $c->type === $type))->values();

        return view('livewire.panneau.codes', [
            'codes' => $codes,
            'total' => $tous->count(),
            'etats' => self::ETATS,
            'types' => self::TYPES,
            'valides' => $tous->where('etat', 'valide')->count(),
            'utilises' => $tous->filter(fn ($c) => $c->etat === 'utilise' && ($c->utilise_le === null || (int) $c->utilise_le >= $depuis30j))->count(),
            // E1424 : un code non utilisé dont l'échéance déclarée par la mère est passée est « expiré » (refusé à l'appairage).
            'expires' => $tous->where('etat', 'expire')->count(),
            'coupes' => $tous->where('etat', 'coupe')->count(),
        ]);
    }
}
