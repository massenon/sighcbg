import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../kit/kit.dart';
import '../../kit/validation_poste.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart' show gestesEcran;
import 'cfa_commun.dart';
import 'cfb_commun.dart';

/// Le CANAL sonore du poste (`SIGH.notifications.audioDisponible` / `tester`). Le poste n'a pas de moteur de notification : ce sont les deux seules
/// questions que l'écran pose à la plateforme, et elles s'injectent (un test ne joue pas de son). Par défaut : Windows et macOS savent émettre le bip du
/// système ; ailleurs le canal est déclaré INDISPONIBLE — l'alerte visuelle demeure entière, le son n'est jamais un point de défaillance.
class CfbAudio {
  const CfbAudio._();
  static bool Function() disponible = () => Platform.isWindows || Platform.isMacOS;

  /// Code du refus quand le son n'a pas pu être joué (le test de la sonorisation le nomme).
  static const codeRefus = 'SON_NON_JOUE';

  /// Délai maximal d'une lecture (le son dure moins d'une seconde ; le démarrage de PowerShell peut être lent la première fois).
  static Duration delaiMax = const Duration(seconds: 20);

  /// Lance un processus, attend sa FIN (code retour réel) et le tue passé [delai]. Injectable : un test ne lance aucun processus.
  /// Rend `code` -1 si le processus n'a pu démarrer ou a dépassé le délai, avec la raison courte dans `sortie`.
  static Future<({int code, String sortie})> Function(String exe, List<String> args, Duration delai) lanceur = (exe, args, delai) async {
    // Sous `flutter test` (variable FLUTTER_TEST) : aucun processus, aucun son, aucun minuteur en attente ; un test qui veut un échec injecte son propre lanceur.
    if (Platform.environment.containsKey('FLUTTER_TEST')) return (code: 0, sortie: '');
    try {
      final p = await Process.start(exe, args);
      final sortie = StringBuffer();
      p.stdout.transform(const SystemEncoding().decoder).listen(sortie.write, onError: (_) {});
      p.stderr.transform(const SystemEncoding().decoder).listen(sortie.write, onError: (_) {});
      final code = await p.exitCode.timeout(delai, onTimeout: () {
        p.kill();
        return -1;
      });
      return (code: code, sortie: code == -1 && sortie.isEmpty ? 'délai dépassé' : sortie.toString().trim());
    } catch (e) {
      return (code: -1, sortie: 'lecture impossible à lancer');
    }
  };

  static String _raisonCourte(String brut) {
    final l = brut.split(RegExp(r'[\r\n]+')).map((s) => s.trim()).where((s) => s.isNotEmpty).firstOrNull ?? 'raison inconnue';
    return l.length > 90 ? '${l.substring(0, 90)}…' : l;
  }

  static ({bool joue, String? motif}) _refus(String raison) =>
      (joue: false, motif: 'Le son n’a pas pu être joué sur ce poste (${_raisonCourte(raison)}) : vérifiez le volume et le périphérique de sortie de Windows.');

  /// Joue UN son et rend SON RÉSULTAT RÉEL : [fort] pour une alerte grave, court sinon. Windows : un WAV engendré par le poste, lu par `SoundPlayer` dans un
  /// PowerShell dont on ATTEND la fin (code retour 0 = lu) ; macOS : `afplay` ; ailleurs, le bip de la plateforme. Jamais de « émis » sans lecture réussie.
  static Future<({bool joue, String? motif})> jouerDetail({bool fort = false}) async {
    try {
      if (Platform.isWindows) {
        // Un son ENGENDRÉ par le poste (WAV) et joué par le lecteur du système : il ne dépend pas du schéma de sons de Windows (« Aucun son » est un réglage
        // courant, et les sons du système, eux, se taisent alors sans erreur). Le fichier est réécrit s'il manque ou s'il n'a pas la bonne taille.
        final octets = sonWav(fort: fort);
        final f = File('${Directory.systemTemp.path}${Platform.pathSeparator}sigh_alerte_${fort ? 'grave' : 'simple'}.wav');
        if (!f.existsSync() || f.lengthSync() != octets.length) f.writeAsBytesSync(octets, flush: true);
        final chemin = f.path.replaceAll("'", "''");
        final r = await lanceur('powershell', ['-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', '-Command', "\$ErrorActionPreference='Stop'; (New-Object System.Media.SoundPlayer '$chemin').PlaySync()"], delaiMax);
        return r.code == 0 ? (joue: true, motif: null) : _refus(r.sortie);
      }
      if (Platform.isMacOS) {
        final r = await lanceur('afplay', [fort ? '/System/Library/Sounds/Basso.aiff' : '/System/Library/Sounds/Ping.aiff'], delaiMax);
        return r.code == 0 ? (joue: true, motif: null) : _refus(r.sortie);
      }
    } catch (e) {
      return _refus('$e');
    }
    try {
      await SystemSound.play(SystemSoundType.alert);
      return (joue: true, motif: null);
    } catch (_) {
      return _refus('aucun canal sonore');
    }
  }

