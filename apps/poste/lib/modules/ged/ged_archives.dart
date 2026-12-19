import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../impression/piece.dart';
import '../../core/service_parametres.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m6/flux_commun.dart' show actionsFiche;
import 'ged_commun.dart';

/// `ged-archives` — « Archivage & conservation » : le cycle de vie documentaire (archives actives, archives définitives) et les durées de conservation.
/// VAGUE 2 (Direction, 06/12/2026) : les durées se lisent au PARAMÈTRE par catégorie (`ged.conservationParCategorie`, semé VIDE : aucune durée légale n'est
/// inventée, une catégorie sans durée se dit « durée à valider ») ; « Verser aux archives » VERROUILLE définitivement un document approuvé (lecture seule) ;
/// « échue » SIGNALE, ne supprime rien (RG-14).
/// L'échéance est CALENDAIRE (E565 levé : date + N années civiles, un 29 février retombe au 1er mars). Portés fidèlement et signalés : le formulaire
/// « Modifier » écrit cinq champs (`titre`, `categorie` en texte libre, `dureeConservation`, `emplacement`, `observations`) que ni le tableau ni
/// l'échéance ne lisent (E566) ; la conservation échue n'entraîne aucune destruction — l'écran le rappelle et renvoie à une procédure encadrée.
class EcranArchivesGed extends StatelessWidget with EcranMaquette {
  const EcranArchivesGed({super.key});

  @override
  String get titre => 'Archivage & conservation';

  @override
  String get description =>
      'Cycle de vie documentaire : archives actives, archives définitives et durées de conservation.';

