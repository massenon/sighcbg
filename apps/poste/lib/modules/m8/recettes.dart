import 'dart:convert' show utf8;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/lecture_factures_poste.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'commun.dart';
import 'etat_remises.dart';

DateTime _jour(String s) {
  final d = DateTime.tryParse(s);
  return d == null ? DateTime(1970) : DateTime(d.year, d.month, d.day);
}

/// `m8-recettes` — recettes ENCAISSÉES par journée, semaine, mois, trimestre, semestre ou année, ou sur une plage libre. Calculées depuis les
/// factures : elles ne se saisissent pas ; le facturé non réglé figure à part.
class EcranRecettes extends StatefulWidget with EcranMaquette {
  const EcranRecettes({super.key});

  @override
  String get description =>
      'Recettes encaissées par journée, semaine, mois, trimestre, semestre ou année, avec plage libre.';

  @override
  String get regle =>
      'Les recettes sont calculées depuis les encaissements : elles ne se saisissent pas. Une recette ne compte que ce qui est réellement entré en caisse — le facturé non réglé figure à part.';

  @override
  String get titre => 'Recettes par période';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      BoutonSigh(
          libelle: 'Opérations de caisse',
          icone: LucideIcons.scrollText,
          variante: VarianteBouton.secondaire,
          onPressed: () => c.aller('m8-operations')),
      BoutonSigh(
          libelle: 'État de caisse journalier',
          icone: LucideIcons.calculator,
          variante: VarianteBouton.secondaire,
          onPressed: () => c.aller('m8-caisse')),
      // PRISE EN CHARGE DU PERSONNEL (Direction, 06/12/2026) : hors recettes et hors comptabilité, elle se lit à son état.
      if (c.ouvre?.call('m8-prises-en-charge-personnel') ?? true)
        BoutonSigh(
            key: const Key('recettes:pec-personnel'),
            libelle: 'Prises en charge du personnel',
            icone: LucideIcons.heartHandshake,
            variante: VarianteBouton.secondaire,
            onPressed: () => c.aller('m8-prises-en-charge-personnel')),
      // L'ÉTAT DES REMISES ACCORDÉES (Direction, 08/12/2026) : période, agent, motif, montant ; lecture seule.
      BoutonSigh(
          key: const Key('recettes:remises'),
          libelle: 'Remises accordées',
          icone: LucideIcons.percent,
          variante: VarianteBouton.secondaire,
          onPressed: () => ouvrirEtatRemises(context)),
    ];
  }

  @override
  State<EcranRecettes> createState() => _EcranRecettesState();
}

