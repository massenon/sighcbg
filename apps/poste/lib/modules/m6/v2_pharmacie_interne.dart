import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m5/dem_commun.dart' show praticiensPrescripteurs;
import 'flux_commun.dart' show appliquerAlertes, produitsParId;
import 'v2_commun.dart';
import 'v4_filtres.dart' show filtrePeriodeV4;

/// PHARMACIE INTERNE — LES DOTATIONS (Direction, 06/12/2026) : ce qu'un service demande à la pharmacie pour ses soins ou pour un patient hospitalisé. La demande est
/// « en attente » ; SERVIE, elle sort du stock de détail dans l'ordre FEFO, son bon de livraison interne s'imprime, et la dispensation qu'elle écrit porte le séjour :
/// c'est par elle que la facture du séjour reprend les articles (imputation au dossier d'hospitalisation, `PrestationsSejourPoste`). Elle devient « facturée » quand
/// cette facture la marque. Rien n'est facturé ici, aucun prix n'est saisi : la valeur est au prix d'achat (RG-02).
///
/// Collections : `dotations` (les demandes, créée à l'usage) et `dispensations` (les bons servis). Le circuit des ordonnances réglées (tableau du dessus) ne change pas.
class SectionDotations extends StatelessWidget {
  const SectionDotations({super.key});

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection('dotations');
    return ListenableBuilder(
        listenable: Listenable.merge([col, m.collection('dispensations'), m.collection('admissions')]),
        builder: (context, _) {
          final disp = m.collection('dispensations').toutes;
          final lignes = [
            for (final d in col.actives)
              <String, Object?>{
                ...d,
                '_statut': stkStatutDotation(d, disp),
                '_articles': [for (final l in (d['lignes'] as List? ?? const [])) if (l is Map) '${l['produit']} × ${nombre(l['quantite'])}'].join(', '),
                '_dci': [for (final l in (d['lignes'] as List? ?? const [])) if (l is Map) '${l['dci'] ?? ''}'].join(' '),
                '_sejour': '${d['admissionReference'] ?? ''}',
              }
          ];
          int n(String s) => lignes.where((d) => d['_statut'] == s).length;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SyntheseKpisSigh(kpis: [
              KpiSigh(libelle: 'Dotations en attente', valeur: nombre(n('en_attente')), icone: LucideIcons.hourglass, ton: n('en_attente') > 0 ? TonSigh.attention : TonSigh.succes),
              KpiSigh(libelle: 'Dotations servies ou imputées au séjour', valeur: nombre(n('servi') + n('impute')), icone: LucideIcons.packageCheck, ton: TonSigh.info),
              KpiSigh(libelle: 'Dotations facturées', valeur: nombre(n('facture')), icone: LucideIcons.receipt, ton: TonSigh.succes),
            ]),
            const SizedBox(height: 16),
            TableauSigh(
              titre: 'Dotations des services et des patients hospitalisés',
              lignes: lignes,
              taillePage: 10,
              triInitial: 'date',
              sensInitial: 'desc',
              nomExport: 'dotations-internes',
              libelleRecherche: 'Produit, DCI, patient, bon…',
              rechercheExtra: (d) => '${d['_dci']}',
              messageVide: 'Aucune dotation enregistrée.',
              indiceVide: 'Une dotation sert un service ou un patient hospitalisé : elle sort du stock de la pharmacie et s’impute au séjour.',
              proposerImport: false,
              filtres: [
                FiltreTableau(nom: 'service', libelle: 'Service demandeur', options: optionsServices(existants: [for (final l in lignes) l['service']])),
                FiltreTableau(nom: '_sejour', libelle: 'Séjour', options: optionsDistinctes(lignes, '_sejour')),
                FiltreTableau(nom: 'prescripteur', libelle: 'Prescripteur', options: optionsDistinctes(lignes, 'prescripteur')),
                FiltreTableau(nom: '_statut', libelle: 'Statut', options: [for (final s in stkStatutsDotation) OptionChamp(s.$1, s.$2)]),
                // 08/12/2026 : période de la dotation.
                filtrePeriodeV4(c),
              ],
              actions: [
                if (c.droit.editer)
                  BoutonSigh(libelle: 'Nouvelle dotation', icone: LucideIcons.plus, taille: TailleBouton.sm, onPressed: () => nouvelle(context, c)),
              ],
              colonnes: [
                ColonneTableau(cle: 'date', libelle: 'Demandée le', texte: (d) => dateV2(d['date'])),
                const ColonneTableau(cle: 'service', libelle: 'Service demandeur'),
                ColonneTableau(cle: '_sejour', libelle: 'Séjour', texte: (d) => '${d['_sejour']}'.isEmpty ? 'Dotation de service' : '${d['_sejour']} — ${d['patient'] ?? ''}'),
                const ColonneTableau(cle: 'prescripteur', libelle: 'Prescripteur'),
                const ColonneTableau(cle: '_articles', libelle: 'Articles', triable: false),
                ColonneTableau(cle: 'bonLivraison', libelle: 'Bon de livraison', texte: (d) => '${d['bonLivraison'] ?? ''}'),
                ColonneTableau(
                    cle: '_statut',
                    libelle: 'Statut',
                    texte: (d) => stkLibelleStatutDotation(d['_statut']),
                    rendu: (_, d) => BadgeSigh(stkLibelleStatutDotation(d['_statut']), ton: tonEtatV2('${d['_statut']}'))),
              ],
              actionsLigne: (ctx, d) => [
                if (d['_statut'] == 'en_attente' && c.droit.editer)
                  BoutonSigh(libelle: 'Servir', icone: LucideIcons.packageCheck, taille: TailleBouton.sm, onPressed: () => servir(context, c, d)),
                if (d['_statut'] == 'servi' || d['_statut'] == 'impute' || d['_statut'] == 'facture')
                  BoutonIcone(icone: LucideIcons.printer, libelle: 'Bon de livraison interne', onPressed: () => _imprimerBon(context, c, d)),
                if (d['_statut'] == 'en_attente' && c.droit.annuler)
                  BoutonIcone(icone: LucideIcons.ban, libelle: 'Annuler la demande', onPressed: () => _annuler(context, c, d)),
              ],
            ),
          ]);
        });
  }

  /// « Nouvelle dotation » : aussi « Nouvelle demande » de l'écran « Demandes des services » (lot 2 des écrans, 08/12/2026 : même registre, même fenêtre). [lignesInitiales] :
  /// le réassort d'un kit d'urgence ; [service] : le service proposé.
  static void nouvelle(BuildContext ecran, ContexteEcran c, {List<Fiche> lignesInitiales = const [], String? service, void Function(Fiche dotation)? apres}) {
    final m = c.magasin;
    final produits = m.collection('produits').actives;
    final sejours = [for (final a in m.collection('admissions').actives) if (a['statut'] == 'en_cours') a];
    final services = optionsServices();
    final entete = ControleurFormulaire([
      services.isEmpty
          ? const ChampDef(nom: 'service', libelle: 'Service demandeur', requis: true)
          : ChampDef(nom: 'service', libelle: 'Service demandeur', type: TypeChamp.select, requis: true, sansPreselection: true, options: optionsServices()),
      ChampDef(
          nom: 'admissionId',
          libelle: 'Séjour (patient hospitalisé)',
          type: TypeChamp.select,
          recherche: true,
          indicatif: 'Aucun : dotation du service',
          aide: 'Le séjour reçoit les articles servis : la facture du séjour les reprend. Sans séjour, la dotation reste celle du service.',
          options: [for (final a in sejours) OptionChamp('${a['id']}', '${a['reference'] ?? a['id']} — ${a['patient'] ?? ''}${'${a['lit'] ?? ''}'.isEmpty ? '' : ' (${a['lit']})'}')]),
      // LE PRESCRIPTEUR EST UN AGENT DU PERSONNEL (RH) : la liste partagée des praticiens qui prescrivent (`praticiensPrescripteurs`), jamais une saisie libre.
      ChampDef(nom: 'prescripteur', libelle: 'Prescripteur', type: TypeChamp.select, recherche: true, sansPreselection: true, indicatif: 'Choisir le prescripteur…', options: [
        for (final p in praticiensPrescripteurs(m)) OptionChamp(p.nom, p.poste.isEmpty ? p.nom : '${p.nom} — ${p.poste}')
      ]),
      // Lot 2 des écrans (08/12/2026) : le degré d'urgence de la demande (liste réglée, proposition à valider par le pharmacien).
      ChampDef(nom: 'urgence', libelle: 'Urgence', type: TypeChamp.select, options: [for (final e in ListesReference.entrees(cleDemUrgences)) OptionChamp(e.code, e.libelle)]),
      const ChampDef(nom: 'observation', libelle: 'Observation', col: ColChamp.plein),
    ]);
    if (service != null && service.trim().isNotEmpty) entete.poser('service', service.trim());
    final editeur = EditeurLignesStock(ecran, produits, initiales: lignesInitiales);
    afficherModale<void>(ecran,
        titre: 'Nouvelle dotation interne',
        sousTitre: 'La demande est « en attente » : rien ne sort du stock tant qu’elle n’est pas servie.',
        taille: TailleModale.xl,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FormulaireSigh(controleur: entete),
          const SizedBox(height: 16),
          CorpsEditeurLignes(editeur: editeur, titre: 'Articles demandés', produits: produits),
        ]),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Enregistrer la demande',
                  icone: LucideIcons.save,
                  onPressed: () {
                    final v = entete.valider();
                    if (v == null) {
                      ToastsSigh.afficher(ecran, 'L’en-tête de la dotation comporte des erreurs.', type: TypeToast.erreur);
                      return;
                    }
                    final sejour = sejours.where((a) => '${a['id']}' == '${v['admissionId'] ?? ''}').firstOrNull;
                    final fiche = <String, Object?>{
                      'date': c.aujourdhui.toIso8601String(),
                      'service': '${v['service'] ?? ''}'.trim(),
                      'prescripteur': '${v['prescripteur'] ?? ''}'.trim(),
                      'observation': '${v['observation'] ?? ''}'.trim(),
                      if ('${v['urgence'] ?? ''}'.isNotEmpty) 'urgence': v['urgence'],
                      if (sejour != null) ...{
                        'admissionId': sejour['id'],
                        'admissionReference': sejour['reference'] ?? sejour['id'],
                        'patientId': sejour['patientId'],
                        'patient': sejour['patient'],
                        'patientCode': sejour['patientCode'],
                      },
                      'lignes': editeur.lignes,
                      'statutDotation': 'en_attente',
                      'demandePar': acteur(c).nom,
                      'statut': 'actif',
                    };
                    try {
                      stkControlerDotation(fiche, produits: produits, admissions: m.collection('admissions').actives);
                    } on StkRefus catch (e) {
                      direRefus(ecran, e);
                      return;
                    }
                    final ins = m.collection('dotations').inserer(fiche, prefixe: 'DOT');
                    apres?.call(ins.fiche);
                    fermer();
                    ToastsSigh.afficher(ecran, 'Dotation enregistrée — en attente d’être servie.',
                        type: TypeToast.succes, detail: '${fiche['service']}${sejour == null ? '' : ' · séjour ${fiche['admissionReference']}'}', annuler: ins.annuler, messageAnnulation: 'Demande retirée (archivée).');
                  }),
            ]).whenComplete(() {
      entete.dispose();
      editeur.liberer();
    });
  }

  /// « Servir » : aussi « Délivrer » de l'écran « Demandes des services » (lot 2 des écrans, 08/12/2026 : le même geste, la même règle `stkServirDotation`).
  static Future<void> servir(BuildContext ecran, ContexteEcran c, Fiche ligne) async {
    final m = c.magasin;
    final dotation = m.collection('dotations').parId(ligne['id']);
    if (dotation == null) return;
    final ok = await confirmerSigh(ecran,
        titre: 'Servir la dotation ?',
        message: 'Les articles sortent du stock de la pharmacie, lot par lot dans l’ordre des péremptions (FEFO). '
            '${dotation['admissionId'] == null ? 'Dotation du service « ${dotation['service']} ».' : 'Ils sont imputés au séjour ${dotation['admissionReference']} (${dotation['patient']}) : la facture du séjour les reprendra.'}',
        libelleOk: 'Servir');
    if (!ok || !ecran.mounted) return;
    final StkDotationServie r;
    try {
      // Relue AU MOMENT du geste : un autre poste a pu servir la demande ou vider le rayon pendant la confirmation.
      r = stkServirDotation(
          dotation: m.collection('dotations').parId(ligne['id']) ?? dotation,
          produits: m.collection('produits').actives,
          lots: m.collection('lots').actives,
          mouvementsExistants: m.collection('mouvements').toutes,
          dispensationsExistantes: m.collection('dispensations').toutes,
          instant: c.aujourdhui.toIso8601String(),
          utilisateur: acteur(c).nom);
    } on StkRefus catch (e) {
      direRefus(ecran, e);
      return;
    }
    final annulerProduits = ecrireCorrectifs(m.collection('produits'), r.produits);
    final annulerLots = ecrireCorrectifs(m.collection('lots'), r.lots);
    final annulerMouvements = ecrireMouvements(m, r.mouvements);
    final ins = m.collection('dispensations').inserer(r.dispensation, prefixe: 'DSP');
    final annulerDotation = m.collection('dotations').mettreAJour(dotation['id'], {...r.dotationPatch, 'dispensationId': ins.fiche['id']});
    // LA TÂCHE DE RÉAPPROVISIONNEMENT (06/12/2026) : une dotation qui fait passer un article sous son seuil l'ouvre, comme la délivrance sur ordonnance (`alerterStock`, une seule par article).
    appliquerAlertes(m, alerterStock({for (final x in r.produits) x.id}, produitsParId(m), m.collection('taches').actives, r.reference, c.aujourdhui.toIso8601String()));
    m.journaliser('Dotation servie', 'M6', 'dotations', r.reference, {'statutDotation': 'en_attente'}, {'statutDotation': 'servi', 'bonLivraison': r.reference, 'lignes': r.mouvements.length});
    ToastsSigh.afficher(ecran, 'Dotation servie — bon de livraison interne ${r.reference}.',
        type: TypeToast.succes,
        detail: '${nombre(r.mouvements.length)} sortie(s) de stock${dotation['admissionId'] == null ? '' : ' · imputée au séjour ${dotation['admissionReference']}'}',
        messageAnnulation: 'Dotation remise en attente — le stock est restitué.',
        annuler: () {
          annulerProduits();
          annulerLots();
          annulerMouvements();
          ins.annuler();
          annulerDotation();
        });
  }

  static Future<void> _annuler(BuildContext ecran, ContexteEcran c, Fiche ligne) async {
    final ok = await confirmerSigh(ecran,
        titre: 'Annuler cette demande de dotation ?', message: 'La demande n’a rien sorti du stock : elle est marquée « annulée » et reste lisible.', libelleOk: 'Annuler la demande', dangereux: true);
    if (!ok || !ecran.mounted) return;
    final undo = c.magasin.collection('dotations').mettreAJour(ligne['id'], {'statutDotation': 'annule', 'annulePar': acteur(c).nom, 'annuleLe': c.aujourdhui.toIso8601String()});
    ToastsSigh.afficher(ecran, 'Demande de dotation annulée.', type: TypeToast.succes, annuler: undo);
  }

  /// LE BON DE LIVRAISON INTERNE : ce que la pharmacie a remis, lot par lot, valorisé au prix d'achat ; signé par celui qui remet et celui qui reçoit.
  static void _imprimerBon(BuildContext ecran, ContexteEcran c, Fiche ligne) {
    final d = c.magasin.collection('dispensations').parId(ligne['dispensationId']);
    if (d == null) {
      ToastsSigh.afficher(ecran, 'BON_INTROUVABLE : le bon de livraison de cette dotation n’est plus au registre.', type: TypeToast.erreur, detail: 'Le restaurer depuis les dispensations archivées.');
      return;
    }
    afficherApercu(ecran, pieceBonLivraisonInterne(c, d));
  }
}

