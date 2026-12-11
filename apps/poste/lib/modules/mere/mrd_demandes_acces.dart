import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_sync/sigh_sync.dart' show accesOrigineRelais;

import '../../kit/kit.dart';
import '../../mere/suivi_demandes_acces.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'mra_affectation.dart' show demanderMotifAppairage, phraseRefusAppairage;
import 'mra_commun.dart';

/// `mere-demandes-acces` : LES DEMANDES D'ACCÈS DES POSTES FILEULS (décision de la Direction du 24/11/2026 : « demande d'accès approuvée à la mère ; pas d'inscription libre »).
///
/// La liste (nom, rôle souhaité, identifiant, poste, date, état) et trois gestes, ABSENTS sans le geste réservé « Gérer l'appairage » : Approuver (rôle modifiable, agent du personnel,
/// motif facultatif ; un rôle à privilèges élevés n'est proposé qu'à qui détient le geste d'approbation des accès élevés, et demande de ressaisir l'identifiant du demandeur), Refuser
/// (motif obligatoire, rendu au poste) et Bloquer l'expéditeur. L'empreinte du mot de passe ne s'affiche jamais : la mère seule la détient, jusqu'à la création du compte.
class EcranDemandesAcces extends EcranMra {
  const EcranDemandesAcces({super.key, super.source, super.intervalle, super.maintenant});
  @override
  String get titre => 'Demandes d’accès';
  @override
  String get description => 'Postes fileuls qui demandent l’accès à la clinique : approuver (rôle, agent du personnel), refuser avec motif, bloquer l’expéditeur.';
  @override
  List<(String, String)> get voisins => const [('mere-appareils', 'Appareils et appairage')];
  @override
  State<EcranDemandesAcces> createState() => _EtatDemandesAcces();
}

class _EtatDemandesAcces extends EtatEcranMra<EcranDemandesAcces> {
  LectureMra<Map<String, Object?>> _etat = const LectureMra(null);

  @override
  Future<void> charger() async => _etat = await lire((s) => s.appairage('GET', '/admin/acces/demandes'));

  bool get _peutGerer => peutEcrire && gestePeutEcran(ContexteEcran.of(context), gesteGererAppairage);
  bool get _peutEleve => gestePeutEcran(ContexteEcran.of(context), gesteApprouverAccesEleve);

  String get _par {
    final c = ContexteEcran.of(context);
    return c.utilisateur.isNotEmpty ? c.utilisateur : c.role;
  }

  DroitsGestes _gestes() {
    final c = ContexteEcran.of(context);
    return DroitsGestes(fiches: c.magasin.collection('rbac').actives, estArchive: c.donnees?.matrice.estArchive);
  }

  List<DaRole> get _roles => [
        for (final r in ((_etat.valeur?['roles'] as List?) ?? const []))
          (id: '${(r as Map)['id']}', libelle: '${r['libelle']}'),
      ];

  String _libelleRole(String id) => _roles.where((r) => r.id == id).firstOrNull?.libelle ?? id;

  Future<void> _poster(String chemin, Map<String, Object?> corps, {required String ok}) async {
    final s = source;
    if (s == null) return;
    try {
      await s.appairage('POST', chemin, corps);
      if (mounted) ToastsSigh.afficher(context, ok, type: TypeToast.succes);
    } catch (e) {
      if (mounted) ToastsSigh.afficher(context, phraseRefusAppairage(e), type: TypeToast.erreur);
    }
    await actualiser();
    // Le bouton de la barre et l'alerte de rappel suivent la décision sans attendre leur prochaine relecture.
    if (mounted) unawaited(SuiviDemandesAcces.de(ContexteEcran.of(context).magasin).actualiser());
  }

