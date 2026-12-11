import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart' show ImpressionPoste;
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart' show gestePeutEcran;
import '../pil/filtres_tableau_bord.dart';
import 'cpa_commun.dart';
import 'cpf_documents_numerises.dart' show colDocumentsComptables;

/// `m12-ecritures` — « Écritures comptables » : saisie, consultation et validation des écritures, contrôle d'équilibre.
///
/// RG-10 : une écriture se VALIDE équilibrée. Un brouillon déséquilibré est accepté (la maquette le permet) et sa validation est REFUSÉE en nommant
/// l'écart. On valide et on archive la PIÈCE entière — toutes les lignes de même numéro — jamais une ligne seule (E710, E716). Une écriture dont la date
/// tombe dans un exercice clos est REFUSÉE, avec le motif du moteur, et rien n'est écrit (E713).
///
/// Les commandes d'écriture sont ABSENTES (jamais grisées) sans le droit : « Nouvelle écriture » et « Valider » → `droit.editer`, « Archiver » →
/// `droit.annuler`. La maquette offre ces deux gestes à tout profil qui ouvre l'écran (écart E723).
class EcranEcritures extends StatelessWidget with EcranMaquette {
  const EcranEcritures({super.key});

  @override
  String get titre => 'Écritures comptables';

  @override
  String get description =>
      'Saisie, consultation et validation des écritures, avec contrôle d’équilibre.';

  @override
  String get regle =>
      'Toute écriture doit être équilibrée (total débit = total crédit) avant validation dans le journal correspondant.';

  static void _refus(BuildContext ctx, CpaRefus e) =>
      ToastsSigh.afficher(ctx, e.message, type: TypeToast.erreur, detail: e.detail);

