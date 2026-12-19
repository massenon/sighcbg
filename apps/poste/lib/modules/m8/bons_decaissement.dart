import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../donnees/parametres_aib.dart';
import '../../donnees/registres_poste.dart';
import '../../donnees/session_caisse_poste.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../m14/commun_m14.dart' show dateFrOuVide, referenceImpression;
import '../m2/cr_commun.dart' show dateHeureDe;
import '../m2/cs_modale.dart' show modaleFormulaire;
import '../pil/filtres_tableau_bord.dart';
import '../pil/liste_filtree.dart';

/// FINANCES › CAISSE : « Bons de décaissement » (demande du 11/12/2026). Règles : `caisse_ecrans/bons_decaissement.dart` du domaine.
///
/// Circuit : l'émetteur saisit et soumet, la DAF vise, la DG approuve, le caissier décaisse. Chaque visa est un GESTE RÉSERVÉ (rôles par défaut : proposition
/// à valider). Le décaissement en espèces passe par la session de caisse OUVERTE (plafond du caissier, mouvement du tiroir, écriture caisse / charge du net) ;
/// l'AIB retenue fait l'objet d'une écriture à part, en brouillon. Hors espèces, l'écriture complète (charge / trésorerie / AIB) naît en brouillon.
/// Archiver, jamais supprimer (RG-14). Les signatures restent sur le bon imprimé, à la main.

const String colBonsDecaissement = 'bonsDecaissement';

String _refus(RefusHosMat r) => '${r.code} : ${r.motif} ${r.geste}';
String _m(Object? v) => v is num ? money(v) : (num.tryParse('${v ?? ''}') == null ? '—' : money(num.parse('$v')));
String _t(Object? v) => '${v ?? ''}'.trim();

/// Le taux général d'AIB des prestations à la [date] (paramètre de la clinique).
double tauxAibPrestations(Magasin m, DateTime date) =>
    aibTauxGeneralA(m.collection(parCollectionParametres).toutes, aibCleTauxPrestations, iso(date)).toDouble();

/// Les comptes du plan qu'un bon peut imputer : charges (classe 6) et immobilisations (classe 2).
List<OptionChamp> optionsComptesBd(Magasin m) => [
      for (final x in trierPar(m.collection('comptes').actives, (x) => '${x['num']}'))
        if ('${x['num']}'.length >= 6 && ('${x['num']}'.startsWith('6') || '${x['num']}'.startsWith('2'))) OptionChamp('${x['num']}', '${x['num']} — ${x['libelle'] ?? ''}')
    ];

