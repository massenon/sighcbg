<?php

use App\Http\Controllers\ContactEditeurController;
use Illuminate\Support\Facades\Route;

/*
| Contact de l'éditeur (11/12/2026) : réservé à la mère, secret `x-mere` + signature du corps exact (comme les SMS).
*/
Route::post('/mere/contact-editeur', [ContactEditeurController::class, 'deposer']);
