import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/facture_tiers_poste.dart';
import '../../donnees/tiers_poste.dart';
import '../../impression/apercu.dart';
import '../../impression/identite_poste.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../m12/aib_taux_carte.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../m9/facture_tiers_piece.dart';
import 'commun.dart';

/// `m8-factures-tiers` — « Factures à un tiers » (Direction de Baguidi, 23/11/2026, BE 1 à BE 12) : le tiers qui prend en charge, en tout ou partie, des prestations d'UN OU PLUSIEURS patients
/// (entreprise, assureur, convention) reçoit SA facture, distincte de celle du patient. Quatre onglets : les factures (brouillon, décision de l'AIB, émission, avoir), les tiers (fiche versionnée par
/// date), les règlements reçus et leur lettrage, les créances par tiers (balance âgée aux tranches du réglage). Les REFUS sont ceux du domaine (nommés) ; une commande dont le geste manque est ABSENTE.
///
/// Écran ajouté au ruban (domaine Finances, Facturation & Caisse) par `DonneesNavigation.adapterManifeste` ; ses droits de lecture sont ceux de « Factures ».
class EcranFacturesTiers extends StatelessWidget with EcranMaquette {
  const EcranFacturesTiers({super.key});

  @override
  String get titre => 'Factures à un tiers';

  @override
  String get description => 'La facture adressée à l’entreprise, l’assureur ou la convention qui prend des prestations en charge : tiers, brouillon, AIB, émission, avoir, règlement et créance.';

  @override
  String get regle =>
      'Une prestation ne se facture qu’à un seul tiers ; une pièce peut réunir plusieurs patients. Le tiers est facturé AVANT l’encaissement : la caisse n’encaisse que la part du patient. Le caissier émet mais ne décide jamais de l’AIB. Une pièce émise ne se réécrit pas : elle se corrige par un avoir.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
        listenable: Listenable.merge([for (final n in [colFacturesTiers, colTiersPayeurs, colReglementsTiers, colLettragesTiers, 'avoirs']) c.magasin.collection(n)]),
        builder: (context, _) => _Corps(c: c));
  }
}

/// Le taux général de l'AIB sur les parts assurées en vigueur à la date de la pièce (décision du 01/12/2026), proposé dans la décision ; vide s'il n'est pas réglé (0).
String _tauxPropose(ContexteEcran c, Object? date) {
  final t = aibTauxGeneralA(c.magasin.collection(parCollectionParametres).toutes, aibCleTauxAssurances, isoJour(date ?? c.aujourdhui));
  return t == 0 ? '' : aibLibelleTaux(t).replaceAll(' %', '');
}

TiersPoste tiersPoste(ContexteEcran c) => TiersPoste(c.magasin, role: c.role, horloge: () => c.aujourdhui, auteur: acteur(c).nom, gestes: droitsGestesEcran(c));

void _refus(BuildContext ctx, String titre, Map<String, Object?> r) =>
    ToastsSigh.afficher(ctx, '$titre (${r['code']}).', type: TypeToast.erreur, detail: '${r['motif']} ${r['geste'] ?? ''}'.trim(), duree: const Duration(seconds: 12));

class _Corps extends StatelessWidget {
  const _Corps({required this.c});
  final ContexteEcran c;

