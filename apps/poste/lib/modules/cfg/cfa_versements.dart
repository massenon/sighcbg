import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'cfa_commun.dart';

/// LES TYPES ET LES MODALITÉS DE VERSEMENT (Direction de Baguidi, 20/11/2026, §13) — les paramètres du règlement en plusieurs versements, administrables : créer, modifier, archiver
/// (annulable, RG-14) et restaurer. Aucun type n'est écrit dans une règle : le caissier ne choisit que ce que la clinique a réglé ici. Le geste est RÉSERVÉ (`versement_regler`) : sans lui,
/// les commandes sont ABSENTES et l'écran se lit seulement.
///
/// LA CONFIRMATION (Direction, 21/11/2026) : un type ou une modalité du jeu est une valeur d'ATTENTE (« à confirmer »). La commande « Valider » (même geste réservé) la CONFIRME : motif obligatoire,
/// compte de trésorerie choisi dans la liste du plan comptable (types), auteur, rôle et date tracés, ligne de journal (RG-12), rien d'écrasé (l'historique des confirmations garde le compte
/// d'avant). Corriger une fiche ne la confirme pas : le statut ne change que par ce geste.
bool cfaPeutRegler(ContexteEcran c) => gestesEcran(c).peut(c.role, gesteVersementRegler);

const _noteAConfirmer =
    'Valeurs d’ATTENTE, « à confirmer par la Direction » : aucun document ne fixe les types de versement de Baguidi, leurs comptes de trésorerie réels ni la liste officielle des opérateurs Mobile Money. La commande « Valider » confirme une valeur (motif, auteur et date tracés) ; tant qu’elle n’est pas faite, le statut reste « À confirmer » au guichet et sur l’arrêté de caisse.';

/// La note qui ouvre chaque onglet et l'écran des opérateurs.
const cfaNoteVersementsAConfirmer = _noteAConfirmer;

/// Les comptes de TRÉSORERIE (classe 5) du plan comptable, pour le choix du compte d'un type. Le compte déjà porté reste proposé même s'il n'est plus au plan.
List<OptionChamp> _comptesTresorerie(Magasin m, [Object? actuel]) {
  final l = <OptionChamp>[for (final x in comptesTresorerieDuPlan(m.collection('comptes').actives)) OptionChamp(x.num, '${x.num} — ${x.libelle}')];
  final a = '${actuel ?? ''}';
  if (a.isNotEmpty && !l.any((o) => o.valeur == a)) l.insert(0, OptionChamp(a, a));
  return l;
}

/// Le bouton qui sème les valeurs d'attente quand la collection est vide (poste neuf) : sans lui, la liste d'un poste neuf ne montrerait rien alors que le caissier se sert des valeurs d'attente.
Widget cfaInitialiserVersements(ContexteEcran c, String collection, List<Map<String, Object?>> semence) => _initialiser(c, collection, semence);

Widget _initialiser(ContexteEcran c, String collection, List<Map<String, Object?>> semence) {
  final col = c.magasin.collection(collection);
  return ListenableBuilder(
      listenable: col,
      builder: (ctx, _) => col.toutes.isNotEmpty || !cfaPeutRegler(c)
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(children: [
                const Expanded(child: NoteSigh('Aucune fiche enregistrée : les valeurs d’attente servent au guichet sans être modifiables. Les enregistrer pour les régler.', ton: TonSigh.attention)),
                const SizedBox(width: 12),
                BoutonSigh(
                    libelle: 'Enregistrer les valeurs d’attente',
                    icone: LucideIcons.listPlus,
                    onPressed: () {
                      for (final f in semence) {
                        col.inserer(f);
                      }
                    }),
              ])));
}

/// Le badge du STATUT d'une fiche : « À confirmer » (valeur d'attente) ou « Confirmé ».
Widget cfaBadgeStatut(Map<String, Object?> n) => BadgeSigh(libelleStatutConfirmation(n),
    ton: n['aConfirmer'] == true ? TonSigh.attention : TonSigh.succes, icone: n['aConfirmer'] == true ? LucideIcons.triangleAlert : LucideIcons.circleCheck);

