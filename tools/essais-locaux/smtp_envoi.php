<?php
// Lancé par smtp_courriel.py avec l'environnement d'un relais JETABLE (SQLite jetable, APP_KEY d'essai) : règle le SMTP comme le panneau puis envoie les courriels du relais.
$web = dirname(__DIR__, 2).'/apps/web';
require $web.'/vendor/autoload.php';
$app = require $web.'/bootstrap/app.php';
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
use App\Relais\ReglagesSmtp;
ReglagesSmtp::enregistrer([
    'hote' => '127.0.0.1', 'port' => (int) getenv('ESSAI_SMTP_PORT'), 'chiffrement' => 'aucun', 'utilisateur' => '',
    'expediteur' => 'admin@relais-essai.exemple.bj', 'expediteur_nom' => 'Clinique Baguidi',
    'repondre' => 'repondre-essai@example.test', 'repondre_nom' => 'Clinique Baguidi', 'verifier_certificat' => false,
], null);
ReglagesSmtp::envoyerTest('destinataire-essai@example.test');
ReglagesSmtp::envoyer('destinataire-essai@example.test', new App\Mail\CoffreCleMail(['v' => 1, 'sel' => 'ESSAI', 'iv' => 'ESSAI', 'chiffre' => 'ESSAI-COFFRE-FACTICE']));
echo "ENVOYE\n";
