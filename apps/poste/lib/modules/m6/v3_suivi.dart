import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'v2_commun.dart';

/// SUIVI DES CESSIONS DE LA PHARMACIE et POINT DU STOCK VALORISÉ À UNE DATE (Direction, 06/12/2026). RG-02 verrouillée : une SEULE valorisation, au PAMP ; ni marge, ni
/// prix de vente, ni « valeur de vente potentielle ». Les règles sont au domaine (`stkTotauxSuiviVentes`, `stkFiltrerLignesVentes`, `stkPointStockALaDate`).

/// Les lignes de MÉDICAMENT des pièces de caisse, à plat, avec leur circuit, leur compagnie, leur dispensateur.
List<Fiche> lignesCessions(Magasin m) {
  final patients = {for (final p in m.collection('patients').actives) p['id']: p};
  final dispParOrd = {for (final d in m.collection('dispensations').actives) d['ordonnanceId']: d['dispensePar']};
  return [
    for (final f in m.collection('factures').actives)
      if (f['proforma'] == null || f['proforma'] == false)
        for (final l in (f['lignes'] as List? ?? const []))
          if (l is Map && '${l['produitId'] ?? ''}'.isNotEmpty)
            () {
              final patient = patients[f['patientId']];
              return <String, Object?>{
                ...l.cast<String, Object?>(),
                '_piece': f['numero'],
                '_date': f['date'],
                '_patient': f['clientLibre'] == true ? 'Client libre' : (f['patient'] ?? ''),
                '_circuit': stkCircuitClient(patient: patient, piece: f),
                '_compagnie': '${f['assureurNom'] ?? f['assureur'] ?? ''}'.isEmpty ? 'Particulier' : '${f['assureurNom'] ?? f['assureur']}',
                '_dispensateur': '${dispParOrd[f['ordonnanceId']] ?? f['dispensateur'] ?? f['caissier'] ?? ''}',
              };
            }()
  ];
}

/// Le suivi des cessions au PAMP : filtres canal (circuit du client) / compagnie / produit / dispensateur / période, totaux Volume brut | Part assureur | Part assuré |
/// Pris en charge M10, tableau exportable.
class SectionSuiviCessions extends StatefulWidget {
  const SectionSuiviCessions({super.key});

  @override
  State<SectionSuiviCessions> createState() => _EtatSuiviCessions();
}

class _EtatSuiviCessions extends State<SectionSuiviCessions> {
  ControleurFormulaire? _f;