String _jourHeure(Object? iso) {
  final s = '${iso ?? ''}';
  return s.length >= 16 ? '${s.substring(8, 10)}/${s.substring(5, 7)}/${s.substring(0, 4)} ${s.substring(11, 16)}' : (s.isEmpty ? '—' : s);
}

/// Le détail d'une fiche : son statut, et l'HISTORIQUE des confirmations (auteur, rôle, date, motif, compte avant et après).
Widget cfaDetailConfirmation(Map<String, Object?> f, {required bool estType}) {
  final hist = ((f['confirmations'] as List?) ?? const []).whereType<Map>().toList();
  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    cfaSection('Statut', Row(children: [cfaBadgeStatut(f)])),
    const SizedBox(height: 12),
    if (f['aConfirmer'] == true)
      Text('${f['source'] ?? 'Valeur d’attente.'}', style: const TextStyle(fontSize: 14, color: JetonsShell.slate700))
    else
      Text('Confirmé par ${f['confirmePar'] ?? '—'} (${f['confirmeRole'] ?? '—'}) le ${_jourHeure(f['confirmeLe'])}. Motif : ${f['confirmeMotif'] ?? '—'}', style: const TextStyle(fontSize: 14, color: JetonsShell.slate700)),
    if (hist.isNotEmpty) ...[
      const SizedBox(height: 12),
      cfaSection('Historique des confirmations', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final h in hist)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                  '${_jourHeure(h['le'])} — ${h['par']} (${h['role']}) — ${h['motif']}${estType ? ' — compte ${h['compteAvant']} → ${h['compteApres']}' : ''}',
                  style: const TextStyle(fontSize: 13, color: JetonsShell.slate600))),
      ])),
    ],
  ]);
}

/// LA COMMANDE « VALIDER » d'un type ou d'une modalité : modale (compte de trésorerie choisi dans la liste pour un type, motif obligatoire), puis le domaine décide
/// ([confirmerParametreVersement], refus nommés). Réservée au geste `versement_regler` ; le bouton n'existe que pour qui le détient ET tant que la fiche est « à confirmer ».
Future<void> cfaConfirmerVersement(BuildContext context, ContexteEcran c, Fiche f, {required bool estType}) async {
  final col = c.magasin.collection(estType ? colTypesVersement : colModalitesVersement);
  final plan = c.magasin.collection('comptes').actives;
  final ctl = ControleurFormulaire([
    if (estType)
      ChampDef(
          nom: 'compteTresorerie',
          libelle: 'Compte de trésorerie (débité par un versement de ce type)',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.plein,
          options: _comptesTresorerie(c.magasin, f['compteTresorerie']),
          aide: 'Choisi parmi les comptes de trésorerie du plan comptable. Le compte d’attente actuel est ${f['compteTresorerie'] ?? '—'} : le choix retenu le remplace, l’ancien reste lu dans l’historique.'),
    const ChampDef(
        nom: 'motif',
        libelle: 'Motif de la confirmation',
        type: TypeChamp.textarea,
        lignes: 3,
        col: ColChamp.plein,
        requis: true,
        aide: 'Sur quoi repose la confirmation : décision de la Direction, relevé de la banque, contrat de l’opérateur.'),
  ], {if (estType) 'compteTresorerie': '${f['compteTresorerie'] ?? ''}'});
  final nom = '${f['libelle'] ?? f['code'] ?? f['id']}';
  final saisie = await afficherModale<Map<String, Object?>>(context,
      titre: estType ? 'Valider le type « $nom »' : 'Valider « $nom »',
      sousTitre: 'La valeur d’attente devient une valeur CONFIRMÉE',
      corps: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const NoteSigh(
            'La confirmation est tracée (votre compte, votre rôle, la date, le motif), journalisée et s’AJOUTE à l’historique : rien n’est écrasé. Elle est réservée au geste « Régler les types et les modalités de versement ».',
            ton: TonSigh.info,
            icone: LucideIcons.stamp),
        const SizedBox(height: 12),
        FormulaireSigh(controleur: ctl),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            Builder(
                builder: (ctx) => BoutonSigh(
                    key: const Key('versements:valider:confirmer'),
                    libelle: 'Valider',
                    icone: LucideIcons.stamp,
                    onPressed: () {
                      final v = ctl.valider();
                      if (v == null) {
                        ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                        return;
                      }
                      Navigator.of(ctx, rootNavigator: true).pop(v);
                    })),
          ]);
  if (saisie == null || !context.mounted) return;
  final avant = col.parId(f['id']);
  final res = confirmerParametreVersement(
      fiche: avant,
      estType: estType,
      motif: '${saisie['motif'] ?? ''}',
      compteTresorerie: '${saisie['compteTresorerie'] ?? ''}',
      comptes: plan,
      gestes: gestesEcran(c),
      role: c.role,
      auteur: acteur(c).nom,
      maintenant: c.magasin.horloge());
  if (res.refus != null) {
    ToastsSigh.afficher(context, 'Confirmation refusée.', type: TypeToast.erreur, detail: '${res.refus!.code} : ${res.refus!.motif} (geste : ${res.refus!.geste})', duree: const Duration(seconds: 9));
    return;
  }
  final patch = res.patch!;
  col.mettreAJour(f['id'], patch, journaliser: false);
  // RG-12 : une ligne de journal NOMMÉE, avec la valeur d'avant et la valeur confirmée.
  c.magasin.journaliser(estType ? 'Confirmation d’un type de versement' : 'Confirmation d’une modalité de versement', 'CFG', col.entite ?? col.nom, '${f['code'] ?? f['libelle'] ?? f['id']}',
      {'aConfirmer': true, if (estType) 'compteTresorerie': f['compteTresorerie']},
      {'aConfirmer': false, if (estType) 'compteTresorerie': patch['compteTresorerie'], 'motif': patch['confirmeMotif'], 'confirmePar': patch['confirmePar'], 'confirmeRole': patch['confirmeRole']});
  ToastsSigh.afficher(context, estType ? 'Type confirmé.' : 'Confirmé.', type: TypeToast.succes, detail: '$nom : statut « Confirmé » (${acteur(c).nom}).');
}