  /// Joue UN son (voir [jouerDetail]). Rend faux si la lecture n'a pas réussi. Injectable : un test ne joue pas de son.
  static Future<bool> Function({bool fort}) jouer = ({bool fort = false}) async => (await jouerDetail(fort: fort)).joue;

  /// Le son de l'alerte, en WAV (PCM 16 bits, mono, 22 050 Hz) : deux notes montantes pour une alerte ordinaire ; trois notes graves et appuyées pour une alerte
  /// grave. Un fondu de quelques millisecondes à chaque note évite le claquement.
  static Uint8List sonWav({required bool fort}) {
    const taux = 22050;
    final notes = fort ? const [(660.0, 230), (660.0, 230), (520.0, 330)] : const [(880.0, 130), (1320.0, 190)];
    final amplitude = fort ? 0.9 : 0.7;
    final echantillons = <int>[];
    for (final (frequence, ms) in notes) {
      final n = taux * ms ~/ 1000;
      for (var i = 0; i < n; i++) {
        final fondu = math.sqrt(math.sin(math.pi * i / n));
        echantillons.add((math.sin(2 * math.pi * frequence * i / taux) * amplitude * fondu * 32767).round());
      }
      echantillons.addAll(List.filled(taux * 40 ~/ 1000, 0));
    }
    final octets = ByteData(44 + echantillons.length * 2);
    void texte(int o, String t) {
      for (var i = 0; i < t.length; i++) {
        octets.setUint8(o + i, t.codeUnitAt(i));
      }
    }

    texte(0, 'RIFF');
    octets.setUint32(4, 36 + echantillons.length * 2, Endian.little);
    texte(8, 'WAVEfmt ');
    octets.setUint32(16, 16, Endian.little);
    octets.setUint16(20, 1, Endian.little);
    octets.setUint16(22, 1, Endian.little);
    octets.setUint32(24, taux, Endian.little);
    octets.setUint32(28, taux * 2, Endian.little);
    octets.setUint16(32, 2, Endian.little);
    octets.setUint16(34, 16, Endian.little);
    texte(36, 'data');
    octets.setUint32(40, echantillons.length * 2, Endian.little);
    for (var i = 0; i < echantillons.length; i++) {
      octets.setInt16(44 + i * 2, echantillons[i], Endian.little);
    }
    return octets.buffer.asUint8List();
  }

  static Future<({bool joue, String? motif})> Function() tester = () async {
    if (!disponible()) return (joue: false, motif: 'Aucun périphérique audio détecté.');
    return jouerDetail(fort: false);
  };
}

const _idParams = 'notificationsSon';
const _idCanaux = 'notificationsCanaux';

/// `cfg-notifications` — « Notifications » : le CANAL (visuel, son, profil sonore, temporisation) et la matrice des événements par canal. Ces réglages ne
/// touchent ni seuil, ni destinataire, ni priorité : COUPER LE SON NE COUPE PAS L'ALERTE (cloche, badge, message et historique continuent).
///
/// FINITIONS DU 07/12/2026 : chaque événement porte un MODULE et un NIVEAU (information, avertissement, alerte bloquante) réglables, datés (historique en ajout seul, réglage
/// `notificationsClassement`) ; le niveau réglé remplace la priorité calculée par la source au centre de notifications (vide = la source décide). Le RÔLE DESTINATAIRE est
/// AFFICHÉ, pas réglé ici : la contrainte de l'en-tête est réelle — le routage est tenu par les GESTES RÉSERVÉS de la fiche de rôle (décision du 16/11/2026, « aucune liste de
/// rôles écrite ici ») ; le régler ici ferait une seconde source. Il se lit dans la matrice en force et se change à la fiche de rôle. Trois filtres : module, niveau, rôle.
class EcranNotifications extends StatefulWidget with EcranMaquette {
  const EcranNotifications({super.key});
  @override
  String get titre => 'Notifications';
  @override
  String get description => 'Paramétrage des alertes adressées au personnel, par événement et par canal.';