/// SAISIR un bon (création, ou modification tant qu'aucun visa n'est posé). [initial] pré-remplit (décompte DASRI : prestataire, montant, lots).
Future<void> saisirBonDecaissement(BuildContext ctx, ContexteEcran c, {Fiche? existant, Map<String, Object?> initial = const {}, void Function(Fiche bon)? apres}) {
  final m = c.magasin;
  final taux = tauxAibPrestations(m, c.aujourdhui);
  final type0 = _t(existant?['typeBeneficiaire'] ?? initial['typeBeneficiaire']);
  return modaleFormulaire(ctx,
      titre: existant == null ? 'Nouveau bon de décaissement' : 'Modifier le bon ${existant['numero']}',
      sousTitre: 'Le bon part en brouillon : rien ne sort de la caisse avant le visa DAF, l’approbation DG et le geste du caissier. '
          'Taux d’AIB proposé pour un fournisseur ou un prestataire : ${nombre(taux)} %, modifiable. Jamais d’AIB sur un patient.',
      champs: [
        ChampDef(
            nom: 'typeBeneficiaire',
            libelle: 'Type de bénéficiaire',
            type: TypeChamp.select,
            requis: true,
            sansPreselection: true,
            options: [for (final b in bdBeneficiaires) OptionChamp(b.code, b.libelle)]),
        const ChampDef(nom: 'beneficiaire', libelle: 'Nom du bénéficiaire', requis: true),
        const ChampDef(nom: 'contact', libelle: 'Contact (téléphone)', col: ColChamp.tiers),
        const ChampDef(nom: 'identifiantFiscal', libelle: 'IFU / RCCM du bénéficiaire', col: ColChamp.tiers),
        const ChampDef(nom: 'date', libelle: 'Date du bon', type: TypeChamp.date, requis: true, col: ColChamp.tiers),
        const ChampDef(nom: 'motif', libelle: 'Motif de la dépense', type: TypeChamp.textarea, requis: true, lignes: 2, col: ColChamp.plein),
        const ChampDef(nom: 'pieces', libelle: 'Pièces justificatives (références)', col: ColChamp.plein),
        const ChampDef(nom: 'montantHt', libelle: 'Montant HT (FCFA)', type: TypeChamp.nombre, requis: true, col: ColChamp.tiers),
        const ChampDef(nom: 'tauxAib', libelle: 'Taux d’AIB (%)', type: TypeChamp.nombre, col: ColChamp.tiers),
        ChampDef(nom: 'compteCharge', libelle: 'Compte imputé', type: TypeChamp.select, requis: true, recherche: true, sansPreselection: true, options: optionsComptesBd(m)),
        ChampDef(
            nom: 'centreCout',
            libelle: 'Centre de coût',
            type: TypeChamp.select,
            sansPreselection: true,
            options: [for (final x in m.collection('centresCouts').actives) OptionChamp('${x['code']}', '${x['libelle'] ?? x['code']}')]),
        ChampDef(nom: 'journal', libelle: 'Journal de sortie', type: TypeChamp.select, requis: true, options: [for (final j in bdJournaux) OptionChamp(j.code, j.libelle)]),
        ChampDef(nom: 'mode', libelle: 'Mode de paiement', type: TypeChamp.select, requis: true, options: [for (final x in bdModes) OptionChamp(x.code, x.libelle)]),
      ],
      initial: {
        'date': iso(c.aujourdhui),
        'journal': 'caisse_principale',
        'mode': 'especes',
        'tauxAib': '${bdTauxAibParDefaut(type0, taux)}',
        ...initial,
        if (existant != null) ...existant,
      },
      libelleOk: existant == null ? 'Enregistrer le brouillon' : 'Enregistrer',
      valider: (v) {
        final type = _t(v['typeBeneficiaire']);
        final refus = bdRefusSaisie(
            typeBeneficiaire: type,
            beneficiaire: _t(v['beneficiaire']),
            motif: _t(v['motif']),
            montantHt: v['montantHt'],
            tauxAib: v['tauxAib'],
            compteCharge: _t(v['compteCharge']),
            journal: _t(v['journal']),
            mode: _t(v['mode']));
        if (refus != null) return _refus(refus);
        final mt = bdMontants(montantHt: v['montantHt'], tauxAib: v['tauxAib'], typeBeneficiaire: type);
        final col = m.collection(colBonsDecaissement);
        final date = _t(v['date']).isEmpty ? iso(c.aujourdhui) : _t(v['date']).substring(0, 10);
        final centre = m.collection('centresCouts').actives.where((x) => '${x['code']}' == _t(v['centreCout'])).firstOrNull;
        final donnees = <String, Object?>{
          'date': date,
          'typeBeneficiaire': type,
          'beneficiaire': _t(v['beneficiaire']),
          'contact': _t(v['contact']),
          'identifiantFiscal': _t(v['identifiantFiscal']),
          'motif': _t(v['motif']),
          'pieces': _t(v['pieces']),
          'montantHt': mt.ht,
          'tauxAib': mt.taux,
          'aib': mt.aib,
          'net': mt.net,
          'netEnLettres': mt.netEnLettres,
          'compteCharge': _t(v['compteCharge']),
          'compteChargeLibelle': cpaCompteLibelle(_t(v['compteCharge'])),
          'centreCout': _t(v['centreCout']),
          'centreCoutLibelle': '${centre?['libelle'] ?? ''}',
          'journal': _t(v['journal']),
          'mode': _t(v['mode']),
        };
        if (existant != null) {
          if (!bdModifiable(col.parId(existant['id']) ?? existant)) return 'BD_VISE : un bon visé ne se modifie plus. Annuler le bon et en saisir un autre.';
          col.mettreAJour(existant['id'], {...donnees, 'modifieLe': c.aujourdhui.toIso8601String(), 'modifiePar': acteur(c).nom});
          m.journaliser('Modification d’un bon de décaissement', 'M8', 'BonDecaissement', '${existant['numero']}', null, donnees);
          return null;
        }
        final ins = col.inserer({
          'numero': RegistresPoste.reference(m, 'caisse.bons-decaissement', date: date, historique: () => bdNumeroSuivant(date, col.toutes)),
          ...donnees,
          if (initial['dasriNumeros'] is List) 'dasriNumeros': initial['dasriNumeros'],
          'etat': bdBrouillon,
          'emisLe': c.aujourdhui.toIso8601String(),
          'emisPar': acteur(c).nom,
        }, prefixe: 'BDC');
        m.journaliser('Émission d’un bon de décaissement', 'M8', 'BonDecaissement', '${ins.fiche['numero']}', null, donnees);
        apres?.call(ins.fiche);
        return null;
      });
}

