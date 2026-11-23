import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'commun.dart';

/// `m8-etat-caisse-modalite` — « État de caisse par modalité » (Direction de Baguidi, 23/11/2026) : pour un jour ou une période, le total ENCAISSÉ par modalité (espèces, TPE, Mobile Money par
/// opérateur…), le nombre de versements, les contre-passations déduites, le total général (la somme des lignes) et les versements « hors jour » repérés. Un RAPPORT : il ne se saisit pas, il ne
/// porte aucune commande d'écriture. Les chiffres sont ceux du domaine ([etatCaisseParModalite]) ; l'écran n'additionne rien lui-même.
///
/// Écran ajouté au ruban (domaine Finances, Facturation & Caisse) par `DonneesNavigation.adapterManifeste` ; ses droits de lecture sont ceux de « Recettes par période ».
class EcranEtatCaisseModalite extends StatefulWidget with EcranMaquette {
  const EcranEtatCaisseModalite({super.key});

  @override
  String get titre => 'État de caisse par modalité';

  @override
  String get description => 'Le total encaissé par jour ou par période et par modalité (espèces, TPE, Mobile Money par opérateur), contre-passations déduites.';

  @override
  String get regle =>
      'L’état lit le journal des versements : chaque versement compte dans sa modalité (le Mobile Money par opérateur), une contre-passation se déduit de la modalité du versement annulé le jour où elle est écrite, et le total général est la somme des lignes. Un versement « hors jour » est repéré, jamais corrigé en silence. Une facture réglée avant les versements n’y figure pas : elle se lit à « Recettes par période ».';

  @override
  State<EcranEtatCaisseModalite> createState() => _EtatCaisseModaliteState();
}

class _EtatCaisseModaliteState extends State<EcranEtatCaisseModalite> {
  ControleurFormulaire? _f;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _f ??= ControleurFormulaire([
      const ChampDef(nom: 'du', libelle: 'Du', type: TypeChamp.date, col: ColChamp.tiers),
      const ChampDef(nom: 'au', libelle: 'Au (vide : le seul jour)', type: TypeChamp.date, col: ColChamp.tiers),
    ], {
      'du': iso(ContexteEcran.of(context).aujourdhui),
      'au': '',
    })
      ..addListener(() => setState(() {}));
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection(colVersements);
    final types = c.magasin.collection(colTypesVersement);
    return ListenableBuilder(
        listenable: Listenable.merge([col, types]),
        builder: (context, _) {
          final f = _f!;
          final du = '${f['du'] ?? ''}'.trim();
          final au = '${f['au'] ?? ''}'.trim();
          final plageInvalide = du.isEmpty || (au.isNotEmpty && au.compareTo(du) < 0);
          final e = plageInvalide ? null : etatCaisseParModalite(col.actives, debut: du, fin: au, typesFiches: types.toutes);
          final aConfirmer = avertissementAConfirmer(types.toutes, c.magasin.collection(colModalitesVersement).toutes);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CarteSigh(child: FormulaireSigh(controleur: f)),
            const SizedBox(height: 16),
            if (plageInvalide)
              const NoteSigh('Choisir le jour (« Du ») ; la date de fin ne peut pas précéder celle de début.',
                  key: Key('etatcaisse:plage'), ton: TonSigh.attention, icone: LucideIcons.calendarX)
            else ...[
              if (aConfirmer != null) ...[NoteSigh(aConfirmer, key: const Key('etatcaisse:aconfirmer'), ton: TonSigh.attention, icone: LucideIcons.triangleAlert), const SizedBox(height: 12)],
              KpiGrilleSigh(kpis: [
                KpiSigh(libelle: 'Total encaissé (net)', valeur: money(e!.totalNet), icone: LucideIcons.banknote, ton: TonSigh.succes, indice: '${dateFR(DateTime.parse(e.debut))}${e.fin == e.debut ? '' : ' → ${dateFR(DateTime.parse(e.fin))}'}'),
                KpiSigh(libelle: 'Versements', valeur: nombre(e.nombreVersements), icone: LucideIcons.receipt),
                KpiSigh(libelle: 'Contre-passations déduites', valeur: money(e.totalContrepasse), icone: LucideIcons.undo2, ton: e.totalContrepasse > 0 ? TonSigh.attention : TonSigh.neutre, indice: '${nombre(e.nombreContrepassations)} ligne(s)'),
                KpiSigh(libelle: 'Hors jour', valeur: nombre(e.horsJour.length), icone: LucideIcons.calendarClock, ton: e.horsJour.isNotEmpty ? TonSigh.attention : TonSigh.neutre),
              ]),
              const SizedBox(height: 16),
              CarteSigh(
                  titre: 'Encaissements par modalité',
                  sansRemplissage: true,
                  child: e.lignes.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('Aucun versement sur la période.', key: Key('etatcaisse:vide'), style: TextStyle(color: JetonsShell.slate500, fontSize: 14)))
                      : MiniTableauSigh(vide: 'Aucune donnée.', colonnes: [
                          ColonneMini('Modalité', (r) => '${r['libelle']}'),
                          ColonneMini('Versements', (r) => '${r['nombre']}', droite: true),
                          ColonneMini('Encaissé', (r) => m(r['encaisse']), droite: true),
                          ColonneMini('Contre-passé', (r) => m(r['contrepasse']), droite: true),
                          ColonneMini('Net', (r) => m(r['net']), droite: true),
                        ], lignes: [
                          for (final l in e.lignes)
                            {'libelle': l.libelle, 'nombre': l.nombre, 'encaisse': l.encaisse, 'contrepasse': l.contrepasse, 'net': l.net},
                          {'libelle': 'TOTAL GÉNÉRAL', 'nombre': e.nombreVersements, 'encaisse': e.totalEncaisse, 'contrepasse': e.totalContrepasse, 'net': e.totalNet},
                        ])),
              if (e.lignes.isNotEmpty) ...[
                const SizedBox(height: 8),
                Align(
                    alignment: Alignment.centerRight,
                    child: Text(money(e.totalNet), key: const Key('etatcaisse:total'), style: const TextStyle(color: JetonsShell.navy900, fontSize: 16, fontWeight: FontWeight.w700))),
              ],
              const SizedBox(height: 16),
              if (e.horsJour.isNotEmpty)
                CarteSigh(
                    titre: 'Versements hors jour',
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (final (i, h) in e.horsJour.indexed)
                        Padding(
                            key: Key('etatcaisse:horsjour:$i'),
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text('${h.numero} — ${h.sens == sensContrepassation ? 'contre-passation' : 'versement'} de ${money(h.montant)} (${h.libelle}) : ${h.motif}',
                                style: const TextStyle(fontSize: 14, color: JetonsShell.slate700))),
                    ]))
              else
                const NoteSigh('Aucun versement hors jour sur la période.', key: Key('etatcaisse:sans-horsjour'), ton: TonSigh.info, icone: LucideIcons.circleCheck),
            ],
          ]);
        });
  }
}
