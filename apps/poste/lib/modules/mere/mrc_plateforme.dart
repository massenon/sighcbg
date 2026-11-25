import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/config_poste.dart';
import '../../core/jetons_shell.dart';
import '../../core/parametres_poste.dart';
import '../../kit/kit.dart';
import '../../mere/client_mere.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'mrc_commun.dart';
import 'mrc_sources.dart';

/// Plateforme locale de la mère : « Service et démarrage » (M-15), « Base de données locale » (M-16), « Réseau local » (M-17). Les trois lisent ce que le
/// moteur expose (`/admin/etat`, `/admin/supervision`), l'état du service que le poste pilote, et le système (interfaces réseau) ; le reste est « non
/// disponible » avec son motif.

String _moteur(String depot) => switch (depot) {
      'pg' => 'PostgreSQL',
      'sqlite' => 'SQLite',
      _ => depot,
    };

// ---------------------------------------------------------------------------------------------------------------------------------------------
// mere-service
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranMereService extends StatefulWidget with EcranMaquette {
  const EcranMereService({super.key, required this.config});
  final ConfigPoste config;
  @override
  String get titre => 'Service et démarrage';
  @override
  String get description => 'Activation du mode mère sur ce serveur, démarrage automatique, ports, arrêt propre.';
  @override
  State<EcranMereService> createState() => _EtatMereService();
}

class _EtatMereService extends MrcEtatEcran<EcranMereService> {
  ParametresPoste? _param;
  Supervision? _sante;

  @override
  Future<void> lire() async {
    _param = await src.parametres();
    _sante = null;
    _sante = await src.supervision();
  }

  /// L'état du service, en croisant ce que le poste sait (processus démarré) et ce que le service répond.
  String _etatService() {
    if (!charge) return '…';
    final m = src.serviceEnMarche();
    final repond = _sante != null;
    if (m.disponible) {
      if (m.valeur == true) return repond ? 'En marche' : 'Démarré, ne répond pas';
      return 'Arrêté';
    }
    return repond ? 'Répond' : 'non disponible';
  }

  Future<void> _arreter() async {
    final ok = await confirmerSigh(context,
        titre: 'Arrêter proprement le service de la mère ?',
        message:
            'Les postes et les mobiles ne pourront plus synchroniser tant que le service est arrêté : leurs gestes restent en file locale et repartent au redémarrage. Les données de la mère sont conservées.',
        libelleOk: 'Arrêter proprement',
        dangereux: true);
    if (!ok) return;
    annoncerResultat(await src.arreter());
    await actualiser();
  }

  Future<void> _redemarrer() async {
    final ok = await confirmerSigh(context,
        titre: 'Redémarrer le service de la mère ?',
        message: 'Le service s’arrête puis redémarre : les postes sont déconnectés quelques secondes et se reconnectent seuls.',
        libelleOk: 'Redémarrer');
    if (!ok) return;
    annoncerResultat(await src.redemarrer());
    await actualiser();
  }

  Future<void> _desactiver() async {
    final r = await mrcConfirmerNommee(context,
        titre: 'Désactiver le mode mère ?',
        message:
            'Le service de synchronisation s’arrête, la place de mère est libérée au relais et ce poste redevient fileul. Les données sont conservées ; pour reprendre la mère sur une autre machine, passer par une restauration, jamais par copie de fichiers.',
        phrase: 'DÉSACTIVER LE MODE MÈRE',
        libelleOk: 'Désactiver le mode mère',
        libelleSecret: 'Secret de la mère (relais)');
    if (!r.ok || !mounted) return;
    annoncerResultat(await src.desactiver(r.secret));
    await actualiser();
  }

