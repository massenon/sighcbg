import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/service_parametres.dart' show serviceParametres;
import '../../donnees/magasin.dart';
import '../../donnees/visa_service_poste.dart' show visaRefusViserPoste;
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../m2/cr_commun.dart' show dateHeureDe;
import '../m2/cs_modale.dart' show modaleFormulaire;
import '../m7/retours_fournisseurs.dart' show colRetoursFournisseurs, preparerRetourFournisseur, preparerRetoursRappel;
import '../pil/filtres_tableau_bord.dart';
import '../pil/liste_filtree.dart';
import 'v2_commun.dart' show EditeurLignesStock, CorpsEditeurLignes;
import 'v2_pharmacie_interne.dart' show SectionDotations;

/// LOGISTIQUE › PHARMACIE & STOCKS : « Demandes des services », « Kits d'urgence », « Rappels de lots » (lot 2 des écrans, Direction, 08/12/2026 ; RD-L2-02 à 04).
/// Règles : `logistique_lot3.dart` du domaine. Les demandes des services SONT les dotations de la pharmacie interne (aucun second registre) ; un kit se réassortit par
/// une demande ; un rappel bloque les lots par la règle de quarantaine existante et prépare le retour au fournisseur.

const String colKitsUrgence = 'kitsUrgence';
const String colRappelsLots = 'rappelsLots';

String _refus(RefusHosMat r) => '${r.code} : ${r.motif} ${r.geste}';
String _date(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  return d == null ? '—' : dateFR(d);
}

List<Fiche> _lignesDe(Object? v) => [for (final l in (v is List ? v : const [])) if (l is Map) l.cast<String, Object?>()];
String _articles(Object? v) => [for (final l in _lignesDe(v)) '${l['produit']} × ${nombre(l['quantite'] ?? 0)}'].join(', ');

// =============================================================================================================================================
// 1. DEMANDES DES SERVICES (les dotations)
// =============================================================================================================================================

