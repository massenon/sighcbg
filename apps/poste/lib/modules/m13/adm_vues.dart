import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_parametres.dart';
import '../../donnees/magasin.dart';
import '../cfg/cfb_livraison.dart' show LivraisonJeu;
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../m14/commun_m14.dart' show rolesDe;
import '../m4/mat_commun.dart';
import 'adm_commun.dart';

/// Les écrans de M13 construits à la main (`U.dataTable` + `K.creer` + `K.actionsLigne` dans la maquette) : événements & notifications, notes de service,
/// répertoire des ambulances. Le plan de travail annuel (lot PTA) vit dans `pta_vues.dart`.


const TextStyle _petit = TextStyle(color: JetonsShell.slate500, fontSize: 12, height: 16 / 12);

/// Grille de cartes : trois colonnes dès 1024 px, deux dès 640 px, une en dessous (`sm:grid-cols-2 lg:grid-cols-3`), espace 12.
Widget _grille(List<Widget> cartes) => LayoutBuilder(builder: (_, c) {
      final n = c.maxWidth >= 1024 ? 3 : (c.maxWidth >= 640 ? 2 : 1);
      final l = (c.maxWidth - 12 * (n - 1)) / n;
      return Wrap(spacing: 12, runSpacing: 12, children: [for (final k in cartes) SizedBox(width: l, child: k)]);
    });

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m13-evenements
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranEvenements extends StatefulWidget with EcranMaquette {
  const EcranEvenements({super.key});
  @override
  String get titre => 'Événements & notifications';
  @override
  String get description => 'Événements de la clinique et paramétrage des notifications adressées au personnel.';
  @override
  String get regle =>
      'Un événement inscrit ici est annoncé au personnel concerné : la notification sonore prévient le poste au moment voulu, sans que l’agent ait à surveiller l’écran.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      BoutonSigh(libelle: 'Réunions', icone: LucideIcons.usersRound, variante: VarianteBouton.secondaire, onPressed: () => c.aller('m13-reunions')),
      BoutonSigh(libelle: 'Plan de travail annuel (PTA)', icone: LucideIcons.calendarRange, variante: VarianteBouton.secondaire, onPressed: () => c.aller('m13-plan-annuel')),
    ];
  }

  @override
  State<EcranEvenements> createState() => _EcranEvenementsState();
}

class _EcranEvenementsState extends State<EcranEvenements> {
  bool _amorce = false;

