import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart'
    show
        mobLibelleEcran,
        mobErrAReappairer,
        mobErrCleTournee,
        mobGesteErreurSync,
        mobMessageReappairage,
        mobExplicationSansService,
        mobGesteReappairage,
        mobPhraseCanal,
        mobPhraseDerniereSynchro,
        mobPhrasePublication,
        mobTexteErreurSync;

import '../core/theme.dart';
import '../moteur/moteur_mobile.dart';
import 'a_traiter.dart';
import 'appairage.dart';
import 'commun.dart';

/// L'ÉCRAN « SYNCHRONISATION » (Direction, 23/11/2026) : ce que le téléphone dit de lui-même, comme l'écran du poste. La dernière synchronisation RÉUSSIE avec sa date, les éléments en attente d'envoi, les
/// erreurs NOMMÉES sans jargon (jamais un code brut), l'état du canal et de l'interrupteur de publication de la clinique, la version du protocole, et le bouton « Synchroniser maintenant ». Cet écran est
/// l'appareil lui-même (hors matrice : sans lui le téléphone ne dirait pas ce qui lui arrive). Données lues, jamais recalculées ici ; l'heure vient de l'horloge injectée (les tests la fixent).
class EcranSynchronisation extends StatefulWidget {
  const EcranSynchronisation({super.key, required this.moteur, this.maintenant});
  final MoteurMobile moteur;
  final DateTime Function()? maintenant;

  @override
  State<EcranSynchronisation> createState() => _EtatSynchronisation();
}

class _EtatSynchronisation extends State<EcranSynchronisation> {
  bool _enCours = false;

  DateTime _now() => (widget.maintenant ?? DateTime.now)().toUtc();

  static String _date(DateTime d) {
    final l = d.toLocal();
    String d2(int n) => n.toString().padLeft(2, '0');
    return '${d2(l.day)}/${d2(l.month)}/${l.year} à ${d2(l.hour)}h${d2(l.minute)}';
  }

