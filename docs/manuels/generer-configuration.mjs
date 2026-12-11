#!/usr/bin/env node
// MANUEL DE CONFIGURATION DU POSTE MÈRE ET DES POSTES FILEULS (réel, avec les données du serveur de la clinique) : écrit dans livraison/manuels/ (ignoré par git).
//
//   node docs/manuels/generer-configuration.mjs
//
// Le manuel réutilise les chapitres et les CAPTURES du manuel administrateur (réseau local, poste mère : installation, activation, tous les écrans du ruban, rattachement des fileuls).
// Les données du serveur de la clinique (machine, adresse locale, port, adresse du relais) sont lues dans le fichier PRIVÉ ~/.sigh-cbg/couverture.json (clés `serveur` et `relais`) :
// elles n'entrent JAMAIS dans git. L'assemblage se fait dans docs/manuels/src/.configuration-prive/ (ignoré par git).
import { readFileSync, writeFileSync, existsSync, mkdirSync, rmSync, cpSync } from 'node:fs';
import { join, dirname, resolve } from 'node:path';
import { homedir } from 'node:os';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const ici = dirname(fileURLToPath(import.meta.url));
const racine = resolve(ici, '..', '..');
const src = join(ici, 'src', 'configuration');
const admin = join(ici, 'src', 'admin');
const tmp = join(ici, 'src', '.configuration-prive');
const sortie = join(racine, 'livraison', 'manuels', 'Manuel-Configuration-Mere-et-Fileuls-SIGH-CBG.pdf');
const esc = (s) => String(s ?? '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);

const fichierPrive = process.env.SIGH_COUVERTURE || join(homedir(), '.sigh-cbg', 'couverture.json');
const prive = existsSync(fichierPrive) ? JSON.parse(readFileSync(fichierPrive, 'utf8')) : {};
const s = prive.serveur || {};
const adresse = s.adresseLocale || '<adresse du serveur>';
const port = s.port || 9000;
const relais = prive.relais || '';

rmSync(tmp, { recursive: true, force: true });
mkdirSync(tmp, { recursive: true });
let html = readFileSync(join(src, 'manuel.html'), 'utf8');
writeFileSync(join(tmp, 'manuel.css'), readFileSync(join(src, 'manuel.css')));
const tableau = `<table class="tableau"><thead><tr><th style="width:38%">Réglage</th><th>Valeur</th></tr></thead><tbody>
<tr><td>Machine du poste mère</td><td>${esc(s.machine || 'à renseigner')}</td></tr>
<tr><td>Adresse du serveur sur le réseau local</td><td><code>${esc(adresse)}</code> (à réserver dans la box)</td></tr>
<tr><td>Réseau des postes</td><td>${esc(s.reseau || 'à renseigner')}</td></tr>
<tr><td>Port de la mère</td><td><code>${esc(port)}</code></td></tr>
<tr><td>Adresse à saisir sur les fileuls</td><td><code>http://${esc(adresse)}:${esc(port)}</code></td></tr>
<tr><td>Adresse du relais web de la clinique</td><td>${relais ? `<code>${esc(relais)}</code>` : 'à renseigner'}</td></tr>
<tr><td>Rôle du serveur</td><td>Poste mère : allumé en permanence, sur onduleur, branché par câble, session Windows ouverte</td></tr>
<tr><td>Codes d’appairage</td><td>Sans expiration : à usage unique, annulables</td></tr>
</tbody></table>`;
html = html.replace('<!--DONNEES-SERVEUR-->', tableau)
  .replaceAll('<!--ADRESSE-LOCALE-->', esc(adresse)).replaceAll('<!--PORT-->', esc(port))
  .replace('<!--RELAIS-INSTALLATEUR-->', esc(relais));
writeFileSync(join(tmp, 'manuel.html'), html);

// Captures : toutes celles que les chapitres inclus citent (image et repères).
const sources = [html, readFileSync(join(admin, 'ch-poste-mere.html'), 'utf8'), readFileSync(join(admin, 'ch-reseau-local.html'), 'utf8')].join('\n');
const noms = new Set([...sources.matchAll(/data-capture="captures\/([^"]+)"/g)].map((m) => m[1]));
mkdirSync(join(tmp, 'captures'), { recursive: true });
let n = 0;
for (const nom of noms) {
  for (const ext of ['png', 'json']) {
    const f = join(admin, 'captures', `${nom}.${ext}`);
    if (existsSync(f)) {
      cpSync(f, join(tmp, 'captures', `${nom}.${ext}`));
      n++;
    }
  }
}
console.log(`Captures reprises : ${noms.size} écrans (${n} fichiers).`);

mkdirSync(dirname(sortie), { recursive: true });
const r = spawnSync(process.execPath, [join(ici, 'generer.mjs'), '--livraison', tmp, sortie], { stdio: 'inherit', cwd: racine });
rmSync(tmp, { recursive: true, force: true });
process.exit(r.status ?? 1);
