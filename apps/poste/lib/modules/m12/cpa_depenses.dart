import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../documents/ocr_poste.dart';
import '../../documents/panneau_scan.dart';
import '../../documents/service_fichiers.dart';
import '../../donnees/magasin.dart';
import '../../donnees/gestes_magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m6/points_commun.dart' show champUnique, commande;
import 'cpa_commun.dart';

/// `m12-depenses` — « Dépenses journalières » : saisie au fil de l'eau des charges de trésorerie directes, avec justificatif, écriture automatique et
/// historique. Une dépense produit UNE ÉCRITURE PLATE PAR LIGNE de même numéro de pièce (un débit par ligne de charge, un crédit de trésorerie du
/// total), contrôlée ÉQUILIBRÉE avant d'être posée (RG-10) et créée EN BROUILLON. Le justificatif n'est pas bloquant mais il est COMPTÉ. Une pièce porte
/// UNE OU PLUSIEURS lignes ; le montant est LEUR SOMME. QUATRE indicateurs (la « dépense moyenne » est retirée).
///
/// Écarts : E712 la référence se lit sur les dépenses existantes (la maquette lisait un compteur de page) ; E714 un exercice clos est refusé AVANT toute
/// écriture ; E719 le journal d'une dépense par banque est `BQE`, code absent du référentiel ; E726 (levé le 10/12/2026) : la FACTURE se joint en fichier (PDF
/// ou image) par le service des pièces commun — rangée parmi les documents comptables numérisés (famille `comptable`), rattachée à la dépense par
/// `documentId`, envoyée chez la mère, journalisée, retirée par archivage ; le nom d'un reçu papier reste saisissable ; E727 annuler une dépense qui
/// vient d'être saisie archive aussi son écriture.
/// Les commandes d'écriture sont ABSENTES sans le droit de l'écran : « Nouvelle dépense » et « Modifier » → `editer`, « Archiver » → `annuler`.
class EcranDepenses extends StatefulWidget with EcranMaquette {
  const EcranDepenses({super.key});

  @override
  String get titre => 'Dépenses journalières';

  @override
  String get description =>
      'Saisie au fil de l’eau des charges de trésorerie directes, avec justificatif, écriture automatique et historique.';

  @override
  String get regle =>
      'Une dépense de trésorerie constate une charge et sort de l’argent : elle produit une écriture débit charge / crédit trésorerie, contrôlée équilibrée avant d’être posée et créée en brouillon — la validation comptable reste un geste humain. Le justificatif n’est pas bloquant mais il est compté : une charge sans reçu est une charge contestable.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      BoutonSigh(
          libelle: 'Écritures comptables',
          icone: LucideIcons.pencilLine,
          variante: VarianteBouton.secondaire,
          onPressed: () => c.aller('m12-ecritures')),
    ];
  }

  @override
  State<EcranDepenses> createState() => _EtatDepenses();
}