  @override
  Widget build(BuildContext context) {
    if (!gestePeutEcran(c, gesteSystemeAdministrer)) return MrcAccesRefuse(role: c.role);
    final cfg = widget.config;
    final port = src.port();
    final lignes = <Map<String, Object?>>[
      {'p': 'Nom du poste', 'v': cfg.nomPoste},
      {'p': 'Identifiant du poste', 'v': _param?.uuidPoste ?? 'non disponible'},
      {'p': 'Relais', 'v': _param == null ? 'non disponible' : (_param!.relais.isEmpty ? 'aucun relais configuré' : _param!.relais)},
      {'p': 'Activé depuis', 'v': _param?.activeDepuis == null ? 'non disponible' : _param!.activeDepuis!.toIso8601String().substring(0, 16).replaceAll('T', ' ')},
      {'p': 'Adresse d’administration', 'v': src.adresseAdmin().texte()},
      {'p': 'Adresse d’écoute du service', 'v': src.adresseEcoute().texte()},
      {'p': 'Base de dépôt', 'v': _sante == null ? 'non disponible' : _moteur(_sante!.depot)},
      {'p': 'Démarrage automatique', 'v': src.demarrageAutomatique().texte()},
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      mrcBandeauPanne(panne),
      KpiGrilleSigh(kpis: [
        KpiSigh(libelle: 'Mode de ce poste', valeur: cfg.estMere ? 'Poste mère' : 'Poste fileul', icone: LucideIcons.server, ton: cfg.estMere ? TonSigh.succes : TonSigh.neutre),
        KpiSigh(
            libelle: 'Service',
            valeur: _etatService(),
            icone: LucideIcons.power,
            ton: _etatService() == 'En marche' ? TonSigh.succes : (_etatService() == '…' ? TonSigh.neutre : TonSigh.attention)),
        mrcKpi('Démarrage automatique', src.demarrageAutomatique(), forme: (s) => s),
        mrcKpi<int>('Port', port, icone: LucideIcons.network, indice: src.sourcePort().disponible ? src.sourcePort().valeur : null),
      ]),
      const SizedBox(height: 16),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (mrcPeutAgir(c)) ...[
          BoutonSigh(libelle: 'Arrêter proprement', icone: LucideIcons.power, variante: VarianteBouton.secondaire, onPressed: _arreter),
          BoutonSigh(libelle: 'Redémarrer', icone: LucideIcons.refreshCw, variante: VarianteBouton.secondaire, onPressed: _redemarrer),
          BoutonSigh(libelle: 'Désactiver le mode mère', icone: LucideIcons.powerOff, variante: VarianteBouton.danger, onPressed: _desactiver),
        ],
        boutonActualiser(),
      ]),
      const SizedBox(height: 16),
      CarteSigh(
          titre: 'Configuration',
          sansRemplissage: true,
          child: MrcTableau(colonnes: [
            MrcColonne('Paramètre', (l) => '${l['p']}'),
            MrcColonne('Valeur', (l) => '${l['v']}'),
          ], lignes: lignes)),
      const SizedBox(height: 16),
      const NoteSigh(
          'Ce que cet écran ne vérifie pas : le démarrage automatique (le service Windows et l’unité systemd ne sont pas faits, E8) et le chiffrement de la base locale (SQLCipher non branché). Une valeur « non disponible » n’est pas un zéro : la source ne la fournit pas.',
          ton: TonSigh.attention,
          icone: LucideIcons.triangleAlert),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// mere-base
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranMereBase extends StatefulWidget with EcranMaquette {
  const EcranMereBase({super.key});
  @override
  String get titre => 'Base de données locale';
  @override
  String get description => 'PostgreSQL du serveur : état, taille, version de schéma, migrations, parité avec le magasin.';
  @override
  State<EcranMereBase> createState() => _EtatMereBase();
}

class _EtatMereBase extends MrcEtatEcran<EcranMereBase> {
  Supervision? _sante;
  String? _parite;

  @override
  Future<void> lire() async {
    _sante = null;
    _sante = await src.supervision();
  }

  Controle? get _controleBase {
    final l = _sante?.controles.where((x) => x.nom == 'Base de données');
    return l == null || l.isEmpty ? null : l.first;
  }

