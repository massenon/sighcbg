import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/pil_commun.dart';
import '../pil/pil_filtres_stats.dart';
import 'commun.dart';

/// `m8-prises-en-charge-personnel` — « Prises en charge du personnel » (Direction, 06/12/2026) : les soins du personnel de la clinique sont GRATUITS. La part prise en charge n'est
/// pas imputée en comptabilité (ni chiffre d'affaires, ni créance, ni charge, ni écriture) ; cet état la rend TRAÇABLE : ce qui a été servi gratuitement, par période, par agent,
/// par service et par type de prestation, avec la valeur au tarif. Un RAPPORT en lecture seule : aucune commande d'écriture. Les lignes, les regroupements et les totaux sont
/// ceux du domaine ([lignesPrisesEnChargePersonnel], [groupesPecPersonnel], [totauxPecPersonnel]) ; l'écran n'additionne rien lui-même.
///
/// Écran ajouté au ruban (domaine Finances, Facturation & Caisse) par `DonneesNavigation.adapterManifeste` ; ses droits de lecture sont ceux de « Recettes par période ».
class EcranPrisesEnChargePersonnel extends StatefulWidget with EcranMaquette {
  const EcranPrisesEnChargePersonnel({super.key});

  @override
  String get titre => 'Prises en charge du personnel';

  @override
  String get description => 'Ce qui a été servi gratuitement au personnel de la clinique, par période, par agent, par service et par type de prestation, avec la valeur au tarif.';

  @override
  String get regle =>
      'Les soins du personnel sont gratuits. La part prise en charge n’est ni encaissée ni écrite en comptabilité : elle ne figure ni au chiffre d’affaires, ni aux créances, ni aux charges. Cet état en garde la trace, à la valeur du tarif porté par chaque ligne ; une ligne servie dont le prix n’est pas encore valorisé figure sans valeur.';

  @override
  State<EcranPrisesEnChargePersonnel> createState() => _EtatPecPersonnel();
}

class _EtatPecPersonnel extends State<EcranPrisesEnChargePersonnel> {
  ControleurFormulaire? _f;
  static const _noms = ['periode', 'du', 'au', 'agent', 'service', 'type'];

  @override
  void dispose() {
    _f?.dispose();
    super.dispose();
  }

  List<Map<String, Object?>> _lignes(ContexteEcran c, {String du = '', String au = '', String agent = '', String service = '', String type = ''}) => lignesPrisesEnChargePersonnel(
      c.magasin.collection('factures').actives,
      personnel: c.magasin.collection('personnel').toutes,
      du: du,
      au: au,
      agent: agent,
      service: service,
      type: type);

  String _date(Object? jour) {
    final d = DateTime.tryParse('$jour');
    return d == null ? '—' : dateFR(d);
  }

