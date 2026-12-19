import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../import/fichier_import.dart' show lireFichierImport;
import '../../import/selecteurs_import.dart' show SelecteursImport;
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../import/droits_import.dart' show DroitsImport;
import '../../kit/kit.dart';
import '../../kit/validation_poste.dart';
import '../../shell/contexte_ecran.dart';
import '../m5/res_commun.dart' show ClassementLabo;
import 'cs_commun.dart';
import 'cs_modale.dart';

/// `m2-pathologies` — « Pathologies & morbidité » : le référentiel des pathologies de la clinique et le tableau de morbidité issu des consultations.
/// La PATHOLOGIE est un code que la clinique compte ; le DIAGNOSTIC est la phrase que le médecin rédige. Les deux coexistent sur la consultation.
/// Une pathologie notifiable est signalée : le logiciel la repère, il ne la déclare pas.
class EcranPathologies extends StatelessWidget with EcranMaquette {
  const EcranPathologies({super.key});

  @override
  String get titre => 'Pathologies & morbidité';

  @override
  String get description =>
      'Référentiel des pathologies de la clinique et tableau de morbidité issu des consultations.';

  @override
  String get regle =>
      'La pathologie est un code que la clinique compte ; le diagnostic est la phrase que le médecin rédige. Les deux coexistent sur la consultation — n’avoir que le second rendrait toute statistique impossible. La liste est administrable : c’est le tableau de morbidité qui doit la faire évoluer, pas une mise à jour du logiciel. Un libellé enregistré par le Directeur Médical ou un médecin est arrêté du même geste ; saisi par un autre profil, il attend leur relecture.';

  /// Les imports des nomenclatures normées (Configuration v2, 07/12/2026) : la CIM-10 ici, les tranches d'âge du ministère à l'onglet « Par âge et sexe », par le moteur
  /// commun (modèle, vérification, lot annulable). Absents sans le droit d'importer (droits de cet écran, dérivés par `DonneesNavigation.ecransAjoutes`).
  @override
  List<Widget> actionsEntete(BuildContext context) => [...actionsImporter(context, 'pathologies-cim10')];

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
        listenable: Listenable.merge([
          c.magasin.collection('pathologies'),
          c.magasin.collection('consultations'),
          c.magasin.collection('parametres'),
          c.magasin.collection(valCollectionValidations),
        ]),
        builder: (ctx, _) => _Corps(c: c, ecran: ctx));
  }
}

class _Corps extends StatelessWidget {
  const _Corps({required this.c, required this.ecran});
  final ContexteEcran c;
  final BuildContext ecran;

  CollectionMagasin get _col => c.magasin.collection('pathologies');

  List<ChampDef> _champs() => [
        const ChampDef(
            nom: 'code',
            libelle: 'Code',
            requis: true,
            aide: 'Court, stable — il sert au comptage.'),
        const ChampDef(
            nom: 'libelle',
            libelle: 'Intitulé de la pathologie',
            requis: true,
            col: ColChamp.plein),
        ChampDef(
            nom: 'chapitre',
            libelle: 'Chapitre',
            type: TypeChamp.select,
            requis: true,
            options: [
              for (final x in csChapitresPathologie)
                OptionChamp('${x['id']}', '${x['label']}')
            ]),
        const ChampDef(
            nom: 'notifiable',
            libelle: 'Déclaration obligatoire',
            type: TypeChamp.case_,
            aide:
                'Pathologie à déclarer aux autorités sanitaires. Le logiciel la signale ; il ne la transmet pas.'),
      ];

  void _ouvrir(Fiche? r) => modaleFormulaire(ecran,
      titre: r == null ? 'Nouvelle pathologie' : 'Modifier la pathologie',
      champs: _champs(),
      libelleOk: r == null ? 'Créer' : 'Enregistrer',
      initial: r == null
          ? {'chapitre': 'autres', 'notifiable': false}
          : {...r, 'notifiable': vrai(r['notifiable'])},
      // Lot L1 : le choix « Valider » (profil de la famille, élément en attente seulement ; ABSENT sinon).
      piedSup: r == null
          ? null
          : (m) => ValidationPoste(c).boutonModale(ecran, const ValidationCrud('pathologies'), r, () => Navigator.of(m).pop()),
      valider: (v) {
        // Lot L1 : le Directeur Médical ou un médecin qui enregistre VALIDE du même geste ; hors famille l'élément repasse (ou naît) « à valider ».
        final res = ValidationPoste(c).ecrire(const ValidationCrud('pathologies'), _col,
            avant: r,
            valeurs: r != null
                ? {...v, 'notifiable': v['notifiable'] == true}
                : {
                    'statut': 'actif',
                    ...v,
                    'notifiable': v['notifiable'] == true,
                    'aValider': true,
                    'source': 'Ajoutée dans l’application le ${dateFR(c.aujourdhui)} — à arrêter par le Directeur Médical',
                  },
            prefixeId: 'PATH');
        if (!res.ok) return res.refus!.motif;
        ToastsSigh.afficher(ecran, r != null ? 'Pathologie modifiée.' : 'Pathologie créée.',
            type: TypeToast.succes, annuler: res.annuler);
        return null;
      });

