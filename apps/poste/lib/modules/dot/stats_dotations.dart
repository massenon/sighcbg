import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/dotations_poste.dart' show seuilsAlerteDotations;
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/filtres_tableau_bord.dart';
import 'commun_dot.dart';


/// `pil-stats-dotations` — « Statistiques des dotations & action sociale » (Direction, 08/12/2026 au soir) : ruban Pilotage, méga-menu « Pilotage & analyse ». LECTURE SEULE :
/// aucune commande d'écriture. Quatre indicateurs (fonds reçus, montant consommé, solde disponible, patients aidés), la consommation par fonds, par donateur, par service et par
/// motif, le coût des soins et des médicaments offerts, les enveloppes proches de l'épuisement ou de l'expiration. Tout est calculé par le domaine (`dotStatistiques`), à partir des
/// règles des dotations : aucun solde recopié, aucun nom de patient (les dossiers se comptent), « non calculable » jamais écrit zéro.
class EcranStatsDotations extends StatefulWidget with EcranMaquette {
  const EcranStatsDotations({super.key});

  @override
  String get titre => 'Statistiques des dotations & action sociale';

  @override
  String get description => 'Fonds reçus, consommation par fonds, donateur, service et motif, coût des soins et médicaments offerts, enveloppes à surveiller.';

  @override
  State<EcranStatsDotations> createState() => _EtatStatsDotations();
}

