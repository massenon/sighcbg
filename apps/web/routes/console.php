<?php

use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

/* Purge quotidienne de l'AUDIT (jamais des enveloppes). Sur cPanel, c'est le cron d'une minute `schedule:run` qui la déclenche. */
Illuminate\Support\Facades\Schedule::command('relais:purger --oui')->dailyAt('03:10');

/* ADR-0010 : nettoyage quotidien des BOÎTES d'appareil accusées par la mère (jamais le journal de la mère). */
Illuminate\Support\Facades\Schedule::command('relais:nettoyer --oui')->dailyAt('03:20');

/* Surveillance chaque minute : marque le passage du cron (écran Hébergement) et lève ou résout les alertes. */
Illuminate\Support\Facades\Schedule::command('relais:surveiller')->everyMinute();

/* Export quotidien de la base du relais. */
Illuminate\Support\Facades\Schedule::command('relais:exporter')->dailyAt('03:00');

/* ADR-0009 : envoi des SMS déposés par la mère, chaque minute (plafond du jour, cinq tentatives, effacement après envoi). Aucun démon : le cron `schedule:run`. */
Illuminate\Support\Facades\Schedule::command('relais:sms-envoyer')->everyMinute()->withoutOverlapping();

/* Lot K (consigne (e) du 24/11/2026) : secours de la double authentification par FICHIER déposé sur le serveur (sans SSH). Rien à faire tant que le fichier n'existe pas. */
Illuminate\Support\Facades\Schedule::command('relais:totp-reinitialiser --fichier')->everyMinute()->withoutOverlapping();