  @override
  Widget build(BuildContext context) {
    final tp = tiersPoste(c);
    final pieces = tp.colFactures.actives.where((f) => f['origine'] == origineFactureTiersLignes).toList();
    final b = tp.creances();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      KpiGrilleSigh(kpis: [
        KpiSigh(libelle: 'Brouillons', valeur: nombre(pieces.where((f) => f['statut'] == statutFactureTiersBrouillon).length), icone: LucideIcons.filePen),
        KpiSigh(libelle: 'Factures émises', valeur: nombre(pieces.where(tiersEstEmise).length), icone: LucideIcons.fileCheck),
        KpiSigh(libelle: 'Créances sur les tiers', valeur: money(b['total'] as int), icone: LucideIcons.hourglass, ton: (b['total'] as int) > 0 ? TonSigh.attention : TonSigh.neutre),
        KpiSigh(libelle: 'Règlements non lettrés', valeur: money(b['nonLettre'] as int), icone: LucideIcons.arrowLeftRight, ton: (b['nonLettre'] as int) > 0 ? TonSigh.attention : TonSigh.neutre),
      ]),
      const SizedBox(height: 16),
      // Le taux général de l'AIB sur les parts assurées (décision du 01/12/2026), proposé à chaque facture : la caisse et l'assurance le règlent ici.
      const CarteTauxAib(cles: {aibCleTauxAssurances}, titre: 'Taux général de l’AIB sur les parts assurées', geste: gesteFactureTiersEmettre),
      const SizedBox(height: 16),
      OngletsSigh(onglets: [
        OngletDef(id: 'factures', libelle: 'Factures', compte: pieces.length, construire: (ctx) => _Factures(c: c, pieces: pieces)),
        OngletDef(id: 'tiers', libelle: 'Tiers payeurs', compte: tp.codes().length, construire: (ctx) => _Tiers(c: c)),
        OngletDef(id: 'reglements', libelle: 'Règlements et lettrage', compte: tp.colReglements.actives.length, construire: (ctx) => _Reglements(c: c)),
        OngletDef(id: 'creances', libelle: 'Créances', construire: (ctx) => _Creances(c: c)),
      ]),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Factures
// ---------------------------------------------------------------------------------------------------------------------------------------------

class _Factures extends StatelessWidget {
  const _Factures({required this.c, required this.pieces});
  final ContexteEcran c;
  final List<Map<String, Object?>> pieces;

  void _imprimer(BuildContext ctx, Map<String, Object?> f) {
    final m = c.magasin;
    afficherApercu(
        ctx,
        pieceFactureTiers(f,
            avoirs: m.collection('avoirs').actives,
            libelleSituation: '${(f['aibDecision'] as Map?)?['situation'] ?? ''}',
            mecefActif: mecefEnService(m),
            signatures: signatairesPieceFactureTiers(m, c.aujourdhui),
            utilisateur: acteur(c).nom,
            edite: c.aujourdhui,
            reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
            identite: identiteImprimeeDe(m, DateTime.tryParse('${f['date']}') ?? c.aujourdhui)));
  }

  void _decider(BuildContext ctx, Map<String, Object?> f) {
    final form = ControleurFormulaire([
      const ChampDef(
          nom: 'appliquer',
          libelle: 'Décision',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.plein,
          options: [OptionChamp('', '— à décider : le logiciel ne décide jamais —'), OptionChamp('oui', 'Appliquer l’AIB'), OptionChamp('non', 'Ne pas appliquer l’AIB (motif obligatoire)')]),
      // LE TAUX SE SAISIT (décision du 01/12/2026) : un champ numérique, décimal permis ; plus de barème ni de situation.
      const ChampDef(
          nom: 'taux',
          libelle: 'Taux de l’AIB (%)',
          type: TypeChamp.nombre,
          col: ColChamp.demi,
          condition: (controle: 'appliquer', quand: ['oui']),
          aide: 'Saisir le taux de cette facture (exemple : 2,5).'),
      const ChampDef(
          nom: 'mode',
          libelle: 'Qui porte l’AIB',
          type: TypeChamp.select,
          col: ColChamp.demi,
          condition: (controle: 'appliquer', quand: ['oui']),
          options: [
            OptionChamp('', '— à dire —'),
            OptionChamp('base_plus_aib', 'La clinique l’ajoute à sa facture'),
            OptionChamp('aib_soustrait', 'L’assureur la retient au règlement'),
          ],
          aide: 'Tous les assureurs ne retiennent pas l’AIB : certains paient toute la part assurée, d’autres paient le net en la retenant.'),
      const ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
    ], {'appliquer': '', 'taux': _tauxPropose(c, f['date']), 'mode': ''});
    afficherModale<void>(ctx,
        titre: 'AIB de la facture à ${f['tiersNom']}',
        sousTitre: '${money(f['base'])} — pièce du ${dateDe(f['date'])}',
        corps: FormulaireSigh(controleur: form),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('ftiers:aib-valider'),
                  libelle: 'Enregistrer la décision',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) return;
                    final oui = v['appliquer'] == 'oui', non = v['appliquer'] == 'non';
                    final r = tiersPoste(c).deciderAib(f['id'], {
                      if (oui || non) 'appliquer': oui,
                      'taux': '${v['taux'] ?? ''}',
                      'mode': '${v['mode'] ?? ''}',
                      'motif': '${v['motif'] ?? ''}',
                    });
                    if (r['ok'] != true) {
                      _refus(ctx, 'Décision refusée', r);
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Décision de l’AIB enregistrée.', type: TypeToast.succes, detail: '${(r['decision'] as Map)['taux']} % ${(r['decision'] as Map)['appliquer'] == true ? 'appliqués' : 'non appliqué'}.');
                  }),
            ]);
  }

  void _emettre(BuildContext ctx, Map<String, Object?> f) {
    final r = tiersPoste(c).emettre(f['id']);
    if (r['ok'] != true) {
      _refus(ctx, 'Émission refusée', r);
      return;
    }
    ToastsSigh.afficher(ctx, 'Facture ${r['numero']} émise.',
        type: TypeToast.succes,
        detail: 'Dû par le tiers : ${money(r['montantDu'])}. ${r['provisoire'] == true ? 'Numéro provisoire : la mère donnera le rang définitif. ' : ''}'
            '${r['ecritureStatut'] == 'non_passee' ? 'Écriture non passée : ${r['ecritureMotif']}' : 'Écriture comptable passée en brouillon.'}',
        duree: const Duration(seconds: 10));
  }

  void _abandonner(BuildContext ctx, Map<String, Object?> f) {
    final form = ControleurFormulaire([const ChampDef(nom: 'motif', libelle: 'Motif de l’abandon', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein, requis: true)]);
    afficherModale<void>(ctx,
        titre: 'Abandonner le brouillon',
        corps: FormulaireSigh(controleur: form),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('ftiers:abandon-valider'),
                  libelle: 'Abandonner (archivé)',
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) return;
                    final r = tiersPoste(c).abandonner(f['id'], '${v['motif']}');
                    if (r['ok'] != true) {
                      _refus(ctx, 'Abandon refusé', r);
                      return;
                    }
                    fermer();
                  }),
            ]);
  }

  void _avoir(BuildContext ctx, Map<String, Object?> f) {
    final reste = resteAvoirableFactureTiers(f);
    final form = ControleurFormulaire([
      const ChampDef(nom: 'motif', libelle: 'Motif de l’avoir', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein, requis: true),
      ChampDef(nom: 'montant', libelle: 'Montant (FCFA) — vide : tout le reste (${money(reste)})', type: TypeChamp.nombre, col: ColChamp.demi),
    ]);
    afficherModale<void>(ctx,
        titre: 'Avoir sur ${f['numero']}',
        sousTitre: '${f['tiersNom']} — reste avoirable ${money(reste)}',
        corps: FormulaireSigh(controleur: form),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('ftiers:avoir-valider'),
                  libelle: 'Émettre l’avoir',
                  icone: LucideIcons.undo2,
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) return;
                    final montant = v['montant'] is num ? v['montant'] as num : num.tryParse('${v['montant'] ?? ''}');
                    final r = emettreAvoirTiers(c.magasin,
                        role: c.role,
                        maintenant: c.aujourdhui,
                        factureId: '${f['id']}',
                        motif: '${v['motif']}',
                        montant: montant,
                        gestes: droitsGestesEcran(c),
                        auteur: acteur(c).nom,
                        fileul: false);
                    if (!r.ok) {
                      _refus(ctx, 'Avoir refusé', {'code': r.refus!.code, 'motif': r.refus!.motif, 'geste': r.refus!.geste});
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Avoir ${r.fiche!['reference']} émis sur ${f['numero']}.',
                        type: TypeToast.succes, detail: '${money(r.fiche!['montant'])} contre-passés. La pièce émise n’est pas réécrite : elle porte son avoir.', annuler: r.annuler, messageAnnulation: 'Avoir annulé — archivé.');
                  }),
            ]);
  }

  Widget _statut(Map<String, Object?> f) {
    if (f['statut'] == statutFactureTiersBrouillon) {
      final dec = f['aibDecision'];
      return BadgeSigh(dec == null ? 'Brouillon — AIB à décider' : 'Brouillon — AIB décidé', ton: dec == null ? TonSigh.attention : TonSigh.info);
    }
    if (d_provisoire(f)) return const BadgeSigh('Émise — rang provisoire', ton: TonSigh.attention);
    return const BadgeSigh('Émise', ton: TonSigh.succes);
  }

  bool d_provisoire(Map<String, Object?> f) => tiersNumeroProvisoire(f['numero']);

  @override
  Widget build(BuildContext context) {
    final tp = tiersPoste(c);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!tp.peutEmettre)
        const NoteSigh('Proposer et émettre une facture à un tiers est le geste réservé « Émettre une facture à un tiers payeur » : ce profil consulte.', key: Key('ftiers:reserve'), icone: LucideIcons.lock)
      else
        Align(
            alignment: Alignment.centerLeft,
            child: BoutonSigh(
                key: const Key('ftiers:nouvelle'),
                libelle: 'Nouvelle facture à un tiers',
                icone: LucideIcons.plus,
                onPressed: () => ouvrirNouvelleFactureTiers(context, c))),
      const SizedBox(height: 12),
      TableauSigh(
        key: const Key('ftiers:table'),
        lignes: trierPar<Map<String, Object?>>(pieces, (r) => r['date'], descendant: true),
        messageVide: 'Aucune facture à un tiers.',
        colonnes: [
          ColonneTableau(cle: 'numero', libelle: 'Numéro', texte: (r) => '${r['numero'] ?? '(brouillon)'}'),
          ColonneTableau(cle: 'date', libelle: 'Date', texte: (r) => dateDe(r['date'])),
          ColonneTableau(cle: 'tiersNom', libelle: 'Tiers', texte: (r) => '${r['tiersNom']} (${r['tiersCode']})'),
          ColonneTableau(cle: 'patients', libelle: 'Patients', texte: (r) => '${((r['patients'] as List?) ?? const []).length}'),
          ColonneTableau(cle: 'base', libelle: 'Base', droite: true, texte: (r) => money(r['base'])),
          ColonneTableau(cle: 'aibMontant', libelle: 'AIB', droite: true, texte: (r) => r['aibMontant'] == null ? '—' : '${r['aibTaux']} % — ${money(r['aibMontant'])}'),
          ColonneTableau(cle: 'montantDu', libelle: 'Dû par le tiers', droite: true, texte: (r) => r['montantDu'] == null ? '—' : money(r['montantDu'])),
          ColonneTableau(cle: 'statut', libelle: 'État', texte: (r) => '${r['statut']}', rendu: (_, r) => _statut(r)),
        ],
        actionsLigne: (ctx, r) {
          final brouillon = r['statut'] == statutFactureTiersBrouillon;
          return [
            if (!brouillon) BoutonIcone(key: Key('ftiers:imprimer:${r['id']}'), icone: LucideIcons.printer, libelle: 'Aperçu et impression', onPressed: () => _imprimer(ctx, r)),
            if (brouillon && tp.peutDeciderAib) BoutonIcone(key: Key('ftiers:aib:${r['id']}'), icone: LucideIcons.percent, libelle: 'Décider de l’AIB', onPressed: () => _decider(ctx, r)),
            if (brouillon && tp.peutEmettre) BoutonIcone(key: Key('ftiers:emettre:${r['id']}'), icone: LucideIcons.send, libelle: 'Émettre', onPressed: () => _emettre(ctx, r)),
            if (brouillon && tp.peutEmettre) BoutonIcone(key: Key('ftiers:abandonner:${r['id']}'), icone: LucideIcons.archive, libelle: 'Abandonner le brouillon', onPressed: () => _abandonner(ctx, r)),
            if (!brouillon && tp.peutCorriger && resteAvoirableFactureTiers(r) > 0) BoutonIcone(key: Key('ftiers:avoir:${r['id']}'), icone: LucideIcons.undo2, libelle: 'Émettre un avoir', onPressed: () => _avoir(ctx, r)),
            BoutonIcone(
                icone: LucideIcons.eye,
                libelle: 'Détail',
                onPressed: () => afficherTiroir<void>(ctx,
                    titre: '${r['numero'] ?? 'Brouillon'}',
                    sousTitre: '${r['tiersNom']}',
                    corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      DescListeSigh([
                        ('Tiers', '${r['tiersNom']} — IFU ${r['acheteurIfu']}'),
                        ('Patients', ((r['patients'] as List?) ?? const []).map((p) => (p as Map)['patientNom']).join(', ')),
                        ('Base', money(r['base'])),
                        if (r['aibDecision'] != null) ('Décision de l’AIB', (r['aibDecision'] as Map)['appliquer'] == true ? '${(r['aibDecision'] as Map)['taux']} % (${(r['aibDecision'] as Map)['situation']})' : 'non appliqué : ${(r['aibDecision'] as Map)['motif']}'),
                        if (r['montantDu'] != null) ('Dû par le tiers', '${money(r['montantDu'])} (mode : ${r['modeMontantDu']})'),
                        ('Part restante du patient', money(r['partPatientRestante'])),
                        if (r['ecritureStatut'] == 'non_passee') ('Écriture comptable', 'non passée : ${r['ecritureMotif']}'),
                        if (n(r['montantAvoirs']) > 0) ('Avoirs portés', money(r['montantAvoirs'])),
                      ]),
                      const SizedBox(height: 12),
                      NoteSigh(rattachementFactureTiers(r), icone: LucideIcons.link),
                    ]))),
          ];
        },
      ),
    ]);
  }
}

