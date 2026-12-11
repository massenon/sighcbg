import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// LA DESCRIPTION DE POSTE (Direction, 29/11/2026) : lignes d'un champ multiligne, activités numérotées en continu d'une mission à l'autre, repli sur les champs d'avant, fiche d'un poste de
/// l'organigramme (rien d'inventé) et postes sans fiche.
void main() {
  test('les lignes : une par ligne non vide, sans tiret de liste', () {
    expect(fpLignes('- Convention collective du travail\n  – Contrat de travail\n\n• Note de service\r\nTexte seul'), ['Convention collective du travail', 'Contrat de travail', 'Note de service', 'Texte seul']);
    expect(fpLignes(null), isEmpty);
    expect(fpLignes('  \n \n'), isEmpty);
    expect(fpLignes(['- a', 'b', '']), ['a', 'b']);
  });

  test('les activités sont numérotées en continu d\'une mission à l\'autre', () {
    final f = {
      'missions': [
        {'mission': 'Contrôler le personnel', 'activites': 'contrôler les soins\nvérifier les documents', 'indicateurs': '100 % des documents sont vérifiés\n95 % des retards sont notifiés'},
        {'mission': 'Participer aux soins', 'activites': ['faire la visite', 'superviser les soins'], 'indicateurs': []},
      ]
    };
    final m = fpMissionsNumerotees(f);
    expect(m.map((x) => x.rang), [1, 2]);
    expect(m[0].activites, [(1, 'contrôler les soins'), (2, 'vérifier les documents')]);
    expect(m[1].activites, [(3, 'faire la visite'), (4, 'superviser les soins')], reason: 'la numérotation continue : la mission 2 commence à l\'activité 3');
    expect(m[0].resultats, ['100 % des documents sont vérifiés', '95 % des retards sont notifiés']);
    expect(m[1].resultats, isEmpty);
    expect(fpMissionsNumerotees({}), isEmpty);
  });

  test('relations et environnement : la saisie structurée, avec le repli sur les champs d\'avant', () {
    final neuf = fpRelations({'relationsInternesEntites': 'Direction\nSecteur soins', 'relationsInternesMoyens': 'Contacts physiques\nMails', 'relationsExternesEntites': 'DDS', 'environnementLieux': 'Secteur soins', 'environnementMoyens': 'Oxymètre\nTensiomètre'});
    expect(neuf.interneEntites, ['Direction', 'Secteur soins']);
    expect(neuf.interneMoyens, ['Contacts physiques', 'Mails']);
    expect(neuf.externeEntites, ['DDS']);
    expect(neuf.lieux, ['Secteur soins']);
    expect(neuf.moyensDeTravail, ['Oxymètre', 'Tensiomètre']);
    final ancien = fpRelations({'relationsInternes': 'Direction', 'relationsExternes': 'MS', 'environnement': 'Mobilier de bureau'});
    expect(ancien.interneEntites, ['Direction']);
    expect(ancien.externeEntites, ['MS']);
    expect(ancien.moyensDeTravail, ['Mobilier de bureau']);
  });

  test('la fiche d\'un poste de l\'organigramme : l\'intitulé et le niveau sont des faits, le reste est dit « à compléter », jamais inventé', () {
    final f = fpFicheDuPoste({'id': 'PST010', 'poste': ' Responsable Laboratoire ', 'niveau': 3});
    expect(f['intitule'], 'Responsable Laboratoire');
    expect(f['posteId'], 'PST010');
    expect(f['niveauN'], 'Niveau 3 de l’organigramme');
    expect(f['rattachement'], fpACompleter);
    expect(f['niveauSup'], '');
    expect(f.containsKey('statut'), isFalse, reason: 'l\'état de la fiche (actif, archivé) est posé par la collection, pas par la fiche du poste');
    expect(f['missions'], isEmpty);
    expect(f['redigee'], false);
  });

  test('le statut du titulaire : son champ, avec le repli sur l\'ancien rangement, jamais un état de fiche', () {
    expect(fpStatutTitulaire({'statutTitulaire': 'Employé', 'statut': 'actif'}), 'Employé');
    expect(fpStatutTitulaire({'statut': 'Employé'}), 'Employé', reason: 'fiche d\'avant : rangé dans `statut`');
    expect(fpStatutTitulaire({'statut': 'actif'}), '');
    expect(fpStatutTitulaire({'statut': 'archive'}), '');
    expect(fpStatutTitulaire({}), '');
  });

  test('les postes sans fiche : par identifiant du poste, à défaut par intitulé ; un poste archivé n\'en demande pas', () {
    final postes = [
      {'id': 'P1', 'poste': 'Médecin', 'statut': 'actif'},
      {'id': 'P2', 'poste': 'Caissier', 'statut': 'actif'},
      {'id': 'P3', 'poste': 'Ancien poste', 'statut': 'archive'},
      {'id': 'P4', 'poste': 'Comptable', 'statut': 'actif'},
      {'id': 'P5', 'poste': '', 'statut': 'actif'},
    ];
    final fiches = [
      {'id': 'F1', 'intitule': 'Médecin', 'posteId': 'P1'},
      {'id': 'F2', 'intitule': 'comptable '},
    ];
    expect([for (final p in fpPostesSansFiche(postes, fiches)) p['id']], ['P2'], reason: 'P1 par identifiant, P4 par intitulé (casse et espaces ignorés), P3 archivé, P5 sans intitulé');
    expect(fpPostesSansFiche(postes, [...fiches, {'id': 'F3', 'intitule': 'Caissier', 'statut': 'archive'}]), isEmpty, reason: 'une fiche archivée compte : on ne recrée pas ce que la Direction a archivé');
  });
}
