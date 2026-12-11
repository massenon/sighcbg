'use strict';
/* Scénario TOUT1 (décision de l'utilisateur du 10/12/2026, « tout synchroniser ») : les collections qui ne voyageaient pas (maternité, soins, banque de sang, paie…) ont une famille à la
   mère. Deux fileuls COUPÉS du réseau saisissent dans le même registre et modifient la même fiche, puis se reconnectent : aucune perte, aucun doublon de numéro de registre (la mère
   attribue le rang définitif d'un numéro provisoire), le conflit de champ est consigné, rien ne part vers un téléphone. Les règles vivent au domaine Dart (`tout_synchroniser.dart`) :
   la mère Node du banc n'en porte pas le miroir, le scénario exige SIGH_MERE=dart (comme P6). Essais unitaires : `sync_dart/test/tout_synchroniser_mere_test.dart`. */
module.exports = ({ monde, verifier, attendre, titre }) => ({
  async TOUT1() {
    titre('TOUT-SYNC-TOUT1 · deux fileuls coupés saisissent dans le même registre et la même fiche : à la reconnexion, rien de perdu, aucun numéro en double, conflit consigné, rien vers un téléphone');
    if (process.env.SIGH_MERE !== 'dart') { verifier('TOUT1 ignoré : les règles de la passe vivent au domaine Dart (SIGH_MERE=dart requis)', true); return; }
    const m = await monde({ relais: true });
    const f1 = await m.fileul('F1');
    const f2 = await m.fileul('F2');
    /* Le téléphone est appairé AVANT les écritures : un test de portée sur des données antérieures à l'appairage ne prouve rien. */
    const mob = await m.mobile('T1', { profil: 'soignant', fonction: 'infirmier' });
    const chez = async (f, c, id) => { const l = (await f.liste(c)).find((x) => x.id === id); return l && l.data; };

    /* Une grossesse connue des deux postes avant la coupure. */
    const g = await f1.ecrire({ type: 'creer', collection: 'grossesses', fiche: 'F1-GRO1', champs: { patiente: 'P-FICTIVE-1', terme: 30, statut: 'actif' } });
    verifier('la grossesse arrive chez l\'autre poste', await attendre(async () => !!(await chez(f2, 'grossesses', g.fiche)), 20000));

    /* COUPURE : chacun saisit de son côté. */
    m.reseau.regler('ferme');
    const base = { formatNumeroOrdre: 'N/{n}/{aaaa}', dateHeure: '2026-12-10T08:00', statut: 'actif' };
    const n1 = await f1.ecrire({ type: 'creer', collection: 'naissances', fiche: 'F1-NAI1', champs: { ...base, reference: 'N/PROV-F1-1/26', numeroOrdre: 'PROV-F1-1' } });
    const n2 = await f2.ecrire({ type: 'creer', collection: 'naissances', fiche: 'F2-NAI1', champs: { ...base, reference: 'N/PROV-F2-1/26', numeroOrdre: 'PROV-F2-1' } });
    const p1 = await f1.ecrire({ type: 'creer', collection: 'ptme', fiche: 'F1-PTME1', champs: { patiente: 'P-FICTIVE-1', statutVih: 'inconnu' } });
    await f1.ecrire({ type: 'modifier', collection: 'grossesses', fiche: g.fiche, champs: { terme: 31 } });
    await f2.ecrire({ type: 'modifier', collection: 'grossesses', fiche: g.fiche, champs: { terme: 32, risque: 'eleve' } });
    verifier('hors ligne, chaque poste voit SA naissance', !!(await chez(f1, 'naissances', n1.fiche)) && !!(await chez(f2, 'naissances', n2.fiche)));

    /* RECONNEXION. */
    m.reseau.regler('ouvert');
    verifier('les files se vident seules', await attendre(async () => (await f1.vide()) && (await f2.vide()), 30000));
    const ordres = async (f) => (await f.liste('naissances')).map((x) => x.data.numeroOrdre).sort();
    verifier('chaque poste voit les DEUX naissances, aux numéros définitifs N/1 et N/2 (aucun provisoire, aucun doublon)',
      await attendre(async () => JSON.stringify(await ordres(f1)) === JSON.stringify(['N/1/2026', 'N/2/2026']) && JSON.stringify(await ordres(f2)) === JSON.stringify(['N/1/2026', 'N/2/2026']), 30000),
      { f1: await ordres(f1), f2: await ordres(f2) });
    const refs = (await f1.liste('naissances')).map((x) => x.data.reference);
    verifier('deux références de registre distinctes, sans provisoire', new Set(refs).size === 2 && refs.every((r) => !String(r).includes('PROV-')), refs);
    const cs = (await m.mere.admin('GET', '/admin/conflits')).json.filter((c) => c.collection === 'grossesses');
    verifier('le conflit sur le terme est consigné à la mère, nommé par son champ', cs.length === 1 && cs[0].champ === 'terme', cs);
    verifier('le champ que seul l\'autre poste a touché est pris partout',
      await attendre(async () => (await chez(f1, 'grossesses', g.fiche) || {}).risque === 'eleve' && (await chez(f2, 'grossesses', g.fiche) || {}).risque === 'eleve', 20000));
    verifier('la fiche PTME (sensible) arrive à l\'autre poste', await attendre(async () => !!(await chez(f2, 'ptme', p1.fiche)), 20000));

    /* Jamais vers un téléphone (RG-13) : ni le registre, ni la PTME, ni la grossesse. */
    for (const c of ['naissances', 'ptme', 'grossesses']) {
      verifier(`un téléphone ne reçoit rien de « ${c} »`, (await mob.liste(c)).length === 0, (await mob.liste(c)).length);
    }
    await m.fermer();
  },
});