class _EtatStatsDotations extends State<EcranStatsDotations> {
  /// LES FILTRES DU KIT (lot 1, E3, 08/12/2026) : période prédéfinie ou libre, fonds, donateur, service, motif ; « Exporter » et « Imprimer » au bandeau (E1).
  List<ChampDef?> _axes(ContexteEcran c) {
    final envs = c.magasin.collection(dotColEnveloppes).actives;
    final donateurs = c.magasin.collection(dotColDonateurs).actives;
    return [
      ChampDef(nom: 'fonds', libelle: 'Fonds', type: TypeChamp.select, options: [const OptionChamp('', 'Tous'), for (final e in envs) OptionChamp('${e['id']}', '${e['libelle'] ?? e['numero']}')]),
      ChampDef(nom: 'donateur', libelle: 'Donateur', type: TypeChamp.select, options: [const OptionChamp('', 'Tous'), for (final d in donateurs) OptionChamp('${d['id']}', '${d['nom']}')]),
      ChampDef(nom: 'service', libelle: 'Service', type: TypeChamp.select, options: [
        const OptionChamp('', 'Tous'),
        ...optionsDot(dotSecteurs),
        const OptionChamp(dotServiceNonAttribue, 'Service non attribué'),
      ]),
      ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.select, options: [
        const OptionChamp('', 'Tous'),
        ...optionsDot(dotMotifs),
        const OptionChamp(dotMotifNonRenseigne, 'Motif non renseigné'),
      ]),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return KeyedSubtree(
        key: const Key('statdot:filtres'),
        child: FiltresTableauBord(
        nom: 'statistiques-dotations',
        titre: 'Statistiques des dotations & action sociale',
        ecoute: Listenable.merge([
          for (final x in [dotColEnveloppes, dotColDonateurs, colVersements, 'factures', dotColPrisesEnCharge, dotColCampagnes, 'mouvements']) m.collection(x),
        ]),
        axes: _axes,
        construire: (context, fl, sortie) {
          // Sans période posée : toute la période (une borne vide est ouverte, `dotStatistiques`).
          String v(String k) => fl[k];
          // Les seuils des enveloppes à surveiller : paramètres datés (`dotations.alerteEpuisementPct`, `dotations.alerteExpirationJours`), proposition à valider.
          final seuils = seuilsAlerteDotations(m, c.aujourdhui);
          final s = dotStatistiques(
            enveloppes: m.collection(dotColEnveloppes).actives,
            donateurs: m.collection(dotColDonateurs).actives,
            versements: m.collection(colVersements).toutes,
            factures: m.collection('factures').toutes,
            pecs: m.collection(dotColPrisesEnCharge).actives,
            campagnes: m.collection(dotColCampagnes).actives,
            mouvements: m.collection('mouvements').actives,
            du: v('du'),
            au: v('au'),
            jour: iso(c.aujourdhui),
            fonds: v('fonds'),
            donateur: v('donateur'),
            service: v('service'),
            motif: v('motif'),
            seuilEpuisementPct: seuils.epuisementPct,
            joursAvantExpiration: seuils.expirationJours,
          );
          String nc(double? x) => x == null ? 'Non calculable' : money(x);
          Widget agregat(String cle, String titre, List<DotAgregat> l) => TableauSigh(
                key: Key('statdot:$cle'),
                titre: titre,
                nomExport: 'statistiques-dotations-$cle',
                proposerImport: false,
                recherche: false,
                messageVide: 'Aucune consommation sur la période.',
                colonnes: [
                  const ColonneTableau(cle: 'libelle', libelle: 'Libellé'),
                  ColonneTableau(cle: 'montant', libelle: 'Montant consommé', droite: true, texte: (r) => money(r['montant']), valeurExport: (r) => r['montant']),
                  const ColonneTableau(cle: 'patients', libelle: 'Dossiers aidés', droite: true),
                ],
                lignes: [for (final a in l) <String, Object?>{'id': a.cle, ...a.versJson()}],
              );
          for (final (rub, l) in [('Par fonds', s.parFonds), ('Par donateur', s.parDonateur), ('Par service', s.parService), ('Par motif', s.parMotif)]) {
            for (final a in l) {
              sortie.ligne(rub, a.libelle, money(a.montant));
            }
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KpiGrilleSigh(kpis: sortie.kpis([
              KpiSigh(libelle: 'Fonds reçus', valeur: money(s.fondsRecus), indice: 'enveloppes financières validées', icone: LucideIcons.handCoins, ton: TonSigh.info),
              KpiSigh(libelle: 'Montant consommé', valeur: money(s.consomme), indice: 'soins réglés par les dotations', icone: LucideIcons.heartHandshake, ton: TonSigh.neutre),
              KpiSigh(libelle: 'Solde disponible', valeur: money(s.soldeDisponible), indice: 'enveloppes actives, au jour', icone: LucideIcons.piggyBank, ton: TonSigh.succes),
              KpiSigh(libelle: 'Patients aidés', valeur: '${s.patientsAides}', indice: 'dossiers, sans nom', icone: LucideIcons.users, ton: TonSigh.info),
            ])),
            const SizedBox(height: 16),
            agregat('fonds', 'Consommation par fonds', s.parFonds),
            const SizedBox(height: 16),
            agregat('donateurs', 'Consommation par donateur', s.parDonateur),
            const SizedBox(height: 16),
            agregat('services', 'Consommation par service', s.parService),
            const SizedBox(height: 16),
            agregat('motifs', 'Consommation par motif', s.parMotif),
            const SizedBox(height: 16),
            CarteSigh(
                key: const Key('statdot:couts'),
                titre: 'Coût des soins et des médicaments offerts',
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  DescListeSigh([
                    ('Coût clinique des soins réglés par une dotation', nc(s.couts.coutClinique)),
                    ('Part dotation', money(s.couts.partDotation)),
                    ('Part assureur', nc(s.couts.partAssureur)),
                    ('Part patient', nc(s.couts.partPatient)),
                    ('Médicaments donnés remis (quantité)', nombre(s.couts.medicamentsQuantite)),
                    ('Valeur estimée des médicaments remis', nc(s.couts.medicamentsValeur)),
                  ]),
                  const SizedBox(height: 6),
                  const Text('« Non calculable » : une pièce introuvable, ou un filtre de service ou de motif qui ne porte que sur une part des pièces ; jamais zéro.',
                      style: TextStyle(color: JetonsShell.slate500, fontSize: 11)),
                ])),
            const SizedBox(height: 16),
            TableauSigh(
              key: const Key('statdot:alertes'),
              titre: 'Enveloppes proches de l’épuisement ou de l’expiration',
              nomExport: 'statistiques-dotations-alertes',
              proposerImport: false,
              recherche: false,
              messageVide: 'Aucune enveloppe à surveiller.',
              colonnes: [
                const ColonneTableau(cle: 'libelle', libelle: 'Enveloppe'),
                ColonneTableau(cle: 'raison', libelle: 'Raison', texte: (r) => r['raison'] == 'epuisement' ? 'Bientôt épuisée' : 'Expire bientôt'),
                ColonneTableau(cle: 'solde', libelle: 'Solde', droite: true, texte: (r) => money(r['solde']), valeurExport: (r) => r['solde']),
                ColonneTableau(cle: 'tauxRestant', libelle: 'Reste', droite: true, texte: (r) => '${nombre(r['tauxRestant'])} %'),
                ColonneTableau(cle: 'joursRestants', libelle: 'Jours avant expiration', droite: true, texte: (r) => r['joursRestants'] == null ? '—' : '${r['joursRestants']}'),
              ],
              lignes: [for (final (i, a) in s.alertes.indexed) <String, Object?>{'id': '$i', 'libelle': a.libelle, ...a.versJson()}],
            ),
            const SizedBox(height: 6),
            Text(
                'Seuils proposés, à valider (paramètres de la clinique) : solde au plus ${nombre(seuils.epuisementPct)} % du montant alloué, expiration dans ${seuils.expirationJours} jours.',
                key: const Key('statdot:seuils-a-valider'),
                style: const TextStyle(color: JetonsShell.slate500, fontSize: 11)),
          ]);
        }));
  }
}
