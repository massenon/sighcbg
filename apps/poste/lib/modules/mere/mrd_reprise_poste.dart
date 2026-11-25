import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../kit/kit.dart';
import '../../mere/client_mere.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'affichage_code.dart';
import 'mra_commun.dart' show dateHeureMra, ageDepuis, grilleKpi, kpiMra, nonDisponible, styleMraPetit, tableauMra;
import 'mrb_source.dart' show mrbClientMere;

/// `mere-reprise-poste` : le CODE DE REPRISE d'un poste fileul (décision 12 de la Direction de Baguidi, 17/11/2026 ; E4608 : changement de machine d'un fileul).
///
/// Un poste neuf est un NOUVEL appareil : ses saisies en file portent des codes de dossier de la plage de l'ancien, que la mère refuse (`numero_hors_plage`). Le code de reprise lui passe
/// les plages et les baux de l'ancien et RÉVOQUE ce dernier (RG-14 : il reste au registre). Cet écran dit QUEL ancien poste est repris (son étiquette, son identifiant d'appairage, son état,
/// sa dernière synchronisation), émet le code par la mère (réservé à un geste de la fiche de rôle) et l'affiche UNE fois, avec la durée de validité que la MÈRE annonce.
/// Le code ne se lit qu'ici : il n'est ni gardé dans l'état de l'écran, ni écrit au journal (seuls le poste repris et l'échéance le sont), ni repris dans un message d'erreur.
abstract class SourceReprise {
  /// Tous les appareils que la mère connaît (le filtre « fileul » est une règle du domaine, `repPostesReprenables`).
  Future<List<Appareil>> appareils();

  /// Émet le code de reprise : refus nommé de la mère en [ErreurMere].
  Future<CodeReprise> emettre({required String uuid, required String etiquette});
}

class SourceRepriseClient implements SourceReprise {
  SourceRepriseClient(this._client);
  final ClientMere _client;
  @override
  Future<List<Appareil>> appareils() async => (await _client.etat()).appareils;
  @override
  Future<CodeReprise> emettre({required String uuid, required String etiquette}) => _client.codeReprise(uuid, etiquette);
}

/// Posée par les tests : une source sans réseau. Prioritaire.
SourceReprise? sourceRepriseInjectee;

SourceReprise? sourceRepriseCourante() {
  final i = sourceRepriseInjectee;
  if (i != null) return i;
  final c = mrbClientMere;
  return c == null ? null : SourceRepriseClient(c);
}

class EcranReprisePoste extends StatefulWidget with EcranMaquette {
  const EcranReprisePoste({super.key, this.source, this.maintenant});

  /// `null` : la source du poste mère (`mrbClientMere`) ; sans elle l'écran se dessine et dit « non disponible ».
  final SourceReprise? source;
  final DateTime Function()? maintenant;

  @override
  String get titre => 'Reprise d’un poste';
  @override
  String get description =>
      'Remplacer un poste fileul par un poste neuf : choisir l’ancien poste, générer un code de reprise qui passe ses plages de numéros et ses baux au nouveau et révoque l’ancien.';
  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [BoutonSigh(libelle: 'Appareils et appairage', variante: VarianteBouton.secondaire, onPressed: () => c.aller('mere-appareils'))];
  }

  @override
  State<EcranReprisePoste> createState() => _EtatReprise();
}

class _EtatReprise extends State<EcranReprisePoste> {
  List<Appareil>? _appareils;
  String? _panne;
  RepRefus? _refus;
  bool _charge = false, _occupe = false;
  String? _dernierPoste;