  @override
  State<EcranNotifications> createState() => _EtatNotifications();
}

class _EtatNotifications extends State<EcranNotifications> {
  ControleurFormulaire? _ctlProfil, _ctlTempo;
  // Les filtres de la matrice (finitions du 07/12/2026) : module, niveau, rôle destinataire ; vide = tous.
  String _fModule = '', _fNiveau = '', _fRole = '';
  late Map<String, Map<String, bool>> _cases;
  bool _pret = false;

  Map<String, Object?> _params(ContexteEcran c) {
    final brut = cfbReglage(c.magasin, _idParams);
    return cfbParamsNotif(brut is Map ? brut.cast<String, Object?>() : null);
  }

  Map<String, Object?>? _canauxEnregistres(ContexteEcran c) {
    final b = cfbReglage(c.magasin, _idCanaux);
    return b is Map ? b.cast<String, Object?>() : null;
  }

  void _poser(ContexteEcran c, Map<String, Object?> patch) => cfbPoserReglage(c.magasin, _idParams, {..._params(c), ...patch});

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_pret) return;
    _pret = true;
    final c = ContexteEcran.of(context);
    final p = _params(c);
    _cases = {
      for (final n in cfbNotifications) n.id: cfbCanaux(n, _canauxEnregistres(c)),
    };
    _ctlProfil = ControleurFormulaire(
        [ChampDef(nom: 'profil', libelle: 'Profil sonore', type: TypeChamp.select, col: ColChamp.plein, options: [for (final x in cfbProfilsAudio) OptionChamp(x.$1, x.$2)])],
        {'profil': '${p['profil']}'});
    _ctlTempo = ControleurFormulaire(
        [ChampDef(nom: 'temporisation', libelle: 'Ne pas resonner la même alerte avant', type: TypeChamp.select, col: ColChamp.plein, options: [for (final t in cfbTemporisations) OptionChamp('${t.$1}', t.$2)])],
        {'temporisation': '${p['temporisation']}'});
    _ctlProfil!.addListener(() {
      final profil = '${_ctlProfil!['profil']}';
      if (profil != _params(c)['profil']) _poser(c, {'profil': profil});
    });
    _ctlTempo!.addListener(() {
      final tempo = int.tryParse('${_ctlTempo!['temporisation']}');
      if (tempo != null && tempo != _params(c)['temporisation']) _poser(c, {'temporisation': tempo});
    });
  }

  @override
  void dispose() {
    _ctlProfil?.dispose();
    _ctlTempo?.dispose();
    _ctlFiltres?.dispose();
    super.dispose();
  }

  Widget _bascule(ContexteEcran c, String cle, String libelle, String aide, bool valeur) => Tooltip(
        message: '$libelle$aide',
        child: InkWell(
            key: Key('cfb:notif:$cle'),
            onTap: () => _poser(c, {cle: !valeur}),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                  width: 24,
                  height: 24,
                  child: Checkbox(value: valeur, onChanged: (v) => _poser(c, {cle: v == true}), activeColor: JetonsShell.navy900, visualDensity: VisualDensity.compact)),
              const SizedBox(width: 8),
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(libelle, style: const TextStyle(fontSize: 14, height: 20 / 14, color: JetonsShell.slate800)),
                Text(aide, style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500)),
              ])),
            ])),
      );

  Widget _carteSon(BuildContext ctx, ContexteEcran c) {
    final p = _params(c);
    final dispo = CfbAudio.disponible();
    final son = p['son'] == true;
    final attente = 0; // le poste n'a pas de moteur d'alertes : la cloche reste à zéro (voir E887)
    return Container(
      decoration: decorationCarte(),
      padding: const EdgeInsets.all(20),
      child: cfaPile([
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Notifications & son', style: TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: JetonsShell.slate800)),
            Text('Ces réglages gouvernent la façon dont une alerte se manifeste sur CE poste. Ils ne modifient ni les seuils, ni les destinataires, ni les priorités.',
                style: TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500)),
          ])),
          const SizedBox(width: 12),
          dispo ? const BadgeSigh('Sonorisation disponible', ton: TonSigh.succes) : const BadgeSigh('Sonorisation indisponible', ton: TonSigh.attention),
        ]),
        if (!dispo)
          cfbNote(
              'Aucun périphérique audio n’a répondu. L’application continue normalement : la cloche, le badge, les messages et l’historique fonctionnent. La sonorisation est un canal secondaire, jamais un point de défaillance.',
              icone: LucideIcons.volumeX),
        LayoutBuilder(builder: (_, k) {
          final deux = k.maxWidth >= 768;
          final a = _bascule(c, 'visuel', 'Notifications visuelles',
              'Message à l’écran lorsqu’une alerte nouvelle apparaît. La cloche et le badge restent actifs même sans cette option.', p['visuel'] == true);
          final b = _bascule(c, 'son', 'Sons d’alerte', 'DÉSACTIVER LE SON NE DÉSACTIVE PAS L’ALERTE : cloche, badge, message et historique continuent de fonctionner.', son);
          return deux ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]) : cfaPile([a, b], espace: 12);
        }),
        // Sans son, le profil et la temporisation sont désactivés — ils ne gouvernent plus rien.
        IgnorePointer(
            key: const Key('cfb:notif:reglages-son'),
            ignoring: !son,
            child: Opacity(
                opacity: son ? 1 : 0.5,
                child: LayoutBuilder(builder: (_, k) {
                  final a = cfaPile([
                    FormulaireSigh(controleur: _ctlProfil!),
                    Text(cfbProfilAudio(p['profil']).$5, style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500)),
                  ], espace: 4);
                  final b = cfaPile([
                    FormulaireSigh(controleur: _ctlTempo!),
                    const Text('Une alerte persistante — un stock sous son seuil le reste des jours — ne doit pas sonner à chaque passage. L’alerte, elle, demeure entière.',
                        style: TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500)),
                  ], espace: 4);
                  return k.maxWidth >= 768
                      ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)])
                      : cfaPile([a, b], espace: 12);
                }))),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          BoutonSigh(
              libelle: 'Tester la sonorisation',
              icone: LucideIcons.volume2,
              variante: VarianteBouton.secondaire,
              onPressed: () async {
                final r = await CfbAudio.tester();
                if (!ctx.mounted) return;
                ToastsSigh.afficher(ctx, r.joue ? 'Son de test émis.' : 'Son de test non émis.',
                    type: r.joue ? TypeToast.succes : TypeToast.attention,
                    detail: r.joue ? 'Aucune alerte n’a été créée : ce test ne touche ni les données ni les workflows.' : r.motif);
              }),
          const Text('Ce test ne crée aucune notification métier et ne modifie aucune donnée.', style: TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500)),
        ]),
        cfbNote(cfbNoteAttente(attente), ton: attente > 0 ? 'warning' : 'success', icone: LucideIcons.bell),
      ]),
    );
  }

  // --- Module, niveau, rôle destinataire (finitions du 07/12/2026) ---------------------------------------------------------------------------

  Object? _historiqueClassement(ContexteEcran c) => cfbReglage(c.magasin, idReglageClassementNotifications);

  /// Les modules du manifeste (code, libellé), sans alias.
  List<(String, String)> _modules(ContexteEcran c) {
    final vus = <String>{};
    return [
      for (final f in c.magasin.collection('modulesManifeste').toutes)
        if (f['alias'] != true && vus.add('${f['code']}')) ('${f['code']}', '${f['label'] ?? f['code']}'),
    ];
  }

  /// Le module EN VIGUEUR d'un événement : le réglé, sinon celui du geste qui le route (rien d'inventé pour un événement que le poste ne produit pas).
  String _module(ContexteEcran c, CfbNotification n) {
    final r = '${classementNotification(_historiqueClassement(c), n.id, iso(c.aujourdhui))['module'] ?? ''}';
    if (r.isNotEmpty) return r;
    final g = gesteDestinataireDeLEvenement[n.id];
    final m = g == null ? '' : (gesteReserve(g)?.module ?? '');
    return m == '*' ? '' : m;
  }

  String _niveau(ContexteEcran c, CfbNotification n) => '${classementNotification(_historiqueClassement(c), n.id, iso(c.aujourdhui))['niveau'] ?? ''}';

  /// Les rôles destinataires LUS dans la matrice en force (détenteurs du geste qui route l'événement), ou `null` quand le poste ne produit pas encore cet événement.
  List<String>? _roles(ContexteEcran c, CfbNotification n) {
    final g = gesteDestinataireDeLEvenement[n.id];
    final mat = c.donnees?.matrice;
    if (g == null || mat == null) return null;
    final gestes = gestesEcran(c);
    return [for (final r in mat.roles) if (!mat.estArchive(r) && gestes.peut(r, g)) r];
  }

  String _libelleRole(ContexteEcran c, String r) => c.donnees?.matrice.libelle(r) ?? r;

  ControleurFormulaire? _ctlFiltres;
  ControleurFormulaire _filtres(ContexteEcran c) {
    if (_ctlFiltres != null) return _ctlFiltres!;
    final roles = <String>{for (final n in cfbNotifications) ...?_roles(c, n)}.toList()..sort((a, b) => _libelleRole(c, a).compareTo(_libelleRole(c, b)));
    _ctlFiltres = ControleurFormulaire([
      ChampDef(nom: 'filtreModule', libelle: 'Module', type: TypeChamp.select, col: ColChamp.tiers, options: [const OptionChamp('', 'Tous les modules'), for (final (k, l) in _modules(c)) OptionChamp(k, '$k — $l')]),
      ChampDef(nom: 'filtreNiveau', libelle: 'Niveau', type: TypeChamp.select, col: ColChamp.tiers, options: [
        const OptionChamp('', 'Tous les niveaux'),
        const OptionChamp('-', 'Selon la source'),
        for (final (k, l) in niveauxNotification) OptionChamp(k, l),
      ]),
      ChampDef(nom: 'filtreRole', libelle: 'Rôle destinataire', type: TypeChamp.select, col: ColChamp.tiers, options: [const OptionChamp('', 'Tous les rôles'), for (final r in roles) OptionChamp(r, _libelleRole(c, r))]),
    ], const {'filtreModule': '', 'filtreNiveau': '', 'filtreRole': ''})
      ..addListener(() {
        _fModule = '${_ctlFiltres!['filtreModule'] ?? ''}';
        _fNiveau = '${_ctlFiltres!['filtreNiveau'] ?? ''}';
        _fRole = '${_ctlFiltres!['filtreRole'] ?? ''}';
        if (mounted) setState(() {});
      });
    return _ctlFiltres!;
  }

  bool _retenue(ContexteEcran c, CfbNotification n) {
    if (_fModule.isNotEmpty && _module(c, n) != _fModule) return false;
    if (_fNiveau == '-' && _niveau(c, n).isNotEmpty) return false;
    if (_fNiveau.isNotEmpty && _fNiveau != '-' && _niveau(c, n) != _fNiveau) return false;
    if (_fRole.isNotEmpty && !(_roles(c, n)?.contains(_fRole) ?? false)) return false;
    return true;
  }

  /// « Classer » : module et niveau d'un événement, en une nouvelle version datée (l'historique ne se réécrit pas).
  void _classer(BuildContext ctx, ContexteEcran c, CfbNotification n) {
    final ctl = ControleurFormulaire([
      ChampDef(nom: 'module', libelle: 'Module', type: TypeChamp.select, col: ColChamp.demi, options: [const OptionChamp('', '— Non réglé —'), for (final (k, l) in _modules(c)) OptionChamp(k, '$k — $l')]),
      ChampDef(nom: 'niveau', libelle: 'Niveau', type: TypeChamp.select, col: ColChamp.demi, options: [
        const OptionChamp('', '— Selon la source —'),
        for (final (k, l) in niveauxNotification) OptionChamp(k, l),
      ]),
      const ChampDef(nom: 'dateEffet', libelle: 'Date d’effet', type: TypeChamp.date, requis: true, col: ColChamp.demi),
    ], {'module': _module(c, n), 'niveau': _niveau(c, n), 'dateEffet': iso(c.aujourdhui)});
    afficherModale<void>(ctx,
        titre: 'Classer la notification',
        sousTitre: n.libelle,
        taille: TailleModale.sm,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              Builder(
                  builder: (modale) => BoutonSigh(
                      key: Key('cfb:notif:classer:${n.id}'),
                      libelle: 'Enregistrer',
                      icone: LucideIcons.save,
                      onPressed: () {
                        final v = ctl.valider();
                        if (v == null) return;
                        final date = '${v['dateEffet']}';
                        if (date.compareTo(iso(c.aujourdhui)) < 0) {
                          ToastsSigh.afficher(modale, 'Un classement ne prend pas effet dans le passé.', type: TypeToast.erreur, detail: 'DATE_EFFET_PASSEE — Choisir aujourd’hui ou une date à venir.');
                          return;
                        }
                        final r = classerNotification(_historiqueClassement(c), n.id,
                            module: '${v['module'] ?? ''}', niveau: '${v['niveau'] ?? ''}', dateEffet: date, auteur: c.utilisateur);
                        if (r.refus != null) {
                          ToastsSigh.afficher(modale, r.refus!.motif, type: TypeToast.erreur, detail: '${r.refus!.code} — ${r.refus!.geste}');
                          return;
                        }
                        cfbPoserReglage(c.magasin, idReglageClassementNotifications, r.historique);
                        fermer();
                        ToastsSigh.afficher(ctx, 'Classement enregistré.', type: TypeToast.succes, detail: 'En vigueur le ${dateFR(DateTime.parse(date))} ; l’historique est conservé.');
                      })),
            ]);
  }

  Widget _matrice(BuildContext ctx, ContexteEcran c) {
    const tete = TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, letterSpacing: 0.4, color: JetonsShell.slate500);
    const petit = TextStyle(fontSize: 11, height: 14 / 11, fontStyle: FontStyle.italic, color: JetonsShell.slate400);
    final lignes = [for (final n in cfbNotifications) if (_retenue(c, n)) n];
    Widget cel(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), child: w);
    Widget case_(Map<String, bool> etat, String canal, String id) => Center(
        child: Checkbox(
            key: Key('cfb:canal:$id:$canal'),
            value: etat[canal],
            activeColor: JetonsShell.navy900,
            onChanged: (v) => setState(() => etat[canal] = v == true)));
    return Table(
      columnWidths: {0: const FlexColumnWidth(3), 1: const FlexColumnWidth(2.2), 2: const FlexColumnWidth(1.2), 3: const FlexColumnWidth(1.4), 4: const FlexColumnWidth(1.4), 5: const FlexColumnWidth(1), 6: const FlexColumnWidth(1.2), if (c.droit.editer) 7: const FlexColumnWidth(0.8)},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(decoration: const BoxDecoration(color: JetonsShell.slate50, border: Border(bottom: BorderSide(color: JetonsShell.slate200))), children: [
          cel(const Text('ÉVÉNEMENT DÉCLENCHEUR', style: tete)),
          cel(const Text('RÔLE DESTINATAIRE', style: tete)),
          cel(const Text('MODULE', style: tete)),
          cel(const Text('NIVEAU', style: tete)),
          cel(const Center(child: Text('DANS L’APPLICATION', style: tete))),
          cel(const Center(child: Text('SMS', style: tete))),
          cel(const Center(child: Text('COURRIEL', style: tete))),
          if (c.droit.editer) cel(const SizedBox.shrink()),
        ]),
        for (final n in lignes)
          TableRow(decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: JetonsShell.slate100))), children: [
            cel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(n.libelle, style: const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500, color: JetonsShell.slate800)),
              Text(n.detail, style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate400)),
            ])),
            cel(() {
              final roles = _roles(c, n);
              // Le rôle se LIT dans la matrice (geste réservé) ; un événement que le poste ne produit pas encore garde le texte indicatif, dit comme tel.
              return roles == null
                  ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(n.destinataires, style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate600)),
                      const Text('indicatif : non produit sur ce poste', style: petit),
                    ])
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(roles.isEmpty ? 'Aucun rôle' : [for (final r in roles) _libelleRole(c, r)].join(', '), style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate600)),
                      const Text('réglé à la fiche de rôle', style: petit),
                    ]);
            }()),
            cel(_module(c, n).isEmpty ? const Text('non réglé', style: petit) : Text(_module(c, n), style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate600))),
            cel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(libelleNiveauNotification(_niveau(c, n)), style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate600)),
              if (_niveau(c, n).isNotEmpty && !evenementNotificationDeSource.containsValue(n.id)) const Text('sans effet : non produit sur ce poste', style: petit),
            ])),
            case_(_cases[n.id]!, 'app', n.id),
            case_(_cases[n.id]!, 'sms', n.id),
            case_(_cases[n.id]!, 'mail', n.id),
            if (c.droit.editer) Center(child: BoutonIcone(key: Key('cfb:notif:ouvrir-classer:${n.id}'), icone: LucideIcons.slidersHorizontal, libelle: 'Classer (module et niveau)', onPressed: () => _classer(ctx, c, n))),
          ]),
      ],
    );
  }

  void _enregistrer(BuildContext ctx, ContexteEcran c) {
    final actifs = cfbCanauxActifs(_cases.values);
    cfbPoserReglage(c.magasin, _idCanaux, {for (final e in _cases.entries) e.key: {...e.value}});
    c.magasin.journaliser('Modification', 'CFG', 'ParametrageNotifications', 'NOTIF', null, {'canauxActifs': actifs});
    ToastsSigh.afficher(ctx, 'Paramétrage enregistré.', type: TypeToast.succes, detail: '$actifs canal(aux) actif(s).');
  }

  Widget? _modelesAValider(BuildContext ctx, ContexteEcran c) {
    final vp = ValidationPoste(c);
    if (!vp.peutValider('modeles_messages')) return null;
    final attente = [for (final m in c.magasin.collection('modelesMessage').actives) if (m['aValider'] == true) m];
    if (attente.isEmpty) return null;
    return CarteSigh(
        titre: 'Modèles de messages à valider (${attente.length})',
        child: cfaPile([
          for (final m in attente)
            Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: JetonsShell.slate200)),
                child: Row(children: [
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${m['libelle'] ?? ''}', style: const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500, color: JetonsShell.slate800)),
                    Text(_extrait('${m['texte'] ?? ''}'), style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate400)),
                  ])),
                  ...vp.boutons(ctx, 'modeles_messages', m['id']),
                ])),
        ], espace: 8));
  }

  static String _extrait(String t) => t.length > 100 ? t.substring(0, 100) : t;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
        listenable: Listenable.merge([c.magasin.collection('reglages'), c.magasin.collection('modelesMessage'), c.magasin.collection(valCollectionValidations), c.magasin.collection('rbac')]),
        builder: (ctx, _) => cfaPile([
              _carteSon(ctx, c),
              // Les modèles de messages en attente se valident ICI aussi, un par un : le geste est celui de la Direction, absent pour tout autre profil.
              if (_modelesAValider(ctx, c) case final carte?) carte,
              cfaKpis(cfbKpisNotifications([for (final n in cfbNotifications) cfbCanaux(n, _canauxEnregistres(c))])),
              CarteSigh(
                  titre: 'Matrice des notifications',
                  sansRemplissage: true,
                  actions: [
                    if (c.droit.editer)
                      BoutonSigh(libelle: 'Enregistrer le paramétrage', icone: LucideIcons.save, taille: TailleBouton.sm, onPressed: () => _enregistrer(ctx, c)),
                  ],
                  child: cfaPile([
                    Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: FormulaireSigh(controleur: _filtres(c))),
                    _matrice(ctx, c),
                  ], espace: 8)),
              cfbNote(
                  'Les envois par SMS et par courriel nécessitent une connexion Internet. En son absence, les notifications restent disponibles dans l’application et sont transmises dès le rétablissement de la liaison.',
                  ton: 'warning',
                  icone: LucideIcons.wifiOff),
            ]));
  }
}
