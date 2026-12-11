import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'm14_aide.dart';

/// Boutons du héros en double (utilisateur, 11/12/2026) : « Assurance du personnel » deux fois sur « Contrats », « Fiche employé », « Fiches de poste » ;
/// « Nouvelle facture » et « Facturation » sur les écrans de la rangée « Encaissements & caisse ». Le héros propose désormais les voisins de la rangée de l'écran,
/// et jamais deux fois le même intitulé.
void main() {
  List<String> libellesHeros(WidgetTester t) {
    final enTete = find.byWidgetPredicate((w) => w is BoutonSigh && w.variante == VarianteBouton.secondaire);
    return [for (final b in t.widgetList<BoutonSigh>(enTete)) b.libelle];
  }

  for (final ecran in ['m10-contrats', 'm10-employe-profil', 'm10-fiches-poste', 'm8-paiements', 'm8-file-encaissement']) {
    casM14('$ecran : aucun bouton du héros en double', (t) async {
      await ouvrirM14(t, magasinM14(), ecran);
      final heros = [
        for (final w in t.widgetList<BoutonSigh>(find.byType(BoutonSigh)))
          if (w.key is ValueKey<String> && '${(w.key as ValueKey<String>).value}'.startsWith('heros:')) w.libelle
      ];
      // Le héros est en tête de page : ses (au plus trois) boutons secondaires précèdent ceux des filtres et du tableau.
      final tous = libellesHeros(t).take(3).toList();
      expect(tous.toSet().length, tous.length, reason: 'doublon dans $tous ($heros)');
      expect(tous.where((l) => l == 'Assurance du personnel').length, lessThanOrEqualTo(1));
    });
  }
}