class EcranDemandesServices extends StatelessWidget with EcranMaquette {
  const EcranDemandesServices({super.key});
  @override
  String get titre => 'Demandes des services';
  @override
  String get description => 'Ce que les services demandent à la pharmacie : visa du chef de service, délivrance (sortie FEFO), réception par le service.';
  @override
  String get regle =>
      'Une demande des services est une dotation de la pharmacie interne : le même registre, la même règle de délivrance (FEFO, stock jamais négatif). Quand le visa du chef de service est actif, la délivrance l’attend.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [if (c.droit.editer) BoutonSigh(key: const Key('dem:nouveau'), libelle: 'Nouvelle demande', icone: LucideIcons.plus, onPressed: () => SectionDotations.nouvelle(context, c))];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => SectionDotations.nouvelle(context, c) : null;
  }

  /// K7 (Direction, 09/12/2026) : le visa d'une demande est requis seulement quand un chef est NOMMÉ pour son service à la date (`demVisaRequis`) ; sans chef, la pharmacie
  /// délivre directement.
  static bool visaRequis(ContexteEcran c, Fiche d) => demVisaRequis(d,
      date: parametreDateIso(c.aujourdhui),
      services: c.magasin.collection('secteurs').toutes,
      personnel: c.magasin.collection('personnel').toutes,
      postes: c.magasin.collection('postes').toutes);

  static List<Fiche> lignes(ContexteEcran c) {
    final m = c.magasin;
    final disp = m.collection('dispensations').toutes;
    return [
      for (final d in m.collection('dotations').actives)
        {
          ...d,
          'etat': demEtat(d, disp, visaActif: visaRequis(c, d)),
          '_visaRequis': visaRequis(c, d),
          'urgence': '${d['urgence'] ?? ''}'.isEmpty ? 'normale' : d['urgence'],
          '_articles': _articles(d['lignes']),
          // La date de DÉLIVRANCE (celle de la dispensation qui a servi la demande), lue pour l'indicateur « Délivrées ce mois » (11/12/2026).
          'delivreeLe': '${d['dispensationId'] ?? ''}'.isEmpty ? null : disp.where((x) => '${x['id']}' == '${d['dispensationId']}').firstOrNull?['date'],
        }
    ];
  }

  void _viser(BuildContext ctx, ContexteEcran c, Fiche r) {
    final m = c.magasin;
    final d = m.collection('dotations').parId(r['id'])!;
    final refus = demRefusViser(d, '${r['etat']}');
    if (refus != null) return direRefus(ctx, refus.code, refus.motif, refus.geste);
    // Le chef du service se lit à l'organigramme (règle du visa, `visa_service.dart`) : un autre agent, même détenteur du geste, est refusé en le nommant.
    final rv = visaRefusViserPoste(m, d, role: c.role, agent: acteur(c).nom, gestes: droitsGestesEcran(c), date: c.aujourdhui);
    if (rv != null) return direRefus(ctx, rv.code, rv.motif, rv.geste);
    final annuler = m.collection('dotations').mettreAJour(r['id'], {'viseLe': c.aujourdhui.toIso8601String(), 'visePar': acteur(c).nom});
    notifierSansNom(c,
        type: 'demande_service_a_delivrer',
        poste: 'geste:$gesteAlertesStock',
        singulier: 'demande des services à délivrer',
        pluriel: 'demandes des services à délivrer',
        reference: '${r['id']}',
        ecran: 'm6-demandes-services',
        fiche: d);
    ToastsSigh.afficher(ctx, 'Demande visée.', type: TypeToast.succes, annuler: annuler);
  }

  void _delivrer(BuildContext ctx, ContexteEcran c, Fiche r) {
    final refus = demRefusDelivrer('${r['etat']}');
    if (refus != null) return direRefus(ctx, refus.code, refus.motif, refus.geste);
    SectionDotations.servir(ctx, c, r);
  }

  void _receptionner(BuildContext ctx, ContexteEcran c, Fiche r) {
    final refus = demRefusReceptionner('${r['etat']}');
    if (refus != null) return direRefus(ctx, refus.code, refus.motif, refus.geste);
    final annuler = c.magasin.collection('dotations').mettreAJour(r['id'], {'recuLe': c.aujourdhui.toIso8601String(), 'recuPar': acteur(c).nom});
    ToastsSigh.afficher(ctx, 'Réception enregistrée.', type: TypeToast.succes, annuler: annuler);
  }

  static List<(String, Object?)> _detail(Fiche r) => [
        ('Demandée le', dateHeureDe(r['date'])),
        ('Service', r['service']),
        ('Urgence', ListesReference.libelleDe(cleDemUrgences, r['urgence'])),
        ('Séjour', r['admissionReference']),
        ('Articles', r['_articles']),
        ('Statut', demLibelleStatut('${r['etat']}')),
        ('Visée le', '${r['viseLe'] ?? ''}'.isEmpty ? null : dateHeureDe(r['viseLe'])),
        ('Visée par', r['visePar']),
        ('Bon de livraison', r['bonLivraison']),
        ('Réceptionnée le', '${r['recuLe'] ?? ''}'.isEmpty ? null : dateHeureDe(r['recuLe'])),
        ('Observation', r['observation']),
      ];

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection('dotations');
    final viser = gestePeutEcran(c, gesteViserService);
    return ListeFiltreeSigh(
      nom: 'demandes-services',
      collectionArchivage: col,
      titre: 'Demandes des services',
      ecoute: Listenable.merge([col, m.collection('dispensations'), m.collection(parCollectionParametres), m.collection('secteurs'), m.collection('postes')]),
      lignes: lignes,
      champDate: 'date',
      axes: (c) => [
        tbChoix('service', 'Service', 'Tous les services', tbDistincts(col.actives, 'service')),
        tbChoix('etat', 'Statut', 'Tous les statuts', [for (final s in demStatuts) s.code], etiquette: demLibelleStatut),
        tbChoix('urgence', 'Urgence', 'Toutes', [for (final e in ListesReference.entrees(cleDemUrgences)) e.code], etiquette: (x) => ListesReference.libelleDe(cleDemUrgences, x)),
      ],
      champsAxes: const ['service', 'etat', 'urgence'],
      resume: (r) => '${r['service']} — ${r['_articles']} — ${demLibelleStatut('${r['etat']}')}',
      kpis: (rows) {
        // K7 : sans aucun chef nommé pour les services des demandes, rien n'est « à viser » : la carte dit « — » (non calculable), jamais 0.
        final visa = rows.any((r) => r['_visaRequis'] == true);
        return [
        KpiSigh(
            libelle: 'À viser',
            valeur: visa ? nombre(rows.where((r) => r['etat'] == demAViser).length) : '—',
            icone: LucideIcons.badgeCheck,
            ton: TonSigh.attention,
            indice: visa ? 'visa du chef de service' : 'aucun chef de service nommé : délivrance directe'),
        KpiSigh(libelle: 'À délivrer', valeur: nombre(rows.where((r) => r['etat'] == demADelivrer).length), icone: LucideIcons.packageOpen, ton: TonSigh.info),
        // Indicateurs du 11/12/2026 (`kpi_ecrans.dart` du domaine) : ils suivent les filtres ; « — » sans demande.
        KpiSigh(
            libelle: 'Délivrées ce mois',
            valeur: kpiTexteNombre(kpiNombre(rows, champDate: 'delivreeLe', periode: kpiMois(c.aujourdhui), champ: 'etat', valeurs: const [demServie, demRecue])),
            icone: LucideIcons.packageCheck,
            ton: TonSigh.succes),
        KpiSigh(
            libelle: 'À réceptionner par le service',
            valeur: kpiTexteNombre(kpiNombre(rows, champ: 'etat', valeurs: const [demServie])),
            icone: LucideIcons.hourglass,
            ton: TonSigh.attention,
            indice: 'délivrées, réception non enregistrée'),
      ];
      },
      avant: (ctx, _) => const MentionAValider(
          'Degrés d’urgence : adopté par la Direction, à contresigner par le pharmacien. Visa du chef de service : requis pour les demandes d’un service dont le chef est nommé (« Organisation & organigramme ») ; sans chef nommé, la pharmacie délivre directement.'),
      messageVide: 'Aucune demande des services.',
      triInitial: 'date',
      colonnes: [
        ColonneTableau(cle: 'date', libelle: 'Date', texte: (r) => dateHeureDe(r['date'])),
        const ColonneTableau(cle: 'service', libelle: 'Service'),
        ColonneTableau(cle: 'urgence', libelle: 'Urgence', texte: (r) => ListesReference.libelleDe(cleDemUrgences, r['urgence'])),
        const ColonneTableau(cle: '_articles', libelle: 'Articles', triable: false),
        ColonneTableau(
            cle: 'etat',
            libelle: 'Statut',
            texte: (r) => demLibelleStatut('${r['etat']}'),
            rendu: (_, r) => BadgeSigh(demLibelleStatut('${r['etat']}'),
                ton: switch ('${r['etat']}') { demRecue => TonSigh.succes, demServie => TonSigh.info, demAnnulee => TonSigh.neutre, _ => TonSigh.attention })),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(
            key: Key('dem:voir:${r['id']}'),
            icone: LucideIcons.eye,
            libelle: 'Voir',
            onPressed: () => afficherTiroir<void>(ctx, titre: 'Demande ${r['service']}', corps: DescListeSigh(_detail(r)))),
        if (viser && r['_visaRequis'] == true && '${r['viseLe'] ?? ''}'.isEmpty && r['etat'] == demAViser)
          BoutonIcone(key: Key('dem:viser:${r['id']}'), icone: LucideIcons.badgeCheck, libelle: 'Viser (chef de service)', onPressed: () => _viser(ctx, c, r)),
        if (pharmacieEcrit(c, 'm6-pharmacie-interne') && r['etat'] == demADelivrer)
          BoutonIcone(key: Key('dem:delivrer:${r['id']}'), icone: LucideIcons.packageCheck, libelle: 'Délivrer', onPressed: () => _delivrer(ctx, c, r)),
        if (c.droit.editer && r['etat'] == demServie)
          BoutonIcone(key: Key('dem:receptionner:${r['id']}'), icone: LucideIcons.inbox, libelle: 'Réceptionner', onPressed: () => _receptionner(ctx, c, r)),
        if (peutImprimerTableau(c))
          BoutonIcone(
              key: Key('dem:imprimer:${r['id']}'),
              icone: LucideIcons.printer,
              libelle: 'Imprimer la demande',
              onPressed: () => imprimerFicheSigh(ctx,
                  titre: 'Demande des services à la pharmacie',
                  sousTitre: '${r['service']}',
                  rubriques: _detail(r),
                  suite: [for (final l in _lignesDe(r['lignes'])) '${l['produit']} — ${nombre(l['quantite'] ?? 0)} ${l['unite'] ?? ''}'],
                  qualite: 'Demandé par',
                  signataire: '${r['demandePar'] ?? ''}')),
        ...boutonArchiverSigh(ctx, c, col, r, cle: 'dem'),
      ],
    );
  }
}

