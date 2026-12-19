import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// L'écran « Synchronisation » (décision U du 23/11/2026) : seuils réglés en base avec leurs défauts, jugements nommés, « jamais vu » après un jour.
void main() {
  const date = '2026-11-23';
  final s = seuilsSynchroA(const [], date);
  const t = 1700000000000;
  const min = 60 * 1000, h = 60 * min, j = 24 * h;

  Map<String, Object?> version(String cle, Object valeur) => {'id': 'v-$cle', 'cle': cle, 'valeur': valeur, 'dateEffet': '2026-11-01', 'statut': 'actif', 'version': 1};

  test('les défauts sont ceux de la Direction (U 1 à U 6, U 11)', () {
    expect(s.historiqueJours, 90);
    expect(s.intervalleReleveMin, 10);
    expect(s.fileulEnRetardMin, 30);
    expect(s.fileulSilencieuxMin, 240);
    expect(s.fileulRetardOperations, 500);
    expect(s.mereEnRetardMin, 2);
    expect(s.mereSilencieuseMin, 5);
    expect(s.mobileEnRetardHeures, 12);
    expect(s.mobileSilencieuxHeures, 48);
    expect(s.boiteEnveloppesMax, 200);
    expect(s.fileulJamaisVuJours, 1);
  });

  test('les bornes sont dites : historique 30 à 365, intervalle 1 à 60 ; hors bornes, le défaut, jamais zéro', () {
    expect(definitionDeParametre(synchroCleHistoriqueJours)!.min, 30);
    expect(definitionDeParametre(synchroCleHistoriqueJours)!.max, 365);
    expect(definitionDeParametre(synchroCleIntervalleReleveMin)!.min, 1);
    expect(definitionDeParametre(synchroCleIntervalleReleveMin)!.max, 60);
    final hors = seuilsSynchroA([version(synchroCleHistoriqueJours, 5), version(synchroCleIntervalleReleveMin, 0)], date);
    expect(hors.historiqueJours, 90);
    expect(hors.intervalleReleveMin, 10);
    final ok = seuilsSynchroA([version(synchroCleHistoriqueJours, 180), version(synchroCleIntervalleReleveMin, 5)], date);
    expect(ok.historiqueJours, 180);
    expect(ok.intervalleReleveMin, 5);
  });

  test('une paire « en retard < silencieux » renversée retombe sur ses défauts ensemble', () {
    final p = seuilsSynchroA([version(synchroCleMereEnRetardMin, 10), version(synchroCleMereSilencieuseMin, 6)], date);
    expect(p.mereEnRetardMin, 2);
    expect(p.mereSilencieuseMin, 5);
    final m = seuilsSynchroA([version(synchroCleMobileEnRetardHeures, 100), version(synchroCleMobileSilencieuxHeures, 50)], date);
    expect(m.mobileEnRetardHeures, 12);
    expect(m.mobileSilencieuxHeures, 48);
  });

  test('l\'alerte de battement lit le réglage : la mère est silencieuse au-delà du seuil RÉGLÉ', () {
    expect(synchroJugerMere(battementMs: t - 4 * min, maintenantMs: t, seuils: s).etat, synchroEnRetard);
    final large = seuilsSynchroA([version(synchroCleMereEnRetardMin, 10), version(synchroCleMereSilencieuseMin, 30)], date);
    expect(synchroJugerMere(battementMs: t - 4 * min, maintenantMs: t, seuils: large).etat, synchroAJour);
    expect(synchroJugerMere(battementMs: t - 6 * min, maintenantMs: t, seuils: s).niveau, 'alerte');
    expect(synchroJugerMere(battementMs: null, maintenantMs: t, seuils: s).niveau, 'inconnu', reason: 'sans battement connu, ni vert ni zéro');
  });

  test('fileul : à jour, en retard (délai ou journal), silencieux', () {
    JugementSynchro f(int? contact, int? retard) => synchroJugerFileul(dernierContactMs: contact, retardJournal: retard, maintenantMs: t, appaireLeMs: t - 10 * j, seuils: s);
    expect(f(t - 5 * min, 3).etat, synchroAJour);
    expect(f(t - 31 * min, 3).etat, synchroEnRetard);
    expect(f(t - 5 * min, 501).etat, synchroEnRetard);
    expect(f(t - 5 * min, 500).etat, synchroAJour);
    expect(f(t - 241 * min, 0).etat, synchroSilencieux);
    expect(f(t - 241 * min, 0).niveau, 'alerte');
  });

  test('fileul jamais vu : en attente avant un jour, alerte après ; date d\'appairage inconnue : inconnu, jamais ok', () {
    JugementSynchro f(int? appaire) => synchroJugerFileul(dernierContactMs: null, retardJournal: null, maintenantMs: t, appaireLeMs: appaire, seuils: s);
    expect(f(t - 23 * h).etat, synchroJamaisVu);
    expect(f(t - 23 * h).niveau, 'inconnu');
    expect(f(t - 25 * h).etat, synchroJamaisVuDepasse);
    expect(f(t - 25 * h).niveau, 'alerte');
    expect(f(null).niveau, 'inconnu');
    final trois = seuilsSynchroA([version(synchroCleFileulJamaisVuJours, 3)], date);
    expect(synchroJugerFileul(dernierContactMs: null, retardJournal: null, maintenantMs: t, appaireLeMs: t - 2 * j, seuils: trois).etat, synchroJamaisVu);
    expect(synchroJugerFileul(dernierContactMs: null, retardJournal: null, maintenantMs: t, appaireLeMs: t - 4 * j, seuils: trois).etat, synchroJamaisVuDepasse);
  });

  test('mobile : 12 h en retard, 48 h silencieux, jamais vu nommé', () {
    JugementSynchro m(int? signe) => synchroJugerMobile(dernierSigneMs: signe, maintenantMs: t, seuils: s);
    expect(m(t - 11 * h).etat, synchroAJour);
    expect(m(t - 13 * h).etat, synchroEnRetard);
    expect(m(t - 49 * h).etat, synchroSilencieux);
    expect(m(null).etat, synchroJamaisVu);
  });

  test('boîte du relais : « grossit » au-delà de 200 enveloppes non relevées ; non mesurée se dit', () {
    expect(synchroJugerBoite(enveloppes: 200, seuils: s).niveau, 'ok');
    expect(synchroJugerBoite(enveloppes: 201, seuils: s).etat, 'grossit');
    expect(synchroJugerBoite(enveloppes: null, seuils: s).etat, synchroNonPublie);
  });

  test('liaison d\'un fileul : coupure, retard, refus à traiter, suspension', () {
    JugementSynchro l({int? echange, bool hors = false, bool susp = false, int attente = 0, int refus = 0}) => synchroJugerLiaisonFileul(
        dernierEchangeMs: echange, horsLigne: hors, suspendu: susp, enAttente: attente, refus: refus, maintenantMs: t, seuils: s);
    expect(l(echange: t - min).niveau, 'ok');
    expect(l(echange: t - min, refus: 2).niveau, 'attention');
    expect(l(echange: t - min, hors: true).etat, synchroEnRetard);
    expect(l(echange: t - 300 * min).etat, synchroSilencieux);
    expect(l(echange: t - min, attente: 501).etat, synchroEnRetard);
    expect(l(susp: true, echange: t).niveau, 'alerte');
    expect(l().niveau, 'inconnu');
  });

  test('le pire niveau : un inconnu ne rassure jamais', () {
    expect(synchroPireNiveau(['ok', 'ok']), 'ok');
    expect(synchroPireNiveau(['ok', 'inconnu']), 'inconnu');
    expect(synchroPireNiveau(['inconnu', 'attention', 'ok']), 'attention');
    expect(synchroPireNiveau(['alerte', 'attention']), 'alerte');
    expect(synchroPireNiveau(const []), 'ok');
  });

  test('les seuils font l\'aller-retour JSON (le service les remet à l\'écran)', () {
    final b = SeuilsSynchro.depuisJson(s.json());
    expect(b.json(), s.json());
  });
}