  Future<void> _verifierParite() async {
    final r = await src.verifierParite();
    if (r.ok) setState(() => _parite = r.message);
    annoncerResultat(r);
  }

  Future<void> _reconstruire() async {
    if (!src.projectionDisponible().disponible) {
      annoncerResultat(await src.reconstruireTables());
      return;
    }
    final r = await mrcConfirmerNommee(context,
        titre: 'Reconstruire les tables ?',
        message: 'Les tables relationnelles sont reconstruites depuis le magasin ; le magasin lui-même n’est pas modifié. L’opération peut durer plusieurs minutes.',
        phrase: 'RECONSTRUIRE LES TABLES',
        libelleOk: 'Reconstruire');
    if (!r.ok || !mounted) return;
    annoncerResultat(await src.reconstruireTables());
    await actualiser();
  }

  @override
  Widget build(BuildContext context) {
    if (!gestePeutEcran(c, gesteSystemeAdministrer)) return MrcAccesRefuse(role: c.role);
    final migrations = src.migrations();
    final lignes = migrations.disponible ? migrations.valeur! : const <Map<String, Object?>>[];
    final base = _controleBase;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      mrcBandeauPanne(panne),
      KpiGrilleSigh(kpis: [
        mrcKpi<String>('Moteur', _sante != null ? MrcValeur.de(_moteur(_sante!.depot)) : (charge ? const MrcValeur.indisponible('le service de la mère ne répond pas') : null),
            icone: LucideIcons.database, indice: base?.detail),
        mrcKpi<String>('Taille', src.tailleBase(), icone: LucideIcons.hardDrive),
        mrcKpi<String>('Schéma', src.schemaBase(), icone: LucideIcons.layers),
        KpiSigh(
            libelle: 'Parité',
            valeur: _parite == null ? 'non vérifiée' : 'vérifiée',
            icone: LucideIcons.scale,
            ton: _parite == null ? TonSigh.neutre : TonSigh.succes,
            indice: _parite ?? 'aucune vérification depuis l’ouverture de cet écran'),
      ]),
      const SizedBox(height: 16),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (mrcPeutAgir(c)) ...[
          BoutonSigh(libelle: 'Vérifier la parité', icone: LucideIcons.scale, variante: VarianteBouton.secondaire, onPressed: _verifierParite),
          BoutonSigh(libelle: 'Reconstruire les tables', icone: LucideIcons.hammer, variante: VarianteBouton.secondaire, onPressed: _reconstruire),
        ],
        boutonActualiser(),
      ]),
      const SizedBox(height: 16),
      CarteSigh(
          titre: 'Migrations appliquées',
          sansRemplissage: true,
          child: MrcTableau(
              colonnes: [
                MrcColonne('Version', (l) => '${l['version']}'),
                MrcColonne('Date', (l) => '${l['date']}'),
                MrcColonne('Résumé', (l) => '${l['resume']}'),
              ],
              lignes: lignes,
              vide: migrations.disponible ? 'Aucune migration appliquée.' : 'Non disponible : ${migrations.motif}.')),
      const SizedBox(height: 16),
      const NoteSigh(
          'Ce que cet écran ne vérifie pas : la taille, la version de schéma, les migrations et la parité tables et magasin. Le moteur Dart de la mère ne les expose pas (la parité et la projection n’existent que dans la maquette, api/parite.php et api/projection.php).',
          ton: TonSigh.attention,
          icone: LucideIcons.triangleAlert),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// mere-reseau
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les refus nommés de l'écran « Réseau local » (demande de la Direction du 25/11/2026) : un code stable, un motif, un geste.
const String mrcReseauPortInconnu = 'PORT_INCONNU';
const String mrcReseauAucuneAdresse = 'AUCUNE_ADRESSE_RESEAU';
const String mrcReseauMereInjoignable = 'mere_injoignable';

/// L'adresse à saisir sur un autre poste pour joindre la mère : `http://<adresse IPv4>:<port>` (règle de `ServiceInstallation.controlerAdresse`).
String mrcAdresseASaisir(String ip, int port) => 'http://$ip:$port';

/// Le nom de la règle de pare-feu que pose l'installateur (case « Autoriser les autres postes de la clinique à joindre cette mère », 25/11/2026) : le même à l'écran.
String mrcNomReglePareFeu(String port) => 'SIGH-CBG, poste mère (port $port)';

/// La commande de la règle entrante, profil Privé seulement, à lancer en administrateur si la case a été décochée à l'installation.
String mrcCommandePareFeu(String port) =>
    'netsh advfirewall firewall add rule name="${mrcNomReglePareFeu(port)}" dir=in action=allow protocol=TCP localport=$port profile=private';

class EcranMereReseau extends StatefulWidget with EcranMaquette {
  const EcranMereReseau({super.key});
  @override
  String get titre => 'Réseau local';
  @override
  String get description => 'Adresses de la mère, accessibilité depuis les postes, certificat TLS du réseau local, aide pare-feu.';
  @override
  State<EcranMereReseau> createState() => _EtatMereReseau();
}

class _EtatMereReseau extends MrcEtatEcran<EcranMereReseau> {
  EtatMere? _etat;
  List<MrcInterface> _interfaces = const [];