/// Le bouton « Valider » d'une ligne : ABSENT sans le geste réservé et sur une fiche déjà confirmée (jamais grisé).
List<Widget> cfaBoutonsValider(BuildContext ctx, ContexteEcran c, Fiche f, {required bool estType}) => [
      if (cfaPeutRegler(c) && f['aConfirmer'] == true)
        BoutonIcone(key: Key('versements:valider:${f['id']}'), icone: LucideIcons.stamp, libelle: 'Valider', onPressed: () => cfaConfirmerVersement(ctx, c, f, estType: estType)),
    ];

/// Les colonnes « État » (en service ou inactif) et « Statut » (à confirmer ou confirmé), communes aux types, aux modalités et aux opérateurs.
List<ColonneTableau> cfaColonnesEtatStatut({required String inactif}) => [
      ColonneTableau(
          cle: 'actif',
          libelle: 'État',
          texte: (n) => n['actif'] == false ? inactif : 'En service',
          rendu: (_, n) => BadgeSigh(n['actif'] == false ? inactif : 'En service', ton: n['actif'] == false ? TonSigh.neutre : TonSigh.navy)),
      ColonneTableau(cle: 'aConfirmer', libelle: 'Statut', texte: (n) => libelleStatutConfirmation(n), rendu: (_, n) => cfaBadgeStatut(n)),
    ];

