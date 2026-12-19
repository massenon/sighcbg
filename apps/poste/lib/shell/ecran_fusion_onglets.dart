import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/donnees_navigation.dart';
import '../core/jetons_shell.dart';
import '../kit/kit.dart';
import 'contexte_ecran.dart';

/// L'onglet que pose un LIEN PROFOND vers l'identifiant d'un écran absorbé par une fusion (Direction, 08/12/2026 au soir) : la coque ouvre l'écran fusionné
/// ([DonneesNavigation.ecranOuvert]) et pose ici l'onglet demandé, consommé UNE fois par l'écran fusionné. Même principe que `FiltreDeLien`, relais à part pour ne
/// jamais écraser un filtre posé par une notification.
class OngletDeLien {
  OngletDeLien._();
  static ({String ecran, String onglet})? _prochain;

  static void poser(String ecran, String onglet) => _prochain = (ecran: ecran, onglet: onglet);

  /// L'onglet posé pour cet écran, effacé à la lecture ; `null` sinon.
  static String? consommer(String ecran) {
    final p = _prochain;
    if (p == null || p.ecran != ecran) return null;
    _prochain = null;
    return p.onglet;
  }
}

/// Un onglet d'un écran fusionné : l'identifiant de l'écran d'origine (ses droits, son contexte), son libellé, et l'écran lui-même (jamais réécrit).
class OngletFusionne {
  const OngletFusionne(this.ecran, this.libelle, this.construire);
  final String ecran;
  final String libelle;
  final Widget Function() construire;
}

/// UN ÉCRAN À ONGLETS QUI FUSIONNE DEUX ÉCRANS (Direction, 08/12/2026 au soir) : « Prêts et avances » + « Avances sur salaire », « Identité & papier à en-tête » + « Papier à
/// en-tête officiel », « Ordonnances » + « Prescriptions ». Aucune fonction ni aucun droit n'est perdu :
///  * chaque onglet est l'écran d'ORIGINE, monté sous SON contexte (son identifiant, ses droits : ceux que la matrice en force lui donne ; l'onglet de l'écran qui reste n'est
///    jamais ouvert par la seule union, [DonneesNavigation.ongletPropreOuvert]) ; ses commandes d'en-tête sont reprises en tête de l'onglet ;
///  * un onglet que le rôle n'ouvre pas est ABSENT (jamais grisé) ; l'écran fusionné est ouvert à qui ouvrait l'un OU l'autre (union, [DonneesNavigation.adapterMatrice]) ;
///  * un lien vers l'ancien identifiant ouvre l'onglet correspondant ([OngletDeLien]).
class EcranFusionOnglets extends StatefulWidget with EcranMaquette {
  const EcranFusionOnglets({super.key, required this.id, required this.titreFusion, required this.descriptionFusion, required this.onglets});
  final String id;
  final String titreFusion;
  final String descriptionFusion;
  final List<OngletFusionne> onglets;

  @override
  String get titre => titreFusion;

  @override
  String get description => descriptionFusion;

  @override
  State<EcranFusionOnglets> createState() => _EcranFusionOngletsState();
}

class _EcranFusionOngletsState extends State<EcranFusionOnglets> {
  String? _ancre;

  @override
  void initState() {
    super.initState();
    _ancre = OngletDeLien.consommer(widget.id);
  }

  /// Le droit d'un onglet pour le rôle : celui de l'écran d'origine. Sans données de navigation (test nu), celui de l'écran ouvert.
  Droit _droitOnglet(ContexteEcran c, String ecran) {
    final d = c.donnees;
    if (d == null) return c.droit;
    // L'onglet de l'écran qui reste n'est jamais ouvert par la seule union (voir [DonneesNavigation.ongletPropreOuvert]).
    if (ecran == widget.id && !d.ongletPropreOuvert(c.role, ecran)) return Droit.aucun;
    final brut = d.matrice.droit(c.role, ecran);
    // La coque a pu restreindre l'écran ouvert (poste rattaché : lecture seule de ce qui s'écrit à la mère) : la même restriction vaut pour chaque onglet.
    final borne = !c.droit.editer && d.matrice.droit(c.role, c.ecranId).editer;
    return borne ? Droit(voir: brut.voir, editer: false, annuler: false) : brut;
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    // Un lien vers l'ancien identifiant alors que l'écran fusionné est DÉJÀ ouvert : l'onglet change (la clé de la barre d'onglets suit l'ancre).
    final lien = OngletDeLien.consommer(widget.id);
    if (lien != null) _ancre = lien;
    final visibles = [
      for (final o in widget.onglets)
        if (_droitOnglet(c, o.ecran).voir) (o, _droitOnglet(c, o.ecran)),
    ];
    if (visibles.isEmpty) {
      return const NoteSigh('Aucun onglet de cet écran n’est ouvert à votre profil.', ton: TonSigh.neutre);
    }
    return OngletsSigh(
        key: Key('fusion:${widget.id}:${_ancre ?? ''}'),
        ancre: _ancre,
        onglets: [
          for (final (o, droit) in visibles)
            OngletDef(
                id: o.ecran,
                libelle: o.libelle,
                construire: (_) => ContexteEcran(
                    key: Key('fusion:onglet:${o.ecran}'),
                    ecranId: o.ecran,
                    role: c.role,
                    droit: droit,
                    magasin: c.magasin,
                    aller: c.aller,
                    utilisateur: c.utilisateur,
                    agentConnecte: c.agentConnecte,
                    horloge: c.horloge,
                    ouvre: c.ouvre,
                    donnees: c.donnees,
                    child: Builder(builder: (ctx) {
                      final w = o.construire();
                      final actions = w is EcranMaquette ? w.actionsEntete(ctx) : const <Widget>[];
                      final regle = w is EcranMaquette ? w.regle : null;
                      final description = w is EcranMaquette ? w.description : null;
                      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                        // La description et la règle de l'écran d'origine restent dites (elles étaient dans l'en-tête de sa page).
                        if (description != null && description.trim().isNotEmpty) ...[
                          Text(sansBalises(description), key: Key('fusion:description:${o.ecran}'), style: const TextStyle(color: JetonsShell.slate600, fontSize: 13)),
                          const SizedBox(height: 4),
                        ],
                        if (regle != null && regle.trim().isNotEmpty) ...[
                          Text(sansBalises(regle), key: Key('fusion:regle:${o.ecran}'), style: const TextStyle(color: JetonsShell.slate500, fontSize: 11)),
                          const SizedBox(height: 8),
                        ],
                        if (actions.isNotEmpty) ...[
                          Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: actions),
                          const SizedBox(height: 12),
                        ],
                        w,
                      ]);
                    }))),
        ]);
  }
}
