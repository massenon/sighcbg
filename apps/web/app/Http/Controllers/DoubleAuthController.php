<?php

namespace App\Http\Controllers;

use App\Relais\Totp;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/**
 * Saisie du second facteur après le mot de passe (consigne (e) du 24/11/2026). Code à six chiffres de l'application d'authentification, ou code de secours (usage unique).
 * Chaque issue est journalisée (`totp_verifie`, `totp_secours_utilise`, `totp_refuse`), sans jamais le code saisi.
 */
class DoubleAuthController extends Controller
{
    public function formulaire(Request $r)
    {
        if (! $r->user()->totp_actif || $r->session()->get('panneau_totp_ok')) {
            return redirect()->route('panneau.tableau');
        }

        return view('panneau.totp');
    }

    public function verifier(Request $r): RedirectResponse
    {
        $u = $r->user();
        $saisi = trim((string) $r->input('code'));
        if (! $u->totp_actif) {
            return redirect()->route('panneau.tableau');
        }
        if (self::accepter($u, $saisi)) {
            $r->session()->regenerate();
            $r->session()->put('panneau_totp_ok', true);

            return redirect()->intended(route('panneau.tableau'));
        }
        DB::table('relais_audit')->insert(['quand' => (int) (microtime(true) * 1000), 'acteur' => (string) $u->email, 'action' => 'totp_refuse', 'detail' => $r->ip()]);

        return back()->withErrors(['code' => 'Code refusé : saisir le code à six chiffres affiché par l\'application d\'authentification, ou un code de secours.']);
    }

    /**
     * Accepte un code TOTP (pas jamais rejoué) ou un code de secours (consommé). Journalise l'issue positive. Partagé avec la page « Double authentification »
     * (désactivation, nouveaux codes de secours : le code courant est exigé).
     */
    public static function accepter($u, string $saisi): bool
    {
        $secret = (string) $u->totp_secret;
        if ($secret !== '' && ($pas = Totp::verifier($secret, $saisi, $u->totp_dernier_pas)) !== null) {
            $u->totp_dernier_pas = $pas;
            $u->save();
            DB::table('relais_audit')->insert(['quand' => (int) (microtime(true) * 1000), 'acteur' => (string) $u->email, 'action' => 'totp_verifie', 'detail' => null]);

            return true;
        }
        $empreinte = Totp::empreinteSecours($saisi);
        $restants = (array) ($u->totp_secours ?? []);
        foreach ($restants as $i => $e) {
            if (hash_equals((string) $e, $empreinte)) {
                unset($restants[$i]);
                $u->totp_secours = array_values($restants);
                $u->save();
                DB::table('relais_audit')->insert(['quand' => (int) (microtime(true) * 1000), 'acteur' => (string) $u->email, 'action' => 'totp_secours_utilise', 'detail' => count($restants).' code(s) de secours restant(s)']);

                return true;
            }
        }

        return false;
    }
}
