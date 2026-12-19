import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/tarifs_poste.dart';

import 'aide_prix.dart';

/// LA VALIDATION À DISTANCE PAR LA DIRECTION (décision AD du 23/11/2026, confirmée le soir). Sur un poste rattaché :
///  1. un « Oui » vaut PROPOSITION, même celui de la Direction : la mère l'enregistre, ne décide RIEN, la version reste « proposée » ;
///  2. la Direction peut VALIDER À DISTANCE par une DÉCISION SIGNÉE (auteur, rôle, date, motif, empreinte), déposée par le fileul et APPLIQUÉE PAR LA MÈRE sous le rôle de l'auteur ;
///  3. la mère CONTRÔLE le droit réservé chez elle : sans lui, refus nommé et rien n'est écrit ; une signature altérée est refusée (`EMPREINTE_INVALIDE`).
/// Le dépôt passe par la collection `propositionsTarif` (le mécanisme existant des demandes de prix) ; ici la fiche est transportée à la main d'un magasin à l'autre, le transport réel est
/// éprouvé par `tarifs_sync_test.dart`.
typedef M = Map<String, Object?>;
final auj = DateTime(2026, 10, 30, 10);
String plus(int n) => tarIso(auj.add(Duration(days: n)));

TarifsPoste poste(Magasin m, String role, String nom, {bool fileul = false, String etiquette = 'P'}) =>
    TarifsPoste(m, role: role, auteur: () => nom, fileul: fileul, peutEditerEcran: true, horloge: () => auj, etiquette: etiquette);