  List<ChampDef> _champs(Magasin m) => [
        const ChampDef(nom: 'libelle', libelle: 'Intitulé de l’événement', requis: true, col: ColChamp.plein),
        ChampDef(nom: 'categorie', libelle: 'Catégorie', type: TypeChamp.select, requis: true, options: admOptions(admCategoriesEvenement)),
        const ChampDef(nom: 'date', libelle: 'Date', type: TypeChamp.date, requis: true),
        admChampHeure('heure', 'Heure'),
        const ChampDef(nom: 'lieu', libelle: 'Lieu', col: ColChamp.plein),
        ChampDef(nom: 'responsable', libelle: 'Responsable', type: TypeChamp.select, options: [
          for (final e in m.collection('personnel').actives) OptionChamp('${e['nomComplet']}')
        ]),
        const ChampDef(nom: 'notifier', libelle: 'Notifier le personnel', type: TypeChamp.case_),
        // Vague 2 (Direction, 06/12/2026) : le PUBLIC CIBLE de la notification interne (tout le personnel, ou un rôle lu à la matrice des droits).
        ChampDef(nom: 'publicCible', libelle: 'Public cible', type: TypeChamp.select, options: _optionsPublic(m)),
        const ChampDef(nom: 'observations', libelle: 'Observations', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
      ];

  static List<OptionChamp> _optionsPublic(Magasin m) => [
        const OptionChamp('tous', 'Tout le personnel'),
        for (final r in rolesDe(m))
          if (!r.archive) OptionChamp(r.id, r.label),
      ];

  static String _libellePublic(Magasin m, Object? code) =>
      _optionsPublic(m).firstWhere((o) => o.valeur == '${code ?? 'tous'}', orElse: () => _optionsPublic(m).first).libelle;

  /// DIFFUSER : une notification de poste au public cible (la cloche des postes concernés), tracée sur l'événement ; annulable.
  void _diffuser(BuildContext ctx, ContexteEcran c, CollectionMagasin col, Fiche e) {
    final refus = admRefusDiffusion(e);
    if (refus != null) {
      ToastsSigh.afficher(ctx, refus.motif, type: TypeToast.erreur, detail: refus.geste);
      return;
    }
    final public = '${e['publicCible'] ?? 'tous'}';
    final n = c.magasin.collection('notifications').inserer(admNotificationDiffusion(e, public: public, le: c.aujourdhui, par: acteur(c).nom), prefixe: 'NOT');
    final annulerTrace = col.mettreAJour(e['id'], {
      'diffusions': [
        if (e['diffusions'] is List) ...(e['diffusions'] as List),
        {'le': c.aujourdhui.toIso8601String(), 'par': acteur(c).nom, 'public': public, 'notification': n.fiche['id']},
      ],
    });
    ToastsSigh.afficher(ctx, 'Notification diffusée.', type: TypeToast.succes, detail: '${e['libelle']} — ${_libellePublic(c.magasin, public)}', annuler: () {
      annulerTrace();
      n.annuler();
    });
  }

  void _saisir(BuildContext ctx, ContexteEcran c, CollectionMagasin col, {Fiche? existante}) => admSaisir(ctx,
      col: col,
      champs: _champs(c.magasin),
      existante: existante,
      titreCreation: 'Nouvel événement de la clinique',
      entite: 'Événement',
      prefixeId: 'EVT',
      initiales: {'categorie': 'Santé publique', 'date': iso(c.aujourdhui), 'heure': '09:00', 'notifier': true, 'publicCible': 'tous'},
      detailToast: (f) => '${f['libelle'] ?? ''}',
      fiche: (v, e) {
        v['heure'] = admHeure(v['heure']);
        if (e == null) {
          // Création : référence EVT-NNNN (le préfixe diffère de celui du jeu, E532 porté fidèlement) et canal « In-app » si l'événement est annoncé.
          v['reference'] = admReferenceEvenement(col.toutes, date: v['date']);
          v['canaux'] = v['notifier'] == true ? ['In-app'] : <String>[];
        } else {
          // E532 : cocher « Notifier le personnel » pose un canal, le décocher les retire.
          v['canaux'] = admCanauxEvenement(v['notifier'], e['canaux']);
        }
        return admSansNuls(v);
      },
      apres: (_) => Future<void>.delayed(const Duration(milliseconds: 600), () {
            // `U.alerter(…, { son: 'information', type: 'success' })` : l'annonce suit le message de création.
            if (ctx.mounted) ToastsSigh.afficher(ctx, 'Événement inscrit au calendrier de la clinique.', type: TypeToast.succes);
          }));

  Widget _carte(Fiche e, DateTime now, int urgentJours) {
    final j = admJoursAvant(now, e['date']);
    final canaux = e['canaux'] is List ? [for (final x in e['canaux'] as List) '$x'] : <String>[];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: JetonsShell.slate200)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Flexible(child: BadgeSigh('${e['categorie'] ?? ''}', ton: TonSigh.navy)),
          const SizedBox(width: 8),
          Text(admDelaiEvenement(j),
              style: TextStyle(color: admDelaiUrgent(j, urgentJours: urgentJours) ? JetonsShell.danger600 : JetonsShell.slate400, fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 8),
        Text('${e['libelle'] ?? ''}', style: const TextStyle(color: JetonsShell.slate800, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text('${dateJour(admDate(e['date'])!)} à ${e['heure'] ?? ''}', style: _petit),
        Text('${e['lieu'] ?? ''} — ${e['responsable'] ?? ''}', style: const TextStyle(color: JetonsShell.slate400, fontSize: 12, height: 16 / 12)),
        if (matVrai(e['notifier'])) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 4, runSpacing: 4, children: [for (final k in canaux) BadgeSigh(k, ton: TonSigh.info)]),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('evenementsEtablissement');
    if (!_amorce) {
      _amorce = true;
      if (col.toutes.isEmpty && LivraisonJeu.avecJeu) {
        final noms = [for (final p in c.magasin.collection('personnel').actives) '${p['nomComplet']}'];
        if (noms.isNotEmpty) {
          for (final f in admAmorcerEvenements(c.aujourdhui, noms).reversed) {
            col.inserer(f);
          }
        }
      }
    }
    return ListenableBuilder(
        listenable: col,
        builder: (context, _) {
          final rows = col.actives;
          final prochains = admProchainsEvenements(rows, c.aujourdhui);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            admLectureSeule(c),
            admKpis(admKpisEvenements(rows, c.aujourdhui)),
            const SizedBox(height: 16),
            if (prochains.isNotEmpty) ...[
              CarteSigh(titre: 'Prochains événements', child: _grille([for (final e in prochains) _carte(e, c.aujourdhui, seuilClinique(c.magasin, 'administration.delaiUrgentEvenementJours', c.aujourdhui))])),
              const SizedBox(height: 16),
            ],
            TableauSigh(
              titre: 'Tous les événements',
              lignes: rows,
              taillePage: 15,
              nomExport: 'evenements',
              triInitial: 'date',
              sensInitial: 'desc',
              filtres: [FiltreTableau(nom: 'categorie', libelle: 'Catégorie', options: admOptions(admCategoriesPresentes(rows)))],
              actions: [
                if (c.droit.editer)
                  BoutonSigh(libelle: 'Nouveau', icone: LucideIcons.plus, taille: TailleBouton.sm, onPressed: () => _saisir(context, c, col)),
              ],
              archivage: ArchivageLot(collection: col, droit: c.droit.annuler),
              actionsLigne: (ctx, f) => admActionsLigne(ctx, c, col, f, modifier: (x) => _saisir(ctx, c, col, existante: x), avant: [
                    if (c.droit.editer) BoutonIcone(icone: LucideIcons.megaphone, libelle: 'Diffuser une notification interne', onPressed: () => _diffuser(ctx, c, col, f)),
                  ]),
              colonnes: [
                ColonneTableau(cle: 'reference', libelle: 'N°', sansCoupure: true, rendu: (_, r) => matRef(r['reference'])),
                const ColonneTableau(cle: 'libelle', libelle: 'Événement'),
                ColonneTableau(cle: 'categorie', libelle: 'Catégorie', rendu: (_, r) => BadgeSigh('${r['categorie'] ?? ''}', ton: TonSigh.navy)),
                ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (r) => admDateFR(r['date'])),
                const ColonneTableau(cle: 'heure', libelle: 'Heure', sansCoupure: true),
                const ColonneTableau(cle: 'lieu', libelle: 'Lieu'),
                const ColonneTableau(cle: 'responsable', libelle: 'Responsable'),
                ColonneTableau(cle: 'publicCible', libelle: 'Public cible', texte: (r) => _libellePublic(c.magasin, r['publicCible'])),
                ColonneTableau(
                    cle: 'diffusions',
                    libelle: 'Diffusions',
                    droite: true,
                    valeur: (r) => r['diffusions'] is List ? (r['diffusions'] as List).length : 0,
                    texte: (r) => '${r['diffusions'] is List ? (r['diffusions'] as List).length : 0}'),
                ColonneTableau(
                    cle: 'notifier',
                    libelle: 'Notification',
                    texte: (r) => matVrai(r['notifier']) ? [for (final k in (r['canaux'] as List? ?? const [])) '$k'].join(', ') : 'Aucune',
                    rendu: (_, r) => !matVrai(r['notifier'])
                        ? const Text('Aucune', style: TextStyle(color: JetonsShell.slate400, fontSize: 12, height: 16 / 12))
                        : Wrap(spacing: 4, runSpacing: 4, children: [for (final k in (r['canaux'] as List? ?? const [])) BadgeSigh('$k', ton: TonSigh.info)])),
              ],
            ),
            const SizedBox(height: 16),
            CarteSigh(
              titre: 'Paramétrage des notifications système',
              actions: [
                BoutonSigh(libelle: 'Modifier le paramétrage', icone: LucideIcons.settings, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => c.aller('cfg-notifications')),
              ],
              child: MiniTableauSigh(colonnes: [
                ColonneMini('Événement déclencheur', (x) => '${x['n']}'),
                ColonneMini('Description', (x) => '${x['d']}'),
                ColonneMini('Canaux actifs', (x) => '', rendu: (x) => Wrap(spacing: 4, runSpacing: 4, children: [for (final k in (x['c'] as List)) BadgeSigh('$k', ton: TonSigh.succes)])),
              ], lignes: [
                for (final n in admNotificationsSysteme) {'n': n.$1, 'd': n.$2, 'c': n.$3}
              ]),
            ),
          ]);
        });
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m13-plan-annuel : le PLAN DE TRAVAIL ANNUEL (lot PTA, 17/11/2026) a son propre fichier, `pta_vues.dart`.
// ---------------------------------------------------------------------------------------------------------------------------------------------

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m13-notes-service
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// LE REGISTRE DES NOTES DE SERVICE (vague 2, Direction, 06/12/2026) : rédaction en brouillon, soumission, publication SIGNÉE par la Direction (ou renvoi
/// motivé), archivage ; à la publication, une notification au personnel ; chaque agent ACCUSE LECTURE nominativement ; la note s'imprime en PDF. Une commande
/// refusée est absente ; une transition refusée se nomme (`admRefusTransitionNote`). Collection `notesService` ; rien ne se supprime (RG-14).
class RegistreNotesService extends StatelessWidget {
  const RegistreNotesService({super.key});

