import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/sync/etat_sync.dart';

void main() {
  testWidgets(
      'la pastille dit toujours où en est la synchronisation, jamais un voyant muet',
      (t) async {
    final maintenant = DateTime(2026, 10, 30, 12, 0, 0);
    final source =
        ValueNotifier(const EtatSync(niveau: NiveauSync.synchronise));
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: PastilleSync(source: source, maintenant: () => maintenant))));
    expect(find.text('Synchronisé'), findsOneWidget);

    source.value = EtatSync(
        niveau: NiveauSync.horsLigne,
        enAttente: 3,
        depuis: maintenant.subtract(const Duration(minutes: 12)));
    await t.pump();
    // Essai piloté du 25/11/2026 : la pastille reste compacte ; la durée est dans l'infobulle (et la fenêtre « Synchronisation »).
    expect(find.text('Hors ligne · 3 en attente'), findsOneWidget);
    expect(t.widget<Tooltip>(find.byType(Tooltip)).message, 'Hors ligne · depuis 12 min · 3 en attente');

    source.value = EtatSync(
        niveau: NiveauSync.enRetard,
        enAttente: 1,
        aTraiter: 2,
        depuis: maintenant.subtract(const Duration(seconds: 40)));
    await t.pump();
    expect(find.text('En retard · 1 en attente · 2 à traiter'), findsOneWidget);
    expect(t.widget<Tooltip>(find.byType(Tooltip)).message, 'En retard · depuis 40 s · 1 en attente · 2 à traiter');

    source.value = const EtatSync(niveau: NiveauSync.suspendu);
    await t.pump();
    expect(find.text('Poste suspendu'), findsOneWidget);

    // Décision du 24/11/2026 : un fileul appairé sans échange réussi n'affiche pas « Synchronisé ».
    source.value = EtatSync(niveau: NiveauSync.premierEchange, liaison: LiaisonPoste.fileul, depuis: maintenant.subtract(const Duration(seconds: 20)));
    await t.pump();
    expect(find.text('En attente du premier échange'), findsOneWidget);
    expect(t.widget<Tooltip>(find.byType(Tooltip)).message, 'En attente du premier échange · depuis 20 s');
    expect(find.textContaining('Synchronisé'), findsNothing);
  });

  testWidgets('la pastille porte un libellé d\'accessibilité complet',
      (t) async {
    final h = t.ensureSemantics();
    final source = ValueNotifier(
        const EtatSync(niveau: NiveauSync.horsLigne, enAttente: 2));
    await t.pumpWidget(
        MaterialApp(home: Scaffold(body: PastilleSync(source: source))));
    expect(
        find.bySemanticsLabel(
            RegExp('État de la synchronisation : Hors ligne')),
        findsOneWidget);
    h.dispose();
  });
}
