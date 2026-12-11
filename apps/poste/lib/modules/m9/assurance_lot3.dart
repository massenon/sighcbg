import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../m2/cs_modale.dart' show modaleFormulaire;
import '../pil/filtres_tableau_bord.dart';
import '../pil/liste_filtree.dart';
import '../../donnees/lecture_factures_poste.dart' show lecteurFactures;
import 'commun.dart' show actives;
import 'suivi.dart' show SectionBons, lignesOuvertes;

/// ASSURANCE › ASSURANCES & CRÉANCES : « Accords préalables » et « Extrait de compte assureur » ; PILOTAGE : « Statistiques des assurances » (lot 2 des écrans,
/// Direction, 08/12/2026 ; RD-L2-09 à 11). Règles : `ass_lot3.dart` et `ass_suivi.dart` du domaine.
///
/// Les accords préalables SONT les bons de prise en charge (`bonsPriseEnCharge`) : même registre, même saisie (`SectionBons`) ; accorder ou refuser est le geste réservé
/// du Responsable Assurance (VD-05) et de l'administrateur. L'extrait de compte LIT l'extrait du domaine et les lignes ouvertes (balance âgée). Aucun nom de compagnie n'est écrit.

String _date(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  return d == null ? '—' : dateFR(d);
}

String _compagnie(ContexteEcran c, Object? code) => assNomAssureur('${code ?? ''}', actives(c, 'assureurs'));

// =============================================================================================================================================
// 1. ACCORDS PRÉALABLES
// =============================================================================================================================================

