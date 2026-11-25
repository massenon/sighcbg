// Les neuf fiches d'aide RÉDIGÉES (Direction, 24/11/2026) : contenu fidèle à l'interface, TOUTES livrées VALIDÉES par la Direction (25/11/2026 ; la check-liste du bloc par la décision du
// 25/11/2026, suite : « aucune fiche proposée à valider »), migration non destructive d'un poste déjà chargé, citées par l'assistant seulement une fois validées, validation en masse.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import '../tool/src/assistant_mesure.dart';

Map<String, Object?> _json(String chemin) => (jsonDecode(File(chemin).readAsStringSync()) as Map).cast<String, Object?>();

final auj = DateTime(2026, 11, 24, 9, 0);

void main() {
  final rbac = _json('../rbac/data/rbac.json');
  final manifeste = Manifeste.depuisJson(_json('../referentiels/data/manifeste.json'));
  final magasin = _json('test/vecteurs/assistant_magasin_agents.json');
  final roles = [for (final r in rbac['roles'] as List) '${(r as Map)['id']}'];
  final ecrans = [for (final e in manifeste.tousLesEcrans) e.id];
  final gestes = gestesOrigine();
  final validateur = gesteReserve(gesteFichesAideValider)!.rolesDefaut.first;
  final professionnel = gesteReserve(gesteValiderRefBloc)!.rolesDefaut.first;
  final questions = [for (final q in (_json('test/vecteurs/assistant_questions_agents.json')['questions'] as List)) (q as Map).cast<String, Object?>()];
  Map<String, Object?> question(int n) => questions.firstWhere((q) => q['n'] == n);
  // Ce que le poste charge (les neuf fiches validées par la Direction) ; `charge` : les mêmes fiches telles qu'un poste chargé AVANT le 25/11/2026 les porte (toutes proposées).
  final livrees = fichesAideRedigeesACharger(existantes: const []);
  Map<String, Object?> enProposee(Map<String, Object?> f) => {
        for (final e in f.entries)
          if (!ficheAideChampsValidation.contains(e.key)) e.key: e.value,
        'statut': ficheAideProposee,
      };
  final charge = [for (final f in livrees) enProposee(f)];
  final assistant = AssistantAst();

  ReponseAst pose(int n, List<Map<String, Object?>> fiches) {
    final role = '${question(n)['role']}';
    final base = contexteMesure(magasin, rbac, manifeste, role);
    final cx = ContexteAst(
        role: role,
        lire: (nom) => nom == colFichesAide ? fiches : base.lire(nom),
        peutVoirEcran: base.peutVoirEcran,
        sensibles: base.sensibles,
        maintenant: base.maintenant,
        session: base.session,
        libelleEcran: base.libelleEcran,
        matrice: base.matrice);
    return assistant.repondre('${question(n)['question']}', cx);
  }

  Map<String, Object?> validee(Map<String, Object?> f) => {
        ...f,
        'statut': ficheAideValidee,
        'validateurId': 'U-VALIDEUR',
        'validePar': 'Valideur Fictif',
        'valideLe': '2026-11-24',
        if (f['domainePro'] != null) ...{'professionnel': 'Dr Fictif', 'professionnelLe': '2026-11-23'},
      };

  group('le contenu des neuf fiches', () {
    test('une fiche par question attendue, du type et du domaine attendus, titre propre', () {
      expect(fichesAideRedigees.length, fichesAideAttendues.length);
      for (final a in fichesAideAttendues) {
        final r = ficheAideRedigeePour(a.numero);
        expect(r, isNotNull, reason: 'Q${a.numero}');
        expect(r!.type, a.type, reason: 'Q${a.numero}');
        expect(r.domainePro, a.domainePro, reason: 'Q${a.numero}');
      }
    });
    test('chaque fiche passe le contrôle de contenu : écrans au manifeste, mots-clés, étapes ou définition', () {
      for (final r in fichesAideRedigees) {
        final contenu = contenuFicheAide(r.saisie);
        // Les écrans ajoutés à la navigation par le poste (ex. la programmation du bloc) ne sont pas au manifeste de base : le test du poste les contrôle sur le manifeste adapté.
        final contenuDeBase = {...contenu, 'ecrans': [for (final e in r.ecrans) if (ecrans.contains(e)) e]};
        expect(controlerContenuFicheAide(contenuDeBase, rolesConnus: roles, ecransConnus: ecrans), isNull, reason: 'Q${r.numero}');
        expect((contenu['ecrans'] as List), isNotEmpty, reason: 'Q${r.numero} : le lien « Ouvrir l’écran »');
      }
    });
    test('les étapes citent le chemin réel : ruban, module et écran, tous lus du manifeste', () {
      for (final r in fichesAideRedigees.where((f) => f.type == ficheAideTypeAide)) {
        for (final id in r.ecrans.where(ecrans.contains)) {
          final e = manifeste.tousLesEcrans.firstWhere((x) => x.id == id);
          expect(r.etapes.join(' '), contains(e.label), reason: 'Q${r.numero} : l’écran « ${e.label} » est nommé');
        }
      }
      final avoir = ficheAideRedigeePour(99)!;
      expect(avoir.definition, contains(manifeste.tousLesEcrans.firstWhere((x) => x.id == 'm8-facture-avoir').label));
      expect(avoir.definition, contains('annule ou réduit une facture déjà émise'));
      expect(avoir.definition, contains('n’efface jamais'));
    });
    test('chaque aide dit ce qu’il ne faut jamais faire et le droit nécessaire ; rien n’est supprimé', () {
      for (final r in fichesAideRedigees.where((f) => f.type == ficheAideTypeAide)) {
        expect(r.etapes.any((e) => e.startsWith('À ne jamais faire')), isTrue, reason: 'Q${r.numero}');
        expect(r.etapes.any((e) => e.startsWith('Droit nécessaire')), isTrue, reason: 'Q${r.numero}');
        final t = r.etapes.join(' ').toLowerCase();
        expect(t.contains('supprim') || t.contains('effac'), isTrue, reason: 'Q${r.numero} : on ne supprime pas');
      }
    });
    test('aucun identifiant de rôle écrit, aucune mention de règle, de source interne ou de décision datée dans le texte', () {
      final interdit = [RegExp(r'RG-\d'), RegExp('SAGE'), RegExp(r'décision de la Direction', caseSensitive: false), RegExp(r'\d{2}/\d{2}/\d{4}')];
      for (final r in fichesAideRedigees) {
        // Les libellés d'écran entre guillemets français sont ceux de l'interface (ex. « Signature de l’infirmier traitant ») : ils ne sont pas des noms de rôle écrits en dur.
        final texte = [r.titre, ...r.motsCles, ...r.etapes, r.definition ?? ''].join('\n').replaceAll(RegExp('«[^»]*»'), '');
        for (final re in interdit) {
          expect(re.hasMatch(texte), isFalse, reason: 'Q${r.numero} : ${re.pattern}');
        }
        for (final id in roles.where((x) => x.length > 3)) {
          expect(RegExp('(^|[^a-zà-ÿ_])${RegExp.escape(id)}([^a-zà-ÿ_]|\$)').hasMatch(texte), isFalse, reason: 'Q${r.numero} : le rôle « $id » ne s’écrit pas en dur');
        }
      }
    });
  });

  group('le chargement : les neuf validées par la Direction le 25/11/2026, la check-liste du bloc comprise', () {
    test('neuf fiches chargées, auteur = mention (aucun compte) ; les neuf validées « Direction, 25/11/2026 », citables ; AUCUNE proposée', () {
      expect(livrees.length, 9);
      expect(fichesAideValideesParLaDirection, [4, 29, 58, 64, 68, 80, 84, 94, 99]);
      expect([for (final f in livrees) if (f['statut'] == ficheAideProposee) f['id']], isEmpty, reason: 'aucune fiche livrée proposée à valider');
      for (final f in livrees) {
        expect(f['auteurId'], ficheAideRedigeeAuteurId);
        final q = f['questionAttendue'] as int;
        expect(f['statut'], ficheAideValidee, reason: 'Q$q');
        expect(f['validePar'], 'Direction', reason: 'Q$q');
        expect(f['valideLe'], '2026-11-25', reason: 'Q$q');
        expect(f['validateurId'], ficheAideValidationLivreeId, reason: 'Q$q');
        expect(f['validateurId'], isNot(f['auteurId']), reason: 'Q$q : l’auteur ne valide pas');
        expect(ficheAideCitable(f), isTrue, reason: 'Q$q');
        // Le nom d'un professionnel ne se livre jamais (il serait inventé) : la Q94 garde son domaine, à titre d'information.
        expect(f.containsKey('professionnel') || f.containsKey('professionnelLe'), isFalse, reason: 'Q$q');
        expect(ficheAideRelectureProAConfirmer(f), q == 94, reason: 'Q$q : « relue par le professionnel nommé : à confirmer »');
      }
      expect(livrees.firstWhere((f) => f['questionAttendue'] == 94)['domainePro'], 'bloc');
      for (final a in fichesAideAttendues) {
        expect(statutFicheAttendue(a, livrees), attendueValidee, reason: 'Q${a.numero}');
      }
    });
    test('idempotent : rejoué sur un poste chargé il ne rend rien ; une fiche archivée ne revient pas', () {
      expect(fichesAideRedigeesACharger(existantes: livrees), isEmpty);
      expect(fichesAideRedigeesACharger(existantes: charge), isEmpty);
      final archivee = [for (final f in charge) f['questionAttendue'] == 4 ? {...f, 'statut': ficheAideArchivee} : f];
      expect(fichesAideRedigeesACharger(existantes: archivee), isEmpty);
      final sansQ4 = [for (final f in charge) if (f['questionAttendue'] != 4) f];
      expect(fichesAideRedigeesACharger(existantes: sansQ4).map((f) => f['questionAttendue']), [4]);
    });
  });

  group('la migration d’un poste déjà chargé (fiches proposées)', () {
    test('les neuf passent à « validée », Q94 comprise (même mécanisme) ; rejouée, elle ne rend rien', () {
      final patchs = fichesAideRedigeesAValider(existantes: charge);
      expect(patchs.keys.toList(), [for (final n in fichesAideValideesParLaDirection) 'FAI-Q$n']);
      expect(patchs.containsKey('FAI-Q94'), isTrue, reason: 'un poste déjà chargé voit la Q94 passer à « validée »');
      final apres = [for (final f in charge) {...f, ...?patchs['${f['id']}']}];
      for (final f in apres) {
        final l = livrees.firstWhere((x) => x['id'] == f['id']);
        expect(f, l, reason: '${f['id']} : même état qu’un poste neuf');
      }
      expect(fichesAideRedigeesAValider(existantes: apres), isEmpty);
      expect(fichesAideRedigeesAValider(existantes: livrees), isEmpty);
    });
    test('une fiche archivée, modifiée, au texte changé ou révisée par la Direction n’est jamais touchée', () {
      Map<String, Map<String, Object?>> migrer(Map<String, Object?> Function(Map<String, Object?>) q4) =>
          fichesAideRedigeesAValider(existantes: [for (final f in charge) f['id'] == 'FAI-Q4' ? q4(f) : f]);
      expect(migrer((f) => {...f, 'statut': ficheAideArchivee}).containsKey('FAI-Q4'), isFalse);
      expect(migrer((f) => {...f, 'modifieLe': '2026-11-24T10:00:00Z'}).containsKey('FAI-Q4'), isFalse);
      expect(migrer((f) => {...f, 'titre': 'Autre titre'}).containsKey('FAI-Q4'), isFalse);
      expect(migrer((f) => {...f, 'remplace': 'FAI-AUTRE'}).containsKey('FAI-Q4'), isFalse);
      expect(migrer((f) => {...f, 'auteurId': 'U-AUTEUR'}).containsKey('FAI-Q4'), isFalse);
      expect(migrer((f) => validee(f)).containsKey('FAI-Q4'), isFalse, reason: 'déjà validée par quelqu’un d’autre');
      expect(migrer((f) => f).length, 9);
    });
  });

  group('la règle d’écriture entre postes : la validation livrée passe, une validation forgée non', () {
    test('création livrée validée et passage proposée → validée livrée : acceptés par la mère', () {
      for (final f in livrees.where((x) => x['statut'] == ficheAideValidee)) {
        expect(refusEcritureFicheAide('creer', f), isNull, reason: '${f['id']}');
        expect(refusEcritureFicheAide('modifier', {...ficheAideValidationLivree}, actuelle: enProposee(f)), isNull, reason: '${f['id']}');
      }
    });
    test('la Q94 (domaine professionnel « bloc ») : la validation livrée passe à la mère ; un nom de professionnel joint ne passe pas', () {
      final bloc = livrees.firstWhere((x) => x['id'] == 'FAI-Q94');
      expect(refusEcritureFicheAide('creer', bloc), isNull);
      expect(refusEcritureFicheAide('modifier', {...ficheAideValidationLivree}, actuelle: enProposee(bloc)), isNull);
      expect(refusEcritureFicheAide('creer', {...bloc, 'professionnel': 'Dr Fictif', 'professionnelLe': '2026-11-25'})!.code, 'validation_reservee_mere');
    });
    test('autre validateur, autre date, texte changé, question hors liste ou auteur réel : refus `validation_reservee_mere`', () {
      final q4 = livrees.firstWhere((x) => x['id'] == 'FAI-Q4');
      final bloc = enProposee(livrees.firstWhere((x) => x['id'] == 'FAI-Q94'));
      expect(refusEcritureFicheAide('creer', {...q4, 'validateurId': 'U-X'})!.code, 'validation_reservee_mere');
      expect(refusEcritureFicheAide('creer', {...q4, 'valideLe': '2026-11-26'})!.code, 'validation_reservee_mere');
      expect(refusEcritureFicheAide('creer', {...q4, 'auteurId': 'U-AUTEUR'})!.code, 'validation_reservee_mere');
      expect(refusEcritureFicheAide('modifier', {...ficheAideValidationLivree, 'titre': 'Autre'}, actuelle: enProposee(q4))!.code, 'validation_reservee_mere');
      expect(refusEcritureFicheAide('creer', {...bloc, ...ficheAideValidationLivree, 'questionAttendue': 5})!.code, 'validation_reservee_mere');
    });
  });

  group('l’assistant ne cite que la fiche validée', () {
    test('sans validation : « pas de fiche validée », avec le compte des fiches en attente, pour les neuf questions', () {
      for (final a in fichesAideAttendues) {
        final r = pose(a.numero, charge);
        expect(r.code, 'PAS_DE_FICHE', reason: 'Q${a.numero}');
        expect(r.lignes.join(' '), contains('1 fiche(s) correspondante(s)'), reason: 'Q${a.numero} : elle existe mais n’est pas validée');
      }
    });
    test('validée avec son validateur nommé et sa date : citée, avec l’écran à ouvrir, pour les neuf questions', () {
      for (final a in fichesAideAttendues) {
        final r = pose(a.numero, [for (final f in charge) validee(f)]);
        expect(r.statut, 'reponse', reason: 'Q${a.numero} : ${r.code}');
        final texte = r.lignes.join(' | ');
        expect(texte, contains('Fiche validée par Valideur Fictif le 24/11/2026'), reason: 'Q${a.numero}');
        expect(texte, contains('Écran(s) :'), reason: 'Q${a.numero}');
        expect(r.titre, ficheAideRedigeePour(a.numero)!.titre, reason: 'Q${a.numero}');
      }
    });
    test('telles que livrées : les neuf fiches validées par la Direction sont citées (« Fiche validée par Direction le 25/11/2026 »), Q94 comprise', () {
      for (final a in fichesAideAttendues) {
        final r = pose(a.numero, livrees);
        expect(r.statut, 'reponse', reason: 'Q${a.numero} : ${r.code}');
        final texte = r.lignes.join(' | ');
        expect(texte, contains('Fiche validée par Direction le 25/11/2026'), reason: 'Q${a.numero}');
        expect(r.titre, ficheAideRedigeePour(a.numero)!.titre, reason: 'Q${a.numero}');
      }
    });
    test('une seule validée sur les neuf : seule sa question est servie', () {
      final une = [for (final f in charge) f['questionAttendue'] == 99 ? validee(f) : f];
      expect(pose(99, une).statut, 'reponse');
      expect(pose(4, une).code, 'PAS_DE_FICHE');
    });
    test('la check-liste du bloc validée par un AUTRE que la validation livrée, sans le nom du professionnel, n’est pas citée', () {
      final sansPro = [for (final f in charge) f['questionAttendue'] == 94 ? {...validee(f), 'professionnel': null, 'professionnelLe': null} : f];
      expect(pose(94, sansPro).code, 'PAS_DE_FICHE');
    });
  });

  group('la validation en masse', () {
    DroitsGestes tous(String role) => DroitsGestes(fiches: [
          {'id': 'RBAC-T', 'role': role, 'statut': 'actif', 'droitsGestes': {gesteFichesAideValider: true}}
        ]);
    VerdictFicheAide masse(Map<String, Object?> f, {String role = '', String id = 'U-VALIDEUR', DroitsGestes? g}) => validerFicheAideEnMasse(
        fiche: f, role: role.isEmpty ? validateur : role, validateurId: id, validateurNom: 'Valideur Fictif', maintenant: auj, gestes: g ?? gestes, rolesConnus: roles);

    test('le détenteur du geste : huit fiches validées, la check-liste du bloc refusée nommément', () {
      expect(gestes.peut(validateur, gesteValiderRefBloc), isFalse, reason: 'prérequis : celui qui valide d’origine n’est pas le professionnel du bloc');
      final validables = [for (final f in charge) if (ficheAideValidableEnMasse(f, role: validateur, gestes: gestes)) f];
      expect(validables.length, 8);
      var ok = 0;
      final refus = <int, String>{};
      for (final f in charge) {
        final v = masse(f);
        if (v.accepte) {
          ok++;
          expect(v.fiche!['validePar'], 'Valideur Fictif');
          expect(v.fiche!['valideLe'], '2026-11-24');
          expect(ficheAideCitable({...f, ...v.fiche!}), isTrue);
        } else {
          refus[f['questionAttendue'] as int] = v.refus!.code;
        }
      }
      expect(ok, 8);
      expect(refus, {94: codeProfessionnelNommeRequis});
    });
    test('le professionnel nommé valide aussi la fiche du bloc : son nom et la date du jour y sont portés', () {
      final g = DroitsGestes(fiches: [
        {'id': 'RBAC-P', 'role': professionnel, 'statut': 'actif', 'droitsGestes': {gesteFichesAideValider: true}}
      ]);
      final bloc = charge.firstWhere((f) => f['questionAttendue'] == 94);
      expect(ficheAideValidableEnMasse(bloc, role: professionnel, gestes: g), isTrue);
      final v = masse(bloc, role: professionnel, g: g);
      expect(v.accepte, isTrue, reason: '${v.refus}');
      expect(v.fiche!['professionnel'], 'Valideur Fictif');
      expect(v.fiche!['professionnelLe'], '2026-11-24');
      expect(ficheAideCitable({...bloc, ...v.fiche!}), isTrue);
    });
    test('sans le geste de validation : refus nommé pour chaque fiche, rien n’est validé', () {
      final sans = roles.firstWhere((r) => !gestes.peut(r, gesteFichesAideValider) && !gestes.peut(r, gesteValiderRefBloc));
      for (final f in charge) {
        expect(ficheAideValidableEnMasse(f, role: sans, gestes: gestes), isFalse);
        expect(masse(f, role: sans).refus!.code, 'GESTE_RESERVE');
      }
    });
    test('l’auteur ne valide pas sa fiche, même en masse ; une fiche déjà validée est idempotente (refus DEJA_VALIDEE)', () {
      final f = charge.first;
      expect(masse({...f, 'auteurId': 'U-VALIDEUR'}).refus!.code, 'AUTEUR_NE_VALIDE_PAS');
      expect(masse(validee(f)).refus!.code, 'DEJA_VALIDEE');
      expect(ficheAideValidableEnMasse(validee(f), role: validateur, gestes: gestes), isFalse);
    });
    test('un poste rattaché n’écrit pas la validation : elle est déposée à la mère', () {
      expect(validerFicheAideEnMasse(fiche: charge.first, role: validateur, validateurId: 'U-V', validateurNom: 'V', maintenant: auj, gestes: gestes, rolesConnus: roles, estFileul: true).refus!.code, 'REGLE_SUR_LA_MERE');
    });
    test('la clinique accorde le geste : la fiche devient validable en masse', () {
      final sans = roles.firstWhere((r) => !gestes.peut(r, gesteFichesAideValider) && !gestes.peut(r, gesteValiderRefBloc));
      expect(ficheAideValidableEnMasse(charge.first, role: sans, gestes: tous(sans)), isTrue);
    });
  });
}
