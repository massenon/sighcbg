import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../documents/panneau_scan.dart';
import '../../documents/service_fichiers.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m14/commun_m14.dart' show referenceImpression;
import '../m14/crud_m14.dart';

/// La collection des documents comptables numérisés (module M12) : une fiche par pièce (type, date, numéro, tiers, montant, observations) ; le FICHIER n'y est jamais : il vit chez
/// la mère, sous son nom normalisé, par le service des scans du poste (`ServiceFichiers`, famille [docFamilleComptable]) — le même mécanisme que les courriers et le dossier patient.
const String colDocumentsComptables = 'documentsComptables';

/// La liste ÉDITABLE des types de document : la collection `elementsReference` (liste [refListeTypesDocumentsComptables]), une fiche par type ajouté, renommé ou archivé, synchronisée
/// entre postes. [grainesTypesDocumentsComptables] n'est que la GRAINE (la valeur d'attente) : la clinique l'enrichit et l'archive à l'écran, jamais dans le code.
const String refListeTypesDocumentsComptables = 'typesDocumentsComptables';

/// Graine des types (demande de la Direction du 01/12/2026, mots de la demande). Valeur d'attente seulement : la liste en vigueur est celle de la clinique.
const List<String> grainesTypesDocumentsComptables = [
  'Facture fournisseur',
  'Facture client',
  'Chèque',
  'Reçu',
  'Relevé bancaire',
  'Bon de livraison',
  'Bordereau d’assurance',
  'Autre',
];

/// La nature du tiers d'une pièce (le nom du tiers reste une saisie libre, avec les fournisseurs, compagnies d'assurance et tiers payeurs connus en suggestion).
const List<OptionChamp> naturesTiersDocumentComptable = [
  OptionChamp('fournisseur', 'Fournisseur'),
  OptionChamp('assureur', 'Assureur'),
  OptionChamp('client', 'Client'),
  OptionChamp('autre', 'Autre'),
];

String _libelleNature(Object? v) => naturesTiersDocumentComptable.where((o) => o.valeur == '$v').map((o) => o.libelle).firstOrNull ?? '—';

/// Les types EN VIGUEUR : la graine corrigée par les fiches de la clinique (archivés retirés, ajoutés à la suite).
List<String> typesDocumentsComptables(Magasin m) =>
    ElementsReference.valeurs(refListeTypesDocumentsComptables, grainesTypesDocumentsComptables, fiches: m.collection(colElementsReference).toutes);

/// `m12-documents-numerises` — « Documents comptables numérisés » (Direction, 01/12/2026) : le registre des pièces scannées de la clinique. Le comptable, le gestionnaire de stock et le
/// Responsable Assurance les ENREGISTRENT (type, date, numéro, tiers, montant facultatif, observations), JOIGNENT le fichier (PDF ou image), le CONSULTENT et IMPRIMENT la fiche.
/// « Supprimer » = archiver, avec motif (RG-14) ; chaque geste est journalisé (RG-12). Les commandes d'écriture sont ABSENTES sans le droit (jamais grisées).
/// « Aucune restriction » (Direction, 01/12/2026) : QUI ÉCRIT ARCHIVE (`DonneesNavigation.ecransQuiEcritArchive`), l'aide-comptable et le Responsable Assurance compris ; la Direction lit.
///
/// Rien n'est inventé : le stockage, l'aperçu (visionneuse d'image, extrait d'un PDF à couche texte), la lecture OCR quand un moteur est installé, les versions et le retrait annulable sont
/// ceux du panneau de scan commun ([PanneauScan]). La fiche voyage entre les postes (famille A, métadonnées seulement) ; le fichier reste chez la mère.
class EcranDocumentsComptables extends StatelessWidget with EcranMaquette {
  const EcranDocumentsComptables({super.key});

  @override
  String get titre => 'Documents comptables numérisés';

  @override
  String get description => 'Factures, chèques, reçus, relevés bancaires, bons de livraison et bordereaux d’assurance scannés : enregistrés, joints, consultés et imprimés.';

