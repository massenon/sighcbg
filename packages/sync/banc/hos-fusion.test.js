'use strict';
/* Rejoue, avec le miroir JS de la mère du banc, les VECTEURS de l'hospitalisation (packages/domaine/test/vecteurs/hos_fusion.json) que le domaine Dart rejoue aussi : une règle, deux lecteurs. */
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const path = require('path');
const { decider, refusDroit, ORIGINES } = require('./hos-fusion.js');

const V = JSON.parse(fs.readFileSync(path.join(__dirname, '..', '..', 'domaine', 'test', 'vecteurs', 'hos_fusion.json'), 'utf8'));

for (const c of V.decisions) {
  test(c.nom, () => {
    const d = decider({ collection: c.collection, type: c.type, champs: c.champs, actuel: c.actuel || null, maintenant: c.maintenant, prescription: c.prescription || null, administrations: c.administrations || [] });
    assert.equal(d.refus ? d.refus[0] : null, c.attendu.refus);
    assert.deepEqual(d.ecrire, c.attendu.ecrire);
    assert.deepEqual(d.alertes.map((a) => a.code), c.attendu.alertes);
    assert.equal(d.rejeu, c.attendu.rejeu);
  });
}

for (const c of V.droits.cas) {
  test(c.nom, () => {
    const r = refusDroit(c.collection, c.type, Object.assign({}, c.champs, { roleAuteur: c.role }), []);
    assert.equal(r ? r[0] : null, c.attendu);
  });
}

test('les trois gestes et leurs origines sont ceux du référentiel Dart', () => {
  const src = fs.readFileSync(path.join(__dirname, '..', '..', 'domaine', 'lib', 'src', 'droits', 'gestes_reserves.dart'), 'utf8');
  for (const [g, roles] of Object.entries(ORIGINES)) {
    const bloc = src.slice(src.indexOf("id: geste", src.indexOf("'" + g + "'")) - 10);
    const m = /rolesDefaut: \[([^\]]*)\]/.exec(src.slice(src.indexOf("'" + g + "';")));
    assert.ok(src.includes("'" + g + "'"), g);
    // l'entrée du référentiel qui suit la déclaration de la constante porte exactement ces rôles
    const entree = src.split('GesteReserve(').find((x) => x.includes("id: " + (g === 'hos_deposer_soins' ? 'gesteHosDeposerSoins' : g === 'hos_deposer_ordres' ? 'gesteHosDeposerOrdres' : 'gesteHosDeposerReglement') + ','));
    assert.ok(entree, g);
    const r = /rolesDefaut: \[([^\]]*)\]/.exec(entree);
    assert.deepEqual(r[1].split(',').map((x) => x.trim().replace(/'/g, '')), roles, g);
  }
});