  /// IMPORTER LE RÉFÉRENTIEL (CIM-10 ou nomenclature de la clinique, Direction, 06/12/2026) : un fichier CSV ou Excel dont la première ligne nomme « code » et
  /// « libellé » (« chapitre », « déclaration obligatoire » facultatifs). Le logiciel ne fabrique AUCUNE nomenclature : il lit ce que la clinique fournit. Chaque ligne
  /// s'écrit comme une saisie à l'écran (arrêtée par le Directeur Médical ou un médecin, « à valider » sinon) ; les lignes refusées sont NOMMÉES.
  Future<void> _importer() async {
    final f = await SelecteursImport.choisir();
    if (f == null || !ecran.mounted) return;
    final lu = lireFichierImport(f);
    if (lu.lignes == null) {
      ToastsSigh.afficher(ecran, 'Fichier illisible.', type: TypeToast.erreur, detail: lu.motif);
      return;
    }
    final r = csLireReferentielPathologies(lu.lignes!, existants: _col.toutes);
    var ecrites = 0;
    final refus = [for (final x in r.refus) 'ligne ${x.$1} : ${x.$2}'];
    for (final v in r.fiches) {
      final res = ValidationPoste(c).ecrire(const ValidationCrud('pathologies'), _col,
          avant: null,
          valeurs: {
            'statut': 'actif',
            ...v,
            'aValider': true,
            'source': 'Importée du fichier « ${f.nom} » le ${dateFR(c.aujourdhui)} — à arrêter par le Directeur Médical',
          },
          prefixeId: 'PATH');
      if (res.ok) {
        ecrites++;
      } else {
        refus.add('${v['code']} : ${res.refus!.motif}');
      }
    }
    if (!ecran.mounted) return;
    ToastsSigh.afficher(ecran, '$ecrites pathologie(s) importée(s)${refus.isEmpty ? '' : ', ${refus.length} ligne(s) refusée(s)'}.',
        type: refus.isEmpty ? TypeToast.succes : TypeToast.erreur, detail: refus.take(8).join('\n'), duree: const Duration(seconds: 12));
  }

  void _archiver(Fiche r) async {
    final ok = await confirmerSigh(ecran,
        titre: 'Archiver cet enregistrement ?',
        message:
            'Archivage logique : les données restent consultables dans l’onglet « Archivés » et l’opération est annulable.',
        libelleOk: 'Archiver',
        dangereux: true);
    if (!ok || !ecran.mounted) return;
    ToastsSigh.afficher(ecran, 'Enregistrement archivé.',
        type: TypeToast.succes, annuler: _col.archiver(r['id']));
  }

