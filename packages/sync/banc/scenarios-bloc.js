'use strict';
/* Scénario BLC1 (Direction de Baguidi, 23/11/2026, modules hospitaliers courants : « programmation du bloc opératoire ») :
   les SALLES d'opération, les TEXTES de consentement, les INTERVENTIONS programmées et les CONSENTEMENTS signés traversent les postes (famille A, miroir de `sync_dart/lib/src/mere.dart`). Ce que le banc éprouve ICI,
   avec de vrais processus, c'est le PROTOCOLE :
   · une salle, un texte, une intervention et un consentement écrits par un fileul arrivent à la mère ET à l'autre fileul, sous leur identifiant préfixé du poste ;
   · deux fileuls qui programment chacun une intervention hors ligne arrivent tous deux à la mère (aucun poste ne voit l'autre : le chevauchement se SIGNALE à l'écran, il ne se refuse pas à la mère) ;
   · jamais vers un téléphone : ni salle, ni texte, ni intervention, ni consentement (donnée médicale nominative, RG-13).
   Ce que le poste fait (conflits nommés, créneaux, gestes réservés, gardes d'écriture, empreinte du consentement) est éprouvé par `packages/domaine/test/bloc_programmation_test.dart` et
   `apps/poste/test/bloc_sync_poste_test.dart` contre la vraie mère Dart. */
module.exports = ({ monde, verifier, attendre, dormir, titre }) => ({
  async BLC1() {
    titre('BLC-BLC1 · programmation du bloc : salles, textes, interventions et consentements entre postes, rien vers un téléphone');
    const m = await monde({ relais: true });
    const f1 = await m.fileul('F1');
    const f2 = await m.fileul('F2');
    const chez = async (f, c, id) => { const l = (await f.liste(c)).find((x) => x.id === id); return l && l.data; };
    const chezMere = async (c, id) => { const r = (await m.mere.admin('GET', '/admin/fiche?collection=' + c + '&id=' + encodeURIComponent(id))).json; return r && !r.absente ? r.data : undefined; };

    /* 1. La salle et le texte du consentement écrits par F1 arrivent à la mère et à F2. */
    await f1.ecrire({ type: 'creer', collection: 'sallesBloc', fiche: 'F1-SAL00001', champs: { code: 'B1', libelle: 'Bloc 1', ouvertureDebut: '08:00', ouvertureFin: '16:00', statut: 'actif' } });
    await f1.ecrire({ type: 'creer', collection: 'textesConsentementBloc', fiche: 'F1-TCB00001', champs: { code: 'CONS-GEN', version: 1, dateEffet: '2031-01-01', texte: 'Texte d\'essai.', statut: 'actif' } });
    verifier('la salle et le texte de consentement écrits par un fileul arrivent à la mère ET à l\'autre fileul',
      await attendre(async () => !!(await chezMere('sallesBloc', 'F1-SAL00001')) && !!(await chezMere('textesConsentementBloc', 'F1-TCB00001')) && !!(await chez(f2, 'sallesBloc', 'F1-SAL00001')) && !!(await chez(f2, 'textesConsentementBloc', 'F1-TCB00001')), 25000));

    /* 2. Deux interventions programmées hors ligne, une par fileul, sur la même salle : les deux arrivent partout. */
    const interv = (poste, chir) => ({ reference: 'INT-2031-PROV-' + poste, etat: 'programmee', statut: 'actif', patientCode: 'CBG/1/31', acte: 'Cure de hernie', salleId: 'F1-SAL00001', date: '2031-03-11', heure: '09:00', dureeMinutes: 60, equipe: [{ personnelId: chir, poste: 'operateur' }] });
    await f1.ecrire({ type: 'creer', collection: 'interventionsBloc', fiche: 'F1-INT00001', champs: interv('F1', 'm-1') });
    await f2.ecrire({ type: 'creer', collection: 'interventionsBloc', fiche: 'F2-INT00001', champs: interv('F2', 'm-2') });
    verifier('les deux interventions arrivent à la mère et à l\'autre poste (le chevauchement se signale à l\'écran, la mère ne perd aucune fiche)',
      await attendre(async () => !!(await chezMere('interventionsBloc', 'F1-INT00001')) && !!(await chezMere('interventionsBloc', 'F2-INT00001')) && !!(await chez(f1, 'interventionsBloc', 'F2-INT00001')) && !!(await chez(f2, 'interventionsBloc', 'F1-INT00001')), 25000));

    /* 3. Le consentement signé voyage avec son empreinte. */
    await f1.ecrire({ type: 'creer', collection: 'consentementsBloc', fiche: 'F1-CSE00001', champs: { reference: 'CSE-2031-0001', interventionId: 'F1-INT00001', signataire: 'Patient UN', qualite: 'patient', texte: 'Texte d\'essai.', empreinte: 'a'.repeat(64), etat: 'signe', statut: 'actif' } });
    verifier('le consentement signé arrive à l\'autre fileul avec son empreinte intacte',
      await attendre(async () => ((await chez(f2, 'consentementsBloc', 'F1-CSE00001')) || {}).empreinte === 'a'.repeat(64), 25000));

    /* 4. Rien vers un téléphone. */
    const mob = await m.mobile('T1', { profil: 'soignant', fonction: 'infirmier' });
    await dormir(1500);
    const vus = {};
    for (const c of ['sallesBloc', 'textesConsentementBloc', 'interventionsBloc', 'consentementsBloc']) vus[c] = (await mob.liste(c)).length;
    verifier('un téléphone ne reçoit ni les salles, ni les textes, ni les interventions, ni les consentements (donnée médicale nominative : RG-13)', Object.values(vus).every((n) => n === 0), vus);
    await m.fermer();
  },
});
