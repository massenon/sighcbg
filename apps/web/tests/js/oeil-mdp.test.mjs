// Garde de l'œil « afficher le mot de passe » du panneau : (1) tout champ mot de passe des vues est enveloppé dans `.mdp` avec le bouton, (2) le bouton est
// accessible (type=button, aria-label, aria-pressed), (3) le script bascule le type du champ, tient aria-* à jour et ne lit jamais la valeur,
// (4) la feuille ne porte que des variables CSS. Usage : node --test tests/js/oeil-mdp.test.mjs (depuis apps/web)
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';

const web = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const lire = (f) => readFileSync(join(web, f), 'utf8');
const parcourir = (d) => readdirSync(d).flatMap((f) => (statSync(join(d, f)).isDirectory() ? parcourir(join(d, f)) : [join(d, f)]));
const vues = parcourir(join(web, 'resources/views')).filter((f) => f.endsWith('.blade.php'));

test('chaque champ mot de passe est dans un .mdp avec le bouton de l\'œil', () => {
  const fautes = [];
  let total = 0;
  for (const f of vues) {
    const t = readFileSync(f, 'utf8').replace(/\{\{--[\s\S]*?--\}\}/g, (c) => ' '.repeat(c.length));
    for (const m of t.matchAll(/<input [^>]*type="password"[^>]*>/g)) {
      total++;
      const apres = t.slice(m.index + m[0].length, m.index + m[0].length + 40);
      const avant = t.slice(Math.max(0, m.index - 30), m.index);
      if (!/<span class="mdp">$/.test(avant) || !apres.startsWith("@include('panneau._oeil')</span>")) fautes.push(f.replace(web, '') + ' : ' + m[0].slice(0, 60));
    }
  }
  assert.ok(total >= 9, `au moins 9 champs mot de passe attendus, trouvés : ${total}`);
  assert.deepEqual(fautes, []);
});

test('le bouton est un vrai bouton accessible, sans ressource externe', () => {
  const b = lire('resources/views/panneau/_oeil.blade.php');
  assert.match(b, /<button type="button" class="oeil-mdp" data-oeil-mdp aria-pressed="false" aria-label="Afficher le mot de passe"/);
  assert.match(b, /title="Afficher le mot de passe"/);
  assert.ok(!/https?:|xmlns/.test(b.replace(/\{\{--[\s\S]*?--\}\}/g, '')));
});

test('le script est chargé par la page de connexion et par la coque du panneau', () => {
  assert.match(lire('resources/views/panneau/connexion.blade.php'), /js\/oeil-mdp\.js/);
  assert.match(lire('resources/views/layouts/panneau.blade.php'), /js\/oeil-mdp\.js/);
});

test('la feuille de l\'œil n\'emploie que des variables CSS pour les couleurs', () => {
  const css = lire('public/css/panneau.css');
  const bloc = css.slice(css.indexOf('Œil « afficher'));
  assert.ok(bloc.includes('.oeil-mdp'));
  assert.ok(!/#[0-9a-fA-F]{3,8}\b|\brgba?\(/.test(bloc));
  assert.match(bloc, /color: var\(--c-texte-doux\)/);
});

// ---- Comportement : un faux DOM minimal, le script réel ----
function monter() {
  const ecouteurs = {};
  const champ = { type: 'password', get value() { throw new Error('la valeur saisie ne doit jamais être lue'); } };
  const attrs = { 'aria-pressed': 'false', 'aria-label': 'Afficher le mot de passe' };
  const enveloppe = { querySelector: () => champ };
  const bouton = { title: 'Afficher le mot de passe', getAttribute: (n) => attrs[n], setAttribute: (n, v) => { attrs[n] = v; }, closest: (s) => (s === '.mdp' ? enveloppe : s === '[data-oeil-mdp]' ? bouton : null) };
  const classes = new Set();
  const document = {
    addEventListener: (n, f) => { ecouteurs['d:' + n] = f; },
    querySelectorAll: () => [bouton],
    documentElement: { classList: { add: (c) => classes.add(c) } },
  };
  const window = { addEventListener: (n, f) => { ecouteurs['w:' + n] = f; } };
  vm.runInNewContext(lire('public/js/oeil-mdp.js'), { document, window, Array });
  const cliquer = () => ecouteurs['d:click']({ target: bouton, preventDefault() {} });
  return { champ, attrs, bouton, cliquer, ecouteurs, classes };
}

test('masqué au départ ; un clic l\'affiche, un second le masque ; aria-pressed et libellé suivent', () => {
  const { champ, attrs, bouton, cliquer, classes } = monter();
  assert.ok(classes.has('js-oeil'));
  assert.equal(champ.type, 'password');
  cliquer();
  assert.equal(champ.type, 'text');
  assert.equal(attrs['aria-pressed'], 'true');
  assert.equal(attrs['aria-label'], 'Masquer le mot de passe');
  assert.equal(bouton.title, 'Masquer le mot de passe');
  cliquer();
  assert.equal(champ.type, 'password');
  assert.equal(attrs['aria-pressed'], 'false');
  assert.equal(attrs['aria-label'], 'Afficher le mot de passe');
});

test('le champ redevient masqué à la restauration de la page et après une navigation Livewire', () => {
  for (const evenement of ['w:pageshow', 'd:livewire:navigated']) {
    const { champ, cliquer, ecouteurs, attrs } = monter();
    cliquer();
    assert.equal(champ.type, 'text');
    ecouteurs[evenement]();
    assert.equal(champ.type, 'password');
    assert.equal(attrs['aria-pressed'], 'false');
  }
});