class EcranAccordsPrealables extends StatelessWidget with EcranMaquette {
  const EcranAccordsPrealables({super.key});
  @override
  String get titre => 'Accords préalables';
  @override
  String get description => 'Les demandes d’accord préalable aux compagnies : réponse (accord ou refus), échéance, renouvellement, réponse jointe.';
  @override
  String get regle =>
      'Un accord préalable est un bon de prise en charge : le même registre que « Prises en charge ». Accorder ou refuser (la réponse de la compagnie) est un geste réservé du Responsable Assurance ; une décision ne se prend qu’une fois. Renouveler crée une nouvelle demande qui cite l’ancienne.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [if (c.droit.editer) BoutonSigh(key: const Key('ap:nouveau'), libelle: 'Nouvelle demande', icone: LucideIcons.plus, onPressed: () => const SectionBons().saisir(context, c))];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => const SectionBons().saisir(context, c) : null;
  }

  static List<Fiche> lignes(ContexteEcran c) {
    final factures = actives(c, 'factures');
    final delai = reglageEntierPoste(c.magasin, cleApEcheanceProcheJours, c.aujourdhui);
    final jour = iso(c.aujourdhui);
    return [
      for (final b in c.magasin.collection(assColBons).actives)
        {
          ...b,
          'statutLu': assStatutBon(b, factures),
          'proche': apEcheanceProche(b, factures, jour: jour, delaiJours: delai) ? 'oui' : 'non',
          'echu': apEchu(b, jour: jour) ? 'oui' : 'non',
          'compagnie': '${b['assureurNom'] ?? _compagnie(c, b['assureur'])}',
          'acte': '${b['objet'] ?? ''}',
        }
    ];
  }

  Future<void> _joindre(BuildContext ctx, ContexteEcran c, Fiche b) => modaleFormulaire(ctx,
      titre: 'Joindre la réponse de la compagnie',
      sousTitre: 'Bon ${b['numeroBon']} — le scan se dépose depuis la fiche du bon.',
      champs: const [
        ChampDef(nom: 'reference', libelle: 'Référence de la réponse (courrier, scan classé)', requis: true, col: ColChamp.plein),
        ChampDef(nom: 'date', libelle: 'Reçue le', type: TypeChamp.date, requis: true),
      ],
      initial: {'date': iso(c.aujourdhui)},
      libelleOk: 'Joindre',
      valider: (v) {
        final refus = apRefusJoindre('${v['reference'] ?? ''}');
        if (refus != null) return '${refus.code} : ${refus.motif} ${refus.geste}';
        c.magasin.collection(assColBons).mettreAJour(b['id'], {'reponseReference': '${v['reference']}'.trim(), 'reponseLe': v['date'], 'reponseJointePar': acteur(c).nom});
        return null;
      });

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(assColBons);
    final decider = gestePeutEcran(c, gesteAccordPrealableDecider);
    final delai = reglageEntierPoste(m, cleApEcheanceProcheJours, c.aujourdhui);
    const bons = SectionBons();
    return ListeFiltreeSigh(
      nom: 'accords-prealables',
      collectionArchivage: col,
      titre: 'Accords préalables',
      ecoute: Listenable.merge([col, m.collection('factures'), m.collection(parCollectionParametres)]),
      lignes: lignes,
      champDate: 'creeLe',
      axes: (c) => [
        tbChoix('compagnie', 'Compagnie', 'Toutes les compagnies', tbDistincts(lignes(c), 'compagnie')),
        tbChoix('statutLu', 'Statut', 'Tous les statuts', [for (final s in assStatutsBon) s.$1], etiquette: assLibelleStatutBon),
        tbChoix('proche', 'Échéance', 'Toutes', const ['oui', 'non'], etiquette: (v) => v == 'oui' ? 'Échéance proche' : 'Échéance lointaine ou sans'),
        tbChoix('acte', 'Acte', 'Tous les actes', tbDistincts(col.actives, 'objet')),
      ],
      champsAxes: const ['compagnie', 'statutLu', 'proche', 'acte'],
      resume: (r) => '${r['numeroBon']} — ${r['compagnie']} — ${r['acte']} — ${assLibelleStatutBon(r['statutLu'])}',
      kpis: (rows) => [
        KpiSigh(libelle: 'En attente', valeur: nombre(rows.where((r) => r['statutLu'] == 'en_attente').length), icone: LucideIcons.hourglass, ton: TonSigh.attention),
        KpiSigh(libelle: 'Échéance sous ${nombre(delai)} j', valeur: nombre(rows.where((r) => r['proche'] == 'oui').length), icone: LucideIcons.calendarClock, ton: TonSigh.danger),
        // Indicateurs du 11/12/2026 (`kpi_ecrans.dart` du domaine) : bons accordés (validés ou déjà facturés) et refusés, sur la période et les filtres retenus ; « — » sans bon.
        KpiSigh(
            libelle: 'Accordés',
            valeur: kpiTexteNombre(kpiNombre(rows, champ: 'statutLu', valeurs: const ['validee', 'facturee'])),
            icone: LucideIcons.circleCheck,
            ton: TonSigh.succes,
            indice: 'sur la période'),
        KpiSigh(
            libelle: 'Refusés',
            valeur: kpiTexteNombre(kpiNombre(rows, champ: 'statutLu', valeurs: const ['refusee'])),
            icone: LucideIcons.triangleAlert,
            ton: TonSigh.neutre,
            indice: 'sur la période'),
      ],
      avant: (ctx, _) => MentionAValider('« Échéance proche » : ${nombre(delai)} jours, adopté par la Direction, à contresigner par le Responsable Assurance (paramètre daté).'),
      messageVide: 'Aucun accord préalable.',
      triInitial: 'creeLe',
      colonnes: [
        ColonneTableau(cle: 'creeLe', libelle: 'Demandé le', texte: (r) => _date(r['creeLe'])),
        const ColonneTableau(cle: 'numeroBon', libelle: 'N° de bon'),
        const ColonneTableau(cle: 'compagnie', libelle: 'Compagnie'),
        ColonneTableau(cle: 'patientCode', libelle: 'Dossier', texte: (r) => '${r['patientCode'] ?? ''}'),
        const ColonneTableau(cle: 'acte', libelle: 'Acte'),
        ColonneTableau(cle: 'validiteAu', libelle: 'Échéance', texte: (r) => _date(r['validiteAu'])),
        ColonneTableau(
            cle: 'statutLu',
            libelle: 'Statut',
            texte: (r) => assLibelleStatutBon(r['statutLu']),
            rendu: (_, r) => BadgeSigh('${assLibelleStatutBon(r['statutLu'])}${r['proche'] == 'oui' ? ' — échéance proche' : ''}',
                ton: switch ('${r['statutLu']}') { 'validee' => r['proche'] == 'oui' ? TonSigh.attention : TonSigh.succes, 'refusee' => TonSigh.danger, 'facturee' => TonSigh.navy, _ => TonSigh.info })),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(key: Key('ap:voir:${r['id']}'), icone: LucideIcons.eye, libelle: 'Fiche du bon', onPressed: () => bons.fiche(ctx, c, col.parId(r['id']) ?? r)),
        if (decider && r['statutLu'] == 'en_attente') ...[
          BoutonIcone(key: Key('ap:accorder:${r['id']}'), icone: LucideIcons.check, libelle: 'Accorder (réponse de la compagnie)', onPressed: () => bons.decider(ctx, c, col.parId(r['id'])!, 'validee')),
          BoutonIcone(key: Key('ap:refuser:${r['id']}'), icone: LucideIcons.x, libelle: 'Refuser (réponse de la compagnie)', onPressed: () => bons.decider(ctx, c, col.parId(r['id'])!, 'refusee')),
        ],
        if (c.droit.editer && (r['statutLu'] == 'validee' || r['statutLu'] == 'facturee'))
          BoutonIcone(
              key: Key('ap:renouveler:${r['id']}'),
              icone: LucideIcons.refreshCw,
              libelle: 'Renouveler',
              onPressed: () {
                final b = col.parId(r['id'])!;
                final refus = apRefusRenouveler(b, actives(c, 'factures'), col.toutes);
                if (refus != null) return direRefus(ctx, refus.code, refus.motif, refus.geste);
                bons.saisir(ctx, c, null, apSaisieRenouvellement(b));
              }),
        if (c.droit.editer && '${r['reponseReference'] ?? ''}'.isEmpty && r['statutLu'] != 'en_attente')
          BoutonIcone(key: Key('ap:joindre:${r['id']}'), icone: LucideIcons.paperclip, libelle: 'Joindre la réponse', onPressed: () => _joindre(ctx, c, r)),
        if (peutImprimerTableau(c))
          BoutonIcone(
              key: Key('ap:imprimer:${r['id']}'),
              icone: LucideIcons.printer,
              libelle: 'Imprimer la demande',
              onPressed: () => imprimerFicheSigh(ctx,
                  titre: 'Demande d’accord préalable',
                  sousTitre: '${r['numeroBon']} — ${r['compagnie']}',
                  rubriques: [
                    ('Dossier', r['patientCode']),
                    ('Acte ou séjour', r['acte']),
                    ('Validité', '${_date(r['validiteDu'])} → ${_date(r['validiteAu'])}'),
                    ('Statut', assLibelleStatutBon(r['statutLu'])),
                    ('Réponse', r['reponseReference']),
                    ('Renouvelle', r['renouvelleDe'] == null ? null : '${col.parId(r['renouvelleDe'])?['numeroBon'] ?? r['renouvelleDe']}'),
                  ],
                  qualite: 'Le Responsable Assurance',
                  signataire: '${r['decidePar'] ?? r['creePar'] ?? ''}')),
        ...boutonArchiverSigh(ctx, c, col, r, cle: 'ap'),
      ],
    );
  }
}