  static const _collection = 'notesService';

  bool _direction(ContexteEcran c) => gestePeutEcran(c, gesteValiderRefDirection);

  List<String> _destinataires(ContexteEcran c) => [for (final p in c.magasin.collection('personnel').actives) '${p['nomComplet']}'];

  void _saisir(BuildContext ctx, ContexteEcran c, CollectionMagasin col, {Fiche? existante}) {
    if (existante != null) {
      final r = admRefusModifierNote(existante);
      if (r != null) {
        ToastsSigh.afficher(ctx, r.motif, type: TypeToast.erreur, detail: r.geste);
        return;
      }
    }
    admSaisir(ctx,
        col: col,
        champs: const [
          ChampDef(nom: 'objet', libelle: 'Objet', requis: true, col: ColChamp.plein),
          ChampDef(nom: 'destinataires', libelle: 'Destinataires', aide: 'Tout le personnel, un service, une fonction…', col: ColChamp.plein),
          ChampDef(nom: 'dateEffet', libelle: 'Date d’effet', type: TypeChamp.date),
          // DOCUMENT MIS EN FORME (Direction, 08/12/2026) : éditeur riche rétro-compatible (texte brut sous `texte`, Delta sous `texteRiche`).
          ChampDef(nom: 'texte', libelle: 'Texte de la note', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 10, requis: true, col: ColChamp.plein),
        ],
        existante: existante,
        titreCreation: 'Nouvelle note de service',
        entite: 'Note de service',
        prefixeId: 'NDS',
        initiales: {'destinataires': 'Tout le personnel', 'dateEffet': iso(c.aujourdhui)},
        detailToast: (f) => '${f['reference'] ?? ''} — ${f['objet'] ?? ''}',
        fiche: (v, e) {
          if (e == null) {
            v['reference'] = numeroSuivant('adm.notes-service', date: iso(c.aujourdhui), existants: col.toutes);
            v['statutNote'] = 'brouillon';
            v['redacteur'] = acteur(c).nom;
          }
          return admSansNuls(v);
        });
  }

  Future<void> _transition(BuildContext ctx, ContexteEcran c, CollectionMagasin col, Fiche n, String vers) async {
    String? motif;
    if (vers == 'brouillon') {
      motif = await confirmerAvecMotif(ctx,
          titre: 'Renvoyer la note au rédacteur ?', message: 'Le motif est transmis au rédacteur ; la note redevient un brouillon modifiable.', libelleOk: 'Renvoyer');
      if (motif == null || !ctx.mounted) return;
    }
    final refus = admRefusTransitionNote(n, vers, direction: _direction(c), motif: motif);
    if (refus != null) {
      ToastsSigh.afficher(ctx, refus.motif, type: TypeToast.erreur, detail: refus.geste);
      return;
    }
    final annuler = col.mettreAJour(n['id'], admTransitionNote(n, vers, par: acteur(c).nom, le: c.aujourdhui, motif: motif));
    VoidCallback? annulerNotif;
    if (vers == 'publiee') {
      annulerNotif = c.magasin.collection('notifications').inserer({
        'type': 'note_service',
        'poste': 'tous',
        'destinataire': null,
        // F5 (Direction, 09/12/2026) : le nombre seul, jamais le nom de l'agent qui publie ; « Voir » ouvre les notes publiées.
        'libelle': notifCompte(1, 'note de service publiée', 'notes de service publiées'),
        'detail': 'Note ${n['reference']} : ${n['objet']}. Ouvrez « Notes de service » pour la lire et en accuser lecture.',
        'filtreLien': {'nom': 'statutNote', 'valeur': 'publiee'},
        'priorite': 'normale',
        'reference': '${n['reference']}',
        'ecran': 'm13-notes-service',
        'lue': false,
        'creeLe': c.aujourdhui.toIso8601String(),
        'statut': 'actif',
      }, prefixe: 'NOT').annuler;
    }
    if (!ctx.mounted) return;
    ToastsSigh.afficher(ctx, 'Note « ${admStatutsNote[vers]!.$1} ».',
        type: TypeToast.succes,
        detail: '${n['reference']}${vers == 'publiee' ? ' — le personnel est notifié.' : ''}',
        annuler: () {
          annulerNotif?.call();
          annuler();
        });
  }

