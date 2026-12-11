'use strict';
/* LE CANAL LOCAL CHIFFRÉ (10/12/2026) : miroir, pour le banc, de `sync_dart/lib/src/canal_local.dart`. Une requête de poste vers la mère Dart part DANS l'enveloppe du relais
   (`crypto.js` : AES-256-GCM, AAD `id|appareil|dir|n`) sur `POST /sync/local` ; la clé est dérivée de l'empreinte du jeton de l'appareil (appareil appairé) ou du code
   d'appairage (Argon2id 4 Mio, 3 passes, sel = SHA-256("sigh-appairage-local|" + uuid) tronqué à 16 octets). La mère Node du banc parle encore en clair : ce module ne sert
   qu'avec SIGH_MERE=dart. */
const crypto = require('node:crypto');
const { chiffrer, dechiffrer } = require('./crypto');

const sha256 = (t) => crypto.createHash('sha256').update(t).digest();
const cleDuJeton = (jeton) => sha256('sigh-local-v1|' + sha256(String(jeton).slice(String(jeton).indexOf('.') + 1)).toString('hex'));
const cleDuCode = (code, uuid) => crypto.argon2Sync('argon2id', { message: String(code), nonce: sha256('sigh-appairage-local|' + uuid).subarray(0, 16), parallelism: 1, tagLength: 32, memory: 4096, passes: 3 });

/* Un appel dans le canal : rend { status, json } comme `appel` du banc (le statut et le corps sont ceux de la requête intérieure). */
async function appelCanal(base, uuid, methode, chemin, { corps, jeton, code, schema } = {}) {
  const cle = code !== undefined ? cleDuCode(code, uuid) : cleDuJeton(jeton || '');
  const id = crypto.randomUUID();
  const env = chiffrer(cle, { m: methode, c: chemin, ...(corps ? { b: corps } : {}), ...(jeton ? { j: jeton } : {}), ...(schema ? { s: schema } : {}) }, { id, appareil: uuid, dir: 'local_vers_mere', n: 0 });
  const r = await fetch(base + '/sync/local', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ ...env, mode: code !== undefined ? 'code' : 'jeton' }) });
  let j = {}; try { j = await r.json(); } catch (e) { /* vide */ }
  if (r.status !== 200 || !j.ct) return { status: r.status, json: j };
  const rep = dechiffrer(cle, j);
  return { status: rep.statut, json: rep.corps || {} };
}

module.exports = { appelCanal, cleDuJeton, cleDuCode };