  /// L'écoute du service, sondée à chaque lecture sur la boucle locale de CETTE machine (`null` : pas encore sondée, ou port inconnu).
  MrcResultat? _ecoute;
  List<(String, MrcResultat)> _resultatsTest = const [];
  bool _testEnCours = false;

  @override
  Future<void> lire() async {
    _interfaces = await src.interfacesLocales();
    final port = src.port();
    _ecoute = port.disponible ? await src.testerService('127.0.0.1', port.valeur!) : null;
    _etat = null;
    _etat = await src.etat();
  }

  ({int joignables, int total})? get _postes {
    final e = _etat;
    if (e == null) return null;
    final actifs = e.appareils.where((a) => !a.revoque && a.role != 'mobile').toList();
    final n = src.maintenant();
    return (joignables: actifs.where((a) => mrcPosteJoignable(a.dernierContact, n)).length, total: actifs.length);
  }

  /// « Tester depuis cette machine » : le service est appelé sur la boucle locale PUIS sur chaque adresse du réseau local, comme un autre poste l'appellerait.
  Future<void> _tester() async {
    final port = src.port();
    if (!port.disponible) {
      annoncerResultat(MrcResultat.refus('$mrcReseauPortInconnu : le port du service est inconnu (${port.motif}). Activer la mère sur ce poste, puis actualiser.'));
      return;
    }
    setState(() => _testEnCours = true);
    final res = <(String, MrcResultat)>[];
    for (final h in ['127.0.0.1', for (final i in _interfaces) i.adresse]) {
      res.add((h, await src.testerService(h, port.valeur!)));
    }
    if (!mounted) return;
    setState(() {
      _resultatsTest = res;
      _testEnCours = false;
    });
  }

  Future<void> _renouveler() async => annoncerResultat(await src.renouvelerCertificat());

  Future<void> _copier(String texte) async {
    await Clipboard.setData(ClipboardData(text: texte));
    annoncer('Copié : $texte');
  }

