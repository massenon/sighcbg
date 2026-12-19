import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/shell/recherche_globale.dart';

import 'm14_aide.dart';

/// LA RECHERCHE GLOBALE INDEXE LES NOUVEAUTÉS (Direction, 02/12/2026) : fiches de poste, types de pièces, chambres et lits, modèles de messages, opérateurs et modes de règlement, plannings,
/// enquêtes, factures de sortie, journées d'hospitalisation. Un résultat n'apparaît que si le rôle voit l'écran visé.
void main() {
  final m = magasinM14();
  m.collection('fichesPoste').inserer({'intitule': 'Zorglub Directeur', 'rattachement': 'Direction', 'archivage': 'FP/ZZZ/001'});
  m.collection('typesPiece').inserer({'libelle': 'Zorglub attestation', 'sigle': 'ZZA'});
  m.collection('modelesMessage').inserer({'libelle': 'Zorglub rappel', 'occasion': 'echeance'});
  m.collection('enquetes').inserer({'titre': 'Zorglub satisfaction', 'reference': 'ENQ-ZZ'});
  m.collection('planning').inserer({'employe': 'ZORGLUB Agent', 'date': '2026-12-01', 'type': 'garde', 'service': 'Direction'});
  m.collection('factures').inserer({'numero': 'ZORGLUB-FS-1', 'origine': 'sortie', 'admissionId': 'ADM-ZZ'});
  m.collection('factures').inserer({'numero': 'ZORGLUB-ORD-1'});
  for (final (c, l) in [('especes', 'Espèces'), ('tpe', 'TPE (carte bancaire)'), ('mobile_money', 'Mobile Money')]) {
    m.collection('typesVersement').inserer({'code': c, 'libelle': l, 'actif': true});
  }
  for (final l in ['MTN', 'Moov', 'Celtiis']) {
    m.collection('modalitesVersement').inserer({'type': 'mobile_money', 'libelle': l, 'actif': true});
  }
  m.collection('chambres').inserer({'code': 'ZZ9', 'type': 'standard', 'aile': 'Aile Z', 'ordre': 1});
  m.collection('lits').inserer({'chambre': 'ZZ9', 'code': 'ZZ9 LIT1', 'ordre': 1});
  m.collection('personnel').inserer({'nomComplet': 'Agent Matricule', 'matricule': 'MAT-ZZ-77', 'poste': 'Infirmier'});
  m.collection('tarifs').inserer({'libelle': 'Zorglub journée', 'code': 'ZZ01', 'famille': 'HOSPITALISATION'});

  Map<String, List<String>> trouve(String role, String q) {
    final nav = donneesNav.aChaud(m);
    return {
      for (final g in rechercheGlobale(requete: q, role: role, nav: nav, magasin: m, fiches: true)) g.groupe: [for (final r in g.resultats) '${r.ecran}|${r.label}']
    };
  }

  test('l\'administrateur retrouve chaque nouveauté par son libellé, vers l\'écran qui la porte', () {
    final r = trouve('admin', 'zorglub');
    expect(r['Fiches de poste'], ['m10-fiches-poste|Zorglub Directeur']);
    expect(r['Types de pièces certifiantes'], ['cfg-types-piece|Zorglub attestation']);
    expect(r['Modèles de messages'], ['cfg-rappels|Zorglub rappel']);
    expect(r['Enquêtes de satisfaction'], ['adm-enquetes|Zorglub satisfaction']);
    expect(r['Plannings'], ['m10-planning|ZORGLUB Agent']);
    expect(r['Factures de sortie'], ['m8-factures|ZORGLUB-FS-1'], reason: 'seule la facture issue d\'une sortie');
    expect(r['Journées d’hospitalisation'], ['cfg-tarifs|Zorglub journée']);
  });

  test('les modes de règlement et les opérateurs se trouvent (Espèces, TPE, MTN, Moov, Celtiis) vers l\'écran des opérateurs GSM', () {
    for (final q in ['especes', 'tpe', 'mtn', 'moov', 'celtiis', 'mobile money']) {
      final r = trouve('admin', q)['Opérateurs & modes de règlement'];
      expect(r, isNotNull, reason: q);
      expect(r!.every((x) => x.startsWith('cfg-operateurs-gsm|')), isTrue, reason: q);
    }
  });

  test('chambres et lits : par le code de la chambre ou celui d\'un lit', () {
    final r = trouve('admin', 'ZZ9')['Chambres & lits'];
    expect(r, isNotNull);
    expect(r!.first, startsWith('m3-chambres|Chambre '));
  });

  test('personnel : par matricule', () {
    final r = trouve('admin', 'MAT-ZZ-77')['Personnel'];
    expect(r, isNotNull);
  });

  test('un rôle qui ne voit pas l\'écran ne reçoit pas le résultat (RBAC / RG-13)', () {
    final nav = donneesNav.aChaud(m);
    const groupes = {
      'Fiches de poste': 'm10-fiches-poste',
      'Types de pièces certifiantes': 'cfg-types-piece',
      'Chambres & lits': 'm3-chambres',
      'Modèles de messages': 'cfg-rappels',
      'Opérateurs & modes de règlement': 'cfg-operateurs-gsm',
      'Plannings': 'm10-planning',
      'Enquêtes de satisfaction': 'adm-enquetes',
      'Factures de sortie': 'm8-factures',
      'Journées d’hospitalisation': 'cfg-tarifs',
    };
    var vu = 0;
    for (final role in ['admin', 'stock', 'direction', 'caisse', 'medecin', 'laboratoire', 'comptable']) {
      final r = trouve(role, 'zorglub');
      for (final e in groupes.entries) {
        final ouvert = ecranOuvertAuRole(nav, role, e.value);
        if (!ouvert) {
          expect(r.containsKey(e.key), isFalse, reason: '$role ne voit pas ${e.value} : « ${e.key} » ne doit pas fuiter');
        } else {
          vu++;
        }
      }
    }
    expect(vu, greaterThan(0));
  });
}
