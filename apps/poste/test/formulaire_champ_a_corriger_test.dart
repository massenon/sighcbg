import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/kit/kit.dart';

/// LE CHAMP À CORRIGER (pilotage du 05/12/2026) : le refus générique « Le formulaire comporte des erreurs » nomme le premier champ fautif (dans l'ordre du formulaire)
/// et l'écran défile jusqu'à lui ; un message sans formulaire refusé à l'instant reste tel quel.
void main() {
  ControleurFormulaire ctl() => ControleurFormulaire([
        const ChampDef(nom: 'a', libelle: 'Premier champ'),
        const ChampDef(nom: 'b', libelle: 'Champ obligatoire du milieu', requis: true),
        const ChampDef(nom: 'c', libelle: 'Dernier champ obligatoire', requis: true),
      ]);

  test('le premier champ fautif est celui de l’ordre du formulaire, avec son motif', () {
    final f = ctl();
    expect(f.valider(), isNull);
    expect(f.premiereErreur!.champ.nom, 'b');
    expect(f.premiereErreur!.motif, 'Ce champ est obligatoire.');
    expect(ControleurFormulaire.refusRecent, same(f));
  });

  test('un formulaire valide ne devient pas « refus récent »', () {
    final f = ctl();
    f.poser('b', 'x');
    f.poser('c', 'y');
    ControleurFormulaire.dernierRefus = null;
    expect(f.valider(), isNotNull);
    expect(f.premiereErreur, isNull);
    expect(ControleurFormulaire.refusRecent, isNull);
  });

  testWidgets('le message nomme le champ et l’écran défile jusqu’à lui', (t) async {
    final f = ControleurFormulaire([
      for (var i = 0; i < 30; i++) ChampDef(nom: 'x$i', libelle: 'Champ $i'),
      const ChampDef(nom: 'fin', libelle: 'Champ tout en bas', requis: true),
    ]);
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(builder: (c) {
      ctx = c;
      return SingleChildScrollView(child: SizedBox(width: 800, child: FormulaireSigh(controleur: f)));
    }))));
    expect(find.text('Champ tout en bas *', skipOffstage: true).hitTestable(), findsNothing);
    expect(f.valider(), isNull);
    ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
    await t.pumpAndSettle();
    expect(find.textContaining('À corriger : « Champ tout en bas » — Ce champ est obligatoire.'), findsOneWidget);
    expect(find.byKey(f.cleDe('fin')).hitTestable(), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
  });
}
