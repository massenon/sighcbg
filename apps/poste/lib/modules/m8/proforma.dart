import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/facture_sortie_poste.dart';
import '../../donnees/lecture_factures_poste.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/filtres_tableau_bord.dart';
import '../pil/pil_filtres_stats.dart' show pilChampChoix;
import 'commun.dart';
import 'factures.dart';
import 'filtres_caisse.dart';
import 'impression.dart';

/// `m8-proforma` — estimations remises avant réalisation des prestations. AUCUNE valeur fiscale : ni justificatif comptable, ni MECeF.
class EcranProforma extends StatelessWidget with EcranMaquette {
  const EcranProforma({super.key});

  @override
  String get description =>
      'Estimations remises au patient ou à l’assureur avant réalisation des prestations.';

  @override
  String get regle =>
      'La facture pro-forma n’a aucune valeur fiscale : elle ne peut ni servir de justificatif comptable ni être transmise au dispositif MECeF.';

  /// La pro-forma peut-elle être convertie d'un clic ? Il faut le droit d'écrire, un patient AU RÉPERTOIRE (un client libre se ressaisit) et des lignes.
  static bool convertible(ContexteEcran c, Fiche f) =>
      c.droit.editer &&
      f['convertieEn'] == null &&
      (f['lignes'] as List? ?? const []).isNotEmpty &&
      c.magasin.collection('patients').actives.any((p) => '${p['id']}' == '${f['patientId']}');

  /// CONVERTIR EN FACTURE (06/12/2026) : dépose le patient et les lignes de la pro-forma pour « Nouvelle facture » (le même dépôt que les sorties d'hospitalisation et les
  /// fins de prise en charge) puis l'ouvre préremplie. RIEN n'est émis ici : la facture naît quand le caissier la valide, avec ses prix et sa prise en charge du jour.
  /// La pro-forma reste telle quelle (RG-14).
  static void convertir(ContexteEcran c, Fiche f) {
    const reglement = {'statutPaiement', 'payeLe', 'payePar', 'montantRegle', 'serviceLigne'};
    // La nature : « Nouvelle facture » la lit par le type de prise en charge du dépôt ; on lui passe celui dont la nature de facture est celle de la pro-forma, s'il existe.
    final codeNature = c.magasin.collection('naturesFacture').actives.where((x) => '${x['libelle']}' == '${f['type']}').map((x) => '${x['code']}').firstOrNull;
    final service = hosTypesPriseEnCharge.where((t) => t.natureFacture == codeNature).map((t) => t.code).firstOrNull;
    FactureSortiePoste.enAttente.value = {
      'patientId': f['patientId'],
      'admissionId': null,
      'origine': 'proforma',
      'proformaId': f['id'],
      'proformaNumero': f['numero'],
      'nature': f['type'],
      'service': service,
      'lignes': [
        for (final l in (f['lignes'] as List))
          if (l is Map) {for (final e in l.entries) if (!reglement.contains(e.key)) '${e.key}': e.value}
      ],
    };
    c.magasin.journaliser('Conversion d’une pro-forma en facture (ouverture)', 'M8', 'Facture pro-forma', '${f['numero']}', null, {'patient': f['patient']});
    c.aller('m8-facturation');
  }

  /// Une pièce de la série des pro-forma.
  static bool _estProforma(Fiche f) => f['proforma'] == true || numeroDeLaSerie('caisse.proformas', f['numero']);

  /// L'agent qui a établi la pro-forma (auteur de la fiche) ; une pièce sans auteur n'en a pas.
  static String _etabliePar(Fiche f) => '${f['_creePar'] ?? f['utilisateur'] ?? ''}'.trim();