Widget cfaOngletTypesVersement(BuildContext context) {
  final c = ContexteEcran.of(context);
  final col = c.magasin.collection(colTypesVersement);
  return ListenableBuilder(
      listenable: col,
      builder: (ctx, _) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const NoteSigh(_noteAConfirmer, ton: TonSigh.attention, icone: LucideIcons.triangleAlert),
          const SizedBox(height: 12),
          _initialiser(c, colTypesVersement, typesVersementSemence()),
          CfaTableau(
            collection: colTypesVersement,
            titre: 'Types de versement',
            entite: 'Type de versement',
            libelleNouveau: 'Nouveau type',
            titreCreation: 'Type de versement',
            prefixeId: 'TV',
            taillePage: 20,
            triInitial: 'ordre',
            nomExport: 'types-versement',
            peutEcrire: cfaPeutRegler,
            detail: (ctx2, n) => cfaDetailConfirmation(n, estType: true),
            titreDetail: (n) => '${n['libelle'] ?? n['code']}',
            sousTitreDetail: (n) => 'Type de versement — ${libelleStatutConfirmation(n)}',
            actionsLigneSup: (ctx2, n) => cfaBoutonsValider(ctx2, c, n, estType: true),
            colonnes: [
              ColonneTableau(cle: 'code', libelle: 'Code', sansCoupure: true, texte: (n) => '${n['code'] ?? ''}', rendu: (_, n) => cfaCode(n['code'])),
              ColonneTableau(cle: 'libelle', libelle: 'Type', texte: (n) => '${n['libelle'] ?? ''}', rendu: (_, n) => cfaGras('${n['libelle'] ?? ''}')),
              ColonneTableau(cle: 'compteTresorerie', libelle: 'Compte de trésorerie', sansCoupure: true, texte: (n) => '${n['compteTresorerie'] ?? ''}'),
              ColonneTableau(
                  cle: 'referenceExigee',
                  libelle: 'Référence',
                  texte: (n) => n['referenceExigee'] == true ? 'Exigée' : 'Facultative',
                  rendu: (_, n) => BadgeSigh(n['referenceExigee'] == true ? 'Exigée' : 'Facultative', ton: n['referenceExigee'] == true ? TonSigh.navy : TonSigh.neutre)),
              ...cfaColonnesEtatStatut(inactif: 'Inactif'),
            ],
            champs: (e) => [
              const ChampDef(nom: 'libelle', libelle: 'Libellé du type', requis: true, col: ColChamp.plein),
              // Le code est celui que les versements portent : il ne se change pas après création (une pièce émise ne se réécrit pas).
              if (e == null)
                ChampDef(
                    nom: 'code',
                    libelle: 'Code',
                    requis: true,
                    aide: 'Minuscules, chiffres et tiret bas (ex. « cheque »). Ne se change plus une fois le type créé.',
                    valider: (v, _) {
                      final t = '$v'.trim();
                      if (!RegExp(r'^[a-z][a-z0-9_]{1,29}$').hasMatch(t)) return 'Minuscules, chiffres et « _ », 2 à 30 caractères, commençant par une lettre.';
                      if (col.toutes.any((x) => '${x['code']}' == t)) return 'Ce code existe déjà (archivé compris).';
                      return null;
                    }),
              ChampDef(nom: 'compteTresorerie', libelle: 'Compte de trésorerie (débité par un versement)', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: _comptesTresorerie(c.magasin, e?['compteTresorerie'])),
              const ChampDef(nom: 'referenceExigee', libelle: 'La référence de transaction est exigée', type: TypeChamp.case_, col: ColChamp.plein),
              const ChampDef(nom: 'actif', libelle: 'Proposé au guichet', type: TypeChamp.case_, col: ColChamp.plein),
            ],
            valeursInitiales: () => {'actif': true, 'referenceExigee': false, 'compteTresorerie': compteCaisse},
            preparer: (f) => {...f, 'actif': f['actif'] != false},
            // Une fiche créée ici est « à confirmer » jusqu'à ce que la commande « Valider » la confirme ; la corriger NE la confirme PAS (le statut ne change que par ce geste).
            fiche: (s, e) => {
              ...s,
              'ordre': e?['ordre'] ?? (col.toutes.length + 1),
              if (e == null) 'aConfirmer': true,
              'source': e == null ? 'Saisie sur l’écran des types de versement — à confirmer (commande « Valider »).' : (e['source'] ?? 'Saisie par la Direction'),
            },
          ),
          const SizedBox(height: 16),
          cfaArchivesVersement(c, col, 'Types archivés', (f) => '${f['libelle'] ?? f['code']}'),
        ]);
      });
}

