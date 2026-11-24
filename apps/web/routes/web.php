<?php

use App\Http\Controllers\ConsultationController;
use App\Http\Controllers\DoubleAuthController;
use App\Http\Controllers\PanneauAuthController;
use App\Http\Controllers\SmtpController;
use App\Livewire\Panneau\Alertes;
use App\Livewire\Panneau\Appareils;
use App\Livewire\Panneau\Boites;
use App\Livewire\Panneau\Codes;
use App\Livewire\Panneau\Consultation;
use App\Livewire\Panneau\DoubleAuthentification;
use App\Livewire\Panneau\Hebergement;
use App\Livewire\Panneau\Indicateurs;
use App\Livewire\Panneau\Journal;
use App\Livewire\Panneau\Opacite;
use App\Livewire\Panneau\Parametres;
use App\Livewire\Panneau\Sauvegarde;
use App\Livewire\Panneau\Superadmin;
use App\Livewire\Panneau\Synchronisation;
use App\Livewire\Panneau\TableauClinique;
use App\Livewire\Panneau\Tableau;
use Illuminate\Support\Facades\Route;

// L'accueil renvoie au panneau. La seule page publique du relais est le questionnaire de satisfaction par jeton (routes/satisfaction.php), sans lien vers le panneau.
Route::redirect('/', '/panneau');

// Consigne (a) du 24/11/2026 : le panneau (connexion comprise) n'est joignable que depuis les adresses autorisées (RELAIS_PANNEAU_ADRESSES).
Route::prefix('panneau')->middleware('adresses-panneau')->group(function () {
    Route::get('/connexion', [PanneauAuthController::class, 'formulaire'])->name('panneau.connexion')->middleware('guest');
    Route::post('/connexion', [PanneauAuthController::class, 'connecter'])->name('panneau.connexion.envoi')->middleware(['guest', 'throttle:panneau-connexion']);

    // Les écrans du module RLS (maquette), chacun une page Livewire, plus « Synchronisation » (lot RLS-SYNC). Tout est derrière l'authentification ET réservé au superadmin.
    // Lot K (consigne (e)) : la double authentification (`totp`) s'interpose après le mot de passe ; la saisie du code et la page d'activation lui échappent.
    Route::middleware(['auth', 'superadmin', 'totp'])->group(function () {
        Route::get('/totp', [DoubleAuthController::class, 'formulaire'])->name('panneau.totp');
        Route::post('/totp', [DoubleAuthController::class, 'verifier'])->name('panneau.totp.envoi')->middleware('throttle:panneau-connexion');
        Route::get('/securite', DoubleAuthentification::class)->name('panneau.securite');
        Route::get('/', Tableau::class)->name('panneau.tableau');
        // Lecture seule : indicateurs agrégés non nominatifs publiés par la mère (ADR-0007). Aucune route d'écriture n'existe pour cette page.
        Route::get('/clinique', TableauClinique::class)->name('panneau.clinique');
        Route::get('/appareils', Appareils::class)->name('panneau.appareils');
        Route::get('/boites', Boites::class)->name('panneau.boites');
        Route::get('/codes', Codes::class)->name('panneau.codes');
        Route::get('/indicateurs', Indicateurs::class)->name('panneau.indicateurs');
        Route::get('/synchronisation', Synchronisation::class)->name('panneau.synchronisation');
        Route::get('/alertes', Alertes::class)->name('panneau.alertes');
        Route::get('/journal', Journal::class)->name('panneau.journal');
        Route::get('/superadmin', Superadmin::class)->name('panneau.superadmin');
        Route::get('/parametres', Parametres::class)->name('panneau.parametres');
        Route::get('/hebergement', Hebergement::class)->name('panneau.hebergement');
        Route::get('/sauvegarde', Sauvegarde::class)->name('panneau.sauvegarde');
        Route::get('/opacite', Opacite::class)->name('panneau.opacite');
        Route::get('/consultation', Consultation::class)->name('panneau.consultation');
        Route::get('/consultation/appareils', [ConsultationController::class, 'appareils'])->name('panneau.consultation.appareils');
        Route::get('/consultation/enveloppes', [ConsultationController::class, 'enveloppes'])->name('panneau.consultation.enveloppes');
        Route::get('/consultation/reglage', [ConsultationController::class, 'reglage'])->name('panneau.consultation.reglage');
        Route::post('/consultation/reglage', [ConsultationController::class, 'enregistrerReglage'])->name('panneau.consultation.reglage.envoi');
        Route::post('/consultation/coffre/envoyer', [ConsultationController::class, 'envoyerCoffre'])->name('panneau.consultation.coffre.envoi');
        Route::get('/smtp', [SmtpController::class, 'reglage'])->name('panneau.smtp');
        Route::post('/smtp', [SmtpController::class, 'enregistrer'])->name('panneau.smtp.envoi');
        Route::post('/smtp/test', [SmtpController::class, 'tester'])->name('panneau.smtp.test')->middleware('throttle:5,1');
        Route::post('/deconnexion', [PanneauAuthController::class, 'deconnecter'])->name('panneau.deconnexion');
    });
});
