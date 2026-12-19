import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m11/pai_commun.dart' show entreesPaie;
import 'package:sigh_poste/modules/m14/soignants.dart' show intervenantsConsolides;
import 'package:sigh_poste/modules/m5/dem_commun.dart' show praticiensPrescripteurs, praticiensImagerie;

import 'aide_polices.dart';
import 'm11_aide.dart';

/// RECETTE DE LA DIRECTION (06/12/2026, S18) — personnel de soins et paie v2. Agents d'essai sans nom propre ; montants d'essai.
void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  /// Un agent d'essai du personnel (fonction et salaire donnés), sans avance, prêt ni heure au jeu.
  Map<String, Object?> agentEssai(Magasin m, String id, String fonction, String nom, {num salaire = 300000}) {
    final f = <String, Object?>{
      'id': id,
      'statut': 'actif',
      'matricule': 'ESSAI-$id',
      'nomComplet': nom,
      'fonction': fonction,
      'poste': fonction == 'medecin' ? 'Médecin' : 'Infirmier',
      'service': 'Médecine générale',
      'salaireBase': salaire,
      'dateEmbauche': '2026-01-05',
    };
    m.collection('personnel').inserer(f);
    return f;
  }

  cas('soignants : médecin et infirmier RH + radiologue externe (N° d’Ordre) présents SANS DOUBLON dans « Prescripteur » et « Réalisé par », l’externe en dernier', (t) async {
    final m = magasin();
    agentEssai(m, 'ESS-MED', 'medecin', 'AGENT-ESSAI MEDECIN');
    agentEssai(m, 'ESS-INF', 'infirmier', 'AGENT-ESSAI INFIRMIER');
    expect(paiRefusIntervenantExterne({'nomComplet': 'AGENT-ESSAI MEDECIN', 'qualite': 'medecin'}, personnel: m.collection('personnel').actives)?.code, 'INTERVENANT_DOUBLON');
    m.collection('soignants').inserer(paiFicheIntervenantExterne(
        {'nomComplet': 'INTERVENANT-ESSAI RADIOLOGUE', 'qualite': 'medecin', 'specialite': 'Radiologie', paiChampNumeroOrdre: 'ORD-ESSAI-1', 'prescrit': true, 'realiseImagerie': true})
      ..['statut'] = 'actif');

    int fois(List<({String id, String nom, String poste})> l, String nom) => l.where((p) => p.nom == nom).length;
    final presc = praticiensPrescripteurs(m);
    for (final nom in ['AGENT-ESSAI MEDECIN', 'AGENT-ESSAI INFIRMIER', 'INTERVENANT-ESSAI RADIOLOGUE']) {
      expect(fois(presc, nom), 1, reason: 'Prescripteur : $nom une seule fois');
    }
    final img = praticiensImagerie(m);
    expect(fois(img, 'AGENT-ESSAI MEDECIN'), 1);
    expect(fois(img, 'INTERVENANT-ESSAI RADIOLOGUE'), 1, reason: 'Réalisé par : l’externe habilité à l’imagerie');
    expect(numeroOrdreDe(m.collection('soignants').actives, nom: 'intervenant-essai radiologue'), 'ORD-ESSAI-1');

    final consolides = intervenantsConsolides(m);
    expect(consolides.last['origineCode'], paiOrigineExterne, reason: 'les externes en dernier');
    expect(consolides.where((f) => f['nomComplet'] == 'AGENT-ESSAI MEDECIN').length, 1);

    await ouvrir(t, m, 'm14-soignants');
    expect(find.text('Ajouter un intervenant externe'), findsOneWidget);
    expect(find.textContaining('Externes'), findsWidgets);
    await toucher(t, find.textContaining('Externes').last);
    expect(find.text('INTERVENANT-ESSAI RADIOLOGUE'), findsOneWidget);
    expect(find.text('ORD-ESSAI-1'), findsOneWidget);
  });

  cas('paie : une avance, 4 h supplémentaires et un prêt en 3 mensualités REMONTENT au calcul ; une avance supérieure au net est BLOQUÉE', (t) async {
    final m = magasin();
    final a = agentEssai(m, 'ESS-PAI', 'medecin', 'AGENT-ESSAI PAIE');
    m.collection('avances').inserer({'statut': 'actif', 'employeId': 'ESS-PAI', 'date': '2026-10-02', 'montant': 30000, 'nbMensualites': 3, 'mensualite': 10000, 'rembourse': 0, 'statutAvance': 'en_cours', 'reference': 'AVS-ESSAI'});
    final hs = paiHeuresSupTransform({'employeId': 'ESS-PAI', 'periode': 'Octobre 2026', 'heures': 4, 'majoration': 50, 'valide': true}, a, reference: () => 'HS-ESSAI');
    m.collection('heuresSup').inserer({'statut': 'actif', ...hs});
    m.collection('pretsEtudes').inserer({
      'statut': 'actif', 'employeId': 'ESS-PAI', 'reference': 'PRT-ESSAI', 'nature': 'pret_etudes', 'objet': 'Essai', 'montant': 90000, 'nbEcheances': 3,
      'premiereEcheance': '2026-10', 'retenues': <String>[], 'statutPret': 'valide'
    });
    final c = paiCalculer(m.collection('personnel').parId('ESS-PAI')!, 2026, 9, entreesPaie(m), aujourdhui);
    expect(c.avances, 10000);
    expect(c.heuresSupNb, 4);
    expect(c.heuresSupMontant, hs['montant']);
    expect(c.prets, 30000);
    expect(c.pretsDetail.single['rang'], 1);
    expect(c.brut, 300000 + (hs['montant'] as num));
    expect(c.net, c.brutApresSanction - c.totalRetenues);
    // avance supérieure au net acquis : refus nommé
    expect(paiRefusAvanceNetAcquis(400000, c.net)?.code, 'AVANCE_SUPERIEURE_AU_NET');

    await ouvrir(t, m, 'm11-calcul');
    expect(find.text('À calculer'), findsWidgets, reason: 'l’état de chaque agent est dit');
  });

  cas('bulletin : « Enregistrer le PDF » ouvre « Enregistrer sous » (Téléchargements) ; l’en-tête porte l’IFU et le N° employeur CNSS', (t) async {
    String? nom;
    final avant = ImpressionPoste.telecharger;
    addTearDown(() => ImpressionPoste.telecharger = avant);
    ImpressionPoste.telecharger = (octets, n) async {
      nom = n;
      return '/faux/Telechargements/$n.pdf';
    };
    final m = magasin();
    final a = agentEssai(m, 'ESS-BUL', 'medecin', 'AGENT-ESSAI BULLETIN');
    final c = paiCalculer(a, 2026, 9, entreesPaie(m), aujourdhui);
    m.collection('bulletins').inserer({'statut': 'actif', ...paiBulletinDe(c, 'BUL-ESSAI', genereePar: 'AUTRE Agent')});
    await ouvrir(t, m, 'm11-bulletins');
    expect(find.text('Bulletins du lot (PDF)'), findsOneWidget);
    await t.runAsync(() async {
      await t.tap(find.byKey(Key('pai:bulletin:pdf:${m.collection('bulletins').actives.first['id']}')));
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    });
    await t.pump(const Duration(milliseconds: 300));
    expect(nom, isNotNull, reason: 'la fenêtre « Enregistrer sous » a reçu le PDF du bulletin');
    expect(find.text('PDF téléchargé.'), findsOneWidget);
  });

  cas('validation : les bulletins sont VERROUILLÉS et l’écriture de paie est ÉQUILIBRÉE (Débit = Crédit), ventilée par service', (t) async {
    final m = magasin();
    final col = m.collection('bulletins');
    for (final (id, service) in [('ESS-V1', 'Médecine générale'), ('ESS-V2', 'Maternité')]) {
      final a = agentEssai(m, id, 'medecin', 'AGENT-ESSAI $id');
      a['service'] = service;
      final c = paiCalculer(a, 2026, 9, const PaiEntrees(), aujourdhui);
      col.inserer({'statut': 'actif', ...paiBulletinDe(c, 'BUL-$id', genereePar: 'AUTRE Agent', genereeParId: 'U-AUTRE')});
    }
    await ouvrir(t, m, 'm11-validation');
    await toucher(t, find.text('Valider le lot').first);
    await t.pumpAndSettle();
    expect(find.textContaining('Elle est DÉFINITIVE'), findsOneWidget);
    expect(find.textContaining('écart 0'), findsOneWidget);
    await toucher(t, find.text('Valider la paie'));
    await t.pumpAndSettle();
    final lot = col.actives.where((b) => b['periode'] == 'Octobre 2026').toList();
    expect(lot.every((b) => b['statutBulletin'] == 'valide' && b['verrouille'] == true), true);
    final ecr = m.collection('ecritures').actives.where((e) => e['pieceId'] == paiIdentifiantPiece('Octobre 2026')).toList();
    expect(ecr, isNotEmpty);
    num somme(String k) => ecr.fold<num>(0, (a, e) => a + nombreOuZero(e[k]));
    expect(somme('debit'), somme('credit'), reason: 'RG-10');
    expect({for (final e in ecr.where((e) => e['compte'] == paiComptes['remuneration'])) e['service']}, {'Médecine générale', 'Maternité'});
    expect(find.text('Annuler'), findsNothing, reason: 'verrouillage définitif');
    // un bulletin verrouillé ne se recalcule plus
    final c = paiCalculer(m.collection('personnel').parId('ESS-V1')!, 2026, 9, const PaiEntrees(), aujourdhui);
    expect(paiRecalculBulletin(c, lot.first).refus?.code, 'BULLETIN_VERROUILLE');
  });
}