  /// FILTRES AVANCÉS (Direction, 08/12/2026) : période, patient, agent qui l'a établie, assureur, service, nature, converti / non converti, fourchette de montant. Une
  /// pro-forma n'est jamais réglée : ni mode de règlement ni statut de règlement ne s'y appliquent (axes non offerts) ; « converti / non converti » en tient lieu.
  List<ChampDef?> _axes(ContexteEcran c) {
    final mg = c.magasin;
    final lecteur = lecteurFactures(mg);
    final pf = [for (final f in mg.collection('factures').toutes) if (_estProforma(f)) f];
    return [
      tbTexte('patient', 'Patient (nom ou dossier)'),
      tbChoix('etabliePar', 'Établie par', 'Tous les agents', [for (final f in pf) _etabliePar(f)]),
      axeAssureurCaisse(mg, pf),
      tbChoix('service', 'Service', 'Tous les services', [for (final f in pf) ...lecteur.servicesDeFacture(f)], etiquette: libelleAxeFacture),
      tbChoix('nature', 'Nature', 'Toutes les natures', tbDistincts(pf, 'type')),
      pilChampChoix('converti', 'Conversion', 'Converties et non converties', const ['oui', 'non'], etiquette: (v) => v == 'oui' ? 'Converties en facture' : 'Non converties'),
      ...axesMontantCaisse(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('factures');
    return FiltresTableauBord(
      nom: 'proforma',
      titre: 'Factures pro-forma',
      ecoute: col,
      axes: _axes,
      construire: (context, fl, sortie) => ListenableBuilder(
      listenable: col,
      builder: (context, _) {
        final toutes = col.actives;
        final lecteur = lecteurFactures(c.magasin);
        final filtre = FiltreFactures(du: fl.du, au: fl.au, patient: fl['patient'], assureur: fl['assureur'], service: fl['service'], nature: fl['nature']);
        final rows = [
          for (final f in toutes)
            if (_estProforma(f) &&
                lecteur.retient(f, filtre) &&
                fl.egal('etabliePar', _etabliePar(f)) &&
                (fl['converti'].isEmpty || (f['convertieEn'] != null) == (fl['converti'] == 'oui')) &&
                dansFourchetteMontant(fl, f['montantTTC']))
              f
        ];
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KpiGrilleSigh(kpis: sortie.kpis([
                KpiSigh(
                    libelle: 'Pro-forma établies',
                    valeur: nombre(rows.length),
                    icone: LucideIcons.fileText),
                KpiSigh(
                    libelle: 'Montant estimé',
                    valeur: money(
                        rows.fold<num>(0, (a, r) => a + n(r['montantTTC']))),
                    icone: LucideIcons.calculator,
                    ton: TonSigh.info),
                KpiSigh(
                    libelle: 'Converties en facture',
                    valeur: nombre(rows.where((r) => r['convertieEn'] != null).length),
                    icone: LucideIcons.fileCheck2,
                    ton: TonSigh.succes),
                KpiSigh(
                    libelle: 'Factures normalisées',
                    valeur: nombre(toutes.where((f) => !_estProforma(f)).length),
                    icone: LucideIcons.fileBadge,
                    ton: TonSigh.neutre),
              ])),
              const SizedBox(height: 16),
              TableauSigh(
                titre: 'Factures pro-forma',
                colonnes: [
                  colNumero,
                  colDate,
                  colPatient,
                  ColonneTableau(
                      cle: 'type',
                      libelle: 'Nature',
                      rendu: (_, f) =>
                          BadgeSigh('${f['type'] ?? ''}', ton: TonSigh.navy),
                      texte: (f) => '${f['type'] ?? ''}'),
                  colMontant,
                ],
                lignes: rows,
                triInitial: 'date',
                sensInitial: 'desc',
                nomExport: 'proforma',
                messageVide: 'Aucune facture pro-forma établie.',
                indiceVide:
                    'Les pro-forma se créent depuis l’écran « Nouvelle facture ».',
                alClicLigne: (f) => afficherTiroir<void>(context,
                    titre: '${f['numero']}',
                    sousTitre: '${f['patient'] ?? ''}',
                    corps: detailFacture(f),
                    pied: (fermer) => [
                          if (convertible(c, f))
                            BoutonSigh(
                                key: const Key('proforma:convertir:tiroir'),
                                libelle: 'Convertir en facture',
                                icone: LucideIcons.fileCheck2,
                                variante: VarianteBouton.secondaire,
                                onPressed: () {
                                  fermer();
                                  convertir(c, f);
                                }),
                          BoutonSigh(
                              libelle: 'Imprimer',
                              icone: LucideIcons.printer,
                              onPressed: () =>
                                  imprimerFacture(context, f, proforma: true))
                        ]),
                actionsLigne: (ctx, f) => [
                  // Une conversion ouvre une ÉCRITURE : la commande est absente sans le droit d'éditer, pour un client libre ou une pro-forma sans ligne.
                  if (convertible(c, f))
                    BoutonSigh(
                        key: Key('proforma:convertir:${f['id']}'),
                        libelle: 'Convertir en facture',
                        icone: LucideIcons.fileCheck2,
                        taille: TailleBouton.sm,
                        variante: VarianteBouton.secondaire,
                        onPressed: () => convertir(c, f)),
                  BoutonIcone(
                      icone: LucideIcons.printer,
                      libelle: 'Imprimer',
                      onPressed: () => imprimerFacture(ctx, f, proforma: true))
                ],
                actions: [
                  if (c.droit.editer)
                    BoutonSigh(
                        libelle: 'Nouvelle pro-forma',
                        icone: LucideIcons.plus,
                        taille: TailleBouton.sm,
                        onPressed: () => c.aller('m8-facturation')),
                ],
              ),
            ]);
      },
    ),
    );
  }
}
