'use strict';
/* =============================================================================
 * Adaptateur : fait tourner le VRAI relais Laravel (apps/web) à la place de relais.js,
 * pour rejouer les MÊMES scénarios du banc contre le code destiné au cPanel.
 *
 *   SIGH_RELAIS=laravel node --no-warnings banc/run.js R6 R13 R23
 *
 * Même contrat que relais.js : --port --db --banc --seuil-battement ; signale `pret` par IPC
 * (avec le port RÉEL et le pid du serveur PHP, que le banc tue avec l'adaptateur).
 * Base : un SQLite jetable migré par `php artisan migrate` ; serveur : le serveur intégré de PHP.
 *
 * STABILITÉ EN PARALLÈLE (24/11/2026) : deux causes PROUVÉES d'échec quand plusieurs bancs tournent ensemble.
 *  1. ÉTAT PARTAGÉ : chaque instance écrivait `apps/web/bootstrap/cache/packages.php` et `services.php` (et les vues
 *     compilées de `storage/framework/views`) ; sous Windows, deux `rename()` simultanés du même fichier échouent
 *     (« Access is denied (code: 5) ») : migration impossible, relais absent, scénario bloqué. Désormais chaque
 *     instance a SES caches dans son dossier jetable (APP_*_CACHE, VIEW_COMPILED_PATH) : rien n'est écrit dans apps/web.
 *  2. PORT : `php -S` exige un port fixé d'avance ; il est tiré du système (bind 0) au dernier moment et, si un
 *     autre processus le prend entre-temps (PHP sort aussitôt), un autre port est tiré. Le port annoncé est celui
 *     où CE serveur PHP répond (il est vivant et /up répond 200).
 * Et pour la vitesse (le serveur de PHP traite une requête à la fois) : configuration et routes mises en cache
 * PAR INSTANCE (`config:cache`, `route:cache` dans le dossier jetable).
 * ========================================================================== */
const { spawn, spawnSync } = require('node:child_process');
const fs = require('node:fs');
const net = require('node:net');
const path = require('node:path');
const http = require('node:http');
const arg = (n, d) => { const a = process.argv.find((x) => x.startsWith('--' + n + '=')); return a ? a.split('=').slice(1).join('=') : d; };
const PORT_DEMANDE = +arg('port', 0); const DB = arg('db', path.join(require('node:os').tmpdir(), 'relais.sqlite'));
const SAUVEGARDES = arg('sauvegardes', DB + '.sauvegardes');
const WEB = path.resolve(__dirname, '..', '..', '..', 'apps', 'web');
/* Le dossier PROPRE à cette instance : à côté de sa base (le dossier jetable du monde du banc). */
const CACHES = DB + '.caches';
fs.mkdirSync(path.join(CACHES, 'vues'), { recursive: true });
const env = Object.assign({}, process.env, {
  APP_KEY: 'base64:' + require('node:crypto').randomBytes(32).toString('base64'), APP_ENV: 'local', APP_DEBUG: 'false', DB_CONNECTION: 'sqlite', DB_DATABASE: DB, SESSION_DRIVER: 'array',
  /* Le cache tient les compteurs des limites de débit (`throttle`) : sous `php -S`, chaque requête est un nouveau processus et un cache `array` repart vide,
     la limite ne comptait donc jamais (SAT1 : douze dépôts, aucun 429). La table `cache` de LA base jetable de cette instance (comme en production sur cPanel). */
  CACHE_STORE: 'database', QUEUE_CONNECTION: 'sync',
  LOG_CHANNEL: 'stderr', RELAIS_SECRET_MERE: 'secret-mere', RELAIS_SEUIL_BATTEMENT_MS: arg('seuil-battement', '300000'), RELAIS_BANC: arg('banc', '0') === '1' ? 'true' : 'false', RELAIS_SAUVEGARDES_DIR: SAUVEGARDES,
  RELAIS_TOTP_FICHIER_SECOURS: path.join(CACHES, 'totp-reinitialiser.txt'),
  APP_PACKAGES_CACHE: cache('packages.php'), APP_SERVICES_CACHE: cache('services.php'),
  APP_CONFIG_CACHE: cache('config.php'), APP_ROUTES_CACHE: cache('routes.php'), APP_EVENTS_CACHE: cache('events.php'),
  VIEW_COMPILED_PATH: path.join(CACHES, 'vues'),
});
/* Laravel ne tient pour absolu qu'un chemin commençant par « / » (pas « C:\ ») : sous Windows on lui donne le chemin RELATIF à apps/web. */
function cache(nom) { const abs = path.join(CACHES, nom); const rel = path.relative(WEB, abs); return path.isAbsolute(rel) ? abs.replace(/\\/g, '/') : rel.replace(/\\/g, '/'); }
fs.closeSync(fs.openSync(DB, 'a'));
const artisan = (...a) => spawnSync('php', ['artisan', ...a], { cwd: WEB, env, encoding: 'utf8' });
const m = artisan('migrate', '--force', '--no-interaction');
if (m.status !== 0) { console.error('migration impossible : ' + (m.stderr || m.stdout)); process.exit(2); }
/* Caches de CETTE instance (jamais bootstrap/cache du dépôt) : chaque requête ne relit plus toute la configuration. */
if (!fs.existsSync(path.join(CACHES, 'config.php'))) artisan('config:cache');
if (!fs.existsSync(path.join(CACHES, 'routes.php'))) artisan('route:cache');

