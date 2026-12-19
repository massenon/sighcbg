import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/donnees_navigation.dart' show DonneesNavigation;
import '../core/icones.dart' as ic;
import '../core/jetons_shell.dart';

/// Le MÉGA-MENU HORIZONTAL EN RUBAN de la maquette : une rangée d'onglets (les domaines) et, dessous, un panneau blanc
/// avec UNE RANGÉE PAR MODULE dont les écrans sont des pastilles. Dérivé du manifeste et filtré par les droits : ni
/// domaine ni rangée vide. L'onglet du domaine de l'écran courant reste marqué même panneau replié.
class Ruban extends StatelessWidget {
  const Ruban(
      {super.key,
      required this.domaines,
      this.raccourcis = const [],
      required this.domaineOuvert,
      required this.ecranCourant,
      required this.panneauOuvert,
      required this.surDomaine,
      required this.surEcran,
      required this.surBascule});
  final List<DomaineRuban> domaines;

  /// LA LARGEUR sous laquelle la barre passe en « libellés compacts » (Direction, nuit du 08 au 09/12/2026 ; seuil mesuré par `ruban_largeur_1800_test.dart` : à 1 800 px,
  /// les quatorze rubans de l'administrateur de la mère tiennent en taille normale ; en dessous, marges et texte réduits).
  static const double largeurLibellesCompacts = 1800;

  /// Raccourcis permanents (Patients, Consultations, Pharmacie, Facturation) : un clic ouvre la page d'accueil du module.
  final List<RaccourciRuban> raccourcis;
  final String? domaineOuvert;
  final String? ecranCourant;
  final bool panneauOuvert;
  final ValueChanged<String> surDomaine;
  final ValueChanged<String> surEcran;
  final VoidCallback surBascule;

  @override
  Widget build(BuildContext context) {
    final ouvert = domaines.where((d) => d.nom == domaineOuvert).firstOrNull ??
        (domaines.isEmpty ? null : domaines.first);
    final domaineDeLEcran = domaines
        .where((d) =>
            d.rangees.any((r) => r.ecrans.any((e) => e.id == ecranCourant)))
        .firstOrNull;
    // « Libellés compacts » sous [largeurLibellesCompacts] : la MÊME taille pour les titres des rubans et pour les textes du méga-menu (Direction, 09/12/2026).
    final compact = MediaQuery.sizeOf(context).width < Ruban.largeurLibellesCompacts;
    return Material(
      color: JetonsShell.navy950,
      elevation: 6,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        // --- rangée d'onglets : un par domaine -------------------------------------------------------------------
        SizedBox(
          height: 40,
          child: Row(children: [
            Expanded(
              child: ListView(
                key: const Key('onglets-domaines'),
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(left: 8, top: 4),
                children: [
                  for (final d in domaines)
                    _Onglet(
                      key: Key('domaine-${d.nom}'),
                      compact: compact,
                      // Le libellé VISIBLE (« Poste mère » s'affiche « Réseau & Poste », A ter, 08/12/2026, nuit) ; la clé garde le nom technique.
                      libelle: DonneesNavigation.libelleRuban(d.nom),
                      icone: d.icone,
                      actif: panneauOuvert && ouvert?.nom == d.nom,
                      courant: domaineDeLEcran?.nom == d.nom,
                      surTap: () => surDomaine(d.nom),
                    ),
                  if (raccourcis.isNotEmpty)
                    Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 8),
                        child: Container(
                            width: 1, color: const Color(0x33FFFFFF))),
                  for (final r in raccourcis)
                    Padding(
                      padding: const EdgeInsets.only(right: 2),
                      child: InkWell(
                        key: Key('raccourci-${r.court}'),
                        onTap: () => surEcran(r.hub),
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(8)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(ic.icone(r.icone),
                                size: 15, color: JetonsShell.navy100),
                            const SizedBox(width: 6),
                            Text(r.court,
                                style: TextStyle(
                                    color: JetonsShell.navy100,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500)),
                          ]),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
                key: const Key('ruban-bascule'),
                onPressed: surBascule,
                icon: Icon(
                    panneauOuvert
                        ? LucideIcons.chevronUp
                        : LucideIcons.chevronDown,
                    size: 18,
                    color: JetonsShell.navy100),
                tooltip: panneauOuvert ? 'Replier le menu' : 'Déplier le menu'),
          ]),
        ),
        // Charte Baguidi : la DOUBLE LIGNE FINE rouge puis bleue de l'en-tête officiel (les deux traits du cœur du logo)
        // sépare la barre sombre du panneau du ruban ; toujours visible, panneau ouvert ou replié.
        Container(key: const Key('ruban-filet-coeur'), height: 2, color: JetonsShell.coeur500),
        Container(key: const Key('ruban-filet-sante'), height: 2, color: JetonsShell.sante600),
        // --- panneau : une rangée par module ----------------------------------------------------------------------
        if (panneauOuvert && ouvert != null)
          Container(
            key: const Key('panneau-ruban'),
            color: Colors.white,
            constraints: const BoxConstraints(maxHeight: 360),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Column(children: [
                for (final r in ouvert.rangees.where((r) => r.auRuban))
                  _Rangee(
                      rangee: r, ecranCourant: ecranCourant, surEcran: surEcran, compact: compact)
              ]),
            ),
          ),
      ]),
    );
  }
}

