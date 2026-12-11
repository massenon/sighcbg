import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/dotations_poste.dart';
import '../../donnees/magasin.dart' show Fiche;
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'commun_dot.dart';

/// `m8-dotations-fonds` — « Fonds & donateurs » (Direction, 08/12/2026) : les DOTATIONS ENTRANTES. Le répertoire des donateurs et partenaires ; le portefeuille des enveloppes (financière :
/// montant, consommé, solde, périmètre, expiration ; en nature : lots donnés ; équipement : immobilisation reçue à titre gratuit). Actions : enregistrer un don entrant, valider (l'enveloppe
/// financière devient une modalité du versement « Dotation / Fonds social » en caisse), intégrer un don en stock, rapport d'utilisation au donateur, attestation de don, clôturer.
/// Aucune règle ici (`dot_regles.dart`).
class EcranFondsDonateurs extends StatelessWidget with EcranMaquette {
  const EcranFondsDonateurs({super.key});

  @override
  String get titre => 'Fonds & donateurs';

  @override
  String get description => 'Dotations reçues par la clinique : donateurs, enveloppes financières, dons en nature et équipements.';

  @override
  String get regle =>
      'Une enveloppe ne règle rien avant sa validation. Son solde décroît à chaque soin réglé par elle et ne devient jamais négatif ; au-delà du solde, hors périmètre ou après expiration, l’imputation est refusée. Un lot donné entre au stock à coût d’achat nul et ne se vend jamais.';

  static bool _peut(ContexteEcran c, String geste) => peutGeste(c.magasin, c.role, geste);