  void _accuser(BuildContext ctx, ContexteEcran c, CollectionMagasin col, Fiche n) {
    final a = acteur(c);
    final refus = admRefusAccuse(n, a.nom);
    if (refus != null) {
      ToastsSigh.afficher(ctx, refus.motif, type: TypeToast.erreur, detail: refus.geste);
      return;
    }
    final annuler = col.mettreAJour(n['id'], admAccuserLecture(n, nom: a.nom, utilisateurId: a.utilisateurId, role: c.role, le: c.aujourdhui));
    ToastsSigh.afficher(ctx, 'Lecture accusée.', type: TypeToast.succes, detail: '${n['reference']} — ${a.nom}', annuler: annuler);
  }

  void _lectures(BuildContext ctx, ContexteEcran c, Fiche n) {
    final lus = admAccuses(n);
    final non = admNonLecteurs(n, _destinataires(c));
    afficherTiroir<void>(ctx,
        titre: 'Accusés de lecture — ${n['reference']}',
        sousTitre: '${lus.length} lecture(s), ${non.length} agent(s) en attente',
        largeurMax: 672,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          MiniTableauSigh(colonnes: [
            ColonneMini('Agent', (x) => '${x['nom']}'),
            ColonneMini('Rôle', (x) => '${x['role'] ?? '—'}'),
            ColonneMini('Lu le', (x) => matDateHeure(x['le'])),
          ], lignes: lus),
          const SizedBox(height: 16),
          if (non.isNotEmpty) NoteSigh('Pas encore lue par : ${non.join(', ')}.', ton: TonSigh.attention, icone: LucideIcons.eyeOff),
        ]));
  }

  void _imprimer(BuildContext ctx, ContexteEcran c, Fiche n) {
    final lus = admAccuses(n);
    matImprimer(ctx,
        titre: 'Note de service',
        sousTitre: '${n['reference']} — ${n['objet'] ?? ''}',
        filigrane: admStatutNoteCode(n) == 'publiee' || admStatutNoteCode(n) == 'archivee' ? null : 'PROJET',
        cartouche: [
          ('Référence', '${n['reference']}'),
          ('Objet', '${n['objet'] ?? ''}'),
          ('Destinataires', '${n['destinataires'] ?? ''}'),
          ('Date d’effet', matVrai(n['dateEffet']) ? admDateFR(n['dateEffet']) : '—'),
          ('Statut', admStatutsNote[admStatutNoteCode(n)]!.$1),
          if (matVrai(n['publieeLe'])) ('Publiée le', admDateFR(n['publieeLe'])),
        ],
        blocs: [
          blocTexteOuRiche(n, 'texte', vide: ''),
          if (lus.isNotEmpty) ...[
            const BlocTexte('Accusés de lecture', gras: true),
            BlocTableau(TableauEtat(colonnes: [
              ColonneEtat(libelle: 'Agent', valeur: (l) => l['nom']),
              ColonneEtat(libelle: 'Rôle', valeur: (l) => l['role'] ?? '—'),
              ColonneEtat(libelle: 'Lu le', valeur: (l) => matDateHeure(l['le'])),
            ], lignes: lus)),
          ],
        ],
        signatures: [Signature('La Direction', qualite: PaiQualite.daf, nom: matVrai(n['signePar']) ? '${n['signePar']}' : null)]);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection(_collection);
    final direction = _direction(c);
    return ListenableBuilder(
        listenable: Listenable.merge([col, c.magasin.collection('personnel')]),
        builder: (context, _) {
          final rows = col.actives;
          final effectif = _destinataires(c).length;
          final moi = acteur(c).nom;
          final aLire = rows.where((n) => admStatutNoteCode(n) == 'publiee' && !admAAccuse(n, moi)).length;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (aLire > 0) ...[
              NoteSigh('$aLire note(s) publiée(s) attendent votre accusé de lecture.', ton: TonSigh.attention, icone: LucideIcons.bookOpenCheck),
              const SizedBox(height: 12),
            ],
            TableauSigh(
              titre: 'Registre des notes de service',
              lignes: rows,
              taillePage: 10,
              nomExport: 'notes-service',
              triInitial: 'reference',
              sensInitial: 'desc',
              messageVide: 'Aucune note de service rédigée. « Nouvelle note » ouvre un brouillon ; la Direction la publie après soumission.',
              filtres: [
                FiltreTableau(nom: 'statutNote', libelle: 'Statut', options: [for (final e in admStatutsNote.entries) OptionChamp(e.key, e.value.$1)], correspond: (r, v) => admStatutNoteCode(r) == v),
              ],
              actions: [
                if (c.droit.editer) BoutonSigh(libelle: 'Nouvelle note', icone: LucideIcons.plus, taille: TailleBouton.sm, onPressed: () => _saisir(context, c, col)),
              ],
              archivage: ArchivageLot(collection: col, droit: c.droit.annuler),
              actionsLigne: (ctx, n) {
                final s = admStatutNoteCode(n);
                return [
                  BoutonIcone(icone: LucideIcons.printer, libelle: 'Imprimer la note (PDF)', onPressed: () => _imprimer(ctx, c, n)),
                  if (s == 'publiee' && !admAAccuse(n, moi)) BoutonIcone(icone: LucideIcons.bookOpenCheck, libelle: 'Accuser lecture', onPressed: () => _accuser(ctx, c, col, n)),
                  if (s == 'publiee' || s == 'archivee') BoutonIcone(icone: LucideIcons.users, libelle: 'Accusés de lecture', onPressed: () => _lectures(ctx, c, n)),
                  if (c.droit.editer && s == 'brouillon') ...[
                    BoutonIcone(icone: LucideIcons.pencil, libelle: 'Modifier', onPressed: () => _saisir(ctx, c, col, existante: n)),
                    BoutonIcone(icone: LucideIcons.send, libelle: 'Soumettre à la Direction', onPressed: () => _transition(ctx, c, col, n, 'soumise')),
                  ],
                  if (direction && s == 'soumise') ...[
                    BoutonIcone(icone: LucideIcons.fileSignature, libelle: 'Signer et publier', onPressed: () => _transition(ctx, c, col, n, 'publiee')),
                    BoutonIcone(icone: LucideIcons.undo2, libelle: 'Renvoyer au rédacteur', onPressed: () => _transition(ctx, c, col, n, 'brouillon')),
                  ],
                  if (direction && s == 'publiee') BoutonIcone(icone: LucideIcons.archive, libelle: 'Archiver la note', onPressed: () => _transition(ctx, c, col, n, 'archivee')),
                ];
              },
              colonnes: [
                ColonneTableau(cle: 'reference', libelle: 'N°', sansCoupure: true, rendu: (_, r) => matRef(r['reference'])),
                const ColonneTableau(cle: 'objet', libelle: 'Objet'),
                const ColonneTableau(cle: 'redacteur', libelle: 'Rédacteur'),
                ColonneTableau(
                    cle: 'statutNote',
                    libelle: 'Statut',
                    texte: (r) => admStatutsNote[admStatutNoteCode(r)]!.$1,
                    rendu: (_, r) {
                      final x = admStatutsNote[admStatutNoteCode(r)]!;
                      return BadgeSigh(x.$1, ton: matTon(x.$2));
                    }),
                ColonneTableau(cle: 'publieeLe', libelle: 'Publiée le', sansCoupure: true, texte: (r) => matVrai(r['publieeLe']) ? admDateFR(r['publieeLe']) : '—'),
                ColonneTableau(
                    cle: 'lectures',
                    libelle: 'Lectures',
                    droite: true,
                    valeur: (r) => admAccuses(r).length,
                    texte: (r) => admStatutNoteCode(r) == 'brouillon' || admStatutNoteCode(r) == 'soumise' ? '—' : '${admAccuses(r).length} / $effectif'),
              ],
            ),
          ]);
        });
  }
}

