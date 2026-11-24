<?php

use App\Http\Controllers\DemandeAccesController;
use Illuminate\Support\Facades\Route;

/*
| LA DEMANDE D'ACCÈS PAR LE RELAIS (Direction, 24/11/2026 : « FAUT CRÉER CES ROUTES »). Sans session ni CSRF, comme le contrat du relais.
| Poste : sans compte, bornées par adresse (`throttle:relais-acces`, cadence publiée par la mère), jamais de liste ; un jeton de suivi par demande.
| Mère : secret `x-mere`, comme les autres routes de la mère.
*/
Route::get('/acces/cle', [DemandeAccesController::class, 'cle'])->middleware('throttle:relais-acces');
Route::post('/acces', [DemandeAccesController::class, 'deposer'])->middleware('throttle:relais-acces');
Route::post('/acces/etat', [DemandeAccesController::class, 'etat'])->middleware('throttle:relais-acces');
Route::post('/acces/annuler', [DemandeAccesController::class, 'annuler'])->middleware('throttle:relais-acces');

Route::post('/mere/acces/cle', [DemandeAccesController::class, 'publier']);
Route::get('/mere/acces/releve', [DemandeAccesController::class, 'releve']);
Route::post('/mere/acces/reponse', [DemandeAccesController::class, 'repondre']);
