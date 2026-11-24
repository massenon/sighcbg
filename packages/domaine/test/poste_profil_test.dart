// PROFIL D'UN POSTE (24/11/2026) : un poste appairé à un rôle n'ouvre que les écrans de ce rôle, quel que soit l'agent connecté ; la liste des profils proposés à l'appairage est celle de la
// matrice (les dix profils demandés par la Direction y figurent), jamais écrite à la main.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final m = MatriceDroits.depuisJson((jsonDecode(File('../rbac/data/rbac.json').readAsStringSync()) as Map).cast<String, Object?>());

  // Les profils demandés (décision du 24/11/2026) et le rôle de la matrice qui les porte.
  const demandes = {
    'Comptable': 'comptable',
    'Gestionnaire de stock': 'stock',
    'RH': 'rh',
    'Direction': 'direction',
    'Accueil': 'reception',
    'Caisse-Pharmacie': 'caissier',
    'Laborantin/Biologiste': 'laborantin',
    'Médecin': 'medecin',
    'Sage-femme': 'sage_femme',
    'Infirmier': 'infirmier',
  };

  test('les dix profils demandés sont des rôles de la matrice (liste lue, pas écrite)', () {
    demandes.forEach((nom, role) => expect(m.roleConnu(role), isTrue, reason: '$nom : rôle « $role » absent de la matrice'));
    expect(m.libelle('caissier'), contains('Pharmacie'));
  });

  test('un poste borné au profil « caissier » n\'ouvre que les écrans du caissier, même pour un administrateur', () {
    final ecransCaissier = m.ecransVisibles('caissier');
    expect(ecransCaissier, isNotEmpty);
    final b = m.borneeAuProfil('caissier');
    expect(b.ecransVisibles('admin'), isNot(equals(m.ecransVisibles('admin'))), reason: 'l\'administrateur voit moins sur ce poste');
    expect(ecransCaissier.containsAll(b.ecransVisibles('admin')), isTrue, reason: 'jamais un écran que le profil n\'ouvre pas');
    for (final r in ['admin', 'comptable', 'medecin']) {
      expect(ecransCaissier.containsAll(b.ecransVisibles(r)), isTrue, reason: r);
    }
    // et le profil lui-même garde tout ce qu'il a
    expect(b.ecransVisibles('caissier'), ecransCaissier);
  });

  test('les droits d\'écriture sont l\'intersection de ceux de l\'agent et du profil', () {
    final b = m.borneeAuProfil('comptable');
    for (final e in b.ecransVisibles('admin')) {
      final lim = m.droit('comptable', e);
      expect(b.droit('admin', e).editer, m.droit('admin', e).editer && lim.editer, reason: e);
    }
  });

  test('un profil archivé (pharmacien, à l’extraction) ou inconnu ne borne rien : le poste ne devient pas inutilisable', () {
    // (le RH n'est plus archivé dans la matrice depuis le 24/11/2026 : le pharmacien, archivé à l'extraction, sert d'exemple)
    expect(m.estArchive('pharmacien'), isTrue);
    expect(m.borneeAuProfil('pharmacien').ecransVisibles('admin'), m.ecransVisibles('admin'));
    expect(m.borneeAuProfil('inconnu').ecransVisibles('admin'), m.ecransVisibles('admin'));
  });
}
