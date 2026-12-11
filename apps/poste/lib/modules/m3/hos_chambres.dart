import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/chambres_poste.dart';
import '../../donnees/magasin.dart';
import '../../donnees/prix_chambre_poste.dart';
import '../../donnees/tarifs_poste.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../cfg/tarifs_ecran.dart' show tarifsDeLEcran;
import '../m6/stock_commun.dart' show cellule, dateFiche;
import 'hos_etat_lits_vue.dart' show boutonsMaintenanceChambre;

/// `m3-chambres` — « Chambres & lits » : référentiel des lits (nomenclature A1 LIT1), tarif journalier par catégorie et occupation, qui découle
/// des admissions. Les chambres et les lits se créent, se modifient et s'archivent ICI (Direction, 01/12/2026) ; « Plan des lits », les admissions et le pilotage suivent aussitôt
/// ([ChambresPoste]). Un lit occupé ne s'archive pas : le refus se nomme. Les règles (lits, types, occupation) sont dans `packages/domaine/lib/src/hospitalisation`.
class EcranChambres extends StatelessWidget with EcranMaquette {
  const EcranChambres({super.key});

  @override
  String get titre => 'Chambres & lits';

  @override
  String get description =>
      'Référentiel des chambres, nomenclature des lits et tarification journalière par catégorie.';

  @override
  String get regle => '';

  static List<Fiche> lignes(Iterable<Fiche> admissions, {Map<String, num> tarifs = const {}}) => [
        for (final l in hosTousLits())
          () {
            final adm = hosLitOccupePar(l.label, admissions);
            final tarif = tarifs[l.chambre.type];
            return <String, Object?>{
              'id': l.label.replaceAll(' ', '_'),
              'code': l.label,
              'chambre': l.chambre.code,
              'aile': l.chambre.aile,
              'type': l.chambre.type,
              'tarif': tarif,
              'statut': adm != null ? 'occupe' : 'libre',
              'occupant': adm?['patient'],
              'depuis': adm?['dateEntree'],
            };
          }()
      ];