  KpiSigh _kpiService(MrcValeur<int> port, MrcValeur<String> ecoute) {
    if (!charge) return const KpiSigh(libelle: 'Service', valeur: '…', icone: LucideIcons.radioTower);
    if (!port.disponible) {
      return KpiSigh(libelle: 'Service', valeur: 'non disponible', icone: LucideIcons.radioTower, indice: '$mrcReseauPortInconnu : ${port.motif}');
    }
    final e = _ecoute;
    if (e == null || !e.ok) {
      return KpiSigh(
          libelle: 'Service',
          valeur: 'N’écoute pas',
          icone: LucideIcons.radioTower,
          ton: TonSigh.danger,
          indice: '$mrcReseauMereInjoignable : ${e?.message ?? 'non sondé'}');
    }
    final local = ecoute.disponible && (ecoute.valeur ?? '').startsWith('127.');
    return KpiSigh(
        libelle: 'Service',
        valeur: local ? 'À l’écoute sur cette machine seulement' : 'À l’écoute',
        icone: LucideIcons.radioTower,
        ton: local ? TonSigh.danger : TonSigh.succes,
        indice: ecoute.disponible ? ecoute.valeur : null);
  }

  Widget _origine(MrcInterface i) {
    if (i.automatique) return const BadgeSigh('Adresse automatique : aucun serveur DHCP joint', ton: TonSigh.danger);
    return switch (i.origine) {
      'dhcp' => const BadgeSigh('Adresse non fixe (DHCP)', ton: TonSigh.attention),
      'fixe' => const BadgeSigh('Adresse fixe', ton: TonSigh.succes),
      _ => const Text('non détectée', style: TextStyle(color: JetonsShell.slate500, fontSize: 14, height: 20 / 14)),
    };
  }

