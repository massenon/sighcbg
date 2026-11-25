// node --test tools/baguidi/graine-editeur.test.mjs : contrôle de fuite des coordonnées de l'éditeur, sur un dépôt git TEMPORAIRE et des valeurs FICTIVES.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, writeFileSync, rmSync, mkdirSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { tmpdir } from 'node:os';
import { execFileSync } from 'node:child_process';
import { graineDe, valeursPrivees, controleFuite, relaisDe } from './graine-editeur.mjs';

const fictif = {
  _note: 'note',
  editeur: { titre: 'ÉDITEUR', nom: 'Prénom FICTIF', fonction: 'Fonction fictive de test', telephones: ['+000 11 22 33 44'], courriels: ['fictif@exemple.invalid'] },
  editeurAdditionnel: { titre: 'ÉDITEUR (avec)', nom: 'Second FICTIF' },
  maitriseOeuvre: { titre: 'MAÎTRISE D’ŒUVRE', nom: 'Structure FICTIVE', description: 'Cabinet fictif d’essai', projet: 'Projet fictif d’essai' },
  version: 'Version 0',
};

function depot(fichiers) {
  const d = mkdtempSync(join(tmpdir(), 'fuite-'));
  const git = (...a) => execFileSync('git', a, { cwd: d, stdio: 'ignore' });
  git('init', '-q');
  git('config', 'user.email', 'essai@exemple.invalid');
  git('config', 'user.name', 'essai');
  git('config', 'core.autocrlf', 'false');
  writeFileSync(join(d, '.gitignore'), 'livraison/\n');
  for (const [f, c] of Object.entries(fichiers)) {
    mkdirSync(dirname(join(d, f)), { recursive: true });
    writeFileSync(join(d, f), c);
  }
  git('add', '-A');
  git('commit', '-q', '-m', 'essai');
  return d;
}

test('la graine ne garde que les trois clés, les valeurs écartent titres et version', () => {
  assert.deepEqual(Object.keys(graineDe(fictif)), ['editeur', 'editeurAdditionnel', 'maitriseOeuvre']);
  const cles = valeursPrivees(fictif).map((v) => v.cle);
  assert.ok(cles.includes('editeur.telephones[0]') && cles.includes('maitriseOeuvre.projet'));
  assert.ok(!cles.some((c) => c.endsWith('.titre') || c === 'version' || c === '_note'));
});

test('un dépôt propre ne déclenche rien ; un fichier ignoré non plus', () => {
  const d = depot({ 'a.txt': 'rien de privé' });
  mkdirSync(join(d, 'livraison'));
  writeFileSync(join(d, 'livraison', 'manuel.txt'), 'Structure FICTIVE');
  assert.deepEqual(controleFuite(fictif, { racine: d }), []);
  rmSync(d, { recursive: true, force: true });
});

test('les fuites sont nommées par fichier et par clé, jamais par valeur (casse, apostrophe, séparateurs du téléphone)', () => {
  const d = depot({ 'doc.md': 'Contact : FICTIF@EXEMPLE.INVALID, tél. 00011.22.33.44', 'src/b.txt': "Cabinet fictif d'essai" });
  writeFileSync(join(d, 'nouveau.txt'), 'Second FICTIF'); // non suivi, non ignoré : un `git add -A` le prendrait
  const t = controleFuite(fictif, { racine: d });
  const vu = t.map((x) => `${x.ou}|${x.cle}`).sort();
  assert.deepEqual(vu, ['doc.md|editeur.courriels[0]', 'doc.md|editeur.telephones[0]', 'nouveau.txt|editeurAdditionnel.nom', 'src/b.txt|maitriseOeuvre.description']);
  assert.ok(!JSON.stringify(t).includes('FICTIF'));
  rmSync(d, { recursive: true, force: true });
});

test('l’adresse du relais (clé relais) : normalisée, refusée hors https, cherchée entière ET par son nom d’hôte', () => {
  const avec = { ...fictif, relais: 'https://relais.exemple.bj/' };
  assert.equal(relaisDe(avec), 'https://relais.exemple.bj');
  assert.equal(relaisDe(fictif), null);
  assert.throws(() => relaisDe({ relais: 'http://relais.exemple.bj' }), (e) => !e.message.includes('exemple'));
  assert.throws(() => relaisDe({ relais: 'https://relais.exemple.bj/chemin' }));
  const cles = valeursPrivees(avec).map((v) => v.cle);
  assert.ok(cles.includes('relais') && cles.includes('relais (nom d’hôte)'));
  assert.deepEqual(Object.keys(graineDe(avec)), ['editeur', 'editeurAdditionnel', 'maitriseOeuvre'], 'la graine des coordonnées ne porte pas le relais');
  const d = depot({ 'guide.md': 'Déposer sur RELAIS.exemple.bj puis tester' });
  assert.deepEqual(controleFuite(avec, { racine: d }).map((x) => `${x.ou}|${x.cle}`), ['guide.md|relais (nom d’hôte)']);
  rmSync(d, { recursive: true, force: true });
});

test('un message de commit qui porte une valeur est une fuite', () => {
  const d = depot({ 'a.txt': 'x' });
  writeFileSync(join(d, 'a.txt'), 'y');
  execFileSync('git', ['commit', '-q', '-am', 'merci à Prénom FICTIF'], { cwd: d, stdio: 'ignore' });
  assert.deepEqual(controleFuite(fictif, { racine: d }).map((x) => x.cle), ['editeur.nom']);
  rmSync(d, { recursive: true, force: true });
});
