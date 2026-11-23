'use strict';
/* Scénario HOS1 (Direction de Baguidi, 23/11/2026, « suites hospitalisation et mobile » : OUI) : les SOINS, les ORDRES médicaux, les PRESCRIPTIONS et les ADMINISTRATIONS traversent les postes avec des règles de
   fusion que la MÈRE applique (miroir de `sync_dart/lib/src/mere.dart` : `hosDecider` du domaine, mêmes vecteurs `packages/domaine/test/vecteurs/hos_fusion.json`). Ce que le banc éprouve ICI, avec de vrais
   processus (mère et fileuls : de référence en Node, ou Dart avec SIGH_MERE / SIGH_FILEUL=dart), c'est le PROTOCOLE à deux postes :
   · le même soin écrit par deux postes est UNE fiche (identité commune) ; « fait » l'emporte sur « dû » ; le premier fait est gardé, le second est un conflit nommé ; un fait ne s'archive pas ;
   · deux administrations du même passage : les DEUX arrivent à la mère (RG-14), la seconde est marquée « double administration » ;
   · un ordre modifié des deux côtés : la version la plus récente de la mère gagne, l'autre est en historique ; refus nommé une fois l'ordre exécuté ;
   · l'annulation d'un ordre l'emporte sur une exécution postérieure (gardée, alertée) ;
   · le droit est relu dans la matrice de la mère (rôle sans le geste : refus nommé, rien d'écrit) ;
   · la mère coupée puis relancée : rien n'est perdu, rien n'est doublé ; jamais de donnée brute vers un téléphone (RG-13).
   Ce que le poste fait de ces fiches (identité par le contenu, traduction des références, fusion à la réception, alerte au soignant) est éprouvé par `apps/poste/test/hospitalisation_sync_poste_test.dart`
   (VRAIE mère Dart, deux fileuls hors ligne) et `packages/domaine/test/hos_fusion_test.dart`. */