  String _valeur(Map<String, Object?> l) => l['aValoriser'] == true ? 'à valoriser' : m(l['valeur']);

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    if (_f == null) {
      // Les choix des filtres viennent de ce qui a été servi : un agent, un service ou un type sans prise en charge n'est pas proposé.
      final toutes = _lignes(c);
      final agents = {for (final g in groupesPecPersonnel(toutes, 'agent')) g.cle: g.libelle};
      final types = {for (final g in groupesPecPersonnel(toutes, 'type')) g.cle: g.libelle};
      final services = pilClesTriees({for (final g in groupesPecPersonnel(toutes, 'service')) g.cle});
      _f = pilControleurAvance(sexe: false, extras: [
        pilChampChoix('agent', 'Agent', 'Tous les agents', agents.keys.where((k) => k.isNotEmpty), etiquette: (k) => agents[k] ?? k),
        pilChampChoix('service', 'Service', 'Tous les services', services),
        pilChampChoix('type', 'Type de prestation', 'Tous les types', types.keys, etiquette: (k) => types[k] ?? k),
      ]);
      pilLierPeriode(_f!, () => c.aujourdhui);
    }
    final f = _f!;
    return ListenableBuilder(
        listenable: Listenable.merge([pilEcoute(c, const ['factures', 'personnel']), f]),
        builder: (context, _) {
          final du = pilBorne(f, 'du'), au = pilBorne(f, 'au');
          final lignes = _lignes(c, du: du, au: au, agent: pilBorne(f, 'agent'), service: pilBorne(f, 'service'), type: pilBorne(f, 'type'));
          final t = totauxPecPersonnel(lignes);
          final plage = du.isEmpty && au.isEmpty ? 'Toute la période' : '${du.isEmpty ? '…' : _date(du)} → ${au.isEmpty ? '…' : _date(au)}';
          return pilPile([
            pilBandeauAvance(f, _noms, commandes: [
              BoutonSigh(
                  key: const Key('pecp:imprimer'),
                  libelle: 'Éditer l’état',
                  icone: LucideIcons.printer,
                  taille: TailleBouton.sm,
                  onPressed: () => _imprimer(context, lignes, t, plage)),
            ]),
            const NoteSigh(
                'Les soins du personnel sont gratuits : ces valeurs au tarif ne sont ni encaissées ni écrites en comptabilité, et ne figurent pas au chiffre d’affaires.',
                key: Key('pecp:regle'),
                icone: LucideIcons.heartHandshake),
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'Valeur au tarif', valeur: money(t.valeur), icone: LucideIcons.heartHandshake, ton: TonSigh.info, indice: plage),
              KpiSigh(libelle: 'Prestations servies', valeur: nombre(t.lignes), icone: LucideIcons.listChecks),
              KpiSigh(libelle: 'Agents', valeur: nombre(t.agents), icone: LucideIcons.users),
              KpiSigh(libelle: 'Pièces', valeur: nombre(t.pieces), icone: LucideIcons.receipt),
            ]),
            if (t.aValoriser > 0)
              NoteSigh('${nombre(t.aValoriser)} prestation(s) servie(s) sans prix valorisé : leur valeur n’est pas comptée, elle n’est pas nulle.',
                  key: const Key('pecp:a-valoriser'), ton: TonSigh.attention, icone: LucideIcons.hourglass),
            pilDeux(_carteGroupes('Par agent', 'Agent', groupesPecPersonnel(lignes, 'agent')), _carteGroupes('Par service', 'Service', groupesPecPersonnel(lignes, 'service'))),
            _carteGroupes('Par type de prestation', 'Type de prestation', groupesPecPersonnel(lignes, 'type')),
            TableauSigh(
              titre: 'Prestations servies gratuitement au personnel',
              lignes: lignes,
              taillePage: 20,
              triInitial: 'date',
              sensInitial: 'desc',
              nomExport: 'prises-en-charge-personnel',
              proposerImport: false,
              messageVide: 'Aucune prise en charge du personnel sur ces filtres.',
              colonnes: [
                ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (l) => _date(l['date']), valeurExport: (l) => l['date']),
                const ColonneTableau(cle: 'numero', libelle: 'N° pièce', sansCoupure: true),
                const ColonneTableau(cle: 'agent', libelle: 'Agent'),
                const ColonneTableau(cle: 'service', libelle: 'Service'),
                const ColonneTableau(cle: 'typeLibelle', libelle: 'Type de prestation'),
                const ColonneTableau(cle: 'designation', libelle: 'Prestation'),
                ColonneTableau(cle: 'quantite', libelle: 'Qté', droite: true, texte: (l) => nombre(n(l['quantite']))),
                ColonneTableau(cle: 'valeur', libelle: 'Valeur au tarif', droite: true, texte: _valeur, valeurExport: (l) => valeurExportNombre(l['valeur'])),
              ],
            ),
          ]);
        });
  }

  Widget _carteGroupes(String titre, String colonne, List<GroupePecPersonnel> groupes) => CarteSigh(
      titre: titre,
      sansRemplissage: true,
      child: MiniTableauSigh(vide: 'Aucune prise en charge.', colonnes: [
        ColonneMini(colonne, (r) => '${r['libelle']}'),
        ColonneMini('Prestations', (r) => nombre(n(r['lignes'])), droite: true),
        ColonneMini('Valeur au tarif', (r) => m(r['valeur']), droite: true),
      ], lignes: [
        for (final g in groupes) g.versJson()
      ]));

  void _imprimer(BuildContext ctx, List<Map<String, Object?>> lignes, TotauxPecPersonnel t, String plage) {
    final c = ContexteEcran.of(ctx);
    final f = _f!;
    String choix(String nom, String tous) {
      final v = pilBorne(f, nom);
      if (v.isEmpty) return tous;
      final champs = axesPecPersonnel[nom]!;
      final l = lignes.where((x) => '${x[champs.$1]}' == v).firstOrNull;
      return l == null ? v : '${l[champs.$2]}';
    }

    BlocTableau synthese(String titre, String colonne, String axe) => BlocTableau(
        TableauEtat(colonnes: [
          ColonneEtat(libelle: colonne, valeur: (r) => r['libelle']),
          ColonneEtat(libelle: 'Prestations', valeur: (r) => r['lignes'], droite: true, somme: (r) => n(r['lignes'])),
          ColonneEtat(libelle: 'Valeur au tarif', valeur: (r) => m(r['valeur']), droite: true, somme: (r) => n(r['valeur'])),
        ], lignes: [
          for (final g in groupesPecPersonnel(lignes, axe)) g.versJson()
        ]),
        titre: titre);

    afficherApercu(
        ctx,
        PieceA4(
          titre: 'Prises en charge du personnel',
          sousTitre: 'Soins gratuits du personnel — hors comptabilité — $plage',
          reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
          utilisateur: acteur(c).nom,
          edite: c.aujourdhui,
          cartouche: [
            ('Période', plage),
            ('Agent', choix('agent', 'Tous les agents')),
            ('Service', choix('service', 'Tous les services')),
            ('Type de prestation', choix('type', 'Tous les types')),
            ('Prestations servies', nombre(t.lignes)),
            ('Valeur au tarif', money(t.valeur)),
            if (t.aValoriser > 0) ('Sans prix valorisé', nombre(t.aValoriser)),
          ],
          blocs: [
            synthese('Par agent', 'Agent', 'agent'),
            synthese('Par service', 'Service', 'service'),
            synthese('Par type de prestation', 'Type de prestation', 'type'),
            BlocTableau(
                TableauEtat(colonnes: [
                  ColonneEtat(libelle: 'Date', valeur: (l) => _date(l['date'])),
                  ColonneEtat(libelle: 'N° pièce', valeur: (l) => l['numero']),
                  ColonneEtat(libelle: 'Agent', valeur: (l) => l['agent']),
                  ColonneEtat(libelle: 'Service', valeur: (l) => l['service']),
                  ColonneEtat(libelle: 'Type', valeur: (l) => l['typeLibelle']),
                  ColonneEtat(libelle: 'Prestation', valeur: (l) => l['designation']),
                  ColonneEtat(libelle: 'Qté', valeur: (l) => nombre(n(l['quantite'])), droite: true),
                  ColonneEtat(libelle: 'Valeur au tarif', valeur: _valeur, droite: true, somme: (l) => n(l['valeur'])),
                ], lignes: lignes),
                titre: 'Détail des prestations servies'),
          ],
          signatures: const [Signature('L’agent de caisse'), Signature('La Direction', qualite: PaiQualite.daf)],
        ));
  }
}