class _EtatDepenses extends State<EcranDepenses> {
  ControleurFormulaire? _du, _au;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_du != null) return;
    // La plage de dates survit au redessin : la remettre à zéro à chaque saisie ferait perdre le filtre au moment où l'on s'en sert le plus.
    _du = champUnique(const ChampDef(nom: 'du', libelle: 'Du', type: TypeChamp.date, col: ColChamp.plein), '');
    _au = champUnique(const ChampDef(nom: 'au', libelle: 'Au', type: TypeChamp.date, col: ColChamp.plein), '');
    _du!.addListener(_maj);
    _au!.addListener(_maj);
  }

  void _maj() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _du?.removeListener(_maj);
    _au?.removeListener(_maj);
    _du?.dispose();
    _au?.dispose();
    super.dispose();
  }

  bool _dansPlage(Fiche r) {
    final d = '${r['date'] ?? ''}'.padRight(10).substring(0, 10).trim();
    final du = '${_du!['du'] ?? ''}', au = '${_au!['au'] ?? ''}';
    if (du.isNotEmpty && d.compareTo(du) < 0) return false;
    if (au.isNotEmpty && d.compareTo(au) > 0) return false;
    return true;
  }

  /// E715 levé : les comptes de charge proposables viennent de la collection `comptes` (un compte créé à l'écran y figure).
  List<(String, String)> _comptesCharge(ContexteEcran c) => cpaComptesCharge(comptes: c.magasin.collection('comptes').actives);

  Fiche? _tresorerie(ContexteEcran c, Object? id) {
    for (final b in c.magasin.collection('banques').actives) {
      if (b['id'] == id) return b;
    }
    return null;
  }

  // -------------------------------------------------------------------------------------------------------------------------------------------
  // L'ÉCRITURE : posée, refaite, archivée avec la dépense — jamais à moitié
  // -------------------------------------------------------------------------------------------------------------------------------------------

  /// `poserEcriture` : les lignes plates en BROUILLON ; rend leurs identifiants (on les retient TOUS : archiver une dépense archive l'écriture entière).
  List<Object?> _poser(BuildContext ctx, ContexteEcran c, Fiche dep) {
    final col = c.magasin.collection('ecritures');
    try {
      final lignes = cpaEcrituresDepense(dep, _tresorerie(c, dep['compteTresorerie']), exercices: c.magasin.collection('exercices').toutes);
      // RG-10 (06/12/2026) : une écriture automatique déséquilibrée n'est jamais écrite, brouillon compris.
      cpaExigerEquilibre(lignes, origine: 'Écriture de dépense');
      final posees = [for (final l in lignes) col.inserer(l, prefixe: 'ECR').fiche];
      c.magasin.journaliser('Écriture de dépense', 'M12', 'Ecriture', '${dep['reference']}', null,
          {'debit': lignes.fold<num>(0, (a, l) => a + n(l['debit'])), 'credit': lignes.fold<num>(0, (a, l) => a + n(l['credit'])), 'lignes': posees.length});
      return [for (final p in posees) p['id']];
    } on CpaRefus catch (e) {
      ToastsSigh.afficher(ctx, e.message, type: TypeToast.erreur, detail: e.detail);
      c.magasin.journaliser('Écriture de dépense refusée — déséquilibre', 'M12', 'Ecriture', '${dep['reference']}', null, {'motif': e.detail}, succes: false);
      return const [];
    } on EcritureRefusee catch (e) {
      // La garde de la collection (exercice en clôture ou clos, relu au magasin) peut refuser APRÈS le pré-contrôle de la liasse : refus nommé, jamais une exception muette.
      ToastsSigh.afficher(ctx, 'Écriture refusée.', type: TypeToast.erreur, detail: e.motif);
      return const [];
    }
  }

  /// Une dépense dont une ligne d'écriture est VALIDÉE est figée (écriture intangible, AUDCIF art. 19-20 ; référentiel SYSCOHADA du 07/12/2026) : ni modification ni archivage,
  /// la correction passe par la contre-passation de l'écriture (Écritures comptables).
  bool _figee(ContexteEcran c, Fiche r) {
    final ids = _idsEcritures(r).map((x) => '$x').toSet();
    return ids.isNotEmpty && c.magasin.collection('ecritures').actives.any((e) => ids.contains('${e['id']}') && e['statut'] == 'validee');
  }

  List<Object?> _idsEcritures(Fiche r) {
    final ids = r['ecritureIds'];
    return [
      for (final x in (ids is List ? ids : [r['ecritureId']]))
        if (x != null && x != '' && x != false) x
    ];
  }

  // -------------------------------------------------------------------------------------------------------------------------------------------
  // LA SAISIE : une pièce, une ou plusieurs lignes
  // -------------------------------------------------------------------------------------------------------------------------------------------

  List<ChampDef> _champs(ContexteEcran c) => [
        const ChampDef(nom: 'date', libelle: 'Date de la transaction', type: TypeChamp.date, requis: true),
        ChampDef(
            nom: 'compteTresorerie',
            libelle: 'Compte de trésorerie',
            type: TypeChamp.select,
            requis: true,
            options: [for (final b in c.magasin.collection('banques').actives) OptionChamp('${b['id']}', '${b['intitule']}')],
            aide: 'D’où l’argent est sorti.'),
        ChampDef(
            nom: 'categorie',
            libelle: 'Catégorie de dépenses',
            type: TypeChamp.select,
            requis: true,
            options: [for (final k in cpaCategoriesDepense) OptionChamp(k.$1, k.$2)],
            aide:
                'La lecture de gestion, distincte du compte : c’est elle que lit la Direction, qui ne raisonne pas en numéros de compte.'),
        const ChampDef(
            nom: 'libelle',
            libelle: 'Objet de la pièce (facultatif)',
            // Même rangée que la catégorie (demande du 10/12/2026) : deux colonnes sur grand écran, empilées sous 600 px (règle du formulaire du kit).
            col: ColChamp.demi,
            indicatif: 'Repris de la première ligne si vide',
            aide: 'La pièce porte SES LIGNES ci-dessous : le montant total est leur somme, jamais saisi à part.'),
      ];

  /// Le formulaire d'UNE ligne (libellé, compte de charge SYSCOHADA, montant ≥ 1), à l'ajout comme à la modification.
  void _formLigne(BuildContext ctx, Fiche? valeurs, void Function(Fiche) surValide, List<(String, String)> comptesCharge) {
    final f = ControleurFormulaire([
      const ChampDef(nom: 'libelle', libelle: 'Libellé de la ligne', requis: true, col: ColChamp.plein),
      ChampDef(
          nom: 'compteCharge',
          libelle: 'Compte de charge (SYSCOHADA)',
          type: TypeChamp.select,
          requis: true,
          options: [for (final k in comptesCharge) OptionChamp(k.$1, '${k.$1} — ${k.$2}')]),
      ChampDef(
          nom: 'montant',
          libelle: 'Montant (FCFA)',
          type: TypeChamp.nombre,
          requis: true,
          valider: (v, _) => (num.tryParse('$v'.replaceAll(',', '.')) ?? 0) < 1 ? 'La valeur doit être supérieure ou égale à 1.' : null),
    ], valeurs == null ? {} : {'libelle': valeurs['libelle'], 'compteCharge': valeurs['compteCharge'], 'montant': '${valeurs['montant']}'});
    afficherModale<void>(ctx,
        titre: valeurs == null ? 'Ajouter une ligne' : 'Modifier la ligne',
        taille: TailleModale.lg,
        corps: FormulaireSigh(controleur: f),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: valeurs == null ? 'Ajouter' : 'Enregistrer',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = f.valider();
                    if (v == null) return;
                    surValide({
                      'libelle': '${v['libelle']}',
                      'compteCharge': '${v['compteCharge']}',
                      'montant': num.parse('${v['montant']}'.replaceAll(',', '.')),
                    });
                    fermer();
                  }),
            ]);
  }

  /// `editeurLignes` : la table des lignes DANS la modale — ajout, édition, suppression ; le total est la somme.
  Widget _editeurLignes(BuildContext ctx, ContexteEcran c, List<Fiche> lignes, void Function(VoidCallback) maj) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: JetonsShell.slate200)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const LibelleChamp('Lignes de la dépense *'),
        if (lignes.isEmpty)
          const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Aucune ligne — la pièce en exige au moins une.',
                  style: TextStyle(color: JetonsShell.slate400, fontSize: 12, height: 16 / 12)))
        else ...[
          for (final (i, l) in lignes.indexed)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Expanded(
                      flex: 4,
                      child: Text(
                          '${l['libelle']}${l['luParMachine'] == true ? ' — $ocrMentionLuParMachine' : ''}${'${l['compteCharge'] ?? ''}'.isEmpty ? ' (compte de charge à choisir)' : ''}',
                          style: TextStyle(fontSize: 14, height: 20 / 14, color: l['luParMachine'] == true ? JetonsShell.warning700 : null))),
                  Expanded(
                      flex: 1,
                      child: Text('${l['compteCharge']}', style: mono.copyWith(color: JetonsShell.slate500))),
                  SizedBox(
                      width: 100,
                      child: Text(m(l['montant']), textAlign: TextAlign.right, style: const TextStyle(fontSize: 14, height: 20 / 14))),
                  BoutonIcone(
                      icone: LucideIcons.pencil,
                      libelle: 'Modifier la ligne',
                      onPressed: () => _formLigne(ctx, l, (v) => maj(() => lignes[i] = v), _comptesCharge(c))),
                  BoutonIcone(
                      icone: LucideIcons.trash2,
                      libelle: 'Retirer la ligne',
                      onPressed: () => maj(() => lignes.removeAt(i))),
                ])),
          const Divider(height: 8, color: JetonsShell.slate300),
          Row(children: [
            Expanded(
                flex: 5,
                child: Text('TOTAL — ${lignes.length} ligne(s)',
                    style: const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600))),
            SizedBox(
                width: 100,
                child: Text(m(lignes.fold<num>(0, (a, l) => a + n(l['montant']))),
                    textAlign: TextAlign.right, style: const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600))),
            const SizedBox(width: 80),
          ]),
        ],
        const SizedBox(height: 8),
        BoutonSigh(
            libelle: 'Ajouter une ligne',
            icone: LucideIcons.plus,
            taille: TailleBouton.sm,
            variante: VarianteBouton.secondaire,
            onPressed: () => _formLigne(ctx, null, (v) => maj(() => lignes.add(v)), _comptesCharge(c))),
      ]),
    );
  }

  ControleurFormulaire _champJustificatif(Fiche? r) => ControleurFormulaire([
        ChampDef(
            nom: 'justificatif',
            libelle: 'Reçu / facture (nom du fichier joint)',
            col: ColChamp.plein,
            aide:
                'Facultatif, mais une dépense sans justificatif est signalée : c’est la première pièce qu’un contrôle réclame. Joindre le fichier de la facture ci-dessus ; sans fichier (reçu papier), en saisir ici la référence.')
      ], {
        'justificatif': (r?['justificatif'] as Map?)?['nom'] ?? ''
      });

  Fiche? _justificatif(String nom, Fiche? ancien) {
    final t = nom.trim();
    if (t.isEmpty) return ancien;
    return {'nom': t, 'type': t.toLowerCase().endsWith('.pdf') ? 'application/pdf' : 'image/jpeg'};
  }

  // -------------------------------------------------------------------------------------------------------------------------------------------
  // LA FACTURE JOINTE (demande du 10/12/2026) : le mécanisme des pièces d'achat (M7) et des pertes (M6) — une fiche de document comptable numérisé
  // (famille `comptable`), rattachée à la dépense par `documentId` ; le fichier part chez la mère par le service des pièces (nom normalisé, empreinte,
  // journal RG-12) ; un remplacement garde l'ancienne version, un retrait la range aux versions antérieures (RG-14). Facultative : aucune règle ne l'impose.
  // -------------------------------------------------------------------------------------------------------------------------------------------

  /// Choisit le fichier de la facture (PDF ou image) et le contrôle AVANT l'enregistrement (format, taille) : un refus se nomme, rien n'est retenu.
  Future<ScanChoisi?> _choisirFacture(BuildContext ctx, ContexteEcran c) async {
    final f = await SelecteursScan.choisir(docFamilleComptable);
    if (f == null || !ctx.mounted) return null;
    final refus = docControlerDepot(
        octets: f.octets, nomOrigine: f.nom, famille: docReglesDe(docFamilleComptable), tailleMaxReglee: ServiceFichiers.de(c.magasin).tailleMax());
    if (refus != null) {
      annoncerRefus(ctx, refus);
      return null;
    }
    return f;
  }

  /// La fiche du document comptable de la facture d'une dépense : celle qui est rattachée, sinon créée et rattachée (`documentId`).
  static Object? documentFacture(ContexteEcran c, Fiche dep) {
    final docs = c.magasin.collection(famillesDocuments[docFamilleComptable]!.collection);
    final id = dep['documentId'];
    if (id != null && docs.parId(id) != null) return id;
    final d = docs.inserer({
      'type': 'Facture fournisseur',
      'date': dep['date'],
      'numeroPiece': dep['reference'],
      'natureTiers': 'fournisseur',
      'tiers': '${dep['fournisseur'] ?? ''}',
      'montant': dep['montant'],
      'observations': 'Facture de la dépense ${dep['reference']}${'${dep['libelle'] ?? ''}'.isEmpty ? '' : ' — ${dep['libelle']}'}',
      'origine': 'M12',
      'pieceDepense': dep['reference'],
      'statut': 'actif',
    }, prefixe: 'DCN').fiche;
    c.magasin.collection('depenses').mettreAJour(dep['id'], {'documentId': d['id']});
    return d['id'];
  }

  /// Le scan de la facture d'une dépense (`null` : aucun fichier joint).
  static Map<String, Object?>? scanFacture(ContexteEcran c, Fiche dep) {
    final id = dep['documentId'];
    if (id == null) return null;
    final d = c.magasin.collection(famillesDocuments[docFamilleComptable]!.collection).parId(id);
    return d == null ? null : docScan(d);
  }

  /// Le justificatif COMPTÉ suit le fichier : joint, il vaut reçu (s'il n'y en avait pas) ; retiré, le justificatif qu'il avait posé tombe.
  static void accorderJustificatif(ContexteEcran c, Object? depId) {
    final col = c.magasin.collection('depenses');
    final dep = col.parId(depId);
    if (dep == null) return;
    final scan = scanFacture(c, dep);
    final j = dep['justificatif'];
    if (scan != null && j == null) {
      col.mettreAJour(depId, {'justificatif': {'nom': '${scan['nom']}', 'type': '${scan['mime']}', 'fichier': true}});
    } else if (scan == null && j is Map && j['fichier'] == true) {
      col.mettreAJour(depId, {'justificatif': null});
    }
  }

  /// Dépose la facture choisie dans la modale, une fois la dépense écrite. Un échec ne défait pas la dépense (la facture n'est pas bloquante) : il se dit,
  /// avec le geste (joindre depuis la fiche de la dépense).
  Future<void> _deposerFacture(BuildContext ctx, ContexteEcran c, Object? depId, ScanChoisi f) async {
    final dep = c.magasin.collection('depenses').parId(depId);
    if (dep == null) return;
    try {
      final docId = documentFacture(c, dep);
      final r = await ServiceFichiers.de(c.magasin).deposer(famille: docFamilleComptable, ficheId: docId, nomOrigine: f.nom, octets: f.octets);
      accorderJustificatif(c, depId);
      if (ctx.mounted) {
        ToastsSigh.afficher(ctx, r.remplacement ? 'Facture remplacée : l’ancienne version est conservée.' : 'Facture jointe à la dépense.',
            type: TypeToast.succes, detail: '${r.scan['nomNormalise']}');
      }
    } on DocAvertissement catch (a) {
      if (ctx.mounted) {
        ToastsSigh.afficher(ctx, 'Facture non jointe.', type: TypeToast.attention, detail: '${a.motif} La joindre depuis la fiche de la dépense pour confirmer.');
      }
    } on DocErreur catch (e) {
      if (ctx.mounted) {
        ToastsSigh.afficher(ctx, 'Dépense enregistrée, facture non jointe.',
            type: TypeToast.attention, detail: '${e.motif} Code ${e.code}. ${e.geste} Puis la joindre depuis la fiche de la dépense.');
      }
    }
  }

  /// Le champ « Facture de la dépense » de la modale : choisir, voir le fichier retenu, l'écarter avant l'enregistrement.
  Widget _champFacture(BuildContext ctx, ContexteEcran c, Fiche? r, ScanChoisi? choisie, void Function(ScanChoisi?) poser) {
    final dejaJointe = r == null ? null : scanFacture(c, r);
    final svc = ServiceFichiers.de(c.magasin);
    return Column(key: const Key('depense:facture'), crossAxisAlignment: CrossAxisAlignment.start, children: [
      const LibelleChamp('Facture de la dépense (PDF ou image, facultatif)'),
      if (choisie != null)
        Row(children: [
          const Icon(LucideIcons.paperclip, size: 16, color: JetonsShell.slate500),
          const SizedBox(width: 8),
          Expanded(
              child: Text('${choisie.nom} — ${docPoids(choisie.octets.length)}${dejaJointe != null ? ' (remplacera la facture jointe)' : ''}',
                  key: const Key('depense:facture-choisie'), style: const TextStyle(fontSize: 14, height: 20 / 14))),
          BoutonIcone(icone: LucideIcons.x, libelle: 'Écarter le fichier choisi', onPressed: () => poser(null)),
        ])
      else if (dejaJointe != null)
        Text('Facture déjà jointe : ${dejaJointe['nom']}. En choisir une autre la remplacera ; l’ancienne version reste conservée.',
            style: const TextStyle(color: JetonsShell.slate600, fontSize: 12, height: 16 / 12)),
      const SizedBox(height: 6),
      BoutonSigh(
          key: const Key('depense:joindre-facture'),
          libelle: choisie == null && dejaJointe == null ? 'Joindre la facture' : 'Choisir un autre fichier',
          icone: LucideIcons.paperclip,
          taille: TailleBouton.sm,
          variante: VarianteBouton.secondaire,
          onPressed: () async {
            final f = await _choisirFacture(ctx, c);
            if (f != null) poser(f);
          }),
      const SizedBox(height: 6),
      Text(
          'PDF, JPEG ou PNG, jusqu’à ${docPoids(svc.tailleMax())}${svc.tailleMaxValidee ? '' : ' (valeur proposée, à valider)'}. Le fichier part chez la mère à l’enregistrement ; il se rouvre depuis la fiche de la dépense.',
          style: const TextStyle(color: JetonsShell.slate500, fontSize: 12, height: 16 / 12)),
    ]);
  }

  /// La facture du fournisseur (facultatif) : fournisseur de la liste EXISTANTE, IFU, n° de facture, montants lus. Ce que la machine lit s'y PRÉREMPLIT (décision du 10/12/2026).
  ControleurFormulaire _champsFacturier(ContexteEcran c, Fiche? r) => ControleurFormulaire([
        ChampDef(
            nom: 'fournisseurId',
            libelle: 'Fournisseur',
            type: TypeChamp.select,
            sansPreselection: true,
            col: ColChamp.demi,
            options: [const OptionChamp('', '—'), for (final x in c.magasin.collection('fournisseurs').actives) OptionChamp('${x['id']}', '${x['nom']}')]),
        const ChampDef(nom: 'ifuFournisseur', libelle: 'IFU du fournisseur', col: ColChamp.demi, indicatif: '13 chiffres'),
        const ChampDef(nom: 'numeroFacture', libelle: 'N° de facture', col: ColChamp.demi),
        const ChampDef(nom: 'montantTTC', libelle: 'Montant TTC lu (FCFA)', type: TypeChamp.nombre, col: ColChamp.demi),
        const ChampDef(nom: 'montantHT', libelle: 'Montant HT (FCFA)', type: TypeChamp.nombre, col: ColChamp.demi),
        const ChampDef(nom: 'montantTVA', libelle: 'TVA (FCFA)', type: TypeChamp.nombre, col: ColChamp.demi),
      ], {
        'fournisseurId': r?['fournisseurId'] ?? '',
        'ifuFournisseur': r?['ifuFournisseur'] ?? '',
        'numeroFacture': r?['numeroFacture'] ?? '',
        'montantTTC': r?['montantTTC'] == null ? '' : '${r!['montantTTC']}',
        'montantHT': r?['montantHT'] == null ? '' : '${r!['montantHT']}',
        'montantTVA': r?['montantTVA'] == null ? '' : '${r!['montantTVA']}',
      });

  /// La modale de saisie : [r] = `null` pour une nouvelle dépense, la fiche pour la modifier.
  void _saisie(BuildContext ctx, ContexteEcran c, {Fiche? r}) {
    final edition = r != null;
    final f = ControleurFormulaire(_champs(c),
        edition ? {...r, 'date': r['date']} : {'date': iso(c.aujourdhui), 'categorie': 'fonctionnement'});
    final lignes = edition ? [for (final l in cpaLignesDepense(r)) {...l}] : <Fiche>[];
    final fichier = _champJustificatif(r);
    final facturier = _champsFacturier(c, r);
    final lecture = LectureFactureDepense();
    final depenses = c.magasin.collection('depenses');
    ScanChoisi? facture;
    afficherModale<void>(ctx,
        titre: edition ? 'Modifier la dépense — ${r['reference']}' : 'Nouvelle dépense',
        sousTitre: edition
            ? 'L’écriture liée sera refaite. Elle repart en brouillon.'
            : 'Une pièce, une ou plusieurs lignes de charge — le total est leur somme.',
        taille: TailleModale.lg,
        corps: StatefulBuilder(
            builder: (mctx, maj) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  FormulaireSigh(controleur: f),
                  const SizedBox(height: 12),
                  _editeurLignes(ctx, c, lignes, maj),
                  const SizedBox(height: 12),
                  _champFacture(ctx, c, r, facture, (choisie) {
                    maj(() => facture = choisie);
                    // LECTURE AUTOMATIQUE au choix du fichier quand le moteur local est prêt (décision du 10/12/2026) ; sinon le bouton « Lire la facture ».
                    if (choisie != null && (OcrPoste.de(c.magasin)?.pret ?? false)) lecture.lire(c, choisie, f, facturier, lignes, () => maj(() {}));
                  }),
                  const SizedBox(height: 8),
                  // LA LECTURE DE LA FACTURE PAR LA MACHINE (décision de l'utilisateur du 10/12/2026) : locale (Tesseract), jamais un service en ligne ; les champs trouvés sont
                  // PRÉREMPLIS et marqués « lu par la machine — à vérifier » ; le comptable corrige puis enregistre lui-même.
                  lecture.construire(c, facture, () => lecture.lire(c, facture!, f, facturier, lignes, () => maj(() {}))),
                  const SizedBox(height: 12),
                  const LibelleChamp('Facture du fournisseur (facultatif)'),
                  FormulaireSigh(controleur: facturier),
                  const SizedBox(height: 12),
                  if (edition && r['justificatif'] != null) ...[
                    NoteSigh(
                        'Reçu déjà joint : ${(r['justificatif'] as Map)['nom']}. Saisir un autre nom le remplacera.',
                        icone: LucideIcons.paperclip),
                    const SizedBox(height: 12),
                  ],
                  FormulaireSigh(controleur: fichier),
                ])),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Enregistrer',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = f.valider();
                    if (v == null) return;
                    // Une ligne PRÉREMPLIE par la machine n'a pas de compte de charge : le comptable le choisit (rien n'est imputé à sa place).
                    if (lignes.any((l) => '${l['compteCharge'] ?? ''}'.isEmpty)) {
                      ToastsSigh.afficher(ctx, 'Compte de charge à choisir.',
                          type: TypeToast.erreur, detail: 'Une ligne lue par la machine n’a pas encore son compte de charge : la modifier pour le choisir (COMPTE_CHARGE_REQUIS).');
                      return;
                    }
                    final vf = facturier.valider();
                    if (vf == null) return;
                    final refusIfu = '${vf['ifuFournisseur'] ?? ''}'.trim().isEmpty || RegExp(r'^\d{13}$').hasMatch('${vf['ifuFournisseur']}'.replaceAll(' ', ''))
                        ? null
                        : 'L’IFU saisi n’a pas 13 chiffres (IFU_INVALIDE) : le corriger ou le vider.';
                    if (refusIfu != null) {
                      ToastsSigh.afficher(ctx, 'IFU du fournisseur invalide.', type: TypeToast.erreur, detail: refusIfu);
                      return;
                    }
                    final four = c.magasin.collection('fournisseurs').parId(vf['fournisseurId']);
                    num? nb(Object? x) => num.tryParse('${x ?? ''}'.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'));
                    final champsFacture = <String, Object?>{
                      'fournisseurId': four?['id'],
                      'fournisseur': four?['nom'],
                      'ifuFournisseur': '${vf['ifuFournisseur'] ?? ''}'.replaceAll(' ', '').isEmpty ? null : '${vf['ifuFournisseur']}'.replaceAll(' ', ''),
                      'numeroFacture': '${vf['numeroFacture'] ?? ''}'.trim().isEmpty ? null : '${vf['numeroFacture']}'.trim(),
                      'montantTTC': nb(vf['montantTTC']),
                      'montantHT': nb(vf['montantHT']),
                      'montantTVA': nb(vf['montantTVA']),
                      if (lecture.extraction != null) 'extractionOcr': lecture.trace(c, v, champsFactureLus: vf, lignes: lignes),
                    };
                    final CpaTotauxDepense t;
                    try {
                      t = cpaTotauxDepense('${v['libelle'] ?? ''}', lignes);
                    } on CpaRefus catch (e) {
                      ToastsSigh.afficher(ctx, e.message, type: TypeToast.erreur);
                      return;
                    }
                    // Un exercice clos refuse AVANT toute écriture (E714) : rien n'est écrit, ni la dépense ni son écriture.
                    final clos = cpaGardeEcriture(v['date'], exercices: c.magasin.collection('exercices').toutes);
                    if (clos != null) {
                      ToastsSigh.afficher(ctx, 'Écriture refusée.', type: TypeToast.erreur, detail: clos);
                      return;
                    }
                    // Même garde que celle de la collection (exercices du MAGASIN : en clôture ou clos par validation), contrôlée AVANT toute écriture.
                    final gardeMagasin = cpcGardeEcritures(c.magasin.collection('exercices').toutes, v['date'], role: acteur(c).role, gestes: gestesDuMagasin(c.magasin));
                    if (gardeMagasin != null) {
                      ToastsSigh.afficher(ctx, 'Écriture refusée.', type: TypeToast.erreur, detail: gardeMagasin);
                      return;
                    }
                    if (!edition) {
                      final rec = depenses.inserer({
                        'reference': cpaReferenceDepense('${v['date']}', depenses.toutes),
                        'date': '${v['date']}',
                        'lignes': t.lignes,
                        'montant': t.montant,
                        'libelle': t.libelle,
                        'compteCharge': t.compteCharge,
                        'compteTresorerie': '${v['compteTresorerie']}',
                        'categorie': '${v['categorie']}',
                        'justificatif': _justificatif('${fichier['justificatif']}', null),
                        ...champsFacture,
                        'saisiPar': acteur(c).nom.isEmpty ? 'Utilisateur' : acteur(c).nom,
                        'saisiLe': iso(c.aujourdhui),
                        'statut': 'actif',
                      }, prefixe: 'DEP').fiche;
                      final ids = _poser(ctx, c, rec);
                      if (ids.isEmpty) {
                        // Une dépense sans contrepartie comptable ne reste pas au registre : archivée (RG-14), le refus est déjà annoncé.
                        depenses.archiver(rec['id']);
                        c.magasin.journaliser('Dépense annulée, écriture non posée', 'M12', 'Depense', '${rec['reference']}', null, {'motif': 'écriture refusée'}, succes: false);
                        return;
                      }
                      depenses.mettreAJour(rec['id'], {'ecritureId': ids.first, 'ecritureIds': ids});
                      lecture.journaliser(c, rec);
                      fermer();
                      ToastsSigh.afficher(ctx, 'Dépense enregistrée.',
                          type: TypeToast.succes,
                          detail:
                              '${money(rec['montant'])} en ${t.lignes.length} ligne(s) — écriture ${ids.isNotEmpty ? 'en brouillon, à valider' : 'non posée'}${rec['justificatif'] != null || facture != null ? '' : ' · sans justificatif'}',
                          annuler: () {
                            // E727 : annuler la saisie archive la dépense ET son écriture, jamais l'une sans l'autre ; la fiche de sa facture aussi (RG-14).
                            final docId = depenses.parId(rec['id'])?['documentId'];
                            depenses.archiver(rec['id']);
                            for (final id in ids) {
                              c.magasin.collection('ecritures').archiver(id);
                            }
                            if (docId != null) c.magasin.collection(famillesDocuments[docFamilleComptable]!.collection).archiver(docId);
                          },
                          messageAnnulation: 'Dépense annulée.');
                      if (facture != null) _deposerFacture(ctx, c, rec['id'], facture!);
                    } else {
                      final annulerMaj = depenses.mettreAJour(r['id'], {
                        'date': '${v['date']}',
                        'lignes': t.lignes,
                        'montant': t.montant,
                        'libelle': t.libelle,
                        'compteCharge': t.compteCharge,
                        'compteTresorerie': '${v['compteTresorerie']}',
                        'categorie': '${v['categorie']}',
                        'justificatif': _justificatif('${fichier['justificatif']}', r['justificatif'] as Fiche?),
                        ...champsFacture,
                      });
                      // La NOUVELLE écriture se pose d'abord : refusée, rien ne change (la dépense est rétablie, l'ancienne écriture reste).
                      final ids = _poser(ctx, c, depenses.parId(r['id'])!);
                      if (ids.isEmpty) {
                        annulerMaj();
                        ToastsSigh.afficher(ctx, 'Dépense non modifiée.',
                            type: TypeToast.attention, detail: 'La nouvelle écriture n’a pas pu être posée : la dépense et son écriture restent comme avant.');
                        return;
                      }
                      // On archive TOUTES les lignes de l'ancienne : en laisser une seule déséquilibrerait le journal.
                      for (final id in _idsEcritures(r)) {
                        c.magasin.collection('ecritures').archiver(id);
                      }
                      depenses.mettreAJour(r['id'], {'ecritureId': ids.first, 'ecritureIds': ids});
                      lecture.journaliser(c, depenses.parId(r['id']) ?? r);
                      fermer();
                      ToastsSigh.afficher(ctx, 'Dépense modifiée.',
                          type: TypeToast.succes, detail: 'L’écriture a été refaite et repart en brouillon.');
                      if (facture != null) _deposerFacture(ctx, c, r['id'], facture!);
                    }
                  }),
            ]);
  }

  Future<void> _archiver(BuildContext ctx, ContexteEcran c, Fiche r) async {
    final ok = await confirmerSigh(ctx,
        titre: 'Archiver la dépense ${r['reference']} ?',
        message:
            'La dépense et son écriture sont archivées, jamais supprimées. Elles restent consultables depuis la corbeille.',
        libelleOk: 'Archiver',
        dangereux: true);
    if (!ok || !ctx.mounted) return;
    final annuler = _effetArchiver(c, r);
    ToastsSigh.afficher(ctx, 'Dépense archivée.', type: TypeToast.succes, annuler: annuler, messageAnnulation: 'Archivage annulé.');
  }

  /// L'écriture d'archivage d'une dépense (elle et ses écritures) : commune à la commande de ligne et à l'archivage de la sélection.
  VoidCallback _effetArchiver(ContexteEcran c, Fiche r) {
    final ids = _idsEcritures(r);
    final docs = c.magasin.collection(famillesDocuments[docFamilleComptable]!.collection);
    final undo = [
      c.magasin.collection('depenses').archiver(r['id']),
      for (final id in ids) c.magasin.collection('ecritures').archiver(id),
      // La fiche de sa facture suit la dépense aux archives (RG-14) : le fichier reste chez la mère.
      if (r['documentId'] != null && docs.parId(r['documentId'])?['statut'] == 'actif') docs.archiver(r['documentId']),
    ];
    return () {
      for (final u in undo) {
        u();
      }
    };
  }

  // -------------------------------------------------------------------------------------------------------------------------------------------
  // CONSULTER ET IMPRIMER
  // -------------------------------------------------------------------------------------------------------------------------------------------

  void _consulter(BuildContext ctx, ContexteEcran c, Fiche r) {
    final tres = _tresorerie(c, r['compteTresorerie']);
    final lignes = cpaLignesDepense(r);
    afficherTiroir<void>(ctx,
        titre: '${r['libelle']}',
        sousTitre: '${r['reference']} — ${dateDe(r['date'])}',
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DescListeSigh([
            ('Référence', '${r['reference']}'),
            ('Date de la transaction', dateDe(r['date'])),
            ('Montant décaissé', '${money(r['montant'])} — ${lignes.length} ligne(s)'),
            ('Compte de trésorerie', tres != null ? '${tres['intitule']} (${tres['compteComptable']})' : '—'),
            ('Catégorie de gestion', cpaCategorieDepenseLibelle(r['categorie'])),
            ('Justificatif', r['justificatif'] != null ? '${(r['justificatif'] as Map)['nom']}' : 'AUCUN — charge contestable'),
            ('Facture jointe', scanFacture(c, r) != null ? 'Oui — ${scanFacture(c, r)!['nomNormalise']}' : 'Aucun fichier'),
            ('Saisie par', '${r['saisiPar'] ?? '—'} le ${dateDe(r['saisiLe'] ?? r['date'])}'),
            ('Écriture', r['ecritureId'] != null ? '${r['ecritureId']} — en brouillon jusqu’à validation' : 'non posée'),
          ]),
          const SizedBox(height: 16),
          CarteSigh(
              titre: 'Lignes de la pièce',
              sansRemplissage: true,
              child: MiniTableauSigh(colonnes: [
                ColonneMini('Libellé', (l) => '${l['libelle']}'),
                ColonneMini('Compte de charge', (l) => '${l['compteCharge']} — ${cpaCompteLibelle(l['compteCharge'], comptes: c.magasin.collection('comptes').toutes)}'),
                ColonneMini('Montant', (l) => m(l['montant']), droite: true),
              ], lignes: lignes)),
          const SizedBox(height: 16),
          // La facture se ROUVRE ici (aperçu, ouvrir, télécharger), se joint ou se remplace (droit d'éditer), se retire par archivage (droit d'annuler).
          CarteSigh(titre: 'Facture de la dépense', child: FactureDepense(c: c, depense: r)),
          const SizedBox(height: 16),
          NoteSigh(
              'Un débit par ligne de charge, un crédit de trésorerie du total (${tres != null ? tres['compteComptable'] : compteCaisse}). Écriture équilibrée, en brouillon : la validation comptable reste un geste humain.',
              icone: LucideIcons.scale),
        ]),
        pied: (fermer) => [
              BoutonSigh(
                  libelle: 'Imprimer la pièce',
                  icone: LucideIcons.printer,
                  variante: VarianteBouton.secondaire,
                  onPressed: () => _imprimerPiece(ctx, c, r)),
            ]);
  }

  void _imprimerPiece(BuildContext ctx, ContexteEcran c, Fiche r) {
    final tres = _tresorerie(c, r['compteTresorerie']);
    final lignes = cpaLignesDepense(r);
    afficherApercu(
        ctx,
        pieceM9(c,
            titre: 'Pièce de dépense',
            sousTitre: '${r['reference']} — ${dateDe(r['date'])}',
            cartouche: [
              ('Référence', '${r['reference']}'),
              ('Date', dateDe(r['date'])),
              ('Montant', '${money(r['montant'])} (${lignes.length} ligne(s))'),
              ('Trésorerie', tres != null ? '${tres['intitule']}' : '—'),
              ('Catégorie', cpaCategorieDepenseLibelle(r['categorie'])),
              ('Justificatif', r['justificatif'] != null ? '${(r['justificatif'] as Map)['nom']}' : 'AUCUN'),
              ('Saisie par', '${r['saisiPar'] ?? '—'}'),
            ],
            blocs: [
              const BlocTexte('Objet de la dépense', gras: true),
              BlocTexte('${r['libelle']}'),
              const BlocTexte('Écriture comptable', gras: true),
              BlocTableau(TableauEtat(colonnes: [
                ColonneEtat(libelle: 'Compte', valeur: (x) => x['compte']),
                ColonneEtat(libelle: 'Libellé', valeur: (x) => x['libelle']),
                ColonneEtat(libelle: 'Débit', droite: true, valeur: (x) => n(x['debit']) != 0 ? m(x['debit']) : '', somme: (x) => n(x['debit'])),
                ColonneEtat(libelle: 'Crédit', droite: true, valeur: (x) => n(x['credit']) != 0 ? m(x['credit']) : '', somme: (x) => n(x['credit'])),
              ], lignes: [
                for (final l in lignes) {'compte': l['compteCharge'], 'libelle': l['libelle'], 'debit': l['montant'], 'credit': 0},
                {
                  'compte': tres != null ? tres['compteComptable'] : compteCaisse,
                  'libelle': 'Décaissement — ${tres != null ? tres['intitule'] : 'trésorerie'}',
                  'debit': 0,
                  'credit': r['montant'],
                }
              ])),
              if (r['justificatif'] == null)
                const BlocTexte('Aucun justificatif joint : cette charge est contestable en cas de contrôle.', italique: true),
            ],
            signatures: const [
              Signature('Le bénéficiaire'),
              Signature('Le Comptable', qualite: PaiQualite.comptable),
              Signature('La Direction', qualite: PaiQualite.daf),
            ]));
  }

  void _imprimerEtat(BuildContext ctx, ContexteEcran c, List<Fiche> rows) {
    final l = trierPar(rows, (r) => r['date']);
    final total = l.fold<num>(0, (a, r) => a + n(r['montant']));
    afficherApercu(
        ctx,
        pieceM9(c,
            titre: 'État des dépenses de trésorerie',
            sousTitre: '${nombre(l.length)} dépense(s) — ${money(total)}',
            cartouche: [
              ('Nombre de pièces', nombre(l.length)),
              ('Total décaissé', money(total)),
              ('Sans justificatif', nombre(l.where((r) => r['justificatif'] == null).length)),
              ('Édité le', dateFR(c.aujourdhui)),
            ],
            // Un état tiré d'un écran filtré ne montre qu'une PARTIE des données : la plage en force est dite sur la pièce.
            filtres: [
              if ('${_du!['du'] ?? ''}'.isNotEmpty) ('Du', dateDe(_du!['du'])),
              if ('${_au!['au'] ?? ''}'.isNotEmpty) ('Au', dateDe(_au!['au'])),
            ],
            tableaux: [
              TableauEtat(colonnes: [
                ColonneEtat(libelle: 'Date', valeur: (r) => dateDe(r['date'])),
                ColonneEtat(libelle: 'N°', valeur: (r) => r['reference']),
                ColonneEtat(libelle: 'Libellé', valeur: (r) => r['libelle']),
                ColonneEtat(libelle: 'Compte', valeur: (r) => r['compteCharge']),
                ColonneEtat(libelle: 'Catégorie', valeur: (r) => cpaCategorieDepenseLibelle(r['categorie'])),
                ColonneEtat(libelle: 'Reçu', valeur: (r) => r['justificatif'] != null ? 'oui' : 'NON'),
                ColonneEtat(libelle: 'Montant', droite: true, valeur: (r) => m(r['montant']), somme: (r) => n(r['montant'])),
              ], lignes: l)
            ],
            signatures: const [
              Signature('Le Comptable', qualite: PaiQualite.comptable),
              Signature('La Direction', qualite: PaiQualite.daf),
            ]));
  }

  // -------------------------------------------------------------------------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final droit = c.droit;
    return ListenableBuilder(
      listenable: Listenable.merge([ecouteCompta(c, const ['depenses', 'banques']), _du!, _au!]),
      builder: (context, _) {
        final tous = c.magasin.collection('depenses').actives;
        final rows = [for (final r in tous) if (_dansPlage(r)) r];
        final jour = iso(c.aujourdhui);
        final i = cpaIndicateursDepenses(rows, jour);
        final mois = cpaDepensesParMois(rows);
        final cats = cpaCumulCategories(rows);
        final comptes = (rows.map((r) => '${r['compteCharge']}').toSet().toList()..sort());
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CarteSigh(
              child: Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.end, children: [
            commande(_du!, largeur: 170),
            commande(_au!, largeur: 170),
            BoutonSigh(
                libelle: 'Aujourd’hui',
                icone: LucideIcons.calendar,
                taille: TailleBouton.sm,
                variante: VarianteBouton.secondaire,
                onPressed: () {
                  _du!.poser('du', jour);
                  _au!.poser('au', jour);
                }),
            BoutonSigh(
                libelle: 'Ce mois',
                icone: LucideIcons.calendarRange,
                taille: TailleBouton.sm,
                variante: VarianteBouton.secondaire,
                onPressed: () {
                  _du!.poser('du', '${jour.substring(0, 8)}01');
                  _au!.poser('au', jour);
                }),
            BoutonSigh(
                libelle: 'Tout l’historique',
                icone: LucideIcons.history,
                taille: TailleBouton.sm,
                variante: VarianteBouton.secondaire,
                onPressed: () {
                  _du!.poser('du', '');
                  _au!.poser('au', '');
                }),
          ])),
          const SizedBox(height: 16),
          // QUATRE indicateurs, pas cinq — arbitrage du 31/08/2026 : la « dépense moyenne » ne commande aucune action.
          KpiGrilleSigh(kpis: [
            KpiSigh(libelle: 'Dépensé aujourd’hui', valeur: money(i.duJour), indice: '${nombre(i.nbJour)} pièce(s)', icone: LucideIcons.calendar),
            KpiSigh(libelle: 'Dépensé ce mois', valeur: money(i.duMois), indice: '${nombre(i.nbMois)} pièce(s)', icone: LucideIcons.calendarRange, ton: TonSigh.info),
            KpiSigh(libelle: 'Total enregistré', valeur: money(i.total), indice: '${nombre(i.nb)} dépense(s)', icone: LucideIcons.wallet, ton: TonSigh.attention),
            KpiSigh(
                libelle: 'Sans justificatif',
                valeur: nombre(i.nbSansRecu),
                indice: i.nbSansRecu > 0 ? '${money(i.sansRecu)} contestables' : 'toutes justifiées',
                icone: LucideIcons.fileX,
                ton: i.nbSansRecu > 0 ? TonSigh.danger : TonSigh.succes),
          ]),
          if (i.nbSansRecu > 0) ...[
            const SizedBox(height: 16),
            NoteSigh(
                '${i.nbSansRecu} dépense(s) sans justificatif, pour ${money(i.sansRecu)}. Le reçu n’est pas bloquant à la saisie — on n’empêche pas d’enregistrer une dépense réelle parce que le vendeur n’a pas de carnet — mais ces charges sont contestables en cas de contrôle. Le filtre « Justificatif » les isole.',
                ton: TonSigh.attention,
                icone: LucideIcons.fileX),
          ],
          const SizedBox(height: 16),
          TableauSigh(
            lignes: rows,
            archivage: ArchivageLot(
                collection: c.magasin.collection('depenses'),
                droit: droit.annuler,
                entite: 'dépense',
                refuser: (f) => _figee(c, f)
                    ? const RefusArchivage(
                        code: cpaCodeEcritureIntangible,
                        motif: 'L’écriture de cette dépense est validée : elle est intangible, la dépense ne s’archive plus.',
                        geste: 'Contre-passer l’écriture depuis « Écritures comptables » (motif obligatoire), puis saisir la dépense juste.')
                    : null,
                archiver: (f, _) => _effetArchiver(c, f)),
            nomExport: 'depenses-journalieres',
            taillePage: 15,
            triInitial: 'date',
            sensInitial: 'desc',
            alClicLigne: (r) => _consulter(context, c, r),
            filtres: [
              FiltreTableau(
                  nom: 'categorie',
                  libelle: 'Catégorie de dépenses',
                  options: [for (final k in cpaCategoriesDepense) OptionChamp(k.$1, k.$2)]),
              FiltreTableau(
                  nom: 'compteCharge',
                  libelle: 'Compte de charge',
                  options: [for (final k in comptes) OptionChamp(k, '$k — ${cpaCompteLibelle(k)}')]),
              FiltreTableau(
                  nom: 'compteTresorerie',
                  libelle: 'Trésorerie',
                  options: [for (final b in c.magasin.collection('banques').actives) OptionChamp('${b['id']}', '${b['intitule']}')]),
              FiltreTableau(
                  nom: 'justificatif',
                  libelle: 'Justificatif',
                  options: const [OptionChamp('oui', 'Avec reçu'), OptionChamp('non', 'Sans reçu')],
                  correspond: (r, v) => v == 'oui' ? r['justificatif'] != null : r['justificatif'] == null),
            ],
            actions: [
              if (droit.editer)
                BoutonSigh(libelle: 'Nouvelle dépense', icone: LucideIcons.plus, onPressed: () => _saisie(context, c)),
              BoutonSigh(
                  libelle: 'État des dépenses',
                  icone: LucideIcons.printer,
                  variante: VarianteBouton.secondaire,
                  onPressed: () => _imprimerEtat(context, c, rows)),
            ],
            actionsLigne: (ctx, r) => [
              BoutonIcone(icone: LucideIcons.eye, libelle: 'Consulter', onPressed: () => _consulter(context, c, r)),
              // Écriture validée : « Modifier » et « Archiver » sont ABSENTS (jamais grisés) ; la correction passe par la contre-passation.
              if (droit.editer && !_figee(c, r))
                BoutonIcone(icone: LucideIcons.pencilLine, libelle: 'Modifier', onPressed: () => _saisie(context, c, r: r)),
              if (droit.annuler && !_figee(c, r))
                BoutonIcone(icone: LucideIcons.archive, libelle: 'Archiver', onPressed: () => _archiver(context, c, r)),
              BoutonIcone(icone: LucideIcons.printer, libelle: 'Imprimer la pièce', onPressed: () => _imprimerPiece(context, c, r)),
            ],
            colonnes: [
              ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, valeur: (r) => r['date'], texte: (r) => dateDe(r['date'])),
              ColonneTableau(
                  cle: 'reference',
                  libelle: 'N°',
                  sansCoupure: true,
                  rendu: (_, r) => Text('${r['reference']}', style: mono)),
              const ColonneTableau(cle: 'libelle', libelle: 'Libellé de la dépense'),
              ColonneTableau(
                  cle: 'categorie',
                  libelle: 'Catégorie',
                  texte: (r) => cpaCategorieDepenseLibelle(r['categorie']),
                  rendu: (_, r) => BadgeSigh(cpaCategorieDepenseLibelle(r['categorie']), ton: TonSigh.navy)),
              ColonneTableau(
                  cle: 'compteCharge',
                  libelle: 'Compte SYSCOHADA',
                  texte: (r) => '${r['compteCharge']} ${cpaCompteLibelle(r['compteCharge'])}',
                  rendu: (_, r) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text('${r['compteCharge']}', style: mono),
                        Text(cpaCompteLibelle(r['compteCharge']),
                            style: const TextStyle(color: JetonsShell.slate400, fontSize: 10, height: 14 / 10)),
                      ])),
              ColonneTableau(
                  cle: 'compteTresorerie',
                  libelle: 'Sortie de',
                  texte: (r) => '${_tresorerie(c, r['compteTresorerie'])?['intitule'] ?? '—'}',
                  rendu: (_, r) {
                    final b = _tresorerie(c, r['compteTresorerie']);
                    return b != null
                        ? BadgeSigh('${b['banque']}', ton: b['nature'] == 'caisse' ? TonSigh.attention : TonSigh.info)
                        : const Text('—', style: TextStyle(color: JetonsShell.slate300));
                  }),
              ColonneTableau(
                  cle: 'justificatif',
                  libelle: 'Reçu',
                  texte: (r) => r['justificatif'] != null ? 'oui' : 'non',
                  rendu: (_, r) => r['justificatif'] != null
                      ? const BadgeSigh('Joint', ton: TonSigh.succes)
                      : const BadgeSigh('Absent', ton: TonSigh.danger)),
              ColonneTableau(
                  cle: 'montant',
                  libelle: 'Montant',
                  droite: true,
                  texte: (r) => m(r['montant']),
                  rendu: (_, r) => Text(m(r['montant']),
                      style: const TextStyle(color: JetonsShell.navy800, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]))),
            ],
          ),
          if (!droit.editer) ...[
            const SizedBox(height: 16),
            const NoteSigh(
                'Votre profil consulte les dépenses sans les saisir. La matrice des droits (M14) décide de cette ouverture.',
                ton: TonSigh.neutre,
                icone: LucideIcons.lock),
          ],
          const SizedBox(height: 16),
          deuxCartes(
            CarteSigh(
                titre: 'Dépenses par mois',
                child: GraphiqueBarres(
                    etiquettes: [for (final x in mois) x.$1],
                    series: [SerieGraphique('Décaissé', [for (final x in mois) x.$2], couleur: JetonsShell.danger500)])),
            CarteSigh(
                titre: 'Répartition par catégorie de dépenses',
                child: GraphiqueAnneau(etiquettes: [for (final x in cats) x.libelle], valeurs: [for (final x in cats) x.total])),
          ),
          const SizedBox(height: 16),
          CarteSigh(
              titre: 'Cumul par catégorie',
              sansRemplissage: true,
              child: TableauSigh(
                lignes: [for (final x in cats) {'id': x.id, 'label': x.libelle, 'nombre': x.nombre, 'total': x.total}],
                nomExport: 'depenses-categories',
                recherche: false,
                taillePage: 10,
                colonnes: [
                  const ColonneTableau(cle: 'label', libelle: 'Catégorie de dépenses'),
                  const ColonneTableau(cle: 'nombre', libelle: 'Pièces', droite: true),
                  ColonneTableau(
                      cle: 'total',
                      libelle: 'Montant',
                      droite: true,
                      texte: (r) => m(r['total']),
                      rendu: (_, r) => Text(m(r['total']),
                          style: const TextStyle(color: JetonsShell.slate800, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]))),
                ],
              )),
        ]);
      },
    );
  }
}

