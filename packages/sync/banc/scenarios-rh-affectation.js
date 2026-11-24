'use strict';
/* Scénario RH1 (module RH, lot 6, Direction de Baguidi, 24/11/2026) : les AFFECTATIONS suivent le dossier du personnel des postes vers la mère, avec les règles que la MÈRE applique (miroir de
   `sync_dart/lib/src/mere.dart` : `rhAffectationDecider` du domaine, mêmes vecteurs `packages/domaine/test/vecteurs/rh_synchro.json`). Ce que le banc éprouve ICI, avec de vrais processus (mère et
   fileuls : de référence en Node, ou Dart avec SIGH_MERE / SIGH_FILEUL=dart), c'est le PROTOCOLE à deux postes :
   · deux fileuls HORS LIGNE qui affectent le même agent au même poste, à la même date : UNE fiche (identité par le contenu), la seconde saisie gardée à part ;
   · un chevauchement né hors ligne : les deux affectations arrivent, la seconde porte le conflit nommé AFFECTATION_CHEVAUCHANTE ;
   · deux clôtures concurrentes : la plus récente l'emporte, l'ancienne en historique ; une clôture n'est jamais défaite ;
   · un fileul SANS le geste : refus nommé, rien n'est écrit à la mère ;
   · la rémunération reste à la mère : un fileul qui écrit une ligne est refusé (il DÉPOSE, `validationsDeposees`) ;
   · relais coupé puis revenu, mère coupée puis relancée : rien n'est perdu, rien n'est doublé ; jamais rien vers un téléphone (RG-13).
   Ce que le poste fait de ces fiches (identifiant par le contenu, dépôt de la rémunération appliqué par la mère, droit paie relu) est éprouvé par `apps/poste/test/rh_synchro_poste_test.dart`
   (VRAIE mère Dart) et `packages/sync_dart/test/rh_synchro_mere_test.dart`. Données fictives. */
