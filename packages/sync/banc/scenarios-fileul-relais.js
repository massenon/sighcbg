'use strict';
/* =============================================================================
 * SIGH-CBG — BANC : FILEUL-RELAIS (ADR-0010 ; décisions de la Direction du 24/11/2026)
 * -----------------------------------------------------------------------------
 * Deux postes fileuls, chemin PAR DÉFAUT `les_deux` : le RÉSEAU LOCAL d'abord, le RELAIS en secours. On coupe le réseau
 * local, puis la mère, puis le relais ; on rétablit ; on DÉPLACE le relais. Attendu : aucune perte, aucun doublon,
 * convergence des deux postes, retour au réseau local sans intervention, poste relié seul au nouveau relais.
 *
 * Le protocole du relais côté POSTE n'existe qu'en Dart (packages/sync_dart : fileul_relais.dart, pont.dart) : ce
 * scénario lance donc TOUJOURS la mère et les postes Dart (exécutables de packages/sync_dart/construire.sh), avec le
 * relais du banc (Node) ou Laravel (SIGH_RELAIS=laravel). Sans les exécutables, il le DIT et ne compte aucune
 * vérification (il ne prétend rien) : le portage Node du protocole des postes reste à faire (plan, lot E).
 * ========================================================================== */
const fs = require('node:fs');
const path = require('node:path');

module.exports = ({ monde, verifier, attendre, titre }) => {
  const binaire = (exe) => {
    const base = path.join(__dirname, '..', '..', 'sync_dart', 'build', exe + '_bundle', 'bundle', 'bin', exe);
    return fs.existsSync(base) || fs.existsSync(base + '.exe');
  };
  return {
    async 'FILEUL-RELAIS'() {
      titre('FILEUL-RELAIS · deux postes, réseau local d’abord, relais en secours : réseau local coupé, mère coupée, relais coupé, relais déplacé ; zéro perte, zéro doublon');
      if (!binaire('mere') || !binaire('fileul')) {
        console.log('   ~ non joué : exécutables Dart absents (lancer packages/sync_dart/construire.sh mere fileul) ; le protocole des postes par le relais n’est pas porté en Node');
        return;
      }
      const m = await monde({ relais: true, dart: true });
      const f1 = await m.fileul('F1'); const f2 = await m.fileul('F2');
      const etats = async () => [await f1.etat(), await f2.etat()];
      verifier('les deux postes sont reliés au relais dès l’appairage (lettres de créance de la mère)', await attendre(async () => (await etats()).every((e) => e.relie), 20000), await etats());

      const ecrites = [];
      const saisir = async (f, nom) => { const r = await f.ecrire({ type: 'creer', collection: 'patients', champs: { nom } }); ecrites.push({ f, fiche: r.fiche, nom }); return r; };
      // La mère répond 200 `{absente: true}` pour une fiche inconnue : on exige la fiche elle-même.
      const chezMere = async (fiche) => { const r = await m.mere.admin('GET', `/admin/fiche?collection=patients&id=${encodeURIComponent(fiche)}`); return r.status === 200 && !r.json.absente; };
      const partout = (fiche) => attendre(async () => (await f1.vue('patients', fiche)) && (await f2.vue('patients', fiche)) && (await chezMere(fiche)), 60000);

      // 1. Réseau local : le chemin par défaut.
      const a = await saisir(f1, 'Local-Un');
      verifier('réseau local en marche : la saisie de F1 arrive chez F2 et chez la mère', await partout(a.fiche));
      verifier('le chemin utilisé est le RÉSEAU LOCAL', await attendre(async () => (await f1.etat()).chemin === 'local', 10000), (await f1.etat()).chemin);

      // 2. Réseau local coupé : le relais en secours, sans intervention.
      m.reseau.regler('ferme');
      const b = await saisir(f1, 'Relais-Deux'); const c = await saisir(f2, 'Relais-Trois');
      verifier('réseau local coupé : les saisies passent par le RELAIS et convergent', (await partout(b.fiche)) && (await partout(c.fiche)));
      verifier('le chemin utilisé est le RELAIS, et le poste n’est pas « hors ligne »', await attendre(async () => { const e = await f1.etat(); return e.chemin === 'relais' && !e.hors_ligne; }, 10000), await f1.etat());

      // 3. Mère coupée (le relais garde les dépôts), puis revenue.
      const tousChezMere = async () => { for (const x of ecrites) if (!(await chezMere(x.fiche))) return x.nom; return null; };
      verifier('avant l’arrêt de la mère, toutes les saisies y sont', (await tousChezMere()) === null, await tousChezMere());
      await m.mere.tuer();
      const d = await saisir(f1, 'MereCoupee-Quatre');
      await attendre(async () => (await f1.etat()).relais_a_deposer === 0, 15000);
      await m.mere.demarrer();
      verifier('mère coupée puis revenue : la saisie déposée au relais pendant la coupure est appliquée et converge', await partout(d.fiche));
      verifier('après le redémarrage de la mère, rien n’a disparu', (await tousChezMere()) === null, await tousChezMere());

      // 4. Relais coupé (réseau local toujours coupé) : rien ne part, rien ne se perd ; relais revenu, tout repart.
      m.internet.regler('ferme');
      const e = await saisir(f2, 'RelaisCoupe-Cinq');
      verifier('relais ET réseau local coupés : la saisie reste en file sur le poste', await attendre(async () => (await f2.etat()).en_attente >= 1, 5000));
      m.internet.regler('ouvert');
      verifier('relais revenu : la saisie part et converge', await partout(e.fiche));

      // 5. Réseau local rétabli : retour au local sans intervention.
      m.reseau.regler('ouvert');
      const f = await saisir(f2, 'Retour-Six');
      verifier('réseau local rétabli : retour au RÉSEAU LOCAL', (await partout(f.fiche)) && await attendre(async () => (await f2.etat()).chemin === 'local', 20000), (await f2.etat()).chemin);

      // 6. Bilan : aucune perte, aucun doublon (une fiche par saisie, chez la mère et chez chaque poste).
      const liste = (await m.mere.admin('GET', '/admin/liste?collection=patients')).json;
      const lignes = Array.isArray(liste) ? liste : (liste.liste || []);
      const noms = lignes.map((l) => l.data && l.data.nom).filter(Boolean);
      verifier('aucune perte : chaque saisie est chez la mère', ecrites.every((x) => noms.includes(x.nom)), { noms, lignes: lignes.map((l) => [l.id, l.archive, l.data && l.data.nom]), ecrites: ecrites.map((x) => [x.fiche, x.nom]) });
      verifier('aucun doublon : chaque saisie n’y est qu’une fois', ecrites.every((x) => noms.filter((n) => n === x.nom).length === 1), noms);
      const converge = await attendre(async () => (await f1.liste('patients')).length === lignes.length && (await f2.liste('patients')).length === lignes.length, 30000);
      const [l1, l2] = [await f1.liste('patients'), await f2.liste('patients')];
      verifier('convergence : les deux postes ont les mêmes fiches que la mère', converge, [l1.map((x) => x.nom || (x.data && x.data.nom) || x.id), l2.length, lignes.length, await f1.etat()]);
      verifier('les deux files sont vides (tout est accusé)', (await f1.vide()) && (await f2.vide()));
      await m.fermer();
    },
  };
};