  void _nouveauDonateur(BuildContext ctx, ContexteEcran c) {
    final ctl = ControleurFormulaire([
      const ChampDef(nom: 'nom', libelle: 'Nom du donateur ou du partenaire', requis: true, col: ColChamp.plein),
      ChampDef(nom: 'categorie', libelle: 'Catégorie', type: TypeChamp.select, requis: true, options: optionsDot(dotCategoriesDonateur)),
      const ChampDef(nom: 'contact', libelle: 'Personne à contacter'),
      const ChampDef(nom: 'telephone', libelle: 'Téléphone', type: TypeChamp.tel),
    ], const {'categorie': 'ong'});
    afficherModale<void>(ctx,
        titre: 'Nouveau donateur',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('dot:donateur:enregistrer'),
                  libelle: 'Enregistrer',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final r = enregistrerDonateur(c.magasin,
                        nom: '${v['nom']}', categorie: '${v['categorie']}', contact: '${v['contact'] ?? ''}', telephone: '${v['telephone'] ?? ''}', role: c.role);
                    if (r.ok) fermer();
                    direResultatDot(ctx, r, succes: 'Donateur « ${v['nom']} » enregistré.', titreRefus: 'Donateur refusé');
                  }),
            ]);
  }

  void _nouveauDon(BuildContext ctx, ContexteEcran c) {
    final donateurs = actives(c, dotColDonateurs);
    if (donateurs.isEmpty) {
      ToastsSigh.afficher(ctx, 'Aucun donateur au répertoire.', type: TypeToast.attention, detail: 'Ajouter d’abord le donateur (« Nouveau donateur »).');
      return;
    }
    final ctl = ControleurFormulaire([
      ChampDef(nom: 'type', libelle: 'Nature du don', type: TypeChamp.select, requis: true, options: optionsDot(dotTypes)),
      ChampDef(nom: 'donateurId', libelle: 'Donateur', type: TypeChamp.select, requis: true, sansPreselection: true, options: [for (final x in donateurs) OptionChamp('${x['id']}', '${x['nom']} (${dotLibelle(dotCategoriesDonateur, x['categorie'])})')]),
      const ChampDef(nom: 'libelle', libelle: 'Objet de la convention ou du don', requis: true, col: ColChamp.plein),
      const ChampDef(nom: 'dateReception', libelle: 'Date de réception', type: TypeChamp.date, requis: true),
      const ChampDef(nom: 'dateExpiration', libelle: 'Date d’expiration (facultative)', type: TypeChamp.date),
      const ChampDef(nom: 'montant', libelle: 'Montant alloué (FCFA)', type: TypeChamp.nombre, condition: (controle: 'type', quand: [dotTypeFinanciere])),
      ChampDef(
          nom: 'perimetre',
          libelle: 'Périmètre autorisé (vide : tout service)',
          type: TypeChamp.multiselect,
          col: ColChamp.plein,
          options: optionsDot(dotSecteurs),
          aide: 'Les secteurs dont l’enveloppe peut régler les prestations (par exemple : Maternité).'),
      const ChampDef(nom: 'valeurEstimee', libelle: 'Valeur estimée (FCFA)', type: TypeChamp.nombre, condition: (controle: 'type', quand: [dotTypeNature, dotTypeEquipement])),
      const ChampDef(nom: 'designation', libelle: 'Équipement reçu (désignation)', condition: (controle: 'type', quand: [dotTypeEquipement])),
      const ChampDef(nom: 'numeroSerie', libelle: 'Numéro de série', condition: (controle: 'type', quand: [dotTypeEquipement])),
      const ChampDef(nom: 'service', libelle: 'Service d’affectation', condition: (controle: 'type', quand: [dotTypeEquipement])),
    ], {
      'type': dotTypeFinanciere,
      'dateReception': iso(c.aujourdhui)
    });
    afficherModale<void>(ctx,
        titre: 'Enregistrer un don entrant',
        sousTitre: 'Le don naît « en attente de validation » : il ne règle rien et n’entre pas au stock avant.',
        taille: TailleModale.lg,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('dot:don:enregistrer'),
                  libelle: 'Enregistrer le don',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final type = '${v['type']}';
                    final r = enregistrerDon(c.magasin,
                        type: type,
                        donateurId: '${v['donateurId']}',
                        libelle: '${v['libelle']}',
                        montant: n(v['montant']),
                        valeurEstimee: n(v['valeurEstimee']),
                        dateReception: '${v['dateReception']}',
                        dateExpiration: '${v['dateExpiration'] ?? ''}',
                        perimetre: [for (final x in (v['perimetre'] as List? ?? const [])) '$x'],
                        equipement: type == dotTypeEquipement ? {'designation': v['designation'], 'numeroSerie': v['numeroSerie'], 'service': v['service']} : null,
                        role: c.role,
                        maintenant: c.aujourdhui);
                    if (r.ok) fermer();
                    direResultatDot(ctx, r, succes: 'Don ${r.fiche?['numero'] ?? ''} enregistré, en attente de validation.', titreRefus: 'Don refusé');
                  }),
            ]);
  }

  void _integrer(BuildContext ctx, ContexteEcran c, Fiche env) {
    final produits = actives(c, 'produits');
    const nb = 3;
    final ctl = ControleurFormulaire([
      for (var i = 0; i < nb; i++) ...[
        ChampDef.section('Article ${i + 1}'),
        ChampDef(nom: 'p$i', libelle: 'Article', type: TypeChamp.select, recherche: true, sansPreselection: true, requis: i == 0, options: [for (final p in produits) OptionChamp('${p['id']}', '${p['designation']}')]),
        ChampDef(nom: 'q$i', libelle: 'Quantité', type: TypeChamp.nombre, col: ColChamp.tiers),
        ChampDef(nom: 'l$i', libelle: 'N° de lot', col: ColChamp.tiers),
        ChampDef(nom: 'd$i', libelle: 'Péremption', type: TypeChamp.date, col: ColChamp.tiers),
        ChampDef(nom: 'v$i', libelle: 'Valeur unitaire estimée (FCFA)', type: TypeChamp.nombre, aide: 'Mention pour le rapport du donateur ; le coût d’achat du lot reste nul.'),
      ],
    ], const {});
    afficherModale<void>(ctx,
        titre: 'Intégrer le don ${env['numero']} au stock de la pharmacie',
        sousTitre: 'Chaque ligne crée un lot « don » (coût d’achat nul, sortie FEFO, vente interdite). Valorisation réglée : ${valorisationDonsNature(c.magasin, c.aujourdhui) == dotValorisationZero ? 'à zéro' : 'à la valeur estimée'}.',
        taille: TailleModale.xl,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('dot:stock:integrer'),
                  libelle: 'Entrer au stock',
                  icone: LucideIcons.packagePlus,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final lignes = [
                      for (var i = 0; i < nb; i++)
                        if ('${v['p$i'] ?? ''}'.isNotEmpty)
                          {'produitId': v['p$i'], 'quantite': n(v['q$i']), 'numeroLot': '${v['l$i'] ?? ''}', 'datePeremption': '${v['d$i'] ?? ''}', if ('${v['v$i'] ?? ''}'.isNotEmpty) 'valeurUnitaireEstimee': n(v['v$i'])}
                    ];
                    final r = integrerDonEnStock(c.magasin, '${env['id']}', lignes: lignes, role: c.role, maintenant: c.aujourdhui);
                    if (r.ok) fermer();
                    direResultatDot(ctx, r, succes: 'Don ${env['numero']} entré au stock.', titreRefus: 'Entrée au stock refusée');
                  }),
            ]);
  }

  void _cloturer(BuildContext ctx, ContexteEcran c, Fiche env) {
    final ctl = ControleurFormulaire([const ChampDef(nom: 'motif', libelle: 'Motif de la clôture', type: TypeChamp.textarea, lignes: 2, requis: true, col: ColChamp.plein)], const {});
    afficherModale<void>(ctx,
        titre: 'Clôturer l’enveloppe ${env['numero']}',
        sousTitre: 'Plus rien ne s’y imputera ; sa modalité de caisse est retirée. Le sort comptable du reliquat attend la décision du comptable : rien n’est écrit.',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('dot:env:cloturer:ok'),
                  libelle: 'Clôturer',
                  icone: LucideIcons.lock,
                  variante: VarianteBouton.danger,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final r = cloturerEnveloppe(c.magasin, '${env['id']}', motif: '${v['motif']}', role: c.role, maintenant: c.aujourdhui);
                    if (r.ok) fermer();
                    direResultatDot(ctx, r, succes: 'Enveloppe ${env['numero']} clôturée.');
                  }),
            ]);
  }

  /// LE RAPPORT D'UTILISATION au donateur (recette, test 3) : chaque franc et chaque médicament justifié par un dossier, une date, un acte et un validateur.
  void _rapport(BuildContext ctx, ContexteEcran c, Fiche env) {
    final lignes = dotRapportDonateur(env,
        versements: actives(c, colVersements), mouvements: actives(c, 'mouvements'), factures: actives(c, 'factures'), pecs: actives(c, dotColPrisesEnCharge));
    final incompletes = lignes.where((l) => l['incomplete'] == true).length;
    afficherApercu(
        ctx,
        pieceM9(c,
            titre: 'Rapport d’utilisation de la dotation',
            sousTitre: '${env['numero']} — ${env['donateur']}',
            cartouche: [
              ('Donateur', '${env['donateur']}'),
              ('Objet', '${env['libelle'] ?? ''}'),
              ('Nature', dotLibelle(dotTypes, env['type'])),
              ('Périmètre', dotLibellePerimetre(env['perimetre'])),
              if (env['type'] == dotTypeFinanciere) ('Montant alloué', money(env['montant'])),
              if (env['type'] == dotTypeFinanciere) ('Consommé', money(dotConsomme(env, actives(c, colVersements)))),
              if (env['type'] == dotTypeFinanciere) ('Solde', money(dotSolde(env, actives(c, colVersements)))),
              if (incompletes > 0) ('Lignes à compléter', '$incompletes (dossier ou validateur absent)'),
            ],
            tableaux: [
              TableauEtat(colonnes: [
                ColonneEtat(libelle: 'Date', valeur: (r) => dateDe(r['date'])),
                ColonneEtat(libelle: 'Nature', valeur: (r) => r['nature']),
                ColonneEtat(libelle: 'Dossier', valeur: (r) => '${r['dossier'] ?? ''}'.isEmpty ? 'À compléter' : r['dossier']),
                ColonneEtat(libelle: 'Acte / produit', valeur: (r) => r['acte']),
                ColonneEtat(libelle: 'Quantité', valeur: (r) => r['quantite'] == null ? '—' : nombre(r['quantite']), droite: true),
                ColonneEtat(libelle: 'Montant', valeur: (r) => r['montant'] == null ? 'non calculable' : m(r['montant']), droite: true, somme: (r) => n(r['montant'])),
                ColonneEtat(libelle: 'Validateur', valeur: (r) => '${r['validateur'] ?? ''}'.isEmpty ? 'À compléter' : r['validateur']),
              ], lignes: lignes),
            ],
            signatures: const [Signature('La Direction', mention: 'Signature et cachet')]));
  }

  /// L'ATTESTATION DE DON (reçu remis au donateur). Sa valeur fiscale (reçu fiscal) n'est pas établie : question ouverte au comptable, dite sur la pièce.
  void _attestation(BuildContext ctx, ContexteEcran c, Fiche env) {
    afficherApercu(
        ctx,
        pieceM9(c,
            titre: 'Attestation de don',
            sousTitre: '${env['numero']}',
            cartouche: [
              ('Donateur', '${env['donateur']}'),
              ('Date de réception', dateDe(env['dateReception'])),
              ('Nature du don', dotLibelle(dotTypes, env['type'])),
              ('Objet', '${env['libelle'] ?? ''}'),
              if (env['type'] == dotTypeFinanciere) ('Montant', money(env['montant'])),
              if (env['type'] != dotTypeFinanciere) ('Valeur estimée', env['valeurEstimee'] == null ? 'non calculable' : money(env['valeurEstimee'])),
            ],
            blocs: [
              BlocTexte('La clinique atteste avoir reçu le don décrit ci-dessus et s’engage à l’affecter à l’objet convenu. Un rapport d’utilisation est tenu à la disposition du donateur.'),
              const BlocTexte('Valeur de reçu fiscal : non établie (question ouverte au comptable).', italique: true),
            ],
            signatures: const [Signature('La Direction', mention: 'Signature et cachet')]));
  }

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    if (!c.droit.editer || !_peut(c, gesteDotationGerer)) return const [];
    return [
      BoutonSigh(key: const Key('dot:donateur:nouveau'), libelle: 'Nouveau donateur', icone: LucideIcons.userPlus, variante: VarianteBouton.secondaire, onPressed: () => _nouveauDonateur(context, c)),
      BoutonSigh(key: const Key('dot:don:nouveau'), libelle: 'Enregistrer un don entrant', icone: LucideIcons.plus, onPressed: () => _nouveauDon(context, c)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
        listenable: ecoute(c, [dotColEnveloppes, dotColDonateurs, colVersements, 'lots', 'parametres', 'rbac']),
        builder: (context, _) {
          final jour = iso(c.aujourdhui);
          final versements = actives(c, colVersements);
          final envs = [
            for (final e in actives(c, dotColEnveloppes))
              {
                ...e,
                'etat': dotStatutEnveloppe(e, versements: versements, jour: jour),
                'consomme': e['type'] == dotTypeFinanciere ? dotConsomme(e, versements) : null,
                'solde': e['type'] == dotTypeFinanciere ? dotSolde(e, versements) : null,
                'perimetreLibelle': dotLibellePerimetre(e['perimetre']),
              }
          ];
          double som(Iterable<Fiche> l, String k) => l.fold(0.0, (a, r) => a + n(r[k]));
          final actifs = envs.where((e) => e['etat'] == dotEnvActive);
          final donateurs = actives(c, dotColDonateurs);
          final gerer = c.droit.editer && _peut(c, gesteDotationGerer);
          final stock = _peut(c, gesteDotationStock);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'Enveloppes actives', valeur: '${actifs.length}', indice: '${envs.length} au portefeuille', icone: LucideIcons.wallet, ton: TonSigh.info),
              KpiSigh(libelle: 'Solde disponible', valeur: money(som(actifs.where((e) => e['type'] == dotTypeFinanciere), 'solde')), indice: 'enveloppes financières actives', icone: LucideIcons.piggyBank, ton: TonSigh.succes),
              KpiSigh(libelle: 'Consommé', valeur: money(som(envs, 'consomme')), indice: 'soins réglés par les dotations', icone: LucideIcons.heartHandshake, ton: TonSigh.neutre),
              KpiSigh(
                  libelle: 'En attente de validation',
                  valeur: '${envs.where((e) => e['etat'] == dotEnvEnAttente).length}',
                  icone: LucideIcons.hourglass,
                  ton: envs.any((e) => e['etat'] == dotEnvEnAttente) ? TonSigh.attention : TonSigh.neutre),
            ]),
            const SizedBox(height: 8),
            Text(mentionComptesDot(c), key: const Key('dot:comptes-proposes'), style: const TextStyle(color: JetonsShell.slate500, fontSize: 11)),
            const SizedBox(height: 16),
            OngletsSigh(onglets: [
              OngletDef(
                  id: 'enveloppes',
                  libelle: 'Enveloppes & dons',
                  compte: envs.length,
                  construire: (_) => TableauSigh(
                        key: const Key('dot:tableau:enveloppes'),
                        titre: 'Portefeuille des enveloppes et conventions de don',
                        lignes: envs,
                        taillePage: 15,
                        nomExport: 'dotations-enveloppes',
                        proposerImport: false,
                        triInitial: 'dateReception',
                        sensInitial: 'desc',
                        messageVide: 'Aucun don enregistré.',
                        indiceVide: '« Enregistrer un don entrant » : le donateur, la nature, le montant ou les articles, le périmètre et l’expiration.',
                        filtres: [
                          FiltreTableau(nom: 'type', libelle: 'Type de dotation', options: optionsDot(dotTypes)),
                          FiltreTableau(nom: 'donateurId', libelle: 'Donateur', options: [for (final x in donateurs) OptionChamp('${x['id']}', '${x['nom']}')]),
                          FiltreTableau(nom: 'etat', libelle: 'Statut', options: optionsDot(dotStatutsEnveloppe)),
                          FiltreTableau(
                              nom: 'affectation',
                              libelle: 'Affectation clinique',
                              options: optionsDot(dotSecteurs),
                              correspond: (r, v) => dotFiltrerEnveloppes([r], affectation: v, jour: jour).isNotEmpty),
                        ],
                        colonnes: [
                          ColonneTableau(cle: 'numero', libelle: 'N°', texte: (r) => '${r['numero']}', rendu: (_, r) => monoTexte(r['numero'])),
                          ColonneTableau(cle: 'dateReception', libelle: 'Reçu le', sansCoupure: true, texte: (r) => dateDe(r['dateReception'])),
                          const ColonneTableau(cle: 'donateur', libelle: 'Donateur'),
                          ColonneTableau(cle: 'type', libelle: 'Nature', texte: (r) => dotLibelle(dotTypes, r['type'])),
                          const ColonneTableau(cle: 'perimetreLibelle', libelle: 'Périmètre'),
                          ColonneTableau(cle: 'montant', libelle: 'Alloué / valeur', droite: true, texte: (r) => r['type'] == dotTypeFinanciere ? m(r['montant']) : (r['valeurEstimee'] == null ? '—' : m(r['valeurEstimee']))),
                          ColonneTableau(cle: 'consomme', libelle: 'Consommé', droite: true, texte: (r) => r['consomme'] == null ? '—' : m(r['consomme'])),
                          ColonneTableau(cle: 'solde', libelle: 'Solde', droite: true, texte: (r) => r['solde'] == null ? '—' : m(r['solde']), rendu: (_, r) => r['solde'] == null ? tiret() : montantFort(n(r['solde']), couleur: JetonsShell.slate800)),
                          ColonneTableau(cle: 'dateExpiration', libelle: 'Expire le', sansCoupure: true, texte: (r) => '${r['dateExpiration'] ?? ''}'.isEmpty ? '—' : dateDe(r['dateExpiration'])),
                          ColonneTableau(cle: 'etat', libelle: 'Statut', texte: (r) => dotLibelle(dotStatutsEnveloppe, r['etat']), rendu: (_, r) => BadgeSigh(dotLibelle(dotStatutsEnveloppe, r['etat']), ton: tonEnveloppe('${r['etat']}'))),
                        ],
                        actionsLigne: (ctx, r) => [
                          if (gerer && r['etat'] == dotEnvEnAttente)
                            BoutonIcone(
                                key: Key('dot:env:valider:${r['id']}'),
                                icone: LucideIcons.badgeCheck,
                                libelle: 'Valider (rendre disponible)',
                                onPressed: () => direResultatDot(ctx, validerEnveloppe(c.magasin, '${r['id']}', role: c.role, maintenant: c.aujourdhui), succes: 'Enveloppe ${r['numero']} validée.')),
                          if (stock && r['type'] == dotTypeNature && r['validee'] == true && r['integreAuStock'] != true && r['etat'] != dotEnvCloturee)
                            BoutonIcone(key: Key('dot:env:stock:${r['id']}'), icone: LucideIcons.packagePlus, libelle: 'Intégrer le don en stock pharmacie', onPressed: () => _integrer(ctx, c, r)),
                          BoutonIcone(key: Key('dot:env:rapport:${r['id']}'), icone: LucideIcons.fileChartColumn, libelle: 'Rapport d’utilisation au donateur', onPressed: () => _rapport(ctx, c, r)),
                          BoutonIcone(key: Key('dot:env:attestation:${r['id']}'), icone: LucideIcons.fileBadge, libelle: 'Attestation de don', onPressed: () => _attestation(ctx, c, r)),
                          if (gerer && r['etat'] != dotEnvCloturee)
                            BoutonIcone(key: Key('dot:env:cloturer:${r['id']}'), icone: LucideIcons.lock, libelle: 'Clôturer l’enveloppe', onPressed: () => _cloturer(ctx, c, r)),
                        ],
                      )),
              OngletDef(
                  id: 'donateurs',
                  libelle: 'Donateurs & partenaires',
                  compte: donateurs.length,
                  construire: (_) => TableauSigh(
                        key: const Key('dot:tableau:donateurs'),
                        titre: 'Répertoire des donateurs et partenaires',
                        lignes: [
                          for (final x in donateurs)
                            {
                              ...x,
                              'categorieLibelle': dotLibelle(dotCategoriesDonateur, x['categorie']),
                              'dons': envs.where((e) => '${e['donateurId']}' == '${x['id']}').length,
                            }
                        ],
                        taillePage: 15,
                        nomExport: 'dotations-donateurs',
                        proposerImport: false,
                        messageVide: 'Aucun donateur au répertoire.',
                        filtres: [FiltreTableau(nom: 'categorie', libelle: 'Catégorie', options: optionsDot(dotCategoriesDonateur))],
                        colonnes: const [
                          ColonneTableau(cle: 'nom', libelle: 'Donateur'),
                          ColonneTableau(cle: 'categorieLibelle', libelle: 'Catégorie'),
                          ColonneTableau(cle: 'contact', libelle: 'Contact'),
                          ColonneTableau(cle: 'telephone', libelle: 'Téléphone'),
                          ColonneTableau(cle: 'dons', libelle: 'Dons', droite: true),
                        ],
                      )),
            ]),
          ]);
        });
  }
}