  Future<void> _synchroniser(ExtensionsSynchro ext) async {
    setState(() => _enCours = true);
    try {
      await ext.synchroniserMaintenant();
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.moteur;
    final ext = m is ExtensionsSynchro ? m as ExtensionsSynchro : null;
    return Scaffold(
      appBar: AppBar(title: Text(mobLibelleEcran('sync'))),
      body: ValueListenableBuilder<EtatMobile>(
        valueListenable: m.etat,
        builder: (context, e, _) {
          final t = Theme.of(context).textTheme;
          final erreur = mobTexteErreurSync(e.derniereErreur);
          return ListView(padding: const EdgeInsets.all(16), children: [
            CarteTitre(titre: 'Dernière synchronisation', enfants: [
              Text(mobPhraseDerniereSynchro(e.derniereSyncLe, _now()), key: const Key('synchro-derniere'), style: t.bodyMedium),
            ]),
            CarteTitre(titre: 'En attente d’envoi', enfants: [
              Text(
                  e.enAttente == 0
                      ? 'Rien n’attend : tout ce que vous avez saisi est parti.'
                      : '${e.enAttente} élément${e.enAttente > 1 ? 's' : ''} en attente d’envoi : ${e.enAttente > 1 ? 'ils sont gardés' : 'il est gardé'} sur le téléphone et ${e.enAttente > 1 ? 'partiront' : 'partira'} dès que la clinique répond.',
                  key: const Key('synchro-attente')),
              if (e.aTraiter > 0) ...[
                const SizedBox(height: 8),
                Text('${e.aTraiter} refus de la clinique à traiter.', key: const Key('synchro-a-traiter'), style: TextStyle(color: ThemeSigh.danger, fontWeight: FontWeight.w600)),
                TextButton(
                    key: const Key('synchro-ouvrir-a-traiter'),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ATraiter(moteur: m))),
                    child: const Text('Voir ce qui est refusé')),
              ],
            ]),
            CarteTitre(titre: 'Erreur', enfants: [
              Semantics(
                liveRegion: true,
                child: Text(erreur.isEmpty ? 'Aucune erreur à signaler.' : erreur, key: const Key('synchro-erreur'), style: t.bodyMedium?.copyWith(color: erreur.isEmpty ? null : ThemeSigh.danger)),
              ),
              // MESSAGE DÉDIÉ (24/11/2026) : chaque cas (relais injoignable, mère coupée, clé tournée, révoqué, à réappairer) dit AUSSI le geste à faire.
              if (erreur.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('À faire : ${mobGesteErreurSync(e.derniereErreur)}', key: const Key('synchro-geste'), style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              ],
              if ((e.derniereErreur == mobErrAReappairer || e.derniereErreur == 'jeton_invalide') && (e.nouveauRelais ?? '').isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('Adresse du nouveau relais : ${e.nouveauRelais}', key: const Key('synchro-nouveau-relais')),
              ],
              if (e.derniereErreur == mobErrAReappairer || e.derniereErreur == 'jeton_invalide' || e.derniereErreur == mobErrCleTournee) ...[
                const SizedBox(height: 8),
                SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    key: const Key('synchro-saisir-nouveau-code'),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (c) => EcranAppairage(moteur: m, reappairage: true, apres: () => Navigator.of(c).maybePop()))),
                    child: const Text('Saisir le nouveau code'),
                  ),
                ),
              ],
            ]),
            CarteTitre(titre: 'Canal', enfants: [
              Text(mobPhraseCanal(horsLigne: e.horsLigne, suspendu: e.suspendu), key: const Key('synchro-canal')),
              const SizedBox(height: 4),
              Text(mobPhrasePublication(e.suspendueLe), key: const Key('synchro-publication')),
              if (e.cleTourneeLe != null) ...[
                const SizedBox(height: 4),
                Text('Clé de ce téléphone renouvelée par la clinique le ${_date(e.cleTourneeLe!)} : le téléphone a suivi seul, rien à faire.', key: const Key('synchro-cle-tournee')),
              ],
              const SizedBox(height: 4),
              Text(e.protocole == null ? 'Version du protocole : pas encore connue (aucune réponse de la clinique).' : 'Version du protocole : ${e.protocole}', key: const Key('synchro-protocole')),
            ]),
            const SizedBox(height: 4),
            if (ext != null)
              SizedBox(
                height: 48,
                child: FilledButton.icon(
                  key: const Key('synchroniser-maintenant'),
                  onPressed: _enCours || e.suspendu ? null : () => _synchroniser(ext),
                  icon: _enCours ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.sync),
                  label: Text(_enCours ? 'Synchronisation…' : 'Synchroniser maintenant'),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

/// Le message de RÉAPPAIRAGE (Direction, 23/11/2026) : un téléphone déjà appairé SANS service le dit à l'ouverture, avec le bouton qui ouvre la saisie du NOUVEAU code. Tant qu'il n'est pas réapparié,
/// « Mon service » est absent ; le reste du téléphone fonctionne.
class BandeauReappairage extends StatelessWidget {
  const BandeauReappairage({super.key, required this.moteur, required this.agent, this.apres});
  final MoteurMobile moteur;
  final String agent;
  final VoidCallback? apres;

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('reappairage-requis'),
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: ThemeSigh.dangerFond, borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$mobMessageReappairage.', key: const Key('reappairage-message'), style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: ThemeSigh.danger, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          // Essai piloté du 25/11/2026 : ce qui marche encore et ce qui manque (le téléphone n'est pas « inutilisable » : seul « Mon service » est vide).
          Text(mobExplicationSansService, key: const Key('reappairage-explication')),
          const SizedBox(height: 4),
          Text(mobGesteReappairage, key: const Key('reappairage-geste')),
          const SizedBox(height: 8),
          SizedBox(
            height: 48,
            child: FilledButton(
              key: const Key('saisir-nouveau-code'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (c) => EcranAppairage(
                      moteur: moteur,
                      reappairage: true,
                      agentInitial: agent,
                      apres: () {
                        Navigator.of(c).maybePop();
                        apres?.call();
                      }))),
              child: const Text('Saisir le nouveau code'),
            ),
          ),
        ]),
      );
}
