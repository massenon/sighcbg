import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/service_parametres.dart';
import '../../donnees/magasin.dart';
import '../../donnees/registres_poste.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../m14/commun_m14.dart' show dateFrOuVide, referenceImpression;
import '../m2/cr_commun.dart' show dateHeureDe;
import '../m2/cs_modale.dart' show modaleFormulaire;
import '../m8/bons_decaissement.dart' show saisirBonDecaissement;
import '../pil/filtres_tableau_bord.dart';
import '../pil/liste_filtree.dart';

/// LOGISTIQUE › HYGIÈNE, SÉCURITÉ & ENVIRONNEMENT : « Déchets biomédicaux (DASRI) » (demande du 11/12/2026). Règles : `hygiene/dechets_biomedicaux.dart` du domaine.
///
/// Un BORDEREAU par collecte : service producteur, pesée par type (PCT en boîtes et en kg, mous, anatomiques, chimiques en kg ou en litres), filière.
/// Le stockage est surveillé à 24, 48 et 72 heures (seuils : proposition à valider). Le TRAITEMENT se constate : cycle et température pour l'incinérateur,
/// numéro d'enlèvement pour un prestataire. Les lots d'un prestataire, une fois traités, se règlent par un DÉCOMPTE qui ouvre un bon de décaissement en
/// brouillon : le tarif au kilo est celui que la clinique a convenu, saisi à chaque décompte, jamais inventé. Archiver, jamais supprimer (RG-14).
///
/// Distinct de l'onglet « Opérations d'hygiène » de m10-securite-entretien, qui trace le GESTE de l'agent ; ce registre trace le DÉCHET.

const String colBordereauxDasri = 'bordereauxDasri';

String _t(Object? v) => '${v ?? ''}'.trim();
double _n(Object? v) => v is num ? v.toDouble() : (double.tryParse(_t(v).replaceAll(',', '.')) ?? 0);
String _kg(num v) => '${nombre(v)} kg';
String _refus(RefusHosMat r) => '${r.code} : ${r.motif} ${r.geste}';


List<OptionChamp> _prestataires(Magasin m) => [for (final f in trierPar(m.collection('fournisseurs').actives, (f) => '${f['nom']}')) OptionChamp('${f['code'] ?? f['id']}', '${f['nom']}')];

String _nomPrestataire(Magasin m, String code) => '${m.collection('fournisseurs').actives.where((f) => '${f['code'] ?? f['id']}' == code).firstOrNull?['nom'] ?? code}';