class EcranNotesService extends StatelessWidget with EcranMaquette {
  const EcranNotesService({super.key});
  @override
  String get titre => 'Notes de service';
  @override
  String get description => 'Notes de service en vigueur, versions et dates d’effet — sources des règles métier du système.';
  @override
  String get regle =>
      'Les notes de service ne sont pas de simples documents archivés : elles constituent les règles métier versionnées qui pilotent les moteurs d’évaluation et de primes.';

  Widget _note(BuildContext context, AdmNoteService n, {required String moteur, required Widget table}) {
    final c = ContexteEcran.of(context);
    return Container(
      decoration: decorationCarte(),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: JetonsShell.slate100))),
            child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 8, spacing: 12, children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                // La référence de la note ne s'affiche plus (Direction, 25/11/2026, images 179 et 181) : l'objet titre la carte.
                Text(n.objet, style: const TextStyle(color: JetonsShell.slate900, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600)),
              ]),
              Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                BadgeSigh('Version ${n.version}', ton: TonSigh.navy),
                BadgeSigh(n.statut, ton: TonSigh.succes),
                BoutonSigh(libelle: 'Ouvrir le moteur', icone: LucideIcons.arrowRight, taille: TailleBouton.sm, variante: VarianteBouton.fantome, onPressed: () => c.aller(moteur)),
              ]),
            ]),
          ),
          Padding(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DescListeSigh([
                  ('Objet', n.objet),
                  ('Date de signature', admDateFR(n.dateSignature)),
                  ('Date d’effet', admDateFR(n.dateEffet)),
                  ('Signataire', paiSignataireLibelle(c.magasin.collection('personnel').actives, PaiQualite.directeurMedical, n.signataire)),
                  ('Statut', BadgeSigh(n.statut, ton: TonSigh.succes)),
                  ('Mention', n.mention),
                  ('Provenance', sansMentionNoteService(n.source)),
                ]),
                const SizedBox(height: 12),
                table,
              ])),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final agents = c.magasin.collection('personnel').actives.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Vague 2 (Direction, 06/12/2026) : le registre des notes rédigées au logiciel, avec circuit et accusé de lecture ; puis les notes qui pilotent les moteurs.
      const RegistreNotesService(),
      const SizedBox(height: 24),
      const Text('Notes qui pilotent les moteurs d’évaluation et de primes', style: TextStyle(color: JetonsShell.slate900, fontSize: 16, height: 24 / 16, fontWeight: FontWeight.w600)),
      const SizedBox(height: 12),
      admKpis(admKpisNotesService(agents)),
      const SizedBox(height: 16),
      _note(context, admNs131,
          moteur: 'm10-evaluations',
          table: MiniTableauSigh(colonnes: [
            ColonneMini('N°', (x) => '${x['num']}'),
            ColonneMini('Élément d’évaluation', (x) => '${x['label']}'),
            ColonneMini('Moyenne', (x) => '− ${x['moyenne']} %', droite: true),
            ColonneMini('Faible à mauvaise', (x) => '− ${x['faible']} %', droite: true),
          ], lignes: [
            for (final k in admCriteresNs131) {'num': k.numero, 'label': k.libelle, 'moyenne': k.moyenne, 'faible': k.faible}
          ])),
      const SizedBox(height: 16),
      _note(context, admNs132,
          moteur: 'm10-primes',
          table: MiniTableauSigh(colonnes: [
            ColonneMini('Prime', (x) => '${x['label']}'),
            ColonneMini('Mode', (x) => admModePrime('${x['mode']}')),
            ColonneMini('Fonctions concernées', (x) => '',
                rendu: (x) => Wrap(spacing: 4, runSpacing: 4, children: [for (final f in (x['fonctions'] as List)) BadgeSigh(admLibelleCourtFonction('$f'), ton: TonSigh.neutre)])),
          ], lignes: [
            for (final p in admPrimesNs132) {'label': p.libelle, 'mode': p.mode, 'fonctions': p.montants.keys.toList()}
          ])),
      const SizedBox(height: 16),
      const NoteSigh(
          'Une nouvelle note de service crée une nouvelle version de la règle, avec sa propre date d’effet. L’historique demeure intact : les paies et évaluations antérieures conservent le barème qui leur était applicable.',
          ton: TonSigh.info,
          icone: LucideIcons.history),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m13-repertoire-ambulances
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// On vient ici DANS UNE URGENCE : les disponibles remontent en tête, le numéro se lit en grand, la dernière vérification est datée, et JAMAIS un numéro
/// d'urgence réel n'est inventé — une structure dont le numéro n'est pas relevé a une fiche vide qui le dit. Seul le JEU DE DÉMONSTRATION porte des numéros,
/// visiblement fictifs et non composables (00 00 00 00 0N, mention « Numéro fictif de démonstration » sur chaque fiche).
class EcranRepertoireAmbulances extends StatefulWidget with EcranMaquette {
  const EcranRepertoireAmbulances({super.key});
  @override
  String get titre => 'Répertoire des ambulances';
  @override
  String get description => 'Numéros d’ambulance tenus à jour par l’accueil, avec appel rapide et disponibilité.';
  @override
  String get regle =>
      'On vient ici dans une urgence. Les ambulances disponibles remontent en tête, le numéro se lit d’un coup d’œil, et la date de dernière vérification est affichée : un répertoire d’urgence dont on ignore l’âge est un répertoire qu’on n’ose pas utiliser. Un numéro périmé est signalé, jamais masqué — un vieux numéro vaut mieux que rien.';