  void _consulter(BuildContext ctx, ContexteEcran c, Fiche e) {
    final col = c.magasin.collection('ecritures');
    final meme = cpaPiece(col.actives, e['numero']);
    final td = meme.fold<num>(0, (a, x) => a + n(x['debit']));
    final tc = meme.fold<num>(0, (a, x) => a + n(x['credit']));
    final contre = cpaContrePasseePar(col.actives, e['numero']);
    afficherTiroir<void>(ctx,
        titre: 'Écriture ${e['numero']}',
        sousTitre: '${e['libelle']} — ${dateDe(e['date'])}',
        largeurMax: 768,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DescListeSigh([
            ('N° de pièce', '${e['numero']}'),
            ('Date', dateDe(e['date'])),
            ('Journal', cpaJournalLibelle(e['journal'])),
            ('Libellé', '${e['libelle'] ?? ''}'),
            ('Centre de coûts', libelleCentre(c, e['centreCout'])),
            ('Origine', '${e['origine'] ?? ''}'),
            ('Pièce justificative', e['piece'] == null || e['piece'] == '' ? '—' : '${e['piece']}'),
            ('Statut', statutBadge(e['statut'])),
            if (contre != null) ('Contre-passée par', _lienPiece(ctx, c, contre)),
            if (cpaEstContrePassation(meme)) ('Contre-passation de', _lienPiece(ctx, c, '${e['contrePasseDe']}')),
            if (cpaEstContrePassation(meme) && '${e['motifContrePassation'] ?? ''}'.isNotEmpty) ('Motif', '${e['motifContrePassation']}'),
          ]),
          const SizedBox(height: 16),
          CarteSigh(
              titre: 'Lignes de l’écriture',
              sansRemplissage: true,
              child: MiniTableauSigh(colonnes: [
                ColonneMini('Compte', (x) => '${x['compte']}', rendu: (x) => Text('${x['compte']}', style: mono)),
                ColonneMini('Intitulé', (x) => '${x['compteLibelle'] ?? cpaCompteLibelle(x['compte'])}'),
                ColonneMini('Débit', (x) => n(x['debit']) != 0 ? m(x['debit']) : '—', droite: true),
                ColonneMini('Crédit', (x) => n(x['credit']) != 0 ? m(x['credit']) : '—', droite: true),
              ], lignes: meme)),
          const SizedBox(height: 16),
          noteEquilibre(td, tc),
          const SizedBox(height: 16),
          _DocumentsDeLaPiece(c: c, numero: '${e['numero']}'),
        ]));
  }

  // -------------------------------------------------------------------------------------------------------------------------------------------
  // LETTRAGE DEPUIS L'ÉCRAN (06/12/2026) : mêmes règles que le lettrage de la clôture (`cpcLettrer`, `cpcDelettrer`), sur la sélection du tableau.
  // -------------------------------------------------------------------------------------------------------------------------------------------

  void _lettrer(BuildContext ctx, ContexteEcran c, List<Fiche> selection, VoidCallback effacer) {
    final col = c.magasin.collection('ecritures');
    final comptes = {for (final l in selection) '${l['compte']}'};
    if (comptes.length != 1) {
      ToastsSigh.afficher(ctx, 'Lettrage refusé.', type: TypeToast.erreur, detail: 'LETTRAGE_COMPTES_DIFFERENTS : la sélection porte ${comptes.length} comptes. Sélectionner des lignes d’un seul compte de tiers.');
      return;
    }
    final r = cpcLettrer(col.toutes, comptes.first, [for (final l in selection) l['id']]);
    if (!r.ok) {
      ToastsSigh.afficher(ctx, 'Lettrage refusé.', type: TypeToast.erreur, detail: r.motif);
      return;
    }
    final defaire = <VoidCallback>[];
    try {
      for (final id in r.ids) {
        defaire.add(col.mettreAJour(id, {'lettrage': r.code, 'lettreLe': c.aujourdhui.toUtc().toIso8601String(), 'lettrePar': c.magasin.utilisateur}));
      }
    } on EcritureRefusee catch (e) {
      for (final u in defaire.reversed) {
        u();
      }
      ToastsSigh.afficher(ctx, 'Lettrage refusé.', type: TypeToast.erreur, detail: e.motif);
      return;
    }
    effacer();
    ToastsSigh.afficher(ctx, 'Lettrage « ${r.code} » posé sur ${r.ids.length} ligne(s).', type: TypeToast.succes, annuler: () {
      for (final u in defaire.reversed) {
        u();
      }
    });
  }

  Future<void> _delettrer(BuildContext ctx, ContexteEcran c, List<Fiche> selection, VoidCallback effacer) async {
    final col = c.magasin.collection('ecritures');
    final codes = {for (final l in selection) if ('${l['lettrage'] ?? ''}'.isNotEmpty) ('${l['compte']}', '${l['lettrage']}')};
    if (codes.isEmpty) {
      ToastsSigh.afficher(ctx, 'Dé-lettrage refusé.', type: TypeToast.erreur, detail: 'DELETTRAGE_SANS_LETTRE : aucune ligne sélectionnée n’est lettrée.');
      return;
    }
    final motif = await confirmerAvecMotif(ctx,
        titre: 'Dé-lettrer ${codes.length} code(s) ?',
        message: 'Toutes les lignes qui portent ces codes de lettrage redeviennent non lettrées : ${codes.map((k) => '${k.$2} (compte ${k.$1})').join(', ')}.',
        libelleOk: 'Dé-lettrer');
    if (motif == null || !ctx.mounted) return;
    final defaire = <VoidCallback>[];
    try {
      for (final k in codes) {
        final r = cpcDelettrer(col.toutes, k.$1, k.$2, motif);
        if (!r.ok) {
          ToastsSigh.afficher(ctx, 'Dé-lettrage refusé.', type: TypeToast.erreur, detail: r.motif);
          continue;
        }
        for (final id in r.ids) {
          defaire.add(col.mettreAJour(id, {'lettrage': null, 'lettreLe': null, 'lettrePar': null, 'delettreMotif': motif}));
        }
      }
    } on EcritureRefusee catch (e) {
      for (final u in defaire.reversed) {
        u();
      }
      ToastsSigh.afficher(ctx, 'Dé-lettrage refusé.', type: TypeToast.erreur, detail: e.motif);
      return;
    }
    effacer();
    if (defaire.isNotEmpty) ToastsSigh.afficher(ctx, 'Dé-lettrage fait sur ${defaire.length} ligne(s).', type: TypeToast.succes);
  }

  /// Les exports d'écritures passent par le kit d'export (portée, format, droit d'exporter, journal) : FEC générique, et colonnes proposées pour Sage Saari.
  static void _exporter(BuildContext ctx, String nom, String titre, List<String> colonnes, List<Map<String, Object?>> lignes, int nbTout, bool filtre) => ouvrirExport(
      ctx,
      SourceExport(
          nom: nom,
          titre: titre,
          colonnes: () => [for (final k in colonnes) ColonneTableau(cle: k, libelle: k)],
          lignes: (_) => lignes,
          nbSelection: 0,
          nbFiltre: lignes.length,
          nbTout: nbTout,
          filtreActif: filtre));

  /// L'EXPORT SAGE SAARI (référentiel SYSCOHADA de la Direction, 07/12/2026) : le gabarit du paramètre `comptabilite.gabaritExportSage` (colonnes, ordre, séparateur, date,
  /// décimale, en-tête), codes de journal documentés ; le fichier s'écrit par « Enregistrer sous » (Annuler n'écrit rien et le dit). Gabarit à valider par le comptable.
  static Future<void> _exporterSage(BuildContext ctx, ContexteEcran c, List<Map<String, Object?>> lignes, String Function(Map<String, Object?>) tiersDe) async {
    if (lignes.isEmpty) {
      ToastsSigh.afficher(ctx, 'Aucune écriture à exporter.', type: TypeToast.info, detail: 'Les filtres ne retiennent aucune ligne.');
      return;
    }
    final texte = cpaExportSage(lignes, tiersDe: tiersDe);
    final jour = iso(c.aujourdhui).replaceAll('-', '');
    final chemin = await ImpressionPoste.enregistrerTexte(texte, 'ecritures-sage-saari-$jour.txt');
    if (!ctx.mounted) return;
    if (chemin == null) {
      ToastsSigh.afficher(ctx, 'Export annulé : aucun fichier n’a été écrit.', type: TypeToast.info);
      return;
    }
    c.magasin.journaliser('Export Sage Saari des écritures', 'M12', 'Ecriture', 'sage-saari-$jour', null, {'lignes': lignes.length, 'fichier': chemin});
    ToastsSigh.afficher(ctx, 'Export Sage Saari enregistré.', type: TypeToast.succes, detail: '${lignes.length} ligne(s) · $chemin · $cpaMentionAValiderComptable');
  }

  /// Le numéro d'une autre pièce, cliquable : il ouvre la vue de cette pièce.
  Widget _lienPiece(BuildContext ctx, ContexteEcran c, String numero) {
    final autre = cpaPiece(c.magasin.collection('ecritures').actives, numero);
    final texte = Text(numero, style: mono.copyWith(color: JetonsShell.navy700, decoration: TextDecoration.underline));
    return autre.isEmpty ? Text(numero, style: mono) : InkWell(onTap: () => _consulter(ctx, c, autre.first), child: texte);
  }

  /// CONTRE-PASSER une écriture validée (RG-14 : une pièce émise ne se modifie ni ne s'archive, l'erreur se corrige par une écriture inverse). Demande le motif (obligatoire)
  /// et la date (aujourd'hui par défaut) ; la pièce inverse naît en BROUILLON (à valider), l'originale est marquée `contrePasseePar`. Les deux écritures passent par le magasin
  /// (gardes, journal, synchronisation) ; si la seconde est refusée, la première est défaite. Le refus se nomme (code, motif, geste).
  void _contrePasser(BuildContext ctx, ContexteEcran c, Fiche e) {
    final col = c.magasin.collection('ecritures');
    final form = ControleurFormulaire([
      const ChampDef(nom: 'motif', libelle: 'Motif de la contre-passation', requis: true, col: ColChamp.plein, aide: 'Obligatoire : il figure dans le libellé de la pièce inverse et dans le journal.'),
      const ChampDef(nom: 'date', libelle: 'Date de la contre-passation', type: TypeChamp.date, requis: true),
    ], {'date': iso(c.aujourdhui)});
    afficherModale<void>(ctx,
        titre: 'Contre-passer l’écriture ${e['numero']}',
        sousTitre: 'Une écriture inverse est passée en brouillon ; l’originale reste intacte.',
        taille: TailleModale.md,
        corps: FormulaireSigh(controleur: form),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Contre-passer',
                  icone: LucideIcons.undo2,
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) {
                      ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                      return;
                    }
                    final defaire = <VoidCallback>[];
                    try {
                      final r = cpaContrePasser(
                          actives: col.actives,
                          toutes: col.toutes,
                          numero: e['numero'],
                          motif: '${v['motif']}',
                          date: '${v['date']}',
                          exercices: c.magasin.collection('exercices').toutes);
                      final originale = cpaPiece(col.actives, e['numero']);
                      cpaExigerEquilibre(r.lignes, origine: 'Contre-passation');
                      for (final l in r.lignes) {
                        defaire.add(col.inserer(l, prefixe: 'ECR').annuler);
                      }
                      for (final x in originale) {
                        defaire.add(col.mettreAJour(x['id'], r.marquageOriginale));
                      }
                      fermer();
                      ToastsSigh.afficher(ctx, 'Écriture ${r.numeroOriginale} contre-passée par ${r.numero}.',
                          type: TypeToast.succes,
                          detail: 'La pièce ${r.numero} est en brouillon : la valider pour qu’elle compte.',
                          annuler: () {
                        for (final u in defaire.reversed) {
                          u();
                        }
                      });
                    } on CpaRefus catch (r) {
                      _refus(ctx, r);
                    } on EcritureRefusee catch (r) {
                      for (final u in defaire.reversed) {
                        u();
                      }
                      ToastsSigh.afficher(ctx, 'Contre-passation refusée.', type: TypeToast.erreur, detail: r.motif);
                    }
                  }),
            ]);
  }

  void _valider(BuildContext ctx, ContexteEcran c, Fiche e) {
    final col = c.magasin.collection('ecritures');
    try {
      final piece = cpaValiderPiece(col.actives, e);
      final undo = [for (final x in piece) col.mettreAJour(x['id'], {'statut': 'validee'})];
      ToastsSigh.afficher(ctx, 'Écriture validée.',
          type: TypeToast.succes, detail: '${piece.length} ligne(s).', annuler: () {
        for (final u in undo) {
          u();
        }
      });
    } on CpaRefus catch (r) {
      _refus(ctx, r);
    }
  }

  /// Le badge de la ligne : « Contre-passée par » ou « Contre-passation de » suivi du numéro de l'autre pièce, ou rien.
  static String? _marque(Iterable<Fiche> actives, Fiche e) {
    if (e['contrePasseDe'] != null && '${e['contrePasseDe']}'.isNotEmpty) return 'Contre-passation de ${e['contrePasseDe']}';
    final par = cpaContrePasseePar(actives, e['numero']);
    return par == null ? null : 'Contre-passée par $par';
  }

  /// La commande « Contre-passer » se propose pour une pièce validée, hors journal réservé, qui n'est pas une contre-passation et n'est pas déjà contre-passée.
  static bool _contrepassable(Iterable<Fiche> actives, Fiche e) =>
      e['statut'] == 'validee' &&
      !cpaJournalReserve(e['journal']) &&
      e['contrePasseDe'] == null &&
      cpaContrePasseePar(actives, e['numero']) == null;

  void _archiver(BuildContext ctx, ContexteEcran c, Fiche e) {
    final col = c.magasin.collection('ecritures');
    final piece = cpaPiece(col.actives, e['numero']);
    final undo = _effetArchiver(c, e);
    ToastsSigh.afficher(ctx, 'Écriture archivée.', type: TypeToast.succes, detail: '${piece.length} ligne(s).', annuler: undo);
  }

  /// L'écriture d'archivage d'une écriture : TOUTE la pièce (toutes les lignes de même numéro) ; commune à la commande de ligne et à l'archivage de la sélection.
  VoidCallback _effetArchiver(ContexteEcran c, Fiche e) {
    final col = c.magasin.collection('ecritures');
    final piece = cpaPiece(col.actives, e['numero']);
    final undo = [for (final x in piece) col.archiver(x['id'])];
    return () {
      for (final u in undo) {
        u();
      }
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('ecritures');
    // Filtres avancés (06/12/2026) : période, fourchette de comptes, tiers, montants, pièce ou code MECeF, lettrage. Les totaux sont recalculés sur ce qui est retenu.
    return FiltresTableauBord(
      nom: 'ecritures-comptables',
      titre: 'Écritures comptables',
      ecoute: ecouteCompta(c, ['factures', 'facturesFournisseurs', colFacturesTiers, colDocumentsComptables]),
      axes: (c) => [
        tbTexte('compteDe', 'Compte, de'),
        tbTexte('compteA', 'Compte, à'),
        tbTexte('tiers', 'Tiers'),
        tbTexte('montantMin', 'Montant minimum'),
        tbTexte('montantMax', 'Montant maximum'),
        tbTexte('piece', 'N° de pièce ou code MECeF'),
        tbChoix('lettrage', 'Lettrage', 'Lettrées et non lettrées', const ['lettrees', 'non_lettrees'], etiquette: (v) => v == 'lettrees' ? 'Lettrées' : 'Non lettrées'),
      ],
      construire: (context, fl, sortie) {
        final toutesActives = col.actives;
        final index = cpaIndexTiers(
            factures: c.magasin.collection('factures').actives,
            facturesFournisseurs: c.magasin.collection('facturesFournisseurs').actives,
            facturesTiers: c.magasin.collection(colFacturesTiers).actives);
        String tiersDe(Fiche e) => cpaTiersDeLigne(e, index);
        num? montant(String k) => fl[k].isEmpty ? null : num.tryParse(fl[k].replaceAll(RegExp(r'[\s  ]'), '').replaceAll(',', '.'));
        final filtre = CpaFiltreEcritures(
            compteDe: fl['compteDe'], compteA: fl['compteA'], tiers: fl['tiers'], montantMin: montant('montantMin'), montantMax: montant('montantMax'), piece: fl['piece'], lettrage: fl['lettrage']);
        final actifs = [
          for (final e in toutesActives)
            if (fl.dansPeriode(e['date']) && cpaRetientEcriture(e, filtre, tiersDe: tiersDe, codeMecefDe: (x) => cpaCodeMecefDeLigne(x, index))) e
        ];
        final totaux = cpaTotauxEcritures(actifs);
        final desequilibrees = cpaPiecesDesequilibrees(toutesActives.where((e) => e['statut'] == 'brouillon'));
        final droit = c.droit;
        final centres = c.magasin.collection('centresCouts').actives;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (!droit.editer && droit.voir)
            Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: NoteSigh(
                    'Lecture seule : le profil « ${c.role} » consulte cet écran sans pouvoir y écrire. Les droits se règlent dans la matrice des rôles.',
                    ton: TonSigh.attention)),
          KpiGrilleSigh(kpis: [
            KpiSigh(libelle: 'Écritures enregistrées', valeur: nombre(actifs.length), icone: LucideIcons.fileText),
            KpiSigh(
                libelle: 'Validées',
                valeur: nombre(actifs.where((e) => e['statut'] == 'validee').length),
                icone: LucideIcons.circleCheckBig,
                ton: TonSigh.succes),
            KpiSigh(
                libelle: 'En brouillon',
                valeur: nombre(actifs.where((e) => e['statut'] == 'brouillon').length),
                icone: LucideIcons.fileClock,
                ton: TonSigh.attention),
            KpiSigh(
                libelle: 'Automatiques',
                valeur: nombre(actifs.where((e) => '${e['origine']}'.startsWith('Automatique')).length),
                icone: LucideIcons.zap,
                ton: TonSigh.info),
          ]),
          const SizedBox(height: 16),
          // Quatre cartes au plus par écran (Direction, 07/12/2026) : les totaux se lisent en synthèse.
          SyntheseKpisSigh(
              key: const Key('ecr:totaux'),
              kpis: sortie.kpis([
                KpiSigh(libelle: 'Total débit', valeur: money(totaux.debit), icone: LucideIcons.arrowDownLeft, ton: TonSigh.attention),
                KpiSigh(libelle: 'Total crédit', valeur: money(totaux.credit), icone: LucideIcons.arrowUpRight, ton: TonSigh.succes),
                KpiSigh(libelle: 'Écart débit − crédit', valeur: money(totaux.ecart), icone: LucideIcons.scale, ton: totaux.ecart == 0 ? TonSigh.succes : TonSigh.danger, indice: fl.actif || fl.periodeActive ? 'Sur les lignes retenues par le filtre' : 'Sur toutes les écritures'),
                KpiSigh(libelle: 'Brouillons déséquilibrés', valeur: nombre(desequilibrees.length), icone: LucideIcons.scale3d, ton: desequilibrees.isEmpty ? TonSigh.neutre : TonSigh.danger, indice: 'Non validables'),
              ])),
          const SizedBox(height: 16),
          TableauSigh(
            titre: 'Écritures comptables',
            lignes: actifs,
            // K5 (Direction, 09/12/2026) : lettrer et dé-lettrer exigent le geste réservé `compta_lettrer`, ici comme à « Comptes de tiers & lettrage » ; sans lui,
            // les commandes sont ABSENTES (la fiche de rôle peut l'accorder, par exemple à l'aide-comptable).
            actionsGroupe: !droit.editer || !gestePeutEcran(c, gesteComptaLettrer)
                ? null
                : (ctx, selection, effacer) => [
                      BoutonSigh(libelle: 'Lettrer', icone: LucideIcons.link, taille: TailleBouton.sm, onPressed: () => _lettrer(ctx, c, selection, effacer)),
                      BoutonSigh(libelle: 'Dé-lettrer', icone: LucideIcons.unlink, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _delettrer(ctx, c, selection, effacer)),
                    ],
            archivage: ArchivageLot(
                collection: col,
                droit: droit.annuler,
                entite: 'écriture',
                refuser: (f) => f['statut'] == 'validee'
                    ? const RefusArchivage(
                        code: 'ECRITURE_VALIDEE',
                        motif: 'Une écriture validée est intangible : elle ne s’archive pas.',
                        geste: 'Contre-passer l’écriture (commande Contre-passer) ; seul un brouillon s’archive.')
                    : null,
                archiver: (f, _) => _effetArchiver(c, f)),
            nomExport: 'ecritures',
            taillePage: 20,
            triInitial: 'date',
            sensInitial: 'desc',
            alClicLigne: (e) => _consulter(context, c, e),
            filtres: [
              FiltreTableau(nom: 'journal', libelle: 'Journal', options: [
                for (final j in cpaJournaux) OptionChamp(j.$1, j.$2),
                for (final j in cpaJournauxReserves)
                  if (!cpaJournaux.any((x) => x.$1 == j.$1)) OptionChamp(j.$1, j.$2),
              ]),
              const FiltreTableau(nom: 'statut', libelle: 'Statut', options: [
                OptionChamp('validee', 'Validée'),
                OptionChamp('brouillon', 'Brouillon'),
              ]),
              FiltreTableau(
                  nom: 'centreCout',
                  libelle: 'Centre de coûts',
                  options: [for (final x in centres) OptionChamp('${x['code']}', '${x['libelle']}')]),
            ],
            actions: [
              if (droit.editer)
                BoutonSigh(
                    libelle: 'Nouvelle écriture',
                    icone: LucideIcons.plus,
                    taille: TailleBouton.sm,
                    onPressed: () => _saisie(context, c)),
              BoutonSigh(
                  key: const Key('ecr:export-fec'),
                  libelle: 'Export FEC',
                  icone: LucideIcons.fileDown,
                  taille: TailleBouton.sm,
                  variante: VarianteBouton.secondaire,
                  onPressed: () => _exporter(context, 'fec-ecritures', 'Fichier des écritures comptables (FEC générique)', cpaColonnesFec,
                      cpaLignesFec(actifs, comptes: c.magasin.collection('comptes').toutes, tiersDe: tiersDe), toutesActives.length, fl.actif || fl.periodeActive)),
              BoutonSigh(
                  key: const Key('ecr:export-sage'),
                  libelle: 'Export Sage Saari (à valider)',
                  icone: LucideIcons.fileDown,
                  taille: TailleBouton.sm,
                  variante: VarianteBouton.secondaire,
                  onPressed: () => _exporterSage(context, c, actifs, tiersDe)),
            ],
            actionsLigne: (ctx, e) => [
              BoutonIcone(icone: LucideIcons.eye, libelle: 'Consulter', onPressed: () => _consulter(context, c, e)),
              if (droit.editer && e['statut'] == 'brouillon')
                BoutonIcone(icone: LucideIcons.check, libelle: 'Valider', onPressed: () => _valider(context, c, e)),
              // Une écriture validée, ni contre-passation ni déjà contre-passée : la commande est ABSENTE sinon (jamais grisée), comme sans le droit d'éditer.
              if (droit.editer && _contrepassable(col.actives, e))
                BoutonIcone(icone: LucideIcons.undo2, libelle: 'Contre-passer', onPressed: () => _contrePasser(context, c, e)),
              // Une écriture VALIDÉE est intangible : la commande « Archiver » est ABSENTE (jamais grisée) ; seul un brouillon s'archive.
              if (droit.annuler && e['statut'] != 'validee')
                BoutonIcone(icone: LucideIcons.archive, libelle: 'Archiver', onPressed: () => _archiver(context, c, e)),
            ],
            colonnes: [
              colNumeroEcriture(),
              colDateEcriture(),
              colJournalEcriture(),
              colCompteEcriture(),
              const ColonneTableau(cle: 'libelle', libelle: 'Libellé de l’opération'),
              colDebitEcriture(),
              colCreditEcriture(),
              ColonneTableau(cle: 'tiers', libelle: 'Tiers', texte: tiersDe),
              ColonneTableau(
                  cle: 'lettrage',
                  libelle: 'Lettrage',
                  sansCoupure: true,
                  texte: (e) => '${e['lettrage'] ?? ''}',
                  rendu: (_, e) => '${e['lettrage'] ?? ''}'.isEmpty ? const SizedBox.shrink() : BadgeSigh('${e['lettrage']}', ton: TonSigh.succes, icone: LucideIcons.link)),
              ColonneTableau(
                  cle: 'centreCout',
                  libelle: 'Centre de coûts',
                  texte: (e) => libelleCentre(c, e['centreCout']),
                  rendu: (_, e) => Text(libelleCentre(c, e['centreCout']),
                      style: const TextStyle(color: JetonsShell.slate500, fontSize: 12, height: 16 / 12))),
              ColonneTableau(
                  cle: 'origine',
                  libelle: 'Origine',
                  texte: (e) => '${e['origine'] ?? ''}',
                  rendu: (_, e) => BadgeSigh('${e['origine'] ?? ''}',
                      ton: '${e['origine']}'.startsWith('Automatique') ? TonSigh.info : TonSigh.neutre)),
              ColonneTableau(
                  cle: 'statut',
                  libelle: 'Statut',
                  texte: (e) =>
                      '${statutsMetier['${e['statut']}']?.$1 ?? e['statut'] ?? ''}${_marque(col.actives, e) == null ? '' : ' — ${_marque(col.actives, e)}'}${desequilibrees.contains('${e['numero']}') ? ' — déséquilibrée' : ''}',
                  rendu: (_, e) {
                    final marque = _marque(col.actives, e);
                    final ko = desequilibrees.contains('${e['numero']}');
                    return marque == null && !ko
                        ? statutBadge(e['statut'])
                        : Wrap(spacing: 4, runSpacing: 2, children: [
                            statutBadge(e['statut']),
                            if (marque != null) BadgeSigh(marque, ton: TonSigh.attention, icone: LucideIcons.undo2),
                            if (ko) const BadgeSigh('Déséquilibrée', ton: TonSigh.danger, icone: LucideIcons.scale3d),
                          ]);
                  }),
            ],
          ),
        ]);
      },
    );
  }

  // -------------------------------------------------------------------------------------------------------------------------------------------
  // LA SAISIE EN PARTIE DOUBLE : plusieurs lignes, contrôle d'équilibre.
  // -------------------------------------------------------------------------------------------------------------------------------------------

  static List<OptionChamp> _optionsCentres(ContexteEcran c) => [
        for (final x in c.magasin.collection('centresCouts').actives) OptionChamp('${x['code']}', '${x['libelle']}')
      ];

  static List<ChampDef> _champsEntete(ContexteEcran c) => [
        const ChampDef(nom: 'date', libelle: 'Date de l’opération', type: TypeChamp.date, requis: true),
        ChampDef(
            nom: 'journal',
            libelle: 'Journal',
            type: TypeChamp.select,
            requis: true,
            // Lot CLO (16/11/2026, § 6) : CL et AN sont réservés au moteur (clôture, ouverture) — ni proposés ici, ni acceptés par la garde de la collection.
            options: [for (final j in cpaJournauxSaisissables) OptionChamp(j.$1, '${j.$1} — ${j.$2}')],
            aide: 'Les journaux CL (clôture) et AN (à-nouveaux) ne se saisissent pas : seuls les gestes de clôture et d’ouverture les écrivent.'),
        const ChampDef(nom: 'libelle', libelle: 'Libellé de l’opération', requis: true, col: ColChamp.plein),
        ChampDef(
            nom: 'centreCout',
            libelle: 'Centre de coûts',
            type: TypeChamp.select,
            options: _optionsCentres(c),
            aide:
                'Axe d’imputation analytique. Un centre manquant se crée depuis le bouton ci-dessous, sans quitter la saisie.'),
        const ChampDef(nom: 'piece', libelle: 'Référence de la pièce justificative'),
      ];

  void _saisie(BuildContext ctx, ContexteEcran c) {
    final col = c.magasin.collection('ecritures');
    final comptes = trierPar(c.magasin.collection('comptes').actives, (x) => x['num']);
    var form = ControleurFormulaire(_champsEntete(c), {'date': iso(c.aujourdhui)});
    final ajout = ControleurFormulaire([
      // « Compte », « Débit », « Crédit » et « Ajouter la ligne » sur UNE ligne, le compte le plus large (décision de l'utilisateur du 10/12/2026) ; écran étroit : tout s'empile.
      ChampDef(
          nom: 'compte',
          libelle: 'Compte',
          type: TypeChamp.select,
          col: ColChamp.deuxTiers,
          options: [for (final x in comptes) OptionChamp('${x['num']}', '${x['num']} — ${x['libelle']}')]),
      const ChampDef(nom: 'debit', libelle: 'Débit', type: TypeChamp.nombre, col: ColChamp.sixieme),
      const ChampDef(nom: 'credit', libelle: 'Crédit', type: TypeChamp.nombre, col: ColChamp.sixieme),
    ], {
      'compte': comptes.isEmpty ? '' : '${comptes.first['num']}',
      'debit': '0',
      'credit': '0'
    });
    final lignes = <Fiche>[];
    void Function(VoidCallback)? majModale;

    afficherModale<void>(ctx,
        titre: 'Nouvelle écriture comptable',
        sousTitre: 'Saisie en partie double — contrôle d’équilibre appliqué',
        taille: TailleModale.xl,
        corps: StatefulBuilder(builder: (mctx, maj) {
          majModale = maj;
          final td = lignes.fold<num>(0, (a, l) => a + n(l['debit']));
          final tc = lignes.fold<num>(0, (a, l) => a + n(l['credit']));
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FormulaireSigh(controleur: form),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: JetonsShell.slate50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: JetonsShell.slate200)),
              child: LayoutBuilder(builder: (_, k) {
                final bouton = BoutonSigh(
                    key: const Key('ecriture:ajouter-ligne'),
                    libelle: 'Ajouter la ligne',
                    icone: LucideIcons.plus,
                    onPressed: () {
                      final d = num.tryParse('${ajout['debit']}'.replaceAll(',', '.')) ?? 0;
                      final cr = num.tryParse('${ajout['credit']}'.replaceAll(',', '.')) ?? 0;
                      try {
                        cpaVerifierLigne(d, cr);
                      } on CpaRefus catch (r) {
                        _refus(ctx, r);
                        return;
                      }
                      final cmp = '${ajout['compte']}';
                      lignes.add({'compte': cmp, 'compteLibelle': cpaCompteLibelle(cmp), 'debit': d, 'credit': cr});
                      ajout.poser('debit', '0');
                      ajout.poser('credit', '0');
                      maj(() {});
                    });
                // Large : les trois champs et le bouton sur une rangée ; étroit (le formulaire empile déjà ses champs sous 600 px) : le bouton passe dessous.
                return k.maxWidth >= 800
                    ? Row(crossAxisAlignment: CrossAxisAlignment.end, children: [Expanded(child: FormulaireSigh(controleur: ajout)), const SizedBox(width: 8), bouton])
                    : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [FormulaireSigh(controleur: ajout), const SizedBox(height: 8), bouton]);
              }),
            ),
            const SizedBox(height: 16),
            if (lignes.isEmpty)
              const VideSigh('Aucune ligne saisie.', icone: LucideIcons.list)
            else
              Container(
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8), border: Border.all(color: JetonsShell.slate200)),
                child: Column(children: [
                  MiniTableauSigh(colonnes: [
                    ColonneMini('Compte', (x) => '${x['compte']} ${x['compteLibelle']}',
                        rendu: (x) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                              Text('${x['compte']}', style: mono.copyWith(fontWeight: FontWeight.w600)),
                              Text('${x['compteLibelle']}',
                                  style: const TextStyle(color: JetonsShell.slate400, fontSize: 12, height: 16 / 12)),
                            ])),
                    ColonneMini('Débit', (x) => n(x['debit']) != 0 ? m(x['debit']) : '—', droite: true),
                    ColonneMini('Crédit', (x) => n(x['credit']) != 0 ? m(x['credit']) : '—', droite: true),
                    ColonneMini('', (x) => '',
                        rendu: (x) => BoutonIcone(
                            icone: LucideIcons.x,
                            libelle: 'Retirer',
                            onPressed: () {
                              lignes.remove(x);
                              maj(() {});
                            })),
                  ], lignes: lignes),
                  Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(children: [
                        const Expanded(child: Text('TOTAUX', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14))),
                        Text(m(td), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                        const SizedBox(width: 24),
                        Text(m(tc), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                        const SizedBox(width: 48),
                      ])),
                ]),
              ),
            const SizedBox(height: 12),
            noteEquilibre(td, tc, saisie: true),
          ]);
        }),
        pied: (fermer) {
          void enregistrer(String statut) {
            final v = form.valider();
            if (v == null) {
              ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
              return;
            }
            try {
              final plates = cpaEcrituresDeSaisie(
                  date: '${v['date']}',
                  journal: '${v['journal']}',
                  libelle: '${v['libelle']}',
                  centreCout: '${v['centreCout'] ?? ''}',
                  piece: '${v['piece'] ?? ''}',
                  lignes: lignes,
                  statut: statut,
                  exercice: exerciceChoisi(c),
                  toutes: col.toutes,
                  exercices: c.magasin.collection('exercices').toutes);
              final crees = [for (final l in plates) col.inserer(l, prefixe: 'ECR')];
              fermer();
              ToastsSigh.afficher(ctx, 'Écriture ${plates.first['numero']} enregistrée (${crees.length} ligne(s)).',
                  type: TypeToast.succes,
                  detail: statut == 'validee' ? 'Validée et équilibrée.' : 'Enregistrée en brouillon.',
                  annuler: () {
                for (final r in crees) {
                  r.annuler();
                }
              });
            } on CpaRefus catch (r) {
              _refus(ctx, r);
            }
          }

          return [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            // Créer un centre de coûts sans quitter la saisie : attendre une livraison pour imputer une charge n'aurait pas de sens.
            BoutonSigh(
                libelle: 'Nouveau centre de coûts',
                icone: LucideIcons.target,
                variante: VarianteBouton.secondaire,
                onPressed: () => _nouveauCentre(ctx, c, (code) {
                      final valeurs = {for (final ch in form.champs) ch.nom: form[ch.nom]};
                      form = ControleurFormulaire(_champsEntete(c), {...valeurs, 'centreCout': code});
                      majModale?.call(() {});
                    })),
            BoutonSigh(
                libelle: 'Enregistrer en brouillon',
                variante: VarianteBouton.secondaire,
                onPressed: () => enregistrer('brouillon')),
            BoutonSigh(libelle: 'Valider l’écriture', icone: LucideIcons.check, onPressed: () => enregistrer('validee')),
          ];
        });
  }

  void _nouveauCentre(BuildContext ctx, ContexteEcran c, void Function(String code) apres) {
    final cf = ControleurFormulaire([
      const ChampDef(nom: 'libelle', libelle: 'Intitulé du centre', requis: true, col: ColChamp.plein),
      const ChampDef(nom: 'type', libelle: 'Type', type: TypeChamp.select, requis: true, options: [
        OptionChamp('exploitation', 'Centre d’exploitation'),
        OptionChamp('support', 'Centre de support'),
      ]),
      const ChampDef(nom: 'responsable', libelle: 'Responsable', col: ColChamp.plein),
    ]);
    afficherModale<void>(ctx,
        titre: 'Nouveau centre de coûts',
        taille: TailleModale.md,
        corps: FormulaireSigh(controleur: cf),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Créer',
                  icone: LucideIcons.plus,
                  onPressed: () {
                    final cv = cf.valider();
                    if (cv == null) return;
                    final col = c.magasin.collection('centresCouts');
                    final code = 'CC${(col.toutes.length + 1).toString().padLeft(2, '0')}';
                    col.inserer({
                      ...cv,
                      'code': code,
                      'source': 'Créé depuis la saisie comptable',
                      'statut': 'actif',
                    }, prefixe: 'CC');
                    fermer();
                    apres(code);
                    ToastsSigh.afficher(ctx, 'Centre « ${cv['libelle']} » créé et sélectionné.', type: TypeToast.succes);
                  }),
            ]);
  }
}