  @override
  void dispose() {
    _f?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListenableBuilder(
        listenable: Listenable.merge([m.collection('factures'), m.collection('produits')]),
        builder: (context, _) {
          final toutes = lignesCessions(m);
          _f ??= ControleurFormulaire([
            ChampDef(nom: 'circuit', libelle: 'Client', type: TypeChamp.select, options: [const OptionChamp('', 'Tous'), for (final x in stkCircuitsClient) OptionChamp(x.$1, x.$2)]),
            ChampDef(nom: 'compagnie', libelle: 'Compagnie', type: TypeChamp.select, options: [const OptionChamp('', 'Toutes'), ...optionsDistinctes(toutes, '_compagnie')]),
            ChampDef(nom: 'produit', libelle: 'Produit', type: TypeChamp.select, recherche: true, options: [
              const OptionChamp('', 'Tous'),
              for (final p in trierPar(m.collection('produits').actives, (p) => p['designation'])) OptionChamp('${p['id']}', '${p['designation']}')
            ]),
            ChampDef(nom: 'dispensateur', libelle: 'Dispensateur', type: TypeChamp.select, options: [const OptionChamp('', 'Tous'), ...optionsDistinctes(toutes, '_dispensateur')]),
            const ChampDef(nom: 'du', libelle: 'Du', type: TypeChamp.date),
            const ChampDef(nom: 'au', libelle: 'Au', type: TypeChamp.date),
          ], const {'circuit': '', 'compagnie': '', 'produit': '', 'dispensateur': ''});
          return ListenableBuilder(
              listenable: _f!,
              builder: (context, _) {
                final f = _f!;
                final lignes = stkFiltrerLignesVentes(toutes,
                    circuit: '${f['circuit'] ?? ''}',
                    compagnie: '${f['compagnie'] ?? ''}',
                    produit: '${f['produit'] ?? ''}',
                    dispensateur: '${f['dispensateur'] ?? ''}',
                    du: '${f['du'] ?? ''}',
                    au: '${f['au'] ?? ''}');
                final t = stkTotauxSuiviVentes(lignes, m.collection('produits').actives);
                return CarteSigh(
                    titre: 'Cessions de la pharmacie au PAMP',
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      FormulaireSigh(controleur: f),
                      const SizedBox(height: 12),
                      SyntheseKpisSigh(kpis: [
                        KpiSigh(libelle: 'Volume brut (PAMP)', valeur: money(t.volumeBrut), icone: LucideIcons.package, indice: t.sansCout > 0 ? '${t.sansCout} ligne(s) à valoriser' : null),
                        KpiSigh(libelle: 'Part assureur (pharmacie)', valeur: money(t.partAssureur), icone: LucideIcons.shieldCheck, ton: TonSigh.info),
                        KpiSigh(libelle: 'Part assuré (pharmacie)', valeur: money(t.partAssure), icone: LucideIcons.user, ton: TonSigh.navy),
                        KpiSigh(libelle: 'Pris en charge M10 (pharmacie)', valeur: money(t.prisEnChargeM10), icone: LucideIcons.idCard, ton: TonSigh.succes),
                      ]),
                      const SizedBox(height: 12),
                      TableauSigh(
                        titre: 'Lignes cédées',
                        lignes: lignes,
                        taillePage: 10,
                        triInitial: '_date',
                        sensInitial: 'desc',
                        nomExport: 'cessions-pharmacie',
                        proposerImport: false,
                        messageVide: 'Aucune cession sur ces critères.',
                        colonnes: [
                          ColonneTableau(cle: '_date', libelle: 'Date', texte: (l) => dateV2(l['_date'])),
                          ColonneTableau(cle: '_piece', libelle: 'Pièce', texte: (l) => '${l['_piece'] ?? ''}'),
                          ColonneTableau(cle: '_patient', libelle: 'Client', texte: (l) => '${l['_patient'] ?? ''}'),
                          ColonneTableau(cle: '_circuit', libelle: 'Circuit', texte: (l) => stkLibelleCircuitClient(l['_circuit'])),
                          ColonneTableau(cle: '_compagnie', libelle: 'Compagnie', texte: (l) => '${l['_compagnie']}'),
                          ColonneTableau(cle: 'designation', libelle: 'Produit', texte: (l) => '${l['designation'] ?? ''}'),
                          ColonneTableau(cle: 'quantite', libelle: 'Quantité', droite: true, texte: (l) => nombre(l['quantite'])),
                          ColonneTableau(cle: 'montant', libelle: 'Montant (PAMP)', droite: true, texte: (l) => montantV2(l['montant'])),
                          ColonneTableau(cle: 'partAssureur', libelle: 'Part assureur', droite: true, texte: (l) => montantV2(l['partAssureur'] ?? 0)),
                          ColonneTableau(cle: 'partPatient', libelle: 'Part assuré', droite: true, texte: (l) => montantV2(l['partPatient'] ?? 0)),
                          ColonneTableau(cle: 'partPersonnel', libelle: 'Pris en charge M10', droite: true, texte: (l) => montantV2(l['partPersonnel'] ?? 0)),
                          ColonneTableau(cle: '_dispensateur', libelle: 'Dispensateur', texte: (l) => '${l['_dispensateur']}'),
                        ],
                      ),
                    ]));
              });
        });
  }
}

