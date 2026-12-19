<?php

namespace App\Livewire\Panneau;

use App\Relais\Format;
use App\Relais\Synchro\Reglages;
use App\Relais\Synchro\Silences;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Mail;
use Livewire\Attributes\Layout;
use Livewire\Component;

/** Règles d'alerte du relais et courriel de test. Une alerte porte un type, une heure, un détail technique : jamais un contenu métier. */
#[Layout('layouts.panneau')]
class Alertes extends Component
{
    public ?string $message = null;

    public function tester(): void
    {
        $dest = (string) optional(auth()->user())->email;
        try {
            Mail::raw('Courriel de test du relais SIGH-CBG, envoyé à '.Format::date(Format::maintenant()).'. Il ne contient aucune donnée de patient.', function ($m) use ($dest) {
                $m->to($dest)->subject('Relais SIGH-CBG : courriel de test');
            });
            $this->message = 'Courriel de test envoyé à '.$dest.'.';
            $detail = 'envoyé';
        } catch (\Throwable $e) {
            $this->message = 'Le courriel de test n\'a pas pu partir : vérifier la configuration MAIL_* du relais.';
            $detail = 'échec : '.class_basename($e);
        }
        DB::table('relais_audit')->insert(['quand' => Format::maintenant(), 'acteur' => $dest, 'action' => 'courriel_test', 'detail' => $detail]);
    }

    /** Lot G (24/11/2026) : une NOUVELLE VERSION DATÉE du délai de silence d'un type d'appareil (jamais une réécriture). */
    public string $silenceType = 'poste';

    public string $silenceMinutes = '';

    public string $silenceDepuis = '';

    /** @var list<array{cle: string, motif: string, geste: string}> */
    public array $refusSilence = [];

    public function poserSilence(): void
    {
        abort_unless(auth()->user()?->superadmin === true, 403, 'Le panneau du relais est réservé au superadmin.');
        $depuis = trim($this->silenceDepuis) === '' ? Silences::jour(Format::maintenant()) : trim($this->silenceDepuis);
        $this->refusSilence = Silences::poser($this->silenceType, $this->silenceMinutes, $depuis, (string) optional(auth()->user())->email);
        if ($this->refusSilence === []) {
            $this->message = 'Délai de silence enregistré : '.(Silences::LIBELLES_TYPE[$this->silenceType] ?? $this->silenceType).', '.$this->silenceMinutes.' min à partir du '.$depuis.'.';
            $this->silenceMinutes = '';
            $this->silenceDepuis = '';
        }
    }

    public static function seuil(string $type): string
    {
        return match ($type) {
            'battement' => round(Reglages::seuilBattementMs() / 60000, 1).' min',
            'appareil_bloque' => 'immédiat',
            'disque' => (int) config('relais.seuil_disque_pct').' %',
            'cron' => round((int) config('relais.seuil_cron_ms') / 60000, 1).' min',
            'fileul_silencieux' => Reglages::valeur('fileul_silencieux_min').' min',
            'fileul_jamais_vu' => Reglages::valeur('fileul_jamais_vu_jours').' jour(s)',
            'mobile_silencieux' => Reglages::valeur('mobile_silencieux_min').' min',
            'boite_grossit' => Reglages::valeur('boite_enveloppes_max').' enveloppes',
            default => 'n/d',
        };
    }

    public function render()
    {
        $types = [];
        foreach (Silences::DEFAUTS as $type => $d) {
            $types[$type] = ['libelle' => Silences::LIBELLES_TYPE[$type], 'en_vigueur' => Silences::seuilMinutes($type), 'defaut' => $d['defaut'], 'min' => $d['min'], 'max' => $d['max'],
                'versions' => Silences::versions($type)];
        }

        return view('livewire.panneau.alertes', ['regles' => config('relais.alertes'), 'silences' => Silences::ouverts(), 'typesSilence' => $types]);
    }
}