  SourceReprise? get _source => widget.source ?? sourceRepriseCourante();
  DateTime _maintenant() => (widget.maintenant ?? ContexteEcran.of(context).horloge ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _actualiser());
  }

  Future<void> _actualiser() async {
    final s = _source;
    if (s == null) {
      if (mounted) {
        setState(() {
          _panne = 'aucune liaison avec le service de la mère sur ce poste';
          _charge = true;
        });
      }
      return;
    }
    try {
      final l = await s.appareils();
      if (!mounted) return;
      setState(() {
        _appareils = l;
        _panne = null;
        _charge = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _panne = e is ErreurMere ? repRefus(e.code, motifMere: e.motif).motif : repRefus('mere_injoignable').motif;
        _charge = true;
      });
    }
  }

  RepPoste _poste(Appareil a) =>
      (uuid: a.uuid, etiquette: a.etiquette, role: a.role, revoque: a.revoque, dernierContact: a.dernierContact, derniereSeq: a.derniereSeq);

  /// Le geste : choisir le nom du poste neuf, demander le code à la mère, l'afficher UNE fois.
  Future<void> _generer(RepPoste ancien) async {
    final s = _source;
    if (s == null || _occupe) return;
    final c = ContexteEcran.of(context);
    if (!gestePeutEcran(c, gesteRepriseEmettre)) {
      setState(() => _refus = repRefus('acces_refuse'));
      return;
    }
    final ctl = TextEditingController(text: repEtiquetteProposee(ancien));
    final nomNeuf = await afficherModale<String>(context,
        titre: 'Reprendre l’identité de « ${repNomPoste(ancien)} »',
        sousTitre: 'Identifiant d’appairage : ${ancien.uuid}',
        taille: TailleModale.md,
        corps: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text(
              'Le code sera saisi sur le poste NEUF, à l’écran « Rejoindre une clinique ». À son appairage, la mère lui passe les plages de numéros de dossier et les baux de stock de l’ancien poste, '
              'puis RÉVOQUE l’ancien poste (il reste au registre). Si l’export de l’ancien poste a été importé sur le poste neuf, sa file de saisies part à la mère sans doublon.',
              key: Key('rep:explication')),
          const SizedBox(height: 12),
          const Text('Nom du poste neuf', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: JetonsShell.slate600)),
          const SizedBox(height: 4),
          TextField(key: const Key('rep:etiquette'), controller: ctl, style: styleSaisie, decoration: decorationChamp(indicatif: 'Réception')),
        ]),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(key: const Key('rep:confirmer'), libelle: 'Générer le code', icone: LucideIcons.keyRound, onPressed: () => Navigator.of(context, rootNavigator: true).pop(ctl.text.trim())),
            ]);
    ctl.dispose();
    if (nomNeuf == null || !mounted) return;
    // Capturé AVANT l'émission (25/11/2026) : un écran rafraîchi pendant que la mère émet ne fait plus sauter l'affichage du code en silence.
    final aff = AffichageCodeStable.capturer(context);
    final etiquette = nomNeuf.isEmpty ? repEtiquetteProposee(ancien) : nomNeuf;
    Future<void> emettre() async {
      if (mounted) {
        setState(() {
          _occupe = true;
          _refus = null;
        });
      }
      CodeReprise? code;
      RepRefus? refus;
      try {
        code = await s.emettre(uuid: ancien.uuid, etiquette: etiquette);
      } on ErreurMere catch (e) {
        refus = repRefus(e.code, motifMere: e.motif);
      } catch (_) {
        refus = repRefus('mere_injoignable');
      }
      if (mounted) {
        setState(() {
          _occupe = false;
          _refus = refus;
          _dernierPoste = code == null ? null : repNomPoste(ancien);
        });
      }
      if (code == null) return;
      // RG-12 : le GESTE est tracé (qui, quel poste repris, jusqu'à quand) ; le code, JAMAIS.
      c.magasin.journaliser('Code de reprise émis', 'MERE', 'Poste', ancien.uuid, null,
          repJournalEmission(uuidAncien: ancien.uuid, etiquetteAncien: ancien.etiquette, expireMs: code.expireMs, validiteSecondes: code.validiteSecondes));
      final ref = code.ref;
      await _afficherCode(aff, ancien, code, reemettre: () async {
        // Non lu : l'ancien code est annulé (il reste au registre), un nouveau est émis et affiché ; jamais l'ancien.
        if (ref != null) {
          try {
            await mrbClientMere?.brut('POST', '/admin/code/annuler', {'ref': ref, 'motif': 'Code de reprise non lu à son affichage : réémis', 'par': c.utilisateur});
          } catch (_) {/* l'annulation refusée n'empêche pas la réémission ; le code non lu expire */}
        }
        await emettre();
      });
    }

    await emettre();
    await _actualiser();
  }

  Future<void> _afficherCode(AffichageCodeStable aff, RepPoste ancien, CodeReprise code, {Future<void> Function()? reemettre}) {
    final duree = repDureeLisible(code.validiteSecondes);
    final jusqua = code.expireMs == null ? null : dateHeureMra(DateTime.fromMillisecondsSinceEpoch(code.expireMs!));
    return aff.afficher(
        titre: 'Code de reprise',
        sousTitre: repNomPoste(ancien),
        reemettre: reemettre,
        corps: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          SelectableText(code.code, key: const Key('rep:code'), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700, letterSpacing: 4)),
          const SizedBox(height: 8),
          Text(
              duree == null
                  ? 'À usage unique. La durée de validité n’est pas communiquée par la mère : le code expire quand elle le décide.'
                  : 'À usage unique, valable $duree${jusqua == null ? '' : ' (jusqu’à $jusqua)'}.',
              key: const Key('rep:validite'),
              style: styleMraPetit),
          const SizedBox(height: 12),
          const NoteSigh(
              'Ce code ne s’affiche qu’UNE fois : fermé, il ne se relit plus. Cette console ne l’écrit nulle part (ni journal, ni message). '
              'Saisissez-le sur le poste neuf, à l’écran « Rejoindre une clinique ».',
              key: Key('rep:une-fois'),
              ton: TonSigh.attention,
              icone: LucideIcons.eyeOff),
        ]),
        pied: (noter) => [
              Builder(
                  builder: (ctx) => BoutonSigh(
                      key: const Key('rep:copier'),
                      libelle: 'Copier le code',
                      icone: LucideIcons.copy,
                      variante: VarianteBouton.secondaire,
                      onPressed: () async {
                        noter();
                        await Clipboard.setData(ClipboardData(text: code.code));
                        if (ctx.mounted) ToastsSigh.afficher(ctx, 'Code copié (il ne figure dans aucun journal).', type: TypeToast.succes);
                      })),
              Builder(
                  builder: (ctx) => BoutonSigh(
                      key: const Key('rep:fermer'),
                      libelle: 'Fermer',
                      onPressed: () {
                        noter();
                        Navigator.of(ctx).pop();
                      })),
            ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final peut = gestePeutEcran(c, gesteRepriseEmettre);
    final tous = _appareils;
    final postes = tous == null ? null : repPostesReprenables([for (final a in tous) _poste(a)]);
    final parUuid = {for (final a in tous ?? const <Appareil>[]) a.uuid: a};
    final actifs = postes?.where((p) => !p.revoque).length;
    final maintenant = _maintenant();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_panne != null)
        Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: NoteSigh('Le service de la mère ne répond pas : $_panne', key: const Key('rep:panne'), ton: TonSigh.danger, icone: LucideIcons.triangleAlert)),
      if (!peut)
        Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: NoteSigh('${repRefus('acces_refuse').motif} ${repRefus('acces_refuse').geste}', key: const Key('rep:sans-droit'), ton: TonSigh.attention, icone: LucideIcons.shieldAlert)),
      if (_refus != null)
        Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: NoteSigh('${_refus!.code} : ${_refus!.motif} ${_refus!.geste}', key: const Key('rep:refus'), ton: TonSigh.danger, icone: LucideIcons.ban)),
      if (_dernierPoste != null && _refus == null)
        Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: NoteSigh('Un code de reprise a été émis pour « $_dernierPoste ». Il n’est plus affiché : s’il est perdu, générez-en un nouveau (l’ancien reste valable jusqu’à son expiration ou son usage).',
                key: const Key('rep:emis'), ton: TonSigh.info, icone: LucideIcons.keyRound)),
      grilleKpi([
        kpiMra('Postes fileuls appairés', postes?.length, icone: LucideIcons.monitor),
        kpiMra('Postes actifs', actifs, icone: LucideIcons.monitorCheck),
        kpiMra('Postes révoqués', postes == null ? null : postes.length - actifs!, icone: LucideIcons.monitorX),
      ]),
      const SizedBox(height: 16),
      tableauMra(
        colonnes: [
          const ColonneTableau(cle: 'poste', libelle: 'Poste'),
          ColonneTableau(
              cle: 'uuid',
              libelle: 'Identifiant d’appairage',
              triable: false,
              rendu: (_, l) => SelectableText('${l['uuid']}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              texte: (l) => '${l['uuid']}'),
          ColonneTableau(cle: 'etat', libelle: 'État', triable: false, rendu: (_, l) => BadgeSigh('${l['etat']}', ton: l['ton'] as TonSigh), texte: (l) => '${l['etat']}'),
          const ColonneTableau(cle: 'synchro', libelle: 'Dernière synchronisation', triable: false),
          const ColonneTableau(cle: 'retard', libelle: 'Opérations reçues', droite: true, triable: false),
        ],
        lignes: [
          for (final p in postes ?? const <RepPoste>[])
            {
              'id': p.uuid,
              'poste': repNomPoste(p),
              'uuid': p.uuid,
              'etat': p.revoque ? 'Révoqué' : 'Actif',
              'ton': p.revoque ? TonSigh.danger : TonSigh.succes,
              'synchro': p.dernierContact == null ? 'jamais synchronisé' : '${dateHeureMra(p.dernierContact!)} (${ageDepuis(p.dernierContact, maintenant)})',
              'retard': '${parUuid[p.uuid]?.derniereSeq ?? 0}',
            }
        ],
        messageVide: postes == null ? 'Postes $nonDisponible.' : 'Aucun poste fileul appairé.',
        indiceVide: postes == null ? 'Le service de la mère ne répond pas : un état inconnu ne rassure jamais.' : 'Appairez d’abord un poste (« Appareils et appairage ») : il n’y a rien à reprendre.',
        nomExport: 'reprise-postes',
        triInitial: 'poste',
        actionsLigne: peut
            ? (ctx, l) {
                final p = repPostesReprenables([for (final a in tous ?? const <Appareil>[]) _poste(a)]).firstWhere((x) => x.uuid == '${l['uuid']}');
                return [
                  BoutonSigh(
                      key: Key('rep:generer:${p.uuid}'),
                      libelle: 'Générer un code de reprise',
                      icone: LucideIcons.keyRound,
                      taille: TailleBouton.sm,
                      onPressed: _occupe ? null : () => _generer(p)),
                ];
              }
            : null,
      ),
      // Direction, 23/11/2026 : la carte de notes « Ce que fait la reprise » est retirée (la reprise elle-même est inchangée).
    ]);
  }
}
