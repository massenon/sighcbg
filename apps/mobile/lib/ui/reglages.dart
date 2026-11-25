import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/editeur.dart';
import '../core/theme.dart';
import '../moteur/moteur_mobile.dart';
import 'commun.dart';

/// La version de l'application, telle que le build la porte (la page du simulateur affiche une version de démonstration).
const versionApplication = String.fromEnvironment('SIGH_VERSION', defaultValue: '0.1.0+1');

/// Ce que la page dit des droits : la date de la dernière livraison de la mère, ou « droits d'origine, pas encore synchronisés » (la matrice engendrée est alors
/// la graine, hors ligne).
String libelleMiseAJourDroits(EtatDroits d) {
  final t = d.majLe;
  if (t == null) return 'Droits d’origine, pas encore synchronisés';
  return 'Droits mis à jour le ${dateFR(t)} à ${heure(t)}';
}

/// Réglages : le profil et l'agent de ce téléphone, les trois garanties (verrouillage, effacement à distance, notifications) et la réinitialisation de
/// l'appairage. Ce que la page affiche comme « Activé » ne l'est que si c'est vrai : le verrouillage dépend du coffre du code PIN, les notifications ne
/// sont pas branchées (E1571), et l'écran le dit au lieu d'afficher « Activées ».
class EcranReglages extends StatelessWidget {
  const EcranReglages({super.key, required this.moteur, required this.profil, required this.agent, required this.verrouillageActif, this.apresReinitialisation, this.graineEditeur = graineEditeurBuild});
  final MoteurMobile moteur;
  /// La graine de l'éditeur portée par le build (`--dart-define-from-file`, hors dépôt) ; un test en passe une fictive.
  final String graineEditeur;
  final String profil, agent;
  final bool verrouillageActif;
  final VoidCallback? apresReinitialisation;

  Future<void> _reinitialiser(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text(mobReglagesConfirmation, key: const Key('reglages-confirmation')),
        actions: [
          TextButton(key: const Key('reinit-annuler'), onPressed: () => Navigator.of(c).pop(false), child: const Text('Annuler')),
          TextButton(key: const Key('reinit-ok'), onPressed: () => Navigator.of(c).pop(true), child: const Text('OK')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final messager = ScaffoldMessenger.of(context);
    try {
      mobControlerReinitialisation(moteur.etat.value.enAttente);
    } on RefusMobile catch (r) {
      messager.showSnackBar(SnackBar(content: Text('${r.motif} À faire : ${r.geste}.'), duration: const Duration(seconds: 8)));
      return;
    }
    if (moteur is ExtensionsMobile) await (moteur as ExtensionsMobile).reinitialiserAppairage();
    if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    apresReinitialisation?.call();
  }

  @override
  Widget build(BuildContext context) {
    final ext = moteur is ExtensionsMobile ? moteur as ExtensionsMobile : null;
    return Scaffold(
      appBar: AppBar(title: Text(mobLibelleEcran('parametres'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        FutureBuilder<String?>(
          future: ext?.appareil() ?? Future.value(null),
          builder: (context, snap) {
            final t = mobReglagesTelephone(profil: profil, agent: agent, appareil: snap.data, version: versionApplication);
            return CarteTitre(titre: mobReglagesCarte, enfants: [
              const Text('Profil', style: TextStyle(fontSize: 12)),
              Text(t.profil, key: const Key('reglages-profil'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              const Text('Agent', style: TextStyle(fontSize: 12)),
              Text(t.agent, key: const Key('reglages-agent'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text(t.appareil, key: const Key('reglages-appareil')),
            ]);
          },
        ),
        // Les DROITS : quand la clinique les a livrés pour la dernière fois, ou la vérité qu'ils sont ceux d'origine (sobre, une carte, deux lignes).
        ValueListenableBuilder<EtatDroits>(
          valueListenable: moteur.droits,
          builder: (_, d, __) => CarteTitre(titre: 'Droits de la clinique', enfants: [
            if (d.role != null) Text('Rôle : ${d.matrice.matrice.libelle(d.role!) ?? d.role}', key: const Key('reglages-droits-role')),
            Text(libelleMiseAJourDroits(d), key: const Key('reglages-droits'), style: TextStyle(fontWeight: FontWeight.w600, color: d.synchronises ? ThemeSigh.succes : ThemeSigh.attention)),
          ]),
        ),
        Card(
          child: Column(children: [
            for (final l in mobReglagesLignes)
              ListTile(
                key: Key('reglage-${l.titre}'),
                title: Text(l.titre),
                subtitle: Text(l.detail),
                trailing: Text(_fin(l), style: TextStyle(fontWeight: FontWeight.w700, color: _fin(l) == l.fin ? ThemeSigh.succes : ThemeSigh.attention)),
              ),
          ]),
        ),
        // L'ÉDITEUR et la MAÎTRISE D'ŒUVRE : lus de la graine du build, jamais écrits dans le code ; sans graine, « Non renseigné ».
        _carteEditeur(blocsEditeur(graineEditeur)),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          key: const Key('reinitialiser-appairage'),
          icon: const Icon(Icons.link_off),
          style: OutlinedButton.styleFrom(foregroundColor: ThemeSigh.danger),
          label: Text(mobReglagesBouton),
          onPressed: () => _reinitialiser(context),
        ),
      ]),
    );
  }

  Widget _carteEditeur(List<BlocEditeur> blocs) => CarteTitre(titre: 'Éditeur du logiciel', enfants: [
        if (blocs.isEmpty) const Text(nonRenseigne, key: Key('reglages-editeur-vide')),
        for (final (i, b) in blocs.indexed) ...[
          if (i > 0) const SizedBox(height: 8),
          Text(b.titre, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          for (final (j, l) in b.lignes.indexed) Text(l, key: Key('reglages-editeur-$i-$j'), style: TextStyle(fontWeight: j == 0 ? FontWeight.w700 : FontWeight.w400)),
        ],
      ]);

  /// Ce qui est VRAI de chaque garantie, à la place du badge de la page quand il mentirait.
  String _fin(MobLigneReglage l) => switch (l.titre) {
        'Verrouillage automatique' => verrouillageActif ? l.fin : 'Désactivé',
        'Notifications' => 'Non branchées',
        _ => l.fin,
      };
}
