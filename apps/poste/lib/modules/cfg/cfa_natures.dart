import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'cfa_commun.dart';
import 'cfa_versements.dart';

/// `cfg-natures-facture` — « Natures de facture » : la liste des natures proposées à l'émission, administrable. En ajouter une la rend IMMÉDIATEMENT
/// disponible à l'émission, sans intervention sur le logiciel (l'option « Ajouter » demandée par la Direction). Archivage annulable (RG-14).
class EcranNaturesFacture extends StatelessWidget with EcranMaquette {
  const EcranNaturesFacture({super.key});
  @override
  String get titre => 'Natures de facture';
  @override
  String get description => 'Liste des natures proposées à l’émission d’une facture, administrable par la clinique.';
  @override
  String get regle =>
      'La caisse choisit la nature d’une facture dans cette liste. En ajouter une ici la rend immédiatement disponible à l’émission, sans intervention sur le logiciel — c’est l’option « Ajouter » demandée par la Direction.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      ...actionsImporter(context, 'natures-facture'),
      BoutonSigh(libelle: 'Émettre une facture', icone: LucideIcons.receipt, onPressed: () => c.aller('m8-facturation')),
      BoutonSigh(libelle: 'Tarifs et prix', icone: LucideIcons.tag, variante: VarianteBouton.secondaire, onPressed: () => c.aller('cfg-tarifs')),
    ];
  }

  @override
  Widget build(BuildContext context) => OngletsSigh(onglets: [
        OngletDef(id: 'natures', libelle: 'Natures de facture', construire: _natures),
        // Les natures FISCALES (Configuration v2, 07/12/2026) : ce qui passe ou non par la MECeF, avec le préfixe et le compteur de chacune.
        OngletDef(id: 'natures-fiscales', libelle: 'Natures fiscales', construire: _naturesFiscales),
        // Le règlement en plusieurs versements (Direction, 20/11/2026) : ses deux paramètres, sous le geste réservé `versement_regler`.
        OngletDef(id: 'types-versement', libelle: 'Types de versement', construire: cfaOngletTypesVersement),
        OngletDef(id: 'modalites-versement', libelle: 'Modalités de versement', construire: cfaOngletModalitesVersement),
      ]);

  Widget _natures(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('naturesFacture');
    final secteurs = cfaSecteursActivite();
    return ListenableBuilder(
        listenable: col,
        builder: (ctx, _) {
          final rows = col.actives;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            cfaLectureSeule(c),
            cfaKpis(cfaKpisNatures(natures: rows.length, secteurs: cfaDistincts(rows, 'secteur').length, archivees: col.archivees.length)),
            const SizedBox(height: 16),
            CfaTableau(
              collection: 'naturesFacture',
              titre: 'Natures proposées à l’émission',
              entite: 'Nature',
              libelleNouveau: 'Nouveau',
              titreCreation: 'Nouvelle nature de facture',
              prefixeId: 'NAT',
              taillePage: 20,
              triInitial: 'ordre',
              nomExport: 'natures-facture',
              filtres: [FiltreTableau(nom: 'secteur', libelle: 'Secteur', options: [for (final s in cfaDistincts(rows, 'secteur')) OptionChamp(s)])],
              colonnes: [
                ColonneTableau(cle: 'code', libelle: 'Code', sansCoupure: true, texte: (n) => '${n['code'] ?? ''}', rendu: (_, n) => cfaCode(n['code'])),
                ColonneTableau(cle: 'libelle', libelle: 'Nature', texte: (n) => '${n['libelle'] ?? ''}', rendu: (_, n) => cfaGras('${n['libelle'] ?? ''}')),
                ColonneTableau(cle: 'secteur', libelle: 'Secteur émetteur', texte: (n) => '${n['secteur'] ?? ''}', rendu: (_, n) => BadgeSigh('${n['secteur'] ?? ''}', ton: TonSigh.navy)),
                ColonneTableau(
                    cle: 'source',
                    libelle: 'Origine',
                    texte: (n) => cfaOuTiret(n['source']),
                    rendu: (_, n) => Text(cfaOuTiret(n['source']), style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500))),
              ],
              champs: (e) => [
                const ChampDef(nom: 'libelle', libelle: 'Nature de la facture', requis: true, col: ColChamp.plein),
                const ChampDef(nom: 'code', libelle: 'Code', aide: 'Quatre lettres, laisser vide pour une attribution automatique.'),
                ChampDef(nom: 'secteur', libelle: 'Secteur émetteur', type: TypeChamp.select, requis: secteurs.isNotEmpty, aide: secteurs.isEmpty ? 'Aucun secteur d’activité n’est défini : la nature s’enregistre sans secteur.' : null, options: [for (final s in secteurs) OptionChamp(s)]),
                const ChampDef(nom: 'source', libelle: 'Origine', col: ColChamp.plein),
              ],
              valeursInitiales: () => {'secteur': secteurs.isEmpty ? '' : secteurs.first, 'source': 'Décision de la Direction'},
              // Règle « sigle unique » : le code de quatre lettres (saisi ou attribué) est comparé à toutes les natures, archivées comprises.
              sigle: const SigleUnique(champ: 'code', champLibelle: 'libelle', champsSens: ['secteur'], entite: 'nature de facture'),
              fiche: (s, e) => e == null ? cfaFicheNature(s, col.toutes.length) : {...s},
            ),
          ]);
        });
  }

  /// L'onglet « Natures fiscales » : six natures, leur traitement MECeF (type e-MCF, ou « Non fiscalisé »), leur préfixe, leur compteur et leur prochain numéro, lus du référentiel
  /// de numérotation et des pièces émises. Il ne change AUCUNE règle de normalisation (décisions du 06/12/2026) ; le préfixe se règle à « Numérotation des pièces ».
  Widget _naturesFiscales(BuildContext context) {
    final c = ContexteEcran.of(context);
    final jour = tarIso(c.aujourdhui);
    final lignes = [
      for (final n in naturesFiscales)
        () {
          final e = etatNatureFiscale(n, jour, [for (final f in c.magasin.collection(n.collection).toutes) f[Numerotation.serie(n.serie, date: jour).champ]]);
          return <String, Object?>{
            'id': n.code,
            'libelle': n.libelle,
            'mecef': n.normalisee ? 'Normalisée (${n.typeDgi})' : (n.mention ?? 'Non normalisée'),
            'normalisee': n.normalisee,
            'prefixe': e.prefixe,
            'format': e.format,
            'compteur': e.compteur,
            'prochain': e.prochain,
            'regle': n.regle,
          };
        }()
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const NoteSigh(
          'Avec MECeF : la facture de vente (FV), l’avoir (FA), la facture à un tiers payeur (FV avec acheteur). La pro-forma n’est jamais normalisée. Sans MECeF, mention « Non fiscalisé » : le relevé récapitulatif de créances d’assurance et le bon de prise en charge du personnel (M10). Le préfixe se règle à « Fiscalité > Numérotation des pièces » (version datée).',
          icone: LucideIcons.info),
      const SizedBox(height: 16),
      TableauSigh(
        key: const Key('cfa:natures-fiscales'),
        lignes: lignes,
        taillePage: 10,
        nomExport: 'natures-fiscales',
        colonnes: [
          ColonneTableau(cle: 'libelle', libelle: 'Nature', texte: (l) => '${l['libelle']}', rendu: (_, l) => cfaGras('${l['libelle']}')),
          ColonneTableau(
              cle: 'mecef',
              libelle: 'MECeF',
              texte: (l) => '${l['mecef']}',
              rendu: (_, l) => BadgeSigh('${l['mecef']}', ton: l['normalisee'] == true ? TonSigh.navy : TonSigh.neutre)),
          ColonneTableau(cle: 'prefixe', libelle: 'Préfixe', sansCoupure: true, rendu: (_, l) => cfaCode(l['prefixe'])),
          ColonneTableau(cle: 'format', libelle: 'Format', sansCoupure: true, rendu: (_, l) => cfaCode(l['format'])),
          ColonneTableau(cle: 'compteur', libelle: 'Compteur', droite: true, texte: (l) => '${l['compteur']}'),
          ColonneTableau(cle: 'prochain', libelle: 'Prochain numéro', sansCoupure: true, rendu: (_, l) => cfaCode(l['prochain'])),
          ColonneTableau(cle: 'regle', libelle: 'Règle appliquée', texte: (l) => '${l['regle']}'),
        ],
      ),
    ]);
  }
}
