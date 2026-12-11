import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../donnees/session_caisse_poste.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'commun.dart';

DateTime _jour(Object? s) {
  final d = DateTime.tryParse('$s');
  return d == null ? DateTime(1970) : DateTime(d.year, d.month, d.day);
}

/// `m8-operations` — toute opération de caisse, quelle que soit la pièce émise ; l'INVENTAIRE arrête la caisse sur une période et se compare
/// à l'espèce comptée : un écart doit être expliqué avant clôture, jamais absorbé en silence.
class EcranOperations extends StatefulWidget with EcranMaquette {
  const EcranOperations({super.key});

  @override
  String get description =>
      'Tickets, factures et avoirs passés en caisse, avec inventaire journalier ou hebdomadaire.';

  @override
  String get regle =>
      'Toute opération de caisse est ici, quelle que soit la pièce émise. L’inventaire arrête la caisse sur une période et se compare à l’espèce comptée ; un écart doit être expliqué avant clôture, jamais absorbé en silence.';

  @override
  String get titre => 'Opérations de caisse';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      BoutonSigh(
          libelle: 'Recettes par période',
          icone: LucideIcons.trendingUp,
          variante: VarianteBouton.secondaire,
          onPressed: () => c.aller('m8-recettes')),
      if (c.droit.editer)
        BoutonSigh(
            libelle: 'Émettre une facture',
            icone: LucideIcons.receipt,
            onPressed: () => c.aller('m8-facturation')),
    ];
  }

  @override
  State<EcranOperations> createState() => _EcranOperationsState();
}