PieceA4 pieceBonLivraisonInterne(ContexteEcran c, Fiche d) {
  final lg = [for (final l in (d['lignes'] as List? ?? const [])) if (l is Map) l.cast<String, Object?>()];
  return PieceA4(
    titre: 'Bon de livraison interne',
    sousTitre: '${d['reference'] ?? d['numero'] ?? ''}',
    reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
    utilisateur: acteur(c).nom,
    edite: c.aujourdhui,
    cartouche: [
      ('N° du bon', '${d['reference'] ?? d['numero'] ?? ''}'),
      ('Date', dateV2(d['date'])),
      ('Origine', 'Pharmacie (stock de détail)'),
      ('Service demandeur', '${d['service'] ?? ''}'),
      ('Séjour', '${d['admissionReference'] ?? 'Dotation de service'}'),
      ('Patient', d['patient'] == null ? '—' : '${d['patient']} — ${d['patientCode'] ?? ''}'),
      ('Prescripteur', '${d['prescripteur'] ?? ''}'.isEmpty ? '—' : '${d['prescripteur']}'),
      ('Servi par', '${d['dispensateur'] ?? ''}'),
    ],
    tableaux: [
      TableauEtat(libelleTotal: 'TOTAL DU BON (prix d’achat)', colonnes: [
        ColonneEtat(libelle: 'Code', valeur: (x) => x['code'] ?? ''),
        ColonneEtat(libelle: 'Article', valeur: (x) => x['produit']),
        ColonneEtat(libelle: 'Lot', valeur: (x) => x['lot'] ?? ''),
        ColonneEtat(libelle: 'Péremption', valeur: (x) => dateV2(x['peremption'])),
        ColonneEtat(libelle: 'Quantité', valeur: (x) => '${nombre(x['quantite'])} ${x['unite'] ?? ''}', droite: true, somme: (x) => nombreOuZero(x['quantite'])),
        ColonneEtat(libelle: 'Prix d’achat', valeur: (x) => montantV2(x['prixUnitaire']), droite: true),
        ColonneEtat(libelle: 'Montant', valeur: (x) => montantV2(x['montant']), droite: true, somme: (x) => nombreOuZero(x['montant'])),
      ], lignes: lg),
    ],
    signatures: [
      Signature('Le Dispensateur', nom: d['dispensateur'] == null ? null : '${d['dispensateur']}', mention: 'Remis'),
      const Signature('Le Service demandeur', mention: 'Reçu'),
    ],
  );
}
