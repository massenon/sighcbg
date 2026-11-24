// PAGE DE GARDE DES MANUELS : bloc « ÉDITEUR », éditeur additionnel, bloc « MAÎTRISE D'ŒUVRE » et ligne de version, insérés dans la section
// `.couverture` de chaque manuel par docs/manuels/generer.mjs (une seule implémentation pour les 16 manuels).
//
// COUVERTURE (décision de la Direction du 24/11/2026 : le dépôt étant public, les PDF versionnés PORTENT les coordonnées de l'éditeur ; aucun garde-fou) :
//   - le fichier de couverture est lu HORS DU DÉPÔT : (1) le fichier désigné par la variable d'environnement SIGH_COUVERTURE, sinon (2) ~/.sigh-cbg/couverture.json
//     (dossier de l'utilisateur). La couverture RÉELLE est celle de TOUS les manuels, y compris ceux de docs/manuels/ ;
//   - sans fichier (ou avec --neutre), la couverture NEUTRE (« Éditeur : voir l'écran Contactez l'éditeur du logiciel », aucune donnée personnelle) : la console le dit, jamais d'échec ;
//   - un fichier incomplet est une erreur de saisie : le script s'arrête en disant quel champ manque.
// Le fichier de couverture reste hors du dépôt (le contrôle d'identité parcourt le disque).
import { readFileSync, existsSync } from 'node:fs';
import { resolve, join, dirname } from 'node:path';
import { homedir } from 'node:os';
import { fileURLToPath } from 'node:url';

const ici = dirname(fileURLToPath(import.meta.url));
export const racineDepot = resolve(ici, '..', '..');
export const dossierLivraison = join(racineDepot, 'livraison', 'manuels');
const esc = (s) => String(s ?? '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);

/** Rend { reelle, donnees, version } : le fichier de couverture s'il existe, sinon la couverture neutre (dite à la console). `neutre` : force la couverture neutre. */
export function lireCouverture(neutre = false) {
  const version = JSON.parse(readFileSync(join(ici, 'couverture.exemple.json'), 'utf8')).version;
  if (neutre) {
    console.log('Couverture NEUTRE (option --neutre).');
    return { reelle: false, version };
  }
  const defaut = join(homedir(), '.sigh-cbg', 'couverture.json');
  const f = resolve(process.env.SIGH_COUVERTURE || defaut);
  if (!existsSync(f)) {
    console.warn(`Couverture NEUTRE : aucun fichier de couverture (${f}). Pour la couverture réelle, poser le fichier (structure de docs/manuels/couverture.exemple.json) dans ${defaut} ou définir SIGH_COUVERTURE.`);
    return { reelle: false, version };
  }
  const d = JSON.parse(readFileSync(f, 'utf8'));
  for (const c of ['editeur.nom', 'editeur.fonction', 'maitriseOeuvre.nom', 'version']) {
    if (!c.split('.').reduce((o, k) => o?.[k], d)) {
      console.error(`Couverture incomplète (${f}) : « ${c} » manque.`);
      process.exit(2);
    }
  }
  console.log('Couverture RÉELLE lue de ' + f);
  return { reelle: true, donnees: d, version: d.version };
}

/** Le HTML de la garde (inséré avant `<div class="meta">`). */
export function htmlGarde(couverture) {
  const version = `<div class="garde-version">${esc(couverture.version)}</div>`;
  if (!couverture.reelle) {
    return `<div class="garde">${version}<div class="garde-blocs"><div class="bloc editeur neutre"><div class="etiquette">ÉDITEUR</div>`
      + '<div class="detail">Éditeur : voir l’écran <strong>Contactez l’éditeur du logiciel</strong>.</div></div></div></div>';
  }
  const d = couverture.donnees;
  const e = d.editeur, a = d.editeurAdditionnel, m = d.maitriseOeuvre;
  const editeur = `<div class="bloc editeur"><div class="etiquette">${esc(e.titre || 'ÉDITEUR')}</div><div class="nom">${esc(e.nom)}</div>`
    + `<div class="fonction">${esc(e.fonction)}</div>`
    + (e.telephones?.length ? `<div class="coord">${e.telephones.map(esc).join(' · ')}</div>` : '')
    + (e.courriels?.length ? `<div class="coord">${e.courriels.map(esc).join('<br>')}</div>` : '')
    + (a?.nom ? `<div class="additionnel"><span class="etiquette">${esc(a.titre || 'ÉDITEUR')}</span> <span class="nom">${esc(a.nom)}</span></div>` : '')
    + '</div>';
  const moe = `<div class="bloc moe"><div class="etiquette">${esc(m.titre || 'MAÎTRISE D’ŒUVRE')}</div><div class="nom">${esc(m.nom)}</div>`
    + `<div class="fonction">${esc(m.description)}</div>${m.projet ? `<div class="coord">${esc(m.projet)}</div>` : ''}</div>`;
  return `<div class="garde">${version}<div class="garde-blocs">${editeur}${moe}</div></div>`;
}