  @override
  String get regle =>
      'Les durées de conservation se règlent par catégorie dans les paramètres de la clinique (« Durées de conservation des documents par catégorie ») ; aucune durée légale n’est semée. Un document versé aux archives est verrouillé en lecture seule ; une conservation échue est signalée, jamais détruite par le logiciel.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = colDocuments(c.magasin);
    return ListenableBuilder(
        listenable: Listenable.merge([col, c.magasin.collection(parCollectionParametres)]),
        builder: (context, _) {
          final rows = col.actives;
          final durees = gedDureesDe(c);
          final a = qualGedArchives(rows, c.aujourdhui);
          final echues = rows.where((d) => gedEtatConservation(d, durees, c.aujourdhui) == 'echue').length;
          final aValider = {for (final d in rows) if (gedDureeDocument(d, durees) == null) qualGedCategorieLabel(d['categorie'])};
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KpiGrilleSigh(kpis: [
                  KpiSigh(
                      libelle: 'Archives actives',
                      valeur: nombre(a.actives),
                      icone: LucideIcons.folderOpen,
                      ton: TonSigh.succes),
                  KpiSigh(
                      libelle: 'Archives définitives',
                      valeur: nombre(a.definitives),
                      icone: LucideIcons.archive,
                      ton: TonSigh.navy),
                  KpiSigh(
                      libelle: 'Conservation échue',
                      valeur: nombre(echues),
                      icone: LucideIcons.calendarX,
                      ton: echues > 0 ? TonSigh.danger : TonSigh.neutre),
                  KpiSigh(
                      libelle: 'Volume total',
                      valeur: a.volume,
                      icone: LucideIcons.hardDrive,
                      ton: TonSigh.info),
                ]),
                const SizedBox(height: 16),
                if (aValider.isNotEmpty) ...[
                  NoteSigh(
                      'Durée de conservation à valider pour : ${(aValider.toList()..sort()).join(', ')}. Aucune durée légale n’est inventée : la Direction la règle par catégorie dans les paramètres de la clinique ; d’ici là, aucune échéance n’est calculée.',
                      ton: TonSigh.attention,
                      icone: LucideIcons.circleHelp),
                  const SizedBox(height: 16),
                ],
                _graphiques(rows, durees),
                const SizedBox(height: 16),
                _tableau(context, c, col, rows, durees),
                if (echues > 0) ...[
                  const SizedBox(height: 16),
                  NoteSigh('$echues document(s) ont atteint la durée de conservation de leur catégorie. Le logiciel les SIGNALE et ne détruit rien : toute élimination relève d’une procédure encadrée et d’un procès-verbal signé.',
                      ton: TonSigh.attention, icone: LucideIcons.calendarX),
                ],
              ]);
        });
  }

  Widget _graphiques(List<Fiche> rows, Map<String, int> durees) {
    final conservation = gedRepartitionConservation(rows, durees);
    final categories = qualGedParCategorie(rows);
    return LayoutBuilder(builder: (context, c) {
      final deux = c.maxWidth >= 1024;
      final l = deux ? (c.maxWidth - 16) / 2 : c.maxWidth;
      return Wrap(spacing: 16, runSpacing: 16, children: [
        SizedBox(
            width: l,
            child: CarteSigh(
                titre: 'Répartition par durée de conservation',
                child: GraphiqueAnneau(
                    etiquettes: [for (final e in conservation) e.$1],
                    valeurs: [for (final e in conservation) e.$2]))),
        SizedBox(
            width: l,
            child: CarteSigh(
                titre: 'Volume documentaire par catégorie',
                child: GraphiqueBarres(
                    horizontal: true,
                    hauteur: 320,
                    etiquettes: [for (final e in categories) e.$1],
                    series: [
                      SerieGraphique('Documents', [for (final e in categories) e.$2])
                    ]))),
      ]);
    });
  }

  Widget _tableau(BuildContext context, ContexteEcran c, CollectionMagasin col,
      List<Fiche> rows, Map<String, int> durees) {
    return ListenableBuilder(
        listenable: col,
        builder: (context, _) => TableauSigh(
          archivage: ArchivageLot(collection: col, droit: c.droit.annuler, archiver: effetArchivageAvecMotif(col), entite: 'document'),
              titre: 'Cycle de vie des documents',
              lignes: rows,
              taillePage: 20,
              nomExport: 'ged-archives',
              triInitial: 'date',
              filtres: [
                FiltreTableau(
                    nom: 'archive',
                    libelle: 'Statut d’archivage',
                    options: const [
                      OptionChamp('oui', 'Archivés'),
                      OptionChamp('non', 'Actifs'),
                    ],
                    correspond: (d, v) =>
                        v == 'oui' ? d['archive'] == true : d['archive'] != true),
                FiltreTableau(
                    nom: 'conservation',
                    libelle: 'Conservation',
                    options: [for (final e in gedEtatsConservation.entries) OptionChamp(e.key, e.value.$1)],
                    correspond: (d, v) => gedEtatConservation(d, durees, c.aujourdhui) == v),
              ],
              colonnes: [
                colonneReference(),
                const ColonneTableau(cle: 'libelle', libelle: 'Document'),
                colonneCategorie(),
                ColonneTableau(
                    cle: 'date',
                    libelle: 'Date du document',
                    sansCoupure: true,
                    texte: (d) => dateDe(d['date'])),
                ColonneTableau(
                    cle: 'conservation',
                    libelle: 'Conservation',
                    droite: true,
                    valeur: (d) => gedDureeDocument(d, durees),
                    texte: (d) => gedDureeDocument(d, durees) == null ? 'à valider' : '${gedDureeDocument(d, durees)} ans'),
                ColonneTableau(
                    cle: 'echeance',
                    libelle: 'Échéance',
                    sansCoupure: true,
                    valeur: (d) => gedEcheanceConservation(d, durees)?.millisecondsSinceEpoch,
                    texte: (d) => _echeance(d, c, durees),
                    rendu: (_, d) {
                      final e = gedEtatsConservation[gedEtatConservation(d, durees, c.aujourdhui)]!;
                      return gedEtatConservation(d, durees, c.aujourdhui) == 'en_cours'
                          ? Text(_echeance(d, c, durees), style: const TextStyle(color: JetonsShell.slate700, fontSize: 14))
                          : BadgeSigh(_echeance(d, c, durees), ton: tonDe(e.$2));
                    }),
                ColonneTableau(
                    cle: 'archive',
                    libelle: 'Statut',
                    texte: (d) => gedVerse(d) ? 'Versé aux archives' : (d['archive'] == true ? 'Archivé' : 'Actif'),
                    rendu: (_, d) => gedVerse(d)
                        ? const BadgeSigh('Versé — verrouillé', ton: TonSigh.navy)
                        : (d['archive'] == true ? const BadgeSigh('Archive définitive') : const BadgeSigh('Archive active', ton: TonSigh.succes))),
              ],
              // E566 corrigé : les champs du formulaire sont ceux que l'écran LIT (libelle, categorie en liste fermée, conservation),
              // comme la maquette. Les anciens champs (titre, dureeConservation, emplacement, observations) n'étaient relus nulle part.
              // Un document VERSÉ est verrouillé : ni modification ni archivage, seulement la lecture.
              actionsLigne: (ctx, d) => gedVerse(d)
                  ? const <Widget>[]
                  : [
                      if (c.droit.editer && gedRefusVerser(d) == null)
                        BoutonIcone(icone: LucideIcons.lock, libelle: 'Verser aux archives (verrouillage définitif)', onPressed: () => _verser(ctx, c, col, d)),
                      ...actionsFiche(context,
                  collection: col,
                  fiche: d,
                  champs: (_) => [
                        const ChampDef(
                            nom: 'libelle',
                            libelle: 'Libellé du document',
                            requis: true,
                            col: ColChamp.plein),
                        ChampDef(
                            nom: 'categorie',
                            libelle: 'Catégorie',
                            type: TypeChamp.select,
                            options: [for (final c in qualGedCategories) OptionChamp(c.$1, c.$2)]),
                      ]),
                    ],
              actions: [
                BoutonSigh(
                    libelle: 'Éditer le bordereau d’archivage',
                    icone: LucideIcons.printer,
                    taille: TailleBouton.sm,
                    onPressed: () =>
                        imprimerGed(context, (e) => pieceBordereau(rows, e, durees: durees))),
              ],
            ));
  }

  String _echeance(Fiche d, ContexteEcran c, Map<String, int> durees) {
    final e = gedEcheanceConservation(d, durees);
    if (e == null) return 'Durée à valider';
    return gedEtatConservation(d, durees, c.aujourdhui) == 'echue' ? 'Échue le ${dateFR(e)}' : dateFR(e);
  }

  /// VERSER AUX ARCHIVES : confirmation explicite, puis verrouillage DÉFINITIF (le document n'est plus modifiable ni archivable ; il reste consultable et imprimable).
  Future<void> _verser(BuildContext ctx, ContexteEcran c, CollectionMagasin col, Fiche d) async {
    final refus = gedRefusVerser(d);
    if (refus != null) {
      ToastsSigh.afficher(ctx, refus.motif, type: TypeToast.erreur, detail: refus.geste);
      return;
    }
    final ok = await confirmerSigh(ctx,
        titre: 'Verser « ${d['libelle']} » aux archives ?',
        message: 'Le versement est définitif : le document devient consultable en lecture seule et ne se modifie plus.',
        libelleOk: 'Verser et verrouiller');
    if (!ok || !ctx.mounted) return;
    col.mettreAJour(d['id'], gedVerser(d, par: acteur(c).nom, le: c.aujourdhui));
    ToastsSigh.afficher(ctx, 'Document versé aux archives et verrouillé.', type: TypeToast.succes, detail: '${d['reference']}');
  }
}