// =============================================================================================================================================
// 2. EXTRAIT DE COMPTE ASSUREUR
// =============================================================================================================================================

class EcranExtraitCompteAssureur extends StatelessWidget with EcranMaquette {
  const EcranExtraitCompteAssureur({super.key});
  @override
  String get titre => 'Extrait de compte assureur';
  @override
  String get description => 'Le compte de chaque compagnie, à la manière d’un grand livre : relevés et factures au débit, règlements, avoirs et rejets clôturés au crédit, solde progressif.';
  @override
  String get regle => 'Lecture seule : l’extrait se lit des relevés, des factures et des règlements. « Échu » : ce qui reste ouvert au-delà de l’échéance contractuelle (balance âgée).';

  static List<Fiche> lignes(ContexteEcran c) {
    final meres = actives(c, 'facturesMere'), factures = actives(c, 'factures');
    return [
      for (final a in actives(c, 'assureurs'))
        for (final (i, l) in assExtraitCompte(code: '${a['code']}', nom: '${a['nom'] ?? ''}', meres: meres, factures: factures).lignes.indexed)
          {...l, 'id': '${a['code']}-$i', 'compagnieCode': '${a['code']}', 'compagnie': '${a['nom'] ?? a['code']}'}
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListeFiltreeSigh(
      nom: 'extrait-compte-assureur',
      titre: 'Extrait de compte assureur',
      ecoute: Listenable.merge([m.collection('facturesMere'), m.collection('factures'), m.collection('assureurs')]),
      lignes: lignes,
      champDate: 'date',
      axes: (c) => [tbChoix('compagnie', 'Compagnie', 'Toutes les compagnies', tbDistincts(lignes(c), 'compagnie'))],
      champsAxes: const ['compagnie'],
      resume: (r) => '${r['compagnie']} — ${_date(r['date'])} — ${r['typeLibelle']} ${r['reference'] ?? ''} — débit ${money(r['debit'] as num)} crédit ${money(r['credit'] as num)}',
      kpis: (rows) {
        if (rows.isEmpty) {
          return [
            KpiSigh(libelle: 'Solde', valeur: '—', icone: LucideIcons.scale, ton: TonSigh.neutre),
            KpiSigh(libelle: 'Échu', valeur: '—', icone: LucideIcons.clock, ton: TonSigh.neutre),
          ];
        }
        final codes = {for (final r in rows) '${r['compagnieCode']}'};
        final echu = [for (final o in lignesOuvertes(c)) if (codes.contains('${o['compagnieCode']}') && o['tranche'] != assTrancheNonEchu) o]
            .fold<num>(0, (a, o) => a + ((o['montant'] as num?) ?? 0));
        return [
          KpiSigh(
              libelle: 'Solde',
              valeur: money(rows.fold<num>(0, (a, r) => a + (r['debit'] as num) - (r['credit'] as num))),
              icone: LucideIcons.scale,
              ton: TonSigh.attention,
              indice: 'mouvements retenus (dû par la compagnie)'),
          KpiSigh(libelle: 'Échu', valeur: money(echu), icone: LucideIcons.clock, ton: TonSigh.danger, indice: 'balance âgée, compagnies retenues'),
        ];
      },
      messageVide: 'Aucun mouvement.',
      triInitial: 'date',
      colonnes: [
        ColonneTableau(cle: 'date', libelle: 'Date', texte: (r) => _date(r['date'])),
        const ColonneTableau(cle: 'compagnie', libelle: 'Compagnie'),
        ColonneTableau(cle: 'typeLibelle', libelle: 'Pièce', texte: (r) => '${r['typeLibelle']}'),
        ColonneTableau(cle: 'reference', libelle: 'Référence', texte: (r) => '${r['reference'] ?? ''}'),
        ColonneTableau(cle: 'debit', libelle: 'Débit', droite: true, texte: (r) => (r['debit'] as num) == 0 ? '' : money(r['debit'] as num)),
        ColonneTableau(cle: 'credit', libelle: 'Crédit', droite: true, texte: (r) => (r['credit'] as num) == 0 ? '' : money(r['credit'] as num)),
        ColonneTableau(cle: 'solde', libelle: 'Solde', droite: true, texte: (r) => money(r['solde'] as num)),
      ],
      actionsLigne: (ctx, r) => [
        if (peutImprimerTableau(c))
          BoutonIcone(
              key: Key('ext:imprimer:${r['id']}'),
              icone: LucideIcons.printer,
              libelle: 'Imprimer l’extrait de cette compagnie',
              onPressed: () => imprimerEtatSigh(ctx,
                  titre: 'Extrait de compte — compagnie d’assurance',
                  sousTitre: '${r['compagnie']}',
                  colonnes: [
                    ColonneEtat(libelle: 'Date', valeur: (x) => _date(x['date'])),
                    ColonneEtat(libelle: 'Pièce', valeur: (x) => x['typeLibelle']),
                    ColonneEtat(libelle: 'Référence', valeur: (x) => x['reference']),
                    ColonneEtat(libelle: 'Libellé', valeur: (x) => x['libelle']),
                    ColonneEtat(libelle: 'Débit', valeur: (x) => (x['debit'] as num) == 0 ? '' : money(x['debit'] as num), droite: true),
                    ColonneEtat(libelle: 'Crédit', valeur: (x) => (x['credit'] as num) == 0 ? '' : money(x['credit'] as num), droite: true),
                    ColonneEtat(libelle: 'Solde', valeur: (x) => money(x['solde'] as num), droite: true),
                  ],
                  lignes: [for (final x in lignes(c)) if (x['compagnieCode'] == r['compagnieCode']) x])),
      ],
    );
  }
}

// =============================================================================================================================================
// 3. STATISTIQUES DES ASSURANCES (Pilotage)
// =============================================================================================================================================

class EcranStatsAssurances extends StatelessWidget with EcranMaquette {
  const EcranStatsAssurances({super.key});
  @override
  String get titre => 'Statistiques des assurances';
  @override
  String get description => 'Le tiers payant par compagnie, période et service : chiffre d’affaires, taux de rejet, délai moyen de règlement, créances échues.';
  @override
  String get regle =>
      'Lecture seule. Une ligne par facture assurée (part de la compagnie). Taux de rejet : montant rejeté ÷ part réclamée sur les relevés ; délai : du dépôt du relevé au premier règlement. « — » : non calculable, jamais zéro.';

