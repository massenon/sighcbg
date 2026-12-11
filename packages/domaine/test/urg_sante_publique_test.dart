// SOINS › URGENCES & SANTÉ PUBLIQUE (Direction, 08/12/2026) : urgences, maladies à déclaration obligatoire, vaccinations, maladies chroniques.
// Vecteurs : `test/vecteurs/urg_sante_publique.json`.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

Map<String, Object?> _m(Object? v) => (v as Map).cast<String, Object?>();
List<String> _s(Object? v) => [for (final x in (v as List? ?? const [])) '$x'];

void main() {
  final v = lireVecteurs('urg_sante_publique');

  group('urgences', () {
    final u = _m(v['urgences']);
    final passages = liste(u['passages']);
    Map<String, Object?> p(String id) => passages.firstWhere((x) => x['id'] == id);

    test('état, présents, box occupés, durée moyenne (non calculable : null, jamais zéro)', () {
      _m(u['etats']).forEach((id, e) => expect(urgEtat(p(id)), e, reason: id));
      expect([for (final x in urgPresents(passages)) x['id']], _s(u['presents']));
      expect(urgBoxOccupes(passages), _s(u['occupes']).toSet());
      expect(urgDureeMoyenne(passages), u['dureeMoyenne']);
      expect(urgDureeMoyenne([p('U1'), p('U2')]), isNull, reason: 'aucun passage décidé : non calculable');
    });

    for (final c in liste(u['refusBox'])) {
      test('box : ${c['nom']}', () {
        final x = p('${c['passage']}');
        final r = urgRefusBox(x, '${c['box']}', boxes: _s(u['boxes']), occupes: urgBoxOccupes(passages, sauf: '${x['id']}'));
        expect(r?.code, c['code']);
        if (r != null) expect(r.geste, isNotEmpty);
      });
    }
    for (final c in liste(u['refusArrivee'])) {
      test('arrivée : ${c['nom']}', () => expect(urgRefusArrivee(motif: '${c['motif']}', priorite: '${c['priorite']}')?.code, c['code']));
    }
    for (final c in liste(u['refusDecision'])) {
      test('décision : ${c['nom']}', () {
        expect(urgRefusDecision(p('${c['passage']}'), decision: '${c['decision']}', medecin: '${c['medecin']}', destination: '${c['destination']}')?.code, c['code']);
      });
    }
    test('premiers soins : décrits, et jamais après la décision', () {
      expect(urgRefusPremiersSoins(p('U1'), 'Voie veineuse posée'), isNull);
      expect(urgRefusPremiersSoins(p('U1'), ' ')?.code, 'URG_SOIN_VIDE');
      expect(urgRefusPremiersSoins(p('U3'), 'Pansement')?.code, 'URG_DEJA_DECIDE');
    });
  });

  group('maladies à déclaration obligatoire', () {
    final d = _m(v['mdo']);
    final ref = liste(d['referentiel']);
    final decl = liste(d['declarations']);
    test('la liste : le référentiel (déclaration obligatoire, non archivé) puis la liste réglée, sans doublon', () {
      expect(mdoMaladies(ref, _s(d['liste'])), _s(d['maladies']));
    });
    test('les consultations à déclarer : pathologie notifiable, pas encore déclarée', () {
      expect([for (final c in mdoConsultationsADeclarer(liste(d['consultations']), ref, decl)) c['id']], _s(d['aDeclarer']));
      expect(mdoMaladieDeConsultation(liste(d['consultations']).first, ref), 'Choléra');
    });
    test('statuts : à compléter, à transmettre, transmise', () {
      _m(d['statuts']).forEach((id, s) => expect(mdoStatut(decl.firstWhere((x) => x['id'] == id)), s, reason: id));
      expect(mdoRefusCompleter(decl.firstWhere((x) => x['id'] == 'D3'))?.code, 'MDO_TRANSMISE_INTANGIBLE');
      expect(mdoRefusCompleter(decl.firstWhere((x) => x['id'] == 'D2')), isNull);
    });
    for (final c in liste(d['semaines'])) {
      test('semaine ISO de ${c['date']}', () => expect(mdoSemaine(c['date']), c['semaine']));
    }
    test('registre hebdomadaire : cas par maladie, transmis', () {
      final r = _m(d['registre']);
      final l = mdoRegistreHebdomadaire(decl, '${r['semaine']}');
      memes([for (final x in l) {'maladie': x.maladie, 'cas': x.cas, 'transmis': x.transmis}], r['lignes'], 'registre');
    });
    for (final c in liste(d['refusTransmettre'])) {
      test('transmettre : ${c['nom']}', () {
        expect(mdoRefusTransmettre(decl.firstWhere((x) => x['id'] == c['declaration']), moyen: '${c['moyen']}')?.code, c['code']);
      });
    }
    for (final c in liste(d['refusDeclarer'])) {
      test('déclarer : ${c['nom']}', () {
        expect(mdoRefusDeclarer(maladie: '${c['maladie']}', patient: '${c['patient']}', maladies: _s(d['maladies']))?.code, c['code']);
      });
    }
  });

  group('vaccinations', () {
    final x = _m(v['vaccinations']);
    final fiches = liste(x['fiches']);
    final jour = '${x['jour']}';
    test('état du rappel : fait par une dose plus récente, en retard, dû ce mois, à venir, sans rappel', () {
      _m(x['etats']).forEach((id, e) => expect(vacEtatRappel(fiches.firstWhere((f) => f['id'] == id), fiches, jour), e, reason: id));
    });
    for (final c in liste(x['refus'])) {
      test('saisie : ${c['nom']}', () {
        final r = vacRefusSaisie(
            statut: '${c['statut']}',
            vaccin: '${c['vaccin']}',
            patient: '${c['patient']}',
            date: '${c['date']}',
            lot: '${c['lot']}',
            rappel: '${c['rappel']}',
            motif: '${c['motif']}',
            jour: jour);
        expect(r?.code, c['code']);
      });
    }
    for (final c in liste(x['refusReporter'])) {
      test('reporter : ${c['nom']}', () {
        expect(vacRefusReporter(fiches.firstWhere((f) => f['id'] == c['fiche']), nouvelleDate: '${c['date']}', motif: '${c['motif']}', jour: jour)?.code, c['code']);
      });
    }
  });

  group('maladies chroniques', () {
    final x = _m(v['chroniques']);
    final suivis = liste(x['suivis']);
    final cs = liste(x['consultations']);
    Map<String, Object?> s(String id) => suivis.firstWhere((f) => f['id'] == id);
    test('dernière visite lue aux consultations ; perdu de vue au-delà du délai réglé', () {
      _m(x['attendu']).forEach((id, a) {
        final att = _m(a);
        final derniere = chrDerniereVisite(s(id), cs);
        expect(derniere, att['derniere'], reason: '$id : dernière visite');
        expect(chrPerduDeVue(s(id), derniereVisite: derniere, jour: '${x['jour']}', delaiJours: x['delai'] as int), att['perdu'], reason: '$id : perdu de vue');
      });
    });
    test('visites du mois : consultations des patients suivis', () {
      final vm = _m(x['visitesDuMois']);
      expect(chrVisitesDuMois(suivis, cs, '${vm['mois']}'), vm['nombre']);
    });
    for (final c in liste(x['refusInscrire'])) {
      test('inscrire : ${c['nom']}', () => expect(chrRefusInscrire(patientCode: '${c['patient']}', maladie: '${c['maladie']}', suivis: suivis)?.code, c['code']));
    }
    for (final c in liste(x['refusPlanifier'])) {
      test('planifier : ${c['nom']}', () => expect(chrRefusPlanifier(s('${c['suivi']}'), date: '${c['date']}', jour: '${x['jour']}')?.code, c['code']));
    }
    for (final c in liste(x['refusSortir'])) {
      test('sortir : ${c['nom']}', () => expect(chrRefusSortir(s('${c['suivi']}'), motif: '${c['motif']}')?.code, c['code']));
    }
    test('patients du fichier qui déclarent une maladie chronique sans suivi', () {
      final l = chrPatientsSansSuivi(liste(x['patients']), suivis);
      memes([for (final e in l) {'code': e.$1['code'], 'maladies': e.$2}], x['sansSuivi'], 'sansSuivi');
    });
  });

  // ADAPTÉ (décision du 09/12, L1) : les listes et délais sont ADOPTÉS par la Direction, « à contresigner par le médecin chef » (ils étaient « à valider »).
  test('les listes et délais sont adoptés, « à contresigner par le médecin chef », validables par lui ou par l’administrateur', () {
    for (final cle in [cleUrgBox, cleMdoMaladies, cleVacVaccins, cleVacDoses, cleChrMaladies, cleChrPerduDeVueJours]) {
      final d = definitionDeParametre(cle)!;
      // ADAPTÉ (RD-N77) : la date d'adoption est une donnée de la version, la mention la lit.
      // ADAPTÉ (10/12/2026) : la définition porte la MARQUE d'adoption ; la date est celle de l'installation, écrite dans la version 0 au semis (ici, une installation d'essai).
      expect(mentionAvecDateAdoption(d.source!, Parametres.semer(d, installeLe: '2026-12-09').adopteLe), contains('Adopté par la Direction le 09/12/2026, à contresigner par le médecin chef'), reason: cle);
      expect(professionnelsNommes(d.source), ['médecin chef'], reason: cle);
      expect(sourceDocumentee(d), isTrue, reason: '$cle : affiché « Validé », à contresigner');
      expect(mentionAContresigner(d.source), isTrue, reason: cle);
    }
    expect(ListesReference.semence(cleVacVaccins), isNotEmpty);
    expect(refusValidationMention(posteRattache: false, role: posteAdministrateur, libelleRole: 'Administrateur système', professionnels: const ['médecin chef']), isNull);
  });
}
