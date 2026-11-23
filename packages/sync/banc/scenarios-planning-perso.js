'use strict';
/* Scénario PPE1 (Direction de Baguidi, 23/11/2026, AW : « le planning personnalisé voyage entre postes ; les régimes individuels voyagent aussi »)
   les versions du modèle de planning personnalisé (`planningsPersonnalises`) et les versions de régime individuel (`regimesIndividuels`) traversent les postes.
   Ce sont des JOURNAUX de famille B (miroir de `sync_dart/lib/src/mere.dart`) : une version est immuable et datée, elle ne se réécrit pas, elle ne part jamais vers un téléphone
   (le régime porte l'honoraire de l'agent). Ce que le banc éprouve ICI, avec de vrais processus, c'est le PROTOCOLE :
   · une version posée par un fileul arrive à la mère ET à l'autre fileul ;
   · une version déjà écrite ne se modifie pas (refus nommé `journal_immuable`) ;
   · aucun téléphone ne reçoit ni l'un ni l'autre.
   L'application du modèle (vacations validées, jour occupé jamais écrasé) et la résolution du régime sont éprouvées par `apps/poste/test` avec le domaine. */
module.exports = ({ monde, verifier, attendre, dormir, titre }) => ({
  async PPE1() {
    titre('PLN-PPE1 · planning personnalisé et régimes individuels à travers les postes : une version arrive partout, ne se réécrit pas, ne part pas vers un téléphone');
    const m = await monde({ relais: true });
    const f1 = await m.fileul('F1');
    const f2 = await m.fileul('F2');
    const compte = async (c) => (await m.mere.admin('GET', '/admin/compte?collection=' + c)).json.n;
    const refus = async (f, code) => (await f.etat()).a_traiter.some((x) => x.code === code);
    const chez = async (f, c, id) => { const l = (await f.liste(c)).find((x) => x.id === id); return l && l.data; };

    await f1.ecrire({ type: 'creer', collection: 'planningsPersonnalises', fiche: 'F1-PPE00001', champs: { employeId: 'EA', periodicite: 'hebdomadaire', dateEffet: '2031-04-01', jours: [{ jour: 1, type: 'garde_soins' }], version: 1 } });
    await f1.ecrire({ type: 'creer', collection: 'regimesIndividuels', fiche: 'F1-RGI00001', champs: { employeId: 'EA', mode: 'remplacement', dateEffet: '2031-04-01', champs: { vacations: ['permanence'], repos: 'aucun' }, version: 1 } });
    verifier('la version du modèle ET la version de régime de F1 arrivent à la mère ET chez F2',
      await attendre(async () => (await compte('planningsPersonnalises')) === 1 && (await compte('regimesIndividuels')) === 1 && !!(await chez(f2, 'planningsPersonnalises', 'F1-PPE00001')) && !!(await chez(f2, 'regimesIndividuels', 'F1-RGI00001')), 20000),
      { ppe: await compte('planningsPersonnalises'), rgi: await compte('regimesIndividuels') });

    await dormir(1200);
    await f2.ecrire({ type: 'modifier', collection: 'planningsPersonnalises', fiche: 'F1-PPE00001', champs: { periodicite: 'mensuel' }, vu: {} });
    verifier('une version du modèle ne se réécrit pas : refus nommé (journal_immuable), la mère la garde telle quelle', await attendre(() => refus(f2, 'journal_immuable'), 15000));
    const mere = (await m.mere.admin('GET', '/admin/fiche?collection=planningsPersonnalises&id=' + encodeURIComponent('F1-PPE00001'))).json;
    verifier('la fiche de la mère est inchangée (hebdomadaire)', !!mere && mere.data && mere.data.periodicite === 'hebdomadaire', mere);

    const mob = await m.mobile('T1', { profil: 'soignant', fonction: 'infirmier' });
    await dormir(1500);
    const vus = {};
    for (const c of ['planningsPersonnalises', 'regimesIndividuels']) vus[c] = (await mob.liste(c)).length;
    verifier('un téléphone ne reçoit ni le modèle ni le régime individuel', Object.values(vus).every((n) => n === 0), vus);
    await m.fermer();
  },
});