  @override
  String get regle =>
      'Le fichier numérisé est rangé chez la mère sous un nom normalisé, jamais dans la fiche ni sur le relais. Retirer une pièce l’archive avec son motif : elle reste consultable dans l’onglet « Archivés » et l’opération est annulable.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      if (c.droit.editer)
        BoutonSigh(
            key: const Key('dcn:gerer-types'),
            libelle: 'Types de document',
            icone: LucideIcons.listChecks,
            variante: VarianteBouton.secondaire,
            onPressed: () => _gererTypes(context, c)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection(colDocumentsComptables);
    final svc = ServiceFichiers.de(c.magasin);
    String suivant(Fiche r) => docNumerise(r) ? 'Oui — ${svc.libelleIndexation(r)}' : 'À scanner';
    return ListenableBuilder(
        listenable: Listenable.merge([col, c.magasin.collection(colElementsReference)]),
        builder: (context, _) {
          final types = typesDocumentsComptables(c.magasin);
          return CrudM14(
            collection: col,
            entite: 'document',
            entiteP: 'documents',
            prefixeId: 'DCN',
            moduleJournal: 'M12',
            triInitial: 'date',
            sensInitial: 'desc',
            taillePage: 15,
            valeursCreation: {'date': iso(c.aujourdhui), 'natureTiers': 'fournisseur'},
            colonnes: [
              // Le N° d'enregistrement est l'identifiant de la fiche (étiquette du poste comprise) : ce n'est pas une pièce numérotée, la référence du document est celle qu'il porte.
              ColonneTableau(cle: 'id', libelle: 'N°', sansCoupure: true, texte: (r) => '${r['id'] ?? ''}', rendu: (_, r) => Text('${r['id'] ?? ''}', style: styleMonoDcn)),
              ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (r) => _dateFr(r['date'])),
              ColonneTableau(cle: 'type', libelle: 'Type', texte: (r) => '${r['type'] ?? ''}', rendu: (_, r) => BadgeSigh('${r['type'] ?? ''}', ton: TonSigh.navy)),
              const ColonneTableau(cle: 'numeroPiece', libelle: 'Référence / numéro'),
              ColonneTableau(cle: 'tiers', libelle: 'Tiers', texte: (r) => '${r['tiers'] ?? ''} (${_libelleNature(r['natureTiers'])})'),
              ColonneTableau(
                  cle: 'montant',
                  libelle: 'Montant',
                  droite: true,
                  valeur: (r) => r['montant'] is num ? r['montant'] as num : -1,
                  texte: (r) => r['montant'] is num ? money(r['montant']) : '—'),
              ColonneTableau(
                  cle: 'scan',
                  libelle: 'Numérisé',
                  texte: suivant,
                  valeur: (r) => docNumerise(r) ? 1 : 0,
                  rendu: (_, r) => docNumerise(r) ? const BadgeSigh('Oui', ton: TonSigh.succes) : const BadgeSigh('À scanner', ton: TonSigh.attention)),
              // Rattachement à une écriture (06/12/2026) : « Lié » avec le numéro de la pièce comptable, « Orphelin » sinon.
              ColonneTableau(
                  cle: 'ecritureNumero',
                  libelle: 'Écriture',
                  texte: (r) => '${r['ecritureNumero'] ?? ''}'.isEmpty ? 'Orphelin' : 'Lié — ${r['ecritureNumero']}',
                  rendu: (_, r) => '${r['ecritureNumero'] ?? ''}'.isEmpty
                      ? const BadgeSigh('Orphelin', ton: TonSigh.attention)
                      : BadgeSigh('Lié — ${r['ecritureNumero']}', ton: TonSigh.succes)),
            ],
            filtres: [
              FiltreTableau(nom: 'type', libelle: 'Type', options: [for (final t in types) OptionChamp(t)]),
              const FiltreTableau(nom: 'natureTiers', libelle: 'Tiers', options: naturesTiersDocumentComptable),
              FiltreTableau(
                  nom: 'scan',
                  libelle: 'Numérisation',
                  options: const [OptionChamp('oui', 'Numérisé'), OptionChamp('non', 'À scanner')],
                  correspond: (r, v) => v == 'oui' ? docNumerise(r) : !docNumerise(r)),
              FiltreTableau(
                  nom: 'rattachement',
                  libelle: 'Rattachement',
                  options: const [OptionChamp('lie', 'Lié à une écriture'), OptionChamp('orphelin', 'Orphelin')],
                  correspond: (r, v) => ('${r['ecritureNumero'] ?? ''}'.isNotEmpty) == (v == 'lie')),
            ],
            kpis: (rows) {
              final avecMontant = [for (final r in rows) if (r['montant'] is num) r['montant'] as num];
              return [
                KpiSigh(libelle: 'Documents enregistrés', valeur: nombre(rows.length), icone: LucideIcons.files, ton: TonSigh.navy),
                KpiSigh(libelle: 'Numérisés', valeur: nombre(rows.where(docNumerise).length), icone: LucideIcons.fileCheck2, ton: TonSigh.succes),
                KpiSigh(libelle: 'À scanner', valeur: nombre(rows.where((r) => !docNumerise(r)).length), icone: LucideIcons.scanLine, ton: TonSigh.attention),
                // « Non renseigné » n'est pas zéro : le total ne porte que les pièces qui disent leur montant.
                KpiSigh(
                    libelle: 'Montant des pièces chiffrées',
                    valeur: avecMontant.isEmpty ? 'Non renseigné' : money(avecMontant.fold<num>(0, (a, b) => a + b)),
                    icone: LucideIcons.banknote,
                    ton: TonSigh.info),
              ];
            },
            champs: (ctx, record) => [
              ChampDef(
                  nom: 'type',
                  libelle: 'Type de document',
                  type: TypeChamp.select,
                  requis: true,
                  sansPreselection: true,
                  options: [for (final t in {...types, if (record != null && '${record['type'] ?? ''}'.isNotEmpty) '${record['type']}'}) OptionChamp(t)],
                  aide: 'La liste se règle par « Types de document » (en tête de l’écran).'),
              const ChampDef(nom: 'date', libelle: 'Date du document', type: TypeChamp.date, requis: true),
              const ChampDef(nom: 'numeroPiece', libelle: 'Référence ou numéro du document', requis: true, indicatif: 'ex. numéro de facture, de chèque, de relevé'),
              const ChampDef(nom: 'natureTiers', libelle: 'Nature du tiers', type: TypeChamp.select, requis: true, options: naturesTiersDocumentComptable),
              ChampDef(
                  nom: 'tiers',
                  libelle: 'Tiers',
                  requis: true,
                  col: ColChamp.plein,
                  suggestions: _suggestionsTiers(c.magasin),
                  aide: 'Fournisseur, compagnie d’assurance, client, ou tout autre nom (saisie libre).'),
              ChampDef(
                  nom: 'montant',
                  libelle: 'Montant (FCFA, facultatif)',
                  type: TypeChamp.nombre,
                  valider: (v, _) {
                    final t = '${v ?? ''}'.trim();
                    if (t.isEmpty) return null;
                    final n = num.tryParse(t.replaceAll(',', '.').replaceAll(RegExp(r'\s'), ''));
                    if (n == null) return 'Le montant doit être un nombre.';
                    return n < 0 ? 'Le montant ne peut pas être négatif.' : null;
                  }),
              ChampDef(
                  nom: 'ecritureNumero',
                  libelle: 'N° de la pièce comptable associée (facultatif)',
                  suggestions: {for (final e in c.magasin.collection('ecritures').actives) '${e['numero'] ?? ''}'}.where((n) => n.isNotEmpty).toList(),
                  valider: (v, _) {
                    final t = '${v ?? ''}'.trim();
                    if (t.isEmpty) return null;
                    return c.magasin.collection('ecritures').actives.any((e) => '${e['numero']}' == t) ? null : 'ECRITURE_INTROUVABLE : aucune pièce comptable active ne porte ce numéro.';
                  }),
              const ChampDef(nom: 'observations', libelle: 'Observations', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
            ],
            transformer: (ctx, s, record) {
              final t = '${s['montant'] ?? ''}'.trim().replaceAll(',', '.').replaceAll(RegExp(r'\s'), '');
              return {
                'type': '${s['type']}',
                'date': '${s['date']}',
                'numeroPiece': '${s['numeroPiece'] ?? ''}'.trim(),
                'natureTiers': '${s['natureTiers']}',
                'tiers': '${s['tiers'] ?? ''}'.trim(),
                // Un montant laissé vide reste VIDE (non renseigné), jamais zéro.
                'montant': t.isEmpty ? null : num.tryParse(t),
                'observations': '${s['observations'] ?? ''}'.trim(),
                'ecritureNumero': '${s['ecritureNumero'] ?? ''}'.trim().isEmpty ? null : '${s['ecritureNumero']}'.trim(),
              };
            },
            titreDetail: (f) => '${f['type'] ?? 'Document'} — ${f['numeroPiece'] ?? ''}',
            sousTitreDetail: (f) => '${f['id'] ?? ''} — ${f['tiers'] ?? ''}',
            detail: (ctx, f) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              DescListeSigh([
                ('N°', '${f['id'] ?? ''}'),
                ('Type de document', '${f['type'] ?? ''}'),
                ('Date du document', _dateFr(f['date'])),
                ('Référence ou numéro', '${f['numeroPiece'] ?? ''}'),
                ('Tiers', '${f['tiers'] ?? ''} (${_libelleNature(f['natureTiers'])})'),
                ('Montant', f['montant'] is num ? money(f['montant']) : 'Non renseigné'),
                ('Observations', '${f['observations'] ?? ''}'.isEmpty ? '—' : '${f['observations']}'),
              ]),
              const SizedBox(height: 16),
              // Le panneau de scan COMMUN : déposer, remplacer (version conservée), télécharger, ouvrir avec l'application du poste, retirer (annulable). Commandes absentes sans le droit.
              PanneauScan(famille: docFamilleComptable, ficheId: f['id'], peutDeposer: c.droit.editer, peutRetirer: c.droit.annuler),
            ]),
            etat: (ctx, f) => afficherApercu(ctx, pieceDocumentComptable(f, ContexteEcran.of(ctx))),
          );
        });
  }

  /// Les tiers connus, en suggestion (jamais imposés) : fournisseurs, compagnies d'assurance, tiers payeurs.
  static List<String> _suggestionsTiers(Magasin m) => {
        for (final n in const ['fournisseurs', 'assureurs', 'tiersPayeurs'])
          for (final f in m.collection(n).actives)
            if ('${f['nom'] ?? f['raisonSociale'] ?? ''}'.trim().isNotEmpty) '${f['nom'] ?? f['raisonSociale']}'.trim(),
      }.toList()
        ..sort();

  /// « Types de document » : la liste de la clinique. Ajouter (refus nommé d'un doublon), archiver (RG-14 : il n'est plus proposé, les pièces qui le portent le gardent). Journalisé.
  static void _gererTypes(BuildContext ctx, ContexteEcran c) {
    final col = c.magasin.collection(colElementsReference);
    final saisie = TextEditingController();
    String? refus;
    afficherModale<void>(ctx,
        titre: 'Types de document',
        sousTitre: 'La liste proposée à l’enregistrement d’une pièce.',
        taille: TailleModale.md,
        corps: StatefulBuilder(
            builder: (cx, maj) => ListenableBuilder(
                listenable: col,
                builder: (cx, _) {
                  final types = typesDocumentsComptables(c.magasin);
                  return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final t in types)
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(key: Key('dcn:type:$t'), children: [
                            Expanded(child: Text(t, style: const TextStyle(fontSize: 14, color: JetonsShell.slate800))),
                            if (c.droit.annuler)
                              BoutonIcone(
                                  icone: LucideIcons.archive,
                                  libelle: 'Archiver ce type',
                                  onPressed: () {
                                    final id = refIdElement(refListeTypesDocumentsComptables, t);
                                    // Une valeur de la graine sans fiche : sa fiche naît d'abord (elle GOUVERNE la graine), puis elle s'archive.
                                    if (col.parId(id) == null && !col.toutes.any((f) => f['liste'] == refListeTypesDocumentsComptables && refCle(f['libelle']) == refCle(t))) {
                                      col.inserer({'id': id, 'liste': refListeTypesDocumentsComptables, 'libelle': t, 'graine': t, 'statut': 'actif'}, prefixe: 'ELR');
                                    }
                                    final f = col.toutes.firstWhere((f) => f['liste'] == refListeTypesDocumentsComptables && refCle(f['libelle']) == refCle(t));
                                    final annuler = col.archiver(f['id']);
                                    ToastsSigh.afficher(ctx, 'Type « $t » archivé : il n’est plus proposé.', type: TypeToast.succes, annuler: annuler);
                                  }),
                          ])),
                    const SizedBox(height: 12),
                    const LibelleChamp('Nouveau type'),
                    TextField(key: const Key('dcn:type:saisie'), controller: saisie, style: styleSaisie, decoration: decorationChamp(indicatif: 'ex. Note de frais')),
                    if (refus != null) Padding(padding: const EdgeInsets.only(top: 8), child: NoteSigh(refus!, ton: TonSigh.danger, icone: LucideIcons.triangleAlert)),
                    const SizedBox(height: 8),
                    Align(
                        alignment: Alignment.centerLeft,
                        child: BoutonSigh(
                            key: const Key('dcn:type:ajouter'),
                            libelle: 'Ajouter ce type',
                            icone: LucideIcons.plus,
                            taille: TailleBouton.sm,
                            onPressed: () {
                              final libelle = refLibelleSaisi(saisie.text);
                              final r = refRefuser(refListeTypesDocumentsComptables, libelle, col.toutes, graine: grainesTypesDocumentsComptables);
                              if (r != null) {
                                maj(() => refus = '${r.motif} ${r.geste} (${r.code})');
                                return;
                              }
                              col.inserer({'id': refIdElement(refListeTypesDocumentsComptables, libelle), 'liste': refListeTypesDocumentsComptables, 'libelle': libelle, 'statut': 'actif', 'origine': 'ecran'},
                                  prefixe: 'ELR');
                              saisie.clear();
                              maj(() => refus = null);
                              ToastsSigh.afficher(ctx, 'Type « $libelle » ajouté.', type: TypeToast.succes);
                            })),
                  ]);
                })),
        pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);
  }
}