/// LA NOUVELLE FACTURE À UN TIERS : le tiers, la date, puis les lignes des factures de patients (une facture à la fois ; plusieurs patients possibles). Ouverte depuis l'écran ET depuis la caisse
/// (BE 11 : le tiers est facturé AVANT l'encaissement), avec [facturePatient] déjà choisie.
Future<void> ouvrirNouvelleFactureTiers(BuildContext ctx, ContexteEcran c, {Map<String, Object?>? facturePatient}) {
  return afficherModale<void>(ctx, titre: 'Nouvelle facture à un tiers', sousTitre: 'Brouillon : l’AIB se décide ensuite, l’émission donne le numéro.', corps: _FormNouvelle(c: c, facturePatient: facturePatient), pied: null, taille: TailleModale.lg);
}

class _FormNouvelle extends StatefulWidget {
  const _FormNouvelle({required this.c, this.facturePatient});
  final ContexteEcran c;
  final Map<String, Object?>? facturePatient;

  @override
  State<_FormNouvelle> createState() => _EtatNouvelle();
}

class _EtatNouvelle extends State<_FormNouvelle> {
  late final ControleurFormulaire _form;
  late final ControleurFormulaire _recherche;
  final List<Map<String, Object?>> _lignes = [];
  final Map<String, ControleurFormulaire> _montants = {};
  Map<String, Object?>? _facture;
  List<Map<String, Object?>> _dispo = [];
  String? _erreur;

