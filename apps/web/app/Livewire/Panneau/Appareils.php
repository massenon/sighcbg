<?php

namespace App\Livewire\Panneau;

use App\Relais\Format;
use Illuminate\Support\Facades\DB;
use Livewire\Attributes\Layout;
use Livewire\Component;

/** Appareils connus du relais (téléphones et postes fileuls, ADR-0010) : état, rangs relevés et accusés, octets en attente, révocation d'urgence. Aucun contenu de dossier. */
#[Layout('layouts.panneau')]
class Appareils extends Component
{
    public ?string $message = null;

    /** Révoque l'accès d'un appareil AU RELAIS. La mère l'apprend à sa relève ; sa propre fiche reste à tenir à jour sur sa console. */
    public function revoquer(string $uuid): void
    {
        $n = DB::table('relais_appareils')->where('uuid', $uuid)->where('etat', 'actif')->update(['etat' => 'revoque']);
        if ($n === 0) {
            $this->message = 'Appareil inconnu ou déjà révoqué.';

            return;
        }
        DB::table('relais_audit')->insert([
            'quand' => Format::maintenant(), 'acteur' => (string) optional(auth()->user())->email, 'action' => 'appareil_revoque', 'detail' => $uuid,
        ]);
        $this->message = 'Appareil révoqué : il ne peut plus ni déposer ni relever. L\'effacement des données du téléphone a lieu à son prochain contact.';
    }

    public function render()
    {
        // « Dernier contact » = dernier dépôt de l'appareil : le relais n'en connaît pas d'autre. « En attente » = enveloppes
        // posées dans sa boîte (vers_mobile) : le relais ne sait pas lesquelles le mobile a déjà relevées.
        $lignes = DB::table('relais_appareils as a')
            ->leftJoin('relais_enveloppes as e', 'e.appareil', '=', 'a.uuid')
            ->selectRaw("a.uuid, a.etat, a.profil, a.fonction,
                SUM(CASE WHEN e.dir = 'vers_mere' THEN 1 ELSE 0 END) as deposees,
                SUM(CASE WHEN e.dir = 'vers_mobile' THEN 1 ELSE 0 END) as boite,
                MAX(CASE WHEN e.dir = 'vers_mere' THEN e.recu END) as dernier")
            ->groupBy('a.uuid', 'a.etat', 'a.profil', 'a.fonction')->orderBy('a.uuid')->get();
        /* ADR-0010 : les POSTES FILEULS passent aussi par le relais. Pour chaque boîte : le rang relevé par l'appareil, le rang accusé par la mère, les octets encore en attente
           (non accusés) et la dernière relève. Des rangs, des tailles, des dates : jamais un contenu, un utilisateur ni un rôle. */
        $accuses = DB::table('relais_accuses')->get()->groupBy('appareil');
        $infos = DB::table('relais_appareils')->get(['uuid', 'releve_n', 'dernier_releve'])->keyBy('uuid');
        foreach ($lignes as $l) {
            $acc = $accuses->get($l->uuid, collect())->keyBy('dir');
            $l->poste = $l->profil === 'poste';
            $l->releve_n = (int) ($infos[$l->uuid]->releve_n ?? 0);
            $l->dernier_releve = $infos[$l->uuid]->dernier_releve ?? null;
            $l->accuse_mere = (int) ($acc->get('vers_mere')->n ?? 0);
            $l->attente_octets = (int) DB::table('relais_enveloppes')->where('appareil', $l->uuid)->whereIn('dir', ['vers_mere', 'vers_mobile'])
                ->where(fn ($q) => $q->where(fn ($w) => $w->where('dir', 'vers_mere')->where('n', '>', (int) ($acc->get('vers_mere')->n ?? 0)))
                    ->orWhere(fn ($w) => $w->where('dir', 'vers_mobile')->where('n', '>', max($l->releve_n, (int) ($acc->get('vers_mobile')->n ?? 0)))))
                ->sum('taille');
        }

        return view('livewire.panneau.appareils', ['lignes' => $lignes]);
    }
}