module.exports = ({ monde, verifier, attendre, dormir, titre }) => ({
  async HOS1() {
    titre('HOSPITALISATION-HOS1 · soins, ordres, prescriptions et administrations à deux postes : fait jamais défait, double administration nommée, version d\'ordre, annulation, droit relu, mère coupée');
    const m = await monde({ relais: true });
    const f1 = await m.fileul('F1');
    const f2 = await m.fileul('F2');
    const refus = async (f, code) => (await f.etat()).a_traiter.some((x) => x.code === code);
    const chez = async (f, c, id) => { const l = (await f.liste(c)).find((x) => x.id === id); return l && l.data; };
    const chezMere = async (c, id) => { const r = (await m.mere.admin('GET', '/admin/fiche?collection=' + c + '&id=' + encodeURIComponent(id))).json; return r && !r.absente ? r.data : undefined; };
    const compte = async (c) => (await m.mere.admin('GET', '/admin/compte?collection=' + c)).json.n;
    const inf = 'infirmier', med = 'medecin';

    /* 1. Le même soin saisi sur deux postes (identité commune) : UNE fiche. */
    const soin = { patientCode: 'CBG/1/26', acte: 'Pansement', date: '2026-11-23', heure: '10:00', etat: 'planifie', patient: 'Patient UN' };
    await f1.ecrire({ type: 'creer', collection: 'soins', fiche: 'SOI.TEST1', champs: { ...soin, idSync: 'SOI.TEST1', roleAuteur: inf } });
    await f2.ecrire({ type: 'creer', collection: 'soins', fiche: 'SOI.TEST1', champs: { ...soin, idSync: 'SOI.TEST1', roleAuteur: inf } });
    verifier('le même soin saisi sur deux postes est UNE fiche à la mère, lue par les deux', await attendre(async () => (await compte('soins')) === 1 && !!(await chez(f1, 'soins', 'SOI.TEST1')) && !!(await chez(f2, 'soins', 'SOI.TEST1')), 20000), await compte('soins'));

    /* 2. Fait l'emporte sur dû ; un poste en retard ne défait rien. */
    await f1.ecrire({ type: 'modifier', collection: 'soins', fiche: 'SOI.TEST1', champs: { etat: 'realise', realiseLe: '2026-11-23T10:00:00Z', soignant: 'Awa', roleAuteur: inf }, vu: {} });
    verifier('« fait » est posé à la mère', await attendre(async () => ((await chezMere('soins', 'SOI.TEST1')) || {}).etat === 'realise', 15000));
    await f2.ecrire({ type: 'modifier', collection: 'soins', fiche: 'SOI.TEST1', champs: { etat: 'planifie', roleAuteur: inf }, vu: {} });
    await dormir(1200);
    verifier('un poste en retard qui renvoie « planifié » ne défait pas le fait', ((await chezMere('soins', 'SOI.TEST1')) || {}).etat === 'realise');
    await f2.ecrire({ type: 'modifier', collection: 'soins', fiche: 'SOI.TEST1', champs: { etat: 'realise', realiseLe: '2026-11-23T10:05:00Z', soignant: 'Koffi', roleAuteur: inf }, vu: {} });
    verifier('un second « fait » par un autre agent : le premier est gardé, le second est un conflit NOMMÉ (jamais écrasé)', await attendre(async () => { const s = (await chezMere('soins', 'SOI.TEST1')) || {}; return s.soignant === 'Awa' && Array.isArray(s.executionsEnConflit) && s.executionsEnConflit.length === 1 && s.executionsEnConflit[0].par === 'Koffi'; }, 15000), await chezMere('soins', 'SOI.TEST1'));
    await f1.ecrire({ type: 'archiver', collection: 'soins', fiche: 'SOI.TEST1', champs: { roleAuteur: inf } });
    verifier('un soin fait ne s\'archive pas : refus nommé ACTE_IRREVERSIBLE', await attendre(() => refus(f1, 'ACTE_IRREVERSIBLE'), 15000));

    /* 3. Prescription, puis deux administrations du même passage. */
    await f1.ecrire({ type: 'creer', collection: 'prescriptions', fiche: 'PRE.TEST1', champs: { idSync: 'PRE.TEST1', patientCode: 'CBG/1/26', statut: 'en_cours', modalite: 'hospitalier', date: '2026-11-23', lignes: [{ libelle: 'Amoxicilline', nbAdministrations: 3 }], roleAuteur: med } });
    verifier('la prescription d\'un poste arrive à la mère et à l\'autre fileul', await attendre(async () => !!(await chezMere('prescriptions', 'PRE.TEST1')) && !!(await chez(f2, 'prescriptions', 'PRE.TEST1')), 15000));
    const adm = (par) => ({ prescriptionId: 'PRE.TEST1', ligneIndex: 0, rang: 2, libelle: 'Amoxicilline', patientCode: 'CBG/1/26', executant: par, statut: 'actif', roleAuteur: inf });
    await f1.ecrire({ type: 'creer', collection: 'administrations', fiche: 'F1-ADM1', champs: adm('Awa') });
    await attendre(async () => !!(await chezMere('administrations', 'F1-ADM1')), 15000);
    await f2.ecrire({ type: 'creer', collection: 'administrations', fiche: 'F2-ADM1', champs: adm('Koffi') });
    verifier('deux administrations du même passage : LES DEUX arrivent à la mère (RG-14), la seconde est marquée « double administration » et alertée', await attendre(async () => { const b = (await chezMere('administrations', 'F2-ADM1')) || {}; return b.doubleAdministration === true && (b.alertesHospitalisation || []).some((a) => a.code === 'DOUBLE_ADMINISTRATION'); }, 15000) && (await compte('administrations')) === 2);
    await f1.ecrire({ type: 'archiver', collection: 'administrations', fiche: 'F1-ADM1', champs: { roleAuteur: inf } });
    verifier('une administration ne s\'archive pas par un poste', await attendre(() => refus(f1, 'ACTE_IRREVERSIBLE'), 15000));

    /* 4. Un ordre modifié des deux côtés ; puis exécuté, puis modifié. */
    const ordre = { type: 'acte', patientCode: 'CBG/1/26', detail: 'Pansement', date: '2026-11-23', statut: 'en_attente', urgent: false, idSync: 'ORD.TEST1' };
    await f1.ecrire({ type: 'creer', collection: 'taches', fiche: 'ORD.TEST1', champs: { ...ordre, roleAuteur: med } });
    await attendre(async () => !!(await chez(f2, 'taches', 'ORD.TEST1')), 15000);
    await f1.ecrire({ type: 'modifier', collection: 'taches', fiche: 'ORD.TEST1', champs: { detail: 'Pansement et suture', roleAuteur: med }, vu: {} });
    await attendre(async () => ((await chezMere('taches', 'ORD.TEST1')) || {}).version === 2, 15000);
    await f2.ecrire({ type: 'modifier', collection: 'taches', fiche: 'ORD.TEST1', champs: { detail: 'Pansement et bétadine', roleAuteur: med }, vu: {} });
    verifier('un ordre modifié des deux côtés : la version la plus récente de la mère gagne, l\'autre reste en historique', await attendre(async () => { const o = (await chezMere('taches', 'ORD.TEST1')) || {}; return o.version === 3 && o.detail === 'Pansement et bétadine' && (o.historique || []).length === 2; }, 15000), await chezMere('taches', 'ORD.TEST1'));
    await f1.ecrire({ type: 'modifier', collection: 'taches', fiche: 'ORD.TEST1', champs: { statut: 'fait', faitLe: '2026-11-23T11:00:00Z', faitPar: 'Awa', roleAuteur: inf }, vu: {} });
    await attendre(async () => ((await chezMere('taches', 'ORD.TEST1')) || {}).statut === 'fait', 15000);
    await f2.ecrire({ type: 'modifier', collection: 'taches', fiche: 'ORD.TEST1', champs: { detail: 'Autre chose', roleAuteur: med }, vu: {} });
    verifier('l\'ordre déjà exécuté ne se modifie plus : refus nommé ORDRE_DEJA_EXECUTE, la version refusée est gardée', await attendre(() => refus(f2, 'ORDRE_DEJA_EXECUTE'), 15000) && ((await chezMere('taches', 'ORD.TEST1')) || {}).detail === 'Pansement et bétadine' && (((await chezMere('taches', 'ORD.TEST1')) || {}).versionsRefusees || []).length === 1);

    /* 5. L'annulation d'un ordre l'emporte sur une exécution postérieure. */
    await f1.ecrire({ type: 'creer', collection: 'taches', fiche: 'ORD.TEST2', champs: { ...ordre, detail: 'Perfusion', idSync: 'ORD.TEST2', roleAuteur: med } });
    await attendre(async () => !!(await chezMere('taches', 'ORD.TEST2')), 15000);
    await f1.ecrire({ type: 'modifier', collection: 'taches', fiche: 'ORD.TEST2', champs: { statut: 'archive', statutAvantArchivage: 'en_attente', roleAuteur: med }, vu: {} });
    await attendre(async () => ((await chezMere('taches', 'ORD.TEST2')) || {}).statut === 'archive', 15000);
    await f2.ecrire({ type: 'modifier', collection: 'taches', fiche: 'ORD.TEST2', champs: { statut: 'fait', faitLe: '2026-11-23T12:00:00Z', faitPar: 'Awa', roleAuteur: inf }, vu: {} });
    verifier('l\'annulation l\'emporte sur l\'exécution postérieure : ordre annulé, exécution gardée et alertée', await attendre(async () => { const o = (await chezMere('taches', 'ORD.TEST2')) || {}; return o.statut === 'archive' && o.faitPar === 'Awa' && o.executionApresAnnulation === true && (o.alertesHospitalisation || []).some((a) => a.code === 'EXECUTION_APRES_ANNULATION'); }, 15000));

    /* 6. Le droit est relu dans la matrice de la mère. */
    await f1.ecrire({ type: 'creer', collection: 'soins', fiche: 'SOI.TEST9', champs: { ...soin, acte: 'Perfusion', idSync: 'SOI.TEST9', roleAuteur: 'caissier' } });
    verifier('un rôle sans le geste est refusé en le nommant, la mère n\'écrit rien', await attendre(() => refus(f1, 'DROIT_HOSPITALISATION_REQUIS'), 15000) && !(await chezMere('soins', 'SOI.TEST9')));
    await f1.ecrire({ type: 'creer', collection: 'soins', fiche: 'SOI.TEST8', champs: { ...soin, acte: 'Injection', idSync: 'SOI.TEST8' } });
    verifier('sans rôle d\'auteur : refus nommé ROLE_AUTEUR_ABSENT', await attendre(() => refus(f1, 'ROLE_AUTEUR_ABSENT'), 15000));
    /* Une tâche d'encaissement n'est pas un ordre : chemin ordinaire (pas de rôle exigé par la règle d'hospitalisation). */

    /* 7. Mère coupée puis relancée : rien n'est perdu, rien n'est doublé. */
    await m.mere.tuer();
    await f2.ecrire({ type: 'creer', collection: 'soins', fiche: 'SOI.TEST2', champs: { ...soin, acte: 'Injection', idSync: 'SOI.TEST2', roleAuteur: inf } });
    await m.mere.demarrer();
    verifier('mère relancée : le soin écrit pendant la coupure arrive à la mère et chez F1, sans doublon', await attendre(async () => !!(await chezMere('soins', 'SOI.TEST2')) && !!(await chez(f1, 'soins', 'SOI.TEST2')), 25000));
    verifier('…et aucune fiche n\'a été doublée par le rejeu', (await compte('soins')) === 2 && (await compte('administrations')) === 2, { soins: await compte('soins'), administrations: await compte('administrations') });

    /* 8. Jamais de donnée brute vers un téléphone (RG-13) : la vue « Mon service » est le seul chemin. */
    const mob = await m.mobile('T1', { profil: 'soignant', fonction: 'infirmier' });
    await dormir(1500);
    const vus = {};
    for (const c of ['soins', 'taches', 'prescriptions', 'administrations']) vus[c] = (await mob.liste(c)).length;
    verifier('un téléphone ne reçoit ni les soins, ni les ordres, ni les prescriptions des postes, ni les administrations', Object.values(vus).every((n) => n === 0), vus);
    await m.fermer();
  },
});