class EcranBonsDecaissement extends StatelessWidget with EcranMaquette {
  const EcranBonsDecaissement({super.key});
  @override
  String get titre => 'Bons de décaissement';
  @override
  String get description => 'Toute sortie de fonds hors facture : saisie, visa DAF, approbation DG, décaissement par le caissier, avec l’AIB retenue et l’écriture comptable.';
  @override
  String get regle =>
      'Un bon ne se décaisse qu’approuvé par la Direction générale, dans l’ordre émetteur, DAF, DG, caissier. En espèces, le net ne dépasse pas le plafond du caissier et sort '
      'de sa session ouverte. L’écriture naît en brouillon, équilibrée. Rôles des visas : proposition à valider.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [if (c.droit.editer) BoutonSigh(key: const Key('bd:nouveau'), libelle: 'Nouveau bon', icone: LucideIcons.plus, onPressed: () => saisirBonDecaissement(context, c))];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => saisirBonDecaissement(context, c) : null;
  }

  static List<Fiche> lignes(ContexteEcran c) => [for (final r in c.magasin.collection(colBonsDecaissement).actives) {...r, 'etat': bdEtat(r)}];

  /// Le geste [action] est-il offert à ce poste sur ce bon ?
  static bool peut(ContexteEcran c, Fiche r, String action) {
    final g = bdGesteRequis(bdEtat(r), action);
    return g == null ? c.droit.editer : gestePeutEcran(c, g);
  }

  static const Map<String, ({String champLe, String champPar, String libelle})> _traces = {
    bdActionSoumettre: (champLe: 'soumisLe', champPar: 'soumisPar', libelle: 'Soumission'),
    bdActionViser: (champLe: 'viseLe', champPar: 'visePar', libelle: 'Visa DAF'),
    bdActionApprouver: (champLe: 'approuveLe', champPar: 'approuvePar', libelle: 'Approbation DG'),
    bdActionRejeter: (champLe: 'rejeteLe', champPar: 'rejetePar', libelle: 'Rejet'),
    bdActionAnnuler: (champLe: 'annuleLe', champPar: 'annulePar', libelle: 'Annulation'),
  };

  /// Un geste du circuit SANS mouvement de fonds (soumettre, viser, approuver, rejeter, annuler).
  Future<void> _geste(BuildContext ctx, ContexteEcran c, Fiche r, String action) async {
    final col = c.magasin.collection(colBonsDecaissement);
    final trace = _traces[action]!;
    String motif = '';
    if (action == bdActionRejeter || action == bdActionAnnuler) {
      await modaleFormulaire(ctx,
          titre: '${trace.libelle} du bon ${r['numero']}',
          sousTitre: '${r['beneficiaire']} — net ${_m(r['net'])}',
          champs: const [ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.textarea, requis: true, lignes: 2, col: ColChamp.plein)],
          libelleOk: trace.libelle,
          valider: (v) {
            final x = bdTransition(col.parId(r['id'])!, action, motif: _t(v['motif']));
            if (x.refus != null) return _refus(x.refus!);
            motif = _t(v['motif']);
            return null;
          });
      if (motif.isEmpty) return;
    } else {
      final ok = await confirmerSigh(ctx,
          titre: '${trace.libelle} du bon ${r['numero']} ?', message: '${r['beneficiaire']} — ${r['motif']} — net ${_m(r['net'])}.', libelleOk: trace.libelle);
      if (!ok || !ctx.mounted) return;
    }
    final courant = col.parId(r['id'])!;
    final x = bdTransition(courant, action, motif: motif);
    if (x.refus != null) {
      if (ctx.mounted) direRefus(ctx, x.refus!.code, x.refus!.motif, x.refus!.geste);
      return;
    }
    final patch = {'etat': x.etat, trace.champLe: c.aujourdhui.toIso8601String(), trace.champPar: acteur(c).nom, if (motif.isNotEmpty) '${action}Motif': motif};
    final annuler = col.mettreAJour(r['id'], patch);
    c.magasin.journaliser('${trace.libelle} d’un bon de décaissement', 'M8', 'BonDecaissement', '${r['numero']}', {'etat': bdEtat(courant)}, patch);
    if (ctx.mounted) ToastsSigh.afficher(ctx, '${trace.libelle} enregistré : ${r['numero']} est ${bdLibelleEtat(x.etat!).toLowerCase()}.', type: TypeToast.succes, annuler: annuler);
  }

  /// DÉCAISSER : espèces par la session de caisse ouverte ; autre mode par le compte de trésorerie choisi. Les lots DASRI réglés par ce bon reçoivent son numéro.
  Future<void> _decaisser(BuildContext ctx, ContexteEcran c, Fiche r) async {
    final m = c.magasin;
    final col = m.collection(colBonsDecaissement);
    final especes = _t(r['mode']) == 'especes';
    final tresoreries = [for (final b in m.collection('banques').actives) if (_t(b['nature']) != 'caisse') b];
    String? tresorerieId;
    if (especes) {
      final ok = await confirmerSigh(ctx,
          titre: 'Décaisser ${r['numero']} en espèces ?',
          message: '${_m(r['net'])} sortent de votre session de caisse pour ${r['beneficiaire']} (${r['netEnLettres'] ?? ''}).',
          libelleOk: 'Décaisser');
      if (!ok || !ctx.mounted) return;
    } else {
      if (tresoreries.isEmpty) {
        direRefus(ctx, 'BD_TRESORERIE', 'Aucun compte de banque ou de mobile money n’est déclaré.', 'Déclarer le compte au référentiel des banques.');
        return;
      }
      await modaleFormulaire(ctx,
          titre: 'Décaisser ${r['numero']}',
          sousTitre: '${bdLibelle(bdModes, _t(r['mode']))} — net ${_m(r['net'])} à ${r['beneficiaire']}',
          champs: [
            ChampDef(
                nom: 'tresorerie',
                libelle: 'Compte de sortie',
                type: TypeChamp.select,
                requis: true,
                options: [for (final b in tresoreries) OptionChamp('${b['id']}', '${b['intitule']} (${b['compteComptable']})')]),
          ],
          libelleOk: 'Décaisser',
          valider: (v) {
            tresorerieId = _t(v['tresorerie']);
            return tresorerieId!.isEmpty ? 'BD_TRESORERIE : choisir le compte de sortie.' : null;
          });
      if (tresorerieId == null || !ctx.mounted) return;
    }
    final courant = col.parId(r['id'])!;
    final plafond = especes ? SessionCaissePoste.plafondDecaissement(m, c.aujourdhui) : null;
    final x = bdTransition(courant, bdActionDecaisser, plafond: plafond?.round());
    if (x.refus != null) {
      if (ctx.mounted) direRefus(ctx, x.refus!.code, x.refus!.motif, x.refus!.geste);
      return;
    }
    final quand = c.aujourdhui.toIso8601String();
    final bon = {...courant, 'decaisseLe': quand};
    final annulations = <void Function()>[];
    List<Fiche> lignesEcriture;
    try {
      final tresorerie = tresorerieId == null ? null : m.collection('banques').parId(tresorerieId);
      lignesEcriture = bdEcrituresDecaissement(bon, tresorerie: tresorerie, compteAib: comptesAib(m, c.aujourdhui).retenu, exercices: m.collection('exercices').toutes);
    } on CpaRefus catch (e) {
      if (ctx.mounted) direRefus(ctx, 'BD_ECRITURE', e.message, e.detail ?? '');
      return;
    }
    String mouvement = '';
    if (especes) {
      final res = SessionCaissePoste.operationLibre(m,
          role: c.role,
          categorie: 'autre_sortie',
          montant: _n(courant['net']),
          motif: 'Bon de décaissement ${courant['numero']} : ${courant['motif']}',
          compteContrepartie: _t(courant['compteCharge']),
          maintenant: m.horloge(),
          piece: '${courant['numero']}');
      if (!res.ok) {
        if (ctx.mounted) direRefus(ctx, res.refus!.code, res.refus!.motif, res.refus!.geste ?? '');
        return;
      }
      mouvement = '${res.mouvement!['numero'] ?? ''}';
    }
    for (final l in lignesEcriture) {
      annulations.add(m.collection('ecritures').inserer(l, prefixe: 'ECR').annuler);
    }
    final dasri = [for (final n in (courant['dasriNumeros'] is List ? courant['dasriNumeros'] as List : const [])) '$n'];
    if (dasri.isNotEmpty) {
      final bordereaux = m.collection('bordereauxDasri');
      for (final b in bordereaux.actives) {
        if (dasri.contains('${b['numero']}')) annulations.add(bordereaux.mettreAJour(b['id'], {'bdNumero': courant['numero'], 'regleLe': quand}));
      }
    }
    final patch = {
      'etat': x.etat,
      'decaisseLe': quand,
      'decaissePar': acteur(c).nom,
      if (mouvement.isNotEmpty) 'mouvementCaisse': mouvement,
      if (tresorerieId != null) 'tresorerieId': tresorerieId,
    };
    annulations.add(col.mettreAJour(r['id'], patch));
    m.journaliser('Décaissement d’un bon', 'M8', 'BonDecaissement', '${courant['numero']}', {'etat': bdApprouve}, patch);
    if (ctx.mounted) {
      ToastsSigh.afficher(ctx, 'Bon ${courant['numero']} décaissé : ${_m(courant['net'])}.',
          type: TypeToast.succes,
          detail: especes
              ? 'Mouvement $mouvement dans votre session. L’AIB retenue est en écriture brouillon.'
              : 'Écriture charge / trésorerie / AIB posée en brouillon.',
          // L'annulation d'un décaissement en espèces ne rend pas le mouvement du tiroir : seule l'écriture et l'état reviennent. Hors espèces, tout revient.
          annuler: especes
              ? null
              : () {
                  for (final a in annulations.reversed) {
                    a();
                  }
                });
    }
  }

  static double _n(Object? v) => v is num ? v.toDouble() : (double.tryParse(_t(v).replaceAll(',', '.')) ?? 0);

  static List<(String, Object?)> _detail(Fiche r) => [
        ('Numéro', r['numero']),
        ('Date', dateFrOuVide(r['date'])),
        ('Bénéficiaire', '${r['beneficiaire']} (${bdLibelle([for (final b in bdBeneficiaires) (code: b.code, libelle: b.libelle)], _t(r['typeBeneficiaire']))})'),
        ('Contact', _t(r['contact']).isEmpty ? null : r['contact']),
        ('IFU / RCCM du bénéficiaire', _t(r['identifiantFiscal']).isEmpty ? null : r['identifiantFiscal']),
        ('Motif', r['motif']),
        ('Pièces justificatives', _t(r['pieces']).isEmpty ? null : r['pieces']),
        ('Montant HT', _m(r['montantHt'])),
        ('AIB retenue', (num.tryParse('${r['aib'] ?? 0}') ?? 0) > 0 ? '${_m(r['aib'])} (${nombre(r['tauxAib'] ?? 0)} %)' : 'Aucune'),
        ('Net à payer', _m(r['net'])),
        ('Net en lettres', r['netEnLettres']),
        ('Compte imputé', '${r['compteCharge']} ${r['compteChargeLibelle'] ?? ''}'),
        ('Centre de coût', _t(r['centreCoutLibelle']).isEmpty ? null : r['centreCoutLibelle']),
        ('Journal', bdLibelle(bdJournaux, _t(r['journal']))),
        ('Mode', bdLibelle(bdModes, _t(r['mode']))),
        ('Statut', bdLibelleEtat(bdEtat(r))),
        ('Émis par', _t(r['emisPar']).isEmpty ? null : '${r['emisPar']}, ${dateHeureDe(r['emisLe'])}'),
        ('Visa DAF', _t(r['visePar']).isEmpty ? null : '${r['visePar']}, ${dateHeureDe(r['viseLe'])}'),
        ('Approbation DG', _t(r['approuvePar']).isEmpty ? null : '${r['approuvePar']}, ${dateHeureDe(r['approuveLe'])}'),
        ('Décaissé par', _t(r['decaissePar']).isEmpty ? null : '${r['decaissePar']}, ${dateHeureDe(r['decaisseLe'])}'),
        ('Mouvement de caisse', _t(r['mouvementCaisse']).isEmpty ? null : r['mouvementCaisse']),
        ('Lots DASRI réglés', r['dasriNumeros'] is List && (r['dasriNumeros'] as List).isNotEmpty ? (r['dasriNumeros'] as List).join(', ') : null),
        ('Motif du rejet', _t(r['rejeterMotif']).isEmpty ? null : r['rejeterMotif']),
        ('Motif de l’annulation', _t(r['annulerMotif']).isEmpty ? null : r['annulerMotif']),
      ];

  /// Le BON IMPRIMÉ : rubriques, net en lettres, et les quatre signatures du circuit (laissées en blanc, signées à la main).
  static void imprimer(BuildContext ctx, ContexteEcran c, Fiche r) {
    final lignes = [for (final (l, v) in _detail(r)) if (v != null && '$v'.isNotEmpty) BlocTexte('$l : $v')];
    afficherApercu(
        ctx,
        PieceA4(
          titre: 'Bon de décaissement',
          sousTitre: '${r['numero']} du ${dateFrOuVide(r['date'])}',
          reference: referenceImpression(c),
          utilisateur: acteur(c).nom,
          edite: c.aujourdhui,
          blocs: [
            ...lignes,
            BlocTexte('Arrêté le présent bon à la somme nette de ${r['netEnLettres']} (${_m(r['net'])}).', gras: true, solidaire: true),
          ],
          signatures: [
            Signature('L’émetteur', nom: _t(r['emisPar']).isEmpty ? null : '${r['emisPar']}'),
            const Signature('Visa de la DAF'),
            const Signature('Approbation de la DG'),
            const Signature('Le caissier'),
            const Signature('Le bénéficiaire', mention: 'Pour acquit'),
          ],
        ));
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colBonsDecaissement);
    final libellesBenef = [for (final b in bdBeneficiaires) (code: b.code, libelle: b.libelle)];
    return ListeFiltreeSigh(
      nom: 'bons-decaissement',
      collectionArchivage: col,
      titre: 'Bons de décaissement',
      ecoute: Listenable.merge([col, m.collection(parCollectionParametres)]),
      lignes: lignes,
      champDate: 'date',
      axes: (c) => [
        tbChoix('etat', 'Statut', 'Tous les statuts', [for (final s in bdEtats) s.code], etiquette: bdLibelleEtat),
        tbChoix('journal', 'Journal', 'Tous les journaux', [for (final j in bdJournaux) j.code], etiquette: (x) => bdLibelle(bdJournaux, x)),
        tbChoix('mode', 'Mode', 'Tous les modes', [for (final x in bdModes) x.code], etiquette: (x) => bdLibelle(bdModes, x)),
        tbChoix('typeBeneficiaire', 'Bénéficiaire', 'Tous les bénéficiaires', [for (final b in bdBeneficiaires) b.code], etiquette: (x) => bdLibelle(libellesBenef, x)),
      ],
      champsAxes: const ['etat', 'journal', 'mode', 'typeBeneficiaire'],
      resume: (r) => '${r['numero']} — ${r['beneficiaire']} — ${_m(r['net'])} — ${bdLibelleEtat('${r['etat']}')}',
      kpis: (rows) {
        final k = bdIndicateurs(rows, iso(c.aujourdhui));
        return [
          KpiSigh(libelle: 'En attente de visa', valeur: nombre(k.enAttente), icone: LucideIcons.hourglass, ton: TonSigh.info, indice: 'DAF ou DG'),
          KpiSigh(libelle: 'À décaisser', valeur: money(k.montantADecaisser), icone: LucideIcons.handCoins, ton: TonSigh.attention, indice: '${nombre(k.aDecaisser)} bon(s) validé(s)'),
          KpiSigh(libelle: 'Décaissé ce mois', valeur: money(k.decaisseMois), icone: LucideIcons.banknote, ton: TonSigh.succes, indice: '${nombre(k.nbDecaisseMois)} bon(s)'),
          KpiSigh(libelle: 'Rejetés ou annulés', valeur: nombre(k.nbRefuses), icone: LucideIcons.circleX, ton: k.nbRefuses > 0 ? TonSigh.danger : TonSigh.info, indice: '${money(k.montantRefuse)} non décaissés'),
        ];
      },
      messageVide: 'Aucun bon de décaissement.',
      triInitial: 'date',
      colonnes: [
        ColonneTableau(cle: 'date', libelle: 'Date', texte: (r) => dateFrOuVide(r['date'])),
        ColonneTableau(cle: 'numero', libelle: 'N°'),
        ColonneTableau(cle: 'beneficiaire', libelle: 'Bénéficiaire'),
        ColonneTableau(cle: 'motif', libelle: 'Motif'),
        ColonneTableau(cle: 'montantHt', libelle: 'HT', droite: true, texte: (r) => _m(r['montantHt'])),
        ColonneTableau(cle: 'aib', libelle: 'AIB', droite: true, texte: (r) => _m(r['aib'])),
        ColonneTableau(cle: 'net', libelle: 'Net', droite: true, texte: (r) => _m(r['net'])),
        ColonneTableau(cle: 'mode', libelle: 'Mode', texte: (r) => bdLibelle(bdModes, _t(r['mode']))),
        ColonneTableau(
            cle: 'etat',
            libelle: 'Statut',
            texte: (r) => bdLibelleEtat('${r['etat']}'),
            rendu: (_, r) => BadgeSigh(bdLibelleEtat('${r['etat']}'),
                ton: switch ('${r['etat']}') {
                  bdDecaisse => TonSigh.succes,
                  bdApprouve => TonSigh.attention,
                  bdRejete || bdAnnule => TonSigh.danger,
                  _ => TonSigh.info
                })),
      ],
      actionsLigne: (ctx, r) {
        final e = bdEtat(r);
        return [
          BoutonIcone(
              key: Key('bd:voir:${r['id']}'),
              icone: LucideIcons.eye,
              libelle: 'Voir',
              onPressed: () => afficherTiroir<void>(ctx, titre: '${r['numero']}', corps: DescListeSigh(_detail(r)))),
          if (bdModifiable(r) && c.droit.editer)
            BoutonIcone(key: Key('bd:modifier:${r['id']}'), icone: LucideIcons.pencil, libelle: 'Modifier', onPressed: () => saisirBonDecaissement(ctx, c, existant: r)),
          if (e == bdBrouillon && peut(c, r, bdActionSoumettre))
            BoutonIcone(key: Key('bd:soumettre:${r['id']}'), icone: LucideIcons.send, libelle: 'Soumettre au visa DAF', onPressed: () => _geste(ctx, c, r, bdActionSoumettre)),
          if (e == bdSoumis && peut(c, r, bdActionViser))
            BoutonIcone(key: Key('bd:viser:${r['id']}'), icone: LucideIcons.stamp, libelle: 'Viser (DAF)', onPressed: () => _geste(ctx, c, r, bdActionViser)),
          if (e == bdVise && peut(c, r, bdActionApprouver))
            BoutonIcone(key: Key('bd:approuver:${r['id']}'), icone: LucideIcons.badgeCheck, libelle: 'Approuver (DG)', onPressed: () => _geste(ctx, c, r, bdActionApprouver)),
          if (e == bdApprouve && peut(c, r, bdActionDecaisser))
            BoutonIcone(key: Key('bd:decaisser:${r['id']}'), icone: LucideIcons.banknote, libelle: 'Décaisser', onPressed: () => _decaisser(ctx, c, r)),
          if ((e == bdSoumis || e == bdVise) && peut(c, r, bdActionRejeter))
            BoutonIcone(key: Key('bd:rejeter:${r['id']}'), icone: LucideIcons.circleX, libelle: 'Rejeter', onPressed: () => _geste(ctx, c, r, bdActionRejeter)),
          if (const {bdBrouillon, bdSoumis, bdVise, bdApprouve}.contains(e) && peut(c, r, bdActionAnnuler))
            BoutonIcone(key: Key('bd:annuler:${r['id']}'), icone: LucideIcons.ban, libelle: 'Annuler le bon', onPressed: () => _geste(ctx, c, r, bdActionAnnuler)),
          if (peutImprimerTableau(c))
            BoutonIcone(key: Key('bd:imprimer:${r['id']}'), icone: LucideIcons.printer, libelle: 'Imprimer le bon', onPressed: () => imprimer(ctx, c, r)),
          ...boutonArchiverSigh(ctx, c, col, r, cle: 'bd'),
        ];
      },
    );
  }
}
