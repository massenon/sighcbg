// I (Direction, 09/12/2026) : l'ADMINISTRATEUR valide aussi toute mention « à valider par X » / « à contresigner par X », en plus du professionnel nommé.
// Vecteurs : test/vecteurs/validation_mentions_0912.json (« @administrateur » = le rôle administrateur du domaine, jamais écrit en dur ici).
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

String _role(Object? r) => r == '@administrateur' ? posteAdministrateur : '$r';

void main() {
  final v = lireVecteurs('validation_mentions_0912');

  group('les professionnels nommés par une mention', () {
    for (final c in liste(v['professionnels'])) {
      test('« ${c['mention']} »', () => expect(professionnelsNommes('${c['mention']}'), c['attendu']));
    }
    for (final c in liste(v['contresigner'])) {
      test('contresignature : « ${c['mention']} »', () => expect(mentionAContresigner('${c['mention']}'), c['attendu']));
    }
  });

  group('qui valide : l’administrateur et le professionnel nommé, jamais un poste rattaché', () {
    for (final c in liste(v['refus'])) {
      test('${c['nom']}', () {
        final r = refusValidationMention(
            posteRattache: c['rattache'] == true, role: _role(c['role']), libelleRole: '${c['libelleRole']}', professionnels: (c['professionnels'] as List).cast<String>());
        expect(r?.code, c['attendu']);
        if (r != null) {
          expect(r.motif, isNotEmpty);
          expect(r.geste, isNotEmpty);
        }
      });
    }
  });

  // ADAPTÉ (décision du 09/12, K4) : la mention dit le NOM, le RÔLE et la date (« Validé par <nom> (<rôle>) le JJ/MM/AAAA ») ; elle disait le rôle seul (point I).
  group('K4 : la mention validée dit le nom, le rôle et la date', () {
    for (final c in liste(v['mention'])) {
      test('${c['attendu']}', () {
        final val = {...(c['validation'] as Map).cast<String, Object?>()};
        if (val['valideRole'] != null) val['valideRole'] = _role(val['valideRole']);
        final m = mentionValidation(val);
        expect(m, '${c['attendu']}'.replaceAll('@administrateur', posteAdministrateur));
      });
    }
    test('la mention n’entre dans aucune notification (VD-17, J4) : une notification qui la porterait est refusée', () {
      final m = mentionValidation({'validePar': 'Agent d’essai A', 'valideRoleLibelle': 'Administrateur système', 'valideLe': '2026-12-09'});
      expect(notifRefusNominative({'libelle': '1 valeur validée', 'detail': m}, ['Agent d’essai A'])?.code, 'NOTIFICATION_NOMINATIVE');
      expect(notifRefusNominative({'libelle': '1 valeur validée'}, ['Agent d’essai A']), isNull);
    });
  });

  group('statut d’un paramètre adopté « à contresigner »', () {
    test('adopté sans validation : « Validé » ET à contresigner ; une validation (archivable) le sort du compteur', () {
      final d = definitionDeParametre(cleMatSalleControleRetardMinutes)!;
      final s0 = statutParametre(d.cle, const [], const [], '2026-12-09', definition: d);
      expect(s0.valide, isTrue);
      expect(s0.aContresigner, isTrue);
      expect(s0.validePar, isNull);
      final f = ficheValidationParametre(
          cle: d.cle, versionId: s0.versionId, validations: const [], par: 'Agent d’essai A', role: posteAdministrateur, roleLibelle: 'Administrateur système', motif: 'Contresigné pour la sage-femme absente', le: '2026-12-09T10:00:00Z');
      expect(f.fiche!['motif'], isNotEmpty);
      final s1 = statutParametre(d.cle, const [], [f.fiche!], '2026-12-09', definition: d);
      expect(s1.aContresigner, isFalse);
      expect(s1.validePar, isNotNull);
      // ADAPTÉ (décision du 09/12, K4) : le nom, le rôle et la date.
      expect(s1.motif, 'Validé par Agent d’essai A (Administrateur système) le 09/12/2026.');
      // RG-14 : la validation se retire en l'archivant ; la valeur redevient « à contresigner ».
      final s2 = statutParametre(d.cle, const [], [{...f.fiche!, 'statut': 'archive'}], '2026-12-09', definition: d);
      expect(s2.aContresigner, isTrue);
    });
  });

  group('J3 (Direction, 09/12/2026) : l’ouverture à l’administrateur s’étend partout', () {
    test('familles du centre des validations : l’administrateur valide toute famille, sauf sur un poste rattaché', () {
      for (final f in valFamilles) {
        expect(valPeutValider(f.id, posteAdministrateur), isTrue, reason: f.id);
      }
      expect(valPeutValider('pathologies', 'reception'), isFalse, reason: 'les autres rôles gardent la règle de la famille');
      final r = valValiderReferentiel('pathologies', 'X',
          role: posteAdministrateur, acteur: 'Agent d’essai A', maintenant: DateTime.utc(2026, 12, 9), lire: (_) => const [], libelles: const {}, fileul: true);
      expect(r.refus?.code, valCodeFileul, reason: 'poste rattaché : refusé');
    });
    test('identité légale (configuration fiscale) : l’administrateur valide même si sa fiche de rôle lui retirait le geste ; le fileul est refusé', () {
      final retire = DroitsGestes(fiches: [
        {'id': 'R1', 'role': posteAdministrateur, 'statut': 'actif', 'droitsGestes': {gesteFiscalValiderConfiguration: false}}
      ]);
      expect(cfbControleValidation(role: posteAdministrateur, gestes: retire), isNull);
      expect(cfbControleValidation(role: posteAdministrateur, fileul: true), isNotNull);
      expect(cfbControleValidation(role: 'reception')?.code, 'VALIDATION_RESERVEE');
    });
    // ADAPTÉ (décision du 09/12, K4) : « Validé par <nom> (<rôle>) le JJ/MM/AAAA ».
    test('K4 : la mention d’une validation dit le nom, le rôle et la date', () {
      expect(mentionValidation({'valideRole': posteAdministrateur, 'valideRoleLibelle': 'Administrateur système', 'valideLe': '2026-12-09T10:00:00Z', 'validePar': 'Agent d’essai A'}),
          'Validé par Agent d’essai A (Administrateur système) le 09/12/2026.');
    });
  });
}
