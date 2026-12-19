import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_sync/sigh_sync.dart' show accesEmpreinteLisible;

import '../../core/config_clinique.dart';
import '../../core/demande_acces_poste.dart';
import '../../core/jetons_shell.dart';
import '../../core/service_installation.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_autonome.dart';
import 'acc_ecrans.dart';
import 'acc_gabarit.dart';

/// LA DEMANDE D'ACCÈS D'UN POSTE FILEUL (décision de la Direction du 24/11/2026) : l'onglet « Demander l'accès » de « Rejoindre une clinique », et l'écran d'état « En attente de
/// rattachement ». Le mot de passe est haché sur ce poste ; la demande ne transporte que l'empreinte. Aucune inscription libre : un administrateur de la clinique approuve.
class PanneauDemandeAcces extends StatefulWidget {
  const PanneauDemandeAcces({super.key});
  @override
  State<PanneauDemandeAcces> createState() => _EtatPanneauDemande();
}

class _EtatPanneauDemande extends State<PanneauDemandeAcces> {
  final _nom = TextEditingController();
  final _id = TextEditingController();
  final _mdp = TextEditingController();
  final _conf = TextEditingController();
  final _adresse = TextEditingController();
  String? _role;

  /// « Saisir l'adresse manuellement » : un chemin réservé, replié, pour ne pas bloquer un poste dont l'installation n'a pas posé l'adresse de la clinique.
  bool _manuel = false;
  String? _erreur;

  bool _occupe = false;

  @override
  void initState() {
    super.initState();
    _mdp.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    for (final c in [_nom, _id, _mdp, _conf, _adresse]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _envoyer(List<DaRole> roles) async {
    if (_occupe) return;
    final x = ContexteAutonome.of(context);
    // L'adresse et l'empreinte viennent de la CONFIGURATION posée à l'installation ; l'empreinte connue est vérifiée en silence (`CLINIQUE_NON_RECONNUE`).
    final config = ConfigCliniquePoste.valeur.value;
    setState(() {
      _occupe = true;
      _erreur = null;
    });
    final r = await ServiceDemandeAcces.de(x.magasin).deposer(
        adresse: config.vide ? _adresse.text : config.adresseDemande,
        nom: _nom.text,
        identifiant: _id.text,
        role: _role ?? '',
        motDePasse: _mdp.text,
        confirmation: _conf.text,
        roles: roles,
        empreinteClinique: config.empreinte,
        parRelais: config.vide ? _adresse.text.trim().toLowerCase().startsWith('https://') : config.relais.isNotEmpty,
        maintenant: x.maintenant);
    if (!mounted) return;
    setState(() {
      _occupe = false;
      _erreur = r == null ? null : '${r.motif} ${r.geste}.';
    });
    if (r == null) {
      _mdp.clear();
      _conf.clear();
      // L'écran d'index montre désormais l'état de la demande (« En attente de rattachement »).
      x.aller('index');
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = ContexteAutonome.of(context);
    final m = x.donnees?.matrice;
    final roles = ServiceDemandeAcces.rolesProposes(m,
        gestes: m == null ? null : DroitsGestes(fiches: x.magasin.collection('rbac').actives, estArchive: m.estArchive, ecranActif: m.ecranActif));
    return ValueListenableBuilder<ConfigClinique>(valueListenable: ConfigCliniquePoste.valeur, builder: (_, config, __) => _formulaire(roles, config));
  }

  Widget _formulaire(List<DaRole> roles, ConfigClinique config) {
    // Sans configuration de la clinique : un message clair et le chemin manuel, replié ; aucun champ tant que l'adresse manque.
    if (config.vide && !_manuel) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const NoteSigh('Ce poste n’a pas encore l’adresse de la clinique : demandez-la à l’administrateur ou utilisez un code d’appairage.',
            key: Key('dac:sans-adresse'), ton: TonSigh.attention, icone: LucideIcons.mapPinOff),
        const SizedBox(height: 12),
        Align(
            alignment: Alignment.centerLeft,
            child: LienAcces('Saisir l’adresse manuellement', key: const Key('dac:manuel'), onTap: () => setState(() => _manuel = true))),
      ]);
    }
    // Aucun texte explicatif sous l'onglet (Direction, 24/11/2026, image 169) : la règle reste (approbation à la mère, mot de passe chiffré sur le poste).
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Nom complet et rôle souhaité sur UNE ligne (Direction, 02/12/2026).
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: ChampAcces(cle: const Key('dac:nom'), libelle: 'Nom complet', controleur: _nom, indicatif: 'NOM Prénom')),
        const SizedBox(width: 16),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const LibelleChamp('Rôle souhaité'),
          SelecteurSigh(
            key: const Key('dac:role'),
            libelle: 'Rôle souhaité',
            indicatif: roles.isEmpty ? 'Aucun rôle disponible' : 'Choisir le rôle',
            valeur: _role ?? '',
            options: [for (final r in roles) OptionChamp(r.id, r.libelle)],
            surChange: (v) => setState(() => _role = v.isEmpty ? null : v),
          ),
        ])),
      ]),
      const SizedBox(height: 16),
      ChampAcces(cle: const Key('dac:identifiant'), libelle: 'Identifiant', controleur: _id, indicatif: 'prenom.nom'),
      const SizedBox(height: 16),
      ChampAcces(cle: const Key('dac:motdepasse'), libelle: 'Mot de passe', controleur: _mdp, indicatif: '••••••••••••', masque: true),
      const SizedBox(height: 16),
      ChampAcces(cle: const Key('dac:confirmation'), libelle: 'Confirmer le mot de passe', controleur: _conf, indicatif: '••••••••••••', masque: true),
      const SizedBox(height: 12),
      reglesPolitiqueAcces(_mdp.text, _id.text.trim()),
      const SizedBox(height: 16),
      if (_manuel && config.vide) ChampAcces(cle: const Key('dac:adresse'), libelle: 'Adresse de la clinique', controleur: _adresse, indicatif: 'https://relais.exemple.bj'),
      if (_erreur != null) Padding(padding: const EdgeInsets.only(top: 16), child: MessageErreurAcces(_erreur!)),
      const SizedBox(height: 16),
      BoutonSigh(
          key: const Key('dac:envoyer'),
          libelle: _occupe ? 'Envoi…' : 'Envoyer la demande',
          taille: TailleBouton.lg,
          icone: LucideIcons.send,
          onPressed: _occupe ? null : () => _envoyer(roles)),
    ]);
  }
}

