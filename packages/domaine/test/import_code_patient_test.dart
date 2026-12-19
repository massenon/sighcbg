// Point F (décision de l'utilisateur du 09/12/2026, RG-01) : la colonne facultative « Code patient », PREMIÈRE colonne du modèle d'import des patients.
// Vecteurs `import_code_patient.json` (forme, sigle, année, unicité rang+année ; attribution de la série) puis le jeu rejoué sur un magasin en mémoire.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';
import 'import_test.dart' show MagasinMemoire;

void main() {
  final V = lireVecteurs('import_code_patient');
  final jour = '${V['jour']}';
  // Le sigle de la clinique de CETTE installation : les vecteurs l'écrivent « {S} ».
  String s(Object? x) => '$x'.replaceAll('{S}', IdentiteClinique.sigle).replaceAll('{s}', IdentiteClinique.sigle.toLowerCase());

  group('vecteurs : refus nommés', () {
    for (final c in liste(V['refus'])) {
      test('${c['cas']}', () {
        final existants = {for (final e in (c['existants'] as List? ?? const [])) cleCodePatient(s(e))!: s(e)};
        final vus = {for (final e in ((c['vus'] as Map?) ?? const {}).entries) cleCodePatient(s(e.key))!: (e.value as num).toInt()};
        final r = importRefusCodePatient(s(c['code']), existants: existants, dejaVus: vus, jour: jour);
        expect(r?.code, c['attendu']);
        if (r != null) {
          expect(r.motif, isNotEmpty);
          expect(r.geste, isNotEmpty);
        }
      });
    }
  });

  group('vecteurs : attribution', () {
    for (final c in liste(V['attribution'])) {
      test('${c['cas']}', () {
        final lignes = (c['lignes'] as List).cast<List>();
        final obtenus = importCodesAttribues(
          [for (final l in lignes) l[0] == null ? null : s(l[0])],
          [for (final l in lignes) (l[1] as num).toInt()],
          [for (final e in c['existants'] as List) s(e)],
        );
        expect(obtenus, [for (final e in c['attendu'] as List) s(e)]);
      });
    }
  });

  group('jeu « patients » : la colonne « Code patient »', () {
    setUpAll(() => ServicesClinique.brancher(() => const [], () => const []));
    tearDownAll(ServicesClinique.debrancher);
    final sigle = IdentiteClinique.sigle;
    MagasinMemoire port() => MagasinMemoire({
          'patients': [
            {'id': 'PAT1', 'code': '$sigle/007/26', 'nom': 'PREMIER', 'prenom': 'Dossier', 'dateNaissance': '1990-01-01', 'statut': 'actif'},
            {'id': 'PAT2', 'code': '$sigle/002/26', 'nom': 'SECOND', 'prenom': 'Dossier', 'dateNaissance': '1991-01-01', 'statut': 'archive'},
          ],
          'assureurs': <Object?>[],
        }, jourFixe: '2026-11-01');
    List<List<Object?>> fichier(List<List<Object?>> lignes) => [
          [for (final c in jeuPatients.colonnes) c.label],
          for (final l in lignes) [l[0], l[1], 'Exemple', 'F', '1990-05-05', for (var i = 5; i < jeuPatients.colonnes.length; i++) ''],
        ];

    test('la colonne est la PREMIÈRE du modèle, facultative, et le modèle téléchargé la porte avec son instruction', () {
      final c = jeuPatients.colonnes.first;
      expect(c.label, 'Code patient');
      expect(c.obligatoire, isFalse);
      final m = modeleImport(jeuPatients, port());
      expect(m.donnees.first.first, 'Code patient');
      expect(m.instructions.any((l) => l.join(' ').contains('Code patient')), isTrue);
    });

    test('un code fourni est GARDÉ tel quel ; les cases vides reprennent APRÈS le plus grand rang importé de l’année', () {
      final p = port();
      final a = analyserLignes(jeuPatients, fichier([
        ['', 'UN'],
        ['$sigle/040/26', 'DEUX'],
        ['', 'TROIS'],
      ]), 'p.xlsx', p);
      expect(a.accepte, isTrue, reason: a.problemes.map((x) => '${x.code} ${x.motif}').join('\n'));
      expect(appliquer(jeuPatients, a, p).ok, isTrue);
      String code(String nom) => '${p.toutes('patients').firstWhere((x) => x['nom'] == nom)['code']}';
      expect(code('DEUX'), '$sigle/040/26');
      expect(code('UN'), '$sigle/041/26');
      expect(code('TROIS'), '$sigle/042/26');
    });

    test('refus nommés : forme invalide, code déjà attribué (archivé compris), doublon dans le fichier', () {
      final a = analyserLignes(jeuPatients, fichier([
        ['$sigle 12/26', 'FORME'],
        ['$sigle/2/26', 'PRIS'],
        ['$sigle/050/26', 'A'],
        ['$sigle/50/26', 'B'],
      ]), 'p.xlsx', port());
      expect(a.accepte, isFalse);
      final refus = {for (final x in a.problemes.where((x) => x.estRefus)) x.n: x};
      expect(refus[2]!.code, 'CODE_PATIENT_FORME');
      expect(refus[3]!.code, 'CODE_PATIENT_DEJA_ATTRIBUE');
      expect(refus.containsKey(4), isFalse);
      expect(refus[5]!.code, 'CODE_PATIENT_DOUBLON_FICHIER');
      for (final x in refus.values) {
        expect(x.colonne, 'Code patient');
        expect(x.motif, isNotEmpty);
        expect(x.geste, isNotEmpty);
      }
    });

    test('un fichier d’avant, sans la colonne, s’importe encore (avertissement nommé) et reçoit des codes générés', () {
      final p = port();
      final f = fichier([
        ['', 'ANCIEN'],
      ]);
      final sans = [for (final l in f) l.sublist(1)];
      final a = analyserLignes(jeuPatients, sans, 'p.xlsx', p);
      expect(a.accepte, isTrue);
      expect(a.globaux.where((x) => x.code == 'COLONNE_ABSENTE').map((x) => x.colonne), contains('Code patient'));
      expect(appliquer(jeuPatients, a, p).ok, isTrue);
      expect(p.toutes('patients').firstWhere((x) => x['nom'] == 'ANCIEN')['code'], '$sigle/008/26');
    });
  });
}