/// Les durées de conservation EN VIGUEUR (paramètre de clinique daté) : catégorie → années ; vide tant que la Direction ne les a pas réglées.
Map<String, int> gedDureesDe(ContexteEcran c) =>
    gedDureesConservation(serviceParametres(c.magasin, auteur: () => 'lecture').valeur(gedCleConservation, parametreDateIso(c.aujourdhui)));

/// La répartition par durée de conservation (« N ans », « à valider ») des documents.
List<(String, int)> gedRepartitionConservation(List<Fiche> rows, Map<String, int> durees) {
  final g = <int, int>{};
  var aValider = 0;
  for (final d in rows) {
    final n = gedDureeDocument(d, durees);
    if (n == null) {
      aValider++;
    } else {
      g[n] = (g[n] ?? 0) + 1;
    }
  }
  final cles = g.keys.toList()..sort();
  return [for (final k in cles) ('$k ans', g[k]!), if (aValider > 0) ('Durée à valider', aValider)];
}

/// Le bordereau d'archivage imprimé : situation à la date du jour, les 80 premiers documents par date croissante.
PieceA4 pieceBordereau(List<Fiche> rows, ContexteEcran c, {Map<String, int> durees = const {}}) {
  final a = qualGedArchives(rows, c.aujourdhui);
  final tries = trierPar(rows, (d) => d['date']).take(80).toList();
  String fr(Fiche d) {
    final e = gedEcheanceConservation(d, durees);
    return e == null ? 'à valider' : dateFR(e);
  }
  return PieceA4(
    titre: 'Bordereau d’archivage documentaire',
    sousTitre: 'Situation au ${dateFR(c.aujourdhui)}',
    reference: referenceEtat(c),
    utilisateur: acteur(c).nom,
    edite: c.aujourdhui,
    cartouche: [
      ('Documents', nombre(rows.length)),
      ('Archives actives', nombre(a.actives)),
      ('Archives définitives', nombre(a.definitives)),
      ('Conservation échue', nombre(rows.where((d) => gedEtatConservation(d, durees, c.aujourdhui) == 'echue').length)),
      ('Versés (verrouillés)', nombre(rows.where(gedVerse).length)),
      ('Volume', a.volume),
      ('Date d’édition', dateFR(c.aujourdhui)),
    ],
    tableaux: [
      TableauEtat(colonnes: [
        ColonneEtat(libelle: 'Référence', valeur: (d) => d['reference']),
        ColonneEtat(libelle: 'Document', valeur: (d) => d['libelle']),
        ColonneEtat(libelle: 'Catégorie', valeur: (d) => qualGedCategorieLabel(d['categorie'])),
        ColonneEtat(libelle: 'Date', valeur: (d) => dateDe(d['date'])),
        ColonneEtat(libelle: 'Conservation', valeur: (d) => gedDureeDocument(d, durees) == null ? 'à valider' : '${gedDureeDocument(d, durees)} ans'),
        ColonneEtat(libelle: 'Échéance', valeur: fr),
        ColonneEtat(
            libelle: 'Statut',
            valeur: (d) => gedVerse(d) ? 'Versé (verrouillé)' : (d['archive'] == true ? 'Archive définitive' : 'Archive active')),
      ], lignes: tries),
    ],
    signatures: signaturesGed(),
  );
}