class EcranDechetsBiomedicaux extends StatelessWidget with EcranMaquette {
  const EcranDechetsBiomedicaux({super.key});
  @override
  String get titre => 'Déchets biomédicaux (DASRI)';
  @override
  String get description => 'Bordereaux de collecte des déchets d’activités de soins à risques infectieux : pesées, stockage, traitement et paiement du prestataire.';
  @override
  String get regle => 'Chaque collecte a son bordereau numéroté et pesé. Un déchet stocké plus de 24 heures est signalé, plus de 72 heures en rouge (seuils : proposition à valider). '
      'Le prestataire n’est payé que sur des lots TRAITÉS, par un bon de décaissement dont le tarif au kilo est saisi par la clinique.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      if (c.droit.editer) BoutonSigh(key: const Key('dasri:nouveau'), libelle: 'Nouveau bordereau', icone: LucideIcons.plus, onPressed: () => _saisir(context, c)),
      if (c.droit.editer)
        BoutonSigh(key: const Key('dasri:decompte'), libelle: 'Générer le décompte', icone: LucideIcons.calculator, variante: VarianteBouton.secondaire, onPressed: () => _decompte(context, c)),
    ];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => _saisir(context, c) : null;
  }

  /// Les seuils d'alerte de stockage en vigueur aujourd'hui (réglage daté `rh.dasri.seuilsStockageHeures`, proposition à valider).
  static List<int> seuils(Magasin m) => dasriSeuilsDe(serviceParametres(m, auteur: () => m.utilisateur, horloge: () => m.horloge()).valeur(dasriCleSeuilsStockage, parametreDateIso(m.horloge())));

  static List<Fiche> lignes(ContexteEcran c) {
    final s = seuils(c.magasin);
    return [
      for (final r in c.magasin.collection(colBordereauxDasri).actives)
        {
          ...r,
          'statutCalc': dasriEtat(r),
          'poidsKg': dasriPoidsKg(r),
          'types': dasriTypesPresents(r).join(', '),
          'alerte': dasriNiveauAlerte(r, c.magasin.horloge(), seuils: s),
          'alerteHeures': () {
            final a = dasriNiveauAlerte(r, c.magasin.horloge(), seuils: s);
            return a == 0 ? null : s[a - 1];
          }(),
          'alerteMax': s.length,
        }
    ];
  }

  static List<ChampDef> _champs(Magasin m) => [
        ChampDef(nom: 'service', libelle: 'Service producteur', type: TypeChamp.select, requis: true, recherche: true, sansPreselection: true, options: optionsServices()),
        const ChampDef(nom: 'collecteLe', libelle: 'Collecté le', type: TypeChamp.dateHeure, requis: true, col: ColChamp.tiers),
        const ChampDef(nom: 'collectePar', libelle: 'Collecté par', col: ColChamp.tiers),
        const ChampDef(nom: 'nbBoitesPct', libelle: 'PCT : boîtes', type: TypeChamp.nombre, col: ColChamp.sixieme),
        const ChampDef(nom: 'kgPct', libelle: 'PCT : kg', type: TypeChamp.nombre, col: ColChamp.sixieme),
        const ChampDef(nom: 'kgMous', libelle: 'Mous infectieux : kg', type: TypeChamp.nombre, col: ColChamp.tiers),
        const ChampDef(nom: 'kgAnatomiques', libelle: 'Anatomiques et placentas : kg', type: TypeChamp.nombre, col: ColChamp.tiers),
        const ChampDef(nom: 'qteChimiques', libelle: 'Chimiques et pharmaceutiques', type: TypeChamp.nombre, col: ColChamp.tiers),
        const ChampDef(nom: 'uniteChimiques', libelle: 'Unité des chimiques', type: TypeChamp.select, col: ColChamp.tiers, options: [OptionChamp('kg', 'kg'), OptionChamp('L', 'litres')]),
        ChampDef(nom: 'filiere', libelle: 'Filière', type: TypeChamp.select, requis: true, col: ColChamp.tiers, options: [for (final f in dasriFilieres) OptionChamp(f.code, f.libelle)]),
        ChampDef(nom: 'prestataire', libelle: 'Prestataire (filière prestataire)', type: TypeChamp.select, recherche: true, sansPreselection: true, options: _prestataires(m)),
        const ChampDef(nom: 'observations', libelle: 'Observations', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
      ];

  Future<void> _saisir(BuildContext ctx, ContexteEcran c, {Fiche? existant}) {
    final m = c.magasin;
    final col = m.collection(colBordereauxDasri);
    return modaleFormulaire(ctx,
        titre: existant == null ? 'Nouveau bordereau DASRI' : 'Modifier le bordereau ${existant['numero']}',
        sousTitre: 'Peser chaque type à part. Les boîtes PCT se comptent ET se pèsent ; les chimiques se mesurent en kg ou en litres.',
        champs: _champs(m),
        initial: {
          'collecteLe': m.horloge().toIso8601String(),
          'collectePar': acteur(c).nom,
          'filiere': dasriFiliereIncinerateur,
          'uniteChimiques': 'kg',
          if (existant != null) ...existant,
        },
        libelleOk: 'Enregistrer', valider: (v) {
      final refus = dasriRefusSaisie(v);
      if (refus != null) return _refus(refus);
      final collecte = _t(v['collecteLe']).isEmpty ? m.horloge().toIso8601String() : _t(v['collecteLe']);
      final date = collecte.substring(0, 10);
      final prest = _t(v['filiere']) == dasriFilierePrestataire ? _t(v['prestataire']) : '';
      final donnees = <String, Object?>{
        'date': date,
        'service': _t(v['service']),
        'collecteLe': collecte,
        'collectePar': _t(v['collectePar']),
        for (final ch in const ['nbBoitesPct', 'kgPct', 'kgMous', 'kgAnatomiques', 'qteChimiques']) ch: _n(v[ch]),
        'uniteChimiques': _t(v['uniteChimiques']).isEmpty ? 'kg' : _t(v['uniteChimiques']),
        'filiere': _t(v['filiere']),
        'prestataire': prest,
        'prestataireNom': prest.isEmpty ? '' : _nomPrestataire(m, prest),
        'observations': _t(v['observations']),
      };
      if (existant != null) {
        if (dasriEtat(col.parId(existant['id']) ?? existant) == dasriTraite) return 'DASRI_TRAITE : un bordereau traité ne se modifie plus.';
        col.mettreAJour(existant['id'], {...donnees, 'modifieLe': m.horloge().toIso8601String(), 'modifiePar': acteur(c).nom});
        m.journaliser('Modification d’un bordereau DASRI', 'M10', 'BordereauDasri', '${existant['numero']}', null, donnees);
        return null;
      }
      final ins = col.inserer({
        'numero': RegistresPoste.reference(m, 'rh.bordereaux-dasri', date: date, historique: () => dasriNumeroSuivant(date, col.toutes)),
        ...donnees,
        'saisiPar': acteur(c).nom,
        'saisiLe': m.horloge().toIso8601String(),
      }, prefixe: 'DSR');
      m.journaliser('Bordereau DASRI', 'M10', 'BordereauDasri', '${ins.fiche['numero']}', null, donnees);
      return null;
    });
  }

  Future<void> _traiter(BuildContext ctx, ContexteEcran c, Fiche r) async {
    final m = c.magasin;
    final col = m.collection(colBordereauxDasri);
    final incin = _t(r['filiere']) == dasriFiliereIncinerateur;
    Map<String, Object?>? patch;
    await modaleFormulaire(ctx,
        titre: 'Constater le traitement de ${r['numero']}',
        sousTitre: '${r['service']} — ${_kg(dasriPoidsKg(r))} — ${incin ? 'incinérateur de la clinique' : 'enlèvement par ${r['prestataireNom']}'}',
        champs: [
          const ChampDef(nom: 'traiteLe', libelle: 'Traité le', type: TypeChamp.dateHeure, requis: true, col: ColChamp.tiers),
          if (incin) const ChampDef(nom: 'cycle', libelle: 'N° de cycle', requis: true, col: ColChamp.tiers),
          if (incin) const ChampDef(nom: 'temperature', libelle: 'Température atteinte (°C)', type: TypeChamp.nombre, requis: true, col: ColChamp.tiers),
          if (!incin) const ChampDef(nom: 'numeroEnlevement', libelle: 'N° de bon d’enlèvement', requis: true, col: ColChamp.tiers),
          const ChampDef(nom: 'observationsTraitement', libelle: 'Observations', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
        ],
        initial: {'traiteLe': m.horloge().toIso8601String()},
        libelleOk: 'Constater', valider: (v) {
      final refus = dasriRefusTraitement(col.parId(r['id']) ?? r, v);
      if (refus != null) return _refus(refus);
      patch = {
        'traiteLe': _t(v['traiteLe']).isEmpty ? m.horloge().toIso8601String() : _t(v['traiteLe']),
        'traitePar': acteur(c).nom,
        if (incin) 'cycle': _t(v['cycle']),
        if (incin) 'temperature': _n(v['temperature']),
        if (!incin) 'numeroEnlevement': _t(v['numeroEnlevement']),
        'observationsTraitement': _t(v['observationsTraitement']),
      };
      return null;
    });
    if (patch == null || !ctx.mounted) return;
    final annuler = col.mettreAJour(r['id'], patch!);
    m.journaliser('Traitement d’un bordereau DASRI', 'M10', 'BordereauDasri', '${r['numero']}', {'statut': dasriEtat(r)}, patch);
    ToastsSigh.afficher(ctx, 'Traitement constaté : ${r['numero']}.', type: TypeToast.succes, annuler: annuler);
  }

  /// DÉCOMPTE du prestataire : lots traités non encore payés × tarif au kilo saisi. Ouvre un bon de décaissement en BROUILLON, qui suit son circuit.
  Future<void> _decompte(BuildContext ctx, ContexteEcran c) async {
    final m = c.magasin;
    final col = m.collection(colBordereauxDasri);
    final avecLots = {
      for (final b in col.actives)
        if (dasriLotsAPayer([b], _t(b['prestataire'])).isNotEmpty) _t(b['prestataire'])
    };
    if (avecLots.isEmpty) {
      direRefus(ctx, 'DASRI_DECOMPTE_VIDE', 'Aucun lot traité par un prestataire n’attend de paiement.', 'Constater l’enlèvement des lots d’abord.');
      return;
    }
    DasriDecompte? d;
    String prest = '';
    await modaleFormulaire(ctx,
        titre: 'Générer le décompte d’un prestataire',
        sousTitre: 'Le décompte porte sur les lots TRAITÉS et non encore réglés. Le tarif est celui convenu avec le prestataire : le logiciel ne le propose pas.',
        champs: [
          ChampDef(
              nom: 'prestataire',
              libelle: 'Prestataire',
              type: TypeChamp.select,
              requis: true,
              options: [for (final p in avecLots) OptionChamp(p, '${_nomPrestataire(m, p)} (${dasriLotsAPayer(col.actives, p).length} lot(s))')]),
          const ChampDef(nom: 'tarifKg', libelle: 'Tarif convenu (FCFA par kg)', type: TypeChamp.nombre, requis: true, col: ColChamp.tiers),
        ],
        libelleOk: 'Préparer le bon', valider: (v) {
      final x = dasriDecompte(col.actives, _t(v['prestataire']), v['tarifKg']);
      if (x.refus != null) return _refus(x.refus!);
      d = x.decompte;
      prest = _t(v['prestataire']);
      return null;
    });
    if (d == null || !ctx.mounted) return;
    final f = m.collection('fournisseurs').actives.where((x) => '${x['code'] ?? x['id']}' == prest).firstOrNull;
    await saisirBonDecaissement(ctx, c, initial: {
      'typeBeneficiaire': 'prestataire',
      'beneficiaire': _nomPrestataire(m, prest),
      'contact': '${f?['telephone'] ?? f?['tel'] ?? ''}',
      'identifiantFiscal': '${f?['ifu'] ?? ''}',
      'motif': d!.motif,
      'pieces': d!.lots.map((b) => '${b['numero']}').join(', '),
      'montantHt': '${d!.montantHt}',
      'dasriNumeros': [for (final b in d!.lots) '${b['numero']}'],
    }, apres: (bon) {
      m.journaliser('Décompte DASRI', 'M10', 'BordereauDasri', '${bon['numero']}', null, {'prestataire': prest, 'lots': bon['dasriNumeros'], 'poidsKg': d!.poidsKg});
      if (ctx.mounted) {
        ToastsSigh.afficher(ctx, 'Bon ${bon['numero']} préparé en brouillon : ${money(d!.montantHt)}.',
            type: TypeToast.succes, detail: 'Il suit le circuit des bons de décaissement : visa DAF, approbation DG, caissier.');
      }
    });
  }

  static List<(String, Object?)> _detail(Fiche r) => [
        ('Numéro', r['numero']),
        ('Service producteur', r['service']),
        ('Collecté le', dateHeureDe(r['collecteLe'])),
        ('Collecté par', _t(r['collectePar']).isEmpty ? null : r['collectePar']),
        ('PCT', _n(r['kgPct']) > 0 ? '${nombre(_n(r['nbBoitesPct']))} boîte(s), ${_kg(_n(r['kgPct']))}' : null),
        ('Mous infectieux', _n(r['kgMous']) > 0 ? _kg(_n(r['kgMous'])) : null),
        ('Anatomiques et placentas', _n(r['kgAnatomiques']) > 0 ? _kg(_n(r['kgAnatomiques'])) : null),
        ('Chimiques et pharmaceutiques', _n(r['qteChimiques']) > 0 ? '${nombre(_n(r['qteChimiques']))} ${r['uniteChimiques'] == 'L' ? 'L' : 'kg'}' : null),
        ('Poids total (hors litres)', _kg(dasriPoidsKg(r))),
        ('Filière', dasriLibelleFiliere(_t(r['filiere']))),
        ('Prestataire', _t(r['prestataireNom']).isEmpty ? null : r['prestataireNom']),
        ('Statut', dasriLibelleStatut(dasriEtat(r))),
        ('Traité le', _t(r['traiteLe']).isEmpty ? null : '${dateHeureDe(r['traiteLe'])}, ${r['traitePar'] ?? ''}'),
        ('Cycle / température', _t(r['cycle']).isEmpty ? null : '${r['cycle']} / ${nombre(_n(r['temperature']))} °C'),
        ('N° d’enlèvement', _t(r['numeroEnlevement']).isEmpty ? null : r['numeroEnlevement']),
        ('Réglé par le bon', _t(r['bdNumero']).isEmpty ? null : r['bdNumero']),
        ('Observations', _t(r['observations']).isEmpty ? null : r['observations']),
      ];

  static void imprimer(BuildContext ctx, ContexteEcran c, Fiche r) {
    afficherApercu(
        ctx,
        PieceA4(
          titre: 'Bordereau de suivi des déchets biomédicaux',
          sousTitre: '${r['numero']} du ${dateFrOuVide(r['date'])}',
          reference: referenceImpression(c),
          utilisateur: acteur(c).nom,
          edite: c.aujourdhui,
          blocs: [
            for (final (l, v) in _detail(r))
              if (v != null && '$v'.isNotEmpty) BlocTexte('$l : $v')
          ],
          signatures: const [Signature('Le producteur (service)'), Signature('Le collecteur'), Signature('Le responsable du traitement')],
        ));
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colBordereauxDasri);
    final traiter = gestePeutEcran(c, gesteDasriTraiter);
    return ListeFiltreeSigh(
      nom: 'dechets-biomedicaux',
      collectionArchivage: col,
      titre: 'Bordereaux DASRI',
      ecoute: Listenable.merge([col, m.collection('fournisseurs'), m.collection('secteurs')]),
      lignes: lignes,
      champDate: 'date',
      axes: (c) {
        final rows = lignes(c);
        return [
          tbChoix('service', 'Service', 'Tous les services', {for (final r in rows) _t(r['service'])}.where((x) => x.isNotEmpty).toList()..sort()),
          tbChoix('prestataireNom', 'Prestataire', 'Tous les prestataires', {for (final r in rows) _t(r['prestataireNom'])}.where((x) => x.isNotEmpty).toList()..sort()),
          tbChoix('filiere', 'Filière', 'Toutes les filières', [for (final f in dasriFilieres) f.code], etiquette: dasriLibelleFiliere),
          tbChoix('statutCalc', 'Statut', 'Tous les statuts', [for (final s in dasriStatuts) s.code], etiquette: dasriLibelleStatut),
        ];
      },
      champsAxes: const ['service', 'prestataireNom', 'filiere', 'statutCalc'],
      resume: (r) => '${r['numero']} — ${r['service']} — ${_kg(_n(r['poidsKg']))} — ${dasriLibelleStatut('${r['statutCalc']}')}',
      kpis: (rows) {
        final s = seuils(m);
        final k = dasriIndicateurs(rows, m.horloge(), seuils: s);
        return [
          KpiSigh(libelle: 'Bordereaux', valeur: nombre(k.nb), icone: LucideIcons.clipboardList, ton: TonSigh.info, indice: _kg(k.poidsKg)),
          KpiSigh(libelle: 'En stockage', valeur: nombre(k.enStockage), icone: LucideIcons.archive, ton: TonSigh.info, indice: 'non encore traités'),
          KpiSigh(libelle: 'Stockage dépassé', valeur: nombre(k.alertes), icone: LucideIcons.triangleAlert, ton: k.alertes > 0 ? TonSigh.attention : TonSigh.succes, indice: 'au-delà de ${s.first} h'),
          KpiSigh(libelle: 'Lots à régler', valeur: nombre(k.aPayer), icone: LucideIcons.handCoins, ton: TonSigh.info, indice: 'prestataire, traités'),
        ];
      },
      messageVide: 'Aucun bordereau DASRI.',
      triInitial: 'date',
      colonnes: [
        ColonneTableau(cle: 'date', libelle: 'Date', texte: (r) => dateFrOuVide(r['date'])),
        ColonneTableau(cle: 'numero', libelle: 'N°'),
        ColonneTableau(cle: 'service', libelle: 'Service'),
        ColonneTableau(cle: 'types', libelle: 'Types'),
        ColonneTableau(cle: 'poidsKg', libelle: 'Poids', droite: true, texte: (r) => _kg(_n(r['poidsKg']))),
        ColonneTableau(cle: 'filiere', libelle: 'Filière', texte: (r) => dasriLibelleFiliere(_t(r['filiere']))),
        ColonneTableau(
            cle: 'statutCalc',
            libelle: 'Statut',
            texte: (r) => dasriLibelleStatut('${r['statutCalc']}'),
            rendu: (_, r) {
              final a = (r['alerte'] as int?) ?? 0;
              final lib = dasriLibelleStatut('${r['statutCalc']}');
              if (a == 0) return BadgeSigh(lib, ton: r['statutCalc'] == dasriTraite ? TonSigh.succes : TonSigh.info);
              return BadgeSigh('$lib, plus de ${r['alerteHeures']} h', ton: a >= ((r['alerteMax'] as int?) ?? 3) ? TonSigh.danger : TonSigh.attention);
            }),
        ColonneTableau(cle: 'bdNumero', libelle: 'Bon', texte: (r) => _t(r['bdNumero']).isEmpty ? '—' : '${r['bdNumero']}'),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(key: Key('dasri:voir:${r['id']}'), icone: LucideIcons.eye, libelle: 'Voir', onPressed: () => afficherTiroir<void>(ctx, titre: '${r['numero']}', corps: DescListeSigh(_detail(r)))),
        if (c.droit.editer && r['statutCalc'] != dasriTraite)
          BoutonIcone(key: Key('dasri:modifier:${r['id']}'), icone: LucideIcons.pencil, libelle: 'Modifier', onPressed: () => _saisir(ctx, c, existant: r)),
        if (traiter && r['statutCalc'] != dasriTraite)
          BoutonIcone(key: Key('dasri:traiter:${r['id']}'), icone: LucideIcons.flame, libelle: 'Constater le traitement', onPressed: () => _traiter(ctx, c, r)),
        if (peutImprimerTableau(c)) BoutonIcone(key: Key('dasri:imprimer:${r['id']}'), icone: LucideIcons.printer, libelle: 'Imprimer le bordereau', onPressed: () => imprimer(ctx, c, r)),
        ...boutonArchiverSigh(ctx, c, col, r, cle: 'dasri'),
      ],
    );
  }
}
