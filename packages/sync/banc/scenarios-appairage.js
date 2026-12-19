'use strict';
/* Scénario APP1 : un code d'appairage n'a PAS de durée de validité (décision de la Direction) : il est à usage unique et annulable, mais n'expire pas. La mère ne rend avec le code ni durée
   (`validite_s`) ni échéance (`expire`), pour un poste ordinaire COMME pour un mobile ; l'ancien réglage `mere.validiteCodeAppairageMinutes`, s'il traîne encore dans la base (fiche déjà écrite),
   est IGNORÉ (lecture tolérante, rien n'est supprimé). Miroir de `sync_dart/lib/src/mere.dart` (`POST /admin/code`, `POST /admin/code-mobile`) et de
   `sync_dart/test/sans_expiration_appairage_test.dart`. Ce que les écrans disent du code (sans « expire ») est éprouvé par les tests du poste et du domaine (`validite_code_parite_test.dart`). */
const P = require('./parametres');

const CLE = 'mere.validiteCodeAppairageMinutes'; // l'ANCIEN réglage, retiré : une fiche écrite avant la décision doit rester sans effet
const DEF = { cle: CLE, famille: 'mere', type: 'entier', defaut: 0, source: 'fixture du banc (ancien réglage, retiré)' };
const local = (d) => `${String(d.getFullYear()).padStart(4, '0')}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
const sansEcheance = (r) => r && typeof r.code === 'string' && r.validite_s === undefined && r.expire === undefined;

module.exports = ({ monde, verifier, attendre, dormir, titre }) => ({
  async APP1() {
    titre('APP-APP1 · code d\'appairage sans durée de validité : ni durée ni échéance (poste ordinaire et mobile), ancien réglage ignoré, usage unique conservé');
    const m = await monde({ relais: true });
    const poste = async (etiquette) => (await m.mere.admin('POST', '/admin/code', { role: 'fileul', etiquette })).json;
    const mobile = async (etiquette) => (await m.mere.admin('POST', '/admin/code-mobile', { etiquette, profil: 'reception' })).json;
    /* Une fiche de l'ANCIEN réglage, écrite comme avant la décision (la mère la garde telle quelle : rien n'est supprimé). */
    const reglerAncien = (valeur, dateEffet, version) => {
      const v = P.proposer({ definition: DEF, versions: [], usages: [], valeur, dateEffet, auteur: 'admin', creeLe: '2026-11-18T08:00:00Z', motif: 'banc' });
      v.fiche.version = version;
      return m.mere.admin('POST', '/admin/referentiel', { collection: 'parametres', fiche: `${CLE}@${dateEffet}@${version}`, champs: v.fiche }).then((r) => r.json);
    };
    const hier = local(new Date(Date.now() - 86400000));

    /* 1. La mère rend le code SANS durée ni échéance, pour un poste comme pour un mobile. */
    const a0 = await poste('A0');
    const b0 = await mobile('T0');
    verifier('le code d\'un POSTE est rendu sans durée de validité ni échéance', sansEcheance(a0), a0);
    verifier('… et celui d\'un MOBILE aussi (avec sa clé), jamais une durée à afficher', sansEcheance(b0) && typeof b0.cle === 'string', b0);

    /* 2. L'ancien réglage, s'il existe encore dans la base (1 minute, en vigueur depuis hier), est sans effet. */
    const r1 = await reglerAncien(1, hier, 1);
    verifier('une fiche de l\'ancien réglage reste lisible (la mère la garde, rien n\'est supprimé)', r1.statut === 'acceptee', r1);
    const a1 = await poste('A1');
    const b1 = await mobile('T1');
    verifier('l\'ancien réglage est IGNORÉ : aucun code émis ensuite ne porte de durée ni d\'échéance', sansEcheance(a1) && sansEcheance(b1), [a1, b1]);

    /* 3. Le code sert vraiment, une seule fois (usage unique conservé). */
    const f = await m.fileul('F1', { sansAppairage: true });
    const g = await m.fileul('G1', { sansAppairage: true });
    const ap = await f.post('/appairer', { code: a0.code });
    verifier('un code émis avant l\'ancien réglage appaire encore un poste (il n\'expire pas)', ap.status === 200, ap.json);
    const bis = await g.post('/appairer', { code: a0.code });
    verifier('… mais une seule fois : usage unique (code_utilise)', bis.status === 403 && bis.json.code === 'code_utilise', bis.json);
    await m.fermer();
  },
});