/* OPcache (extension livrée avec PHP, souvent non chargée en ligne de commande) : une requête passe de ~250 ms à ~30 ms
   sous Windows ; le serveur de PHP ne traitant qu'une requête à la fois, c'est ce qui évite l'embouteillage quand
   plusieurs bancs tournent. Absent : on s'en passe (plus lent, pas faux). */
const OPCACHE = spawnSync('php', ['-d', 'zend_extension=opcache', '-d', 'opcache.enable_cli=1', '-r', 'exit(function_exists("opcache_get_status") ? 0 : 1);'], { encoding: 'utf8' }).status === 0
  ? ['-d', 'zend_extension=opcache', '-d', 'opcache.enable_cli=1'] : [];
const portDuSysteme =() => new Promise((ok) => { const s = net.createServer(); s.listen(0, '127.0.0.1', () => { const p = s.address().port; s.close(() => ok(p)); }); });
let php = null;
const fin = () => { try { if (php) php.kill('SIGKILL'); } catch (e) { /* déjà arrêté */ } process.exit(0); };
process.on('SIGTERM', fin); process.on('exit', () => { try { if (php) php.kill('SIGKILL'); } catch (e) { /* déjà arrêté */ } });

(async function demarrer(tentative) {
  if (tentative > 8) { console.error('relais Laravel : aucun port libre après 8 tentatives'); process.exit(3); }
  /* Un port demandé explicitement est essayé d'abord ; sinon (ou s'il est pris) le système en donne un. */
  const port = PORT_DEMANDE && tentative === 0 ? PORT_DEMANDE : await portDuSysteme();
  /* Comme `php artisan serve` : le serveur intégré tourne DEPUIS public/, avec le routeur de Laravel. */
  const proc = spawn('php', [...OPCACHE, '-S', `127.0.0.1:${port}`, '-t', '.', path.join(WEB, 'vendor/laravel/framework/src/Illuminate/Foundation/resources/server.php')],
    { cwd: path.join(WEB, 'public'), env, stdio: ['ignore', 'ignore', 'ignore'] });
  php = proc;
  let mort = false; proc.once('exit', () => { mort = true; });
  (function attendre(essais) {
    if (mort) { setTimeout(() => demarrer(tentative + 1), 50); return; } // port pris entre-temps : on en tire un autre
    http.get({ host: '127.0.0.1', port, path: '/up', timeout: 800 }, (r) => {
      r.resume();
      /* Répondu ET notre serveur toujours vivant : c'est bien lui qui écoute ce port. */
      setTimeout(() => { if (mort) { demarrer(tentative + 1); return; } if (process.send) process.send({ pret: true, port, pid_php: proc.pid }); }, 100);
    }).on('error', () => { if (essais > 80) process.exit(3); setTimeout(() => attendre(essais + 1), 150); });
  })(0);
})(0);