  @override
  State<EcranRepertoireAmbulances> createState() => _EcranRepertoireState();
}

class _EcranRepertoireState extends State<EcranRepertoireAmbulances> {
  bool _amorce = false;
  int _joursEcheance = 0;

  List<ChampDef> get _champs => [
        const ChampDef(nom: 'libelle', libelle: 'Désignation', requis: true),
        ChampDef(nom: 'type', libelle: 'Type', type: TypeChamp.select, requis: true, options: [for (final t in admTypesAmbulance) OptionChamp(t.code, t.libelle)]),
        // E535 : jamais obligatoire — « laisser la fiche à compléter », exiger un numéro forcerait à en inventer un.
        const ChampDef(nom: 'telephone', libelle: 'Téléphone', aide: 'Le numéro que l’accueil compose. Ne rien inventer : laisser la fiche à compléter.'),
        const ChampDef(nom: 'telephone2', libelle: 'Second numéro'),
        const ChampDef(nom: 'contact', libelle: 'Personne à demander'),
        const ChampDef(nom: 'base', libelle: 'Base ou localisation'),
        ChampDef(nom: 'disponibilite', libelle: 'Disponibilité', type: TypeChamp.select, requis: true, options: [for (final d in admDisponibilites) OptionChamp(d.code, d.libelle)]),
        const ChampDef(nom: 'capacite', libelle: 'Capacité et équipement', aide: 'Brancard, oxygène, accompagnant possible…'),
        // Vague 2 (Direction, 06/12/2026) : les échéances administratives du véhicule, signalées avant terme.
        const ChampDef(nom: 'immatriculation', libelle: 'Immatriculation'),
        const ChampDef(nom: 'echeanceAssurance', libelle: 'Échéance de l’assurance', type: TypeChamp.date),
        const ChampDef(nom: 'echeanceVisite', libelle: 'Échéance de la visite technique', type: TypeChamp.date),
        const ChampDef(nom: 'observations', libelle: 'Observations', type: TypeChamp.textarea, lignes: 2),
      ];

  void _saisir(BuildContext ctx, ContexteEcran c, CollectionMagasin col, {Fiche? existante}) => admSaisir(ctx,
      col: col,
      champs: _champs,
      existante: existante,
      titreCreation: 'Fiche ambulance',
      entite: 'Ambulance',
      prefixeId: 'AMB',
      detailToast: (f) => '${f['libelle'] ?? ''}',
      fiche: (v, e) => e == null ? admSansNuls(admFicheAmbulance(v, c.aujourdhui)) : v);

  void _verifier(BuildContext ctx, ContexteEcran c, CollectionMagasin col, Fiche r) {
    col.mettreAJour(r['id'], {'verifieLe': iso(c.aujourdhui), 'verifiePar': acteur(c).nom});
    ToastsSigh.afficher(ctx, 'Numéro confirmé à jour.', type: TypeToast.succes, detail: '${r['libelle']}');
  }