  // Écart relevé par les manuels (09/12/2026) : le « Service » est le SERVICE DE SOINS des lignes de la facture (lecteur des factures, comme l'écran « Factures »),
  // jamais la nature de la pièce.
  static List<Fiche> lignes(ContexteEcran c) => [
        for (final l in assStatsLignes(
            factures: actives(c, 'factures'), meres: actives(c, 'facturesMere'), ouvertes: lignesOuvertes(c), servicesDe: lecteurFactures(c.magasin).servicesDeFacture))
          {...l, 'compagnieNom': _compagnie(c, l['compagnie'])}
      ];

  static List<String> _services(Fiche r) => [for (final s in (r['services'] as List? ?? const [])) '$s'];

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListeFiltreeSigh(
      nom: 'stats-assurances',
      titre: 'Statistiques des assurances',
      ecoute: Listenable.merge([m.collection('factures'), m.collection('facturesMere'), m.collection('assureurs')]),
      lignes: lignes,
      champDate: 'date',
      axes: (c) {
        final rows = lignes(c);
        return [
          tbChoix('compagnieNom', 'Compagnie', 'Toutes les compagnies', tbDistincts(rows, 'compagnieNom')),
          tbChoix('service', 'Service de soins', 'Tous les services', {for (final r in rows) ..._services(r)},
              etiquette: (s) => s == cleAxeNonRenseigne ? libelleAxeNonRenseigne : s),
        ];
      },
      champsAxes: const ['compagnieNom'],
      retenir: (r, f) => f['service'].isEmpty || _services(r).contains(f['service']),
      resume: (r) => '${r['numero']} — ${r['compagnieNom']} — ${money(r['partAssurance'] as num)}',
      kpis: (rows) {
        final k = assStatsKpis(rows);
        return [
          KpiSigh(libelle: 'CA tiers payant', valeur: money(k.ca), icone: LucideIcons.landmark, ton: TonSigh.navy),
          KpiSigh(libelle: 'Taux de rejet', valeur: k.tauxRejet == null ? '—' : pourcent(k.tauxRejet, 1), icone: LucideIcons.ban, ton: TonSigh.danger, indice: 'sur les relevés'),
          KpiSigh(libelle: 'Délai moyen de règlement', valeur: k.delaiMoyen == null ? '—' : '${nombre(k.delaiMoyen!.round())} j', icone: LucideIcons.hourglass, ton: TonSigh.info),
          KpiSigh(libelle: 'Créances échues', valeur: money(k.echues), icone: LucideIcons.clock, ton: TonSigh.attention),
        ];
      },
      messageVide: 'Aucune facture assurée.',
      triInitial: 'date',
      colonnes: [
        ColonneTableau(cle: 'date', libelle: 'Date', texte: (r) => _date(r['date'])),
        const ColonneTableau(cle: 'numero', libelle: 'Facture'),
        const ColonneTableau(cle: 'compagnieNom', libelle: 'Compagnie'),
        const ColonneTableau(cle: 'service', libelle: 'Service'),
        ColonneTableau(cle: 'partAssurance', libelle: 'Part compagnie', droite: true, texte: (r) => money(r['partAssurance'] as num)),
        ColonneTableau(cle: 'releve', libelle: 'Relevé', texte: (r) => '${r['releveNumero'] ?? '—'}'),
        ColonneTableau(cle: 'rejete', libelle: 'Rejeté', droite: true, texte: (r) => (r['rejete'] as num) == 0 ? '—' : money(r['rejete'] as num)),
        ColonneTableau(cle: 'delaiJours', libelle: 'Délai (j)', droite: true, texte: (r) => r['delaiJours'] == null ? '—' : '${r['delaiJours']}'),
        ColonneTableau(cle: 'echu', libelle: 'Échu', droite: true, texte: (r) => (r['echu'] as num) == 0 ? '—' : money(r['echu'] as num)),
      ],
    );
  }
}