  ContexteEcran get c => widget.c;

  @override
  void initState() {
    super.initState();
    final tp = tiersPoste(c);
    _form = ControleurFormulaire([
      ChampDef(
          nom: 'tiersCode',
          libelle: 'Tiers payeur',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.demi,
          options: [const OptionChamp('', '— choisir —'), for (final code in tp.codes()) OptionChamp(code, '$code — ${tp.versions(code).last['nom']}')]),
      const ChampDef(nom: 'date', libelle: 'Date de la pièce', type: TypeChamp.date, col: ColChamp.demi),
    ], {'tiersCode': '', 'date': iso(c.aujourdhui)});
    _recherche = ControleurFormulaire([const ChampDef(nom: 'numero', libelle: 'Numéro de la facture du patient', col: ColChamp.demi)], {'numero': '${widget.facturePatient?['numero'] ?? ''}'});
    if (widget.facturePatient != null) _chercher();
  }

  void _chercher() {
    final num = '${_recherche['numero'] ?? ''}'.trim();
    final f = c.magasin.collection('factures').actives.where((x) => '${x['numero']}' == num).firstOrNull;
    final lf = tiersPoste(c).lignesFacturables(f?['id']);
    setState(() {
      _erreur = null;
      if (f == null || !lf.ok) {
        _facture = null;
        _dispo = [];
        _erreur = f == null ? 'La facture « $num » n’existe pas.' : '${lf.refus!.code} : ${lf.refus!.motif}';
        return;
      }
      _facture = f;
      _dispo = [for (final l in (lf.donnees!['lignes'] as List).cast<Map<String, Object?>>()) if (l['disponible'] != null && (l['disponible'] as int) > 0) l];
      for (final l in _dispo) {
        _montants['${f['id']}#${l['ligneId']}'] = ControleurFormulaire([const ChampDef(nom: 'montant', libelle: 'Montant pris en charge', type: TypeChamp.nombre, col: ColChamp.plein)], {'montant': l['disponible']});
      }
    });
  }