/// LE POINT DU STOCK VALORISÉ À UNE DATE, au PAMP seul : le stock de chaque article reconstitué à la date choisie, « masquer les nuls », export (état officiel).
class SectionPointStockDate extends StatefulWidget {
  const SectionPointStockDate({super.key});

  @override
  State<SectionPointStockDate> createState() => _EtatPointStockDate();
}

class _EtatPointStockDate extends State<SectionPointStockDate> {
  ControleurFormulaire? _f;

  @override
  void dispose() {
    _f?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    _f ??= ControleurFormulaire([
      const ChampDef(nom: 'date', libelle: 'Stock au', type: TypeChamp.date),
      const ChampDef(nom: 'depot', libelle: 'Dépôt', type: TypeChamp.select, options: [OptionChamp('', 'Gros et détail'), OptionChamp('gros', 'Magasin (gros)'), OptionChamp('detail', 'Pharmacie (détail)')]),
      const ChampDef(nom: 'nuls', libelle: 'Masquer les articles à quantité nulle', type: TypeChamp.case_),
    ], {'date': iso(c.aujourdhui), 'depot': '', 'nuls': true});
    return ListenableBuilder(
        listenable: Listenable.merge([_f!, m.collection('produits'), m.collection('mouvements')]),
        builder: (context, _) {
          final f = _f!;
          final date = '${f['date'] ?? ''}'.isEmpty ? iso(c.aujourdhui) : '${f['date']}';
          final lignes = stkPointStockALaDate(m.collection('produits').actives, m.collection('mouvements').actives, date, depot: '${f['depot'] ?? ''}', masquerNuls: f['nuls'] == true);
          final total = lignes.fold<num>(0, (a, l) => a + (l['valeur'] is num ? l['valeur'] as num : 0));
          final aValoriser = lignes.where((l) => l['valeur'] == null).length;
          final incertains = lignes.where((l) => l['incertain'] == true).length;
          return CarteSigh(
              titre: 'Point du stock valorisé à une date (PAMP)',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                FormulaireSigh(controleur: f),
                const SizedBox(height: 12),
                SyntheseKpisSigh(kpis: [
                  KpiSigh(libelle: 'Articles', valeur: nombre(lignes.length), icone: LucideIcons.package),
                  KpiSigh(libelle: 'Valeur au PAMP', valeur: money(total), icone: LucideIcons.wallet, ton: TonSigh.succes, indice: aValoriser > 0 ? '$aValoriser article(s) à valoriser' : null),
                  KpiSigh(libelle: 'Quantités incertaines', valeur: nombre(incertains), icone: LucideIcons.circleHelp, ton: incertains > 0 ? TonSigh.attention : TonSigh.neutre),
                ]),
                const SizedBox(height: 12),
                TableauSigh(
                  titre: 'État du stock au ${dateV2(date)}',
                  lignes: lignes,
                  taillePage: 15,
                  triInitial: 'designation',
                  nomExport: 'point-stock-$date',
                  proposerImport: false,
                  messageVide: 'Aucun article à cette date.',
                  colonnes: [
                    ColonneTableau(cle: 'code', libelle: 'Code', texte: (l) => '${l['code'] ?? ''}'),
                    ColonneTableau(cle: 'designation', libelle: 'Désignation', texte: (l) => '${l['designation'] ?? ''}'),
                    ColonneTableau(cle: 'unite', libelle: 'Unité', texte: (l) => '${l['unite'] ?? ''}'),
                    ColonneTableau(cle: 'quantite', libelle: 'Quantité', droite: true, texte: (l) => '${nombre(l['quantite'])}${l['incertain'] == true ? ' (incertaine)' : ''}'),
                    ColonneTableau(cle: 'pamp', libelle: 'PAMP', droite: true, texte: (l) => montantV2(l['pamp'])),
                    ColonneTableau(cle: 'valeur', libelle: 'Valeur', droite: true, texte: (l) => montantV2(l['valeur'])),
                  ],
                ),
              ]));
        });
  }
}