/// LA PIÈCE JOINTE RÉELLE d'une écriture (06/12/2026) : les documents comptables numérisés rattachés à la pièce (champ `ecritureNumero` du document), et le
/// rattachement d'un document encore orphelin. Le fichier lui-même vit dans « Documents comptables numérisés » ; rien n'est supprimé (détacher = vider le champ).
class _DocumentsDeLaPiece extends StatelessWidget {
  const _DocumentsDeLaPiece({required this.c, required this.numero});
  final ContexteEcran c;
  final String numero;

  @override
  Widget build(BuildContext context) {
    final col = c.magasin.collection(colDocumentsComptables);
    return ListenableBuilder(
        listenable: col,
        builder: (context, _) {
          final lies = [for (final d in col.actives) if ('${d['ecritureNumero'] ?? ''}' == numero) d];
          final orphelins = [for (final d in col.actives) if ('${d['ecritureNumero'] ?? ''}'.isEmpty) d];
          return CarteSigh(
              key: const Key('ecr:documents'),
              titre: 'Pièces jointes (documents numérisés)',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (lies.isEmpty)
                  const Text('Aucun document numérisé n’est rattaché à cette pièce.', style: TextStyle(color: JetonsShell.slate500, fontSize: 13, height: 18 / 13))
                else
                  for (final d in lies)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(children: [
                          Expanded(child: Text('${d['id']} — ${d['type'] ?? ''} ${d['numeroPiece'] ?? ''} — ${d['tiers'] ?? ''}', style: const TextStyle(fontSize: 13, height: 18 / 13))),
                          BoutonSigh(libelle: 'Ouvrir', icone: LucideIcons.fileSearch, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => c.aller('m12-documents-numerises')),
                          if (c.droit.editer) ...[
                            const SizedBox(width: 6),
                            BoutonSigh(libelle: 'Détacher', icone: LucideIcons.unlink, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => col.mettreAJour(d['id'], {'ecritureNumero': null})),
                          ],
                        ])),
                if (c.droit.editer && orphelins.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: BoutonSigh(
                          key: const Key('ecr:associer-document'),
                          libelle: 'Associer un document numérisé',
                          icone: LucideIcons.paperclip,
                          taille: TailleBouton.sm,
                          onPressed: () {
                            final f = ControleurFormulaire([
                              ChampDef(nom: 'doc', libelle: 'Document orphelin', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [
                                for (final d in orphelins) OptionChamp('${d['id']}', '${d['id']} — ${d['type'] ?? ''} ${d['numeroPiece'] ?? ''} — ${d['tiers'] ?? ''}')
                              ]),
                            ]);
                            afficherModale<void>(context,
                                titre: 'Associer un document à la pièce $numero',
                                corps: FormulaireSigh(controleur: f),
                                pied: (fermer) => [
                                      BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
                                      BoutonSigh(
                                          libelle: 'Associer',
                                          icone: LucideIcons.paperclip,
                                          onPressed: () {
                                            final v = f.valider();
                                            if (v == null) return;
                                            col.mettreAJour(v['doc'], {'ecritureNumero': numero});
                                            fermer();
                                          }),
                                    ]);
                          })),
                ],
              ]));
        });
  }
}