class _Onglet extends StatelessWidget {
  const _Onglet(
      {super.key,
      required this.libelle,
      required this.icone,
      required this.actif,
      required this.courant,
      required this.surTap,
      this.compact = false});
  final String libelle;

  /// « Libellés compacts » (Direction, nuit du 08 au 09/12/2026) : sous [Ruban.largeurLibellesCompacts], marges et texte réduits ; jamais de libellé coupé ni de ruban caché.
  final bool compact;
  final String? icone;
  final bool actif;
  final bool courant;
  final VoidCallback surTap;

  @override
  Widget build(BuildContext context) {
    final fond = actif ? Colors.white : Colors.transparent;
    final couleur = actif ? JetonsShell.navy900 : JetonsShell.navy100;
    return Padding(
      padding: const EdgeInsets.only(right: 2),
      child: InkWell(
        onTap: surTap,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
        child: Container(
          height: 36,
          padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 14),
          decoration: BoxDecoration(
            color: fond,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
            // « ribbon-tab-current » : l'onglet du domaine de la page reste marqué même panneau replié,
            // souligné de ROUGE CŒUR (charte Baguidi, PRD P1-1).
            border: !actif && courant
                ? const Border(
                    bottom: BorderSide(color: JetonsShell.coeur500, width: 3))
                : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(ic.icone(this.icone), size: compact ? 14 : 16, color: couleur),
            SizedBox(width: compact ? 5 : 8),
            Text(libelle,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                    color: couleur,
                    fontSize: JetonsShell.tailleTexteRuban(compact: compact),
                    fontWeight:
                        actif || courant ? FontWeight.w600 : FontWeight.w500)),
          ]),
        ),
      ),
    );
  }
}

class _Rangee extends StatelessWidget {
  const _Rangee(
      {required this.rangee,
      required this.ecranCourant,
      required this.surEcran,
      this.compact = false});
  final RangeeRuban rangee;

  /// La taille du texte suit celle des titres des rubans ([JetonsShell.tailleTexteRuban]).
  final bool compact;
  final String? ecranCourant;
  final ValueChanged<String> surEcran;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: JetonsShell.slate100))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 240,
          child: InkWell(
            onTap: () => surEcran(rangee.hub),
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(children: [
                Icon(ic.icone(rangee.icone),
                    size: 15, color: JetonsShell.navy700),
                const SizedBox(width: 8),
                // À la taille des titres des rubans, un titre long PASSE À LA LIGNE plutôt que d'être coupé (jamais de libellé tronqué).
                Expanded(
                    child: Text(rangee.label.toUpperCase(),
                        style: TextStyle(
                            color: JetonsShell.slate500,
                            fontSize: JetonsShell.tailleTexteRuban(compact: compact),
                            fontWeight: FontWeight.w600,
                            letterSpacing: .3))),
              ]),
            ),
          ),
        ),
        Expanded(
          child: Wrap(
            spacing: 2,
            runSpacing: 0,
            children: [
              for (final e in rangee.ecrans)
                _Pastille(
                    ecran: e,
                    libelle: rangee.libellesRuban[e.id],
                    courant: e.id == ecranCourant,
                    compact: compact,
                    surTap: () => surEcran(e.id))
            ],
          ),
        ),
      ]),
    );
  }
}

class _Pastille extends StatelessWidget {
  const _Pastille(
      {required this.ecran, required this.courant, required this.surTap, this.libelle, this.compact = false});
  final EcranNav ecran;

  /// La taille du texte suit celle des titres des rubans ([JetonsShell.tailleTexteRuban]).
  final bool compact;

  /// Le libellé du ruban quand il diffère de celui de l'écran (lien « Importation de données »).
  final String? libelle;
  final bool courant;
  final VoidCallback surTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: Key('pastille-${ecran.id}'),
      onTap: surTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
            color: courant ? JetonsShell.navy900 : Colors.transparent,
            borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(ic.icone(ecran.icone),
              size: 15, color: courant ? Colors.white : JetonsShell.slate500),
          const SizedBox(width: 8),
          Text(libelle ?? ecran.label,
              style: TextStyle(
                  color: courant ? Colors.white : JetonsShell.slate700,
                  fontSize: JetonsShell.tailleTexteRuban(compact: compact),
                  fontWeight: FontWeight.w400)),
        ]),
      ),
    );
  }
}