  @override
  Widget build(BuildContext context) {
    if (!gestePeutEcran(c, gesteSystemeAdministrer)) return MrcAccesRefuse(role: c.role);
    final port = src.port();
    final postes = _postes;
    final ecoute = src.adresseEcoute();
    final p = port.disponible ? '${port.valeur}' : '<port>';
    final pareFeu = mrcCommandePareFeu(p);
    final source = src.sourcePort();
    final refusPort = src.refusPort();
    const mono = TextStyle(fontFamily: 'LiberationMono', fontSize: 13, height: 20 / 13, color: JetonsShell.slate800);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      mrcBandeauPanne(panne),
      KpiGrilleSigh(kpis: [
        mrcKpi<int>('Port', port, icone: LucideIcons.network, indice: source.disponible ? source.valeur : null),
        _kpiService(port, ecoute),
        KpiSigh(
            libelle: 'Adresses IPv4',
            valeur: !charge ? '…' : (_interfaces.isEmpty ? 'non disponible' : nombre(_interfaces.length)),
            icone: LucideIcons.globe,
            ton: _interfaces.isEmpty ? TonSigh.neutre : TonSigh.navy,
            indice: charge && _interfaces.isEmpty ? '$mrcReseauAucuneAdresse : aucune interface réseau IPv4 détectée sur ce serveur' : null),
        KpiSigh(
            libelle: 'Postes joignables',
            valeur: postes == null ? (charge ? 'non disponible' : '…') : '${postes.joignables} sur ${postes.total}',
            icone: LucideIcons.monitorCheck,
            ton: postes == null ? TonSigh.neutre : (postes.joignables == postes.total ? TonSigh.succes : TonSigh.attention),
            indice: postes == null
                ? '$mrcReseauMereInjoignable : le service de la mère ne répond pas'
                : 'd’après le dernier contact (moins de $mrcSilencePosteMin min), pas un test réseau'),
      ]),
      const SizedBox(height: 16),
      // UN REFUS DU PORT SE NOMME (25/11/2026) : port déjà pris au démarrage (`PORT_OCCUPE`) ou valeur de config-clinique.json ignorée (`PORT_INVALIDE`), avec le geste.
      if (refusPort != null) ...[
        NoteSigh(refusPort.texte, key: const Key('reseau:refus-port'), ton: TonSigh.danger, icone: LucideIcons.triangleAlert),
        const SizedBox(height: 16),
      ],
      if (ecoute.disponible && (ecoute.valeur ?? '').startsWith('127.')) ...[
        NoteSigh(
            'Le service n’écoute que sur ${ecoute.valeur} : aucun autre poste du réseau local ne peut le joindre tant que le moteur ne lie pas l’interface réseau. Les postes fileuls ne pourront pas synchroniser depuis une autre machine.',
            ton: TonSigh.danger,
            icone: LucideIcons.triangleAlert),
        const SizedBox(height: 16),
      ],
      CarteSigh(
          key: const Key('reseau:adresses'),
          titre: 'Adresse à saisir sur les autres postes',
          sansRemplissage: true,
          child: MrcTableau(
              colonnes: [
                MrcColonne('Interface', (l) => '${l['nom'] ?? '—'}'),
                MrcColonne('Adresse IPv4', (l) => '${l['adresse']}'),
                MrcColonne('Adresse complète',
                    (l) => '${l['saisir'] ?? 'non disponible'}',
                    rendu: (l) => l['saisir'] == null
                        ? const Text('non disponible', style: TextStyle(color: JetonsShell.slate500, fontSize: 14, height: 20 / 14))
                        : SelectableText('${l['saisir']}', key: Key('reseau:adresse:${l['adresse']}'), style: mono)),
                MrcColonne('Origine', (l) => '', rendu: (l) => _origine(l['interface'] as MrcInterface)),
                MrcColonne('', (l) => '',
                    rendu: (l) => l['saisir'] == null
                        ? const SizedBox.shrink()
                        : Align(
                            alignment: Alignment.centerLeft,
                            child: BoutonSigh(
                                key: Key('reseau:copier:${l['adresse']}'),
                                libelle: 'Copier',
                                icone: LucideIcons.copy,
                                taille: TailleBouton.sm,
                                variante: VarianteBouton.secondaire,
                                onPressed: () => _copier('${l['saisir']}')))),
              ],
              lignes: [
                for (final i in _interfaces)
                  {
                    'interface': i,
                    'nom': i.nom,
                    'adresse': i.adresse,
                    if (port.disponible && !i.automatique) 'saisir': mrcAdresseASaisir(i.adresse, port.valeur!),
                  }
              ],
              vide: !charge ? 'Lecture des interfaces…' : '$mrcReseauAucuneAdresse : aucune interface réseau IPv4 détectée sur ce serveur. Brancher le câble réseau ou activer la carte, puis actualiser.')),
      const SizedBox(height: 16),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (mrcPeutAgir(c)) ...[
          BoutonSigh(
              libelle: 'Tester depuis cette machine',
              icone: LucideIcons.activity,
              variante: VarianteBouton.secondaire,
              onPressed: _testEnCours ? null : _tester),
          BoutonSigh(libelle: 'Renouveler le certificat', icone: LucideIcons.refreshCw, variante: VarianteBouton.secondaire, onPressed: _renouveler),
        ],
        boutonActualiser(),
      ]),
      if (_resultatsTest.isNotEmpty) ...[
        const SizedBox(height: 16),
        CarteSigh(
            key: const Key('reseau:resultat'),
            titre: 'Résultat du test',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final (_, r) in _resultatsTest)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(r.ok ? LucideIcons.circleCheck : LucideIcons.circleX, size: 16, color: r.ok ? JetonsShell.success600 : JetonsShell.danger600),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(r.ok ? 'Joignable : ${r.message}' : 'Injoignable ($mrcReseauMereInjoignable) : ${r.message}',
                            style: const TextStyle(color: JetonsShell.slate700, fontSize: 14, height: 20 / 14))),
                  ]),
                ),
            ])),
      ],
      const SizedBox(height: 16),
      CarteSigh(
          key: const Key('reseau:pare-feu'),
          titre: 'Pare-feu Windows du serveur',
          actions: [
            BoutonSigh(
                key: const Key('reseau:copier-pare-feu'),
                libelle: 'Copier',
                icone: LucideIcons.copy,
                taille: TailleBouton.sm,
                variante: VarianteBouton.secondaire,
                onPressed: port.disponible ? () => _copier(pareFeu) : null),
          ],
          child: SelectableText(pareFeu, style: mono)),
    ]);
  }
}
