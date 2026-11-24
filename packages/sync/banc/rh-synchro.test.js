'use strict';
/* Rejoue, avec le miroir JS de la mère du banc, les VECTEURS du module RH (packages/domaine/test/vecteurs/rh_synchro.json) que le domaine Dart rejoue aussi : une règle, deux lecteurs. */
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const path = require('path');
const { decider, refusDroit, gesteDe, ORIGINES } = require('./rh-synchro.js');

const V = JSON.parse(fs.readFileSync(path.join(__dirname, '..', '..', 'domaine', 'test', 'vecteurs', 'rh_synchro.json'), 'utf8'));

for (const c of V.decisions) {
  test(c.nom, () => {
    const d = decider({ type: c.type, champs: c.champs, actuel: c.actuel || null, existantes: c.existantes || [], maintenant: c.maintenant });
    assert.equal(d.refus ? d.refus[0] : null, c.attendu.refus);
    assert.equal(JSON.stringify(d.ecrire), JSON.stringify(c.attendu.ecrire));
    assert.deepEqual(d.alertes.map((a) => a.code), c.attendu.alertes);
    assert.equal(d.rejeu, c.attendu.rejeu);
  });
}

for (const c of V.droits) test(c.nom, () => assert.equal(gesteDe(c.champs), c.geste));

test('droit relu : rôle absent, rôle sans le geste, rôle d’origine', () => {
  assert.equal(refusDroit({ version: 1 }, [])[0], 'ROLE_AUTEUR_ABSENT');
  assert.equal(refusDroit({ version: 1, roleAuteur: 'infirmier' }, [])[0], 'DROIT_AFFECTATION_REQUIS');
  assert.equal(refusDroit({ version: 1, roleAuteur: 'rh' }, []), null);
  assert.equal(refusDroit({ version: 1, roleAuteur: 'rh' }, [{ role: 'rh', statut: 'actif', droitsGestes: { rh_affecter_poste: false } }])[0], 'DROIT_AFFECTATION_REQUIS');
});

test('les origines des vecteurs sont celles du référentiel Dart', () => {
  const src = fs.readFileSync(path.join(__dirname, '..', '..', 'domaine', 'lib', 'src', 'droits', 'gestes_reserves.dart'), 'utf8');
  const nom = { rh_affecter_poste: 'gesteRhAffecterPoste', rh_cloturer_affectation: 'gesteRhCloturerAffectation' };
  for (const [g, roles] of Object.entries(ORIGINES)) {
    const entree = src.split('GesteReserve(').find((x) => x.includes('id: ' + nom[g] + ','));
    assert.ok(entree, g);
    const r = /rolesDefaut: \[([^\]]*)\]/.exec(entree);
    assert.deepEqual(r[1].split(',').map((x) => x.trim().replace(/'/g, '')), roles, g);
  }
});