/// La PHARMACIE délivre : qui écrit à la pharmacie interne (le rôle qui sert les dotations) ; un service de soins qui écrit sa demande ne la délivre pas.
bool pharmacieEcrit(ContexteEcran c, String ecranPharmacie) {
  final nav = c.donnees;
  return nav != null && nav.matrice.peutEditer(c.role, ecranPharmacie);
}

// =============================================================================================================================================
// 2. KITS D'URGENCE
// =============================================================================================================================================

class EcranKitsUrgence extends StatelessWidget with EcranMaquette {
  const EcranKitsUrgence({super.key});
  @override
  String get titre => 'Kits d’urgence';
  @override
  String get description => 'Les kits d’urgence par lieu : composition, contrôle périodique, réassort par une demande à la pharmacie.';
  @override
  String get regle =>
      'Un kit des urgences, de la maternité ou du bloc suit la composition de référence de son lieu (réglage daté, « Gérer la liste » aux Paramètres) ; le contrôle compare son contenu : produit manquant, quantité insuffisante ou produit périmé = non conforme. Un contrôle non conforme se réassortit par une demande des services : rien ne sort du stock sans délivrance.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      if (c.droit.editer) ...[
        BoutonSigh(key: const Key('kit:nouveau'), libelle: 'Nouveau kit', icone: LucideIcons.plus, onPressed: () => nouveau(context, c)),
        BoutonSigh(
            key: const Key('kit:controle-periodique'),
            libelle: 'Contrôle périodique',
            icone: LucideIcons.clipboardCheck,
            variante: VarianteBouton.secondaire,
            onPressed: () => controlePeriodique(context, c)),
      ],
    ];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => nouveau(context, c) : null;
  }

  static void nouveau(BuildContext ecran, ContexteEcran c) {
    final m = c.magasin;
    final produits = m.collection('produits').actives;
    final entete = ControleurFormulaire([
      const ChampDef(nom: 'nom', libelle: 'Nom du kit', requis: true),
      ChampDef(nom: 'lieu', libelle: 'Lieu', type: TypeChamp.select, requis: true, sansPreselection: true, options: [for (final l in ListesReference.valeurs(cleKitLieux)) OptionChamp(l)]),
    ]);
    final editeur = EditeurLignesStock(ecran, produits);
    afficherModale<void>(ecran,
        titre: 'Nouveau kit d’urgence',
        sousTitre:
            'Urgences, maternité, bloc : sans ligne saisie, le kit suit la composition de référence de son lieu (adoptée par la Direction, à contresigner par le pharmacien et le médecin chef). Un autre lieu : saisir la composition.',
        taille: TailleModale.xl,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FormulaireSigh(controleur: entete),
          const SizedBox(height: 16),
          CorpsEditeurLignes(editeur: editeur, titre: 'Composition', produits: produits),
        ]),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('kit:enregistrer'),
                  libelle: 'Enregistrer le kit',
                  icone: LucideIcons.save,
                  onPressed: () {
                    final v = entete.valider();
                    if (v == null) return;
                    // M (Direction, 09/12/2026, VM-25) : un kit des urgences, de la maternité ou du bloc suit la composition de RÉFÉRENCE de son lieu (réglage daté, lu au
                    // contrôle) quand aucune ligne n'est saisie ; sinon la composition saisie, comme avant.
                    final cleRef = kitCleCompositionDuLieu(v['lieu']);
                    final saisie = [for (final l in editeur.lignes) {'produitId': l['produitId'], 'produit': l['produit'], 'unite': l['unite'], 'quantite': l['quantite']}];
                    final comp = saisie.isEmpty && cleRef != null ? compositionDeReference(c, cleRef) : saisie;
                    final refus = kitRefusKit(nom: '${v['nom'] ?? ''}', lieu: '${v['lieu'] ?? ''}', composition: comp);
                    if (refus != null) return direRefus(ecran, refus.code, refus.motif, refus.geste);
                    final ins = m.collection(colKitsUrgence).inserer({
                      'nom': '${v['nom']}'.trim(),
                      'lieu': '${v['lieu']}'.trim(),
                      if (saisie.isEmpty && cleRef != null) 'compositionCle': cleRef,
                      'composition': comp,
                      'controles': const <Object?>[],
                      'dateHeure': c.aujourdhui.toIso8601String(),
                      'creePar': acteur(c).nom,
                    }, prefixe: 'KIT');
                    fermer();
                    ToastsSigh.afficher(ecran, 'Kit enregistré.', type: TypeToast.succes, annuler: ins.annuler);
                  }),
            ]).whenComplete(() {
      entete.dispose();
      editeur.liberer();
    });
  }

  /// « Contrôle périodique » : choisir le kit (ceux en retard d'abord), puis le contrôler.
  static Future<void> controlePeriodique(BuildContext ctx, ContexteEcran c) {
    final rows = lignes(c)..sort((a, b) => '${b['retard']}${a['nom']}'.compareTo('${a['retard']}${b['nom']}'));
    return modaleFormulaire(ctx,
        titre: 'Contrôle périodique',
        sousTitre: 'Les kits en retard de contrôle sont en tête.',
        champs: [
          ChampDef(nom: 'kit', libelle: 'Kit', type: TypeChamp.select, requis: true, sansPreselection: true, col: ColChamp.plein, options: [
            for (final r in rows) OptionChamp('${r['id']}', '${r['nom']} — ${r['lieu']}${r['retard'] == 'oui' ? ' (en retard)' : ''}')
          ]),
        ],
        libelleOk: 'Contrôler ce kit',
        valider: (v) {
          final k = c.magasin.collection(colKitsUrgence).parId(v['kit']);
          if (k == null) return 'KIT_INTROUVABLE : choisir un kit du registre.';
          scheduleMicrotask(() {
            if (ctx.mounted) controler(ctx, c, k);
          });
          return null;
        });
  }

  /// LA COMPOSITION DE RÉFÉRENCE [cle] EN VIGUEUR aujourd'hui (réglage daté, M du 09/12/2026), liée au référentiel produits quand le produit y existe.
  static List<Fiche> compositionDeReference(ContexteEcran c, String cle) => kitCompositionDe(
      serviceParametres(c.magasin, auteur: () => 'lecture').valeur(cle, parametreDateIso(c.aujourdhui)) ?? definitionDeParametre(cle)?.defaut,
      produits: c.magasin.collection('produits').toutes);

  static Future<void> controler(BuildContext ctx, ContexteEcran c, Fiche kit) {
    final cleRef = '${kit['compositionCle'] ?? ''}';
    if (cleRef.isNotEmpty) return _controlerParContenu(ctx, c, kit, compositionDeReference(c, cleRef));
    final comp = _lignesDe(kit['composition']);
    return modaleFormulaire(ctx,
        titre: 'Contrôler le kit',
        sousTitre: '${kit['nom']} — ${kit['lieu']}',
        champs: [
          ChampDef(nom: 'manquants', libelle: 'Articles manquants ou périmés (vide : conforme)', type: TypeChamp.multiselect, col: ColChamp.plein, options: [
            for (final l in comp) OptionChamp('${l['produitId']}', '${l['produit']} × ${nombre(l['quantite'] ?? 0)}')
          ]),
          const ChampDef(nom: 'observation', libelle: 'Observation', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
        ],
        libelleOk: 'Enregistrer le contrôle',
        valider: (v) {
          final col = c.magasin.collection(colKitsUrgence);
          final courant = col.parId(kit['id'])!;
          final x = kitControler(courant,
              manquants: [for (final m in (v['manquants'] as List? ?? const [])) '$m'], date: c.aujourdhui.toIso8601String(), par: acteur(c).nom, observation: '${v['observation'] ?? ''}');
          if (x.refus != null) return _refus(x.refus!);
          col.mettreAJour(kit['id'], {
            'controles': [..._lignesDe(courant['controles']), {...x.controle, ...richesDe(v, ['observation'])}]
          });
          if (_lignesDe(x.controle['manquants']).isNotEmpty) {
            notifierSansNom(c,
                type: 'kit_non_conforme',
                poste: 'geste:$gesteAlertesStock',
                singulier: 'kit d’urgence non conforme',
                pluriel: 'kits d’urgence non conformes',
                detail: 'Lieu : ${kit['lieu']}.',
                reference: '${kit['id']}',
                ecran: 'm6-kits-urgence',
                fiche: kit,
                priorite: 'haute');
          }
          return null;
        });
  }

  /// LE CONTRÔLE PAR LE CONTENU (M, 09/12/2026) : pour chaque ligne de la composition de référence EN VIGUEUR, la quantité présente et la péremption la plus proche ; le domaine
  /// (`kitEcartsContenu`) déclare le kit « non conforme » s'il manque un produit, si une quantité est insuffisante ou si un produit est périmé.
  static Future<void> _controlerParContenu(BuildContext ctx, ContexteEcran c, Fiche kit, List<Fiche> comp) {
    return modaleFormulaire(ctx,
        titre: 'Contrôler le kit',
        sousTitre: '${kit['nom']} — ${kit['lieu']} : contenu comparé à la composition de référence en vigueur.',
        taille: TailleModale.xl,
        champs: [
          for (var i = 0; i < comp.length; i++) ...[
            ChampDef(nom: 'q$i', libelle: '${comp[i]['produit']} (attendu ${nombre(comp[i]['quantite'] ?? 0)})', type: TypeChamp.nombre, requis: true, col: ColChamp.demi),
            ChampDef(nom: 'p$i', libelle: 'Péremption la plus proche', type: TypeChamp.date, col: ColChamp.demi),
          ],
          const ChampDef(nom: 'observation', libelle: 'Observation', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
        ],
        initial: {for (var i = 0; i < comp.length; i++) 'q$i': comp[i]['quantite']},
        libelleOk: 'Enregistrer le contrôle',
        valider: (v) {
          final contenu = [
            for (var i = 0; i < comp.length; i++)
              {'code': comp[i]['code'], if (comp[i]['produitId'] != null) 'produitId': comp[i]['produitId'], 'quantite': num.tryParse('${v['q$i'] ?? ''}'.replaceAll(',', '.')) ?? 0, 'peremption': v['p$i']}
          ];
          final ctl = kitControleParContenu(comp, contenu, date: c.aujourdhui.toIso8601String(), par: acteur(c).nom, observation: '${v['observation'] ?? ''}');
          final col = c.magasin.collection(colKitsUrgence);
          final courant = col.parId(kit['id'])!;
          col.mettreAJour(kit['id'], {
            'controles': [..._lignesDe(courant['controles']), {...ctl, ...richesDe(v, ['observation'])}]
          });
          if (_lignesDe(ctl['manquants']).isNotEmpty) {
            notifierSansNom(c,
                type: 'kit_non_conforme',
                poste: 'geste:$gesteAlertesStock',
                singulier: 'kit d’urgence non conforme',
                pluriel: 'kits d’urgence non conformes',
                detail: 'Lieu : ${kit['lieu']}.',
                reference: '${kit['id']}',
                ecran: 'm6-kits-urgence',
                fiche: kit,
                priorite: 'haute');
          }
          return null;
        });
  }

  static List<Fiche> lignes(ContexteEcran c) {
    final m = c.magasin;
    final delai = reglageEntierPoste(m, cleKitControleJours, c.aujourdhui);
    final jour = iso(c.aujourdhui);
    return [
      for (final k in m.collection(colKitsUrgence).actives)
        () {
          // Le réassort SERVI (la demande délivrée) rend le kit conforme : la date se lit de la dispensation de la demande, jamais recopiée à la main.
          final dot = '${k['reassortDemandeId'] ?? ''}'.isEmpty ? null : m.collection('dotations').parId(k['reassortDemandeId']);
          final disp = dot == null || '${dot['dispensationId'] ?? ''}'.isEmpty ? null : m.collection('dispensations').parId(dot['dispensationId']);
          final eff = <String, Object?>{...k, if (disp != null) 'reassortServiLe': '${disp['date'] ?? ''}'};
          final d = kitDernierControle(eff);
          return <String, Object?>{
            ...eff,
            'etat': kitEtat(eff),
            'retard': kitEnRetard(eff, jour: jour, delaiJours: delai) ? 'oui' : 'non',
            'dernierControle': d?['date'],
            'nbArticles': _lignesDe(k['composition']).length,
          };
        }()
    ];
  }

  void _reassortir(BuildContext ctx, ContexteEcran c, Fiche r) {
    final refus = kitRefusReassortir(r);
    if (refus != null) return direRefus(ctx, refus.code, refus.motif, refus.geste);
    final dateControle = '${kitDernierControle(r)?['date'] ?? ''}';
    SectionDotations.nouvelle(ctx, c,
        lignesInitiales: kitLignesReassort(r),
        service: '${r['lieu']}',
        apres: (dot) => c.magasin.collection(colKitsUrgence).mettreAJour(r['id'], {'reassortPourControle': dateControle, 'reassortDemandeId': dot['id']}));
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colKitsUrgence);
    return ListeFiltreeSigh(
      nom: 'kits-urgence',
      collectionArchivage: col,
      titre: 'Kits d’urgence',
      ecoute: Listenable.merge([col, m.collection('dotations'), m.collection('dispensations'), m.collection(parCollectionParametres)]),
      lignes: lignes,
      axes: (c) => [
        tbChoix('lieu', 'Lieu', 'Tous les lieux', [...ListesReference.valeurs(cleKitLieux), ...tbDistincts(col.actives, 'lieu')]),
        tbChoix('etat', 'Statut', 'Tous les statuts', [for (final s in kitStatuts) s.code], etiquette: kitLibelleStatut),
        tbChoix('retard', 'Contrôle', 'Tous', const ['oui', 'non'], etiquette: (v) => v == 'oui' ? 'En retard' : 'À jour'),
      ],
      champsAxes: const ['lieu', 'etat', 'retard'],
      resume: (r) => '${r['nom']} — ${r['lieu']} — ${kitLibelleStatut('${r['etat']}')}',
      kpis: (rows) => [
        KpiSigh(libelle: 'Kits non conformes', valeur: nombre(rows.where((r) => r['etat'] == kitNonConforme).length), icone: LucideIcons.triangleAlert, ton: TonSigh.danger),
        KpiSigh(libelle: 'Contrôles en retard', valeur: nombre(rows.where((r) => r['retard'] == 'oui').length), icone: LucideIcons.clock, ton: TonSigh.attention),
        // Indicateurs du 11/12/2026 (`kpi_ecrans.dart` du domaine) : kits non archivés retenus par les filtres, et ceux dont le dernier contrôle est conforme ; « — » sans kit.
        KpiSigh(libelle: 'Kits actifs', valeur: kpiTexteNombre(kpiNombre(rows)), icone: LucideIcons.packageOpen, ton: TonSigh.navy),
        KpiSigh(libelle: 'Conformes', valeur: kpiTexteNombre(kpiNombre(rows, champ: 'etat', valeurs: const [kitConforme])), icone: LucideIcons.circleCheck, ton: TonSigh.succes),
      ],
      avant: (ctx, _) => MentionAValider(
          'Lieux et périodicité du contrôle (${nombre(reglageEntierPoste(m, cleKitControleJours, c.aujourdhui))} jours) : adoptés par la Direction, à contresigner par le pharmacien. Composition de référence (urgences, maternité, bloc) : adoptée par la Direction, à contresigner par le pharmacien et le médecin chef.'),
      messageVide: 'Aucun kit d’urgence : créer un kit par lieu (la composition de référence de son lieu s’applique).',
      triInitial: 'nom',
      sensInitial: 'asc',
      colonnes: [
        const ColonneTableau(cle: 'nom', libelle: 'Kit'),
        const ColonneTableau(cle: 'lieu', libelle: 'Lieu'),
        const ColonneTableau(cle: 'nbArticles', libelle: 'Articles', droite: true),
        ColonneTableau(cle: 'dernierControle', libelle: 'Dernier contrôle', texte: (r) => _date(r['dernierControle'])),
        ColonneTableau(cle: 'retard', libelle: 'Contrôle', texte: (r) => r['retard'] == 'oui' ? 'En retard' : 'À jour'),
        ColonneTableau(
            cle: 'etat',
            libelle: 'Statut',
            texte: (r) => kitLibelleStatut('${r['etat']}'),
            rendu: (_, r) => BadgeSigh(kitLibelleStatut('${r['etat']}'),
                ton: r['etat'] == kitConforme ? TonSigh.succes : (r['etat'] == kitNonConforme ? TonSigh.danger : TonSigh.attention))),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(
            key: Key('kit:composition:${r['id']}'),
            icone: LucideIcons.listChecks,
            libelle: 'Voir la composition',
            onPressed: () => afficherTiroir<void>(ctx,
                titre: '${r['nom']}',
                sousTitre: '${r['lieu']}',
                corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  MiniTableauSigh(colonnes: [
                    ColonneMini('Article', (x) => '${x['produit']}'),
                    ColonneMini('Quantité', (x) => '${nombre(x['quantite'] ?? 0)} ${x['unite'] ?? ''}', droite: true),
                  ], lignes: _lignesDe(r['composition'])),
                  const SizedBox(height: 12),
                  MiniTableauSigh(colonnes: [
                    ColonneMini('Contrôle', (x) => dateHeureDe(x['date'])),
                    ColonneMini('Par', (x) => '${x['par'] ?? ''}'),
                    ColonneMini('Écarts', (x) => _lignesDe(x['manquants']).isEmpty
                        ? 'Conforme'
                        : [for (final l in _lignesDe(x['manquants'])) '${l['produit']}${l['motif'] == null ? '' : ' (${kitLibellesEcart[l['motif']] ?? l['motif']})'}'].join(', ')),
                  ], lignes: kitControles(r).reversed.toList()),
                ]))),
        if (c.droit.editer) BoutonIcone(key: Key('kit:controler:${r['id']}'), icone: LucideIcons.clipboardCheck, libelle: 'Contrôler', onPressed: () => controler(ctx, c, r)),
        if (c.droit.editer && r['etat'] == kitNonConforme && '${r['reassortPourControle'] ?? ''}' != '${r['dernierControle'] ?? ''}')
          BoutonIcone(key: Key('kit:reassortir:${r['id']}'), icone: LucideIcons.packagePlus, libelle: 'Réassortir (demande à la pharmacie)', onPressed: () => _reassortir(ctx, c, r)),
        if (peutImprimerTableau(c))
          BoutonIcone(
              key: Key('kit:imprimer:${r['id']}'),
              icone: LucideIcons.printer,
              libelle: 'Imprimer la fiche de contrôle',
              onPressed: () => imprimerFicheSigh(ctx,
                  titre: 'Fiche de contrôle du kit d’urgence',
                  sousTitre: '${r['nom']} — ${r['lieu']}',
                  rubriques: [('Dernier contrôle', _date(r['dernierControle'])), ('Statut', kitLibelleStatut('${r['etat']}'))],
                  suite: [for (final l in _lignesDe(r['composition'])) '☐ ${l['produit']} — ${nombre(l['quantite'] ?? 0)} ${l['unite'] ?? ''}'],
                  qualite: 'Contrôlé par')),
        ...boutonArchiverSigh(ctx, c, col, r, cle: 'kit'),
      ],
    );
  }
}

