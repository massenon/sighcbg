'use strict';
/* Scénario REG1 (décision de l'utilisateur du 10/12/2026, V-SYNC-1012-REG) : la pièce de registre imprimée HORS LIGNE porte un numéro DÉFINITIF, pris dans la PLAGE DE SECOURS que la
   mère a réservée d'avance au poste pour ce registre et cette année. Deux fileuls coupés impriment chacun, puis se reconnectent : aucun doublon ; la mère, qui numérote en ligne, saute
   les plages réservées ; les rangs non utilisés d'une année révolue sont INSCRITS au registre avec leur motif (trous justifiés, `rangsNonUtilises`) et descendent aux postes. Les règles
   vivent au domaine Dart (`tout_synchroniser.dart`) : SIGH_MERE=dart requis. Essais : `domaine/test/registres_plages_secours_test.dart`, `sync_dart/test/purge_et_plages_secours_test.dart`. */
module.exports = ({ monde, verifier, attendre, titre }) => ({
  async REG1() {
    titre('REGISTRES-REG1 · deux fileuls hors ligne impriment au numéro de leur plage de secours ; à la reconnexion : aucun doublon, la mère saute les plages, les trous sont inscrits avec leur motif');
    if (process.env.SIGH_MERE !== 'dart') { verifier('REG1 ignoré : les règles des registres vivent au domaine Dart (SIGH_MERE=dart requis)', true); return; }
    const m = await monde();
    const f1 = await m.fileul('F1');
    const f2 = await m.fileul('F2');
    const annee = 2025; /* une année RÉVOLUE : ses plages se closent, leurs trous s'inscrivent */
    const n = (rang) => String(rang).padStart(4, '0') + '/' + String(annee).slice(-2);
    const p1 = (await f1.post('/plage', { nom: 'avortements', taille: 4, minimum: 1, annee })).json;
    const p2 = (await f2.post('/plage', { nom: 'avortements', taille: 4, minimum: 1, annee })).json;
    verifier('chaque fileul a SA plage de secours, disjointe de l\'autre', p1.fin < p2.debut || p2.fin < p1.debut, { p1, p2 });

    /* COUPURE : chacun imprime au numéro DÉFINITIF de sa plage. */
    m.reseau.regler('ferme');
    const ecrits = [[f1, 'F1-AV1', p1.debut], [f1, 'F1-AV2', p1.debut + 1], [f2, 'F2-AV1', p2.debut]];
    for (const [f, fiche, rang] of ecrits) await f.ecrire({ type: 'creer', collection: 'avortements', fiche, champs: { dateAdmission: `${annee}-06-01`, numeroOrdre: n(rang), statut: 'actif' } });
    m.reseau.regler('ouvert');
    verifier('les files se vident seules', await attendre(async () => (await f1.vide()) && (await f2.vide()), 30000));

    /* En ligne, la mère numérote une pièce provisoire : elle saute les plages réservées. */
    await m.mere.admin('POST', '/admin/referentiel', { collection: 'avortements', fiche: 'M-AV1', champs: { dateAdmission: `${annee}-06-02`, numeroOrdre: 'PROV-MERE-1', statut: 'actif' } });
    const numeros = async (f) => (await f.liste('avortements')).map((x) => x.data.numeroOrdre).sort();
    verifier('chaque poste voit les quatre pièces, sans aucun doublon',
      await attendre(async () => { const a = await numeros(f1); const b = await numeros(f2); return a.length === 4 && b.length === 4 && new Set(a).size === 4 && JSON.stringify(a) === JSON.stringify(b); }, 30000),
      { f1: await numeros(f1), f2: await numeros(f2) });
    const tous = await numeros(f1);
    verifier('la pièce numérotée par la mère est au-delà des plages réservées', tous.includes(n(Math.max(p1.fin, p2.fin) + 1)), tous);

    /* Clôture de l'année révolue : les rangs réservés non utilisés sont inscrits au registre, une seule fois, avec leur motif. */
    const c1 = await m.mere.admin('POST', '/admin/registres/clore', {});
    verifier('les rangs non utilisés sont inscrits (8 réservés, 3 utilisés)', c1.status === 200 && c1.json.inscrits === 5, c1.json);
    const c2 = await m.mere.admin('POST', '/admin/registres/clore', {});
    verifier('une seule inscription par rang', c2.json.inscrits === 0, c2.json);
    const trous = async (f) => (await f.liste('rangsNonUtilises')).map((x) => x.data);
    verifier('les trous justifiés descendent aux postes', await attendre(async () => (await trous(f1)).length === 5 && (await trous(f2)).length === 5, 30000));
    const t = await trous(f2);
    verifier('aucun trou n\'est un numéro porté, chacun a son motif', t.every((x) => !tous.includes(x.numero) && /non utilisé/.test(x.motif)), t);
    await m.fermer();
  },
});