/// LA FACTURE D'UNE DÉPENSE dans sa fiche : sans fiche de document, « Joindre la facture » la crée (droit d'éditer) ; ensuite, le panneau du scan du kit
/// (aperçu, ouvrir, télécharger, remplacer, retirer — commandes absentes sans le droit). Le justificatif compté suit le fichier.
class FactureDepense extends StatefulWidget {
  const FactureDepense({super.key, required this.c, required this.depense});
  final ContexteEcran c;
  final Fiche depense;

  @override
  State<FactureDepense> createState() => _EtatFactureDepense();
}

class _EtatFactureDepense extends State<FactureDepense> {
  Object? _documentId;

  @override
  void initState() {
    super.initState();
    final id = widget.depense['documentId'];
    _documentId = id != null && widget.c.magasin.collection(famillesDocuments[docFamilleComptable]!.collection).parId(id) != null ? id : null;
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    if (_documentId == null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const VideSigh('Aucune facture jointe à cette dépense.', icone: LucideIcons.paperclip),
        if (c.droit.editer) ...[
          const SizedBox(height: 8),
          Align(
              alignment: Alignment.centerLeft,
              child: BoutonSigh(
                  key: const Key('depense:fiche-joindre-facture'),
                  libelle: 'Joindre la facture',
                  icone: LucideIcons.paperclip,
                  variante: VarianteBouton.secondaire,
                  taille: TailleBouton.sm,
                  onPressed: () => setState(() => _documentId = _EtatDepenses.documentFacture(c, c.magasin.collection('depenses').parId(widget.depense['id']) ?? widget.depense)))),
        ],
      ]);
    }
    return PanneauScan(
        famille: docFamilleComptable,
        ficheId: _documentId,
        peutDeposer: c.droit.editer,
        peutRetirer: c.droit.annuler,
        surChangement: () => _EtatDepenses.accorderJustificatif(c, widget.depense['id']));
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LA LECTURE DE LA FACTURE PAR LA MACHINE (décision de l'utilisateur du 10/12/2026)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// PRÉREMPLIT la modale « Nouvelle dépense » de ce que la machine a lu ([e], règles du DOMAINE `ocrExtraireFacture`) : la date, la facture du fournisseur (fournisseur rapproché
/// de la liste existante, IFU, n°, montants) et, quand la pièce n'a encore aucune ligne, les lignes lues (sinon une ligne du TTC). Les lignes préremplies n'ont PAS de compte de
/// charge : le comptable le choisit. Un champ non trouvé n'est pas touché (il reste vide) ; rien n'est enregistré ici. Rend les champs préremplis.
List<String> preremplirDepense(ExtractionFacture e, ControleurFormulaire depense, ControleurFormulaire facturier, List<Map<String, Object?>> lignes) {
  final poses = <String>[];
  String n(num v) => v == v.truncateToDouble() ? '${v.toInt()}' : '$v';
  if (e.date != null) {
    depense.poser('date', e.date);
    poses.add('date');
  }
  if (e.fournisseurId != null) {
    facturier.poser('fournisseurId', '${e.fournisseurId}');
    poses.add('fournisseur');
  }
  if (e.ifu != null) {
    facturier.poser('ifuFournisseur', e.ifu);
    poses.add('ifu');
  }
  if (e.numero != null) {
    facturier.poser('numeroFacture', e.numero);
    poses.add('numero');
  }
  for (final (k, v) in [('montantTTC', e.ttc), ('montantHT', e.ht), ('montantTVA', e.tva)]) {
    if (v == null) continue;
    facturier.poser(k, n(v));
    poses.add(switch (k) { 'montantTTC' => 'ttc', 'montantHT' => 'ht', _ => 'tva' });
  }
  if (lignes.isEmpty) {
    if (e.lignes.isNotEmpty) {
      for (final l in e.lignes) {
        lignes.add({'libelle': l.libelle, 'compteCharge': '', 'montant': l.montant, 'luParMachine': true});
      }
      poses.add('lignes');
    } else if (e.ttc != null) {
      final objet = ['Facture', if (e.numero != null) 'n° ${e.numero}', if (e.fournisseurNom != null) '— ${e.fournisseurNom}'].join(' ');
      lignes.add({'libelle': objet, 'compteCharge': '', 'montant': e.ttc, 'luParMachine': true});
    }
  }
  return poses;
}

/// L'état de la lecture de la facture jointe dans la modale : à la demande (« Lire la facture ») ou automatique au choix du fichier quand le moteur est prêt ; pendant la lecture
/// l'écran le dit ; sans moteur installé, il le dit aussi. La TRACE (RG-12) : qui a validé, et quels champs lus ont été corrigés (`ocrChampsCorriges`).
class LectureFactureDepense {
  ExtractionFacture? extraction;
  List<String> preremplis = const [];
  String? etat;
  bool enCours = false;
  String? moteur;

  static const sansMoteur = 'Aucun moteur de lecture installé sur ce poste : la facture reste à saisir à la main.';

  Future<void> lire(ContexteEcran c, ScanChoisi f, ControleurFormulaire depense, ControleurFormulaire facturier, List<Map<String, Object?>> lignes, VoidCallback maj) async {
    final o = OcrPoste.de(c.magasin);
    if (o == null || !o.pret) {
      etat = o == null || !o.moteurInstalle ? sansMoteur : 'La lecture des scans est désactivée au réglage (poste mère) : la facture reste à saisir à la main.';
      maj();
      return;
    }
    enCours = true;
    etat = 'Lecture de la facture en cours (moteur local)…';
    maj();
    final r = await o.lireOctets(f.octets);
    enCours = false;
    if (!r.ok) {
      etat = 'Lecture impossible : ${r.refus!.motif} (${r.refus!.code}). La facture reste à saisir à la main.';
      maj();
      return;
    }
    final e = ocrExtraireFacture(r.texte, fournisseurs: c.magasin.collection('fournisseurs').actives, ifusExclus: [IdentiteClinique.ifu]);
    extraction = e;
    moteur = o.moteurActif?.libelle;
    preremplis = preremplirDepense(e, depense, facturier, lignes);
    etat = e.vide ? 'La machine n’a reconnu aucun champ : la facture reste à saisir à la main.' : null;
    maj();
  }

  /// Le bloc de la lecture : le bouton « Lire la facture » (un fichier choisi), l'état, puis ce qui a été prérempli et ce qui est resté vide.
  Widget construire(ContexteEcran c, ScanChoisi? f, VoidCallback lancer) {
    final e = extraction;
    return Column(key: const Key('depense:lecture'), crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (f != null && !enCours)
        BoutonSigh(
            key: const Key('depense:lire-facture'),
            libelle: 'Lire la facture',
            icone: LucideIcons.scanText,
            taille: TailleBouton.sm,
            variante: VarianteBouton.secondaire,
            onPressed: lancer),
      // Sans moteur prêt, l'écran le dit dès que le fichier est choisi (la lecture automatique n'a pas eu lieu).
      if (f != null && etat == null && extraction == null && !(OcrPoste.de(c.magasin)?.pret ?? false))
        Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(OcrPoste.de(c.magasin)?.moteurInstalle ?? false ? 'La lecture des scans est désactivée au réglage (poste mère) : la facture reste à saisir à la main.' : sansMoteur,
                key: const Key('depense:lecture-sans-moteur'), style: const TextStyle(color: JetonsShell.slate600, fontSize: 12, height: 16 / 12))),
      if (etat != null)
        Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              if (enCours) const Padding(padding: EdgeInsets.only(right: 8), child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))),
              Expanded(child: Text(etat!, key: const Key('depense:lecture-etat'), style: const TextStyle(color: JetonsShell.slate600, fontSize: 12, height: 16 / 12))),
            ])),
      if (e != null && !e.vide) ...[
        const SizedBox(height: 6),
        NoteSigh(
            'Lu par la machine — à vérifier : ${[for (final k in e.champsTrouves) ocrLibellesChampsFacture[k] ?? k].join(', ')}. Corriger ce qui est faux, choisir le compte de charge des lignes, puis enregistrer.'
            '${e.douteux.isEmpty ? '' : ' Laissé vide : ${[for (final d in e.douteux) d.motif].join(' ')}'}',
            key: const Key('depense:lu-par-la-machine'),
            ton: TonSigh.attention,
            icone: LucideIcons.scanText),
      ],
    ]);
  }

  /// La trace posée sur la dépense : ce que la machine a lu, les champs CORRIGÉS par le comptable, qui a validé et quand (RG-12).
  Map<String, Object?> trace(ContexteEcran c, Map<String, Object?> saisie, {required Map<String, Object?> champsFactureLus, required List<Map<String, Object?>> lignes}) {
    final e = extraction!;
    num? nb(Object? x) => num.tryParse('${x ?? ''}'.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'));
    final lu = <String, Object?>{
      'date': e.date,
      'fournisseurId': e.fournisseurId,
      'ifu': e.ifu,
      'numero': e.numero,
      'ttc': e.ttc,
      'ht': e.ht,
      'tva': e.tva,
      'lignes': e.lignes.isEmpty ? null : e.lignes.fold<num>(0, (a, l) => a + l.montant),
    };
    final enregistre = <String, Object?>{
      'date': saisie['date'],
      'fournisseurId': champsFactureLus['fournisseurId'],
      'ifu': '${champsFactureLus['ifuFournisseur'] ?? ''}'.replaceAll(' ', ''),
      'numero': champsFactureLus['numeroFacture'],
      'ttc': nb(champsFactureLus['montantTTC']),
      'ht': nb(champsFactureLus['montantHT']),
      'tva': nb(champsFactureLus['montantTVA']),
      'lignes': lignes.fold<num>(0, (a, l) => a + (nb(l['montant']) ?? 0)),
    };
    return {
      'lu': e.versJson(),
      'champsPreremplis': preremplis,
      'corriges': ocrChampsCorriges(lu, enregistre),
      'moteur': moteur,
      'validePar': acteur(c).nom.isEmpty ? c.utilisateur : acteur(c).nom,
      'valideLe': c.aujourdhui.toIso8601String(),
    };
  }

  /// Le journal (RG-12) : une ligne quand une dépense est enregistrée après une lecture par la machine.
  void journaliser(ContexteEcran c, Map<String, Object?> dep) {
    final t = dep['extractionOcr'];
    if (t is! Map) return;
    c.magasin.journaliser('Facture lue par la machine, vérifiée et enregistrée', 'M12', 'Depense', '${dep['reference'] ?? dep['id']}', {'lu': t['champsPreremplis']},
        {'corriges': t['corriges'], 'validePar': t['validePar']});
  }
}