// =============================================================================================================================================
// 3. RAPPELS DE LOTS
// =============================================================================================================================================

class EcranRappelsLots extends StatelessWidget with EcranMaquette {
  const EcranRappelsLots({super.key});
  @override
  String get titre => 'Rappels de lots';
  @override
  String get description => 'Les rappels de lots (fabricant, autorité, fournisseur) : blocage des lots en stock, retrait vers le fournisseur, bénéficiaires, clôture.';
  @override
  String get regle =>
      'Bloquer met les lots rappelés en quarantaine : ils ne sortent plus (ni délivrance, ni dotation). Retirer du stock prépare leur retour au fournisseur. La liste des bénéficiaires est un accès réservé ; aucune notification ne nomme un patient.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [if (c.droit.editer) BoutonSigh(key: const Key('ral:nouveau'), libelle: 'Déclarer un rappel', icone: LucideIcons.plus, onPressed: () => declarer(context, c))];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => declarer(context, c) : null;
  }

  static Future<void> declarer(BuildContext ctx, ContexteEcran c) {
    final m = c.magasin;
    return modaleFormulaire(ctx,
        titre: 'Déclarer un rappel de lot',
        sousTitre: 'Sources : adopté par la Direction, à contresigner par le pharmacien.',
        champs: [
          ChampDef(
              nom: 'produitId',
              libelle: 'Article rappelé',
              type: TypeChamp.select,
              requis: true,
              recherche: true,
              sansPreselection: true,
              col: ColChamp.plein,
              options: [for (final p in m.collection('produits').actives) OptionChamp('${p['id']}', '${p['designation']}')]),
          const ChampDef(nom: 'lots', libelle: 'Numéros de lot rappelés (séparés par « ; »)', requis: true, col: ColChamp.plein),
          ChampDef(nom: 'source', libelle: 'Source', type: TypeChamp.select, requis: true, sansPreselection: true, options: [for (final e in ListesReference.entrees(cleRalSources)) OptionChamp(e.code, e.libelle)]),
          const ChampDef(nom: 'dateRappel', libelle: 'Date du rappel', type: TypeChamp.date, requis: true),
          const ChampDef(nom: 'reference', libelle: 'Référence de l’avis de rappel'),
          const ChampDef(nom: 'motif', libelle: 'Motif du rappel', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, requis: true, col: ColChamp.plein),
        ],
        initial: {'dateRappel': iso(c.aujourdhui)},
        libelleOk: 'Déclarer',
        valider: (v) {
          final p = m.collection('produits').parId(v['produitId']);
          final fiche = <String, Object?>{
            'produitId': v['produitId'],
            'produit': '${p?['designation'] ?? ''}',
            'lots': [for (final x in '${v['lots'] ?? ''}'.split(RegExp('[;,]'))) if (x.trim().isNotEmpty) x.trim()],
            'source': v['source'],
            'sourceLibelle': ListesReference.libelleDe(cleRalSources, v['source']),
            'dateRappel': v['dateRappel'],
            'reference': '${v['reference'] ?? ''}'.trim(),
            'motif': '${v['motif'] ?? ''}'.trim(),
            ...richesDe(v, ['motif']),
          };
          final refus = ralRefusSaisie(fiche, jour: iso(c.aujourdhui));
          if (refus != null) return _refus(refus);
          final col = m.collection(colRappelsLots);
          final ins = col.inserer({
            ...fiche,
            'numero': numeroSuivant('stock.rappels-lots', date: c.aujourdhui.toIso8601String(), existants: col.toutes),
            'dateHeure': c.aujourdhui.toIso8601String(),
            'declarePar': acteur(c).nom,
          }, prefixe: 'RAL');
          // E8 : le NOMBRE seul, à qui bloque les lots ; ni patient ni agent.
          notifierSansNom(c,
              type: 'rappel_lot',
              poste: 'geste:$gesteRappelLotBloquer',
              singulier: 'rappel de lot à traiter',
              pluriel: 'rappels de lots à traiter',
              detail: 'Rappel ${ins.fiche['numero']}.',
              reference: '${ins.fiche['numero']}',
              ecran: 'm6-rappels-lots',
              fiche: ins.fiche,
              priorite: 'haute');
          return null;
        });
  }

  static List<Fiche> lignes(ContexteEcran c) {
    final lots = c.magasin.collection('lots').actives;
    return [
      for (final r in c.magasin.collection(colRappelsLots).actives)
        {...r, 'etat': ralEtat(r, lots), 'unites': ralUnitesBloquees(r, lots), 'nbLots': ralLotsVises(r, lots).length, 'lotsTexte': ralNumeros(r).join(', ')}
    ];
  }

  void _bloquer(BuildContext ctx, ContexteEcran c, Fiche r) {
    final m = c.magasin;
    final lots = m.collection('lots');
    final courant = m.collection(colRappelsLots).parId(r['id'])!;
    final refus = ralRefusBloquer(courant, lots.actives);
    if (refus != null) return direRefus(ctx, refus.code, refus.motif, refus.geste);
    final annulations = <VoidCallback>[];
    for (final l in ralLotsVises(courant, lots.actives)) {
      if (stkLotBloque(l)) continue;
      annulations.add(lots.mettreAJour(l['id'], stkBloquerLot(l, motif: 'Rappel de lot ${r['numero']} : ${r['motif']}', par: acteur(c).nom, le: c.aujourdhui.toIso8601String())));
    }
    ToastsSigh.afficher(ctx, '${annulations.length} lot(s) mis en quarantaine.', type: TypeToast.succes, annuler: () {
      for (final a in annulations.reversed) {
        a();
      }
    });
  }

  void _retirer(BuildContext ctx, ContexteEcran c, Fiche r) {
    final m = c.magasin;
    final lots = m.collection('lots').actives;
    final courant = m.collection(colRappelsLots).parId(r['id'])!;
    final refus = ralRefusRetirer(courant, lots);
    if (refus != null) return direRefus(ctx, refus.code, refus.motif, refus.geste);
    final retours = m.collection(colRetoursFournisseurs).actives.where((x) => x['rappelId'] == r['id']).map((x) => '${x['lotId']}').toSet();
    final aRetourner = [for (final l in ralLotsVises(courant, lots)) if (stkLotBloque(l) && (num.tryParse('${l['quantiteRestante']}') ?? 0) > 0 && !retours.contains('${l['id']}')) l];
    if (aRetourner.isEmpty) {
      m.collection(colRappelsLots).mettreAJour(r['id'], {'retireLe': c.aujourdhui.toIso8601String(), 'retirePar': acteur(c).nom});
      return;
    }
    // Relecture des manuels (09/12/2026) : PLUSIEURS lots à retirer se choisissent ensemble (tous cochés d'office), un retour préparé par lot, chacun journalisé.
    if (aRetourner.length > 1) {
      final fournisseurs = {for (final l in aRetourner) '${l['fournisseur'] ?? ''}'}..remove('');
      modaleFormulaire(ctx,
          titre: 'Retirer du stock — ${r['numero']}',
          sousTitre: 'Un retour fournisseur est préparé pour chaque lot coché (toute la quantité restante). Rien ne sort du stock avant « Expédier ».',
          champs: [
            ChampDef(
                nom: 'fournisseur',
                libelle: 'Fournisseur',
                type: TypeChamp.select,
                requis: true,
                recherche: true,
                sansPreselection: true,
                options: [for (final f in m.collection('fournisseurs').actives) OptionChamp('${f['code'] ?? f['id']}', '${f['nom'] ?? f['code']}')]),
            ChampDef(
                nom: 'lots',
                libelle: 'Lots à retirer',
                type: TypeChamp.multiselect,
                requis: true,
                col: ColChamp.plein,
                options: [for (final l in aRetourner) OptionChamp('${l['id']}', 'Lot ${l['numeroLot']} — ${nombre(num.tryParse('${l['quantiteRestante']}') ?? 0)} unité(s)')]),
          ],
          initial: {
            'lots': [for (final l in aRetourner) '${l['id']}'],
            if (fournisseurs.length == 1) 'fournisseur': fournisseurs.first,
          },
          libelleOk: 'Retirer les lots cochés',
          valider: (v) {
            final ids = [for (final x in (v['lots'] as List? ?? const [])) '$x'];
            final x = preparerRetoursRappel(c, rappelId: '${r['id']}', fournisseur: '${v['fournisseur'] ?? ''}', lotIds: ids);
            if (x.refus != null) return _refus(x.refus!);
            // Le rappel est « retiré » quand chaque lot bloqué qui a du stock a son retour préparé.
            if (ids.length == aRetourner.length) m.collection(colRappelsLots).mettreAJour(r['id'], {'retireLe': c.aujourdhui.toIso8601String(), 'retirePar': acteur(c).nom});
            if (ctx.mounted) ToastsSigh.afficher(ctx, '${x.retours.length} retour(s) préparé(s) : ${x.retours.map((f) => f['numero']).join(', ')}.', type: TypeToast.succes);
            return null;
          });
      return;
    }
    final l = aRetourner.first;
    preparerRetourFournisseur(ctx, c, rappelId: '${r['id']}', initial: {
      'lotId': '${l['id']}',
      'quantite': '${l['quantiteRestante']}',
      'motif': 'rappel',
      if ('${l['fournisseur'] ?? ''}'.isNotEmpty) 'fournisseur': '${l['fournisseur']}',
    }, apres: (_) {
      // Le rappel est « retiré » quand chaque lot bloqué qui a du stock a son retour préparé.
      if (aRetourner.length == 1) m.collection(colRappelsLots).mettreAJour(r['id'], {'retireLe': c.aujourdhui.toIso8601String(), 'retirePar': acteur(c).nom});
    });
  }

  Future<void> _clore(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Clore le rappel',
      sousTitre: '${r['numero']} — ${r['produit']}',
      champs: const [ChampDef(nom: 'conclusion', libelle: 'Conclusion', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, requis: true, col: ColChamp.plein)],
      libelleOk: 'Clore',
      valider: (v) {
        final m = c.magasin;
        final refus = ralRefusClore(m.collection(colRappelsLots).parId(r['id'])!, m.collection('lots').actives, conclusion: '${v['conclusion'] ?? ''}');
        if (refus != null) return _refus(refus);
        m.collection(colRappelsLots).mettreAJour(r['id'], {'closLe': c.aujourdhui.toIso8601String(), 'closPar': acteur(c).nom, 'conclusion': '${v['conclusion']}'.trim(), ...richesDe(v, ['conclusion'])});
        return null;
      });

  static List<(String, Object?)> _detail(Fiche r) => [
        ('Déclaré le', dateHeureDe(r['dateHeure'])),
        ('Article', r['produit']),
        ('Lots rappelés', r['lotsTexte'] ?? ralNumeros(r).join(', ')),
        ('Source', r['sourceLibelle'] ?? r['source']),
        ('Date du rappel', _date(r['dateRappel'])),
        ('Référence', r['reference']),
        ('Motif', r['motif']),
        ('Statut', ralLibelleStatut('${r['etat']}')),
        ('Unités bloquées', nombre(r['unites'] ?? 0)),
        ('Retiré le', '${r['retireLe'] ?? ''}'.isEmpty ? null : dateHeureDe(r['retireLe'])),
        ('Conclusion', r['conclusion']),
      ];

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colRappelsLots);
    final bloquer = gestePeutEcran(c, gesteRappelLotBloquer);
    final beneficiaires = gestePeutEcran(c, gesteRappelLotBeneficiaires);
    return ListeFiltreeSigh(
      nom: 'rappels-lots',
      collectionArchivage: col,
      titre: 'Rappels de lots',
      ecoute: Listenable.merge([col, m.collection('lots'), m.collection(colRetoursFournisseurs)]),
      lignes: lignes,
      champDate: 'dateRappel',
      axes: (c) => [
        tbChoix('produit', 'Article', 'Tous les articles', tbDistincts(col.actives, 'produit')),
        tbChoix('etat', 'Statut', 'Tous les statuts', [for (final s in ralStatuts) s.code], etiquette: ralLibelleStatut),
        tbChoix('source', 'Source', 'Toutes les sources', [for (final e in ListesReference.entrees(cleRalSources)) e.code], etiquette: (x) => ListesReference.libelleDe(cleRalSources, x)),
      ],
      champsAxes: const ['produit', 'etat', 'source'],
      resume: (r) => '${r['numero']} — ${r['produit']} — lots ${r['lotsTexte']} — ${ralLibelleStatut('${r['etat']}')}',
      kpis: (rows) => [
        KpiSigh(libelle: 'Rappels actifs', valeur: nombre(rows.where((r) => r['etat'] != ralClos).length), icone: LucideIcons.octagonAlert, ton: TonSigh.danger),
        KpiSigh(
            libelle: 'Unités bloquées',
            valeur: nombre(rows.where((r) => r['etat'] != ralClos).fold<num>(0, (a, r) => a + ((r['unites'] as num?) ?? 0))),
            icone: LucideIcons.lock,
            ton: TonSigh.attention),
        // Indicateurs du 11/12/2026 (`kpi_ecrans.dart` du domaine) : lots des rappels retirés du stock, et rappels clos ; ils suivent les filtres ; « — » sans rappel.
        KpiSigh(
            libelle: 'Lots retirés',
            valeur: kpiTexteNombre(kpiSomme([
              for (final r in rows) {'n': '${r['retireLe'] ?? ''}'.isEmpty ? 0 : ralNumeros(r).length}
            ], champMontant: 'n')?.toInt()),
            icone: LucideIcons.archive,
            ton: TonSigh.info),
        KpiSigh(libelle: 'Rappels clos', valeur: kpiTexteNombre(kpiNombre(rows, champ: 'etat', valeurs: const [ralClos])), icone: LucideIcons.circleCheck, ton: TonSigh.succes),
      ],
      avant: (ctx, _) => const MentionAValider('Sources de rappel : adopté par la Direction, à contresigner par le pharmacien. Bénéficiaires : accès réservé.'),
      messageVide: 'Aucun rappel de lot.',
      triInitial: 'dateRappel',
      colonnes: [
        ColonneTableau(cle: 'dateRappel', libelle: 'Date', texte: (r) => _date(r['dateRappel'])),
        const ColonneTableau(cle: 'numero', libelle: 'Rappel'),
        const ColonneTableau(cle: 'produit', libelle: 'Article'),
        const ColonneTableau(cle: 'lotsTexte', libelle: 'Lots'),
        ColonneTableau(cle: 'source', libelle: 'Source', texte: (r) => '${r['sourceLibelle'] ?? r['source']}'),
        ColonneTableau(cle: 'unites', libelle: 'Unités bloquées', droite: true, texte: (r) => nombre(r['unites'] ?? 0)),
        ColonneTableau(
            cle: 'etat',
            libelle: 'Statut',
            texte: (r) => ralLibelleStatut('${r['etat']}'),
            rendu: (_, r) => BadgeSigh(ralLibelleStatut('${r['etat']}'), ton: switch ('${r['etat']}') { ralClos => TonSigh.succes, ralDeclare => TonSigh.danger, _ => TonSigh.attention })),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(key: Key('ral:voir:${r['id']}'), icone: LucideIcons.eye, libelle: 'Voir', onPressed: () => afficherTiroir<void>(ctx, titre: '${r['numero']}', corps: DescListeSigh(_detail(r)))),
        if (bloquer && (r['etat'] == ralDeclare))
          BoutonIcone(key: Key('ral:bloquer:${r['id']}'), icone: LucideIcons.lock, libelle: 'Bloquer les lots', onPressed: () => _bloquer(ctx, c, r)),
        if (bloquer && r['etat'] == ralBloque)
          BoutonIcone(key: Key('ral:retirer:${r['id']}'), icone: LucideIcons.undo2, libelle: 'Retirer du stock (retour fournisseur)', onPressed: () => _retirer(ctx, c, r)),
        if (beneficiaires)
          BoutonIcone(
              key: Key('ral:beneficiaires:${r['id']}'),
              icone: LucideIcons.users,
              libelle: 'Bénéficiaires (accès réservé)',
              onPressed: () {
                final l = ralBeneficiaires(r, m.collection('dispensations').toutes);
                m.journaliser('Lecture des bénéficiaires d’un rappel de lot', 'M6', 'rappelsLots', '${r['numero']}', null, {'lignes': l.length});
                afficherTiroir<void>(ctx,
                    titre: 'Bénéficiaires — ${r['numero']}',
                    sousTitre: 'Accès réservé : ne pas recopier dans un message.',
                    corps: l.isEmpty
                        ? const NoteSigh('Aucune dispensation de ces lots au registre.')
                        : MiniTableauSigh(colonnes: [
                            ColonneMini('Date', (x) => _date(x['date'])),
                            ColonneMini('Dossier', (x) => '${x['patientCode'] ?? ''}'),
                            ColonneMini('Patient', (x) => '${x['patient'] ?? ''}'),
                            ColonneMini('Lot', (x) => '${x['lot'] ?? ''}'),
                            ColonneMini('Quantité', (x) => nombre(x['quantite'] ?? 0), droite: true),
                          ], lignes: l));
              }),
        if (c.droit.editer && r['etat'] != ralClos) BoutonIcone(key: Key('ral:clore:${r['id']}'), icone: LucideIcons.circleCheck, libelle: 'Clore', onPressed: () => _clore(ctx, c, r)),
        if (peutImprimerTableau(c))
          BoutonIcone(
              key: Key('ral:imprimer:${r['id']}'),
              icone: LucideIcons.printer,
              libelle: 'Imprimer la fiche de rappel',
              onPressed: () => imprimerFicheSigh(ctx,
                  titre: 'Fiche de rappel de lot', sousTitre: '${r['numero']} — ${r['produit']}', rubriques: _detail(r),
                  riches: {'Motif': r['motifRiche'], 'Conclusion': r['conclusionRiche']},
                  qualite: 'Déclaré par', signataire: '${r['declarePar'] ?? ''}')),
        ...boutonArchiverSigh(ctx, c, col, r, cle: 'ral'),
      ],
    );
  }
}