module.exports = ({ monde, verifier, attendre, dormir, titre }) => ({
  async RH1() {
    titre('RH-RH1 · affectations à deux postes hors ligne : une fiche par contenu, chevauchement nommé, clôtures concurrentes, droit relu, rémunération réservée à la mère, relais et mère coupés');
    const m = await monde({ relais: true });
    const f1 = await m.fileul('F1');
    const f2 = await m.fileul('F2');
    const refus = async (f, code) => (await f.etat()).a_traiter.some((x) => x.code === code);
    const chez = async (f, c, id) => { const l = (await f.liste(c)).find((x) => x.id === id); return l && l.data; };
    const chezMere = async (c, id) => { const r = (await m.mere.admin('GET', '/admin/fiche?collection=' + c + '&id=' + encodeURIComponent(id))).json; return r && !r.absente ? r.data : undefined; };
    const compte = async (c) => (await m.mere.admin('GET', '/admin/compte?collection=' + c)).json.n;
    const rh = 'rh';
    const v1 = (id, o) => Object.assign({ id, lignee: id, version: 1, agentId: 'AG1', posteId: 'PO1', debut: '2026-11-01', type: 'principale', motif: 'embauche', statut: 'actif', roleAuteur: rh }, o || {});

    /* 1. Deux fileuls hors ligne affectent le même agent au même poste, même date, même type : UNE fiche. */
    m.reseau.regler('ferme');
    await f1.ecrire({ type: 'creer', collection: 'affectations', fiche: 'AFP-BANC1', champs: v1('AFP-BANC1', { auteur: 'Agent A' }) });
    await f2.ecrire({ type: 'creer', collection: 'affectations', fiche: 'AFP-BANC1', champs: v1('AFP-BANC1', { auteur: 'Agent B', motif: 'recrutement' }) });
    await dormir(600);
    m.reseau.regler('ouvert');
    verifier('deux fileuls hors ligne, la même affectation : UNE fiche à la mère, lue par les deux', await attendre(async () => (await compte('affectations')) === 1 && !!(await chez(f1, 'affectations', 'AFP-BANC1')) && !!(await chez(f2, 'affectations', 'AFP-BANC1')), 25000), await compte('affectations'));
    verifier('…la seconde saisie n\'est pas perdue : gardée à part (saisiesConcurrentes)', await attendre(async () => ((await chezMere('affectations', 'AFP-BANC1')) || {}).saisiesConcurrentes?.length === 1, 15000), await chezMere('affectations', 'AFP-BANC1'));

    /* 2. Un chevauchement né hors ligne : signalé, jamais refusé. */
    m.reseau.regler('ferme');
    await f2.ecrire({ type: 'creer', collection: 'affectations', fiche: 'AFP-BANC2', champs: v1('AFP-BANC2', { type: 'interim', debut: '2026-11-15', fin: '2026-11-30', motif: 'renfort' }) });
    await dormir(300);
    m.reseau.regler('ouvert');
    verifier('chevauchement né hors ligne : les DEUX affectations sont gardées, la seconde porte le conflit nommé AFFECTATION_CHEVAUCHANTE', await attendre(async () => { const a = (await chezMere('affectations', 'AFP-BANC2')) || {}; return (a.conflitAffectation || {}).code === 'AFFECTATION_CHEVAUCHANTE' && (await compte('affectations')) === 2; }, 20000), await chezMere('affectations', 'AFP-BANC2'));

    /* 3. Deux clôtures concurrentes de la même lignée : la plus récente l'emporte, l'ancienne en historique ; une clôture n'est pas défaite. */
    const v2 = (o) => Object.assign(v1('AFP-BANC1#v2', { lignee: 'AFP-BANC1', version: 2 }), o);
    await f1.ecrire({ type: 'creer', collection: 'affectations', fiche: 'AFP-BANC1#v2', champs: v2({ fin: '2026-12-31', motifCloture: 'fin de contrat' }) });
    await attendre(async () => !!(await chezMere('affectations', 'AFP-BANC1#v2')), 15000);
    await f2.ecrire({ type: 'creer', collection: 'affectations', fiche: 'AFP-BANC1#v2', champs: v2({ fin: '2026-12-15', motifCloture: 'départ' }) });
    verifier('deux clôtures concurrentes : la plus récente l\'emporte, l\'ancienne est gardée en historique', await attendre(async () => { const a = (await chezMere('affectations', 'AFP-BANC1#v2')) || {}; return a.fin === '2026-12-15' && (a.historique || []).length === 1 && a.historique[0].champs.fin === '2026-12-31'; }, 15000), await chezMere('affectations', 'AFP-BANC1#v2'));
    await f1.ecrire({ type: 'modifier', collection: 'affectations', fiche: 'AFP-BANC1#v2', champs: { fin: null, motif: 'rouverte', roleAuteur: rh }, vu: {} });
    await dormir(1200);
    verifier('une version qui rouvrirait n\'efface pas la clôture (CLOTURE_MAINTENUE)', await attendre(async () => { const a = (await chezMere('affectations', 'AFP-BANC1#v2')) || {}; return a.fin === '2026-12-15' && (a.alertesRh || []).some((x) => x.code === 'CLOTURE_MAINTENUE'); }, 15000), await chezMere('affectations', 'AFP-BANC1#v2'));

    /* 4. Un fileul sans le geste : refus nommé, rien d'écrit. */
    await f1.ecrire({ type: 'creer', collection: 'affectations', fiche: 'AFP-BANC9', champs: v1('AFP-BANC9', { agentId: 'AG2', roleAuteur: 'caissier' }) });
    verifier('un rôle sans le geste est refusé en le nommant (DROIT_AFFECTATION_REQUIS), la mère n\'écrit rien', await attendre(() => refus(f1, 'DROIT_AFFECTATION_REQUIS'), 15000) && !(await chezMere('affectations', 'AFP-BANC9')));
    await f1.ecrire({ type: 'creer', collection: 'affectations', fiche: 'AFP-BANC8', champs: (() => { const c = v1('AFP-BANC8', { agentId: 'AG3' }); delete c.roleAuteur; return c; })() });
    verifier('sans rôle d\'auteur : refus nommé ROLE_AUTEUR_ABSENT', await attendre(() => refus(f1, 'ROLE_AUTEUR_ABSENT'), 15000));

    /* 5. La rémunération reste à la mère : un fileul qui l'écrit est refusé ; il la DÉPOSE. */
    await f1.ecrire({ type: 'creer', collection: 'lignesRemuneration', fiche: 'F1-REM00001', champs: { agentId: 'AG1', nouveauMontant: 123456, statut: 'proposee' } });
    verifier('un fileul qui écrit une ligne de rémunération est refusé (la mère seule l\'écrit)', await attendre(() => refus(f1, 'droit_refuse'), 15000) && !(await chezMere('lignesRemuneration', 'F1-REM00001')));
    await f1.ecrire({ type: 'creer', collection: 'validationsDeposees', fiche: 'VDP-F1-BANC', champs: { genre: 'rh_remuneration', action: 'proposer', cible: 'F1-REM00002', etat: 'deposee', demandeRole: rh, demandePar: 'Agent A', demandePoste: 'F1', valeurs: { agentId: 'AG1', nouveauMontant: 123456 } } });
    verifier('…il la DÉPOSE : le dépôt arrive à la mère (qui relit le droit paie et l\'applique, côté poste)', await attendre(async () => !!(await chezMere('validationsDeposees', 'VDP-F1-BANC')), 15000));

    /* 6. Relais coupé puis revenu, mère coupée puis relancée : rien n'est perdu, rien n'est doublé. */
    await m.relais.tuer();
    await f2.ecrire({ type: 'creer', collection: 'affectations', fiche: 'AFP-BANC3', champs: v1('AFP-BANC3', { agentId: 'AG2', posteId: 'PO2' }) });
    await dormir(800);
    await m.relais.demarrer();
    verifier('relais coupé puis revenu : l\'affectation écrite pendant la coupure arrive à la mère (par le chemin réglé du poste : réseau local, ou relais à son retour)', await attendre(async () => !!(await chezMere('affectations', 'AFP-BANC3')), 25000));
    await m.mere.tuer();
    await f2.ecrire({ type: 'creer', collection: 'affectations', fiche: 'AFP-BANC4', champs: v1('AFP-BANC4', { agentId: 'AG3', posteId: 'PO2' }) });
    await m.mere.demarrer();
    verifier('mère relancée : l\'affectation écrite pendant la coupure arrive à la mère et chez F1, sans doublon', await attendre(async () => !!(await chezMere('affectations', 'AFP-BANC4')) && !!(await chez(f1, 'affectations', 'AFP-BANC4')), 25000));
    verifier('…et aucune fiche n\'a été doublée par le rejeu', (await compte('affectations')) === 5, await compte('affectations'));

    /* 7. Jamais rien vers un téléphone (RG-13). */
    const mob = await m.mobile('T1', { profil: 'soignant', fonction: 'infirmier' });
    await dormir(1500);
    const vus = {};
    for (const c of ['affectations', 'lignesRemuneration', 'grillesSalariales', 'validationsDeposees']) vus[c] = (await mob.liste(c)).length;
    verifier('un téléphone ne reçoit ni affectation, ni ligne de rémunération, ni grille, ni dépôt', Object.values(vus).every((n) => n === 0), vus);
    await m.fermer();
  },
});
