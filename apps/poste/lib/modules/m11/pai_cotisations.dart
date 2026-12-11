import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../impression/identite_poste.dart';
import '../../impression/apercu.dart';
import '../../kit/kit.dart';
import '../m12/aib_taux_carte.dart';
import '../../shell/contexte_ecran.dart';
import '../cfg/cfb_confirmations.dart';
import 'pai_commun.dart';

/// `m11-cotisations` — « Cotisations CNSS / ITS / VPS » : les états exploitables pour les déclarations périodiques. CNSS (part patronale, part ouvrière), VPS et
/// barème de l'ITS aux taux EN VIGUEUR au premier jour de la période (paramètres datés, lot 1 de l'inventaire des valeurs en dur : semés à 16,4 %, 3,6 % et 4 %),
/// ORTB Radio et Télé qui SE CUMULENT et ne figurent que sur le mois de leur prélèvement. Le coût employeur et les retenues de l'agent ne s'additionnent jamais :
/// les KPI les montrent séparément.
class EcranCotisations extends StatefulWidget with EcranMaquette {
  const EcranCotisations({super.key});

  @override
  String get titre => 'Cotisations CNSS / ITS / VPS';

  @override
  String get description => 'États des cotisations sociales et fiscales, exploitables pour les déclarations périodiques.';

  @override
  String get regle =>
      'Part patronale et part ouvrière de la CNSS, VPS et barème progressif de l’ITS aux taux EN VIGUEUR au premier jour de la période (paramètres datés, confirmés sous le geste « Confirmer un taux fiscal ») ; redevances ORTB forfaitaires et annuelles lues sur la fiche ORTB-PARAMETRES — Radio pour tous en mars, Télé au-delà du seuil en juin, les deux se cumulant.';

  @override
  State<EcranCotisations> createState() => _EtatCotisations();
}

