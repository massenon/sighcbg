import 'package:flutter/material.dart';
import '../../impression/identite_poste.dart';
import '../../donnees/avenant_mere_poste.dart' show codeLigneAvenant;
import '../../donnees/facture_compagnie_poste.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m6/points_commun.dart' show champUnique, commande;
import '../m8/commun.dart' show mecefEnService;
import 'commun.dart';
import 'facture_tiers.dart';
import 'recouvrement.dart';

/// `m9-facture-mere` — « Facture mère assurance » : la pièce unique adressée à une compagnie, qui consolide ses factures par souscripteur.
///
/// Ce qui fait sa valeur est le RAPPROCHEMENT : trois totaux (souscripteurs, factures patients, détail ligne à ligne) doivent coïncider, et l'écart
/// NOMME la pièce en cause. La commande d'émission n'est offerte que si le rapprochement concorde (un bouton grisé inviterait à chercher pourquoi ;
/// un bouton absent dit que la pièce n'est pas en état). Une mère ÉMISE ne se modifie plus : une correction passe par un avoir.
class EcranFactureMere extends StatefulWidget with EcranMaquette {
  const EcranFactureMere({super.key});

  @override
  String get titre => 'Facture mère assurance';

  @override
  String get description =>
      'Pièce unique adressée à une compagnie, consolidant toutes ses factures par souscripteur.';

  @override
  String get regle =>
      'La facture mère consolide les factures filles d’une compagnie. Elle n’est émise que si elle se recoupe exactement avec elles : une mère qui ne concorde pas donnerait à la compagnie un montant que la clinique ne saurait pas justifier le jour du litige. Une mère émise ne se modifie plus — une correction passe par un avoir.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      BoutonSigh(
          libelle: 'Relevé & facture mensuelle',
          icone: LucideIcons.files,
          variante: VarianteBouton.secondaire,
          onPressed: () => c.aller('m9-factures-assureur')),
      BoutonSigh(
          libelle: 'Créances',
          icone: LucideIcons.hourglass,
          variante: VarianteBouton.secondaire,
          onPressed: () => c.aller('m9-creances')),
    ];
  }

  @override
  State<EcranFactureMere> createState() => _EtatFactureMere();
}