class _EcranRecettesState extends State<EcranRecettes> {
  ControleurFormulaire? _f;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_f == null) {
      final auj = ContexteEcran.of(context).aujourdhui;
      _f = ControleurFormulaire([
        ChampDef(
            nom: 'periode',
            libelle: 'Périodicité',
            type: TypeChamp.select,
            col: ColChamp.tiers,
            options: [for (final p in periodes) OptionChamp(p.id, p.label)]),
        const ChampDef(
            nom: 'du',
            libelle: 'Du',
            type: TypeChamp.date,
            col: ColChamp.tiers),
        const ChampDef(
            nom: 'au',
            libelle: 'Au',
            type: TypeChamp.date,
            col: ColChamp.tiers),
        const ChampDef(
            nom: 'libre',
            libelle: 'Plage de dates libre',
            type: TypeChamp.case_),
      ], {
        'periode': 'jour',
        'du': iso(ajouterJours(auj, -29)),
        'au': iso(auj),
        'libre': false
      })
        ..addListener(() => setState(() {}));
    }
  }

  Bornes _plage() {
    final f = _f!;
    if (f['libre'] == true)
      return bornesLibres(_jour('${f['du']}'), _jour('${f['au']}'));
    return bornes('${f['periode']}', _jour('${f['au']}'));
  }

  /// Découpage de la plage en tranches selon la périodicité (la plage libre choisit son pas selon l'étendue).
  List<Bornes> _tranches(Bornes p) {
    var pas = periodes.firstWhere((x) => x.id == _f!['periode']).jours;
    if (_f!['libre'] == true) {
      final jours = joursEntre(p.debut, p.fin) + 1;
      pas = jours > 180 ? 30 : (jours > 45 ? 7 : 1);
    }
    final out = <Bornes>[];
    var curseur = p.debut;
    while (!curseur.isAfter(p.fin) && out.length <= 400) {
      var fin = ajouterJours(curseur, pas - 1);
      if (fin.isAfter(p.fin)) fin = p.fin;
      out.add(Bornes(curseur, fin, '', pas));
      curseur = ajouterJours(fin, 1);
    }
    return out;
  }

  String _lib(Bornes t) =>
      dateFR(t.debut) +
      (iso(t.debut) == iso(t.fin) ? '' : ' → ${dateFR(t.fin)}');

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('factures');
    return ListenableBuilder(
      listenable: Listenable.merge([col, c.magasin.collection(colVersements), c.magasin.collection(colSessionsCaisse)]),
      builder: (context, _) {
        final f = _f!;
        final libre = f['libre'] == true;
        final p = _plage();
        // LA VENTILATION DES RECETTES de la période (06/12/2026) : par service, par type de vente, par caissier. Elle lit les TRANSACTIONS datées dans la période
        // (une recette est ce qui est entré en caisse ce jour-là, quelle que soit la date de la facture).
        final recettes = ventilerRecettes([
          for (final t in journalTransactions(
              factures: col.actives,
              versements: c.magasin.collection(colVersements).toutes,
              typesFiches: c.magasin.collection(colTypesVersement).toutes,
              sessionsCaisse: c.magasin.collection(colSessionsCaisse).toutes,
              libelleRepli: modeLabel))
            if (dansBornes(_jour(t.date), p)) t
        ], factures: col.actives, lecteur: lecteurFactures(c.magasin));
        final toutes = col.actives;
        List<Fiche> dans(Bornes b) => [
              for (final x in toutes)
                if (dansBornes(_jour('${x['date']}'), b)) x
            ];
        num som(Iterable<Fiche> r, String k) =>
            r.fold<num>(0, (a, x) => a + n(x[k]));
        final pp = dans(p);
        final encaisse = som(pp, 'montantPaye'),
            facture = chiffreAffairesImpute(pp);
        final lignes = [
          for (final t in _tranches(p))
            () {
              final r = dans(t);
              return <String, Object?>{
                'periode': _lib(t),
                'debut': iso(t.debut),
                'pieces': r.length,
                'facture': chiffreAffairesImpute(r),
                'encaisse': som(r, 'montantPaye'),
                'reliquat': som(r, 'reliquat'),
                'assureur': som(r, 'partAssurance')
              };
            }()
        ];
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CarteSigh(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    FormulaireSigh(controleur: f),
                    const SizedBox(height: 12),
                    Align(
                        alignment: Alignment.centerRight,
                        child: Wrap(spacing: 8, runSpacing: 8, children: [
                          // L'export d'écritures suit le geste réservé « Exporter » : sans lui, la commande est absente.
                          if (peutExporterTableau(c))
                            BoutonSigh(
                                key: const Key('recettes:export-ecritures'),
                                libelle: 'Exporter les écritures (CSV)',
                                icone: LucideIcons.download,
                                variante: VarianteBouton.secondaire,
                                onPressed: () => _exporterEcritures(context, p)),
                          BoutonSigh(
                              libelle: 'Éditer l’état',
                              icone: LucideIcons.printer,
                              onPressed: () =>
                                  _imprimer(context, p, pp, lignes, libre, recettes)),
                        ])),
                  ])),
              const SizedBox(height: 16),
              KpiGrilleSigh(kpis: [
                KpiSigh(
                    libelle: 'Recette encaissée',
                    valeur: money(encaisse),
                    icone: LucideIcons.banknote,
                    ton: TonSigh.succes,
                    indice: '${dateFR(p.debut)} → ${dateFR(p.fin)}'),
                KpiSigh(
                    libelle: 'Montant facturé',
                    valeur: money(facture),
                    icone: LucideIcons.receipt),
                KpiSigh(
                    libelle: 'Reste à encaisser',
                    valeur: money(som(pp, 'reliquat')),
                    icone: LucideIcons.hourglass,
                    ton: TonSigh.attention),
                KpiSigh(
                    libelle: 'Taux de recouvrement',
                    valeur: facture != 0
                        ? '${(encaisse * 100 / facture).round()} %'
                        : '—',
                    icone: LucideIcons.percent,
                    ton: TonSigh.info),
              ]),
              if (lignes.length > 1) ...[
                const SizedBox(height: 16),
                CarteSigh(
                    titre: 'Évolution des encaissements',
                    child: GraphiqueLigne(etiquettes: [
                      for (final l in lignes) '${l['periode']}'
                    ], series: [
                      SerieGraphique('Encaissé',
                          [for (final l in lignes) l['encaisse'] as num]),
                      SerieGraphique('Facturé',
                          [for (final l in lignes) l['facture'] as num]),
                    ])),
              ],
              const SizedBox(height: 16),
              LayoutBuilder(builder: (_, cs) {
                final cartes = [
                  for (final (titre, entete, l, cle) in [
                    ('Recettes par service', 'Service', recettes.parService, 'service'),
                    ('Recettes par type de vente', 'Type de vente', recettes.parTypeVente, 'vente'),
                    ('Recettes par caissier', 'Caissier', recettes.parCaissier, 'caissier'),
                  ])
                    CarteSigh(
                        key: Key('recettes:ventilation:$cle'),
                        titre: titre,
                        sansRemplissage: true,
                        child: MiniTableauSigh(vide: 'Aucun encaissement sur la période.', colonnes: [
                          ColonneMini(entete, (r) => '${r['k']}'),
                          ColonneMini('Encaissé', (r) => m(r['v']), droite: true),
                        ], lignes: [
                          for (final x in l) {'k': _axe(x.cle), 'v': x.montant}
                        ]))
                ];
                if (cs.maxWidth < 1100) {
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final (i, x) in cartes.indexed) ...[if (i > 0) const SizedBox(height: 16), x]
                  ]);
                }
                return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final (i, x) in cartes.indexed) ...[if (i > 0) const SizedBox(width: 16), Expanded(child: x)]
                ]);
              }),
              const SizedBox(height: 16),
              TableauSigh(
                titre:
                    'Recettes — ${libre ? 'plage libre' : p.label.toLowerCase()}',
                lignes: lignes,
                taillePage: 20,
                triInitial: 'debut',
                sensInitial: 'desc',
                nomExport: 'recettes',
                messageVide: 'Aucune recette sur la période.',
                colonnes: [
                  const ColonneTableau(
                      cle: 'periode', libelle: 'Période', sansCoupure: true),
                  const ColonneTableau(
                      cle: 'pieces', libelle: 'Pièces', droite: true),
                  ColonneTableau(
                      cle: 'facture',
                      libelle: 'Facturé',
                      droite: true,
                      texte: (l) => m(l['facture'])),
                  ColonneTableau(
                      cle: 'assureur',
                      libelle: 'Dont part assureur',
                      droite: true,
                      texte: (l) => m(l['assureur'])),
                  ColonneTableau(
                      cle: 'encaisse',
                      libelle: 'Encaissé',
                      droite: true,
                      texte: (l) => m(l['encaisse']),
                      rendu: (_, l) => Text(m(l['encaisse']),
                          style: const TextStyle(
                              color: JetonsShell.success700,
                              fontSize: 14,
                              height: 20 / 14,
                              fontWeight: FontWeight.w600))),
                  ColonneTableau(
                      cle: 'reliquat',
                      libelle: 'Reste à encaisser',
                      droite: true,
                      texte: (l) => m(l['reliquat'])),
                ],
              ),
            ]);
      },
    );
  }

  /// Le libellé d'une clé de ventilation : « Non renseigné » pour ce qui ne se déduit pas, « Comptant » / « Assurance » pour le type de vente.
  static String _axe(String k) => switch (k) {
        cleAxeNonRenseigne => libelleAxeNonRenseigne,
        typeVenteComptant => 'Comptant',
        typeVenteAssurance => 'Assurance',
        _ => k,
      };

  /// L'EXPORT CSV D'ÉCRITURES, GÉNÉRIQUE ET PARAMÉTRABLE : les écritures de la période (tous journaux, ou un seul), colonnes, séparateur, format de date et décimale
  /// CHOISIS. Ce n'est PAS le format d'un logiciel : « format Sage Saari à valider par le comptable », dit à l'écran et au journal.
  void _exporterEcritures(BuildContext ctx, Bornes p) {
    final c = ContexteEcran.of(ctx);
    final toutes = [
      for (final e in c.magasin.collection('ecritures').actives)
        if (dansBornes(_jour('${e['date']}'), p)) e
    ];
    final journaux = {for (final e in toutes) '${e['journal'] ?? ''}'}.where((j) => j.isNotEmpty).toList()..sort();
    final form = ControleurFormulaire([
      ChampDef(nom: 'journal', libelle: 'Journal', type: TypeChamp.select, sansPreselection: true, col: ColChamp.tiers, indicatif: 'Tous les journaux', options: [for (final j in journaux) OptionChamp(j)]),
      const ChampDef(nom: 'separateur', libelle: 'Séparateur', type: TypeChamp.select, col: ColChamp.tiers, options: [OptionChamp(';', 'Point-virgule'), OptionChamp(',', 'Virgule'), OptionChamp('\t', 'Tabulation')]),
      ChampDef(nom: 'formatDate', libelle: 'Format de date', type: TypeChamp.select, col: ColChamp.tiers, options: [for (final x in formatsDateExportEcritures) OptionChamp(x.$1, '${x.$1} (${x.$2})')]),
      const ChampDef(nom: 'decimale', libelle: 'Séparateur décimal', type: TypeChamp.select, col: ColChamp.tiers, options: [OptionChamp(',', 'Virgule'), OptionChamp('.', 'Point')]),
      const ChampDef(nom: 'entete', libelle: 'Première ligne d’intitulés', type: TypeChamp.case_, col: ColChamp.tiers),
      ChampDef(
          nom: 'colonnes',
          libelle: 'Colonnes, dans l’ordre (séparées par une virgule)',
          type: TypeChamp.textarea,
          lignes: 2,
          col: ColChamp.plein,
          requis: true,
          aide: 'Champs disponibles : ${[for (final x in champsExportEcritures) x.$1].join(', ')}.'),
    ], {
      'separateur': ModeleExportEcritures.generique.separateur,
      'formatDate': ModeleExportEcritures.generique.formatDate,
      'decimale': ModeleExportEcritures.generique.decimale,
      'entete': true,
      'colonnes': [for (final x in ModeleExportEcritures.generique.colonnes) x.$1].join(', '),
    });
    afficherModale<void>(ctx,
        titre: 'Exporter les écritures (CSV)',
        sousTitre: '${dateFR(p.debut)} au ${dateFR(p.fin)} — ${nombre(toutes.length)} ligne(s) d’écriture',
        taille: TailleModale.lg,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          const NoteSigh(
              '$mentionFormatSageSaari : cet export est GÉNÉRIQUE. L’ordre des colonnes, le séparateur et le format de date attendus par le logiciel comptable sont à indiquer par le comptable ; rien n’est supposé ici.',
              key: Key('recettes:export:mention'),
              ton: TonSigh.attention,
              icone: LucideIcons.triangleAlert),
          const SizedBox(height: 12),
          FormulaireSigh(controleur: form),
        ]),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('recettes:export:valider'),
                  libelle: 'Exporter',
                  icone: LucideIcons.download,
                  onPressed: () async {
                    final v = form.valider();
                    if (v == null) return;
                    final lu = ModeleExportEcritures.lireColonnes('${v['colonnes'] ?? ''}');
                    if (lu.inconnus.isNotEmpty || lu.colonnes.isEmpty) {
                      ToastsSigh.afficher(ctx, lu.colonnes.isEmpty ? 'Aucune colonne choisie.' : 'Colonne(s) inconnue(s) : ${lu.inconnus.join(', ')}.',
                          type: TypeToast.erreur, detail: 'Champs disponibles : ${[for (final x in champsExportEcritures) x.$1].join(', ')}.', duree: const Duration(seconds: 10));
                      return;
                    }
                    final journal = '${v['journal'] ?? ''}';
                    final r = exporterEcrituresCsv([
                      for (final e in toutes)
                        if (journal.isEmpty || '${e['journal']}' == journal) e
                    ], ModeleExportEcritures(colonnes: lu.colonnes, separateur: '${v['separateur']}', formatDate: '${v['formatDate']}', decimale: '${v['decimale']}', entete: v['entete'] == true));
                    final nom = nomFichierPropre('ecritures-${iso(p.debut)}-${iso(p.fin)}${journal.isEmpty ? '' : '-$journal'}.csv');
                    // BOM UTF-8 : un tableur ouvre les accents sans réglage.
                    final chemin = await ExportPoste.enregistrer([0xEF, 0xBB, 0xBF, ...utf8.encode(r.csv)], nom);
                    journaliserSortie(c, action: 'Export d’écritures (CSV générique)', reference: nom, detail: {'lignes': r.lignes, 'debit': r.debit, 'credit': r.credit, 'equilibre': r.equilibre, 'mention': mentionFormatSageSaari});
                    if (!ctx.mounted) return;
                    fermer();
                    ToastsSigh.afficher(ctx, '${nombre(r.lignes)} ligne(s) exportée(s) : $chemin',
                        type: r.equilibre ? TypeToast.succes : TypeToast.attention,
                        detail: '${r.equilibre ? 'Débits et crédits équilibrés' : 'ATTENTION : débits ${money(r.debit)} et crédits ${money(r.credit)} ne sont pas égaux'}. $mentionFormatSageSaari.',
                        duree: const Duration(seconds: 10));
                  }),
            ]);
  }

  void _imprimer(BuildContext ctx, Bornes p, List<Fiche> pp,
      List<Map<String, Object?>> lignes, bool libre, RecettesVentilees recettes) {
    final c = ContexteEcran.of(ctx);
    num som(Iterable<Fiche> r, String k) =>
        r.fold<num>(0, (a, x) => a + n(x[k]));
    final lib = libre ? 'Plage libre' : p.label;
    afficherApercu(
        ctx,
        PieceA4(
          titre: 'État des recettes',
          sousTitre: '$lib — ${dateFR(p.debut)} au ${dateFR(p.fin)}',
          reference: PieceA4.reference_(
              c.aujourdhui, ImpressionPoste.prochainNumero()),
          utilisateur: acteur(c).nom,
          edite: c.aujourdhui,
          cartouche: [
            ('Périodicité', lib),
            ('Du', dateFR(p.debut)),
            ('Au', dateFR(p.fin)),
            ('Pièces', nombre(pp.length)),
            ('Recette encaissée', money(som(pp, 'montantPaye'))),
            ('Reste à encaisser', money(som(pp, 'reliquat'))),
          ],
          tableaux: [
            TableauEtat(colonnes: [
              ColonneEtat(libelle: 'Période', valeur: (l) => l['periode']),
              ColonneEtat(
                  libelle: 'Pièces',
                  valeur: (l) => l['pieces'],
                  droite: true,
                  somme: (l) => n(l['pieces'])),
              ColonneEtat(
                  libelle: 'Facturé',
                  valeur: (l) => m(l['facture']),
                  droite: true,
                  somme: (l) => n(l['facture'])),
              ColonneEtat(
                  libelle: 'Encaissé',
                  valeur: (l) => m(l['encaisse']),
                  droite: true,
                  somme: (l) => n(l['encaisse'])),
              ColonneEtat(
                  libelle: 'Reste à encaisser',
                  valeur: (l) => m(l['reliquat']),
                  droite: true,
                  somme: (l) => n(l['reliquat'])),
            ], lignes: lignes),
            // La ventilation des recettes de la période : par service, par type de vente, par caissier.
            for (final (entete, l) in [('Recettes par service', recettes.parService), ('Recettes par type de vente', recettes.parTypeVente), ('Recettes par caissier', recettes.parCaissier)])
              if (l.isNotEmpty)
                TableauEtat(colonnes: [
                  ColonneEtat(libelle: entete, valeur: (r) => r['k']),
                  // Sans ligne de total : l'état n'en porte qu'UN, celui des périodes (les trois ventilations totalisent le même encaissé).
                  ColonneEtat(libelle: 'Encaissé', valeur: (r) => m(r['v']), droite: true),
                ], lignes: [
                  for (final x in l) {'k': _axe(x.cle), 'v': x.montant}
                ]),
          ],
          signatures: const [
            Signature('L’agent de caisse'),
            Signature('La Direction', qualite: PaiQualite.daf)
          ],
        ));
  }
}