Widget cfaOngletModalitesVersement(BuildContext context) {
  final c = ContexteEcran.of(context);
  final col = c.magasin.collection(colModalitesVersement);
  final types = c.magasin.collection(colTypesVersement);
  return ListenableBuilder(
      listenable: Listenable.merge([col, types]),
      builder: (ctx, _) {
        final enService = typesVersementEnService(types.toutes);
        String libType(Object? code) => libelleDeType(types.toutes, code);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const NoteSigh(_noteAConfirmer, ton: TonSigh.attention, icone: LucideIcons.triangleAlert),
          const SizedBox(height: 12),
          _initialiser(c, colModalitesVersement, modalitesVersementSemence()),
          CfaTableau(
            collection: colModalitesVersement,
            titre: 'Modalités de versement (opérateurs Mobile Money, banques…)',
            entite: 'Modalité de versement',
            libelleNouveau: 'Nouvelle modalité',
            titreCreation: 'Modalité de versement',
            prefixeId: 'MV',
            taillePage: 20,
            triInitial: 'ordre',
            nomExport: 'modalites-versement',
            peutEcrire: cfaPeutRegler,
            detail: (ctx2, n) => cfaDetailConfirmation(n, estType: false),
            titreDetail: (n) => '${n['libelle'] ?? n['id']}',
            sousTitreDetail: (n) => 'Modalité de versement — ${libelleStatutConfirmation(n)}',
            actionsLigneSup: (ctx2, n) => cfaBoutonsValider(ctx2, c, n, estType: false),
            colonnes: [
              ColonneTableau(cle: 'libelle', libelle: 'Modalité', texte: (n) => '${n['libelle'] ?? ''}', rendu: (_, n) => cfaGras('${n['libelle'] ?? ''}')),
              ColonneTableau(cle: 'type', libelle: 'Rattachée au type', texte: (n) => libType(n['type']), rendu: (_, n) => BadgeSigh(libType(n['type']), ton: TonSigh.navy)),
              ...cfaColonnesEtatStatut(inactif: 'Inactive'),
            ],
            champs: (e) => [
              const ChampDef(nom: 'libelle', libelle: 'Modalité (ex. nom de l’opérateur)', requis: true, col: ColChamp.plein),
              ChampDef(nom: 'type', libelle: 'Type de versement', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [for (final t in enService) OptionChamp(t.code, t.libelle)]),
              const ChampDef(nom: 'actif', libelle: 'Proposée au guichet', type: TypeChamp.case_, col: ColChamp.plein),
            ],
            valeursInitiales: () => {'actif': true},
            preparer: (f) => {...f, 'actif': f['actif'] != false},
            fiche: (s, e) => {
              ...s,
              'ordre': e?['ordre'] ?? (col.toutes.length + 1),
              if (e == null) 'aConfirmer': true,
              'source': e == null ? 'Saisie sur l’écran des modalités de versement — à confirmer (commande « Valider »).' : (e['source'] ?? 'Saisie par la Direction')
            },
          ),
          const SizedBox(height: 16),
          cfaArchivesVersement(c, col, 'Modalités archivées', (f) => '${f['libelle'] ?? f['id']} — ${libType(f['type'])}'),
        ]);
      });
}

/// Les fiches ARCHIVÉES d'une collection de paramètres, avec « Restaurer » (RG-14 : l'archivage s'annule) — la commande n'existe que pour qui règle les versements.
Widget cfaArchivesVersement(ContexteEcran c, CollectionMagasin col, String titre, String Function(Fiche) libelle, {bool Function(Fiche)? garder}) {
  final archivees = [for (final f in col.archivees) if (garder == null || garder(f)) f];
  if (archivees.isEmpty) return const SizedBox.shrink();
  return CarteSigh(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(titre.toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.6, color: JetonsShell.slate500)),
    const SizedBox(height: 8),
    for (final f in archivees)
      Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            Expanded(child: Text('${libelle(f)}${f['motifArchivage'] == null ? '' : ' — ${f['motifArchivage']}'}', style: const TextStyle(fontSize: 14, color: JetonsShell.slate700))),
            if (cfaPeutRegler(c))
              BoutonIcone(icone: LucideIcons.archiveRestore, libelle: 'Restaurer', onPressed: () {
                col.restaurer(f['id']);
              }),
          ])),
  ]));
}
