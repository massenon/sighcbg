import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Consentement du bloc (décisions de la Direction du 23/11/2026) : intervention sans consentement signé REFUSÉE sauf urgence ; textes rédigés en brouillon puis VALIDÉS par le médecin
/// responsable (geste réservé), versionnés par date ; un texte non validé ne peut pas être signé par un patient ; constante périmée après N heures (réglage).
Map<String, Object?> interv({bool urgence = false, String etat = blocEtatProgrammee}) =>
    {'id': 'A', 'reference': 'INT-A', 'statut': 'actif', 'etat': etat, 'patientCode': 'CBG/1/26', 'acte': 'Hernie', 'urgence': urgence};

Map<String, Object?> texte(String id, {int version = 1, String effet = '2026-11-01', String? validation, String acte = ''}) =>
    {'id': id, 'statut': 'actif', 'code': 'CONS', 'version': version, 'dateEffet': effet, 'acte': acte, 'texte': 'Texte $id', if (validation != null) 'validation': validation};

void main() {
  group('intervention sans consentement signé', () {
    test('refus nommé CONSENTEMENT_REQUIS avec son motif et son geste', () {
      final r = blocRefusTransition(interv(), blocEtatEnCours)!;
      expect(r.code, 'CONSENTEMENT_REQUIS');
      expect(r.motif, isNotEmpty);
      expect(r.geste, isNotEmpty);
    });
    test('l’urgence passe : aucun refus à la mise en route', () {
      expect(blocRefusTransition(interv(urgence: true), blocEtatEnCours), isNull);
    });
    test('un consentement signé valable fait passer', () {
      expect(blocRefusTransition(interv(), blocEtatEnCours, consentementSigne: true), isNull);
    });
  });

  group('textes de consentement : brouillon, validation, versions', () {
    test('un texte sans statut ou en brouillon n’est pas validé', () {
      expect(blocTexteEstValide(texte('T1')), isFalse);
      expect(blocTexteEstValide(texte('T1', validation: blocTexteBrouillon)), isFalse);
      expect(blocTexteEstValide(texte('T1', validation: blocTexteValide)), isTrue);
    });
    test('un texte validé l’emporte sur un brouillon plus récent ; valideSeulement ignore les brouillons', () {
      final l = [texte('T1', validation: blocTexteValide), texte('T2', version: 2, effet: '2026-11-10', validation: blocTexteBrouillon)];
      expect(blocTexteConsentement(l, date: '2026-11-23')!['id'], 'T1');
      expect(blocTexteConsentement([texte('T2', validation: blocTexteBrouillon)], date: '2026-11-23', valideSeulement: true), isNull);
      expect(blocTexteConsentement([texte('T2', validation: blocTexteBrouillon)], date: '2026-11-23')!['id'], 'T2', reason: 'rendu pour que l’écran dise qu’il n’est pas validé');
    });
    test('versions datées : la version validée la plus récente atteinte', () {
      final l = [
        texte('T1', validation: blocTexteValide),
        texte('T2', version: 2, effet: '2026-11-10', validation: blocTexteValide),
        texte('T3', version: 3, effet: '2026-12-01', validation: blocTexteValide),
      ];
      expect(blocTexteConsentement(l, date: '2026-11-23')!['id'], 'T2');
      expect(blocTexteConsentement(l, date: '2026-11-05')!['id'], 'T1');
    });
    test('la signature d’un texte non validé est REFUSÉE (CONSENTEMENT_TEXTE_NON_VALIDE), validé : acceptée', () {
      RefusProgrammationBloc? r(Map<String, Object?> t) => blocRefusSignature(intervention: interv(), texte: t, signataire: 'Awa Y.', qualite: blocQualitePatient, dejaSigne: false);
      final refus = r(texte('T1', validation: blocTexteBrouillon))!;
      expect(refus.code, codeConsentementTexteNonValide);
      expect(refus.geste, contains('médecin responsable'));
      expect(r(texte('T1')), isNotNull, reason: 'sans statut : non validé');
      expect(r(texte('T1', validation: blocTexteValide)), isNull);
    });
    test('valider : refus d’un texte déjà validé ou vide ; la fiche porte le validateur, la date, l’empreinte', () {
      expect(blocRefusValidationTexte(texte('T1', validation: blocTexteValide))!.code, codeTexteDejaValide);
      expect(blocRefusValidationTexte({...texte('T1'), 'texte': '  '})!.code, codeTexteVide);
      expect(blocRefusValidationTexte(texte('T1')), isNull);
      final f = blocFicheValidationTexte(texte('T1'), par: 'Dr X', le: '2026-11-23T10:00:00Z');
      expect(f['validation'], blocTexteValide);
      expect(f['validePar'], 'Dr X');
      expect(f['valideEmpreinte'], hasLength(64));
    });
    test('la garde fige un texte validé (champs et statut) ; un brouillon se réécrit', () {
      final brouillon = texte('T1');
      final v = {...brouillon, ...blocFicheValidationTexte(brouillon, par: 'Dr X', le: '2026-11-23T10:00:00Z')};
      expect(blocGardeTexteConsentement('modifier', {...v, 'texte': 'autre'}, v), startsWith(codeTexteValideFige));
      expect(blocGardeTexteConsentement('modifier', {...v, 'validation': blocTexteBrouillon}, v), startsWith(codeTexteValideFige));
      expect(blocGardeTexteConsentement('modifier', {...v, 'remarque': 'ok'}, v), isNull);
      expect(blocGardeTexteConsentement('modifier', {...brouillon, 'texte': 'autre'}, brouillon), isNull);
    });
    test('le geste de validation est réservé : le médecin responsable d’origine, retirable par la fiche de rôle', () {
      final g = DroitsGestes(fiches: const []);
      expect(g.peut('dm', gesteBlocValiderTexteConsentement), isTrue);
      expect(g.peut('reception', gesteBlocValiderTexteConsentement), isFalse);
      expect(g.peut('infirmier', gesteBlocValiderTexteConsentement), isFalse);
      final sans = DroitsGestes(fiches: [
        {'id': 'R1', 'role': 'dm', 'statut': 'actif', 'droitsGestes': {gesteBlocValiderTexteConsentement: false}}
      ]);
      expect(sans.peut('dm', gesteBlocValiderTexteConsentement), isFalse);
    });
  });

  group('constante périmée', () {
    test('la définition du réglage : défaut 4, bornes 1 à 24', () {
      final d = definitionDeParametre(cleConstantePerimeeHeures)!;
      expect((d.defaut, d.min, d.max), (4, 1, 24));
      expect(seuilEntierDe(cleConstantePerimeeHeures, 0), 4, reason: 'hors bornes : valeur d’attente');
      expect(seuilEntierDe(cleConstantePerimeeHeures, 25), 4);
      expect(seuilEntierDe(cleConstantePerimeeHeures, 6), 6);
    });
    final adm = [
      {'id': 'ADM1', 'statut': 'en_cours', 'lit': 'A1 LIT1', 'chambre': 'A1', 'patientId': 'P1', 'patient': 'Patient P1'}
    ];
    List<String> alertes(String dateHeure, {int heures = 4}) => [
          for (final a in hosPosteSoins(
                  admissions: adm,
                  constantes: [
                    {'id': 'K1', 'statut': 'actif', 'patientId': 'P1', 'dateHeure': dateHeure}
                  ],
                  maintenant: DateTime(2026, 11, 23, 12, 0),
                  constantePerimeeHeures: heures)
              .single
              .alertes)
            a.code
        ];
    test('au-delà de 4 h : alerte nommée CONSTANTE_PERIMEE ; à 4 h pile ou en deçà : rien', () {
      expect(alertes('2026-11-23T07:00'), [codePosteConstantePerimee]);
      expect(alertes('2026-11-23T08:00'), isEmpty, reason: 'exactement 4 h : pas périmée');
      expect(alertes('2026-11-23T11:00'), isEmpty);
    });
    test('le délai est le réglage ; sans constante : CONSTANTES_ABSENTES, jamais « périmée »', () {
      expect(alertes('2026-11-23T09:00', heures: 2), [codePosteConstantePerimee]);
      expect(alertes('2026-11-22T13:00', heures: 24), isEmpty);
      final sans = hosPosteSoins(admissions: adm, maintenant: DateTime(2026, 11, 23, 12, 0)).single.alertes.map((a) => a.code);
      expect(sans, [codePosteConstantesAbsentes]);
    });
    test('le service reste l’aile de la chambre d’admission', () {
      final p = hosPosteSoins(admissions: adm, maintenant: DateTime(2026, 11, 23, 12, 0)).single;
      expect(p.service, hosServiceDeChambre('A1'));
      expect(p.service, isNotEmpty);
    });
  });
}
