import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/service_parametres.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';
import 'm8_facturation_test.dart' as f;

/// LE RÈGLEMENT DIFFÉRÉ À « NOUVELLE FACTURE » (Direction, 01/12/2026) : la case n'existe que pour le rôle qui détient le geste « Accorder un règlement différé » (jamais grisée) ;
/// cochée, elle pose un engagement de paiement daté dans la même opération que la facture (partielle ou impayée) ; les refus se nomment et rien n'est écrit.
const _libelleCase = 'Règlement différé (reste dû à régler plus tard)';

void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(ToastsSigh.viderPourTests);

  Set<Object?> ids(m) => {for (final x in m.collection('factures').toutes) x['id']};

  f.cas('sans le geste (caissier) : la case « Règlement différé » est absente, pas grisée', (t) async {
    final m = f.magasin();
    await f.ouvrir(t, m, role: 'caissier');
    await f.ajouterLibre(t, 'Soin test', '5000');
    expect(find.byKey(const Key('kit:champ:differe')), findsNothing);
    expect(find.text(_libelleCase), findsNothing);
    expect(find.byKey(const Key('kit:champ:dateEngagement')), findsNothing);
  });

  f.cas('avec le geste (administrateur) : la case est là ; cochée, la date, la modalité et la phrase sur le blocage apparaissent', (t) async {
    final m = f.magasin();
    await f.ouvrir(t, m);
    await f.ajouterLibre(t, 'Soin test', '5000');
    expect(find.text(_libelleCase), findsOneWidget);
    expect(find.byKey(const Key('kit:champ:dateEngagement')), findsNothing, reason: 'masqués tant que la case est décochée');
    expect(find.byKey(const Key('differe:note')), findsNothing);
    await f.toucher(t, find.text(_libelleCase));
    expect(find.byKey(const Key('kit:champ:dateEngagement')), findsOneWidget);
    expect(find.textContaining('Reste dû à régler avant le'), findsOneWidget);
    expect(find.byKey(const Key('kit:champ:modalite')), findsOneWidget);
    expect(find.byKey(const Key('kit:champ:tranches')), findsNothing, reason: 'les tranches ne se demandent que pour un échéancier');
    expect(find.byKey(const Key('differe:note')), findsOneWidget);
    expect(find.textContaining('restent bloquées'), findsOneWidget);
  });

  f.cas('émission avec différé : facture partielle, engagement posé dans la même opération (accordePar), toast « Règlement différé accordé »', (t) async {
    final m = f.magasin();
    final avant = ids(m);
    await f.ouvrir(t, m);
    await f.ajouterLibre(t, 'Soin test', '5000');
    await f.saisir(t, 'regle', '2000');
    await f.toucher(t, find.text(_libelleCase));
    await f.toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    final neuves = [for (final x in m.collection('factures').toutes) if (!avant.contains(x['id'])) x];
    expect(neuves.length, 1);
    final p = neuves.single;
    expect(p['statutPaiement'], 'partielle');
    expect(p['montantPaye'], 2000);
    expect(p['reliquat'], 3000);
    final e = (p['engagement'] as Map).cast<String, Object?>();
    expect(e['montant'], 3000);
    expect(e['modalite'], 'unique');
    expect(e['tranches'], 1);
    expect(e['date'], '2026-11-29', reason: '30 jours après le 30/10/2026 : l’échéance proposée est la durée par défaut');
    expect(e['origine'], 'emission');
    expect('${e['accordePar']}', isNotEmpty);
    expect(aEngagementALEmission(p), isTrue);
    expect(find.textContaining('Règlement différé accordé : reste dû'), findsOneWidget);
    expect(find.textContaining('29/11/2026'), findsWidgets);
    // La case se décoche après l'émission : la pièce suivante est une vente ordinaire.
    expect(find.byKey(const Key('differe:note')), findsNothing);
  });

  f.cas('émission avec différé et rien réglé : facture impayée, engagement en échéancier de 3 tranches', (t) async {
    final m = f.magasin();
    final avant = ids(m);
    await f.ouvrir(t, m);
    await f.ajouterLibre(t, 'Soin test', '6000');
    await f.saisir(t, 'regle', '0');
    await f.toucher(t, find.text(_libelleCase));
    await f.choisir(t, 'Règlement en une seule tranche', 'Échéancier en plusieurs tranches');
    await f.saisir(t, 'tranches', '3');
    await f.toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    final p = [for (final x in m.collection('factures').toutes) if (!avant.contains(x['id'])) x].single;
    expect(p['statutPaiement'], 'impayee');
    final e = (p['engagement'] as Map).cast<String, Object?>();
    expect(e['modalite'], 'echeancier');
    expect(e['tranches'], 3);
    expect(e['montant'], 6000);
  });

  f.cas('sans la case : rien ne change (facture partielle sans engagement, comportement d’avant)', (t) async {
    final m = f.magasin();
    final avant = ids(m);
    await f.ouvrir(t, m);
    await f.ajouterLibre(t, 'Soin test', '5000');
    await f.saisir(t, 'regle', '2000');
    await f.toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    final p = [for (final x in m.collection('factures').toutes) if (!avant.contains(x['id'])) x].single;
    expect(p['statutPaiement'], 'partielle');
    expect(p['engagement'], isNull);
    expect(find.textContaining('Facture enregistrée'), findsOneWidget);
  });

  f.cas('le client libre ne peut pas être à crédit : la case du règlement différé est ABSENTE (Direction, 06/12/2026 : ni différé, ni reliquat, ni crédit), rien n’est écrit', (t) async {
    final m = f.magasin();
    final avant = ids(m);
    await f.ouvrir(t, m);
    // Avec un patient, la case existe…
    await f.ajouterLibre(t, 'Pansement', '3000');
    expect(find.text(_libelleCase), findsOneWidget);
    // … en client libre, la commande est absente (non grisée) ; le moteur garde son refus `DIFFERE_SANS_PATIENT` pour tout autre appelant.
    await f.choisir(t, 'TIAMOU Bodje', 'Client libre (vente sans dossier patient)');
    await f.saisir(t, 'regle', '1000');
    expect(find.text(_libelleCase), findsNothing);
    expect(ids(m), avant, reason: 'aucune facture émise');
  });

  f.cas('refus DIFFERE_TROP_LONG : la durée maximale réglée aux paramètres de caisse est appliquée à l’émission', (t) async {
    final m = f.magasin();
    final avant = ids(m);
    await f.ouvrir(t, m);
    await f.ajouterLibre(t, 'Soin test', '5000');
    await f.saisir(t, 'regle', '0');
    await f.toucher(t, find.text(_libelleCase));
    serviceParametres(m, auteur: () => 'Administrateur').regler(cleCaisseDiffereJoursMax, 7, '2026-01-01');
    await f.toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    expect(find.textContaining('DIFFERE_TROP_LONG'), findsOneWidget);
    expect(find.textContaining('7 jours'), findsWidgets);
    expect(ids(m), avant);
  });

  f.cas('refus DIFFERE_AU_DESSUS_DU_PLAFOND : le plafond du reste dû par facture réglé aux paramètres est appliqué', (t) async {
    final m = f.magasin();
    final avant = ids(m);
    await f.ouvrir(t, m);
    await f.ajouterLibre(t, 'Soin test', '5000');
    await f.saisir(t, 'regle', '1000');
    await f.toucher(t, find.text(_libelleCase));
    serviceParametres(m, auteur: () => 'Administrateur').regler(cleCaisseDifferePlafond, 3000, '2026-01-01');
    await f.toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    expect(find.textContaining('DIFFERE_AU_DESSUS_DU_PLAFOND'), findsOneWidget);
    expect(ids(m), avant);
  });

  f.cas('le plafond respecté laisse passer : reste dû égal au plafond', (t) async {
    final m = f.magasin();
    final avant = ids(m);
    await f.ouvrir(t, m);
    await f.ajouterLibre(t, 'Soin test', '5000');
    await f.saisir(t, 'regle', '2000');
    await f.toucher(t, find.text(_libelleCase));
    serviceParametres(m, auteur: () => 'Administrateur').regler(cleCaisseDifferePlafond, 3000, '2026-01-01');
    await f.toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    expect([for (final x in m.collection('factures').toutes) if (!avant.contains(x['id'])) x].length, 1);
  });

  f.cas('refus DIFFERE_SANS_RESTE : tout est réglé, il n’y a rien à différer', (t) async {
    final m = f.magasin();
    final avant = ids(m);
    await f.ouvrir(t, m);
    await f.ajouterLibre(t, 'Soin test', '5000');
    await f.toucher(t, find.text(_libelleCase));
    await f.toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    expect(find.textContaining('DIFFERE_SANS_RESTE'), findsOneWidget);
    expect(ids(m), avant);
  });

  f.cas('« Paramètres de caisse » : la durée maximale (30 jours d’attente) et le plafond (aucun) se règlent au même endroit que les autres seuils', (t) async {
    final m = f.magasin();
    t.view.physicalSize = const Size(1600, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(SighPoste(
        key: UniqueKey(),
        donnees: f.donnees,
        config: ConfigPoste(mode: ModePoste.fileul, role: 'admin'),
        ecranInitial: 'm8-parametres-caisse',
        magasin: m,
        horloge: () => f.aujourdhui));
    for (var k = 0; k < 4; k++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('parametres-caisse:carte:caisse.differeJoursMax')), findsOneWidget);
    expect(find.byKey(const Key('parametres-caisse:carte:caisse.differePlafondMontant')), findsOneWidget);
    expect(find.text('30 jours'), findsOneWidget);
    expect(find.text('Aucun plafond (illimité)'), findsOneWidget);
  });

  f.cas('« Reliquats » : la facture porte son engagement d’émission et n’offre pas de second engagement', (t) async {
    final m = f.magasin();
    final avant = ids(m);
    await f.ouvrir(t, m);
    await f.ajouterLibre(t, 'Soin test', '5000');
    await f.saisir(t, 'regle', '1000');
    await f.toucher(t, find.text(_libelleCase));
    await f.toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    final p = [for (final x in m.collection('factures').toutes) if (!avant.contains(x['id'])) x].single;
    expect(aEngagementALEmission(p), isTrue);
    expect(n(p['reliquat']), 4000);
    // Les restes dus du jeu sont mis de côté : la seule ligne du tableau est la facture émise.
    for (final x in m.collection('factures').actives) {
      if (n(x['reliquat']) > 0 && x['id'] != p['id']) m.collection('factures').mettreAJour(x['id'], {'reliquat': 0});
    }
    t.view.physicalSize = const Size(1600, 1100);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(SighPoste(
        key: UniqueKey(),
        donnees: f.donnees,
        config: ConfigPoste(mode: ModePoste.fileul, role: 'admin'),
        ecranInitial: 'm8-reliquats',
        magasin: m,
        horloge: () => f.aujourdhui));
    for (var k = 0; k < 4; k++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('avant le 29/11/2026'), findsOneWidget, reason: 'la ligne reprend l’engagement saisi à l’émission');
    expect(find.byTooltip('Engagement de paiement'), findsNothing, reason: 'pas de second engagement sur la facture qui porte le sien');
  });
}

num n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);
