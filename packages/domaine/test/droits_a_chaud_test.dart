import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef Fiche = Map<String, Object?>;

List<Fiche> _lire(String chemin) => [for (final f in jsonDecode(File(chemin).readAsStringSync()) as List) (f as Map).cast<String, Object?>()];

/// Droits À CHAUD : la matrice recalculée depuis le manifeste, la collection `rbac` et `modulesActifs`, comme `N.can()` / `N.droits()` de la maquette.
void main() {
  final brut = (jsonDecode(File('../rbac/data/rbac.json').readAsStringSync()) as Map).cast<String, Object?>();
  final base = MatriceDroits.depuisJson(brut);
  final manifeste = Manifeste.depuisJson((jsonDecode(File('../referentiels/data/manifeste.json').readAsStringSync()) as Map).cast<String, Object?>());
  // Les fiches `rbac` de l'EXTRACTION (copie figée de l'ancien jeu : pharmacien et RH archivés). Le jeu livré les rouvre (06/11/2026) : voir `jeuRbacLivre`.
  final jeuRbac = _lire('../../apps/poste/assets/donnees/rbac.reference.json');
  final jeuRbacLivre = _lire('../../apps/poste/assets/donnees/jeu/rbac.json');
  // La configuration des activités avec laquelle `rbac.json` a été engendré (banque de sang et donneurs fermés), RÉFÉRENCE de la superposition. Le jeu
  // livré, lui, porte en plus les fermetures de la Clinique Baguidi (voir le dernier groupe).
  final jeuModules = _lire('../../apps/poste/assets/donnees/modulesActifs.reference.json');
  // Le jeu livré ne ferme plus rien depuis le 06/11/2026 (nuit) ; les fermetures du périmètre de l'ancien jeu (M1 à M5, statistiques et tableaux de bord
  // cliniques) sont REPOSÉES ici, pour éprouver que le mécanisme de fermeture contre la configuration de l'extraction fonctionne toujours.
  final livreReel = _lire('../../apps/poste/assets/donnees/jeu/modulesActifs.json');
  Fiche ferm(String id, String module, {List<String>? ecrans, String code = ''}) => {
        'id': id,
        'code': code.isEmpty ? 'MODULE-$module' : code,
        'module': module,
        if (ecrans != null) 'ecrans': ecrans,
        'actif': false,
        'motif': 'Hors périmètre Clinique Baguidi (médecine du travail)',
        'fermeLe': '2026-11-06',
        'fermePar': 'Direction',
      };
  final jeuLivre = <Fiche>[
    ...jeuModules,
    ferm('MOD03', 'M1'),
    ferm('MOD04', 'M2'),
    ferm('MOD05', 'M3'),
    ferm('MOD06', 'M4'),
    ferm('MOD07', 'M5'),
    ferm('MOD08', 'PIL', code: 'PIL-STATSCLI', ecrans: ['m4-stats-maternite', 'm2-stats-echographie', 'm5-stats-examens', 'm2-stats-consultations', 'm3-stats-bloc', 'm3-stats-hospitalisations']),
    ferm('MOD09', 'DASH', code: 'DASH-POSTESCL', ecrans: ['dash-medecin', 'dash-infirmier', 'dash-laborantin', 'dash-aide-soignant', 'dash-echographiste', 'dash-chirurgien', 'dash-anesthesiste', 'dash-maternite', 'dash-patient']),
  ];

  MatriceDroits calc({List<Fiche>? rbac, List<Fiche>? modules}) =>
      superposerDroits(base, manifeste, rbac: rbac ?? jeuRbac, modulesActifs: modules ?? jeuModules);
  List<Fiche> rouvertes() => [for (final f in jeuModules) {...f, 'statut': 'archive'}];
  String d(MatriceDroits m, String role, String ecran) {
    final x = m.droit(role, ecran);
    return '${x.voir ? 1 : 0}${x.editer ? 1 : 0}${x.annuler ? 1 : 0}';
  }

  test('PARITÉ : recalculée depuis le manifeste et le jeu, la matrice égale celle que la maquette a extraite (22 rôles, tous les écrans)', () {
    final m = calc();
    final ecarts = <String>[];
    var n = 0;
    final parRole = (brut['parRole'] as Map).cast<String, Object?>();
    for (final role in parRole.keys) {
      final attendu = (parRole[role] as Map).cast<String, Object?>();
      for (final e in manifeste.tousLesEcrans.where((e) => !e.hub)) {
        // Une page de saisie porte les droits du registre qu'elle alimente (`servant`) : la matrice extraite, elle, la résolvait sur son propre module.
        final cible = e.servant ?? e.id;
        final a = attendu[cible] as List?;
        final att = a == null ? 'absent' : '${a[0]}${a[1]}${a[2]}';
        final cal = m.peutVoir(role, e.id) ? d(m, role, e.id) : 'absent';
        n++;
        if (att != cal) ecarts.add('$role/${e.id}: attendu $att, calculé $cal');
      }
      expect(m.estArchive(role), base.estArchive(role), reason: '$role archive');
      expect(m.libelle(role), base.libelle(role), reason: '$role libellé');
      expect(m.accueil(role), base.accueil(role), reason: '$role accueil');
    }
    expect(n, greaterThan(5000));
    expect(ecarts, isEmpty, reason: ecarts.take(40).join('\n'));
  });

  test('MATRICE ENGENDRÉE : une page de saisie y porte les mêmes droits que son registre (extraction corrigée, E1123)', () {
    final pages = manifeste.tousLesEcrans.where((e) => e.servant != null).toList();
    expect(pages, isNotEmpty);
    for (final role in base.rolesBruts.map((r) => '${r['id']}')) {
      for (final e in pages) {
        expect(base.droit(role, e.id), base.droit(role, e.servant!), reason: '$role : ${e.id} suit ${e.servant}');
      }
    }
  });

  test('FERMETURE : la banque de sang et la transfusion sont fermées pour TOUS les rôles, administrateur compris (E203)', () {
    final m = calc();
    for (final role in base.rolesBruts.map((r) => '${r['id']}')) {
      expect(m.peutVoir(role, 'm5-banque-sang'), isFalse, reason: role);
      expect(m.peutVoir(role, 'm5-donneurs'), isFalse, reason: role);
    }
    // Le laboratoire, lui, reste ouvert : la fermeture porte sur des ÉCRANS nommés, pas sur le module.
    expect(m.peutVoir('admin', 'm5-demandes'), isTrue);
    expect(m.peutVoir('laborantin', 'm5-demandes'), isTrue);
    final f = m.fermetures!.fermeturePour('m5-banque-sang', 'M5')!;
    expect(f['motif'], 'La clinique ne pratique pas la banque de sang.');
    expect(m.ecranActif('m5-banque-sang', 'M5'), isFalse);
    expect(m.ecranActif('m5-demandes', 'M5'), isTrue);
  });

  test('RÉOUVERTURE : une fiche de fermeture ARCHIVÉE ne ferme plus rien ; les droits d\'origine reviennent', () {
    final m = calc(modules: rouvertes());
    expect(m.fermetures!.ecrans, isEmpty);
    // Les rôles que le manifeste ouvre à la banque de sang : laborantin, médecin, dm, admin, direction.
    expect(d(m, 'admin', 'm5-banque-sang'), '111');
    expect(d(m, 'laborantin', 'm5-banque-sang'), '111');
    expect(d(m, 'direction', 'm5-banque-sang'), '100', reason: 'la direction lit tout, n\'écrit pas le clinique');
    expect(d(m, 'admin', 'm5-donneurs'), '111');
    expect(m.peutVoir('caissier', 'm5-banque-sang'), isFalse, reason: 'rouvrir une activité n\'ouvre pas un écran à un rôle que le manifeste exclut');
    expect(m.peutVoir('reception', 'm5-donneurs'), isFalse);
  });

  test('FERMETURE D\'UN MODULE ENTIER : tous ses écrans disparaissent, pour tous les rôles ; la réouverture rend tout', () {
    final fiche = <Fiche>[
      {'id': 'MOD9', 'code': 'M13', 'libelle': 'Administration', 'module': 'M13', 'actif': false, 'motif': 'Essai'}
    ];
    final m = calc(modules: fiche);
    for (final role in ['admin', 'direction', 'reception']) {
      expect(m.peutVoir(role, 'm13-courriers'), isFalse, reason: role);
      expect(m.peutVoir(role, 'm13-repertoire-ambulances'), isFalse, reason: role);
    }
    expect(m.peutVoir('admin', 'm1-patients'), isTrue);
    expect(m.fermetures!.fermeturePour('m13-courriers', 'M13')!['motif'], 'Essai');
    final rouvert = calc(modules: [
      {...fiche.first, 'statut': 'archive'}
    ]);
    expect(rouvert.peutVoir('admin', 'm13-courriers'), isTrue);
    // Une fiche réactivée (actif: true) ne ferme rien non plus.
    expect(calc(modules: [
      {...fiche.first, 'actif': true}
    ]).peutVoir('admin', 'm13-courriers'), isTrue);
  });

  test('LE NOYAU NE SE FERME PAS : une fiche qui fermerait CFG ou DASH en entier est sans effet (l\'interrupteur et la page d\'accueil restent)', () {
    final m = calc(modules: [
      ...jeuModules,
      {'id': 'X1', 'module': 'CFG', 'libelle': 'Configuration', 'actif': false},
      {'id': 'X2', 'module': 'DASH', 'libelle': 'Tableaux de bord', 'actif': false},
    ]);
    expect(m.peutVoir('admin', 'cfg-modules'), isTrue);
    expect(m.peutVoir('admin', 'dash-admin'), isTrue);
    expect(m.ecranActif('cfg-modules', 'CFG'), isTrue);
    // Fermer un ÉCRAN nommé de ces modules reste possible (c'est un geste voulu, pas la fermeture du module).
    final nomme = calc(modules: [
      {'id': 'X3', 'module': 'DASH', 'ecrans': ['dash-direction'], 'actif': false}
    ]);
    expect(nomme.peutVoir('direction', 'dash-direction'), isFalse);
    expect(nomme.peutVoir('admin', 'dash-admin'), isTrue);
  });

  test('SURCHARGE : un écran l\'emporte sur son module ; un écran non réglé suit son module', () {
    final sansFiche = calc(rbac: const []);
    expect(d(sansFiche, 'reception', 'm1-patients'), '111', reason: 'sans fiche, le manifeste ouvre tout au rôle qui voit le module');
    final m = calc(rbac: [
      {
        'id': 'T1',
        'role': 'reception',
        'statut': 'actif',
        'droits': {
          'M1': {'editer': true, 'annuler': false}
        },
        'droitsEcrans': {
          'm1-patients': {'voir': true, 'editer': false, 'annuler': false}
        }
      }
    ]);
    expect(d(m, 'reception', 'm1-patients'), '100', reason: 'l\'écran l\'emporte');
    expect(d(m, 'reception', 'm1-pieces'), '110', reason: 'l\'écran non réglé suit le module');
  });

  test('SURCHARGE : fermer un module retire ses écrans ; voir:false sur un écran le retire seul', () {
    final m = calc(rbac: [
      {
        'id': 'T2',
        'role': 'reception',
        'statut': 'actif',
        'droits': {
          'M13': {'voir': false}
        },
        'droitsEcrans': {
          'm1-pieces': {'voir': false}
        }
      }
    ]);
    expect(m.peutVoir('reception', 'm13-courriers'), isFalse);
    expect(m.droit('reception', 'm13-courriers'), Droit.aucun);
    expect(m.peutVoir('reception', 'm1-pieces'), isFalse);
    expect(m.peutVoir('reception', 'm1-patients'), isTrue);
  });

  test('UNE SURCHARGE QUI POSE voir:true ACCORDE : un rôle créé part de zéro et s\'ouvre par ses fiches', () {
    final m = calc(rbac: [
      ...jeuRbac,
      {
        'id': 'T3',
        'role': 'role-cree',
        'nouveau': true,
        'statut': 'actif',
        'libelle': 'Auditeur',
        'accueil': 'm1-patients',
        'droits': {
          'M1': {'voir': true, 'editer': false, 'annuler': false}
        },
        'droitsEcrans': {
          'm12-journaux': {'voir': true, 'editer': false, 'annuler': false}
        }
      }
    ]);
    expect(m.roleConnu('role-cree'), isTrue);
    expect(m.libelle('role-cree'), 'Auditeur');
    expect(m.accueil('role-cree'), 'm1-patients');
    expect(m.peutVoir('role-cree', 'm12-journaux'), isTrue, reason: 'accordé par l\'écran, hors de tout rôle du manifeste');
    expect(m.peutEditer('role-cree', 'm12-journaux'), isFalse);
    expect(m.peutVoir('role-cree', 'm12-ecritures'), isFalse, reason: 'le reste du module ne s\'ouvre pas');
    expect(m.peutVoir('role-cree', 'm8-caisse'), isFalse, reason: 'tout ce qui n\'est pas ouvert est refusé');
    // Une surcharge accordant l'écran d'une ACTIVITÉ FERMÉE ne la rouvre pas.
    final fermee = calc(rbac: [
      ...jeuRbac,
      {
        'id': 'T4',
        'role': 'admin',
        'statut': 'actif',
        'droitsEcrans': {
          'm5-banque-sang': {'voir': true, 'editer': true, 'annuler': true}
        }
      }
    ]);
    expect(fermee.peutVoir('admin', 'm5-banque-sang'), isFalse);
  });

  test('RÔLE ARCHIVÉ : aucun écran, mais le rôle reste connu ; la restauration le rend', () {
    final fiches = [
      ...jeuRbac,
      {'id': 'T5', 'role': 'comptable', 'statut': 'archive'}
    ];
    final m = calc(rbac: fiches);
    expect(m.estArchive('comptable'), isTrue);
    expect(m.roleConnu('comptable'), isTrue);
    expect(m.ecransVisibles('comptable'), isEmpty);
    expect(m.peutVoir('comptable', 'm12-journaux'), isFalse);
    expect(calc().peutVoir('comptable', 'm12-journaux'), isTrue);
    expect(calc().estArchive('comptable'), isFalse);
  });

  test('RENOMMAGE : le libellé de la fiche l\'emporte sur celui d\'origine, et se rend quand la fiche le retire', () {
    final m = calc(rbac: [
      ...jeuRbac,
      {'id': 'T6', 'role': 'stock', 'statut': 'actif', 'libelle': 'Magasinier principal'}
    ]);
    expect(m.libelle('stock'), 'Magasinier principal');
    expect(calc(rbac: jeuRbac).libelle('stock'), base.libelle('stock'));
  });

  test('ÉCRAN UNIVERSEL : ouvert à tout poste (voir et éditer, jamais annuler), ne rouvre pas un module fermé, cède devant une surcharge d\'écran', () {
    final m = calc();
    // `m7-besoins` : exprimer un besoin appartient à tout agent, même à un rôle dont M7 n'est pas ouvert.
    for (final role in ['medecin', 'aide_soignant', 'reception', 'caissier']) {
      expect(m.peutVoir(role, 'm7-besoins'), isTrue, reason: role);
      expect(m.peutEditer(role, 'm7-besoins'), isTrue, reason: role);
      expect(m.peutAnnuler(role, 'm7-besoins'), isFalse, reason: '$role n\'annule pas le bon d\'un autre service');
    }
    // Un module fermé n'est PAS rouvert par l'universel, administrateur compris.
    final ferme = calc(modules: [
      {'id': 'F7', 'module': 'M7', 'libelle': 'Achats', 'actif': false}
    ]);
    expect(ferme.peutVoir('medecin', 'm7-besoins'), isFalse);
    expect(ferme.peutVoir('admin', 'm7-besoins'), isFalse);
    // Une surcharge d'écran explicite garde le dernier mot.
    final nomme = calc(rbac: [
      {
        'id': 'T7',
        'role': 'medecin',
        'statut': 'actif',
        'droitsEcrans': {
          'm7-besoins': {'voir': false}
        }
      }
    ]);
    expect(nomme.peutVoir('medecin', 'm7-besoins'), isFalse);
    expect(nomme.peutVoir('aide_soignant', 'm7-besoins'), isTrue);
    // La fermeture du MODULE par une fiche de rôle (rôle créé « à zéro ») ne retire pas l'écran universel.
    final zero = calc(rbac: [
      {
        'id': 'T8',
        'role': 'medecin',
        'statut': 'actif',
        'droits': {
          'M7': {'voir': false, 'editer': false, 'annuler': false}
        }
      }
    ]);
    expect(zero.peutVoir('medecin', 'm7-besoins'), isTrue);
  });

  test('PAGE DE SAISIE (servant) : elle porte les droits du registre qu\'elle alimente et se ferme avec lui', () {
    final m = calc();
    // L'échographiste écrit `m2-imagerie` par surcharge d'écran : il saisit donc le compte rendu, qu'il n'écrirait pas par son module (M2 en lecture).
    expect(d(m, 'echographiste', 'm2-imagerie'), '111');
    expect(d(m, 'echographiste', 'm2-imagerie-cr'), '111');
    // Le caissier lit l'inventaire : sa feuille de comptage est en lecture, pas en écriture par son module M6.
    expect(d(m, 'caissier', 'm6-inventaire-feuille'), d(m, 'caissier', 'm6-inventaire'));
    // Fermer le registre ferme la page : son adresse serait sinon une porte dérobée.
    final fermeeEcran = calc(modules: [
      {'id': 'F8', 'module': 'M2', 'ecrans': ['m2-imagerie'], 'actif': false}
    ]);
    expect(fermeeEcran.peutVoir('echographiste', 'm2-imagerie-cr'), isFalse);
    expect(fermeeEcran.peutVoir('echographiste', 'm2-imagerie-radiographie'), isTrue);
  });

  test('DOUBLONS : plusieurs fiches pour un même rôle se FUSIONNENT champ par champ, la dernière l\'emportant sur ce qu\'elle définit seulement', () {
    final f = surchargesParRole([
      {
        'role': 'x',
        'libelle': 'Premier',
        'statut': 'archive',
        'droits': {
          'M1': {'voir': true}
        }
      },
      {
        'role': 'x',
        'libelle': 'Second',
        'statut': 'actif',
        'droits': {
          'M2': {'voir': false}
        }
      },
      {'role': 'x', 'libelleCourt': null},
    ]);
    expect(f['x']!['libelle'], 'Second');
    expect(f['x']!['statut'], 'actif');
    expect((f['x']!['droits'] as Map).keys.toSet(), {'M1', 'M2'});
  });

  test('SANS FICHE : la collection vide ne change rien à la matrice calculée (aucune fermeture, droits d\'origine du manifeste)', () {
    final m = superposerDroits(base, manifeste);
    expect(m.fermetures!.ecrans, isEmpty);
    expect(m.fermetures!.modules, isEmpty);
    expect(m.peutVoir('admin', 'm5-banque-sang'), isTrue);
  });

  group('AVEC RÉFÉRENCE : la matrice engendrée reste la BASE, seul ce qui a changé depuis les fiches de l\'extraction la remplace', () {
    MatriceDroits chaud({List<Fiche>? rbac, List<Fiche>? modules, MatriceDroits? sur}) => superposerDroits(sur ?? base, manifeste,
        rbac: rbac ?? jeuRbac, modulesActifs: modules ?? jeuModules, referenceRbac: jeuRbac, referenceModules: jeuModules);
    String cases(MatriceDroits m, String role) {
      final l = [for (final e in manifeste.tousLesEcrans.where((e) => !e.hub)) '${e.id}=${m.peutVoir(role, e.id) ? d(m, role, e.id) : '-'}']..sort();
      return l.join(',');
    }

    test('fiches inchangées : la matrice est EXACTEMENT la matrice engendrée, case pour case, pour les 22 rôles', () {
      final m = chaud();
      for (final role in base.rolesBruts.map((r) => '${r['id']}')) {
        expect(cases(m, role), cases(base, role), reason: role);
        expect(m.estArchive(role), base.estArchive(role), reason: role);
        expect(m.libelle(role), base.libelle(role), reason: role);
        expect(m.accueil(role), base.accueil(role), reason: role);
      }
    });

    test('une case retouchée dans la matrice engendrée (banc de test) survit tant que les fiches ne changent pas', () {
      final j = jsonDecode(jsonEncode(brut)) as Map<String, Object?>;
      ((j['parRole'] as Map)['da'] as Map)['m14-taches'] = [1, 0, 0];
      final retouchee = MatriceDroits.depuisJson(j);
      expect(retouchee.droit('da', 'm14-taches').voir, isTrue);
      final m = chaud(sur: retouchee);
      expect(d(m, 'da', 'm14-taches'), '100');
      expect(m.peutVoir('da', 'm1-patients'), base.peutVoir('da', 'm1-patients'));
    });

    test('RÉOUVERTURE : les fiches de fermeture archivées font paraître l\'écran, avec les droits que le manifeste donne', () {
      final m = chaud(modules: rouvertes());
      expect(base.peutVoir('admin', 'm5-banque-sang'), isFalse, reason: 'la matrice engendrée ne le porte pas');
      expect(d(m, 'admin', 'm5-banque-sang'), '111');
      expect(d(m, 'laborantin', 'm5-donneurs'), '111');
      expect(d(m, 'direction', 'm5-banque-sang'), '100');
      expect(m.peutVoir('caissier', 'm5-banque-sang'), isFalse);
      expect(m.peutVoir('admin', 'm5-demandes'), base.peutVoir('admin', 'm5-demandes'));
    });

    test('FERMETURE À CHAUD : un module fermé retire ses écrans de tous les rôles, le reste de la matrice ne bouge pas', () {
      final m = chaud(modules: [
        ...jeuModules,
        {'id': 'F9', 'module': 'M13', 'libelle': 'Administration', 'actif': false, 'motif': 'Essai'}
      ]);
      expect(m.peutVoir('admin', 'm13-courriers'), isFalse);
      expect(m.peutVoir('reception', 'm13-repertoire-ambulances'), isFalse);
      expect(cases(m, 'caissier'), cases(base, 'caissier'));
      expect(m.fermetures!.fermeturePour('m13-courriers', 'M13')!['motif'], 'Essai');
    });

    test('FICHE MODIFIÉE : seules les cases touchées changent ; un écran retiré à un rôle disparaît, son module reste', () {
      final modifiees = [
        for (final f in jeuRbac)
          f['role'] == 'reception'
              ? {
                  ...f,
                  'droitsEcrans': {
                    ...(f['droitsEcrans'] as Map).cast<String, Object?>(),
                    'm13-repertoire-ambulances': {'voir': false}
                  }
                }
              : f
      ];
      final m = chaud(rbac: modifiees);
      expect(m.peutVoir('reception', 'm13-repertoire-ambulances'), isFalse);
      expect(m.peutVoir('reception', 'm13-courriers'), base.peutVoir('reception', 'm13-courriers'));
      expect(cases(m, 'medecin'), cases(base, 'medecin'));
    });

    test('ARCHIVAGE DE RÔLE : le rôle n\'a plus aucun écran ; restauré, il retrouve la matrice engendrée', () {
      final archive = [
        for (final f in jeuRbac) f['role'] == 'comptable' ? {...f, 'statut': 'archive'} : f
      ];
      final m = chaud(rbac: archive);
      expect(m.estArchive('comptable'), isTrue);
      expect(m.ecransVisibles('comptable'), isEmpty);
      expect(cases(chaud(), 'comptable'), cases(base, 'comptable'));
    });

    test('RÔLE CRÉÉ : il vient entièrement des fiches, la matrice engendrée n\'en sait rien', () {
      final m = chaud(rbac: [
        ...jeuRbac,
        {
          'id': 'N1',
          'role': 'auditeur',
          'nouveau': true,
          'statut': 'actif',
          'libelle': 'Auditeur',
          'droitsEcrans': {
            'm12-journaux': {'voir': true, 'editer': false, 'annuler': false}
          }
        }
      ]);
      expect(m.roleConnu('auditeur'), isTrue);
      expect(m.libelle('auditeur'), 'Auditeur');
      expect(d(m, 'auditeur', 'm12-journaux'), '100');
      expect(m.peutVoir('auditeur', 'm8-caisse'), isFalse);
    });
  });

  group('JEU LIVRÉ du 06/11/2026 : tout est rouvert', () {
    test('pharmacien et RH, archivés à l\'extraction, sont rouverts par le jeu : leurs écrans reparaissent, le reste de la matrice ne bouge pas', () {
      final m = superposerDroits(base, manifeste,
          rbac: jeuRbacLivre, modulesActifs: const [], referenceRbac: jeuRbac, referenceModules: jeuModules);
      // Le pharmacien reste archivé à l'extraction ; le RH porte ses écrans dans la matrice depuis le 24/11/2026 (« donne la matrice des droits avec la fiche du personnel »).
      expect(base.estArchive('pharmacien'), isTrue);
      expect(base.estArchive('rh'), isFalse);
      expect(m.estArchive('pharmacien') || m.estArchive('rh'), isFalse);
      expect(m.peutVoir('pharmacien', 'm6-stock-detail'), isTrue);
      expect(m.peutVoir('rh', 'm10-personnel'), isTrue);
      final nouveaux = {'pharmacien', 'rh'};
      for (final role in [for (final r in base.rolesBruts) '${r['id']}']) {
        if (nouveaux.contains(role)) continue;
        for (final e in manifeste.tousLesEcrans.where((e) => !e.hub && !const {'m5-banque-sang', 'm5-donneurs'}.contains(e.id))) {
          expect(d(m, role, e.id), d(base, role, e.id), reason: '$role / ${e.id}');
        }
      }
    });

    test('la banque de sang et les donneurs, fermés dans la matrice engendrée, s\'ouvrent aux rôles que le manifeste y admet quand le jeu ne ferme plus rien', () {
      final m = superposerDroits(base, manifeste,
          rbac: jeuRbacLivre, modulesActifs: const [], referenceRbac: jeuRbac, referenceModules: jeuModules);
      for (final id in ['m5-banque-sang', 'm5-donneurs']) {
        expect(base.peutVoir('admin', id), isFalse, reason: 'engendrée fermée');
        for (final role in ['admin', 'laborantin', 'medecin', 'dm', 'direction']) {
          expect(m.peutVoir(role, id), isTrue, reason: '$role / $id');
        }
        expect(m.peutVoir('caissier', id), isFalse, reason: 'le manifeste ne l\'admet pas');
      }
      expect(m.fermetures!.fermeturePour('m5-banque-sang', 'M5'), isNull);
    });
  });

  group('JEU LIVRÉ (Clinique Baguidi) : les fermetures du périmètre prennent effet contre la configuration de l\'extraction', () {
    MatriceDroits livre({List<Fiche>? modules}) => superposerDroits(base, manifeste,
        rbac: jeuRbac, modulesActifs: modules ?? jeuLivre, referenceRbac: jeuRbac, referenceModules: jeuModules);
    const clinique = {'M1', 'M2', 'M3', 'M4', 'M5'};
    final nommes = <String>{
      for (final f in jeuLivre)
        if (f['actif'] == false && f['ecrans'] is List) ...(f['ecrans'] as List).map((e) => '$e')
    };
    bool ferme(EcranNav e) => clinique.contains(e.module) || nommes.contains(e.id);
    final roles = [for (final r in base.rolesBruts) '${r['id']}'];

    test('le jeu livré est VIDE (M1 à M10 ouverts) ; une configuration de périmètre posée par-dessus la référence garde les deux fiches et ajoute les fermetures', () {
      expect(livreReel, isEmpty, reason: 'Direction, 06/11/2026 : tout est ouvert, banque de sang et donneurs comprises');
      expect(jeuLivre.take(2).map((f) => f['id']), ['MOD01', 'MOD02']);
      expect(jeuModules.map((f) => f['id']), ['MOD01', 'MOD02']);
      final modules = {for (final f in jeuLivre) if (f['ecrans'] == null) '${f['module']}'};
      expect(modules, clinique);
      expect(nommes, containsAll(['m4-stats-maternite', 'm3-stats-hospitalisations', 'dash-medecin', 'dash-patient']));
      for (final f in jeuLivre.skip(2)) {
        expect(f['motif'], 'Hors périmètre Clinique Baguidi (médecine du travail)');
        expect(f['fermeLe'], '2026-11-06');
        expect(f['fermePar'], 'Direction');
      }
    });

    test('aucun rôle ne voit un écran fermé ; les écrans ouverts gardent exactement leurs droits engendrés', () {
      final m = livre();
      for (final role in roles) {
        for (final e in manifeste.tousLesEcrans.where((e) => !e.hub)) {
          if (ferme(e)) {
            expect(m.peutVoir(role, e.id), isFalse, reason: '$role voit ${e.id}');
          } else {
            expect(d(m, role, e.id), d(base, role, e.id), reason: '$role / ${e.id}');
            expect(m.peutVoir(role, e.id), base.peutVoir(role, e.id), reason: '$role / ${e.id}');
          }
        }
      }
    });

    test('M8, MECeF et le reste du pilotage restent ouverts ; les fermetures se nomment', () {
      final m = livre();
      expect(m.peutVoir('admin', 'm8-operations'), isTrue);
      expect(m.peutVoir('admin', 'mecef-factures') || manifeste.ecran('mecef-factures') == null, isTrue);
      expect(m.peutVoir('admin', 'm12-tableau-decisionnel'), isTrue);
      expect(m.peutVoir('admin', 'dash-admin'), isTrue);
      expect(m.fermetures!.modules.keys.toSet(), clinique);
      expect(m.fermetures!.fermeturePour('m1-patients', 'M1')?['id'], 'MOD03');
      expect(m.fermetures!.fermeturePour('dash-medecin', 'DASH')?['code'], 'DASH-POSTESCL');
    });

    test('rouvrir les fiches Baguidi (archivage) rend la matrice engendrée, case pour case', () {
      final m = livre(modules: [for (final f in jeuLivre) f['id'] == 'MOD01' || f['id'] == 'MOD02' ? f : {...f, 'statut': 'archive'}]);
      for (final role in roles) {
        for (final e in manifeste.tousLesEcrans.where((e) => !e.hub)) {
          expect(d(m, role, e.id), d(base, role, e.id), reason: '$role / ${e.id}');
        }
      }
    });
  });
}