  void _imprimer(List<Fiche> rows) {
    final total = rows.fold<int>(0, (n, x) => n + (x['cas'] as int));
    final notif = rows.where((x) => vrai(x['notifiable'])).fold<int>(0, (n, x) => n + (x['cas'] as int));
    afficherApercu(
        ecran,
        PieceA4(
          titre: 'Tableau de morbidité',
          sousTitre: 'Consultations enregistrées — situation au ${dateFR(c.aujourdhui)}',
          reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
          utilisateur: acteur(c).nom,
          edite: c.aujourdhui,
          cartouche: [
            ('Pathologies rencontrées', nombre(rows.length)),
            ('Cas totaux', nombre(total)),
            ('Dont à déclaration obligatoire', nombre(notif)),
            ('Établi par', acteur(c).nom),
            ('Date d’édition', dateFR(c.aujourdhui)),
          ],
          blocs: [
            BlocTableau(TableauEtat(
              colonnes: [
                ColonneEtat(libelle: 'Code', valeur: (x) => x['code']),
                ColonneEtat(libelle: 'Pathologie', valeur: (x) => x['libelle']),
                ColonneEtat(libelle: 'Chapitre', valeur: (x) => x['chapitreLabel']),
                ColonneEtat(
                    libelle: 'Déclaration',
                    valeur: (x) => vrai(x['notifiable']) ? 'Obligatoire' : ''),
                ColonneEtat(
                    libelle: 'Cas',
                    droite: true,
                    valeur: (x) => nombre(x['cas']),
                    somme: (x) => (x['cas'] as int)),
                ColonneEtat(
                    libelle: 'Part',
                    droite: true,
                    valeur: (x) {
                      if (total == 0) return '';
                      final p = arrondiJs((x['cas'] as int) / total * 1000) / 10;
                      return '${p == p.truncateToDouble() ? p.toInt() : p} %';
                    }),
              ],
              lignes: rows,
              mentions: const {'Part': '100 %'},
            )),
            const BlocTexte(
                'Le comptage porte sur les pathologies codées à la consultation. Les consultations antérieures à la mise en place du référentiel ne portent qu’un diagnostic rédigé et ne peuvent pas être comptées rétrospectivement. Les pathologies à déclaration obligatoire sont signalées ; leur déclaration aux autorités sanitaires relève de la clinique.',
                italique: true),
          ],
          signatures: const [
            Signature('Le Directeur Médical', qualite: PaiQualite.directeurMedical),
            Signature('La Direction', qualite: PaiQualite.daf),
          ],
        ));
  }