  void _ajouter(Map<String, Object?> l) {
    final cle = '${_facture!['id']}#${l['ligneId']}';
    final montant = _montants[cle]?['montant'];
    setState(() {
      _lignes.removeWhere((x) => '${x['factureId']}#${x['ligneId']}' == cle);
      _lignes.add({'factureId': _facture!['id'], 'ligneId': l['ligneId'], 'montant': montant is num ? montant : num.tryParse('$montant'), 'designation': l['designation'], 'factureNumero': _facture!['numero'], 'patient': _facture!['patient']});
    });
  }

  void _proposer() {
    final v = _form.valider();
    if (v == null) return;
    final r = tiersPoste(c).proposer({
      'tiersCode': '${v['tiersCode']}',
      'date': '${v['date']}',
      'lignes': [for (final l in _lignes) {'factureId': l['factureId'], 'ligneId': l['ligneId'], 'montant': l['montant']}],
    });
    if (r['ok'] != true) {
      setState(() => _erreur = '${r['code']} : ${r['motif']} ${r['geste'] ?? ''}');
      _refus(context, 'Proposition refusée', r);
      return;
    }
    Navigator.of(context).pop();
    ToastsSigh.afficher(context, 'Brouillon proposé.', type: TypeToast.succes, detail: 'Un rôle qui détient « Tenir l’AIB » décide de l’AIB ; l’émission donne le numéro.');
  }

  @override
  Widget build(BuildContext context) {
    final total = _lignes.fold<num>(0, (a, l) => a + (l['montant'] is num ? l['montant'] as num : 0));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      FormulaireSigh(controleur: _form),
      const SizedBox(height: 12),
      FormulaireSigh(controleur: _recherche),
      Align(alignment: Alignment.centerLeft, child: BoutonSigh(key: const Key('ftiers:chercher'), libelle: 'Voir les lignes de cette facture', variante: VarianteBouton.secondaire, onPressed: _chercher)),
      if (_erreur != null) Padding(padding: const EdgeInsets.only(top: 8), child: NoteSigh(_erreur!, key: const Key('ftiers:erreur'), ton: TonSigh.danger, icone: LucideIcons.circleAlert)),
      if (_facture != null) ...[
        const SizedBox(height: 8),
        Text('Facture ${_facture!['numero']} — ${_facture!['patient']}', style: const TextStyle(fontWeight: FontWeight.w600)),
        if (_dispo.isEmpty) const NoteSigh('Aucune ligne facturable à un tiers : toutes sont prises, encaissées, ou sans prix.', ton: TonSigh.attention, icone: LucideIcons.inbox),
        for (final l in _dispo)
          Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(children: [
                Expanded(flex: 3, child: Text('${l['designation']} — reste facturable ${money(l['disponible'])}')),
                Expanded(flex: 2, child: FormulaireSigh(controleur: _montants['${_facture!['id']}#${l['ligneId']}']!)),
                const SizedBox(width: 8),
                BoutonSigh(key: Key('ftiers:ajouter:${l['ligneId']}'), libelle: 'Ajouter', variante: VarianteBouton.secondaire, onPressed: () => _ajouter(l)),
              ])),
      ],
      const SizedBox(height: 12),
      if (_lignes.isNotEmpty)
        CarteSigh(
            titre: 'Lignes de la pièce — ${money(total)}',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final l in _lignes)
                Row(children: [
                  Expanded(child: Text('${l['patient']} · ${l['factureNumero']} · ${l['designation']}')),
                  Text(money(l['montant'])),
                  IconButton(
                      tooltip: 'Retirer la ligne',
                      icon: const Icon(LucideIcons.x, size: 16),
                      onPressed: () => setState(() => _lignes.remove(l))),
                ]),
            ])),
      const SizedBox(height: 12),
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: () => Navigator.of(context).pop()),
        const SizedBox(width: 8),
        BoutonSigh(key: const Key('ftiers:proposer'), libelle: 'Proposer la facture', icone: LucideIcons.filePlus, onPressed: _lignes.isEmpty ? null : _proposer),
      ]),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Tiers
