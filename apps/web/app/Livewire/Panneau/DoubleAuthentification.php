<?php

namespace App\Livewire\Panneau;

use App\Http\Controllers\DoubleAuthController;
use App\Relais\Format;
use App\Relais\QrCode;
use App\Relais\Totp;
use Illuminate\Support\Facades\DB;
use Livewire\Attributes\Layout;
use Livewire\Component;

/**
 * DOUBLE AUTHENTIFICATION du compte connecté (consigne (e) du 24/11/2026 ; plan ADR-0010, lot K). Sans service externe : un secret par administrateur, saisi dans l'application
 * d'authentification du téléphone (clé de configuration ou lien `otpauth://`), dix codes de secours montrés UNE fois. Activation, désactivation et nouveaux codes sont journalisés ;
 * désactiver ou renouveler exige un code valide. Le secret en cours d'inscription vit dans la SESSION (jamais dans l'état du composant, qui voyage par le navigateur).
 */
#[Layout('layouts.panneau')]
class DoubleAuthentification extends Component
{
    public string $code = '';

    public ?string $message = null;

    /** @var list<string> codes de secours en clair : montrés une fois, oubliés à la page suivante */
    public array $codesMontres = [];

    public function mount(): void
    {
        abort_unless(auth()->user()?->superadmin === true, 403, 'Le panneau du relais est réservé au superadmin.');
    }

    public function commencer(): void
    {
        session()->put('totp_secret_en_attente', Totp::nouveauSecret());
        $this->message = null;
    }

    public function activer(): void
    {
        $u = auth()->user();
        $secret = (string) session('totp_secret_en_attente', '');
        if ($u->totp_actif || $secret === '') {
            return;
        }
        $pas = Totp::verifier($secret, $this->code);
        if ($pas === null) {
            $this->message = 'Code refusé : vérifier l\'heure du téléphone et saisir le code affiché maintenant.';
            DB::table('relais_audit')->insert(['quand' => Format::maintenant(), 'acteur' => (string) $u->email, 'action' => 'totp_activation_refusee', 'detail' => null]);

            return;
        }
        $codes = Totp::nouveauxCodesSecours(max(1, (int) config('relais.totp_codes_secours')));
        $u->totp_secret = $secret;
        $u->totp_actif = true;
        $u->totp_dernier_pas = $pas;
        $u->totp_secours = array_map([Totp::class, 'empreinteSecours'], $codes);
        $u->totp_active_le = Format::maintenant();
        $u->save();
        session()->forget('totp_secret_en_attente');
        session()->put('panneau_totp_ok', true);
        DB::table('relais_audit')->insert(['quand' => Format::maintenant(), 'acteur' => (string) $u->email, 'action' => 'totp_active', 'detail' => count($codes).' codes de secours']);
        $this->codesMontres = $codes;
        $this->code = '';
        $this->message = 'Double authentification activée. Noter les codes de secours maintenant : ils ne seront plus montrés.';
    }

    public function desactiver(): void
    {
        $u = auth()->user();
        if (! $u->totp_actif) {
            return;
        }
        if (! DoubleAuthController::accepter($u, $this->code)) {
            $this->message = 'Code refusé : la désactivation exige un code valide (ou un code de secours).';

            return;
        }
        $u->totp_secret = null;
        $u->totp_actif = false;
        $u->totp_secours = null;
        $u->totp_dernier_pas = null;
        $u->totp_active_le = null;
        $u->save();
        session()->forget('panneau_totp_ok');
        DB::table('relais_audit')->insert(['quand' => Format::maintenant(), 'acteur' => (string) $u->email, 'action' => 'totp_desactive', 'detail' => null]);
        $this->code = '';
        $this->codesMontres = [];
        $this->message = config('relais.totp_obligatoire')
            ? 'Double authentification désactivée. Elle est obligatoire sur ce relais : l\'activer de nouveau pour rouvrir le panneau.'
            : 'Double authentification désactivée.';
    }

    public function nouveauxCodes(): void
    {
        $u = auth()->user();
        if (! $u->totp_actif) {
            return;
        }
        if (! DoubleAuthController::accepter($u, $this->code)) {
            $this->message = 'Code refusé : renouveler les codes de secours exige un code valide.';

            return;
        }
        $codes = Totp::nouveauxCodesSecours(max(1, (int) config('relais.totp_codes_secours')));
        $u->totp_secours = array_map([Totp::class, 'empreinteSecours'], $codes);
        $u->save();
        DB::table('relais_audit')->insert(['quand' => Format::maintenant(), 'acteur' => (string) $u->email, 'action' => 'totp_secours_renouveles', 'detail' => count($codes).' codes de secours']);
        $this->code = '';
        $this->codesMontres = $codes;
        $this->message = 'Nouveaux codes de secours : les anciens ne valent plus. Les noter maintenant.';
    }

    public function render()
    {
        $u = auth()->user();
        $secret = (string) session('totp_secret_en_attente', '');
        $emetteur = (string) config('identite.nom', 'Relais');

        return view('livewire.panneau.double-authentification', [
            'actif' => (bool) $u->totp_actif,
            'activeLe' => $u->totp_active_le ? (int) $u->totp_active_le : null,
            'restants' => count((array) ($u->totp_secours ?? [])),
            'obligatoire' => (bool) config('relais.totp_obligatoire'),
            'enAttente' => $secret !== '',
            'cle' => $secret !== '' ? Totp::lisible($secret) : null,
            'lien' => $lien = ($secret !== '' ? Totp::lien($emetteur, (string) $u->email, $secret) : null),
            // Le CODE QR du lien (24/11/2026), dessiné ici en PHP pur (App\Relais\QrCode) : aucun service externe, rien que le navigateur aille chercher.
            'qr' => $lien !== null ? QrCode::encoder($lien)->svg(4, 'Code QR de la clé de configuration') : null,
        ]);
    }
}