  @override
  Widget build(BuildContext context) {
    final rows = _col.actives;
    final cas = csComptagePathologies(c.magasin.collection('consultations').actives);
    final totalCas = cas.values.fold<int>(0, (a, b) => a + b);
    final notifiables = rows.where((x) => vrai(x['notifiable'])).toList();
    final casNotifiables =
        notifiables.fold<int>(0, (n, x) => n + (cas['${x['code']}'] ?? 0));
    final lignesMorb = csMorbidite(rows, cas);
    final lignesRef = [for (final x in rows) csLignePathologie(x, cas)];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      KpiGrilleSigh(kpis: [
        KpiSigh(
            libelle: 'Pathologies au référentiel',
            valeur: nombre(rows.length),
            icone: LucideIcons.list,
            ton: TonSigh.navy),
        KpiSigh(
            libelle: 'Chapitres couverts',
            valeur: nombre(csChapitresPathologie.length),
            icone: LucideIcons.layers,
            ton: TonSigh.info),
        KpiSigh(
            libelle: 'Cas enregistrés',
            valeur: nombre(totalCas),
            icone: LucideIcons.activity,
            ton: TonSigh.succes,
            indice: 'sur ${nombre(c.magasin.collection('consultations').actives.length)} consultations'),
        KpiSigh(
            libelle: 'Cas à déclaration obligatoire',
            valeur: nombre(casNotifiables),
            icone: LucideIcons.siren,
            ton: casNotifiables > 0 ? TonSigh.danger : TonSigh.neutre,
            indice: '${nombre(notifiables.length)} pathologies notifiables'),
      ]),
      const SizedBox(height: 16),
      const NoteSigh(
          'Une pathologie notifiable relève de la déclaration obligatoire aux autorités sanitaires. Le signaler permet de repérer les cas à déclarer sans relire tout le registre — la clinique reste responsable de la déclaration elle-même, que le logiciel ne transmet pas.',
          ton: TonSigh.attention,
          icone: LucideIcons.siren),
      // L'import du référentiel (CIM-10 ou nomenclature de la clinique) : visible même quand le référentiel est VIDE (c'est alors le premier geste).
      if (c.droit.editer) ...[
        const SizedBox(height: 16),
        Align(
            alignment: Alignment.centerLeft,
            child: BoutonSigh(
                key: const Key('cs:importer-pathologies'),
                libelle: 'Importer un référentiel des pathologies (CIM-10, CSV ou Excel)',
                icone: LucideIcons.upload,
                variante: VarianteBouton.secondaire,
                onPressed: _importer)),
        if (rows.isEmpty) ...[
          const SizedBox(height: 8),
          const NoteSigh('Référentiel vide : aucune nomenclature n’est livrée par le logiciel. L’importer depuis le fichier fourni par la clinique (première ligne : « code », « libellé », puis « chapitre » et « déclaration obligatoire » facultatifs). En attendant, le code et le libellé se saisissent à la fiche de consultation.',
              key: Key('cs:referentiel-vide'), icone: LucideIcons.info),
        ],
      ],
      const SizedBox(height: 16),
      OngletsSigh(onglets: [
        OngletDef(
            id: 'morbidite',
            libelle: 'Tableau de morbidité',
            compte: cas.length,
            construire: (_) => _morbidite(lignesMorb)),
        OngletDef(
            id: 'ventilation',
            libelle: 'Par âge et sexe — rapport mensuel',
            construire: (_) => _VentilationMorbidite(c: c)),
        OngletDef(
            id: 'referentiel',
            libelle: 'Référentiel',
            compte: rows.length,
            construire: (_) => _referentiel(lignesRef)),
      ]),
    ]);
  }

  Widget _morbidite(List<Fiche> rows) {
    if (rows.isEmpty) {
      return const CarteSigh(
          titre: 'Tableau de morbidité',
          child: VideSigh('Aucun cas rattaché à une pathologie.',
              indice:
                  'Les consultations enregistrées avant la mise en place du référentiel ne portent qu’un diagnostic rédigé : elles ne peuvent pas être comptées rétrospectivement.',
              icone: LucideIcons.activity));
    }
    final parChapitre = <String, int>{};
    for (final x in rows) {
      parChapitre['${x['chapitreLabel']}'] =
          (parChapitre['${x['chapitreLabel']}'] ?? 0) + (x['cas'] as int);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LayoutBuilder(builder: (_, w) {
        final gauche = CarteSigh(
            titre: 'Les pathologies les plus fréquentes',
            child: ClassementLabo([
              for (final x in rows.take(12)) ('${x['libelle']}', x['cas'] as int)
            ], unite: 'cas'));
        final droite = CarteSigh(
            titre: 'Répartition par chapitre',
            child: GraphiqueAnneau(
                etiquettes: parChapitre.keys.toList(),
                valeurs: parChapitre.values.map((e) => e.toDouble()).toList(),
                hauteur: 300));
        return w.maxWidth >= 1024
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: gauche),
                const SizedBox(width: 16),
                Expanded(child: droite),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [gauche, const SizedBox(height: 16), droite]);
      }),
      const SizedBox(height: 16),
      TableauSigh(
        titre: 'Tableau de morbidité',
        lignes: rows,
        taillePage: 20,
        triInitial: 'cas',
        sensInitial: 'desc',
        nomExport: 'morbidite',
        colonnes: [
          ColonneTableau(
              cle: 'code',
              libelle: 'Code',
              sansCoupure: true,
              rendu: (_, x) => Text('${x['code']}', style: styleMonoCs)),
          ColonneTableau(
              cle: 'libelle',
              libelle: 'Pathologie',
              rendu: (_, x) => Text('${x['libelle']}',
                  style: const TextStyle(
                      color: JetonsShell.slate800,
                      fontSize: 14,
                      height: 20 / 14,
                      fontWeight: FontWeight.w500))),
          const ColonneTableau(cle: 'chapitreLabel', libelle: 'Chapitre'),
          _colDeclaration(),
          ColonneTableau(
              cle: 'cas',
              libelle: 'Cas',
              droite: true,
              texte: (x) => nombre(x['cas']),
              rendu: (_, x) => Text(nombre(x['cas']),
                  style: const TextStyle(
                      color: JetonsShell.slate900, fontSize: 14, fontWeight: FontWeight.w600))),
        ],
        actions: [
          BoutonSigh(
              libelle: 'Imprimer le tableau',
              icone: LucideIcons.printer,
              taille: TailleBouton.sm,
              variante: VarianteBouton.secondaire,
              onPressed: () => _imprimer(rows)),
        ],
      ),
    ]);
  }

  ColonneTableau _colDeclaration() => ColonneTableau(
      cle: 'notifiable',
      libelle: 'Déclaration',
      texte: (x) => vrai(x['notifiable']) ? 'obligatoire' : '',
      valeur: (x) => vrai(x['notifiable']) ? 'obligatoire' : '',
      rendu: (_, x) => vrai(x['notifiable'])
          ? const BadgeSigh('Obligatoire', ton: TonSigh.danger)
          : const Text('—', style: TextStyle(color: JetonsShell.slate300, fontSize: 12)));

  Widget _referentiel(List<Fiche> rows) => TableauSigh(
        titre: 'Référentiel des pathologies',
        lignes: rows,
        taillePage: 25,
        triInitial: 'chapitreLabel',
        nomExport: 'pathologies',
        filtres: [
          FiltreTableau(nom: 'chapitre', libelle: 'Chapitre', options: [
            for (final x in csChapitresPathologie)
              OptionChamp('${x['id']}', '${x['label']}')
          ]),
          FiltreTableau(
              nom: 'notifiable',
              libelle: 'Déclaration obligatoire',
              options: const [
                OptionChamp('oui', 'Notifiable'),
                OptionChamp('non', 'Non notifiable')
              ],
              correspond: (r, v) => v == 'oui' ? vrai(r['notifiable']) : !vrai(r['notifiable'])),
        ],
        colonnes: [
          ColonneTableau(
              cle: 'code',
              libelle: 'Code',
              sansCoupure: true,
              rendu: (_, x) => Text('${x['code']}', style: styleMonoCs)),
          const ColonneTableau(cle: 'libelle', libelle: 'Pathologie'),
          ColonneTableau(
              cle: 'chapitreLabel',
              libelle: 'Chapitre',
              rendu: (_, x) => BadgeSigh('${x['chapitreLabel']}', ton: TonSigh.navy)),
          _colDeclaration(),
          const ColonneTableau(cle: 'cas', libelle: 'Cas enregistrés', droite: true),
          ColonneTableau(
              cle: 'aValider',
              libelle: 'Provenance',
              droite: true,
              texte: (x) => vrai(x['aValider']) || vrai(x['valideLe'])
                  ? ValidationPoste(c).texteBadge('pathologies', x['id'])
                  : 'arrêtée',
              rendu: (_, x) => vrai(x['aValider']) || vrai(x['valideLe'])
                  ? (ValidationPoste(c).badge('pathologies', x['id']) ?? const BadgeSigh('À valider', ton: TonSigh.attention))
                  : const BadgeSigh('Arrêtée', ton: TonSigh.succes)),
        ],
        actions: [
          if (c.droit.editer)
            BoutonSigh(
                libelle: 'Nouvelle pathologie',
                icone: LucideIcons.plus,
                taille: TailleBouton.sm,
                onPressed: () => _ouvrir(null)),
        ],
        archivage: ArchivageLot(collection: _col, droit: c.droit.annuler, entite: 'pathologie'),
        actionsLigne: (context, r) => [
          ...ValidationPoste(c).boutons(context, 'pathologies', r['id']),
          if (c.droit.editer)
            BoutonIcone(
                icone: LucideIcons.pencil, libelle: 'Modifier', onPressed: () => _ouvrir(r)),
          if (c.droit.annuler)
            BoutonIcone(
                icone: LucideIcons.archive, libelle: 'Archiver', onPressed: () => _archiver(r)),
        ],
      );
}


