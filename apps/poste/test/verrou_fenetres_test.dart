import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/kit/formulaire.dart';
import 'package:sigh_poste/kit/modale.dart';
import 'package:sigh_poste/kit/suivi_modales.dart';
import 'package:sigh_poste/modules/auth/acc_session.dart';
import 'package:sigh_poste/sync/pont_activite.dart';

import 'acces_test.dart' show monter, poste, auj, saisir, bouton;

Future<void> laisser(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

final verrou = find.byKey(const ValueKey('autonome|auth-lock'));

/// LE VERROUILLAGE FERME LES FENÊTRES (Direction, 12/12/2026) : plus aucune modale par-dessus l'écran de verrouillage ; la saisie est mise de côté
/// (base locale, jamais synchronisée), rendue à la même personne, effacée pour une autre.
void main() {
  setUp(SuiviModales.reinitialiser);

  final champs = [
    const ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.texte),
    const ChampDef(nom: 'secret', libelle: 'Mot de passe', type: TypeChamp.motDePasse),
  ];

  Future<({Future<String?> resultat, ControleurFormulaire ctl})> ouvrir(WidgetTester t) async {
    final ctx = t.element(find.byType(Scaffold).first);
    final ctl = ControleurFormulaire(champs);
    final r = afficherModale<String>(ctx,
        titre: 'Saisie en cours',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              ElevatedButton(
                  key: const Key('essai:valider'),
                  onPressed: () => Navigator.of(ctx, rootNavigator: true).pop('${ctl['motif']}'),
                  child: const Text('Valider')),
            ]);
    await laisser(t);
    return (resultat: r, ctl: ctl);
  }

  testWidgets('au verrou, la modale disparaît et l’écran de verrouillage est seul ; la même personne retrouve sa saisie', (t) async {
    final m = poste();
    final s = SessionPoste.ouverte('reception', horloge: () => auj);
    await monter(t, m, ecran: 'aide-apropos', session: s);
    final o = await ouvrir(t);
    o.ctl.poser('motif', 'Douleur abdominale');
    o.ctl.poser('secret', 'ne-pas-ecrire');
    await t.pump();
    expect(find.text('Saisie en cours'), findsOneWidget);

    s.verrouillerMaintenant('aide-apropos');
    await laisser(t);
    expect(find.text('Saisie en cours'), findsNothing, reason: 'aucune modale par-dessus le verrou');
    expect(verrou, findsOneWidget);

    // Le brouillon : dans la base locale, sans le mot de passe.
    final b = m.collection(SuiviModales.collectionBrouillons).toutes;
    expect(b, hasLength(1));
    expect('${b.single['valeurs']}', contains('Douleur abdominale'));
    expect('${b.single['valeurs']}', isNot(contains('ne-pas-ecrire')));
    expect(collectionsActivite.contains(SuiviModales.collectionBrouillons), isFalse);
    expect(syncV3LocalesAuPoste.containsKey(SuiviModales.collectionBrouillons), isTrue);

    await saisir(t, 'acces:motdepasse', 'secret');
    await bouton(t, 'Déverrouiller', ms: 400);
    await laisser(t);
    expect(find.text('Saisie en cours'), findsOneWidget, reason: 'la modale revient');
    expect(find.text('Douleur abdominale'), findsOneWidget, reason: 'avec sa saisie');
    expect(m.collection(SuiviModales.collectionBrouillons).toutes, isEmpty, reason: 'le brouillon est effacé à la reprise');

    await t.tap(find.byKey(const Key('essai:valider')));
    await laisser(t);
    expect(await o.resultat, 'Douleur abdominale', reason: 'l’écran qui l’avait ouverte reçoit son résultat');
  });

  testWidgets('une autre personne : le brouillon est effacé, la modale tenue pour annulée', (t) async {
    final m = poste();
    final s = SessionPoste.ouverte('reception', horloge: () => auj);
    await monter(t, m, ecran: 'aide-apropos', session: s);
    final o = await ouvrir(t);
    o.ctl.poser('motif', 'Saisie d’un autre');
    s.verrouillerMaintenant('aide-apropos');
    await laisser(t);
    expect(m.collection(SuiviModales.collectionBrouillons).toutes, hasLength(1));

    s.deconnecter();
    await laisser(t);
    expect(m.collection(SuiviModales.collectionBrouillons).toutes, isEmpty);
    expect(await o.resultat, isNull);
    expect(find.text('Saisie en cours'), findsNothing);
  });

  testWidgets('un menu ou un calendrier ouvert est fermé lui aussi', (t) async {
    final m = poste();
    final s = SessionPoste.ouverte('reception', horloge: () => auj);
    await monter(t, m, ecran: 'aide-apropos', session: s);
    final ctx = t.element(find.byType(Scaffold).first);
    showDatePicker(context: ctx, firstDate: DateTime(2020), lastDate: DateTime(2030), initialDate: auj);
    await laisser(t);
    expect(find.byType(DatePickerDialog), findsOneWidget);
    s.verrouillerMaintenant('aide-apropos');
    await laisser(t);
    expect(find.byType(DatePickerDialog), findsNothing);
    expect(verrou, findsOneWidget);
  });
}