  void _basculer(BuildContext ctx, CollectionMagasin col, Fiche r) {
    final ctl = ControleurFormulaire([
      ChampDef(nom: 'disponibilite', libelle: 'Disponibilité', type: TypeChamp.select, requis: true, options: [for (final d in admDisponibilites) OptionChamp(d.code, d.libelle)]),
      const ChampDef(nom: 'observations', libelle: 'Précision'),
    ], {'disponibilite': r['disponibilite']});
    afficherModale<void>(ctx,
        titre: 'Disponibilité — ${r['libelle']}',
        taille: TailleModale.sm,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Appliquer',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    col.mettreAJour(r['id'], v);
                    fermer();
                    ToastsSigh.afficher(ctx, 'Disponibilité mise à jour.', type: TypeToast.succes, detail: '${r['libelle']} — ${admDisponibilite(v['disponibilite']).libelle}');
                  }),
            ]);
  }

  void _detail(BuildContext ctx, Fiche x) {
    afficherTiroir<void>(ctx,
        titre: '${x['libelle']}',
        largeurMax: 672,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DescListeSigh([
            ('Désignation', '${x['libelle'] ?? ''}'),
            ('Type', admTypeAmbulance(x['type']).libelle),
            ('Téléphone', matVrai(x['telephone']) ? '${x['telephone']}' : 'à renseigner'),
            ('Second numéro', matVrai(x['telephone2']) ? '${x['telephone2']}' : '—'),
            ('Personne à demander', matVrai(x['contact']) ? '${x['contact']}' : '—'),
            ('Base', matVrai(x['base']) ? '${x['base']}' : '—'),
            ('Disponibilité', admDisponibilite(x['disponibilite']).libelle),
            ('Capacité', matVrai(x['capacite']) ? '${x['capacite']}' : '—'),
            ('Vérifié le', matVrai(x['verifieLe']) ? admDateFR(x['verifieLe']) : 'jamais'),
            ('Immatriculation', matVrai(x['immatriculation']) ? '${x['immatriculation']}' : '—'),
            ('Échéance de l’assurance', matVrai(x['echeanceAssurance']) ? admDateFR(x['echeanceAssurance']) : 'non renseignée'),
            ('Échéance de la visite technique', matVrai(x['echeanceVisite']) ? admDateFR(x['echeanceVisite']) : 'non renseignée'),
            ('Origine de la fiche', matVrai(x['source']) ? '${x['source']}' : '—'),
          ]),
          if (matVrai(x['observations'])) ...[
            const SizedBox(height: 16),
            const Text('Observations', style: TextStyle(color: JetonsShell.slate900, fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('${x['observations']}', style: const TextStyle(color: JetonsShell.slate600, fontSize: 14, height: 20 / 14)),
          ],
          if (!matVrai(x['telephone'])) ...[
            const SizedBox(height: 16),
            NoteSigh('Le numéro de cette structure n’a pas été relevé. La fiche reste vide plutôt que de porter une valeur inventée.', ton: TonSigh.attention, icone: LucideIcons.phoneOff),
          ],
        ]));
  }

  Widget _cartes(List<Fiche> rows, DateTime now) {
    final cartes = <Widget>[];
    for (final r in admOrdreAppelRapide(rows)) {
      final d = admDisponibilite(r['disponibilite']);
      final t = admTypeAmbulance(r['type']);
      final joignable = r['disponibilite'] == 'disponible' && matVrai(r['telephone']);
      final alerte = admAlerteVerification(r, now);
      cartes.add(Container(
        key: Key('adm:appel:${r['id']}'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: joignable ? JetonsShell.success50 : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: joignable ? JetonsShell.success200 : JetonsShell.slate200)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Flexible(child: Text('${r['libelle'] ?? ''}', style: const TextStyle(color: JetonsShell.slate800, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600))),
            const SizedBox(width: 8),
            admBadge(d.libelle, d.ton),
          ]),
          Padding(padding: const EdgeInsets.only(top: 4), child: Text('${t.libelle}${matVrai(r['base']) ? ' — ${r['base']}' : ''}', style: _petit)),
          if (matVrai(r['telephone'])) ...[
            // Le numéro EN GRAND : à l'accueil, on compose sur un téléphone posé à côté — il doit se lire d'un coup d'œil, sans loupe.
            Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Tooltip(
                    message: admHrefTel(r['telephone']),
                    child: Text('${r['telephone']}',
                        style: const TextStyle(fontFamily: matPoliceMono, fontSize: 24, height: 32 / 24, fontWeight: FontWeight.w700, color: JetonsShell.navy900)))),
            if (r['fictif'] == true)
              const Padding(padding: EdgeInsets.only(top: 2), child: Text(admMentionNumeroFictif, style: TextStyle(color: JetonsShell.warning700, fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic))),
            if (matVrai(r['telephone2']))
              Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Tooltip(
                      message: admHrefTel(r['telephone2']),
                      child: Text('${r['telephone2']}', style: const TextStyle(fontFamily: matPoliceMono, fontSize: 14, height: 20 / 14, color: JetonsShell.slate600)))),
          ] else
            const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('Numéro à renseigner', style: TextStyle(color: JetonsShell.warning700, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500, fontStyle: FontStyle.italic))),
          if (matVrai(r['contact'])) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Demander : ${r['contact']}', style: _petit)),
          if (alerte != null)
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(alerte, style: const TextStyle(color: JetonsShell.warning700, fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w500))),
          for (final e in admAlertesEcheances(r, now, joursAlerte: _joursEcheance))
            Padding(padding: const EdgeInsets.only(top: 4), child: Text(e, style: const TextStyle(color: JetonsShell.danger600, fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w500))),
        ]),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      NoteSigh(admNoteAppelRapide, ton: TonSigh.info, icone: LucideIcons.ambulance),
      const SizedBox(height: 12),
      _grille(cartes),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('ambulances');
    if (!_amorce) {
      _amorce = true;
      // Jamais dans un build sans jeu (Direction, 24/11/2026) : le répertoire est exporté (`docs/donnees-livrees/ambulances.xlsx`), l'écran démarre vide.
      if (col.toutes.isEmpty && LivraisonJeu.avecJeu) {
        final chauffeur = c.magasin.collection('personnel').actives.where((a) => a['fonction'] == 'chauffeur').firstOrNull;
        for (final f in admAmorcerRepertoire(c.aujourdhui, chauffeur == null ? 'Chauffeur de garde' : '${chauffeur['nomComplet']}')) {
          col.inserer(f, prefixe: 'AMB');
        }
      }
    }
    return ListenableBuilder(
        listenable: col,
        builder: (context, _) {
          final rows = col.actives;
          final sansNumero = admNoteSansNumero(rows);
          final now = c.aujourdhui;
          final joursVerif = seuilClinique(c.magasin, 'administration.joursVerificationRepertoireJours', now);
          _joursEcheance = seuilClinique(c.magasin, 'administration.joursAlerteEcheanceAmbulance', now);
          final echeances = [for (final r in rows) for (final e in admAlertesEcheances(r, now, joursAlerte: _joursEcheance)) '${r['libelle']} : $e'];
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            admLectureSeule(c),
            admKpis(admKpisRepertoire(rows, now, joursVerification: joursVerif)),
            const SizedBox(height: 16),
            if (admNoteDemo(rows) case final demo?) ...[
              NoteSigh(demo, ton: TonSigh.info, icone: LucideIcons.flaskConical),
              const SizedBox(height: 16),
            ],
            if (sansNumero != null) ...[
              NoteSigh(sansNumero, ton: TonSigh.attention, icone: LucideIcons.phoneOff),
              const SizedBox(height: 16),
            ],
            if (echeances.isNotEmpty) ...[
              NoteSigh('Échéances à surveiller — ${echeances.join(' ; ')}.', ton: TonSigh.danger, icone: LucideIcons.calendarClock),
              const SizedBox(height: 16),
            ],
            if (rows.isEmpty) ...[
              // Catalogue vide (Direction, 06/12/2026) : le message dit comment le remplir. Le bouton isolé « Ouvrir les importations » est retiré (Direction, 08/12/2026) :
              // « Importer » est dans la barre du tableau et ouvre la fenêtre d'import des ambulances sans quitter l'écran.
              NoteSigh('Aucune ambulance au répertoire. Ajoutez chaque véhicule ou structure par « Ajouter une ambulance », ou reprenez une liste existante par « Importer ».',
                  ton: TonSigh.attention, icone: LucideIcons.ambulance),
              const SizedBox(height: 16),
            ],
            CarteSigh(titre: 'Appel rapide', child: _cartes(rows, now)),
            const SizedBox(height: 16),
            TableauSigh(
              lignes: admTrierRepertoire(rows),
              // Répertoire livré VIDE (06/12/2026) : l'écran dit comment le remplir ; aucun numéro n'est inventé.
              messageVide: 'Aucune ambulance répertoriée. Le répertoire est livré vide : ajoutez chaque ambulance par « Ajouter une ambulance », avec le numéro que l’accueil compose.',
              nomExport: 'ambulances',
              actions: [
                // « Importer » (Direction, 08/12/2026) : la fenêtre d'import du jeu « ambulances » (moteur et modèle du module Importations) ; absent sans le droit d'importer.
                ...actionsImporter(context, 'ambulances'),
                if (c.droit.editer)
                  BoutonSigh(libelle: 'Ajouter une ambulance', icone: LucideIcons.plus, taille: TailleBouton.sm, onPressed: () => _saisir(context, c, col)),
              ],
              colonnes: [
                const ColonneTableau(cle: 'libelle', libelle: 'Désignation'),
                ColonneTableau(cle: 'type', libelle: 'Type', texte: (r) => admTypeAmbulance(r['type']).libelle, rendu: (_, r) => admBadge(admTypeAmbulance(r['type']).libelle, admTypeAmbulance(r['type']).ton)),
                ColonneTableau(
                    cle: 'telephone',
                    libelle: 'Téléphone',
                    texte: (r) => matVrai(r['telephone']) ? '${r['telephone']}${r['fictif'] == true ? ' ($admMentionNumeroFictif)' : ''}' : 'à renseigner',
                    rendu: (_, r) => !matVrai(r['telephone'])
                        ? const Text('à renseigner', style: TextStyle(color: JetonsShell.warning700, fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic))
                        : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                            Text('${r['telephone']}', style: const TextStyle(fontFamily: matPoliceMono, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: JetonsShell.slate800)),
                            if (r['fictif'] == true)
                              const Text(admMentionNumeroFictif, style: TextStyle(color: JetonsShell.warning700, fontSize: 11, height: 14 / 11, fontStyle: FontStyle.italic)),
                          ])),
                ColonneTableau(cle: 'contact', libelle: 'Demander', texte: (r) => matVrai(r['contact']) ? '${r['contact']}' : '—'),
                ColonneTableau(cle: 'base', libelle: 'Base', texte: (r) => matVrai(r['base']) ? '${r['base']}' : '—'),
                ColonneTableau(cle: 'disponibilite', libelle: 'Disponibilité', texte: (r) => admDisponibilite(r['disponibilite']).libelle, rendu: (_, r) => admBadge(admDisponibilite(r['disponibilite']).libelle, admDisponibilite(r['disponibilite']).ton)),
                ColonneTableau(
                    cle: 'verifieLe',
                    libelle: 'Vérifié le',
                    texte: (r) {
                      final j = admJoursDepuis(r['verifieLe'], now);
                      return j == null ? 'jamais' : '${admDateFR(r['verifieLe'])} ($j j)';
                    },
                    rendu: (_, r) {
                      final j = admJoursDepuis(r['verifieLe'], now);
                      if (j == null) return const Text('jamais', style: TextStyle(color: JetonsShell.warning700, fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic));
                      return Text('${admDateFR(r['verifieLe'])} ($j j)',
                          style: TextStyle(color: j > joursVerif ? JetonsShell.warning700 : JetonsShell.slate700, fontSize: 14, height: 20 / 14, fontWeight: j > joursVerif ? FontWeight.w500 : FontWeight.w400));
                    }),
              ],
              archivage: ArchivageLot(collection: col, droit: c.droit.annuler),
              actionsLigne: (ctx, f) => admActionsLigne(ctx, c, col, f,
                  modifier: (x) => _saisir(ctx, c, col, existante: x),
                  avant: [
                    if (c.droit.editer) ...[
                      BoutonIcone(icone: LucideIcons.circleCheck, libelle: 'Confirmer que ce numéro est à jour', onPressed: () => _verifier(ctx, c, col, f)),
                      BoutonIcone(icone: LucideIcons.repeat, libelle: 'Changer la disponibilité', onPressed: () => _basculer(ctx, col, f)),
                    ],
                    BoutonIcone(icone: LucideIcons.eye, libelle: 'Consulter', onPressed: () => _detail(ctx, f)),
                  ]),
            ),
          ]);
        });
  }
}
