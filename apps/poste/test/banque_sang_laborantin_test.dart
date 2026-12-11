import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';

/// LA BANQUE DE SANG AU LABORANTIN (décision de l'utilisateur du 10/12/2026) : la fiche de rôle de la GRAINE (jeu livré, `assets/donnees/jeu/rbac.json`, engendrée par
/// `tool/jeu_baguidi/socle.dart`) ouvre « Banque de sang » et « Donneurs & transfusions » au Laborantin, en lecture et en écriture, sans archivage. La matrice engendrée
/// (`rbac.json`) n'est pas éditée : c'est la superposition à chaud qui ouvre les écrans, et l'Assistant (I53) lit les poches sous ce droit.
final nav = DonneesNavigation.depuisDossier();
const dossierGraine = 'assets/donnees/jeu';
const role = 'laborantin';
final jour = DateTime(2026, 12, 10, 9);

Magasin graine() => Magasin.depuisDossier(['rbac', 'modulesActifs', 'specialites', 'poches', 'donneurs', 'surveillancesTransfusion'], dossierGraine)
  ..horloge = () => jour;

void main() {
  test('la matrice engendrée n’ouvre ces deux écrans à personne : la décision est bien une case de la fiche de rôle de la graine', () {
    for (final e in ['m5-banque-sang', 'm5-donneurs']) {
      expect((nav.matriceEngendree ?? nav.matrice).peutVoir(role, e), isFalse, reason: e);
    }
    final f = graine().collection('rbac').toutes.firstWhere((x) => x['role'] == role);
    final ecrans = (f['droitsEcrans'] as Map).cast<String, Object?>();
    for (final e in ['m5-banque-sang', 'm5-donneurs']) {
      expect(ecrans[e], {'voir': true, 'editer': true, 'annuler': false}, reason: e);
    }
  });

  test('à la graine, le laborantin VOIT et MODIFIE la banque de sang et les donneurs, sans archivage', () {
    final m = nav.aChaud(graine()).matrice;
    for (final e in ['m5-banque-sang', 'm5-donneurs']) {
      expect(m.peutVoir(role, e), isTrue, reason: e);
      expect(m.peutEditer(role, e), isTrue, reason: e);
      expect(m.peutAnnuler(role, e), isFalse, reason: e);
    }
  });

  test('une fiche de rôle qui retire la banque de sang la referme (la clinique règle la case)', () {
    final mag = graine();
    final f = mag.collection('rbac').toutes.firstWhere((x) => x['role'] == role);
    mag.collection('rbac').mettreAJour(f['id'], {
      'droitsEcrans': {...(f['droitsEcrans'] as Map).cast<String, Object?>(), 'm5-banque-sang': {'voir': false, 'editer': false, 'annuler': false}}
    });
    expect(nav.aChaud(mag).matrice.peutVoir(role, 'm5-banque-sang'), isFalse);
  });

  test('l’Assistant (I53) répond au laborantin sur les poches, cite la banque de sang, et ne lui montre pas les transfusions (sérologies)', () {
    final mag = graine();
    final mat = nav.aChaud(mag).matrice;
    final cx = ContexteAst(
      role: role,
      lire: (n) => mag.collection(n).actives,
      peutVoirEcran: (e) => mat.peutVoir(role, e),
      sensibles: DroitsSensibles(fiches: mag.collection('rbac').actives, peutVoirEcran: mat.peutVoir),
      maintenant: jour,
      libelleEcran: (e) => nav.manifeste.ecran(e)?.label ?? e,
    );
    final r = AssistantAst().repondre('Combien de poches de sang disponibles ?', cx);
    expect(r.intention, 'I53');
    expect(r.statut, 'reponse');
    expect(r.sources.map((s) => s.ecran), contains('m5-banque-sang'));
    final lignes = [for (final l in r.tableau!.lignes) l.join(' : ')];
    final poches = mag.collection('poches').actives;
    expect(lignes, contains('Poches disponibles : ${sangKpisBanque(poches).disponibles}'));
    expect(lignes.any((l) => l.startsWith('Transfusions surveillées')), isFalse);
  });
}
