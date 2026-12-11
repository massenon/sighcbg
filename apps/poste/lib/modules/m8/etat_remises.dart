import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';

/// L'ÉTAT DES REMISES ACCORDÉES (Direction, 08/12/2026) : chaque pièce émise qui porte une remise, sa date, son patient, l'agent qui l'a accordée, son motif, son montant,
/// le brut et le validateur au-delà du plafond. Filtres : période (du, au), agent, motif ; « Exporter » et « Imprimer » sont ceux du tableau commun (gestes réservés).
/// Lecture seule : la source est le registre des factures (`etatRemisesAccordees`, domaine), rien n'est recalculé ici. Ouvert depuis « Recettes par période ».
void ouvrirEtatRemises(BuildContext context) {
  final c = ContexteEcran.of(context);
  final factures = c.magasin.collection('factures').actives;
  final tous = etatRemisesAccordees(factures);
  final f = ControleurFormulaire([
    const ChampDef(nom: 'du', libelle: 'Du', type: TypeChamp.date, col: ColChamp.tiers),
    const ChampDef(nom: 'au', libelle: 'Au', type: TypeChamp.date, col: ColChamp.tiers),
    ChampDef(nom: 'agent', libelle: 'Agent', type: TypeChamp.select, col: ColChamp.tiers, options: [
      const OptionChamp('', 'Tous les agents'),
      for (final a in {for (final r in tous) if (r.agent.isNotEmpty) r.agent}) OptionChamp(a),
    ]),
    const ChampDef(nom: 'motif', libelle: 'Motif (contient)', col: ColChamp.plein),
  ], const {'du': '', 'au': '', 'agent': '', 'motif': ''});
  afficherModale<void>(context,
      titre: 'Remises accordées',
      sousTitre: 'Pièces émises portant une remise (montant, motif, auteur, validation)',
      taille: TailleModale.xl,
      corps: ListenableBuilder(
          listenable: f,
          builder: (context, _) {
            final lignes = etatRemisesAccordees(factures,
                du: '${f['du'] ?? ''}'.trim(), au: '${f['au'] ?? ''}'.trim(), agent: '${f['agent'] ?? ''}', motif: '${f['motif'] ?? ''}'.trim());
            final total = lignes.fold<num>(0, (a, r) => a + r.montant);
            return Column(key: const Key('remises:etat'), crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              FormulaireSigh(controleur: f),
              const SizedBox(height: 12),
              DescListeSigh([('Pièces remisées', nombre(lignes.length)), ('Total des remises', money(total))], key: const Key('remises:total')),
              const SizedBox(height: 12),
              TableauSigh(
                nomExport: 'remises-accordees',
                titre: 'Remises accordées',
                lignes: [for (final r in lignes) r.toJson()],
                taillePage: 12,
                messageVide: 'Aucune remise accordée sur cette période.',
                colonnes: [
                  ColonneTableau(cle: 'date', libelle: 'Date', texte: (r) => DateTime.tryParse('${r['date']}') == null ? '${r['date']}' : dateFR(DateTime.parse('${r['date']}'))),
                  const ColonneTableau(cle: 'numero', libelle: 'Pièce'),
                  const ColonneTableau(cle: 'patient', libelle: 'Patient'),
                  const ColonneTableau(cle: 'agent', libelle: 'Accordée par'),
                  const ColonneTableau(cle: 'motif', libelle: 'Motif'),
                  ColonneTableau(cle: 'brut', libelle: 'Brut', droite: true, texte: (r) => money(r['brut']), valeurExport: (r) => r['brut']),
                  ColonneTableau(cle: 'montant', libelle: 'Remise', droite: true, texte: (r) => money(r['montant']), valeurExport: (r) => r['montant']),
                  ColonneTableau(cle: 'autorisePar', libelle: 'Validée par', texte: (r) => '${r['autorisePar'] ?? ''}'.isEmpty ? '—' : '${r['autorisePar']}'),
                ],
              ),
            ]);
          }),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Fermer', icone: LucideIcons.x, variante: VarianteBouton.secondaire, onPressed: fermer),
          ]);
}