  static void imprimer(BuildContext context, List<Fiche> rows) {
    final c = ContexteEcran.of(context);
    final occ = rows.where((r) => r['statut'] == 'occupe').length;
    afficherApercu(
        context,
        PieceA4(
            titre: 'Plan d’occupation des lits',
            sousTitre: 'Situation au ${dateFR(c.aujourdhui)}',
            cartouche: [
              ('Capacité', '${nombre(rows.length)} lits'),
              ('Occupés', nombre(occ)),
              ('Libres', nombre(rows.length - occ)),
              ('Taux d’occupation', pourcent(occ / rows.length * 100, 1)),
            ],
            tableaux: [
              TableauEtat(colonnes: [
                ColonneEtat(libelle: 'Lit', valeur: (r) => r['code']),
                ColonneEtat(libelle: 'Chambre', valeur: (r) => r['chambre']),
                ColonneEtat(libelle: 'Aile', valeur: (r) => r['aile']),
                ColonneEtat(
                    libelle: 'Catégorie',
                    valeur: (r) => hosLibelleTypeChambre(r['type'])),
                ColonneEtat(
                    libelle: 'État',
                    valeur: (r) => r['statut'] == 'occupe' ? 'Occupé' : 'Libre'),
                ColonneEtat(libelle: 'Occupant', valeur: (r) => r['occupant'] ?? ''),
              ], lignes: rows),
            ],
            signatures: const [Signature('Le Surveillant Général', qualite: PaiQualite.surveillant)],
            reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
            utilisateur: acteur(c).nom,
            edite: c.aujourdhui));
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    ChambresPoste.assurer(c.magasin);
    final col = c.magasin.collection('admissions');
    return ListenableBuilder(
      listenable: Listenable.merge([col, c.magasin.collection(ChambresPoste.colChambres), c.magasin.collection(ChambresPoste.colLits)]),
      builder: (context, _) {
        hosPoserChambres(ChambresPoste.lire(c.magasin));
        // T12 : la journée vient du référentiel de prix, au prix en vigueur aujourd'hui.
        final tarifs = TarifsPoste.tarifsJournee(c.magasin, aujourdhui: c.aujourdhui);
        final rows = lignes(col.actives, tarifs: tarifs);
        // F11 (VD-22, 09/12/2026) : les lits de type « observation » paraissent au référentiel (la clinique crée ses places), hors du plan et des KPI d'hospitalisation.
        final enObs = {for (final o in c.magasin.collection('observations').actives) if (hosObservationEnCours(o) && '${o['lit'] ?? ''}'.isNotEmpty) '${o['lit']}'};
        final lignesTableau = [
          for (final r in rows) {...r, 'typeLit': hosTypeLitHospitalisation},
          for (final l in ChambresPoste.litsObservation(c.magasin))
            () {
              final ch = ChambresPoste.chambre(c.magasin, '${l['chambre']}');
              return <String, Object?>{
                'id': '${l['code']}'.replaceAll(' ', '_'),
                'code': l['code'],
                'chambre': l['chambre'],
                'aile': ch?['aile'],
                'type': ch?['type'],
                'typeLit': hosTypeLitObservation,
                'tarif': null,
                'statut': enObs.contains('${l['code']}') ? 'occupe' : 'libre',
              };
            }(),
        ];
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          KpiGrilleSigh(kpis: [
            for (final t in hosTypesChambre)
              () {
                final l = rows.where((r) => r['type'] == t.id);
                final occ = l.where((r) => r['statut'] == 'occupe').length;
                return KpiSigh(
                    libelle: 'Lits ${t.label}',
                    valeur: nombre(l.length),
                    icone: LucideIcons.bed,
                    ton: t.id == 'vvip'
                        ? TonSigh.navy
                        : (t.id == 'vip' ? TonSigh.info : TonSigh.neutre),
                    indice: '${tarifs[t.id] == null ? 'Prix de journée à valider' : '${money(tarifs[t.id])} / jour'} — $occ occupé(s)');
              }(),
            KpiSigh(
                libelle: 'Capacité totale',
                valeur: nombre(rows.length),
                icone: LucideIcons.building,
                ton: TonSigh.succes),
          ]),
          const SizedBox(height: 16),
          TableauSigh(
            // Même chemin que la commande de ligne : ChambresPoste.archiverLit, qui refuse un lit occupé (refus nommé, rien n'est écrit pour ce lit).
            archivage: ArchivageLot(
                droit: c.droit.editer,
                entite: 'lit',
                archiver: (f, motif) {
                  final refus = ChambresPoste.archiverLit(c.magasin, '${f['code']}');
                  if (refus != null) throw RefusArchivageLigne(RefusArchivage(code: 'LIT_OCCUPE', motif: refus, geste: 'Archiver le lit après la sortie du patient ou son transfert.'));
                  return null;
                }),
            titre: 'Référentiel des lits',
            lignes: lignesTableau,
            taillePage: 20,
            nomExport: 'chambres-lits',
            filtres: [
              FiltreTableau(nom: 'type', libelle: 'Catégorie', options: [
                for (final t in hosTypesChambre) OptionChamp(t.id, t.label)
              ]),
              const FiltreTableau(nom: 'statut', libelle: 'État', options: [
                OptionChamp('libre', 'Libre'),
                OptionChamp('occupe', 'Occupé')
              ]),
            ],
            colonnes: [
              ColonneTableau(
                  cle: 'code',
                  libelle: 'Lit',
                  sansCoupure: true,
                  rendu: (_, r) => cellule('${r['code']}',
                      poids: FontWeight.w600)),
              const ColonneTableau(cle: 'chambre', libelle: 'Chambre'),
              const ColonneTableau(cle: 'aile', libelle: 'Aile / service'),
              // F11 (VD-22, 09/12/2026) : le TYPE du lit (hospitalisation ou observation), réglable par lit.
              ColonneTableau(
                  cle: 'typeLit',
                  libelle: 'Type de lit',
                  texte: (r) => hosTypesLit.firstWhere((x) => x.$1 == r['typeLit'], orElse: () => hosTypesLit.first).$2,
                  rendu: (_, r) => BadgeSigh(hosTypesLit.firstWhere((x) => x.$1 == r['typeLit'], orElse: () => hosTypesLit.first).$2,
                      ton: r['typeLit'] == hosTypeLitObservation ? TonSigh.info : TonSigh.neutre)),
              ColonneTableau(
                  cle: 'type',
                  libelle: 'Catégorie',
                  texte: (r) => hosLibelleTypeChambre(r['type']),
                  rendu: (_, r) => BadgeSigh(hosLibelleTypeChambre(r['type']),
                      ton: r['type'] == 'standard' ? TonSigh.neutre : TonSigh.navy)),
              ColonneTableau(
                  cle: 'tarif',
                  libelle: 'Tarif / jour',
                  droite: true,
                  texte: (r) => moneyOu(r['tarif'], '—', false),
                  rendu: (_, r) => cellule(moneyOu(r['tarif'], '—', false),
                      droite: true)),
              ColonneTableau(
                  cle: 'statut',
                  libelle: 'État',
                  texte: (r) => r['statut'] == 'occupe' ? 'Occupé' : 'Libre',
                  rendu: (_, r) => statutBadge(r['statut'])),
              ColonneTableau(
                  cle: 'occupant',
                  libelle: 'Occupant',
                  rendu: (_, r) => cellule('${r['occupant'] ?? '—'}')),
              ColonneTableau(
                  cle: 'depuis',
                  libelle: 'Depuis',
                  texte: (r) => dateFiche(r['depuis']),
                  rendu: (_, r) => cellule(
                      r['depuis'] == null ? '—' : dateFiche(r['depuis']))),
            ],
            actionsLigne: !c.droit.editer
                ? null
                : (ctx, r) => [
                      BoutonIcone(key: Key('chambres:modifier:${r['chambre']}'), icone: LucideIcons.pencil, libelle: 'Modifier la chambre ${r['chambre']}', onPressed: () => _modaleChambre(ctx, c, '${r['chambre']}')),
                      BoutonIcone(key: Key('chambres:ajouter-lit:${r['chambre']}'), icone: LucideIcons.plus, libelle: 'Ajouter un lit à la chambre ${r['chambre']}', onPressed: () {
                        final lit = ChambresPoste.ajouterLit(c.magasin, '${r['chambre']}');
                        ToastsSigh.afficher(ctx, 'Lit $lit ajouté.', type: TypeToast.succes, detail: 'Il paraît aussitôt au plan des lits.');
                      }),
                      BoutonIcone(key: Key('chambres:archiver-lit:${r['code']}'), icone: LucideIcons.archive, libelle: 'Archiver le lit ${r['code']}', onPressed: () => _archiverLit(ctx, c, '${r['code']}')),
                      // F11 : passer le lit en observation, ou le rendre à l'hospitalisation (refusé tant qu'il est occupé).
                      BoutonIcone(
                          key: Key('chambres:type-lit:${r['code']}'),
                          icone: r['typeLit'] == hosTypeLitObservation ? LucideIcons.bedDouble : LucideIcons.eye,
                          libelle: r['typeLit'] == hosTypeLitObservation ? 'Rendre le lit ${r['code']} à l’hospitalisation' : 'Passer le lit ${r['code']} en lit d’observation',
                          onPressed: () {
                            final vers = r['typeLit'] == hosTypeLitObservation ? hosTypeLitHospitalisation : hosTypeLitObservation;
                            final refus = ChambresPoste.changerTypeLit(c.magasin, '${r['code']}', vers);
                            ToastsSigh.afficher(ctx, refus ?? (vers == hosTypeLitObservation ? 'Lit ${r['code']} passé en lit d’observation.' : 'Lit ${r['code']} rendu à l’hospitalisation.'),
                                type: refus == null ? TypeToast.succes : TypeToast.erreur,
                                detail: refus == null ? (vers == hosTypeLitObservation ? 'Il est proposé par « Mise en observation » et sort du plan des lits.' : 'Il revient au plan des lits.') : null);
                          }),
                      // Maintenance AU NIVEAU DE LA CHAMBRE (06/12/2026) : tous ses lits hors service d'un geste, ou remis en service.
                      for (final ch in ChambresPoste.lire(c.magasin).where((x) => x.code == '${r['chambre']}')) ...boutonsMaintenanceChambre(ctx, c, ch),
                    ],
            actions: [
              if (c.droit.editer)
                BoutonSigh(
                    key: const Key('chambres:nouvelle'),
                    libelle: 'Nouvelle chambre',
                    icone: LucideIcons.plus,
                    taille: TailleBouton.sm,
                    onPressed: () => _modaleChambre(context, c, null)),
              BoutonSigh(
                  libelle: 'Imprimer le plan',
                  icone: LucideIcons.printer,
                  taille: TailleBouton.sm,
                  variante: VarianteBouton.secondaire,
                  onPressed: () => imprimer(context, rows)),
            ],
          ),
        ]);
      },
    );
  }
}

