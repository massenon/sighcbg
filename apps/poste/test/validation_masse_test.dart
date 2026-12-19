import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/validation_poste.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';
import 'package:sigh_poste/shell/menus_barre.dart' show initialesDe;

import 'aide_prix.dart';

final auj = DateTime(2026, 11, 24, 10);

ContexteEcran contexte(Magasin m, String role, String nom) => ContexteEcran(
    ecranId: 'adm-validations',
    role: role,
    droit: const Droit(voir: true, editer: true, annuler: false),
    magasin: m,
    aller: (_) {},
    utilisateur: nom,
    horloge: () => auj,
    child: const SizedBox());

/// VALIDATION EN MASSE des référentiels (Direction, 24/11/2026) : le MÊME geste que le bouton de la ligne, répété ; mêmes refus nommés, une ligne de journal par élément,
/// une ligne de synthèse ; idempotent. Et l'avatar d'un compte sans agent : les initiales de l'identifiant.
void main() {
  test('le profil de la famille valide tout d’un coup ; un autre profil n’a aucune cible (commande absente) ; une seconde passe ne retrouve rien', () {
    final m = jeuLivreAvecGrille()..horloge = () => auj;
    const v = ValidationCrud('actes');
    final lignes = m.collection('actes').actives;
    final vp = ValidationPoste(contexte(m, 'direction', 'La Direction'));
    final cibles = vp.aValiderParmi(v, lignes);
    expect(cibles.length, greaterThan(1));
    expect(ValidationPoste(contexte(m, 'caissier', 'Un caissier')).aValiderParmi(v, lignes), isEmpty, reason: 'hors famille : la commande est absente');
    final avantAudit = m.collection('audit').toutes.where((x) => '${x['action']}' == 'Validation').length;
    final b = vp.validerEnMasse('actes', cibles);
    expect(b.valides + b.refuses.length, cibles.length);
    expect(b.valides, greaterThan(0));
    for (final r in b.refuses) {
      expect(r.refus.code, isNotEmpty, reason: 'un refus se nomme, ligne par ligne');
    }
    expect(m.collection('audit').toutes.where((x) => '${x['action']}' == 'Validation').length - avantAudit, b.valides, reason: 'RG-12 : une ligne de journal par validation');
    expect(m.collection('audit').toutes.where((x) => '${x['action']}' == 'Validation en masse'), hasLength(1));
    final reste = vp.aValiderParmi(v, m.collection('actes').actives);
    expect(reste.length, b.refuses.length, reason: 'une ligne refusée reste à valider, les autres sont validées');
    final encore = vp.validerEnMasse('actes', reste);
    expect(encore.valides, 0, reason: 'idempotent');
  });

  test('l’avatar d’un compte sans agent porte les initiales de l’identifiant, jamais un rond vide', () {
    expect(initialesDe('admin.essai'), 'AE');
    expect(initialesDe('admin'), 'A');
    expect(initialesDe('Awa Koné'), 'AK');
    expect(initialesDe('Jean-Pierre Dupont'), 'JD');
    expect(initialesDe(''), '?');
  });
}
