// Écarts relevés par les manuels, corrigés le 09/12/2026 : suites des décisions du tri et des urgences, appel en caisse, suites de la sous-traitance.
// Vecteurs : `test/vecteurs/ecarts_suites_0912.json`.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

Map<String, Object?> _m(Object? v) => (v as Map).cast<String, Object?>();

void main() {
  final v = lireVecteurs('ecarts_suites_0912');

  group('tri : « Orienter » vers la file crée le ticket', () {
    for (final c in liste(v['prioritesFile'])) {
      test('priorité ${c['tri']}', () => expect(accPrioriteFileDuTri('${c['tri']}'), c['file']));
    }
    for (final c in liste(v['ticketsTri'])) {
      test('${c['cas']}', () {
        final r = accRefusTicketDepuisTri(_m(c['tri']),
            orientation: '${c['orientation']}',
            poste: '${c['poste']}',
            postes: [for (final p in agPostes) p.$1],
            patientCode: '${c['patientCode']}',
            tickets: liste(c['tickets']));
        expect(r?.code, c['refus']);
        if (r != null) expect([r.motif, r.geste].every((x) => x.isNotEmpty), isTrue);
      });
    }
    test('le ticket : numéro d’appel du poste, priorité de la file, relié au tri', () {
      final c = _m(v['ticketDepuisTri']);
      final t = accTicketDepuisTri(_m(c['tri']),
          poste: 'consultation', patientCode: 'CBG/001/26', patients: liste(c['patients']), tous: liste(c['tous']), maintenant: DateTime.parse('${c['maintenant']}'));
      memes(t, c['attendu'], 'ticket', sousEnsemble: true);
    });
  });

  group('urgences : « Hospitalisation » crée l’admission', () {
    for (final c in liste(v['admissions'])) {
      test('${c['cas']}', () {
        final r = urgRefusAdmission(_m(c['passage']), decision: '${c['decision']}', lit: '${c['lit']}', litsOccupes: {for (final x in c['occupes'] as List) '$x'});
        expect(r?.code, c['refus']);
      });
    }
    for (final c in liste(v['valeursAdmission'])) {
      test('valeurs : ${c['cas']}', () {
        final a = urgValeursAdmission(_m(c['passage']), lit: '${c['lit']}', service: '${c['service']}', medecin: '${c['medecin']}', jour: '${c['jour']}');
        memes(a, c['attendu'], 'admission', sousEnsemble: true);
        for (final k in (c['absents'] as List? ?? const [])) {
          expect(a.containsKey(k), isFalse, reason: '$k');
        }
      });
    }
    for (final c in liste(v['attributionLit'])) {
      test('attribuer un lit : ${c['cas']}', () => expect(hosPatchAttributionLit(_m(c['admission']), lit: '${c['lit']}', jour: '2026-12-10'), c['attendu']));
    }
  });

  group('urgences : « Transfert » crée le courrier', () {
    for (final c in liste(v['courriers'])) {
      test('${c['cas']}', () {
        final p = _m(c['passage']);
        expect(urgRefusCourrierTransfert(p)?.code, c['refus']);
        if (c['rubriques'] != null) {
          final r = {for (final (l, x) in urgRubriquesCourrierTransfert(p, libellePriorite: (s) => s)) l: x};
          _m(c['rubriques']).forEach((k, x) => expect(r[k], x, reason: k));
          expect(urgSoinsCourrierTransfert(p), c['soins']);
        }
      });
    }
  });

  group('caisse : appeler le patient de la file d’encaissement', () {
    for (final c in liste(v['appelsCaisse'])) {
      test('${c['cas']}', () {
        AppelEncaissement? a;
        RefusAg? refus;
        try {
          a = caiAppelEncaissement(
              patientCode: '${c['patientCode']}',
              reference: 'FAC-1',
              urgent: c['urgent'] == true,
              postes: [for (final x in c['postes'] as List) '$x'],
              tickets: liste(c['tickets']),
              patients: const [],
              agent: 'Caissier ESSAI',
              maintenant: DateTime(2026, 12, 9, 10));
        } on RefusAg catch (e) {
          refus = e;
        }
        expect(refus?.code, c['refus']);
        if (refus != null) return;
        expect(a!.appel['etat'], 'servi');
        expect(a.ticketId, c['ticketId']);
        if (c['nouveau'] != null) memes(a.nouveau, c['nouveau'], 'nouveau', sousEnsemble: true);
      });
    }
  });

  group('sous-traitance : PDF joint, visa qui recopie, écriture du rapprochement', () {
    for (final c in liste(v['joindre'])) {
      test('joindre : ${c['cas']}', () => expect(stRefusJoindre(_m(c['bordereau']))?.code, c['refus']));
    }
    for (final c in liste(v['viserSansPiece'])) {
      test('viser : ${c['cas']}', () => expect(stRefusViserSansPiece(_m(c['bordereau']))?.code, c['refus']));
    }
    test('le visa recopie le résultat reçu dans la saisie, jamais sur un résultat déjà saisi', () {
      final c = _m(v['recopies']);
      final r = {for (final x in stRecopiesAuVisa(_m(c['bordereau']), liste(c['demandes']), visePar: 'Bio ESSAI', viseLe: '2026-12-09')) x.demandeId: x};
      for (final a in liste(c['attendu'])) {
        final x = r['${a['demandeId']}']!;
        expect(x.patch != null, a['recopie'], reason: '${a['demandeId']}');
        if (x.patch == null) {
          expect(x.ecartee, isNotEmpty);
        } else {
          expect(x.patch!['resultat'], a['resultat']);
          expect(x.patch!['etatAnalyse'], a['etatAnalyse']);
          expect('${x.patch!['commentaireGeneral']}', contains('Bio ESSAI'));
        }
      }
    });
    for (final c in liste(v['comptes'])) {
      test('comptes : ${c['cas']}', () {
        final r = stRefusComptes(compteCharge: '${c['charge']}', compteFournisseur: '${c['fournisseur']}');
        expect(r?.code, c['refus']);
        for (final n in (c['nomme'] as List? ?? const [])) {
          expect(r!.motif, contains('$n'));
        }
      });
    }
    test('l’écriture du rapprochement : achats, brouillon, équilibrée', () {
      final c = _m(v['ecriture']);
      final l = stEcritureFacture(_m(c['bordereau']),
          reference: '${c['reference']}', montant: c['montant'] as num, jour: '${c['jour']}', numero: '${c['numero']}', compteCharge: '${c['charge']}', compteFournisseur: '${c['fournisseur']}');
      final a = liste(c['attendu']);
      expect(l.length, a.length);
      for (var i = 0; i < a.length; i++) {
        memes(l[i], a[i], 'ligne $i', sousEnsemble: true);
      }
      expect(cpaRefusEquilibreAuto(l), isNull);
    });
    // ADAPTÉ (validations du 10/12/2026) : les comptes sont validés (605800 charge, 401100 fournisseur), défaut encore modifiable par le comptable ; vidés, refus nommé.
    test('les comptes sont des paramètres à graine VALIDÉE (605800, 401100), modifiables ; vidés, refus nommé', () {
      expect(definitionDeParametre(cleStCompteCharge)!.defaut, '605800');
      expect(definitionDeParametre(cleStCompteFournisseur)!.defaut, '401100');
      for (final cle in [cleStCompteCharge, cleStCompteFournisseur]) {
        expect(definitionDeParametre(cle)!.source, contains('modifiable par le comptable'));
      }
      expect(stRefusComptes(compteCharge: '605800', compteFournisseur: '401100'), isNull);
      expect(stRefusComptes(compteCharge: '', compteFournisseur: '401100')!.code, 'ST_COMPTES_A_RENSEIGNER');
    });
  });
}
