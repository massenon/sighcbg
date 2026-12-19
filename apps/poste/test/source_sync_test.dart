import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/sync/etat_sync.dart';
import 'package:sigh_poste/sync/source_sync.dart';

void main() {
  test('décision du 24/11/2026 : le chemin du dernier échange d’un fileul se dit « Réseau local », « Relais » ou « Hors ligne » ; sans objet pour la mère', () {
    expect(libelleCheminSync(lireEtat(const InstantaneSync(liaison: LiaisonPoste.fileul, chemin: 'local'))), 'Réseau local');
    expect(libelleCheminSync(lireEtat(const InstantaneSync(liaison: LiaisonPoste.fileul, chemin: 'relais'))), 'Relais');
    expect(libelleCheminSync(lireEtat(const InstantaneSync(liaison: LiaisonPoste.fileul, chemin: 'local', horsLigne: true))), 'Hors ligne');
    expect(libelleCheminSync(lireEtat(const InstantaneSync(liaison: LiaisonPoste.mere, chemin: 'local'))), isNull);
  });

  test(
      'lecture de l\'état : suspendu > hors ligne > en cours > synchronisé, jamais un voyant muet',
      () {
    expect(
        lireEtat(const InstantaneSync(suspendu: true, horsLigne: true)).niveau,
        NiveauSync.suspendu);
    expect(lireEtat(const InstantaneSync(horsLigne: true, enAttente: 3)).niveau,
        NiveauSync.horsLigne);
    expect(
        lireEtat(const InstantaneSync(horsLigne: true, enAttente: 3)).enAttente,
        3);
    expect(lireEtat(const InstantaneSync(enAttente: 2)).niveau,
        NiveauSync.enCours);
    expect(lireEtat(const InstantaneSync()).niveau, NiveauSync.synchronise);
    expect(lireEtat(const InstantaneSync(aTraiter: 4)).aTraiter, 4);
  });

  test('décision du 24/11/2026 : un FILEUL appairé sans échange réussi daté dit « En attente du premier échange », puis « Synchronisé » dès le premier échange ; la mère et le poste autonome ne changent pas', () {
    final attente = lireEtat(const InstantaneSync(liaison: LiaisonPoste.fileul));
    expect(attente.niveau, NiveauSync.premierEchange);
    expect(attente.libelle, 'En attente du premier échange');
    expect(attente.libelle, isNot('Synchronisé'));
    expect(voyantDe(attente), VoyantSync.premierEchange);
    expect(libelleVoyant(voyantDe(attente)), 'En attente du premier échange');
    // Le premier échange daté fait passer à « Synchronisé ».
    final ok = lireEtat(InstantaneSync(liaison: LiaisonPoste.fileul, dernierSucces: DateTime.utc(2026, 11, 24, 9)));
    expect(ok.niveau, NiveauSync.synchronise);
    expect(ok.libelle, 'Synchronisé');
    expect(voyantDe(ok), VoyantSync.aJour);
    // Les causes plus graves passent avant l'attente : coupure, suspension, opérations en partance.
    expect(lireEtat(const InstantaneSync(liaison: LiaisonPoste.fileul, horsLigne: true)).niveau, NiveauSync.horsLigne);
    expect(lireEtat(const InstantaneSync(liaison: LiaisonPoste.fileul, suspendu: true)).niveau, NiveauSync.suspendu);
    expect(lireEtat(const InstantaneSync(liaison: LiaisonPoste.fileul, enAttente: 2)).niveau, NiveauSync.enCours);
    // La mère (liaison au relais) et le poste autonome : inchangés.
    expect(lireEtat(const InstantaneSync(liaison: LiaisonPoste.mere)).niveau, NiveauSync.synchronise);
    expect(lireEtat(const InstantaneSync(autonome: true, liaison: LiaisonPoste.autonome)).niveau, NiveauSync.autonome);
  });

  test('instantané relu depuis la réponse de GET /etat du moteur', () {
    final i = InstantaneSync.depuisEtat({
      'hors_ligne': true,
      'suspendu': false,
      'en_attente': 5,
      'a_traiter': [{}, {}],
      'tentatives': 3,
      'derniere_erreur': 'x'
    });
    expect(
        [i.horsLigne, i.enAttente, i.aTraiter, i.tentatives, i.derniereErreur],
        [true, 5, 2, 3, 'x']);
  });

  test(
      '« depuis » compte depuis le DÉBUT de la coupure, pas depuis le dernier sondage ; il repart à la reprise',
      () async {
    var horloge = DateTime(2026, 10, 30, 12, 0);
    var instantane = const InstantaneSync(horsLigne: true, enAttente: 1);
    final s = SourceSyncPeriodique(
        lire: () async => instantane,
        intervalle: const Duration(hours: 1),
        maintenant: () => horloge);
    await s.actualiser();
    final debut = s.value.depuis;
    expect(s.value.niveau, NiveauSync.horsLigne);
    expect(debut, DateTime(2026, 10, 30, 12, 0));
    horloge = DateTime(2026, 10, 30, 12, 20);
    await s.actualiser();
    expect(s.value.depuis, debut);
    instantane = const InstantaneSync();
    await s.actualiser();
    expect(s.value.niveau, NiveauSync.synchronise);
    expect(s.value.depuis, isNull);
    s.dispose();
  });

  test('un moteur qui ne répond pas se lit « hors ligne »', () async {
    final s = SourceSyncPeriodique(
        lire: () async => throw StateError('moteur arrêté'),
        intervalle: const Duration(hours: 1));
    await s.actualiser();
    expect(s.value.niveau, NiveauSync.horsLigne);
    s.dispose();
  });
}