class _EtatFactureMere extends State<EcranFactureMere> {
  ControleurFormulaire? _compagnie, _periode;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_compagnie != null) return;
    final c = ContexteEcran.of(context);
    final assureurs = actives(c, 'assureurs');
    _compagnie = champUnique(
        ChampDef(
            nom: 'compagnie',
            libelle: 'Compagnie',
            type: TypeChamp.select,
            col: ColChamp.plein,
            options: [
              for (final a in assureurs) OptionChamp('${a['code']}', '${a['nom']}')
            ]),
        assureurs.isEmpty ? '' : '${assureurs.first['code']}');
    _periode = champUnique(
        ChampDef(
            nom: 'periode',
            libelle: 'Périodicité',
            type: TypeChamp.select,
            col: ColChamp.plein,
            options: [for (final p in assPeriodesMere) OptionChamp(p.$1, p.$2)]),
        'mois');
    _compagnie!.addListener(_surChangement);
    _periode!.addListener(_surChangement);
  }

  void _surChangement() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    if (_compagnie != null) {
      _compagnie!.removeListener(_surChangement);
      _periode!.removeListener(_surChangement);
      _compagnie!.dispose();
      _periode!.dispose();
    }
    super.dispose();
  }

  String get _code => '${_compagnie!['compagnie']}';
  String get _per => '${_periode!['periode']}';

  String _depuis(ContexteEcran c) {
    final jours = assPeriodesMere.firstWhere((p) => p.$1 == _per).$3;
    return iso(c.aujourdhui.subtract(Duration(days: jours)));
  }

  String _nom(ContexteEcran c) => assNomAssureur(_code, actives(c, 'assureurs'));

  /// Le relevé LIBRE d'une compagnie sur une périodicité : les factures patients que ni une facture à une entreprise, ni une AUTRE facture à la compagnie (brouillon ou émise) ne réclament déjà
  /// (une facture patient ne se réclame qu'une fois). [saufId] : la facture à la compagnie que l'on relit (son brouillon).
  ({List<AssFilleMere> filles, String depuis, String nom}) _relevePour(ContexteEcran c, String code, String per, {Object? saufId}) {
    final jours = assPeriodesMere.firstWhere((p) => p.$1 == per).$3;
    final depuis = iso(c.aujourdhui.subtract(Duration(days: jours)));
    final nom = assNomAssureur(code, actives(c, 'assureurs'));
    final libres = assFacturesLibresMere(actives(c, 'factures'), facturesTiers: actives(c, colFacturesTiers), facturesMere: actives(c, 'facturesMere'), saufId: saufId);
    return (filles: assFillesMere(libres, code, nom, depuis), depuis: depuis, nom: nom);
  }

  Map<String, String> _reclamees(ContexteEcran c, {Object? saufId, bool brouillonsSeulement = false}) => assReclameesParAutres(
      facturesTiers: brouillonsSeulement ? const [] : actives(c, colFacturesTiers),
      facturesMere: [for (final x in actives(c, 'facturesMere')) if (!brouillonsSeulement || assEstBrouillonMere(x)) x],
      saufId: saufId);

  /// Le relevé affiché et celui de l'ÉMISSION DIRECTE : les factures déjà réclamées par une facture à une entreprise n'y figurent plus (une facture patient ne se réclame qu'une fois, point 2 du
  /// 17/11/2026) ; le rapprochement de la mère se refait donc sur ce qui reste. Le BROUILLON, lui, ne lit que le relevé LIBRE ([_relevePour]).
  List<AssFilleMere> _filles(ContexteEcran c) {
    final reclamees = fillesDejaReclamees(facturesTiers: actives(c, colFacturesTiers));
    final factures = [
      for (final f in actives(c, 'factures'))
        if (!reclamees.containsKey('${f['numero'] ?? f['id']}')) f
    ];
    return assFillesMere(factures, _code, _nom(c), _depuis(c));
  }

  /// Les factures patients du relevé affiché que RÉSERVE un brouillon (ou une autre facture à la compagnie) : l'émission directe les refuse en nommant la pièce.
  List<String> _reservees(ContexteEcran c, List<AssFilleMere> filles) {
    final r = _reclamees(c, brouillonsSeulement: true);
    return [for (final g in filles) for (final f in g.factures) if (r.containsKey('${f['numero'] ?? f['id']}')) '${f['numero']} (${r['${f['numero'] ?? f['id']}']})'];
  }

  /// Les lignes du relevé offertes à la facture à une entreprise : sans les factures déjà réclamées par une autre facture à une entreprise OU par une facture mère émise.
  List<AssFilleMere> _lignesTiers(ContexteEcran c) {
    final reclamees = fillesDejaReclamees(facturesTiers: actives(c, colFacturesTiers), facturesMere: actives(c, 'facturesMere'));
    final factures = [
      for (final f in actives(c, 'factures'))
        if (!reclamees.containsKey('${f['numero'] ?? f['id']}')) f
    ];
    return assFillesMere(factures, _code, _nom(c), _depuis(c));
  }

  // --- Les actes -----------------------------------------------------------------------------------------------------------

  Future<void> _emettre(BuildContext ctx, ContexteEcran c) async {
    final filles = _filles(c);
    final rap = assRapprocher(filles);
    final reservees = _reservees(c, filles);
    if (reservees.isNotEmpty) {
      _refus(ctx, 'Émission refusée', 'FILLE_DEJA_FACTUREE', 'Des factures patients sont déjà réservées par un brouillon : ${reservees.join(', ')}. Une facture patient ne se réclame qu’une fois.',
          'Valider ou archiver le brouillon qui les réclame.');
      return;
    }
    // PIÈCES EXIGÉES (Direction, 08/12/2026) : un dossier « Pièce manquante » n'entre pas dans la facture à la compagnie.
    final pieces = assRefusPiecesManquantes([for (final g in filles) ...g.factures], actives(c, 'assureurs'), pointages: actives(c, assColPiecesDossiers));
    if (pieces != null) {
      _refus(ctx, 'Émission refusée', pieces.code, pieces.motif, pieces.geste);
      return;
    }
    // Second contrôle avant écriture : les pièces ont pu bouger.
    if (!rap.concorde) {
      ToastsSigh.afficher(ctx, 'Émission refusée — le rapprochement ne concorde plus.',
          type: TypeToast.erreur);
      return;
    }
    final ok = await confirmerSigh(ctx,
        titre: 'Émettre la facture mère ?',
        message:
            'La pièce consolidera ${nombre(filles.length)} souscripteur(s) et ${nombre(rap.nbFactures)} facture(s) fille(s), pour ${money(rap.totalFilles)} réclamés à ${_nom(c)}.\n\nUne fois émise, elle ne se modifie plus : une correction passera par un avoir.',
        libelleOk: 'Émettre et transmettre');
    if (!ok || !ctx.mounted) return;
    final col = c.magasin.collection('facturesMere');
    final r = col.inserer(
        {
          ...assEmettreMere(
              code: _code,
              nom: _nom(c),
              periode: _per,
              filles: filles,
              rap: rap,
              depuis: _depuis(c),
              auj: c.aujourdhui,
              existantes: col.toutes,
              emisePar: acteur(c).nom),
          // HORS LIGNE SANS DOUBLON (raccord du 07/12/2026) : le numéro est tiré dans la plage réservée à ce poste par la mère (`numeroFactureCompagnie`).
          'numero': numeroFactureCompagnie(c.magasin, c.aujourdhui),
          'detail': assDetailMere(filles)
        },
        prefixe: 'FM');
    ToastsSigh.afficher(ctx, 'Facture mère ${r.fiche['numero']} émise.',
        type: TypeToast.succes,
        detail: '${_nom(c)} — ${money(rap.totalFilles)}',
        annuler: r.annuler,
        messageAnnulation: 'Émission annulée — la pièce est archivée.');
    _imprimer(ctx, c, r.fiche);
  }

  void _refus(BuildContext ctx, String titre, String code, String motif, String geste) =>
      ToastsSigh.afficher(ctx, '$titre ($code).', type: TypeToast.erreur, detail: '$motif $geste', duree: const Duration(seconds: 12));

  /// FAIRE LE BROUILLON de la facture à la compagnie : consultable, imprimable (marqué « BROUILLON »), modifiable, archivable ; sans numéro, il réserve ses factures patients.
  void _faireBrouillon(BuildContext ctx, ContexteEcran c) {
    final rel = _relevePour(c, _code, _per);
    final v = assProposerBrouillonMere(
        code: _code,
        nom: rel.nom,
        periode: _per,
        filles: rel.filles,
        rap: assRapprocher(rel.filles),
        depuis: rel.depuis,
        auj: c.aujourdhui,
        auteur: acteur(c).nom,
        reclamees: _reclamees(c),
        reprises: assReprisesPour(_code, actives(c, 'facturesMere')),
        // Pièces exigées par la compagnie (08/12/2026) : un dossier « Pièce manquante » n'entre pas (refus nommé).
        assureurs: actives(c, 'assureurs'),
        pointages: actives(c, assColPiecesDossiers));
    if (v.refus != null) {
      _refus(ctx, 'Brouillon refusé', v.refus!.code, v.refus!.motif, v.refus!.geste);
      return;
    }
    final r = c.magasin.collection('facturesMere').inserer(v.donnees!, prefixe: 'FM');
    ToastsSigh.afficher(ctx, 'Brouillon de la facture à ${rel.nom} enregistré.',
        type: TypeToast.succes,
        detail: '${money(v.donnees!['montantReclame'])}${n(v.donnees!['montantReprises']) > 0 ? ' (dont ${money(v.donnees!['montantReprises'])} de créances re-soumises)' : ''} — sans numéro tant qu’il n’est pas validé ; onglet « Brouillons ».',
        annuler: r.annuler,
        messageAnnulation: 'Brouillon annulé — la pièce est archivée.');
  }

  /// ACTUALISER (modifier) le brouillon : le relevé est relu sur les factures patients du moment.
  void _actualiser(BuildContext ctx, ContexteEcran c, Fiche r) {
    final rel = _relevePour(c, '${r['compagnieCode']}', '${r['periode']}', saufId: r['id']);
    final v = assActualiserBrouillonMere(r,
        periode: '${r['periode']}',
        filles: rel.filles,
        rap: assRapprocher(rel.filles),
        depuis: rel.depuis,
        auj: c.aujourdhui,
        reclamees: _reclamees(c, saufId: r['id']),
        reprises: assReprisesPour('${r['compagnieCode']}', actives(c, 'facturesMere'), saufId: r['id']),
        assureurs: actives(c, 'assureurs'),
        pointages: actives(c, assColPiecesDossiers));
    if (v.refus != null) {
      _refus(ctx, 'Actualisation refusée', v.refus!.code, v.refus!.motif, v.refus!.geste);
      return;
    }
    final annuler = c.magasin.collection('facturesMere').mettreAJour(r['id'], v.donnees!);
    ToastsSigh.afficher(ctx, 'Brouillon actualisé.',
        type: TypeToast.succes,
        detail: '${nombre(v.donnees!['nbFactures'])} facture(s) patient, ${money(v.donnees!['montantReclame'])}.',
        annuler: annuler,
        messageAnnulation: 'Actualisation annulée.');
  }

  void _noteBrouillon(BuildContext ctx, ContexteEcran c, Fiche r) {
    final ctl = ControleurFormulaire(const [ChampDef(nom: 'note', libelle: 'Note du brouillon', type: TypeChamp.textarea, lignes: 3, col: ColChamp.plein)], {'note': '${r['note'] ?? ''}'});
    afficherModale<void>(ctx,
        titre: 'Note du brouillon',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('mere:note-enregistrer'),
                  libelle: 'Enregistrer',
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    if (!assEstBrouillonMere(c.magasin.collection('facturesMere').parId(r['id']) ?? r)) {
                      _refus(ctx, 'Modification refusée', 'MERE_DEJA_VALIDEE', 'La facture est validée : elle ne se modifie plus.', 'La corriger par un avoir.');
                      return;
                    }
                    c.magasin.collection('facturesMere').mettreAJour(r['id'], {'note': '${v['note'] ?? ''}'.trim()});
                    fermer();
                  }),
            ]);
  }

  /// VALIDER le brouillon : la pièce reçoit son numéro et sa date d'émission, et ne se modifie plus.
  Future<void> _valider(BuildContext ctx, ContexteEcran c, Fiche r) async {
    final rel = _relevePour(c, '${r['compagnieCode']}', '${r['periode']}', saufId: r['id']);
    final col = c.magasin.collection('facturesMere');
    final v = assValiderBrouillonMere(r,
        filles: rel.filles, rap: assRapprocher(rel.filles), auj: c.aujourdhui, existantes: col.toutes, validePar: acteur(c).nom, reclamees: _reclamees(c, saufId: r['id']),
        assureurs: actives(c, 'assureurs'), pointages: actives(c, assColPiecesDossiers));
    if (v.refus != null) {
      _refus(ctx, 'Validation refusée', v.refus!.code, v.refus!.motif, v.refus!.geste);
      return;
    }
    final ok = await confirmerSigh(ctx,
        titre: 'Valider la facture à la compagnie ?',
        message:
            'La pièce recevra son numéro et sa date d’émission : ${nombre(r['nbFactures'])} facture(s) patient, ${money(r['montantReclame'])} réclamés à ${r['compagnie']}.\n\nUne fois validée, elle ne se modifie plus (une correction passe par un avoir). Elle se dépose ensuite auprès de la compagnie, puis se règle ; elle ne se normalise pas (chaque facture patient l’est déjà à la caisse).',
        libelleOk: 'Valider');
    if (!ok || !ctx.mounted) return;
    // HORS LIGNE SANS DOUBLON (raccord du 07/12/2026) : le numéro est tiré, APRÈS la confirmation, dans la plage réservée à ce poste par la mère.
    final donnees = {...v.donnees!, 'numero': numeroFactureCompagnie(c.magasin, c.aujourdhui)};
    final annuler = col.mettreAJour(r['id'], donnees);
    ToastsSigh.afficher(ctx, 'Facture ${donnees['numero']} validée.',
        type: TypeToast.succes, detail: '${r['compagnie']} — ${money(r['montantReclame'])}', annuler: annuler, messageAnnulation: 'Validation annulée — la pièce redevient un brouillon.');
    final f = col.parId(r['id']);
    if (f != null) _imprimer(ctx, c, f);
  }

  /// VALIDER L'AVENANT (décision de l'utilisateur du 10/12/2026) : même cycle que la facture mensuelle ; il reçoit son numéro (`<facture mensuelle>-AV<rang>`) et sa date d'émission,
  /// puis se transmet (« Transmise ») et s'imprime. Refus nommé sinon.
  Future<void> _validerAvenant(BuildContext ctx, ContexteEcran c, Fiche r) async {
    final col = c.magasin.collection('facturesMere');
    final v = assValiderAvenantMere(col.parId(r['id']) ?? r, jour: iso(c.aujourdhui), validePar: acteur(c).nom);
    if (v.refus != null) {
      _refus(ctx, 'Validation refusée', v.refus!.code, v.refus!.motif, v.refus!.geste);
      return;
    }
    final ok = await confirmerSigh(ctx,
        titre: 'Valider l’avenant ?',
        message:
            'L’avenant à la facture mensuelle ${r['avenantDeNumero']} recevra son numéro (${v.donnees!['numero']}) et sa date d’émission : ${_ecartAvenant(r)}.\n\nUne fois validé, il ne se modifie plus. Il se transmet ensuite à ${r['compagnie']}.',
        libelleOk: 'Valider');
    if (!ok || !ctx.mounted) return;
    final annuler = col.mettreAJour(r['id'], v.donnees!);
    ToastsSigh.afficher(ctx, 'Avenant ${v.donnees!['numero']} validé.',
        type: TypeToast.succes, detail: '${r['compagnie']} — ${_ecartAvenant(r)}', annuler: annuler, messageAnnulation: 'Validation annulée — l’avenant redevient un brouillon.');
    final f = col.parId(r['id']);
    if (f != null) _imprimer(ctx, c, f);
  }

  /// L'écart d'un avenant, en clair : à réclamer à l'assureur, à lui rendre, ou aucun.
  static String _ecartAvenant(Fiche r) {
    if (n(r['aReclamer']) > 0) return '${money(r['aReclamer'])} à réclamer à l’assureur';
    if (n(r['aRendre']) > 0) return '${money(r['aRendre'])} à rendre à l’assureur (à déduire)';
    return 'aucun écart';
  }

  /// IMPRIMER L'AVENANT : l'avoir et la nouvelle facture repris, chacun avec son code MECeF ou « pro-forma » (règle pro-forma), l'écart à réclamer ou à rendre.
  void _imprimerAvenant(BuildContext ctx, ContexteEcran c, Fiche r) {
    final brouillon = assEstBrouillonMere(r);
    final enService = mecefEnService(c.magasin);
    final lignes = [for (final x in (r['lignesAvenant'] as List? ?? const [])) (x as Map).cast<String, Object?>()];
    final enAttente = lignes.where((x) => codeLigneAvenant(c.magasin, x, mecefEnService: enService) == 'pro-forma').length;
    final hors = [for (final x in (r['horsAvenant'] as List? ?? const [])) '$x'];
    afficherApercu(
        ctx,
        pieceM9(c,
            titre: '${brouillon ? 'BROUILLON — ' : ''}AVENANT À LA FACTURE MENSUELLE ${r['avenantDeNumero']} — ${'${r['compagnie']}'.toUpperCase()}',
            filigrane: brouillon ? 'BROUILLON' : null,
            sousTitre: brouillon ? 'BROUILLON — non émis, sans numéro' : '${r['numero']}',
            cartouche: [
              ('Compagnie', '${r['compagnie']}'),
              ('Facture mensuelle d’origine', '${r['avenantDeNumero']}'),
              ('Émis le', brouillon ? 'Non émis (brouillon)' : dateDe(r['dateEmission'])),
              ('Motif', '${r['motif'] ?? ''}'),
              ('RCCM', identiteImprimeeDe(c.magasin, c.aujourdhui).rccm),
            ],
            blocs: [
              if (brouillon) const BlocTexte('BROUILLON — cet avenant n’est pas émis : il n’a ni numéro ni valeur de pièce.', gras: true),
              const BlocTexte('PIÈCES REPRISES — AVOIR ET NOUVELLE FACTURE', gras: true),
              if (enAttente > 0)
                BlocTexte('Pièces pro-forma : ${nombre(enAttente)} ; leur ligne ne porte que leur numéro, le code MECeF s’y ajoutera une fois la pièce normalisée.', gras: true),
              BlocTableau(TableauEtat(
                  libelleTotal: 'ÉCART',
                  colonnes: [
                    ColonneEtat(libelle: 'Pièce', valeur: (x) => x['sens'] == assLigneAvenantAvoir ? 'Avoir ${x['piece']}' : 'Facture ${x['piece']}'),
                    ColonneEtat(libelle: 'Facture d’origine', valeur: (x) => x['factureOrigine'] ?? ''),
                    ColonneEtat(libelle: 'Date', valeur: (x) => dateDe(x['date'])),
                    ColonneEtat(libelle: 'Patient', valeur: (x) => '${x['patientNom'] ?? ''} (${x['patientCode'] ?? ''})'),
                    ColonneEtat(libelle: 'Code MECeF', valeur: (x) => codeLigneAvenant(c.magasin, x, mecefEnService: enService)),
                    ColonneEtat(libelle: 'PART DE L’ASSUREUR', droite: true, valeur: (x) => m(x['partAssureur']), somme: (x) => n(x['partAssureur'])),
                  ],
                  lignes: lignes)),
              BlocTexte('Écart : ${_ecartAvenant(r)}.', gras: true),
              if (n(r['aReclamer']) > 0) BlocTexte('${IdentiteClinique.formuleArrete} : ${montantEnLettres(n(r['aReclamer']))}.'),
              if (hors.isNotEmpty)
                BlocTexte('Nouvelle(s) facture(s) adressée(s) à une autre compagnie, hors de cet avenant (elles entrent dans sa prochaine facture mensuelle) : ${hors.join(', ')}.', italique: true),
              const BlocTexte('Cet avenant ne réécrit pas la facture mensuelle d’origine : il la complète. L’avoir et la nouvelle facture portent leurs propres écritures.', italique: true),
            ],
            signatures: const [
              Signature('La Direction', mention: 'Signature et cachet', qualite: PaiQualite.daf),
              Signature('Pour la compagnie', mention: 'Reçu le / Signature'),
            ]));
  }

  /// Le détail d'un avenant : ses lignes et son écart.
  Widget _detailAvenant(ContexteEcran c, Fiche r) {
    final lignes = [for (final x in (r['lignesAvenant'] as List? ?? const [])) (x as Map).cast<String, Object?>()];
    final enService = mecefEnService(c.magasin);
    return CarteSigh(
        titre: 'Avenant à ${r['avenantDeNumero']} — ${_ecartAvenant(r)}',
        child: MiniTableauSigh(colonnes: [
          ColonneMini('Pièce', (x) => x['sens'] == assLigneAvenantAvoir ? 'Avoir ${x['piece']}' : 'Facture ${x['piece']}'),
          ColonneMini('Facture d’origine', (x) => '${x['factureOrigine'] ?? ''}'),
          ColonneMini('Patient', (x) => '${x['patientNom'] ?? ''}'),
          ColonneMini('Code MECeF', (x) => codeLigneAvenant(c.magasin, x, mecefEnService: enService)),
          ColonneMini('Part de l’assureur', (x) => money(x['partAssureur'])),
        ], lignes: lignes));
  }

  /// ARCHIVER le brouillon (RG-14 : on n'efface pas) : ses factures patients redeviennent libres.
  void _archiverBrouillon(BuildContext ctx, ContexteEcran c, Fiche r) {
    if (!assEstBrouillonMere(r)) return;
    final annuler = c.magasin.collection('facturesMere').archiver(r['id']);
    ToastsSigh.afficher(ctx, 'Brouillon archivé.', type: TypeToast.succes, detail: 'Ses factures patients sont de nouveau libres.', annuler: annuler, messageAnnulation: 'Archivage annulé.');
  }

  void _regler(BuildContext ctx, ContexteEcran c, Fiche r) {
    final reste = assResteARecouvrer(r);
    final ctl = ControleurFormulaire([
      const ChampDef(
          nom: 'dateReglement',
          libelle: 'Date du règlement',
          type: TypeChamp.date,
          requis: true),
      ChampDef(
          nom: 'modeReglement',
          libelle: 'Mode de règlement',
          type: TypeChamp.select,
          requis: true,
          options: [for (final e in assModesReglementAssureur) OptionChamp(e.code, e.libelle)],
          aide: 'Liste réglée aux Paramètres (à valider par la Direction).'),
      const ChampDef(
          nom: 'montantRegle',
          libelle: 'Montant réglé (FCFA)',
          type: TypeChamp.nombre,
          requis: true,
          aide:
              'Un règlement partiel s’ADDITIONNE aux précédents : le reste dû diminue, la pièce est soldée à zéro. Jamais plus que le dû.'),
      const ChampDef(
          nom: 'reference',
          libelle: 'Référence du virement ou du chèque',
          requis: true),
      const ChampDef(
          nom: 'aibRetenue',
          libelle: 'AIB sur ce règlement',
          type: TypeChamp.select,
          options: [OptionChamp('non', 'Sans AIB'), OptionChamp('oui', 'La compagnie retient l’AIB'), OptionChamp('ajoute', 'La clinique ajoute l’AIB')],
          aide: 'Tous les assureurs ne retiennent pas l’AIB. Retenue : le montant ci-dessus est la part imputée à la facture ; la compagnie verse ce montant moins l’AIB, écrite en AIB subi. Ajout : la compagnie verse ce montant plus l’AIB, écrite en AIB retenu (dette envers l’État).'),
      const ChampDef(
          nom: 'aibTaux',
          libelle: 'Taux de l’AIB (%)',
          type: TypeChamp.nombre,
          aide: 'Décimal permis (exemple : 2,5). Proposé : le taux des parts assurées réglé aux Paramètres ; modifiable pour ce règlement.'),
    ], {
      'dateReglement': iso(c.aujourdhui),
      'montantRegle': '${reste == reste.truncateToDouble() ? reste.toInt() : reste}',
      'aibRetenue': 'non',
      'aibTaux': (() {
        final t = aibTauxGeneralA(c.magasin.collection(parCollectionParametres).toutes, aibCleTauxAssurances, isoJour(c.aujourdhui));
        return t == 0 ? '' : aibLibelleTaux(t).replaceAll(' %', '');
      })(),
    });
    afficherModale<void>(ctx,
        titre: 'Règlement de ${r['numero']}',
        sousTitre:
            '${r['compagnie']} : ${money(r['montantReclame'])} réclamés${assTotalRejete(r) > 0 ? ' (${money(assTotalRejete(r))} rejetés)' : ''}, ${money(assTotalRegle(r))} déjà réglés, ${money(reste)} restent dus',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(
                  libelle: 'Annuler',
                  variante: VarianteBouton.secondaire,
                  onPressed: fermer),
              BoutonSigh(
                  libelle: 'Enregistrer',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) {
                      ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.',
                          type: TypeToast.erreur);
                      return;
                    }
                    final montant = num.tryParse('${v['montantRegle']}'.trim()) ?? 0;
                    final mag = c.magasin;
                    final retient = '${v['aibRetenue']}' == 'oui' || '${v['aibRetenue']}' == 'ajoute';
                    if (retient && '${v['aibTaux'] ?? ''}'.trim().isEmpty) {
                      ToastsSigh.afficher(ctx, 'Règlement refusé.', type: TypeToast.erreur, detail: 'Le taux de l’AIB n’est pas saisi : le saisir, ou choisir « Sans AIB ».', duree: const Duration(seconds: 9));
                      return;
                    }
                    // B5 : une écriture PAR règlement (débit trésorerie du mode, crédit créance compagnie, brouillon, RG-10), puis la ligne de règlement sur la mère (`reglerFactureCompagnie`).
                    final res = reglerFactureCompagnie(mag, '${r['id']}',
                        maintenant: c.aujourdhui,
                        date: '${v['dateReglement']}',
                        montant: montant,
                        mode: v['modeReglement'],
                        reference: '${v['reference']}',
                        aibTaux: retient ? v['aibTaux'] : null,
                        aibSens: '${v['aibRetenue']}' == 'ajoute' ? assAibAjouteParClinique : assAibRetenuParCompagnie,
                        auteur: acteur(c).nom);
                    if (!res.ok) {
                      ToastsSigh.afficher(ctx, 'Règlement refusé${res.refus!.code == 'REGLEMENT_REFUSE' ? '' : ' (${res.refus!.code})'}.',
                          type: TypeToast.erreur,
                          detail: res.refus!.code == 'REGLEMENT_REFUSE' ? res.refus!.motif : '${res.refus!.motif} ${res.refus!.geste}',
                          duree: const Duration(seconds: 9));
                      return;
                    }
                    fermer();
                    final apres = res.fiche!;
                    final solde = apres['etat'] == 'reglee';
                    final restant = n(apres['reliquat']);
                    ToastsSigh.afficher(
                        ctx,
                        solde
                            ? 'Facture mère soldée.'
                            : 'Règlement partiel enregistré : ${money(restant)} restent en créance.',
                        detail: res.reglement?['aibAjoute'] != null
                            ? '${r['numero']} — AIB ajoutée par la clinique : ${money(res.reglement!['aibAjoute'])} (reçu ${money(res.reglement!['brutRecu'])}).'
                            : res.reglement?['aibRetenu'] == null
                            ? '${r['numero']}'
                            : '${r['numero']} — AIB retenu par la compagnie : ${money(res.reglement!['aibRetenu'])} (net reçu ${money(res.reglement!['netRecu'])}).',
                        type: solde ? TypeToast.succes : TypeToast.attention);
                  }),
            ]);
  }

  /// `imprimerMere(r)` : la pièce émise ([r]) ou l'aperçu de ce qui serait émis.
  void _imprimer(BuildContext ctx, ContexteEcran c, Fiche? r) {
    if (r != null && assEstAvenant(r)) {
      _imprimerAvenant(ctx, c, r);
      return;
    }
    final filles = _filles(c);
    final rap = assRapprocher(filles);
    final lignes = r != null
        ? [for (final x in (r['souscripteurs'] as List? ?? const [])) (x as Map).cast<String, Object?>()]
        : [
            for (final g in filles)
              {
                'souscripteur': g.souscripteur,
                'nbFactures': g.factures.length,
                'montant': g.montant,
                'assureur': g.assureur,
                'patient': g.patient,
              }
          ];
    final brouillon = r != null && assEstBrouillonMere(r);
    final detail = r != null ? assDetailDeLaMere(r, actives(c, 'factures')) : assDetailMere(filles);
    // AYANT DROIT (Direction, 06/12/2026) : le relevé nomme l'adhérent principal, le numéro de police du parent et le bénéficiaire soigné.
    final passages = assNommerAdherents(r != null ? assPassagesDeLaMere(r, actives(c, 'factures')) : assPassagesMere(filles), factures: actives(c, 'factures'), couvertures: actives(c, 'couverturesAssurance'));
    final reprises = r != null ? assReprisesDeLaMere(r) : const <Fiche>[];
    // Le code MECeF de chaque facture individuelle : celui que la pièce a figé, sinon celui que la facture patient porte aujourd'hui (signée après la validation du relevé).
    final codesMecef = {for (final x in actives(c, 'factures')) if ('${x['numeroMecef'] ?? ''}'.isNotEmpty) '${x['numero']}': '${x['numeroMecef']}'};
    // RÈGLE PRO-FORMA (10/12/2026) : une facture patient NON normalisée (MECeF ou boîtier inactif) est une pro-forma ; sa ligne ne porte que son numéro, et le relevé le dit
    // (« factures en attente de normalisation »). Le relevé se valide et se transmet quand même (décision de l'utilisateur, 10/12/2026).
    final enService = mecefEnService(c.magasin);
    final parNumero = {for (final x in actives(c, 'factures')) '${x['numero']}': x};
    bool ligneProForma(Fiche x) {
      final fac = parNumero['${x['factureNumero']}'];
      if (fac == null) return '${x['numeroMecef'] ?? ''}'.isEmpty;
      return natureFactureImprimee(fac, mecefEnService: enService) == NatureFactureImprimee.proFormaNonNormalisee;
    }
    String codeLigne(Fiche x) => ligneProForma(x) ? 'pro-forma' : '${x['numeroMecef'] ?? codesMecef['${x['factureNumero']}'] ?? ''}';
    final enAttente = passages.where(ligneProForma).length;
    final normalisee = r != null && porteBlocFiscal(r);
    final total = r != null ? n(r['montantReclame']) : rap.totalFilles;
    final controle = r != null ? (r['controle'] as Map).cast<String, Object?>() : null;
    final nomC = r != null ? '${r['compagnie']}' : _nom(c);
    afficherApercu(
        ctx,
        pieceM9(c,
            titre: brouillon ? 'BROUILLON — FACTURE MÈRE — ${nomC.toUpperCase()}' : 'FACTURE MÈRE — ${nomC.toUpperCase()}',
            filigrane: brouillon ? 'BROUILLON' : null,
            sousTitre: r == null ? 'Aperçu — pièce non émise' : (brouillon ? 'BROUILLON — non émis, sans numéro' : '${r['numero']}'),
            cartouche: [
              ('Compagnie', nomC),
              (
                'Périodicité',
                r != null
                    ? '${r['periodeLabel']}'
                    : assPeriodesMere.firstWhere((p) => p.$1 == _per).$2
              ),
              (
                'Période',
                '${dateDe(r != null ? r['debut'] : _depuis(c))} au ${dateDe(r != null ? r['fin'] : iso(c.aujourdhui))}'
              ),
              ('Souscripteurs consolidés', nombre(lignes.length)),
              ('Pièces filles', nombre(r != null ? n(r['nbFactures']) : rap.nbFactures)),
              ('Émise le', r == null ? '— aperçu —' : (brouillon ? 'Non émise (brouillon)' : dateDe(r['dateEmission']))),
              if (normalisee) ('Acheteur (IFU)', '${r['acheteurNom']} (${r['acheteurIfu']})'),
              ('RCCM', identiteImprimeeDe(c.magasin, c.aujourdhui).rccm),
            ],
            blocs: [
              if (brouillon)
                const BlocTexte('BROUILLON — cette pièce n’est pas émise : elle n’a ni numéro ni valeur de facture et peut encore être modifiée.', gras: true),
              const BlocTexte('CONSOLIDATION PAR SOUSCRIPTEUR', gras: true),
              BlocTableau(TableauEtat(
                  libelleTotal: 'TOTAL GÉNÉRAL',
                  colonnes: [
                    ColonneEtat(
                        libelle: 'Souscripteur (n° de police)',
                        valeur: (x) => x['souscripteur']),
                    ColonneEtat(
                        libelle: 'Pièces',
                        droite: true,
                        valeur: (x) => nombre(x['nbFactures']),
                        somme: (x) => n(x['nbFactures'])),
                    ColonneEtat(
                        libelle: 'Montant total',
                        droite: true,
                        valeur: (x) => m(x['montant']),
                        somme: (x) => n(x['montant'])),
                    ColonneEtat(
                        libelle: 'Part patient',
                        droite: true,
                        valeur: (x) => m(x['patient']),
                        somme: (x) => n(x['patient'])),
                    ColonneEtat(
                        libelle: 'PART RÉCLAMÉE',
                        droite: true,
                        valeur: (x) => m(x['assureur']),
                        somme: (x) => n(x['assureur'])),
                  ],
                  lignes: lignes)),
              BlocTexte('Montant réclamé à la compagnie : ${m(total)}', gras: true),
              BlocTexte('${IdentiteClinique.formuleArrete} : ${montantEnLettres(total)}.'),
              // Le rapprochement est PORTÉ SUR LA PIÈCE : la compagnie constate la concordance sans demander un second document.
              BlocTexte(
                  'Contrôle de concordance — total des souscripteurs : ${m(controle != null ? controle['totalFilles'] : rap.totalFilles)}   ·   total des pièces filles : ${m(controle != null ? controle['totalFactures'] : rap.totalFactures)}   ·   total du détail ligne à ligne : ${m(controle != null ? controle['totalLignes'] : rap.totalLignes)}. Les trois montants coïncident.',
                  italique: true),
              const BlocTexte('RELEVÉ RÉCAPITULATIF DES CRÉANCES — PAR PATIENT ET PAR PASSAGE', gras: true),
              const BlocTexte('Ce relevé n’est pas une facture normalisée : chaque facture patient qu’il reprend est normalisée (MECeF) à la caisse, sous le code porté sur sa ligne.', italique: true),
              if (enAttente > 0)
                BlocTexte(
                    'Factures pro-forma : ${nombre(enAttente)} facture(s) patient de ce relevé (MECeF ou boîtier non actif) ; leur ligne ne porte que leur numéro, le code MECeF s’y ajoutera une fois la facture normalisée, sous le même numéro.',
                    gras: true),
              BlocTableau(TableauEtat(
                  libelleTotal: 'TOTAL DU BORDEREAU',
                  colonnes: [
                    ColonneEtat(libelle: 'Date des soins', valeur: (x) => dateDe(x['date'])),
                    ColonneEtat(libelle: 'Patient', valeur: (x) => '${x['patientNom']} (${x['patientCode']})${assMentionAdherent(x).isEmpty ? '' : ' — bénéficiaire ; ${assMentionAdherent(x)}'}'),
                    ColonneEtat(libelle: 'N° de police / matricule', valeur: (x) => '${x['policeAdherent'] ?? x['numeroPolice'] ?? ''}'),
                    ColonneEtat(libelle: 'Bon de prise en charge', valeur: (x) => x['bonPriseEnCharge'] ?? ''),
                    ColonneEtat(libelle: 'Facture patient', valeur: (x) => x['factureNumero']),
                    ColonneEtat(libelle: 'Code MECeF', valeur: codeLigne),
                    ColonneEtat(libelle: 'Montant total', droite: true, valeur: (x) => m(x['montantTotal']), somme: (x) => n(x['montantTotal'])),
                    ColonneEtat(libelle: 'Part réglée par le patient', droite: true, valeur: (x) => m(x['partPatient']), somme: (x) => n(x['partPatient'])),
                    ColonneEtat(libelle: 'NET À PAYER PAR L’ASSURANCE', droite: true, valeur: (x) => m(x['net']), somme: (x) => n(x['net'])),
                  ],
                  lignes: passages)),
              if (reprises.isNotEmpty) ...[
                const BlocTexte('CRÉANCES RE-SOUMISES (rejets d’un bordereau antérieur, avec leur pièce justificative)', gras: true),
                BlocTableau(TableauEtat(
                    libelleTotal: 'TOTAL RE-SOUMIS',
                    colonnes: [
                      ColonneEtat(libelle: 'Bordereau d’origine', valeur: (x) => x['origineNumero']),
                      ColonneEtat(libelle: 'Date des soins', valeur: (x) => dateDe(x['date'])),
                      ColonneEtat(libelle: 'Patient', valeur: (x) => '${x['patientNom'] ?? ''} (${x['patientCode'] ?? ''})'),
                      ColonneEtat(libelle: 'Facture patient', valeur: (x) => x['factureNumero'] ?? ''),
                      ColonneEtat(libelle: 'Motif du rejet', valeur: (x) => x['motifLibelle'] ?? ''),
                      ColonneEtat(libelle: 'Pièce jointe', valeur: (x) => x['pieceJointe'] ?? ''),
                      ColonneEtat(libelle: 'NET RE-SOUMIS', droite: true, valeur: (x) => m(x['net']), somme: (x) => n(x['net'])),
                    ],
                    lignes: reprises)),
              ],
              const BlocTexte('DÉTAIL DES PRESTATIONS PRISES EN CHARGE — PAR ASSURÉ ET PAR FACTURE PATIENT', gras: true),
              BlocTableau(TableauEtat(
                  libelleTotal: 'TOTAL DES PARTS ASSUREUR',
                  colonnes: [
                    ColonneEtat(libelle: 'Assuré', valeur: (x) => '${x['patientNom']} (${x['patientCode']})'),
                    ColonneEtat(libelle: 'Facture patient', valeur: (x) => x['factureNumero']),
                    ColonneEtat(libelle: 'Date', valeur: (x) => dateDe(x['date'])),
                    ColonneEtat(libelle: 'Catégorie', valeur: (x) => _categorie(x['categorie'])),
                    ColonneEtat(libelle: 'Désignation', valeur: (x) => x['designation']),
                    ColonneEtat(libelle: 'Montant', droite: true, valeur: (x) => m(x['montant'])),
                    ColonneEtat(libelle: 'Taux', droite: true, valeur: (x) => x['taux'] == null ? '' : '${x['taux']} %'),
                    ColonneEtat(libelle: 'Part assureur', droite: true, valeur: (x) => m(x['partAssureur']), somme: (x) => n(x['partAssureur'])),
                  ],
                  lignes: detail)),
              const BlocTexte(
                  'Le détail ci-dessus reprend toutes les prestations prises en charge (consultations, actes, analyses, imagerie, médicaments, soins, hospitalisation…), assuré par assuré et facture patient par facture patient. Toute contestation portant sur une ligne s’y rapporte.',
                  italique: true),
              if (normalisee) ...[
                const BlocTexte('QR CODE MECeF — emplacement réservé', italique: true),
                const BlocTexte('Code MECeF / DGI', gras: true),
                BlocTexte(codeMecef(graineDe(r)), gras: true),
                BlocTexte('MECeF NIM : ${r['numeroMecef']}'),
                BlocTexte('MECeF Compteurs : ${compteurs(graineDe(r))}'),
              ],
            ],
            signatures: const [
              Signature('La Direction',
                  mention: 'Signature et cachet', qualite: PaiQualite.daf),
              Signature('Pour la compagnie', mention: 'Reçu le / Signature'),
            ]));
  }

  /// La catégorie d'une ligne, lisible (l'identifiant de la catégorie sans tiret bas) : rien n'est inventé.
  static String _categorie(Object? v) {
    final t = '${v ?? ''}'.replaceAll('_', ' ').trim();
    return t.isEmpty ? '' : '${t[0].toUpperCase()}${t.substring(1)}';
  }

  // --- Les onglets ---------------------------------------------------------------------------------------------------------

  Widget _consolidation(BuildContext ctx, List<AssFilleMere> filles) {
    if (filles.isEmpty) {
      return const CorpsVideSigh('Aucune prestation assurée sur la période.',
          icone: LucideIcons.layers,
          indice: 'Élargir la périodicité, ou choisir une autre compagnie.');
    }
    return TableauSigh(
      lignes: [
        for (final g in filles)
          {
            'id': g.souscripteur,
            'souscripteur': g.souscripteur,
            'nb': g.factures.length,
            'lignes': g.lignes,
            'montant': g.montant,
            'patient': g.patient,
            'assureur': g.assureur,
          }
      ],
      messageVide: 'Aucun souscripteur.',
      colonnes: [
        const ColonneTableau(cle: 'souscripteur', libelle: 'Souscripteur (n° de police)'),
        ColonneTableau(
            cle: 'nb',
            libelle: 'Pièces filles',
            droite: true,
            texte: (r) => nombre(r['nb'])),
        ColonneTableau(
            cle: 'lignes',
            libelle: 'Prestations',
            droite: true,
            texte: (r) => nombre(r['lignes'])),
        ColonneTableau(
            cle: 'montant',
            libelle: 'Montant total',
            droite: true,
            texte: (r) => money(r['montant'])),
        ColonneTableau(
            cle: 'patient',
            libelle: 'Part patient',
            droite: true,
            texte: (r) => money(r['patient'])),
        ColonneTableau(
            cle: 'assureur',
            libelle: 'Part à réclamer',
            droite: true,
            texte: (r) => money(r['assureur']),
            rendu: (_, r) => Text(money(r['assureur']),
                style: const TextStyle(
                    fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600))),
      ],
      actionsLigne: (context, r) => [
        BoutonIcone(
            icone: LucideIcons.eye,
            libelle: 'Voir les pièces filles de ce souscripteur',
            onPressed: () {
              final g = filles.firstWhere((x) => x.souscripteur == r['souscripteur']);
              final pieces = trierPar<Fiche>(g.factures, (f) => f['date']);
              afficherTiroir<void>(context,
                  titre: g.souscripteur,
                  sousTitre:
                      '${nombre(g.factures.length)} pièce(s) — ${money(g.assureur)} à réclamer',
                  corps: MiniTableauSigh(colonnes: [
                    ColonneMini('Pièce', (f) => '${f['numero']}'),
                    ColonneMini('Date', (f) => dateDe(f['date'])),
                    ColonneMini('Patient', (f) => '${f['patient'] ?? ''}'),
                    ColonneMini('Total', (f) => money(f['montantTTC'])),
                    ColonneMini('Part assureur', (f) => money(f['partAssurance'])),
                  ], lignes: pieces));
            }),
      ],
    );
  }

  Widget _lignes(List<AssFilleMere> filles) {
    final rows = [
      for (final (i, x) in assDetailMere(filles).indexed) {...x, 'id': '${x['factureNumero']}-$i'}
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const NoteSigh(
          'Chaque ligne d’assurance est reprise ici, patient par patient et prestation par prestation, quelle que soit sa catégorie (consultation, acte, analyse, imagerie, médicament, soin, hospitalisation…). C’est le niveau auquel une compagnie conteste — il est produit sans reconstruction, à partir des pièces elles-mêmes, et figé sur la facture.',
          icone: LucideIcons.list),
      const SizedBox(height: 12),
      TableauSigh(
        lignes: trierPar<Fiche>(rows, (r) => r['date']),
        messageVide: 'Aucune ligne d’assurance sur la période.',
        colonnes: [
          ColonneTableau(cle: 'date', libelle: 'Date', texte: (r) => dateDe(r['date'])),
          const ColonneTableau(cle: 'souscripteur', libelle: 'Souscripteur'),
          const ColonneTableau(cle: 'factureNumero', libelle: 'Pièce'),
          ColonneTableau(cle: 'patientNom', libelle: 'Assuré', texte: (r) => '${r['patientNom']} — ${r['patientCode']}'),
          ColonneTableau(cle: 'categorie', libelle: 'Catégorie', texte: (r) => _categorie(r['categorie'])),
          const ColonneTableau(cle: 'designation', libelle: 'Prestation'),
          const ColonneTableau(cle: 'quantite', libelle: 'Qté', droite: true),
          ColonneTableau(cle: 'montant', libelle: 'Montant', droite: true, texte: (r) => money(r['montant'])),
          ColonneTableau(cle: 'taux', libelle: 'Taux', droite: true, texte: (r) => r['taux'] == null ? '—' : '${r['taux']} %'),
          ColonneTableau(
              cle: 'partAssureur',
              libelle: 'Part assureur',
              droite: true,
              texte: (r) => money(r['partAssureur']),
              rendu: (_, r) => Text(money(r['partAssureur']), style: const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600))),
        ],
      ),
    ]);
  }

  /// Le détail figé d'une facture (tiroir) : toutes les prestations prises en charge, par assuré et par facture patient.
  Widget _detailFige(ContexteEcran c, Fiche r) {
    final detail = assDetailDeLaMere(r, actives(c, 'factures'));
    return CarteSigh(
        titre: 'Détail des prestations prises en charge (${nombre(detail.length)})',
        child: MiniTableauSigh(colonnes: [
          ColonneMini('Assuré', (x) => '${x['patientNom']} (${x['patientCode']})'),
          ColonneMini('Facture', (x) => '${x['factureNumero']}'),
          ColonneMini('Date', (x) => dateDe(x['date'])),
          ColonneMini('Catégorie', (x) => _categorie(x['categorie'])),
          ColonneMini('Désignation', (x) => '${x['designation']}'),
          ColonneMini('Montant', (x) => money(x['montant'])),
          ColonneMini('Taux', (x) => x['taux'] == null ? '—' : '${x['taux']} %'),
          ColonneMini('Part assureur', (x) => money(x['partAssureur'])),
        ], lignes: detail));
  }

  /// L'état de normalisation d'une facture validée, en mots de l'écran.
  static String _etatNormalisation(Fiche r) {
    if (porteBlocFiscal(r)) return 'Normalisée';
    return switch ('${r['statutMecef'] ?? ''}') {
      'en_attente' => 'Pro-forma',
      'rejete' => 'Rejetée',
      _ => 'Non normalisée',
    };
  }

  Widget _brouillons(BuildContext ctx, ContexteEcran c, List<Fiche> brouillons) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const NoteSigh(
          'Un brouillon se consulte, s’imprime (marqué « BROUILLON ») et s’actualise tant qu’il n’est pas validé. Il n’a pas de numéro et ne se règle pas ; il réserve ses factures patients (une facture patient ne se réclame qu’une fois). La validation donne le numéro ; la facture n’est pas normalisée (MECeF) : c’est un relevé de créances dont chaque facture patient est déjà normalisée à la caisse.',
          icone: LucideIcons.filePen),
      const SizedBox(height: 12),
      TableauSigh(
        lignes: trierPar<Fiche>(brouillons, (r) => r['fin'], descendant: true),
        messageVide: 'Aucun brouillon de facture à cette compagnie.',
        colonnes: [
          ColonneTableau(cle: 'periodeLabel', libelle: 'Périodicité', texte: (r) => assEstAvenant(r) ? 'Avenant à ${r['avenantDeNumero']}' : '${r['periodeLabel'] ?? ''}'),
          ColonneTableau(cle: 'debut', libelle: 'Période', texte: (r) => '${dateDe(r['debut'])} au ${dateDe(r['fin'])}'),
          const ColonneTableau(cle: 'nbSouscripteurs', libelle: 'Souscripteurs', droite: true),
          const ColonneTableau(cle: 'nbFactures', libelle: 'Pièces filles', droite: true),
          ColonneTableau(cle: 'montantReclame', libelle: 'À réclamer', droite: true, texte: (r) => money(r['montantReclame'])),
          const ColonneTableau(cle: 'proposePar', libelle: 'Proposé par'),
          ColonneTableau(cle: 'etat', libelle: 'État', texte: (r) => 'Brouillon', rendu: (_, r) => const BadgeSigh('Brouillon', ton: TonSigh.info)),
        ],
        actionsLigne: (context, r) => assEstAvenant(r)
            ? [
                // L'AVENANT AUTOMATIQUE (10/12/2026) : Imprimer, Valider, Détail ; il ne s'actualise pas (ses pièces sont figées par la régularisation).
                BoutonIcone(key: Key('mere:avenant:imprimer:${r['id']}'), icone: LucideIcons.printer, libelle: 'Aperçu et impression de l’avenant', onPressed: () => _imprimer(context, c, r)),
                if (c.droit.editer)
                  BoutonSigh(key: Key('mere:avenant:valider:${r['id']}'), libelle: 'Valider', icone: LucideIcons.check, taille: TailleBouton.sm, onPressed: () => _validerAvenant(context, c, r)),
                BoutonIcone(
                    icone: LucideIcons.eye,
                    libelle: 'Détail de l’avenant',
                    onPressed: () => afficherTiroir<void>(context, titre: 'Avenant à ${r['avenantDeNumero']}', sousTitre: '${r['compagnie']} — brouillon', corps: _detailAvenant(c, r))),
              ]
            : [
          BoutonIcone(key: Key('mere:brouillon:imprimer:${r['id']}'), icone: LucideIcons.printer, libelle: 'Aperçu et impression du brouillon', onPressed: () => _imprimer(context, c, r)),
          if (c.droit.editer) BoutonIcone(key: Key('mere:brouillon:actualiser:${r['id']}'), icone: LucideIcons.refreshCw, libelle: 'Actualiser le brouillon', onPressed: () => _actualiser(context, c, r)),
          if (c.droit.editer) BoutonIcone(key: Key('mere:brouillon:note:${r['id']}'), icone: LucideIcons.pencil, libelle: 'Modifier la note du brouillon', onPressed: () => _noteBrouillon(context, c, r)),
          if (c.droit.editer)
            BoutonSigh(key: Key('mere:brouillon:valider:${r['id']}'), libelle: 'Valider', icone: LucideIcons.check, taille: TailleBouton.sm, onPressed: () => _valider(context, c, r)),
          if (c.droit.editer) BoutonIcone(key: Key('mere:brouillon:archiver:${r['id']}'), icone: LucideIcons.archive, libelle: 'Archiver le brouillon', onPressed: () => _archiverBrouillon(context, c, r)),
          BoutonIcone(
              icone: LucideIcons.eye,
              libelle: 'Détail du brouillon',
              onPressed: () => afficherTiroir<void>(context,
                  titre: 'Brouillon — ${r['compagnie']}',
                  sousTitre: '${r['periodeLabel']} — ${money(r['montantReclame'])}',
                  corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    DescListeSigh([
                      ('Compagnie', r['compagnie']),
                      ('Période', '${dateDe(r['debut'])} au ${dateDe(r['fin'])}'),
                      ('Souscripteurs', nombre(r['nbSouscripteurs'])),
                      ('Pièces filles', nombre(r['nbFactures'])),
                      ('Montant à réclamer', money(r['montantReclame'])),
                      if (assMontantReprises(r) > 0) ('Dont créances re-soumises', '${money(assMontantReprises(r))} (${nombre(assReprisesDeLaMere(r).length)} ligne(s))'),
                      ('Note', '${r['note'] ?? '—'}'),
                      ('État', 'Brouillon — sans numéro, non émis'),
                    ]),
                    const SizedBox(height: 16),
                    CarteSigh(
                        titre: 'Souscripteurs consolidés',
                        child: MiniTableauSigh(colonnes: [
                          ColonneMini('Souscripteur', (x) => '${x['souscripteur']}'),
                          ColonneMini('Pièces', (x) => nombre(x['nbFactures'])),
                          ColonneMini('Part réclamée', (x) => money(x['assureur'])),
                        ], lignes: [
                          for (final x in (r['souscripteurs'] as List? ?? const [])) (x as Map).cast<String, Object?>()
                        ])),
                    const SizedBox(height: 16),
                    _detailFige(c, r),
                  ]))),
        ],
      ),
    ]);
  }

  Widget _emises(BuildContext ctx, ContexteEcran c, List<Fiche> emises) {
    return TableauSigh(
      lignes: trierPar<Fiche>(emises, (r) => r['dateEmission'], descendant: true),
      messageVide: 'Aucune facture mère émise pour cette compagnie.',
      colonnes: [
        const ColonneTableau(cle: 'numero', libelle: 'Numéro'),
        ColonneTableau(
            cle: 'dateEmission',
            libelle: 'Émise le',
            texte: (r) => dateDe(r['dateEmission'])),
        const ColonneTableau(cle: 'periodeLabel', libelle: 'Périodicité'),
        const ColonneTableau(
            cle: 'nbSouscripteurs', libelle: 'Souscripteurs', droite: true),
        const ColonneTableau(cle: 'nbFactures', libelle: 'Pièces filles', droite: true),
        ColonneTableau(
            cle: 'montantReclame',
            libelle: 'Réclamé',
            droite: true,
            texte: (r) => money(r['montantReclame'])),
        ColonneTableau(
            cle: 'regle',
            libelle: 'Réglé',
            droite: true,
            texte: (r) => money(assTotalRegle(r))),
        ColonneTableau(
            cle: 'reste',
            libelle: 'Reste dû',
            droite: true,
            texte: (r) => money(assResteARecouvrer(r))),
        ColonneTableau(cle: 'normalisation', libelle: 'MECeF', texte: _etatNormalisation),
        ColonneTableau(
            cle: 'etat',
            libelle: 'Recouvrement',
            texte: (r) => assLibelleStatutRecouvrement(assStatutRecouvrement(r, meres: actives(c, 'facturesMere'))),
            rendu: (_, r) => badgeRecouvrement(assStatutRecouvrement(r, meres: actives(c, 'facturesMere')))),
      ],
      actionsLigne: (context, r) => [
        // « Imprimer », « Transmise » (décision de l'utilisateur, 10/12/2026) : branchés sur les états existants (validée → déposée/transmise → réglée) ; on valide avant de transmettre.
        BoutonSigh(
            key: Key('mere:imprimer:${r['id']}'),
            libelle: 'Imprimer',
            icone: LucideIcons.printer,
            taille: TailleBouton.sm,
            variante: VarianteBouton.secondaire,
            onPressed: () => _imprimer(context, c, r)),
        // La facture à la compagnie ne se normalise plus (Direction, 06/12/2026) : c'est un relevé de créances, la commande « Normaliser » est absente.
        // Le dépôt se saisit une fois ; la commande est absente ensuite.
        if ('${r['deposeeLe'] ?? ''}'.isEmpty && r['etat'] != 'reglee' && c.droit.editer)
          BoutonSigh(
              key: Key('mere:deposer:${r['id']}'),
              libelle: 'Transmise',
              icone: LucideIcons.mailCheck,
              taille: TailleBouton.sm,
              variante: VarianteBouton.secondaire,
              onPressed: () => ouvrirDepotBordereau(context, c, r)),
        if (assResteARecouvrer(r) > 0 && c.droit.editer)
          BoutonSigh(
              libelle: 'Enregistrer le règlement',
              icone: LucideIcons.banknote,
              taille: TailleBouton.sm,
              onPressed: () => _regler(context, c, r)),
        // Le lettrage et les issues sont un geste réservé : sans lui, les commandes sont absentes.
        if (peutLettrer(c))
          BoutonIcone(key: Key('mere:lettrer:${r['id']}'), icone: LucideIcons.listChecks, libelle: 'Lettrer ligne par ligne (accordé / rejeté)', onPressed: () => ouvrirLettrageBordereau(context, c, r)),
        if (peutLettrer(c) && assRejetsParIssue(r, '') > 0)
          BoutonIcone(key: Key('mere:issues:${r['id']}'), icone: LucideIcons.scale, libelle: 'Traiter les rejets (recours, report sur le patient, perte)', onPressed: () => ouvrirIssuesBordereau(context, c, r)),
        BoutonIcone(
            icone: LucideIcons.eye,
            libelle: 'Détail',
            onPressed: () => afficherTiroir<void>(context,
                titre: '${r['numero']}',
                sousTitre: '${r['compagnie']} — ${r['periodeLabel']}',
                corps: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DescListeSigh([
                        ('Numéro', r['numero']),
                        ('Compagnie', r['compagnie']),
                        ('Périodicité', r['periodeLabel']),
                        ('Période', '${dateDe(r['debut'])} au ${dateDe(r['fin'])}'),
                        ('Émise le', dateDe(r['dateEmission'])),
                        ('Souscripteurs', nombre(r['nbSouscripteurs'])),
                        ('Pièces filles', nombre(r['nbFactures'])),
                        ('Montant réclamé', money(r['montantReclame'])),
                        if (assEstAvenant(r)) ('Avenant à', '${r['avenantDeNumero']} — ${_ecartAvenant(r)}'),
                        if (!assEstAvenant(r) && assAvenantsDe(r['id'], actives(c, 'facturesMere')).isNotEmpty)
                          ('Montant corrigé par ses avenants validés', money(assMontantCorrigeMere(r, actives(c, 'facturesMere')))),
                        ('Normalisation (MECeF)', _etatNormalisation(r)),
                        if (porteBlocFiscal(r)) ('Numéro MECeF', r['numeroMecef']),
                        if ('${r['acheteurIfu'] ?? ''}'.isNotEmpty) ('Acheteur (IFU)', '${r['acheteurNom']} (${r['acheteurIfu']})'),
                        ('Réglé à ce jour', money(assTotalRegle(r))),
                        ('Reste dû', money(assResteARecouvrer(r))),
                        if ('${r['dateReglement'] ?? ''}'.isNotEmpty) ('Dernier règlement', dateDe(r['dateReglement'])),
                      ]),
                      const SizedBox(height: 16),
                      carteRecouvrement(c, r),
                      const SizedBox(height: 16),
                      CarteSigh(
                          titre: 'Règlements enregistrés',
                          child: MiniTableauSigh(colonnes: [
                            ColonneMini('Date', (x) => dateDe(x['date'])),
                            ColonneMini('Mode', (x) => '${x['modeLibelle'] ?? ''}'.isEmpty ? 'Non précisé' : '${x['modeLibelle']}'),
                            ColonneMini('Référence', (x) {
                              final ref = '${x['reference'] ?? ''}';
                              return ref.isEmpty ? 'Non précisée' : ref;
                            }),
                            ColonneMini('Montant', (x) => money(x['montant'])),
                            ColonneMini('AIB retenu', (x) => x['aibRetenu'] == null ? '—' : '${money(x['aibRetenu'])} (${x['aibTaux']} %)'),
                          ], lignes: assReglementsDe(r))),
                      const SizedBox(height: 16),
                      assEstAvenant(r) ? _detailAvenant(c, r) : _detailFige(c, r),
                      const SizedBox(height: 16),
                      CarteSigh(
                          titre: 'Souscripteurs consolidés',
                          child: MiniTableauSigh(colonnes: [
                            ColonneMini('Souscripteur', (x) => '${x['souscripteur']}'),
                            ColonneMini('Pièces', (x) => nombre(x['nbFactures'])),
                            ColonneMini('Part réclamée', (x) => money(x['assureur'])),
                          ], lignes: [
                            for (final x in (r['souscripteurs'] as List? ?? const []))
                              (x as Map).cast<String, Object?>()
                          ])),
                      const SizedBox(height: 16),
                      const NoteSigh(
                          'Cette pièce a été transmise : elle ne se modifie plus. Une correction passe par un avoir, sans quoi la compagnie et la clinique n’auraient plus le même document sous les yeux.',
                          icone: LucideIcons.lock),
                    ]))),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
      listenable: ecoute(c, ['assureurs', 'factures', 'facturesMere', colFacturesTiers, 'situationsAib', 'baremeAib', 'parametres']),
      builder: (context, _) {
        final filles = _filles(c);
        final rap = assRapprocher(filles);
        final libres = _relevePour(c, _code, _per).filles;
        final rapLibre = assRapprocher(libres);
        final nbLibres = rapLibre.nbFactures;
        final meres = actives(c, 'facturesMere').where((x) => x['compagnieCode'] == _code).toList();
        final emises = [for (final x in meres) if (!assEstBrouillonMere(x)) x];
        final brouillons = [for (final x in meres) if (assEstBrouillonMere(x)) x];
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CarteSigh(
                  titre: 'Compagnie et périodicité',
                  child: Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      children: [
                    commande(_compagnie!, largeur: 280),
                    commande(_periode!, largeur: 200),
                    BoutonSigh(
                        libelle: 'Aperçu de la facture mère',
                        icone: LucideIcons.eye,
                        variante: VarianteBouton.secondaire,
                        onPressed: () => _imprimer(context, c, null)),
                    // L'émission n'est offerte que si le rapprochement est bon : un bouton grisé inviterait à chercher pourquoi.
                    if (((rapLibre.concorde && libres.isNotEmpty) || (libres.isEmpty && assReprisesPour(_code, actives(c, 'facturesMere')).isNotEmpty)) && c.droit.editer)
                      BoutonSigh(
                          key: const Key('mere:faire-brouillon'),
                          libelle: 'Faire le brouillon',
                          icone: LucideIcons.filePen,
                          variante: VarianteBouton.secondaire,
                          onPressed: () => _faireBrouillon(context, c)),
                    if (rap.concorde && filles.isNotEmpty && c.droit.editer)
                      BoutonSigh(
                          libelle: 'Émettre la facture mère',
                          icone: LucideIcons.send,
                          onPressed: () => _emettre(context, c)),
                  ])),
              const SizedBox(height: 16),
              KpiGrilleSigh(kpis: [
                KpiSigh(
                    libelle: 'Souscripteurs facturés',
                    valeur: nombre(filles.length),
                    indice: _nom(c),
                    icone: LucideIcons.building2),
                KpiSigh(
                    libelle: 'Pièces filles',
                    valeur: nombre(rap.nbFactures),
                    indice: 'factures patients de la période',
                    icone: LucideIcons.files,
                    ton: TonSigh.info),
                KpiSigh(
                    libelle: 'Total à réclamer',
                    valeur: money(rap.totalFilles),
                    icone: LucideIcons.handCoins,
                    ton: TonSigh.succes),
                KpiSigh(
                    libelle: 'Rapprochement',
                    valeur: rap.vide
                        ? 'Aucune pièce'
                        : (rap.concorde
                            ? 'Concordant'
                            : '${nombre(rap.ecarts.length)} écart(s)'),
                    icone: rap.vide
                        ? LucideIcons.inbox
                        : (rap.concorde
                            ? LucideIcons.checkCheck
                            : LucideIcons.triangleAlert),
                    ton: rap.vide
                        ? TonSigh.neutre
                        : (rap.concorde ? TonSigh.succes : TonSigh.danger)),
              ]),
              const SizedBox(height: 16),
              // La maquette teste `!concorde` AVANT `vide` : sur une compagnie sans pièce, c'est ce premier message qui s'affiche (E502).
              if (!rap.concorde)
                NoteSigh(
                    'La facture mère ne peut pas être émise. ${rap.ecarts.join('\n')}\nUne mère qui ne se recoupe pas avec ses filles donnerait à la compagnie un montant que la clinique ne saurait pas justifier ligne à ligne le jour du litige.',
                    ton: TonSigh.danger,
                    icone: LucideIcons.triangleAlert)
              else if (filles.isNotEmpty)
                NoteSigh(
                    'Les trois niveaux concordent : ${money(rap.totalFilles)} au total des souscripteurs, des factures patients et du détail ligne à ligne. La pièce peut être émise.',
                    ton: TonSigh.succes,
                    icone: LucideIcons.checkCheck),
              if (rap.nbFactures > nbLibres)
                Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: NoteSigh(
                        nbLibres == 0
                            ? 'Les ${nombre(rap.nbFactures)} facture(s) patient de la période sont déjà réclamées par une facture à la compagnie (brouillon ou émise) : il n’y a rien de libre à facturer. Une facture patient ne se réclame qu’une fois.'
                            : '${nombre(rap.nbFactures - nbLibres)} facture(s) patient de la période sont déjà réclamées par une autre facture à la compagnie : le brouillon ne reprend que les ${nombre(nbLibres)} autre(s) (${money(rapLibre.totalFilles)}). Une facture patient ne se réclame qu’une fois.',
                        key: const Key('mere:deja-reclamees'),
                        icone: LucideIcons.info)),
              if (assReprisesPour(_code, actives(c, 'facturesMere')).isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: NoteSigh(
                        '${nombre(assReprisesPour(_code, actives(c, 'facturesMere')).length)} créance(s) en recours attendent d’être re-soumises à ${_nom(c)} : ${money(assReprisesPour(_code, actives(c, 'facturesMere')).fold<double>(0, (a, x) => a + n(x['net'])))}. Elles entreront dans le prochain brouillon.',
                        key: const Key('mere:a-resoumettre'),
                        ton: TonSigh.attention,
                        icone: LucideIcons.repeat)),
              const SizedBox(height: 16),
              OngletsSigh(onglets: [
                OngletDef(
                    id: 'consolidation',
                    libelle: 'Consolidation',
                    compte: filles.length,
                    construire: (ctx) => _consolidation(ctx, filles)),
                OngletDef(
                    id: 'lignes',
                    libelle: 'Détail par ligne d’assurance',
                    compte: rap.nbFactures,
                    construire: (_) => _lignes(filles)),
                OngletDef(
                    id: 'brouillons',
                    libelle: 'Brouillons',
                    compte: brouillons.length,
                    construire: (ctx) => _brouillons(ctx, c, brouillons)),
                OngletDef(
                    id: 'emises',
                    libelle: 'Factures mères émises',
                    compte: emises.length,
                    construire: (ctx) => _emises(ctx, c, emises)),
                // Point 2 du 17/11/2026 : la facture à une entreprise qui prend un patient en charge (IFU, nom, AIB choisi), née d'une ligne du relevé.
                OngletDef(
                    id: 'tiers',
                    libelle: 'Factures à une entreprise',
                    compte: actives(c, colFacturesTiers).where((x) => x['compagnieCode'] == _code).length,
                    construire: (ctx) => OngletFacturesTiers(
                        c: c,
                        code: _code,
                        nom: _nom(c),
                        periode: _per,
                        periodeLibelle: assPeriodesMere.firstWhere((p) => p.$1 == _per).$2,
                        depuis: _depuis(c),
                        lignes: _lignesTiers(c))),
              ]),
            ]);
      },
    );
  }
}