void main() {
  late Magasin mere, fileul;
  late String versionId;

  setUp(() {
    mere = jeuLivreAvecGrille();
    fileul = jeuLivreAvecGrille();
    final p = poste(mere, 'da', 'La DAF', etiquette: 'M').proposer(DemandeProposition(code: 'MG01', prixNonAssure: 5300, etatAssure: 'unique', dateEffet: plus(3), motif: 'Test validation à distance'));
    expect(p.ok, isTrue, reason: '${p.refus?.motif}');
    versionId = '${p.version!['id']}';
    fileul.collection('versionsTarif').appliquerDistante({...mere.collection('versionsTarif').parId(versionId)!});
  });

  /// Transporte les demandes déposées par le fileul vers la mère, la mère les applique, le verdict revient.
  List<M> versLaMere() {
    for (final d in fileul.collection('propositionsTarif').toutes) {
      if (mere.collection('propositionsTarif').parId(d['id']) == null) mere.collection('propositionsTarif').appliquerDistante({...d});
    }
    poste(mere, 'mere', 'Poste mère', etiquette: 'M').appliquerDemandes();
    return [for (final d in mere.collection('propositionsTarif').toutes) {...d}];
  }

  String statut() => '${mere.collection('versionsTarif').parId(versionId)!['statut']}';

  test('un « Oui » fait sur un poste rattaché, même par la Direction, vaut PROPOSITION : la mère l’enregistre et ne décide rien', () {
    final direction = poste(fileul, 'direction', 'La Direction', fileul: true, etiquette: 'F');
    final r = direction.decider(versionId, 'oui');
    expect(r.ok, isTrue, reason: '${r.refus?.motif}');
    expect(r.proposition, isTrue);
    expect(fileul.collection('propositionsTarif').toutes.single['genre'], genreAvisOui);
    final demandes = versLaMere();
    expect(demandes.single['etat'], 'appliquee');
    expect(statut(), 'propose', reason: 'rien n’est décidé : la décision revient à la DAF ou à la Direction sur la mère');
    expect(mere.collection('audit').toutes.any((a) => '${a['action']}'.contains('proposition')), isTrue, reason: 'journalisé (RG-12)');
    // La décision est prise sur la mère, par qui peut.
    expect(poste(mere, 'da', 'La DAF', etiquette: 'M').decider(versionId, 'oui').ok, isTrue);
    expect(statut(), 'valide');
  });

  test('un « Non » reste une décision motivée appliquée par la mère sous le rôle de son auteur (inchangé)', () {
    final direction = poste(fileul, 'direction', 'La Direction', fileul: true, etiquette: 'F');
    final r = direction.decider(versionId, 'non', motif: 'Prix hors grille');
    expect(r.proposition, isFalse);
    versLaMere();
    expect(statut(), 'refuse');
  });

  test('VALIDER À DISTANCE : la Direction dépose une décision SIGNÉE, la mère l’applique sous le rôle direction ; auteur, rôle, date, motif et empreinte sont conservés', () {
    final direction = poste(fileul, 'direction', 'La Direction', fileul: true, etiquette: 'F');
    final r = direction.validerADistance(versionId, decision: 'oui', motif: 'Validé en déplacement, accord de la DAF');
    expect(r.ok, isTrue, reason: '${r.refus?.motif}');
    final d = fileul.collection('propositionsTarif').toutes.single;
    expect(d['genre'], genreDecisionSignee);
    expect([d['signeePar'], d['signeeRole'], d['signeeMotif']], ['La Direction', 'direction', 'Validé en déplacement, accord de la DAF']);
    expect('${d['signeeEmpreinte']}', matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(DateTime.tryParse('${d['signeeLe']}'), isNotNull);
    expect(statut(), 'propose', reason: 'chez la mère, rien tant qu’elle n’a pas appliqué');
    final verdict = versLaMere().single;
    expect(verdict['etat'], 'appliquee', reason: '${verdict['resultatCode']} ${verdict['resultatMotif']}');
    expect(statut(), 'valide');
    final v = mere.collection('versionsTarif').parId(versionId)!;
    expect(v['roleDecision'], 'direction', reason: 'appliquée sous le RÔLE de l’auteur');
    expect(v['decidePar'], 'La Direction');
    expect(mere.collection('audit').toutes.any((a) => '${a['action']}'.contains('décision signée')), isTrue);
    // Rejeu : la demande traitée ne se rejoue pas.
    expect(poste(mere, 'mere', 'Poste mère', etiquette: 'M').appliquerDemandes(), 0);
  });

  test('sans le droit réservé : refusé au poste (rien déposé) ; et la mère refuse une décision signée par un rôle qui ne l’a pas, rien n’est écrit', () {
    // La DAF décide les prix (geste « tarif_decider ») mais n’a pas, d’origine, le droit de valider à distance.
    final daf = poste(fileul, 'da', 'La DAF', fileul: true, etiquette: 'F');
    final r = daf.validerADistance(versionId, decision: 'oui', motif: 'Essai');
    expect(r.refus!.code, CodeDecisionSignee.reservee);
    expect(fileul.collection('propositionsTarif').toutes, isEmpty, reason: 'rien n’est déposé');
    // Un poste falsifié dépose quand même : la mère contrôle chez elle.
    final sig = decisionSigneeComposer(objet: 'prix:$versionId', decision: 'oui', auteur: 'La DAF', role: 'da', le: '2026-10-30T10:00:00.000Z', motif: 'Essai').champs!;
    mere.collection('propositionsTarif').appliquerDistante({
      'id': 'DTF-faux', 'statut': 'actif', 'genre': genreDecisionSignee, 'etat': 'deposee', 'demandePar': 'La DAF', 'demandeRole': 'da', 'demandeLe': tarIso(auj),
      'versionId': versionId, 'decision': 'oui', 'motifDecision': 'Essai', ...sig,
    });
    poste(mere, 'mere', 'Poste mère', etiquette: 'M').appliquerDemandes();
    final v = mere.collection('propositionsTarif').parId('DTF-faux')!;
    expect([v['etat'], v['resultatCode']], ['refusee', CodeDecisionSignee.reservee]);
    expect(statut(), 'propose', reason: 'rien n’est écrit');
  });

  test('une signature ALTÉRÉE (motif ou décision changés après la signature) est refusée par la mère : EMPREINTE_INVALIDE, rien n’est écrit', () {
    final direction = poste(fileul, 'direction', 'La Direction', fileul: true, etiquette: 'F');
    expect(direction.validerADistance(versionId, decision: 'oui', motif: 'Motif signé').ok, isTrue);
    final d = {...fileul.collection('propositionsTarif').toutes.single, 'signeeMotif': 'Motif réécrit après coup'};
    mere.collection('propositionsTarif').appliquerDistante(d);
    poste(mere, 'mere', 'Poste mère', etiquette: 'M').appliquerDemandes();
    final v = mere.collection('propositionsTarif').toutes.single;
    expect([v['etat'], v['resultatCode']], ['refusee', CodeDecisionSignee.empreinteInvalide]);
    expect(statut(), 'propose');
  });

  test('le motif est obligatoire ; sur la mère le geste n’a pas lieu d’être ; l’empreinte dépend de chaque élément signé', () {
    final direction = poste(fileul, 'direction', 'La Direction', fileul: true, etiquette: 'F');
    expect(direction.validerADistance(versionId, decision: 'oui', motif: '  ').refus!.code, CodeDecisionSignee.motifRequis);
    expect(poste(mere, 'direction', 'La Direction', etiquette: 'M').validerADistance(versionId, decision: 'oui', motif: 'x').refus!.code, 'VALIDATION_A_DISTANCE_INUTILE');
    String e({String objet = 'prix:A', String decision = 'oui', String auteur = 'X', String role = 'direction', String le = '2026-11-23T10:00:00Z', String motif = 'm'}) =>
        decisionSigneeEmpreinte(objet: objet, decision: decision, auteur: auteur, role: role, le: le, motif: motif);
    final base = e();
    expect({base, e(objet: 'prix:B'), e(decision: 'non'), e(auteur: 'Y'), e(role: 'da'), e(le: '2026-11-23T10:00:01Z'), e(motif: 'n')}, hasLength(7));
    expect(e(), base, reason: 'déterministe');
  });
}