class _EcranOperationsState extends State<EcranOperations> {
  ControleurFormulaire? _f;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _f ??= ControleurFormulaire([
      ChampDef(
          nom: 'periode',
          libelle: 'Périodicité',
          type: TypeChamp.select,
          col: ColChamp.tiers,
          options: [
            for (final p in periodes.take(3)) OptionChamp(p.id, p.label)
          ]),
      const ChampDef(
          nom: 'au',
          libelle: 'Arrêtée au',
          type: TypeChamp.date,
          col: ColChamp.tiers),
    ], {
      'periode': 'jour',
      'au': iso(ContexteEcran.of(context).aujourdhui)
    })
      ..addListener(() => setState(() {}));
  }

  Bornes _b() => bornes('${_f!['periode']}', _jour(_f!['au']));

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('factures');
    return ListenableBuilder(
      listenable: Listenable.merge([col, c.magasin.collection(colVersements), c.magasin.collection(colMouvementsCaisse), c.magasin.collection(colSessionsCaisse)]),
      builder: (context, _) {
        final b = _b();
        // LES ENTRÉES ET SORTIES LIBRES de la période (06/12/2026) : approvisionnement, caution, petite dépense, remise en banque, versement au coffre.
        final libres = [
          for (final x in operationsLibres(c.magasin.collection(colMouvementsCaisse).toutes))
            if (dansBornes(_jour(x['date']), b)) x
        ];
        num totalLibres(bool entree) => libres.where((x) => (x['entree'] == true) == entree).fold<num>(0, (a, x) => a + n(x['montant']));
        final peutOperer = gestesEcran(c).peut(c.role, gesteCaisseSession) && SessionCaissePoste.ouverte(c.magasin) != null;
        final ops = [
          for (final f in col.actives)
            if (dansBornes(_jour(f['date']), b)) f
        ];
        final avoirs = ops.where((f) => n(f['montantTTC']) < 0).toList();
        num som(Iterable<Fiche> r, String k) =>
            r.fold<num>(0, (a, x) => a + n(x[k]));
        final encaisse = som(ops, 'montantPaye');
        // La ventilation par mode lit les VERSEMENTS (Direction, 20/11/2026), non le mode unique de la pièce.
        final parMode = repartitionParType(ops, c.magasin.collection(colVersements).toutes);
        final ventilation = [
          for (final e
              in (parMode.entries.toList()
                ..sort((a, b) => b.value.compareTo(a.value))))
            <String, Object?>{'mode': libelleDeType(c.magasin.collection(colTypesVersement).toutes, e.key, repli: modeLabel), 'montant': e.value}
        ];
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CarteSigh(
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                    Expanded(child: FormulaireSigh(controleur: _f!)),
                    const SizedBox(width: 12),
                    if (c.droit.editer)
                      BoutonSigh(
                          libelle: 'Inventaire de caisse',
                          icone: LucideIcons.clipboardCheck,
                          onPressed: () => _inventaire(context, b, ops)),
                  ])),
              const SizedBox(height: 16),
              KpiGrilleSigh(kpis: [
                KpiSigh(
                    libelle: 'Opérations',
                    valeur: nombre(ops.length),
                    icone: LucideIcons.scrollText,
                    indice: '${dateFR(b.debut)} → ${dateFR(b.fin)}'),
                KpiSigh(
                    libelle: 'Encaissé',
                    valeur: money(encaisse),
                    icone: LucideIcons.banknote,
                    ton: TonSigh.succes),
                KpiSigh(
                    libelle: 'Reste à encaisser',
                    valeur: money(som(ops, 'reliquat')),
                    icone: LucideIcons.hourglass,
                    ton: TonSigh.attention),
                KpiSigh(
                    libelle: 'Avoirs',
                    valeur: nombre(avoirs.length),
                    icone: LucideIcons.fileMinus,
                    ton: avoirs.isNotEmpty ? TonSigh.danger : TonSigh.neutre,
                    indice: money(som(avoirs, 'montantTTC').abs())),
              ]),
              const SizedBox(height: 16),
              CarteSigh(
                  titre: 'Ventilation des encaissements',
                  sansRemplissage: true,
                  child: MiniTableauSigh(
                      vide: 'Aucune donnée.',
                      colonnes: [
                        ColonneMini('Mode de règlement', (r) => '${r['mode']}'),
                        ColonneMini('Montant', (r) => m(r['montant']),
                            droite: true),
                        ColonneMini(
                            'Part',
                            (r) => encaisse != 0
                                ? '${(n(r['montant']) * 100 / encaisse).round()} %'
                                : '—',
                            droite: true),
                      ],
                      lignes: ventilation)),
              const SizedBox(height: 16),
              TableauSigh(
                key: const Key('operations:libres'),
                titre: 'Entrées et sorties de caisse (hors factures)',
                lignes: libres,
                taillePage: 10,
                triInitial: 'dateHeure',
                sensInitial: 'desc',
                nomExport: 'operations-libres-caisse',
                messageVide: 'Aucune entrée ni sortie libre sur la période.',
                indiceVide: 'Entrées ${money(0)} — sorties ${money(0)}.',
                selectionnable: false,
                filtres: [
                  FiltreTableau(nom: 'categorie', libelle: 'Catégorie', options: [for (final k in categoriesOperationLibre) OptionChamp(k.code, k.libelle)]),
                ],
                actions: [
                  // Passer une opération est une ÉCRITURE dans la session ouverte : sans le geste « Tenir sa caisse » ou sans session, la commande est ABSENTE.
                  if (peutOperer)
                    BoutonSigh(
                        key: const Key('operations:nouvelle'),
                        libelle: 'Nouvelle opération de caisse',
                        icone: LucideIcons.plus,
                        taille: TailleBouton.sm,
                        onPressed: () => _operationLibre(context)),
                ],
                colonnes: [
                  const ColonneTableau(cle: 'numero', libelle: 'N°', sansCoupure: true),
                  ColonneTableau(cle: 'dateHeure', libelle: 'Date et heure', sansCoupure: true, texte: (x) => '${dateDe(x['date'])} ${heureDuJournal(x['dateHeure'])}'.trim(), valeur: (x) => x['dateHeure']),
                  ColonneTableau(cle: 'entree', libelle: 'Sens', texte: (x) => x['entree'] == true ? 'Entrée' : 'Sortie', rendu: (_, x) => BadgeSigh(x['entree'] == true ? 'Entrée' : 'Sortie', ton: x['entree'] == true ? TonSigh.succes : TonSigh.attention)),
                  ColonneTableau(cle: 'categorie', libelle: 'Catégorie', texte: (x) => libelleCategorieOperation(x['categorie'])),
                  ColonneTableau(cle: 'montant', libelle: 'Montant', droite: true, texte: (x) => m(x['montant']), valeurExport: (x) => valeurExportNombre(x['montant'])),
                  const ColonneTableau(cle: 'motif', libelle: 'Motif'),
                  ColonneTableau(cle: 'compteContrepartie', libelle: 'Contrepartie', sansCoupure: true, texte: (x) => '${x['compteContrepartie'] ?? '—'}'),
                  ColonneTableau(cle: 'pieceJustificative', libelle: 'Pièce justificative', texte: (x) => '${x['pieceJustificative'] ?? '—'}'),
                  ColonneTableau(cle: 'auteur', libelle: 'Auteur', texte: (x) => '${x['auteur'] ?? x['utilisateur'] ?? '—'}'),
                ],
              ),
              if (libres.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Entrées ${money(totalLibres(true))} — sorties ${money(totalLibres(false))}.',
                        key: const Key('operations:libres:total'), style: const TextStyle(color: JetonsShell.slate600, fontSize: 13))),
              const SizedBox(height: 16),
              TableauSigh(
                titre: 'Pièces passées en caisse',
                lignes: ops,
                taillePage: 15,
                triInitial: 'date',
                sensInitial: 'desc',
                nomExport: 'operations-caisse',
                messageVide: 'Aucune opération sur la période.',
                filtres: [
                  FiltreTableau(
                      nom: 'piece',
                      libelle: 'Type de pièce',
                      options: const [
                        OptionChamp('facture', 'Factures'),
                        OptionChamp('avoir', 'Avoirs'),
                        OptionChamp('proforma', 'Pro-forma')
                      ],
                      correspond: (f, v) => v == 'avoir'
                          ? n(f['montantTTC']) < 0
                          : (v == 'proforma'
                              ? f['proforma'] == true
                              : n(f['montantTTC']) >= 0 &&
                                  f['proforma'] != true)),
                  const FiltreTableau(
                      nom: 'statutPaiement',
                      libelle: 'Règlement',
                      options: [
                        OptionChamp('soldee', 'Soldée'),
                        OptionChamp('partielle', 'Partielle'),
                        OptionChamp('impayee', 'Impayée')
                      ]),
                ],
                colonnes: [
                  ColonneTableau(
                      cle: 'numero',
                      libelle: 'Pièce',
                      sansCoupure: true,
                      texte: (f) => '${f['numero']}',
                      rendu: (_, f) =>
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            Text('${f['numero']}',
                                style: const TextStyle(
                                    fontFamily: 'LiberationMono',
                                    fontSize: 12,
                                    color: JetonsShell.slate700)),
                            if (n(f['montantTTC']) < 0)
                              const Padding(
                                  padding: EdgeInsets.only(left: 4),
                                  child:
                                      BadgeSigh('Avoir', ton: TonSigh.danger)),
                            if (f['operationDissociee'] == true)
                              const Padding(
                                  padding: EdgeInsets.only(left: 4),
                                  child: BadgeSigh('Comptoir')),
                          ])),
                  ColonneTableau(
                      cle: 'date',
                      libelle: 'Date',
                      sansCoupure: true,
                      texte: (f) => dateDe(f['date']),
                      valeur: (f) => f['date']),
                  ColonneTableau(
                      cle: 'patient',
                      libelle: 'Patient',
                      texte: (f) => '${f['patient'] ?? ''}',
                      rendu: (_, f) => Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('${f['patient'] ?? ''}',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: JetonsShell.slate700,
                                        fontSize: 14,
                                        height: 20 / 14)),
                                Text(
                                    f['operationDissociee'] == true
                                        ? 'hors dossier'
                                        : '${f['patientCode'] ?? '—'}',
                                    style: const TextStyle(
                                        fontFamily: 'LiberationMono',
                                        fontSize: 12,
                                        color: JetonsShell.slate400)),
                              ])),
                  const ColonneTableau(cle: 'type', libelle: 'Nature'),
                  ColonneTableau(
                      cle: 'montantTTC',
                      libelle: 'Montant',
                      droite: true,
                      texte: (f) => m(f['montantTTC'])),
                  ColonneTableau(
                      cle: 'montantPaye',
                      libelle: 'Encaissé',
                      droite: true,
                      texte: (f) => m(f['montantPaye']),
                      rendu: (_, f) => Text(m(f['montantPaye']),
                          style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                              color: JetonsShell.slate700))),
                  ColonneTableau(
                      cle: 'modePaiement',
                      libelle: 'Règlement',
                      texte: (f) => modeDeFacture(c.magasin, f)),
                ],
              ),
            ]);
      },
    );
  }

  /// UNE OPÉRATION LIBRE : catégorie, montant, motif, compte de contrepartie CHOISI au plan comptable (l'écriture est équilibrée par construction), pièce justificative
  /// (nom du fichier, ou un document comptable déjà numérisé), auteur = l'agent connecté. Les refus du moteur sont nommés.
  void _operationLibre(BuildContext ctx) {
    final c = ContexteEcran.of(ctx);
    final mg = c.magasin;
    final plafond = SessionCaissePoste.plafondDecaissement(mg, c.aujourdhui);
    final coffre = SessionCaissePoste.compteCoffre(mg, c.aujourdhui);
    final comptes = [
      for (final x in trierPar(mg.collection('comptes').actives, (x) => '${x['num']}'))
        if ('${x['num']}'.length >= 6 && '${x['num']}' != compteCaisse) OptionChamp('${x['num']}', '${x['num']} — ${x['libelle'] ?? ''}')
    ];
    final numerises = mg.collection('documentsComptables').actives;
    final form = ControleurFormulaire([
      ChampDef(nom: 'categorie', libelle: 'Catégorie', type: TypeChamp.select, requis: true, col: ColChamp.demi, options: [
        for (final k in categoriesOperationLibre) OptionChamp(k.code, '${k.entree ? 'Entrée' : 'Sortie'} — ${k.libelle}')
      ]),
      const ChampDef(nom: 'montant', libelle: 'Montant (FCFA)', type: TypeChamp.nombre, requis: true, col: ColChamp.demi),
      ChampDef(nom: 'compte', libelle: 'Compte de contrepartie (plan comptable)', type: TypeChamp.select, requis: true, recherche: true, col: ColChamp.plein, options: comptes,
          aide: 'Choisi au plan comptable : l’écriture caisse / contrepartie est équilibrée et posée en brouillon.'),
      ChampDef(
          nom: 'patient',
          libelle: 'Patient (caution d’hospitalisation)',
          type: TypeChamp.select,
          recherche: true,
          col: ColChamp.plein,
          condition: (controle: 'categorie', quand: ['caution_hospitalisation']),
          options: [for (final p in trierPar(mg.collection('patients').actives, (p) => p['code'])) OptionChamp('${p['id']}', '${p['nom']} ${p['prenom']} — ${p['code'] ?? ''}')]),
      const ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.textarea, requis: true, lignes: 2, col: ColChamp.plein),
      const ChampDef(nom: 'piece', libelle: 'Pièce justificative (nom du fichier ou référence)', col: ColChamp.demi, indicatif: 'bordereau-banque.pdf'),
      if (numerises.isNotEmpty)
        ChampDef(nom: 'numerise', libelle: 'ou document comptable numérisé', type: TypeChamp.select, recherche: true, sansPreselection: true, col: ColChamp.demi, options: [
          for (final x in numerises) OptionChamp('${x['id']}', '${x['numeroPiece'] ?? x['id']} — ${x['libelle'] ?? x['nom'] ?? ''}')
        ]),
    ], {
      'categorie': categoriesOperationLibre.first.code,
      'compte': '',
    });
    // « Versement au coffre » : le compte du coffre réglé aux paramètres est PROPOSÉ (jamais imposé).
    form.addListener(() {
      if (form['categorie'] == 'versement_coffre' && '${form['compte'] ?? ''}'.isEmpty && coffre.isNotEmpty && comptes.any((o) => o.valeur == coffre)) form.poser('compte', coffre);
    });
    afficherModale<void>(ctx,
        titre: 'Nouvelle opération de caisse',
        sousTitre: 'Session ${SessionCaissePoste.ouverte(mg)?['numero'] ?? ''} — auteur : ${acteur(c).nom}',
        taille: TailleModale.lg,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          NoteSigh(
              plafond == null
                  ? 'Aucun plafond de décaissement n’est réglé pour vous (Paramètres de caisse) : une sortie n’est limitée que par les espèces du tiroir.'
                  : 'Votre plafond de décaissement : ${money(plafond)} par opération.',
              key: const Key('operations:plafond'),
              icone: LucideIcons.shieldCheck),
          const SizedBox(height: 12),
          FormulaireSigh(controleur: form),
        ]),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('operations:valider'),
                  libelle: 'Enregistrer l’opération',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) {
                      ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                      return;
                    }
                    final numerise = numerises.where((x) => '${x['id']}' == '${v['numerise'] ?? ''}').firstOrNull;
                    final r = SessionCaissePoste.operationLibre(mg,
                        role: c.role,
                        categorie: '${v['categorie']}',
                        montant: n(v['montant']),
                        motif: '${v['motif'] ?? ''}',
                        compteContrepartie: '${v['compte'] ?? ''}',
                        maintenant: mg.horloge(),
                        piece: '${v['piece'] ?? ''}'.trim().isNotEmpty ? '${v['piece']}' : (numerise == null ? '' : 'Document numérisé ${numerise['numeroPiece'] ?? numerise['id']}'),
                        patientId: '${v['categorie']}' == 'caution_hospitalisation' ? '${v['patient'] ?? ''}' : '');
                    if (!r.ok) {
                      ToastsSigh.afficher(ctx, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 10));
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Opération ${r.mouvement!['numero']} enregistrée : ${money(r.mouvement!['montant'])}.',
                        type: TypeToast.succes, detail: 'Écriture équilibrée posée en brouillon (caisse / ${r.mouvement!['compteContrepartie']}).');
                  }),
            ]);
  }

  /// L'inventaire arrête la caisse et confronte le THÉORIQUE (espèces encaissées sur la période) au COMPTÉ.
  void _inventaire(BuildContext ctx, Bornes b, List<Fiche> ops) {
    final c = ContexteEcran.of(ctx);
    // Le THÉORIQUE est ce que les VERSEMENTS ont déposé dans la CAISSE : le type dont le compte de trésorerie est celui de la caisse (réglage du type), jamais un code écrit ici.
    final types = c.magasin.collection(colTypesVersement).toutes;
    final theorique = repartitionParType(ops, c.magasin.collection(colVersements).toutes)
        .entries
        .where((e) => typeVersementDe(types, e.key)?.compte == compteCaisse)
        .fold<num>(0, (a, e) => a + e.value);
    final form = ControleurFormulaire(const [
      ChampDef(
          nom: 'compte',
          libelle: 'Espèces comptées en caisse (FCFA)',
          type: TypeChamp.nombre,
          requis: true),
      ChampDef(nom: 'agent', libelle: 'Agent de caisse', requis: true),
      ChampDef(
          nom: 'observation',
          libelle: 'Observation',
          type: TypeChamp.textarea,
          lignes: 2,
          col: ColChamp.plein),
    ], {
      'compte': '${theorique.round()}',
      'agent': acteur(c).nom
    });
    afficherModale<void>(ctx,
        titre: 'Inventaire de caisse — ${b.label.toLowerCase()}',
        taille: TailleModale.lg,
        corps: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              DescListeSigh([
                ('Périodicité', b.label),
                ('Période', '${dateFR(b.debut)} → ${dateFR(b.fin)}'),
                ('Opérations', nombre(ops.length)),
                (
                  'Encaissé toutes formes',
                  money(ops.fold<num>(0, (a, x) => a + n(x['montantPaye'])))
                ),
                ('Dont espèces (théorique)', money(theorique)),
              ]),
              const SizedBox(height: 12),
              FormulaireSigh(controleur: form),
              const SizedBox(height: 12),
              ListenableBuilder(
                  listenable: form,
                  builder: (_, __) {
                    final e = n(form['compte']) - theorique;
                    return e == 0
                        ? const NoteSigh(
                            'Caisse juste. L’espèce comptée correspond au théorique.',
                            ton: TonSigh.succes,
                            icone: LucideIcons.circleCheck)
                        : NoteSigh(
                            'Écart de ${money(e.abs())} — ${e > 0 ? 'excédent' : 'manquant'}. Un écart doit être expliqué avant clôture : il figurera sur l’état d’inventaire.',
                            ton: TonSigh.attention,
                            icone: LucideIcons.triangleAlert);
                  }),
            ]),
        pied: (fermer) => [
              BoutonSigh(
                  libelle: 'Annuler',
                  variante: VarianteBouton.secondaire,
                  onPressed: fermer),
              BoutonSigh(
                  libelle: 'Éditer l’inventaire',
                  icone: LucideIcons.printer,
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) return;
                    final compte = n(v['compte']);
                    final ecart = compte - theorique;
                    fermer();
                    afficherApercu(
                        ctx,
                        PieceA4(
                          titre:
                              'Inventaire de caisse — ${b.label.toLowerCase()}',
                          sousTitre: '${dateFR(b.debut)} au ${dateFR(b.fin)}',
                          reference: PieceA4.reference_(
                              c.aujourdhui, ImpressionPoste.prochainNumero()),
                          utilisateur: acteur(c).nom,
                          edite: c.aujourdhui,
                          cartouche: [
                            ('Périodicité', b.label),
                            ('Arrêté au', dateFR(b.fin)),
                            ('Opérations', nombre(ops.length)),
                            ('Agent de caisse', '${v['agent']}'),
                            ('Théorique espèces', money(theorique)),
                            ('Compté', money(compte)),
                          ],
                          blocs: [
                            BlocTableau(TableauEtat(colonnes: [
                              ColonneEtat(
                                  libelle: 'Rubrique', valeur: (r) => r['k']),
                              ColonneEtat(
                                  libelle: 'Montant',
                                  valeur: (r) => r['v'],
                                  droite: true),
                            ], lignes: [
                              {
                                'k': 'Encaissements de la période',
                                'v': m(ops.fold<num>(
                                    0, (a, x) => a + n(x['montantPaye'])))
                              },
                              {'k': 'Dont espèces', 'v': m(theorique)},
                              {'k': 'Espèces comptées', 'v': m(compte)},
                              {
                                'k': ecart == 0
                                    ? 'Écart'
                                    : (ecart > 0
                                        ? 'Excédent constaté'
                                        : 'Manquant constaté'),
                                'v': m(ecart.abs())
                              },
                            ])),
                            if ('${v['observation'] ?? ''}'.isNotEmpty)
                              BlocTexte('Observation : ${v['observation']}'),
                          ],
                          signatures: [
                            Signature('L’agent de caisse',
                                nom: '${v['agent']}'),
                            const Signature('La Direction',
                                qualite: PaiQualite.daf)
                          ],
                        ));
                  }),
            ]);
  }
}