  Future<void> _approuver(Map<String, Object?> d) async {
    final g = _gestes();
    // Un rôle à privilèges élevés n'est PROPOSÉ qu'à qui détient le geste réservé (une commande interdite est absente) ; la mère le revérifie.
    final roles = [for (final r in _roles) if (_peutEleve || !daRoleEleve(r.id, g)) r];
    final personnel = [
      for (final p in ContexteEcran.of(context).magasin.collection('personnel').actives)
        OptionChamp('${p['id']}', '${p['nomComplet'] ?? p['nom'] ?? p['id']}'.trim()),
    ]..sort((a, b) => a.libelle.compareTo(b.libelle));
    final souhaite = '${d['role']}';
    final ctl = ControleurFormulaire([
      ChampDef(
          nom: 'role',
          libelle: 'Rôle accordé',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.plein,
          // Le rôle SOUHAITÉ en tête : c'est lui qui est présélectionné.
          options: [for (final r in [...roles.where((r) => r.id == souhaite), ...roles.where((r) => r.id != souhaite)]) OptionChamp(r.id, daRoleEleve(r.id, g) ? '${r.libelle} (privilèges élevés)' : r.libelle)]),
      // Texte d'aide retiré (25/11/2026) : purement explicatif, de même nature que ceux des dialogues d'appairage.
      ChampDef(nom: 'agent', libelle: 'Agent du personnel (facultatif)', type: TypeChamp.select, col: ColChamp.plein, options: [const OptionChamp('', 'Aucun'), ...personnel]),
      const ChampDef(nom: 'motif', libelle: 'Motif (facultatif)', type: TypeChamp.textarea, col: ColChamp.plein),
      ChampDef(
          nom: 'confirmation',
          libelle: 'Confirmation renforcée : ressaisir l’identifiant du demandeur',
          col: ColChamp.plein,
          aide: 'Exigée pour un rôle à privilèges élevés.',
          requisSi: (valeurs) => daRoleEleve('${valeurs['role'] ?? ''}', g),
          valider: (v, valeurs) {
            if (!daRoleEleve('${valeurs['role'] ?? ''}', g)) return null;
            return '${v ?? ''}'.trim() == '${d['identifiant']}' ? null : daRefus(daConfirmationRenforcee).motif;
          }),
    ]);
    final v = await afficherModale<Map<String, Object?>>(context,
        titre: 'Approuver la demande d’accès',
        sousTitre: '${d['nom']} — ${d['identifiant']}',
        taille: TailleModale.sm,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Rôle souhaité : ${_libelleRole(souhaite)}. À l’approbation, le compte est créé avec le mot de passe choisi au poste, le poste est appairé, attribué à ce compte, et reçoit sa configuration.',
              style: styleMraPetit),
          const SizedBox(height: 12),
          FormulaireSigh(controleur: ctl),
        ]),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('dac-approuver-ok'),
                  libelle: 'Approuver',
                  icone: LucideIcons.userRoundCheck,
                  onPressed: () {
                    final r = ctl.valider();
                    if (r != null) Navigator.of(context, rootNavigator: true).pop(r);
                  }),
            ]);
    if (v == null || !mounted) return;
    final c = ContexteEcran.of(context);
    await _poster(
        '/admin/acces/approuver',
        {
          'id': d['id'],
          'role': v['role'],
          if ('${v['agent'] ?? ''}'.isNotEmpty) 'agent': v['agent'],
          if ('${v['motif'] ?? ''}'.trim().isNotEmpty) 'motif': '${v['motif']}'.trim(),
          if ('${v['confirmation'] ?? ''}'.trim().isNotEmpty) 'confirmation': '${v['confirmation']}'.trim(),
          'role_approbateur': c.role,
          'par': _par,
        },
        ok: 'Demande approuvée : le compte est créé, le poste se rattache à son prochain échange.');
  }

  /// Le détail d'une demande d'accès : tout ce que la mère a reçu et la décision prise, sans rien modifier.
  void _detail(BuildContext ctx, Map<String, Object?> l) {
    final d = (l['_d'] as Map).cast<String, Object?>();
    afficherModale<void>(ctx,
        titre: 'Demande d’accès de ${l['nom']}',
        taille: TailleModale.sm,
        corps: DescListeSigh([
          ('Nom', '${l['nom']}'),
          ('Identifiant', '${l['identifiant']}'),
          ('Rôle souhaité', '${l['roleTexte']}'),
          ('Poste', '${l['poste']}'),
          ('Provenance', '${l['provenance']}'),
          ('Date', '${l['date']}'),
          ('État', '${l['etatTexte']}'),
          ('Décision', '${l['decision']}'.isEmpty ? null : '${l['decision']}'),
          if (d['role_accorde'] != null) ('Rôle accordé', _libelleRole('${d['role_accorde']}')),
        ]),
        pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);
  }

  Future<void> _refuser(Map<String, Object?> d, {required bool bloquer}) async {
    final motif = await demanderMotifAppairage(context,
        titre: bloquer ? 'Bloquer l’expéditeur ?' : 'Refuser la demande ?',
        message: bloquer
            ? 'La demande de « ${d['nom']} » est refusée et les prochaines demandes de ce poste le seront aussi. Le motif est écrit au journal.'
            : 'Le motif est rendu au poste de « ${d['nom']} » et écrit au journal. Une nouvelle demande reste possible.',
        libelleOk: bloquer ? 'Bloquer' : 'Refuser');
    if (motif == null || !mounted) return;
    await _poster(bloquer ? '/admin/acces/bloquer' : '/admin/acces/refuser', {'id': d['id'], 'motif': motif, 'par': _par},
        ok: bloquer ? 'Expéditeur bloqué.' : 'Demande refusée : le poste le lira avec le motif.');
  }

  @override
  Widget build(BuildContext context) {
    final e = _etat.valeur;
    final demandes = [for (final d in ((e?['demandes'] as List?) ?? const [])) (d as Map).cast<String, Object?>()];
    final enAttente = demandes.where((d) => d['etat'] == daEtatEnAttente).length;
    final empreinte = '${e?['empreinte'] ?? ''}';
    final validite = (e?['validite_s'] as num?)?.toInt();
    return corps([
      grilleKpi([
        kpiMra('En attente', e == null ? null : enAttente, icone: LucideIcons.hourglass, ton: enAttente > 0 ? TonSigh.attention : TonSigh.succes),
        kpiMra('Demandes (200 dernières)', e == null ? null : demandes.length, icone: LucideIcons.inbox),
        kpiMra('Validité d’une demande', validite == null ? null : (validite >= daSansExpirationHeures * 3600 ? 'Sans limite' : '${validite ~/ 3600} h'), icone: LucideIcons.timer, indice: 'réglage daté de la clinique'),
        KpiSigh(libelle: 'Empreinte de la clinique', valeur: empreinte.isEmpty ? nonDisponible : empreinte, icone: LucideIcons.fingerprint, indice: 'à saisir sur le poste qui demande'),
      ]),
      if (empreinte.isNotEmpty)
        Wrap(spacing: 8, children: [
          BoutonSigh(
              key: const Key('dac-copier-empreinte'),
              libelle: 'Copier l’empreinte',
              icone: LucideIcons.copy,
              variante: VarianteBouton.secondaire,
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: empreinte));
                if (context.mounted) ToastsSigh.afficher(context, 'Empreinte copiée.', type: TypeToast.succes);
              }),
          BoutonSigh(libelle: 'Actualiser', icone: LucideIcons.refreshCw, variante: VarianteBouton.secondaire, onPressed: actualiser),
        ]),
      CarteSigh(
          titre: 'Demandes',
          sansRemplissage: true,
          child: tableauMra(
            colonnes: [
              const ColonneTableau(cle: 'nom', libelle: 'Nom'),
              const ColonneTableau(cle: 'roleTexte', libelle: 'Rôle souhaité'),
              const ColonneTableau(cle: 'identifiant', libelle: 'Identifiant'),
              const ColonneTableau(cle: 'poste', libelle: 'Poste'),
              const ColonneTableau(cle: 'provenance', libelle: 'Provenance'),
              const ColonneTableau(cle: 'date', libelle: 'Date'),
              ColonneTableau(
                  cle: 'etatTexte',
                  libelle: 'État',
                  rendu: (_, l) => BadgeSigh('${l['etatTexte']}', ton: switch (l['etat']) {
                        daEtatEnAttente => TonSigh.attention,
                        daEtatApprouvee => TonSigh.succes,
                        daEtatRefusee || daEtatBloquee => TonSigh.danger,
                        _ => TonSigh.neutre,
                      }),
                  texte: (l) => '${l['etatTexte']}'),
              const ColonneTableau(cle: 'decision', libelle: 'Décision', triable: false),
            ],
            lignes: [
              for (final d in demandes)
                {
                  'id': d['id'],
                  'nom': d['nom'],
                  'roleTexte': _libelleRole('${d['role']}'),
                  'identifiant': d['identifiant'],
                  'poste': '${d['poste_nom'] ?? ''}'.isEmpty ? '${d['poste']}' : '${d['poste_nom']}',
                  // Le chemin de la demande (24/11/2026) : déposée au relais par un poste hors du bâtiment, ou reçue en réseau local.
                  'provenance': d['origine'] == accesOrigineRelais ? 'Relais (Internet)' : 'Réseau local',
                  'date': d['cree_le'] is num ? dateHeureMra(DateTime.fromMillisecondsSinceEpoch((d['cree_le'] as num).toInt())) : nonDisponible,
                  'etat': d['etat'],
                  'etatTexte': daLibelleEtat('${d['etat']}'),
                  'decision': [
                    if (d['role_accorde'] != null && d['role_accorde'] != d['role']) 'rôle accordé : ${_libelleRole('${d['role_accorde']}')}',
                    if ('${d['motif'] ?? ''}'.isNotEmpty) 'motif : ${d['motif']}',
                    if ('${d['decide_par'] ?? ''}'.isNotEmpty) 'par ${d['decide_par']}',
                  ].join(' ; '),
                  '_d': d,
                }
            ],
            messageVide: e == null ? 'Demandes $nonDisponible.' : 'Aucune demande d’accès.',
            indiceVide: e == null ? 'Le service de la mère ne répond pas.' : 'Un poste fileul dépose sa demande depuis « Rejoindre une clinique » ▸ « Demander l’accès ».',
            nomExport: 'demandes-acces',
            // « Détail » sur CHAQUE ligne (lecture, sans droit particulier) : une demande déjà décidée n'a plus de commande de décision, mais elle se relit en entier.
            actionsLigne: (ctx, l) {
                    final d = (l['_d'] as Map).cast<String, Object?>();
                    final detail = BoutonIcone(key: Key('dac-detail-${d['id']}'), icone: LucideIcons.eye, libelle: 'Détail', onPressed: () => _detail(ctx, l));
                    if (!_peutGerer || d['etat'] != daEtatEnAttente) return [detail];
                    return [
                      detail,
                      BoutonSigh(
                          key: Key('dac-approuver-${d['id']}'),
                          libelle: 'Approuver',
                          taille: TailleBouton.sm,
                          icone: LucideIcons.userRoundCheck,
                          onPressed: () => _approuver(d)),
                      BoutonSigh(
                          key: Key('dac-refuser-${d['id']}'),
                          libelle: 'Refuser',
                          taille: TailleBouton.sm,
                          variante: VarianteBouton.secondaire,
                          onPressed: () => _refuser(d, bloquer: false)),
                      BoutonSigh(
                          key: Key('dac-bloquer-${d['id']}'),
                          libelle: 'Bloquer l’expéditeur',
                          taille: TailleBouton.sm,
                          variante: VarianteBouton.danger,
                          onPressed: () => _refuser(d, bloquer: true)),
                    ];
                  },
          )),
    ]);
  }
}
