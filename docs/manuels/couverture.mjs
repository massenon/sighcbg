// PAGE DE GARDE DES MANUELS : bloc « ÉDITEUR », éditeur additionnel, bloc « MAÎTRISE D'ŒUVRE » et ligne de version, insérés dans la section
// `.couverture` de chaque manuel par docs/manuels/generer.mjs (une seule implémentation pour les 16 manuels).
//
// COUVERTURE (décision de la Direction du 24/11/2026 : le dépôt étant public, les PDF versionnés PORTENT les coordonnées de l'éditeur ; aucun garde-fou) :
//   - le fichier de couverture est lu HORS DU DÉPÔT : (1) le fichier désigné par la variable d'environnement SIGH_COUVERTURE, sinon (2) ~/.sigh-cbg/couverture.json
//     (dossier de l'utilisateur). La couverture RÉELLE est celle de TOUS les manuels, y compris ceux de docs/manuels/ ;
//   - sans fichier (ou avec --neutre), la couverture NEUTRE (« Éditeur : voir l'écran Contactez l'éditeur du logiciel », aucune donnée personnelle) : la console le dit, jamais d'échec ;
//   - un fichier incomplet est une erreur de saisie : le script s'arrête en disant quel champ manque.
// Le fichier de couverture reste hors du dépôt (le contrôle d'identité parcourt le disque).
//
// DÉCISION DE LA DIRECTION DU 25/11/2026 (fait foi, remplace celle du 24/11 sur ce point) : les coordonnées de l'éditeur et de la maîtrise d'œuvre sont dans TOUS
// les manuels livrés, mais JAMAIS dans git. La couverture réelle n'est donc écrite que dans un PDF NON SUIVI : sous livraison/ (ignoré par git), ou hors du
// dépôt. Une sortie dans un dossier versionné (docs/manuels/…) reçoit la couverture NEUTRE, dite à la console. Commande des livrables réels :
// `node docs/manuels/generer-tous.mjs --livraison` (ou tools/baguidi/construire-livrables-prives.mjs, qui l'enchaîne avec les graines et le contrôle de fuite).
import { readFileSync, existsSync } from 'node:fs';
import { resolve, join, dirname, relative, isAbsolute } from 'node:path';
import { spawnSync } from 'node:child_process';
import { homedir } from 'node:os';
import { fileURLToPath } from 'node:url';

const ici = dirname(fileURLToPath(import.meta.url));
export const racineDepot = resolve(ici, '..', '..');
export const dossierLivraison = join(racineDepot, 'livraison', 'manuels');
const esc = (s) => String(s ?? '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);

/** Vrai si `chemin` ne peut pas entrer dans git : hors du dépôt, ou ignoré par git (livraison/…). Sans git, seul livraison/ est admis. */
export function sortieHorsGit(chemin) {
  const abs = resolve(chemin);
  const rel = relative(racineDepot, abs);
  if (rel.startsWith('..') || isAbsolute(rel)) return true;
  const posix = rel.replace(/\\/g, '/');
  // Sans --no-index : un fichier déjà suivi n'est jamais « ignoré », même dans un dossier ignoré.
  const r = spawnSync('git', ['check-ignore', '-q', posix], { cwd: racineDepot });
  if (r.status === 0) return true;
  if (r.status === 1) return false;
  return posix.split('/')[0] === 'livraison';
}

/** Rend { reelle, donnees, version } : le fichier de couverture s'il existe, sinon la couverture neutre (dite à la console). `neutre` : force la couverture neutre.
 *  `sortie` (le PDF à écrire) : dans un dossier suivi par git, la couverture est NEUTRE (décision du 25/11/2026 : aucune coordonnée dans git). */
export function lireCouverture(neutre = false, sortie = null) {
  const version = JSON.parse(readFileSync(join(ici, 'couverture.exemple.json'), 'utf8')).version;
  if (neutre) {
    console.log('Couverture NEUTRE (option --neutre).');
    return { reelle: false, version };
  }
  if (sortie && !sortieHorsGit(sortie)) {
    console.log(`Couverture NEUTRE : ${relative(racineDepot, resolve(sortie))} est dans un dossier suivi par git (les coordonnées de l'éditeur n'entrent jamais dans git). Couverture réelle : --livraison.`);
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

/** Le texte de gauche du pied de page : celui du manuel, suivi de l'éditeur et de la maîtrise d'œuvre quand la couverture est réelle (échappé). */
export function textePied(pied, couverture) {
  // Le pied dit exactement « SIGH-CBG — Manuel d’utilisation » (Direction, 25/11/2026) : l'éditeur et la maîtrise d'œuvre sont sur la page de garde, plus au pied.
  return pied;
  // eslint-disable-next-line no-unreachable
  if (!couverture.reelle) return pied;
  const d = couverture.donnees;
  const parts = [d.editeur?.nom && `Éditeur : ${esc(d.editeur.nom)}`, d.maitriseOeuvre?.nom && `Maîtrise d’œuvre : ${esc(d.maitriseOeuvre.nom)}`].filter(Boolean);
  return parts.length ? `${pied} · ${parts.join(' · ')}` : pied;
}

/** Le HTML de la garde (inséré avant `<div class="meta">`). */
export function htmlGarde(couverture) {
  const version = `<div class="garde-version">${esc(couverture.version)}</div>`;
  if (!couverture.reelle) {
    return `<div class="garde">${version}</div>`;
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