// ---------------------------------------------------------------------------------------------------------------------------------------------

class _Tiers extends StatelessWidget {
  const _Tiers({required this.c});
  final ContexteEcran c;

  void _fiche(BuildContext ctx, {Map<String, Object?>? existant}) {
    final form = ControleurFormulaire([
      const ChampDef(nom: 'nom', libelle: 'Nom du tiers', col: ColChamp.plein, requis: true),
      const ChampDef(nom: 'ifu', libelle: 'IFU (13 chiffres)', col: ColChamp.demi, aide: 'Facultatif.'),
      ChampDef(
          nom: 'type', libelle: 'Type', type: TypeChamp.select, col: ColChamp.demi, requis: true, options: [for (final t in tiersTypes) OptionChamp(t, t)]),
      const ChampDef(nom: 'delaiPaiementJours', libelle: 'Délai de paiement (jours)', type: TypeChamp.nombre, col: ColChamp.demi, aide: 'Vide : l’échéance est « non calculable ».'),
      const ChampDef(nom: 'dateEffet', libelle: 'Date d’effet', type: TypeChamp.date, col: ColChamp.demi),
      if (existant != null) const ChampDef(nom: 'motif', libelle: 'Motif du changement', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein, requis: true),
    ], {
      'nom': existant?['nom'] ?? '',
      'ifu': existant?['ifu'] ?? '',
      'type': existant?['type'] ?? 'entreprise',
      'delaiPaiementJours': existant?['delaiPaiementJours'],
      'dateEffet': iso(c.aujourdhui),
    });
    afficherModale<void>(ctx,
        titre: existant == null ? 'Nouveau tiers payeur' : 'Nouvelle version de ${existant['code']}',
        corps: FormulaireSigh(controleur: form),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('ftiers:tiers-valider'),
                  libelle: 'Enregistrer',
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) return;
                    final tp = tiersPoste(c);
                    final r = existant == null ? tp.creerTiers({...v}) : tp.nouvelleVersion('${existant['code']}', {...v});
                    if (r['ok'] != true) {
                      _refus(ctx, 'Fiche refusée', r);
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Tiers ${r['code']} enregistré.', type: TypeToast.succes);
                  }),
            ]);
  }

  @override
  Widget build(BuildContext context) {
    final tp = tiersPoste(c);
    final courantes = [for (final code in tp.codes()) tp.versions(code).last];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (tp.peutEmettre)
        Align(alignment: Alignment.centerLeft, child: BoutonSigh(key: const Key('ftiers:nouveau-tiers'), libelle: 'Nouveau tiers payeur', icone: LucideIcons.plus, onPressed: () => _fiche(context))),
      const SizedBox(height: 12),
      TableauSigh(
        key: const Key('ftiers:tiers-table'),
        lignes: courantes,
        messageVide: 'Aucun tiers payeur.',
        colonnes: [
          const ColonneTableau(cle: 'code', libelle: 'Code'),
          const ColonneTableau(cle: 'nom', libelle: 'Nom'),
          ColonneTableau(cle: 'ifu', libelle: 'IFU', texte: (r) => '${r['ifu'] ?? '— à renseigner'}'),
          const ColonneTableau(cle: 'type', libelle: 'Type'),
          ColonneTableau(cle: 'delaiPaiementJours', libelle: 'Délai', texte: (r) => r['delaiPaiementJours'] == null ? 'non convenu' : '${r['delaiPaiementJours']} j'),
          ColonneTableau(cle: 'version', libelle: 'Version', texte: (r) => 'v${r['version']} du ${dateDe(r['dateEffet'])}'),
        ],
        actionsLigne: (ctx, r) => [
          if (tp.peutEmettre) BoutonIcone(key: Key('ftiers:version:${r['code']}'), icone: LucideIcons.pencil, libelle: 'Nouvelle version datée', onPressed: () => _fiche(ctx, existant: r)),
        ],
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Règlements et lettrage
// ---------------------------------------------------------------------------------------------------------------------------------------------

class _Reglements extends StatelessWidget {
  const _Reglements({required this.c});
  final ContexteEcran c;

  void _nouveau(BuildContext ctx) {
    final tp = tiersPoste(c);
    final form = ControleurFormulaire([
      ChampDef(nom: 'tiersCode', libelle: 'Tiers payeur', type: TypeChamp.select, requis: true, col: ColChamp.demi, options: [const OptionChamp('', '— choisir —'), for (final code in tp.codes()) OptionChamp(code, '$code — ${tp.versions(code).last['nom']}')]),
      const ChampDef(nom: 'montant', libelle: 'Montant reçu (FCFA)', type: TypeChamp.nombre, requis: true, col: ColChamp.demi),
      const ChampDef(nom: 'referencePaiement', libelle: 'Référence du paiement', requis: true, col: ColChamp.demi, aide: 'Chèque, virement, bordereau.'),
      ChampDef(nom: 'mode', libelle: 'Mode', type: TypeChamp.select, requis: true, col: ColChamp.demi, options: [for (final (code, libelle, _) in modesPaiement) OptionChamp(code, libelle)]),
      const ChampDef(nom: 'date', libelle: 'Date de réception', type: TypeChamp.date, col: ColChamp.demi),
    ], {'tiersCode': '', 'mode': 'virement', 'date': iso(c.aujourdhui)});
    afficherModale<void>(ctx,
        titre: 'Règlement reçu d’un tiers',
        corps: FormulaireSigh(controleur: form),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('ftiers:reglement-valider'),
                  libelle: 'Enregistrer le règlement',
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) return;
                    final r = tiersPoste(c).reglement({...v});
                    if (r['ok'] != true) {
                      _refus(ctx, 'Règlement refusé', r);
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Règlement ${r['numero']} enregistré.', type: TypeToast.succes, detail: 'Il ne diminue aucune créance tant qu’il n’est pas lettré.');
                  }),
            ]);
  }

  void _lettrer(BuildContext ctx, Map<String, Object?> reglement) {
    final tp = tiersPoste(c);
    final dues = [for (final f in tp.piecesEmises()) if (tiersCleDe(f) == '${reglement['tiersCode']}' && tp.creance(f) > 0) f];
    final reste = tp.resteNonLettre(reglement);
    final form = ControleurFormulaire([
      for (final f in dues) ChampDef(nom: 'p_${f['id']}', libelle: '${f['numero']} — reste dû ${money(tp.creance(f))}', type: TypeChamp.nombre, col: ColChamp.plein),
    ]);
    afficherModale<void>(ctx,
        titre: 'Lettrer ${reglement['numero']}',
        sousTitre: 'Reste à lettrer ${money(reste)} ; un trop-perçu reste non lettré.',
        corps: dues.isEmpty ? const NoteSigh('Aucune facture due pour ce tiers.', ton: TonSigh.attention, icone: LucideIcons.inbox) : FormulaireSigh(controleur: form),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              if (dues.isNotEmpty)
                BoutonSigh(
                    key: const Key('ftiers:lettrer-valider'),
                    libelle: 'Lettrer',
                    onPressed: () {
                      final v = form.valider();
                      if (v == null) return;
                      final aff = <Map<String, Object?>>[];
                      for (final f in dues) {
                        final x = v['p_${f['id']}'];
                        final m = x is num ? x : num.tryParse('${x ?? ''}');
                        if (m != null && m != 0) aff.add({'factureTiersId': f['id'], 'montant': m});
                      }
                      final r = tiersPoste(c).lettrer(reglement['id'], aff);
                      if (r['ok'] != true) {
                        _refus(ctx, 'Lettrage refusé', r);
                        return;
                      }
                      fermer();
                      ToastsSigh.afficher(ctx, '${money(r['lettre'])} lettrés.', type: TypeToast.succes, detail: 'Reste non lettré : ${money(r['resteNonLettre'])}.');
                    }),
            ]);
  }

  void _delettrer(BuildContext ctx, Map<String, Object?> l) {
    final form = ControleurFormulaire([const ChampDef(nom: 'motif', libelle: 'Motif du délettrage', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein, requis: true)]);
    afficherModale<void>(ctx,
        titre: 'Défaire le lettrage',
        corps: FormulaireSigh(controleur: form),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('ftiers:delettrer-valider'),
                  libelle: 'Défaire (archivé)',
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) return;
                    final r = tiersPoste(c).delettrer(l['id'], '${v['motif']}');
                    if (r['ok'] != true) {
                      _refus(ctx, 'Délettrage refusé', r);
                      return;
                    }
                    fermer();
                  }),
            ]);
  }

  @override
  Widget build(BuildContext context) {
    final tp = tiersPoste(c);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (tp.peutEmettre)
        Align(alignment: Alignment.centerLeft, child: BoutonSigh(key: const Key('ftiers:nouveau-reglement'), libelle: 'Enregistrer un règlement reçu', icone: LucideIcons.plus, onPressed: () => _nouveau(context))),
      const SizedBox(height: 12),
      TableauSigh(
        key: const Key('ftiers:reglements-table'),
        lignes: trierPar<Map<String, Object?>>(tp.colReglements.actives, (r) => r['date'], descendant: true),
        messageVide: 'Aucun règlement reçu.',
        colonnes: [
          const ColonneTableau(cle: 'numero', libelle: 'Numéro'),
          ColonneTableau(cle: 'date', libelle: 'Reçu le', texte: (r) => dateDe(r['date'])),
          const ColonneTableau(cle: 'tiersCode', libelle: 'Tiers'),
          ColonneTableau(cle: 'montant', libelle: 'Montant', droite: true, texte: (r) => money(r['montant'])),
          ColonneTableau(cle: 'reste', libelle: 'Non lettré', droite: true, texte: (r) => money(tp.resteNonLettre(r))),
          const ColonneTableau(cle: 'referencePaiement', libelle: 'Référence'),
        ],
        actionsLigne: (ctx, r) => [
          if (tp.peutCorriger && tp.resteNonLettre(r) > 0) BoutonIcone(key: Key('ftiers:lettrer:${r['id']}'), icone: LucideIcons.link, libelle: 'Lettrer', onPressed: () => _lettrer(ctx, r)),
        ],
      ),
      const SizedBox(height: 16),
      TableauSigh(
        key: const Key('ftiers:lettrages-table'),
        lignes: tp.colLettrages.actives,
        messageVide: 'Aucun lettrage.',
        colonnes: [
          const ColonneTableau(cle: 'reglementNumero', libelle: 'Règlement'),
          const ColonneTableau(cle: 'factureNumero', libelle: 'Facture'),
          ColonneTableau(cle: 'montant', libelle: 'Montant lettré', droite: true, texte: (r) => money(r['montant'])),
          ColonneTableau(cle: 'date', libelle: 'Le', texte: (r) => dateDe(r['date'])),
        ],
        actionsLigne: (ctx, r) => [
          if (tp.peutCorriger) BoutonIcone(key: Key('ftiers:delettrer:${r['id']}'), icone: LucideIcons.unlink, libelle: 'Défaire le lettrage', onPressed: () => _delettrer(ctx, r)),
        ],
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Créances
// ---------------------------------------------------------------------------------------------------------------------------------------------

class _Creances extends StatelessWidget {
  const _Creances({required this.c});
  final ContexteEcran c;

  @override
  Widget build(BuildContext context) {
    final tp = tiersPoste(c);
    final b = tp.creances();
    final tr = assTranchesDef(tp.bornes());
    final lignes = (b['lignes'] as List).cast<Map<String, Object?>>();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      NoteSigh(
          'Créance d’une pièce = montant dû (selon le réglage « Facture à un tiers : montant dû et AIB », mode en vigueur à l’émission) moins les avoirs et les lettrages. Échéance = date de la pièce + délai du tiers ; sans délai : « non calculable ». '
          'Les tranches sont lues en base (${tr.map((t) => t.libelleKpi).join(' · ')}). Une pièce née du relevé de M9 y figure aussi (convergence).',
          icone: LucideIcons.info),
      const SizedBox(height: 12),
      TableauSigh(
        key: const Key('ftiers:creances-table'),
        lignes: lignes,
        messageVide: 'Aucune créance sur un tiers.',
        colonnes: [
          ColonneTableau(cle: 'nom', libelle: 'Tiers', texte: (r) => '${r['nom']} (${r['code']})'),
          ColonneTableau(cle: 'facture', libelle: 'Facturé', droite: true, texte: (r) => money(r['facture'])),
          ColonneTableau(cle: 'du', libelle: 'Dû', droite: true, texte: (r) => money(r['du'])),
          for (var i = 0; i < 3; i++) ColonneTableau(cle: 'tranche${i + 1}', libelle: tr[i].libelleColonne, droite: true, texte: (r) => money(r['tranche${i + 1}'])),
          ColonneTableau(cle: 'enRetard', libelle: 'En retard', droite: true, texte: (r) => money(r['enRetard'])),
          ColonneTableau(cle: 'echeanceIncalculable', libelle: 'Échéance non calculable', droite: true, texte: (r) => money(r['echeanceIncalculable'])),
        ],
      ),
      if ((b['nonLettre'] as int) > 0) ...[
        const SizedBox(height: 12),
        NoteSigh('Règlements non lettrés : ${money(b['nonLettre'])} (un règlement non lettré ne diminue aucune créance ; un trop-perçu reste ici, sans remboursement géré).', key: const Key('ftiers:nonlettre'), ton: TonSigh.attention, icone: LucideIcons.arrowLeftRight),
      ],
    ]);
  }
}
