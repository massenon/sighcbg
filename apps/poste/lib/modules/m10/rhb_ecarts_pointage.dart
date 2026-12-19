import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/pointage_vacation_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'rhb_commun.dart';

/// Les ÉCARTS DE POINTAGE (23/11/2026) : sur la période de l'écran « Taux de présence par service », le pointage réel de chaque agent est rapproché de sa vacation prévue
/// (retard, départ anticipé, absence non justifiée, heures effectuées, heures supplémentaires). Tout se calcule dans le domaine (`pointage_vacation.dart`), d'après le planning validé
/// et les règles réglées en base ; cette carte ne porte aucune règle. L'export des heures supplémentaires vers la paie est un geste réservé : il crée des déclarations NON validées
/// à l'écran des heures supplémentaires de la paie, qui les valide.
PointageVacationPoste pointageVacationPoste(ContexteEcran c) =>
    PointageVacationPoste(c.magasin, auteur: () => acteur(c).nom, role: c.role, horloge: () => c.aujourdhui, gestesEnForce: () => droitsGestesEcran(c));

class CarteEcartsPointage extends StatefulWidget {
  const CarteEcartsPointage({super.key, required this.du, required this.au});

  /// La période de l'écran (AAAA-MM-JJ).
  final String du, au;

  @override
  State<CarteEcartsPointage> createState() => _EtatCarteEcarts();
}