void _archiverLit(BuildContext ctx, ContexteEcran c, String lit) {
  final refus = ChambresPoste.archiverLit(c.magasin, lit);
  if (refus != null) {
    ToastsSigh.afficher(ctx, 'Archivage refusé.', type: TypeToast.erreur, detail: refus, duree: const Duration(seconds: 10));
    return;
  }
  ToastsSigh.afficher(ctx, 'Lit $lit archivé.', type: TypeToast.succes, detail: 'Il disparaît du plan des lits ; la Corbeille le restaure.');
}

/// Création (`code == null`) ou modification d'une chambre : service, catégorie et, à la création, le nombre de lits. Le code ne change plus une fois la chambre créée (les admissions le citent).
void _modaleChambre(BuildContext ctx, ContexteEcran c, String? code) {
  final existante = code == null ? null : ChambresPoste.chambre(c.magasin, code);
  final services = {for (final ch in c.magasin.collection(ChambresPoste.colChambres).actives) '${ch['aile']}'}.toList()..sort();
  Map<String, String> prixInitial() {
    if (existante == null) return const {};
    final p = PrixChambrePoste.prixDuJour(c.magasin, '${existante['type']}', c.aujourdhui);
    if (p == null) return const {};
    return {'prixNA': '${p.na}', if (p.pa != p.na) 'prixA': '${p.pa}'};
  }

  /// Pose le prix saisi (une version AJOUTÉE) et dit le refus du moteur, le cas échéant. Vide : rien à poser, l'identité de la journée est seulement ouverte « à valider ».
  void poserPrix(BuildContext ctx, Map<String, Object?> v) {
    final type = '${v['type']}';
    num? lire(Object? x) => num.tryParse('${x ?? ''}'.trim().replaceAll(' ', '').replaceAll(',', '.'));
    final na = lire(v['prixNA']), a = lire(v['prixA']);
    if (na == null) {
      if ('${v['prixNA'] ?? ''}'.trim().isEmpty) PrixChambrePoste.assurerJournees(c.magasin);
      return;
    }
    final refus = PrixChambrePoste.poserPrix(tarifsDeLEcran(c), c.magasin, type: type, prixNonAssure: na, prixAssure: a, jour: c.aujourdhui);
    if (refus != null) ToastsSigh.afficher(ctx, 'Prix de la journée non enregistré.', type: TypeToast.erreur, detail: refus, duree: const Duration(seconds: 10));
  }

  final form = ControleurFormulaire([
    // À la création, le code est SAISISSABLE (un code court, par exemple « E1 ») ; une fois la chambre créée il ne change plus (les admissions le citent).
    ChampDef(nom: 'code', libelle: 'Code de la chambre', requis: true, col: ColChamp.demi, indicatif: existante == null ? 'Ex. E1' : null, lectureSeule: existante != null),
    ChampDef(nom: 'type', libelle: 'Catégorie', type: TypeChamp.select, requis: true, col: ColChamp.demi, options: [for (final t in hosTypesChambre) OptionChamp(t.id, t.label)]),
    ChampDef(nom: 'aile', libelle: 'Aile / service', requis: true, col: ColChamp.demi, indicatif: services.isEmpty ? 'Aile A — Médecine' : services.first),
    if (existante == null) const ChampDef(nom: 'lits', libelle: 'Nombre de lits', type: TypeChamp.nombre, requis: true, col: ColChamp.demi),
    // LE PRIX DE LA JOURNÉE (Direction, 02/12/2026) : celui de la catégorie de la chambre, dans le référentiel de prix unique (« Tarifs et prix »). Une modification AJOUTE une version datée.
    const ChampDef(
        nom: 'prixNA',
        libelle: 'Prix de la journée (FCFA)',
        type: TypeChamp.nombre,
        col: ColChamp.demi,
        indicatif: 'à valider',
        aide: 'Patient non assuré. Prix de la catégorie : il vaut pour toutes ses chambres. Vide : « à valider ».'),
    const ChampDef(
        nom: 'prixA',
        libelle: 'Prix de la journée assuré (FCFA)',
        type: TypeChamp.nombre,
        col: ColChamp.demi,
        indicatif: 'même prix',
        aide: 'Patient assuré. Vide : le même prix que le non assuré.'),
  ], {
    if (existante != null) ...{'code': '${existante['code']}', 'type': '${existante['type']}', 'aile': '${existante['aile']}'} else 'lits': '1',
    ...prixInitial(),
  });
  afficherModale<void>(ctx,
      titre: existante == null ? 'Nouvelle chambre' : 'Chambre ${existante['code']}',
      sousTitre: existante == null ? 'Ses lits se créent avec elle (A1 LIT1, A1 LIT2…)' : 'Le code ne change plus : les admissions le citent',
      corps: FormulaireSigh(controleur: form),
      pied: (fermer) => [
            if (existante != null)
              BoutonSigh(
                  key: const Key('chambres:archiver-chambre'),
                  libelle: 'Archiver la chambre',
                  icone: LucideIcons.archive,
                  variante: VarianteBouton.secondaire,
                  onPressed: () {
                    final refus = ChambresPoste.archiverChambre(c.magasin, '${existante['code']}');
                    if (refus != null) {
                      ToastsSigh.afficher(ctx, 'Archivage refusé.', type: TypeToast.erreur, detail: refus, duree: const Duration(seconds: 10));
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Chambre ${existante['code']} archivée.', type: TypeToast.succes, detail: 'Elle et ses lits disparaissent du plan ; la Corbeille les restaure.');
                  }),
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('chambres:valider'),
                libelle: existante == null ? 'Créer la chambre' : 'Enregistrer',
                onPressed: () {
                  final v = form.valider();
                  if (v == null) return;
                  if (existante == null) {
                    final refus = ChambresPoste.creerChambre(c.magasin, code: '${v['code']}', aile: '${v['aile']}', type: '${v['type']}', lits: int.tryParse('${v['lits']}'.trim()) ?? 0);
                    if (refus != null) {
                      ToastsSigh.afficher(ctx, 'Chambre refusée.', type: TypeToast.erreur, detail: refus, duree: const Duration(seconds: 10));
                      return;
                    }
                    poserPrix(ctx, v);
                    fermer();
                    ToastsSigh.afficher(ctx, 'Chambre ${'${v['code']}'.trim()} créée.', type: TypeToast.succes, detail: 'Ses lits paraissent aussitôt au plan des lits et aux admissions.');
                  } else {
                    ChambresPoste.modifierChambre(c.magasin, '${existante['code']}', aile: '${v['aile']}', type: '${v['type']}');
                    poserPrix(ctx, v);
                    fermer();
                    ToastsSigh.afficher(ctx, 'Chambre ${existante['code']} enregistrée.', type: TypeToast.succes);
                  }
                }),
          ]);
}