class _EtatCotisations extends State<EcranCotisations> {
  ControleurFormulaire? _mois;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_mois != null) return;
    _mois = selecteurMois(ContexteEcran.of(context), 'Période', optionsMoisCap(paiAnnee(ContexteEcran.of(context))));
    _mois!.addListener(_maj);
  }

  void _maj() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _mois?.removeListener(_maj);
    _mois?.dispose();
    super.dispose();
  }

  int get _m => moisChoisi(_mois!);

  static String _mf(num v) => money(v, avecDevise: false);

  void _etat(BuildContext ctx, ContexteEcran c, String type) {
    final calc = trierPar(calculerTousPaie(c, _m), (x) => x.nomComplet);
    final t = tauxPaieDuMois(c, _m);
    final colonnes = <ColonneEtat>[];
    late final String titre;
    late final num total;
    ColonneEtat mat() => ColonneEtat(libelle: 'Mat.', valeur: (r) => calculDe(r).matricule);
    ColonneEtat agent() => ColonneEtat(libelle: 'Agent', valeur: (r) => calculDe(r).nomComplet);
    ColonneEtat montant(String lib, num Function(PaiCalcul) f) => ColonneEtat(libelle: lib, droite: true, valeur: (r) => _mf(f(calculDe(r))));
    ColonneEtat optionnel(String lib, num Function(PaiCalcul) f) => ColonneEtat(libelle: lib, droite: true, valeur: (r) => f(calculDe(r)) != 0 ? _mf(f(calculDe(r))) : '—');
    switch (type) {
      case 'CNSS':
        titre = 'État des cotisations CNSS';
        colonnes.addAll([
          mat(),
          agent(),
          ColonneEtat(libelle: 'N° CNSS', valeur: (r) => calculDe(r).employe['cnss']),
          montant('Salaire brut', (x) => x.brut),
          montant('Part ouvrière (${paiNum(t.cnssOuvriere)} %)', (x) => x.cnssOuvriere),
          montant('Part patronale (${paiNum(t.cnssPatronale)} %)', (x) => x.cnssPatronale),
          montant('Total', (x) => x.cnssOuvriere + x.cnssPatronale),
        ]);
        total = paiSomme(calc, (x) => x.cnssOuvriere) + paiSomme(calc, (x) => x.cnssPatronale);
      case 'ITS':
        titre = 'État de l’impôt sur les traitements et salaires';
        colonnes.addAll([
          mat(),
          agent(),
          montant('Salaire brut', (x) => x.brut),
          montant('Base imposable', (x) => x.brutApresSanction - x.cnssOuvriere),
          montant('ITS retenu', (x) => x.its),
        ]);
        total = paiSomme(calc, (x) => x.its);
      case 'ORTB':
        titre = 'État des redevances ORTB';
        colonnes.addAll([
          mat(),
          agent(),
          montant('Salaire brut', (x) => x.brut),
          optionnel('ORTB Radio', (x) => x.ortbRadio),
          optionnel('ORTB Télé', (x) => x.ortbTele),
          montant('Total retenu', (x) => x.ortb),
        ]);
        total = paiSomme(calc, (x) => x.ortb);
      default:
        titre = 'État du versement patronal de solidarité';
        colonnes.addAll([
          mat(),
          agent(),
          montant('Salaire brut', (x) => x.brut),
          montant('VPS (${paiNum(t.vps)} %)', (x) => x.vps),
        ]);
        total = paiSomme(calc, (x) => x.vps);
    }
    afficherApercu(
        ctx,
        pieceM9(c,
            titre: titre,
            sousTitre: periodeBrute(c, _m),
            cartouche: [
              ('Période', periodeBrute(c, _m)),
              ('Effectif', nombre(calc.length)),
              ('Masse salariale', paiMontant(calc, (x) => x.brut)),
              ('Montant à verser', money(total)),
              ('IFU employeur', identiteImprimeeDe(c.magasin, c.aujourdhui).ifu),
              ('N° employeur CNSS', numeroEmployeurCnss(c)),
              ('Date d’édition', dateFR(c.aujourdhui)),
            ],
            tableaux: [TableauEtat(colonnes: colonnes, lignes: [for (final x in calc) ligneCalcul(x)])],
            signatures: [signComptable(c.magasin), signDaf(c.magasin)]));
  }

  /// TRANSMETTRE AUX ÉCHÉANCES FISCALES (Direction, 06/12/2026) : le montant de la paie du mois est posé sur l'échéance du calendrier fiscal (ITS, VPS, versement CNSS ; ORTB au
  /// mois de prélèvement). Une échéance payée ne se réécrit pas, une échéance absente se dit : chaque refus est nommé dans le compte rendu.
  Future<void> _transmettre(BuildContext ctx, ContexteEcran c) async {
    final calc = calculerTousPaie(c, _m);
    final col = c.magasin.collection('echeancesFiscales');
    final t = paiTransmissionsEcheances(calc, col.actives, paiAnnee(c), _m);
    final ok = await confirmerSigh(ctx,
        titre: 'Transmettre les cotisations de ${periodeBrute(c, _m)} ?',
        message: [for (final x in t) '${x.libelle} : ${money(x.montant)}${x.refus == null ? '' : ' — ${x.refus!.motif}'}'].join('\n'),
        libelleOk: 'Transmettre');
    if (!ok || !ctx.mounted) return;
    final annulations = <VoidCallback>[];
    for (final x in t.where((x) => x.refus == null)) {
      annulations.add(col.mettreAJour(x.echeance!['id'], paiChampsTransmission(x, periodePaie: periodeBrute(c, _m), date: iso(c.aujourdhui), acteur: auteurPaie(c).nom)));
    }
    c.magasin.journaliser('Cotisations transmises aux échéances fiscales', 'M11', 'EcheanceFiscale', periodeBrute(c, _m), null, {'transmises': annulations.length});
    final refus = t.where((x) => x.refus != null).toList();
    ToastsSigh.afficher(ctx, '${annulations.length} échéance(s) renseignée(s).',
        type: refus.isEmpty ? TypeToast.succes : TypeToast.attention,
        detail: refus.isEmpty ? 'Montants visibles à « Échéances fiscales ».' : refus.map((x) => x.refus!.texte).join(' ; '),
        annuler: annulations.isEmpty
            ? null
            : () {
                for (final u in annulations) {
                  u();
                }
              });
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
      listenable: ecoutePaie(c),
      builder: (context, _) {
        final calc = calculerTousPaie(c, _m);
        final lignes = [for (final x in calc) ligneCalcul(x)];
        // Les taux EN VIGUEUR au premier jour de la période choisie (paramètres datés, lot 1) : ceux qui calculent les montants affichés.
        final t = tauxPaieDuMois(c, _m);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          barrePeriode(_mois!, [
            BoutonSigh(libelle: 'État CNSS', icone: LucideIcons.printer, variante: VarianteBouton.secondaire, onPressed: () => _etat(context, c, 'CNSS')),
            BoutonSigh(libelle: 'État ITS', icone: LucideIcons.printer, variante: VarianteBouton.secondaire, onPressed: () => _etat(context, c, 'ITS')),
            BoutonSigh(libelle: 'État VPS', icone: LucideIcons.printer, variante: VarianteBouton.secondaire, onPressed: () => _etat(context, c, 'VPS')),
            BoutonSigh(libelle: 'État ORTB', icone: LucideIcons.radio, variante: VarianteBouton.secondaire, onPressed: () => _etat(context, c, 'ORTB')),
            if (c.droit.editer)
              BoutonSigh(
                  key: const Key('pai:cotisations:transmettre'),
                  libelle: 'Transmettre aux échéances fiscales',
                  icone: LucideIcons.send,
                  onPressed: () => _transmettre(context, c)),
          ]),
          const SizedBox(height: 16),
          ...avisPaie(c),
          KpiGrilleSigh(kpis: [
            KpiSigh(libelle: 'CNSS part ouvrière', valeur: paiMontant(calc, (x) => x.cnssOuvriere), icone: LucideIcons.user, ton: TonSigh.attention, indice: '${paiNum(t.cnssOuvriere)} % du brut'),
            KpiSigh(
                libelle: 'CNSS part patronale',
                valeur: paiMontant(calc, (x) => x.cnssPatronale),
                icone: LucideIcons.building2,
                ton: TonSigh.attention,
                indice: '${paiNum(t.cnssPatronale)} % du brut'),
            KpiSigh(
                libelle: 'CNSS totale à verser',
                valeur: paiMontant(calc, (x) => x.cnssOuvriere + x.cnssPatronale),
                icone: LucideIcons.landmark,
                ton: TonSigh.danger),
            KpiSigh(libelle: 'ITS retenu', valeur: paiMontant(calc, (x) => x.its), icone: LucideIcons.receipt, ton: TonSigh.info),
            KpiSigh(libelle: 'VPS', valeur: paiMontant(calc, (x) => x.vps), icone: LucideIcons.percent, indice: '${paiNum(t.vps)} % du brut'),
            KpiSigh(libelle: 'ORTB Radio', valeur: paiMontant(calc, (x) => x.ortbRadio), icone: LucideIcons.radioTower, ton: TonSigh.neutre, indice: 'Tous les salariés · prélevée en mars'),
            KpiSigh(libelle: 'ORTB Télé', valeur: paiMontant(calc, (x) => x.ortbTele), icone: LucideIcons.tv, ton: TonSigh.neutre, indice: 'Au-delà de 60 000 F · prélevée en juin'),
            KpiSigh(libelle: 'Coût employeur', valeur: paiMontant(calc, (x) => x.coutEmployeur), icone: LucideIcons.calculator, ton: TonSigh.neutre),
          ]),
          const SizedBox(height: 16),
          // Les taux de la paie se CONFIRMENT ici aussi (le comptable n'ouvre pas les paramètres comptables) : les mêmes cartes, les mêmes collections, le même geste.
          CartesTauxPaie(c: c),
          // La RH règle ici le taux général de l'AIB sur les salaires (décision du 01/12/2026), à côté des autres taux de la paie : il s'applique d'office aux bulletins
          // générés après sa date d'effet, et se modifie sur le bulletin d'un agent à valider.
          const SizedBox(height: 16),
          const CarteTauxAib(cles: {aibCleTauxSalaires}, titre: 'Taux général de l’AIB sur les salaires'),
          const SizedBox(height: 16),
          TableauSigh(
            key: ValueKey('cotisations:$_m'),
            titre: 'Détail des cotisations — ${paiMois[_m]} ${paiAnnee(c)}',
            lignes: lignes,
            nomExport: 'cotisations',
            taillePage: 20,
            colonnes: [
              ColonneTableau(cle: 'matricule', libelle: 'Mat.', droite: true, sansCoupure: true, texte: (l) => '${l['matricule']}'),
              ColonneTableau(cle: 'agent', libelle: 'Agent', texte: (l) => '${l['agent']}'),
              ColonneTableau(
                  cle: 'cnssNum',
                  libelle: 'N° CNSS',
                  sansCoupure: true,
                  valeur: (l) => calculDe(l).employe['cnss'],
                  texte: (l) => '${calculDe(l).employe['cnss'] ?? ''}',
                  rendu: (_, l) => cellTexte('${calculDe(l).employe['cnss'] ?? ''}', couleur: JetonsShell.slate500, taille: 12)),
              for (final (k, lib) in [('brut', 'Brut'), ('cnssOuvriere', 'CNSS ouvrière'), ('cnssPatronale', 'CNSS patronale'), ('vps', 'VPS'), ('its', 'ITS')])
                ColonneTableau(cle: k, libelle: lib, droite: true, texte: (l) => m(l[k]), rendu: (_, l) => cellMontant(n(l[k]))),
              for (final (k, lib) in [('ortbRadio', 'ORTB Radio'), ('ortbTele', 'ORTB Télé')])
                ColonneTableau(
                    cle: k,
                    libelle: lib,
                    droite: true,
                    texte: (l) => m(l[k]),
                    rendu: (_, l) => n(l[k]) != 0 ? cellMontant(n(l[k])) : cellTexte('—', couleur: JetonsShell.slate300, taille: 12)),
              ColonneTableau(cle: 'ortb', libelle: 'ORTB total', droite: true, texte: (l) => m(l['ortb']), rendu: (_, l) => cellMontant(n(l['ortb']), fort: true)),
            ],
          ),
          const SizedBox(height: 16),
          CarteSigh(
              titre: 'Barème ITS appliqué',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('${paiMois[_m]} ${paiAnnee(c)} — ${t.version(paiCleBaremeIts).libelle}',
                    key: const Key('cotisations:bareme:version'), style: const TextStyle(color: JetonsShell.slate500, fontSize: 12, height: 16 / 12)),
                const SizedBox(height: 8),
                MiniTableauSigh(colonnes: [
                  ColonneMini('Tranche de revenu', (t) => '${t['libelle']}'),
                  ColonneMini('Taux', (t) => '${t['taux']} %', droite: true),
                ], lignes: [
                  for (final x in t.baremeIts)
                    {'libelle': x.a == null ? 'Au-delà de ${money(x.de - 1)}' : '${money(x.de)} à ${money(x.a)}', 'taux': paiNum(x.taux)}
                ]),
              ])),
        ]);
      },
    );
  }
}