class _EtatCarteEcarts extends State<CarteEcartsPointage> {
  RhbFiltre? _service;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_service != null) return;
    final c = ContexteEcran.of(context);
    final svc = pointageVacationPoste(c).services();
    _service = RhbFiltre(ChampDef(
        nom: 'ec_f_service',
        libelle: 'Service',
        type: TypeChamp.select,
        options: [const OptionChamp('', 'Tous les services'), for (final s in svc) OptionChamp(s)]));
    _service!.controleur.addListener(_maj);
  }

  @override
  void dispose() {
    _service?.controleur.removeListener(_maj);
    _service?.controleur.dispose();
    super.dispose();
  }

  void _maj() {
    if (mounted) setState(() {});
  }

  Future<void> _exporter(BuildContext ctx, ContexteEcran c) async {
    final fin = DateTime.tryParse(widget.au) ?? c.aujourdhui;
    final periode = paiPeriodeLibelle(fin.year, fin.month - 1);
    final ok = await confirmerSigh(ctx,
        titre: 'Proposer les heures à la paie',
        message:
            'Les heures supplémentaires de $periode issues du pointage seront proposées à la paie comme déclarations NON validées (une par agent, au quart d’heure inférieur). La paie les valide à l’écran des heures supplémentaires.',
        libelleOk: 'Proposer');
    if (!ok || !ctx.mounted) return;
    final r = pointageVacationPoste(c).exporterVersPaie(fin.year, fin.month, service: _service!.valeur.isEmpty ? null : _service!.valeur);
    if (r['ok'] != true) {
      ToastsSigh.afficher(ctx, '${r['motif']}', type: TypeToast.erreur, detail: '${r['geste']}');
      return;
    }
    final ign = (r['ignores'] as List).length;
    // Direction, 08/12/2026 : un message de paie ne NOMME aucun agent (les motifs du domaine portent le nom) : il dit le NOMBRE, par raison.
    final parCode = <String, int>{};
    for (final i in (r['ignores'] as List)) {
      final code = '${(i as Map)['code']}';
      parCode[code] = (parCode[code] ?? 0) + 1;
    }
    String raison(String code) => switch (code) {
          'SALAIRE_NON_RENSEIGNE' => 'salaire de base non renseigné',
          'HEURES_DEJA_VALIDEES' => 'heures déjà validées à la paie',
          'AGENT_INTROUVABLE' => 'agent absent du personnel',
          _ => code,
        };
    ToastsSigh.afficher(ctx, '${r['crees']} déclaration(s) créée(s), ${r['misesAJour']} mise(s) à jour pour ${r['periode']}.',
        type: TypeToast.succes,
        detail: ign == 0
            ? 'Elles attendent la validation de la paie.'
            : '$ign agent(s) non exporté(s) : ${[for (final e in parCode.entries) '${raison(e.key)} (${e.value})'].join(' ; ')}.');
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final p = pointageVacationPoste(c);
    final service = _service!.valeur.isEmpty ? null : _service!.valeur;
    final lignes = p.ecarts(widget.du, widget.au, service: service);
    final noms = {for (final e in c.magasin.collection('personnel').actives) '${e['id']}': '${e['nomComplet']}'};
    final ids = <String>{for (final e in lignes) e.agentId};
    final syn = [for (final id in ids) synthesePointageAgent(id, lignes)];
    int somme(int Function(SynthesePointageAgent) f) => syn.fold(0, (a, s) => a + f(s));
    final vue = vueEcartsService(lignes);
    String heures(int minutes) => '${nombre(minutes ~/ 60)} h ${(minutes % 60).toString().padLeft(2, '0')}';
    final peutExporter = gestePeutEcran(c, gesteRhExporterPointagePaie);
    final r = p.regles();
    return CarteSigh(
        titre: 'Écarts de pointage : présence réelle et vacation prévue',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.end, children: [
            SizedBox(width: 280, child: FormulaireSigh(key: const Key('rhb:filtre:ec_f_service'), controleur: _service!.controleur)),
            if (peutExporter)
              BoutonSigh(
                  libelle: 'Proposer les heures du mois à la paie',
                  icone: LucideIcons.wallet,
                  taille: TailleBouton.sm,
                  onPressed: () => _exporter(context, c)),
          ]),
          const SizedBox(height: 12),
          KpiGrilleSigh(kpis: [
            KpiSigh(libelle: 'Retards au pointage', valeur: nombre(somme((s) => s.retards)), icone: LucideIcons.clockAlert, ton: TonSigh.attention),
            KpiSigh(libelle: 'Absences non justifiées', valeur: nombre(somme((s) => s.absencesNonJustifiees)), icone: LucideIcons.userX, ton: TonSigh.danger),
            KpiSigh(libelle: 'Heures effectuées', valeur: heures(somme((s) => s.minutesEffectuees)), icone: LucideIcons.timer, ton: TonSigh.navy, indice: 'pointages validés'),
            KpiSigh(libelle: 'À valider', valeur: nombre(somme((s) => s.aValider)), icone: LucideIcons.hourglass, ton: TonSigh.attention, indice: 'visibles, ne comptent pas'),
          ]),
          const SizedBox(height: 12),
          NoteSigh(
              'Rapprochement du planning validé (régime de la catégorie, dérogation individuelle, planning personnalisé) et des pointages : tolérance de retard ${r.toleranceRetardMin} min, de départ anticipé ${r.toleranceDepartMin} min, heures supplémentaires dès ${r.seuilHeuresSupMin} min après la fin prévue. Ces valeurs se règlent en base (« à valider » par la Direction). Un pointage non validé ne compte pas. Le pointage biométrique n’est pas lu par le logiciel (matériel non choisi) : un lecteur déposerait des présences de source « biometrie », à valider comme les autres.',
              icone: LucideIcons.info),
          const SizedBox(height: 12),
          TableauSigh(
              titre: 'À surveiller (${nombre(vue.aSurveiller.length)})',
              taillePage: 10,
              triInitial: 'date',
              nomExport: 'ecarts-pointage',
              lignes: [
                for (final e in vue.aSurveiller)
                  {
                    'date': e.date,
                    'agent': noms[e.agentId] ?? e.agentId,
                    'service': e.service ?? '—',
                    'vacation': e.vacationType == null ? 'Hors vacation' : '${rhbTypePlanningLabel(e.vacationType)} ${e.prevuDebut ?? ''}–${e.prevuFin ?? ''}',
                    'pointe': e.arrivee == null ? '—' : '${e.arrivee} – ${e.depart ?? '…'} (${e.source})',
                    'ecart': e.libelle,
                    'minutes': e.minutesRetard + e.minutesDepartAnticipe,
                  }
              ],
              colonnes: [
                const ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true),
                const ColonneTableau(cle: 'agent', libelle: 'Agent'),
                const ColonneTableau(cle: 'service', libelle: 'Service'),
                const ColonneTableau(cle: 'vacation', libelle: 'Vacation prévue'),
                const ColonneTableau(cle: 'pointe', libelle: 'Pointé (source)'),
                ColonneTableau(cle: 'ecart', libelle: 'Écart', texte: (r) => '${r['ecart']}', rendu: (_, r) => BadgeSigh('${r['ecart']}', ton: r['ecart'] == libellesEcartPointage[ptEcartAbsenceNonJustifiee] ? TonSigh.danger : TonSigh.attention)),
                const ColonneTableau(cle: 'minutes', libelle: 'Minutes', droite: true),
              ]),
        ]));
  }
}