/// « EN ATTENTE DE RATTACHEMENT » : l'état de la demande (envoyée le, en attente, approuvée, refusée avec motif, expirée), « Renvoyer » et « Annuler la demande ». Le poste n'a aucune
/// donnée de la clinique tant que la demande n'est pas approuvée. Une sonde interroge la clinique à intervalle ; l'approbation rattache le poste sans saisie de code.
class EcranAttenteRattachement extends StatefulWidget {
  const EcranAttenteRattachement({super.key, this.intervalle = const Duration(seconds: 10)});
  final Duration intervalle;
  @override
  State<EcranAttenteRattachement> createState() => _EtatAttente();
}

class _EtatAttente extends State<EcranAttenteRattachement> {
  ServiceDemandeAcces? _service;
  bool _occupe = false;
  String? _message;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_service == null) {
      _service = ServiceDemandeAcces.de(ContexteAutonome.of(context).magasin);
      if (widget.intervalle > Duration.zero) _service!.sonder(widget.intervalle);
    }
  }

  @override
  void dispose() {
    _service?.arreterSonde();
    super.dispose();
  }

  Future<void> _renvoyer() async {
    if (_occupe) return;
    setState(() => _occupe = true);
    final r = await _service!.actualiser(maintenant: ContexteAutonome.of(context).maintenant);
    if (!mounted) return;
    setState(() {
      _occupe = false;
      _message = r == null ? null : '${r.motif} ${r.geste}.';
    });
  }

  /// « Relancer l'administrateur » : la mère reçoit la relance comme une notification ; au plus une par délai réglé (`RELANCE_TROP_RAPPROCHEE`, dit avec l'heure possible).
  Future<void> _relancer() async {
    if (_occupe) return;
    setState(() => _occupe = true);
    final r = await _service!.relancer(maintenant: ContexteAutonome.of(context).maintenant);
    if (!mounted) return;
    setState(() {
      _occupe = false;
      _message = r == null ? null : '${r.motif} ${r.geste}.';
      _relance = r == null;
    });
  }

  bool _relance = false;

  Future<void> _annuler() async {
    final ok = await confirmerSigh(context,
        titre: 'Annuler la demande ?', message: 'La clinique est prévenue si elle a reçu la demande. Vous pourrez en déposer une nouvelle.', libelleOk: 'Annuler la demande');
    if (!ok || !mounted) return;
    await _service!.annuler();
    if (mounted) ContexteAutonome.of(context).aller('index');
  }

  static String _date(int? ms) {
    if (ms == null) return '—';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String z(int n) => n.toString().padLeft(2, '0');
    return '${z(d.day)}/${z(d.month)}/${d.year} à ${z(d.hour)}:${z(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final x = ContexteAutonome.of(context);
    return ListenableBuilder(
        listenable: _service!,
        builder: (_, __) {
          final d = _service!.demande;
          if (d == null) return const SizedBox.shrink();
          final m = x.donnees?.matrice;
          String libelle(String r) => m?.libelle(r) ?? r;
          final (ton, icone) = switch (d.etat) {
            daEtatRefusee || daEtatBloquee || daEtatExpiree => (TonSigh.danger, LucideIcons.circleX),
            daEtatApprouvee || daEtatRattache => (TonSigh.succes, LucideIcons.circleCheck),
            daEtatNonEnvoyee => (TonSigh.attention, LucideIcons.cloudOff),
            _ => (TonSigh.info, LucideIcons.hourglass),
          };
          final close = const {daEtatRefusee, daEtatBloquee, daEtatExpiree, daEtatAnnulee}.contains(d.etat);
          return SceneAcces(
            icone: LucideIcons.hourglass,
            titre: 'En attente de rattachement',
            sousTitre: 'Ce poste a demandé l’accès à la clinique. Il ne détient aucune donnée de la clinique tant que la demande n’est pas approuvée.',
            corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              NoteSigh(daPhraseEtatPoste(d.etat, motif: d.motif), key: const Key('dac:etat'), ton: ton, icone: icone),
              const SizedBox(height: 12),
              _ligne('Statut', daLibelleEtat(d.etat), cle: 'dac:statut'),
              _ligne('Demande envoyée le', d.envoyeeLe == null ? 'pas encore (clinique injoignable)' : _date(d.envoyeeLe)),
              _ligne('Nom', d.nom),
              _ligne('Identifiant', d.identifiant),
              _ligne('Rôle souhaité', libelle(d.role)),
              if (d.roleAccorde != null && d.roleAccorde != d.role) _ligne('Rôle accordé', libelle(d.roleAccorde!), cle: 'dac:role-accorde'),
              _ligne('Chemin', d.parRelais ? 'Par le relais (Internet)' : 'Réseau de la clinique', cle: 'dac:chemin'),
              _ligne(d.parRelais ? 'Adresse du relais' : 'Adresse de la mère', d.adresse),
              if (d.parRelais && d.etat == daEtatEnAttente)
                _ligne('Reçue par la clinique', d.relevee ? 'oui' : 'pas encore (la mère relèvera le relais)', cle: 'dac:relevee'),
              if (d.kid != null) _ligne('Empreinte de la clinique', accesEmpreinteLisible(d.kid!)),
              if (d.expireLe != null && d.etat == daEtatEnAttente) _ligne('Valable jusqu’au', _date(d.expireLe)),
              if (d.decideLe != null) _ligne('Décision le', _date(d.decideLe)),
              if (d.relanceLe != null) _ligne('Dernière relance', _date(d.relanceLe), cle: 'dac:derniere-relance'),
              if (_message != null) Padding(padding: const EdgeInsets.only(top: 12), child: MessageErreurAcces(_message!)),
              if (_relance && _message == null)
                const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: NoteSigh('L’administrateur est relancé : la clinique a reçu la relance.', key: Key('dac:relance-ok'), ton: TonSigh.succes, icone: LucideIcons.bellRing)),
              const SizedBox(height: 16),
              if (d.etat == daEtatRattache || (d.etat == daEtatApprouvee && ServiceInstallation.de(x.magasin).rattache))
                BoutonSigh(key: const Key('dac:connexion'), libelle: 'Aller à la connexion', taille: TailleBouton.lg, icone: LucideIcons.logIn, onPressed: () => x.aller('index'))
              else if (!close) ...[
                if (d.etat == daEtatEnAttente)
                  BoutonSigh(
                      key: const Key('dac:relancer'),
                      libelle: _occupe ? 'Envoi…' : 'Relancer l’administrateur',
                      taille: TailleBouton.lg,
                      icone: LucideIcons.bellRing,
                      onPressed: _occupe ? null : _relancer),
                if (d.etat == daEtatEnAttente) const SizedBox(height: 8),
                BoutonSigh(
                    key: const Key('dac:renvoyer'),
                    libelle: _occupe ? 'Envoi…' : (d.etat == daEtatEnAttente ? 'Actualiser l’état' : 'Renvoyer'),
                    variante: d.etat == daEtatEnAttente ? VarianteBouton.secondaire : VarianteBouton.primaire,
                    taille: TailleBouton.lg,
                    icone: LucideIcons.refreshCw,
                    onPressed: _occupe ? null : _renvoyer),
              ],
              const SizedBox(height: 8),
              if (d.etat != daEtatRattache)
                BoutonSigh(
                    key: const Key('dac:annuler'),
                    libelle: close ? 'Nouvelle demande' : 'Annuler la demande',
                    variante: VarianteBouton.secondaire,
                    taille: TailleBouton.lg,
                    icone: close ? LucideIcons.rotateCcw : LucideIcons.x,
                    onPressed: _annuler),
            ]),
          );
        });
  }

  Widget _ligne(String libelle, String valeur, {String? cle}) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 170, child: Text(libelle, style: const TextStyle(color: JetonsShell.slate500, fontSize: 12, height: 18 / 12))),
        Expanded(child: Text(valeur, key: cle == null ? null : Key(cle), style: const TextStyle(color: JetonsShell.slate900, fontSize: 13, height: 18 / 13))),
      ]));
}