/// LA MORBIDITÉ VENTILÉE PAR TRANCHE D'ÂGE ET SEXE, MOIS PAR MOIS (Direction, 06/12/2026). Les tranches sont celles du réglage daté `consultation.tranchesAgeMorbidite`
/// (valeur demandée, « à valider ») ; l'âge est celui du patient à la date de la consultation. Une pathologie saisie hors référentiel est comptée et le DIT.
class _VentilationMorbidite extends StatefulWidget {
  const _VentilationMorbidite({required this.c});
  final ContexteEcran c;

  @override
  State<_VentilationMorbidite> createState() => _VentilationMorbiditeState();
}

class _VentilationMorbiditeState extends State<_VentilationMorbidite> {
  late String _mois = '${widget.c.aujourdhui.year}-${widget.c.aujourdhui.month.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final m = c.magasin;
    final debuts = csTranchesAgeMorbidite(reglageTexteA(m.collection(parCollectionParametres).toutes, cleTranchesAgeMorbidite, iso(c.aujourdhui)));
    final tranches = csLibellesTranches(debuts);
    final lignes = csMorbiditeVentilee(
        consultations: m.collection('consultations').actives,
        referentiel: m.collection('pathologies').actives,
        patientsParCode: {for (final p in m.collection('patients').toutes) '${p['code']}': p},
        debuts: debuts,
        mois: _mois);
    final moisDispo = <String>{
      _mois,
      for (final x in m.collection('consultations').actives)
        if ('${x['date'] ?? ''}'.length >= 7) '${x['date']}'.substring(0, 7)
    }.toList()
      ..sort((a, b) => b.compareTo(a));
    final colonnes = <ColonneEtat>[
      ColonneEtat(libelle: 'Code', valeur: (x) => '${x['code']}'),
      ColonneEtat(libelle: 'Pathologie', valeur: (x) => '${x['libelle']}'),
      for (var i = 0; i < tranches.length; i++) ColonneEtat(libelle: '${tranches[i]} M/F', valeur: (x) => '${(x['h'] as List)[i]}/${(x['f'] as List)[i]}'),
      ColonneEtat(libelle: 'Âge inconnu', valeur: (x) => '${(x['h'] as List).last + (x['f'] as List).last + (x['a'] as List).fold<int>(0, (s, n) => s + (n as int))}'),
      ColonneEtat(libelle: 'Total', droite: true, valeur: (x) => '${x['total']}'),
    ];
    final rows = [
      for (final l in lignes)
        {
          'code': l.code,
          'libelle': '${l.libelle}${l.horsReferentiel ? ' (hors référentiel)' : ''}${l.notifiable ? ' — DÉCLARATION OBLIGATOIRE' : ''}',
          'h': l.hommes,
          'f': l.femmes,
          'a': l.autres,
          'total': l.total,
        }
    ];
    return CarteSigh(
        titre: 'Morbidité du mois par tranche d’âge et sexe',
        actions: [
          // Le sélecteur du kit (jamais un menu natif) : le mois du rapport.
          SizedBox(
              width: 160,
              child: SelecteurSigh(
                  key: const Key('cs:morbidite-mois'),
                  libelle: 'Mois du rapport',
                  valeur: _mois,
                  options: [for (final x in moisDispo) OptionChamp(x)],
                  surChange: (v) => setState(() => _mois = v))),
          // Les tranches du ministère s'IMPORTENT de son canevas (Configuration v2, 07/12/2026) : une nouvelle version datée du réglage, jamais une tranche inventée.
          if (DroitsImport(c).peutImporter(jeuTranchesAge))
            BoutonSigh(
                key: const Key('cs:importer-tranches'),
                libelle: 'Importer les tranches du ministère',
                icone: LucideIcons.fileUp,
                taille: TailleBouton.sm,
                variante: VarianteBouton.secondaire,
                onPressed: () => ouvrirImport(context, jeuTranchesAge)),
          BoutonSigh(
              key: const Key('cs:rapport-mensuel'),
              libelle: 'Rapport mensuel',
              icone: LucideIcons.printer,
              taille: TailleBouton.sm,
              variante: VarianteBouton.secondaire,
              onPressed: () => afficherApercu(
                  context,
                  PieceA4(
                    titre: 'Rapport mensuel de morbidité',
                    sousTitre: 'Consultations du mois $_mois — tranches d’âge et sexe',
                    reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
                    utilisateur: acteur(c).nom,
                    edite: c.aujourdhui,
                    cartouche: [
                      ('Mois', _mois),
                      ('Cas', nombre(lignes.fold<int>(0, (n, l) => n + l.total))),
                      ('Dont à déclaration obligatoire', nombre(lignes.where((l) => l.notifiable).fold<int>(0, (n, l) => n + l.total))),
                      ('Tranches', tranches.join(', ')),
                    ],
                    blocs: [
                      BlocTableau(TableauEtat(colonnes: colonnes, lignes: rows)),
                      const BlocTexte('Tranches d’âge du réglage « consultation.tranchesAgeMorbidite » (à valider). Une pathologie « hors référentiel » a été saisie à la consultation avant l’import du référentiel.',
                          italique: true),
                    ],
                    signatures: const [Signature('Le Directeur Médical', qualite: PaiQualite.directeurMedical)],
                  ))),
        ],
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          NoteSigh('Tranches : ${tranches.join(' · ')} — réglage daté, valeur demandée par la Direction, à valider.', ton: TonSigh.attention, icone: LucideIcons.info),
          const SizedBox(height: 12),
          rows.isEmpty
              ? const VideSigh('Aucune consultation codée ce mois-ci.', icone: LucideIcons.activity)
              : MiniTableauSigh(colonnes: [
                  ColonneMini('Code', (x) => '${x['code']}'),
                  ColonneMini('Pathologie', (x) => '${x['libelle']}'),
                  for (var i = 0; i < tranches.length; i++) ColonneMini(tranches[i], (x) => 'H ${(x['h'] as List)[i]} · F ${(x['f'] as List)[i]}'),
                  ColonneMini('Total', (x) => '${x['total']}', droite: true),
                ], lignes: rows),
        ]));
  }
}