const styleMonoDcn = TextStyle(fontFamily: 'LiberationMono', fontSize: 12, height: 16 / 12, color: JetonsShell.slate700);

String _dateFr(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  return d == null ? '—' : dateFR(d);
}

/// La fiche imprimée d'un document comptable numérisé (rubrique / information), avec le nom normalisé et l'empreinte du fichier joint.
PieceA4 pieceDocumentComptable(Fiche f, ContexteEcran c) {
  final scan = docScan(f);
  return PieceA4(
    titre: 'Document comptable numérisé',
    sousTitre: '${f['id'] ?? ''}',
    reference: referenceImpression(c),
    utilisateur: acteur(c).nom,
    edite: c.aujourdhui,
    cartouche: [
      ('N°', '${f['id'] ?? ''}'),
      ('Type de document', '${f['type'] ?? ''}'),
      ('Date du document', _dateFr(f['date'])),
      ('Référence ou numéro', '${f['numeroPiece'] ?? ''}'),
    ],
    tableaux: [
      TableauEtat(colonnes: [
        ColonneEtat(libelle: 'Rubrique', valeur: (x) => x['k']),
        ColonneEtat(libelle: 'Information', valeur: (x) => x['v']),
      ], lignes: [
        {'k': 'Tiers', 'v': '${f['tiers'] ?? ''} (${_libelleNature(f['natureTiers'])})'},
        {'k': 'Montant', 'v': f['montant'] is num ? money(f['montant']) : 'Non renseigné'},
        {'k': 'Document numérisé', 'v': scan == null ? 'Non' : 'Oui'},
        if (scan != null) {'k': 'Fichier (nom normalisé)', 'v': '${scan['nomNormalise']}'},
        if (scan != null) {'k': 'Empreinte SHA-256 (8 premiers caractères)', 'v': docEmpreinteAbregee('${scan['sha256']}')},
        {'k': 'Observations', 'v': '${f['observations'] ?? ''}'.isEmpty ? '—' : '${f['observations']}'},
      ]),
    ],
  );
}
