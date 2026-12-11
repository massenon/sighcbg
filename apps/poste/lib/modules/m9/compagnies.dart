import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_parametres.dart' show bornesBalanceAgeeAssureur;
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m7/pv_crud.dart';
import 'commun.dart';
import 'compagnies_statut.dart';
import 'recouvrement.dart' show badgeRecouvrement;
import 'suivi.dart';

/// Le formulaire « Nouveau » / « Modifier » (`cfg.fields`).
final champsCompagnie = <ChampDef>[
  // « Code » et « Raison sociale » sur UNE ligne : le code étroit, la raison sociale large (décision de l'utilisateur du 10/12/2026).
  const ChampDef(nom: 'code', libelle: 'Code', requis: true, col: ColChamp.tiers),
  const ChampDef(
      nom: 'nom', libelle: 'Raison sociale', requis: true, col: ColChamp.deuxTiers),
  const ChampDef(
      nom: 'email', libelle: 'Adresse électronique', type: TypeChamp.email),
  // L'IFU est une mention d'identification facultative, portée sur les pièces de la compagnie (la facture à la compagnie ne se normalise pas, Direction, 06/12/2026) ;
  // le texte d'aide sous le champ est retiré (Direction, 08/12/2026).
  const ChampDef(nom: 'ifu', libelle: 'IFU de la compagnie'),
  ChampDef(
      nom: 'convention',
      libelle: 'État de la convention',
      type: TypeChamp.select,
      options: [for (final x in assConventions) OptionChamp(x)]),
  const ChampDef(nom: 'contact', libelle: 'Personne de contact'),
  // LA FICHE COMPLÈTE (Direction, 06/12/2026) : contacts, conditions de paiement et de facturation, plafond d'encours. Rien n'est proposé : chaque valeur vient de la convention signée.
  // RCCM et Adresse sur UNE ligne (Direction, 08/12/2026).
  const ChampDef(nom: 'rccm', libelle: 'RCCM'),
  const ChampDef(nom: 'adresse', libelle: 'Adresse'),
  // Le MÉDECIN-CONSEIL est retiré de la fiche (décision de l'utilisateur du 10/12/2026) : ni saisi ni affiché. RG-14 : une fiche qui porte déjà ses valeurs
  // (`medecinConseilNom`, `medecinConseilTel`, `medecinConseilEmail`) les garde en base ; le formulaire ne les écrit plus, il ne les efface pas.
  const ChampDef.section('Facturation et recouvrement'),
  const ChampDef(nom: 'facturationNom', libelle: 'Contact facturation / recouvrement'),
  const ChampDef(nom: 'facturationTel', libelle: 'Téléphone facturation / recouvrement'),
  const ChampDef(nom: 'facturationEmail', libelle: 'Courriel facturation / recouvrement', type: TypeChamp.email),
  ChampDef(
      nom: 'modeFacturation',
      libelle: 'Mode de facturation',
      type: TypeChamp.select,
      indicatif: '— Non renseigné —',
      options: [const OptionChamp('', '— Non renseigné —'), for (final x in assModesFacturation) OptionChamp(x.$1, x.$2)]),
  const ChampDef(
      nom: 'delaiPaiementJours',
      libelle: 'Délai de paiement contractuel (jours)',
      type: TypeChamp.nombre,
      aide: 'Celui de la convention. Vide : aucun délai ; les créances de la compagnie sont alors tenues pour échues dès leur date. Il fixe la tranche « non échu » et l’entrée dans la file des relances.'),
  const ChampDef(
      nom: 'plafondGlobal',
      libelle: 'Plafond global d’encours (FCFA)',
      type: TypeChamp.nombre,
      aide: 'Vide : aucun plafond. Renseigné : la fiche signale l’encours qui le dépasse.'),
  // LE BON DE PRISE EN CHARGE (Direction, 06/12/2026) : réglage PAR COMPAGNIE. Coché, la caisse refuse de valider une facture qui porte une part assurance sans numéro de bon.
  const ChampDef(
      nom: 'bonExige',
      libelle: 'La convention exige un numéro de bon (accord de prise en charge) à la validation de la facture',
      type: TypeChamp.case_,
      col: ColChamp.plein),
  // SPÉCIFICATION « FICHE COMPAGNIE » (Direction, 08/12/2026, `docs/prd/ANALYSE-ASSURANCES-2026-12-08.md`) : catégorie, responsable comptabilité (destinataire des relances),
  // coordonnées bancaires, règles de facturation et pièces exigées, fin de la convention. Rien n'est proposé : chaque valeur vient de la convention ; les listes sont des paramètres datés.
  ChampDef(
      nom: 'categorie',
      libelle: 'Catégorie',
      type: TypeChamp.select,
      options: [const OptionChamp('', '— Non renseignée —'), for (final e in assCategoriesCompagnie) OptionChamp(e.code, e.libelle)]),
  const ChampDef(nom: 'conventionFin', libelle: 'Fin de la convention en cours', type: TypeChamp.date, aide: 'Facultative : sert au filtre « Convention expirant bientôt ».'),
  // Le RESPONSABLE COMPTABILITÉ est retiré de la fiche (décision de l'utilisateur du 10/12/2026), comme le médecin-conseil : ni saisi ni affiché. RG-14 : les valeurs déjà en base
  // (`comptabiliteNom`, `comptabiliteTel`, `comptabiliteEmail`) y restent ; le formulaire ne les écrit plus, il ne les efface pas. Les relances vont à la facturation, sinon au contact général.
  const ChampDef.section('Coordonnées bancaires et règlement'),
  const ChampDef(nom: 'banque', libelle: 'Banque de la compagnie'),
  const ChampDef(nom: 'rib', libelle: 'RIB / IBAN'),
  ChampDef(
      nom: 'modeReglementHabituel',
      libelle: 'Mode de règlement habituel',
      type: TypeChamp.select,
      options: [const OptionChamp('', '— Non renseigné —'), for (final e in assModesReglementAssureur) OptionChamp(e.code, e.libelle)],
      aide: 'Liste des modes d’une compagnie (Paramètres, à valider par la Direction).'),
  const ChampDef.section('Règles de facturation et pièces exigées'),
  ChampDef(
      nom: 'piecesExigees',
      libelle: 'Pièces exigées de chaque dossier',
      type: TypeChamp.multiselect,
      col: ColChamp.plein,
      options: [for (final e in assPiecesExigibles) OptionChamp(e.code, e.libelle)],
      aide: 'Un dossier sans pièce exigée est « Pièce manquante » et n’entre pas dans la facture à la compagnie.'),
  const ChampDef(nom: 'bonPecSeuil', libelle: 'Bon de prise en charge exigé au-delà de (part assurée, FCFA)', type: TypeChamp.nombre, aide: 'Vide : aucun seuil.'),
  const ChampDef(nom: 'bonPecHospitalisation', libelle: 'Bon de prise en charge exigé pour toute hospitalisation', type: TypeChamp.case_),
  // REMISES (Direction, 08/12/2026, VD-03) : paramètre FACULTATIF de la convention, APPLIQUÉ d'office par la caisse (`totauxEmission`) sur la part assureur des lignes que la
  // compagnie couvre, hors plafond des remises manuelles, tracé sur la pièce et comptabilisé au 709000.
  const ChampDef(
      nom: 'tauxRemiseConvention',
      libelle: 'Taux de remise globale conventionnelle (%)',
      type: TypeChamp.nombre,
      aide: 'Facultatif. Appliqué d’office à la caisse sur la part de la compagnie (lignes qu’elle couvre) ; la pièce porte « Remise conventionnelle x % ».'),
  const ChampDef(
      nom: 'observations',
      libelle: 'Observations',
      type: TypeChamp.textarea,
      lignes: 2,
      col: ColChamp.plein),
];

/// Le formulaire de MODIFICATION : le code est l'identifiant sous lequel les assurés, les factures et les créances retrouvent la compagnie ; il se fige après la création (lecture seule).
final champsCompagnieEdition = <ChampDef>[
  const ChampDef(
      nom: 'code',
      libelle: 'Code (verrouillé, non modifiable)',
      requis: true,
      lectureSeule: true,
      aide: 'Verrouillé : les assurés et les factures retrouvent la compagnie par ce code.'),
  ...champsCompagnie.skip(1),
];

/// La fiche d'une compagnie (coordonnées, assurés, factures avec prise en charge, créance) : celle du tiroir de `m9-compagnies`, servie aussi par la FICHE `m9-compagnie-fiche` (recherche globale, 23/11/2026).
Widget detailCompagnie(ContexteEcran c, Fiche a) => EcranCompagnies._detail(c, a, assAssures(actives(c, 'patients')), assFacturesAssurance(actives(c, 'factures')));

/// `m9-compagnies` — « Compagnies d’assurance partenaires » : référentiel, convention, assurés et créances (calculés, jamais saisis).
class EcranCompagnies extends StatelessWidget with EcranMaquette {
  const EcranCompagnies({super.key});

  @override
  String get titre => 'Compagnies d’assurance partenaires';

  @override
  String get description =>
      'Référentiel des compagnies conventionnées avec la clinique : coordonnées, convention, assurés et créances.';

  @override
  List<Widget> actionsEntete(BuildContext context) => [...actionsImporter(context, 'assureurs')];

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
      listenable: ecoute(c, ['patients', 'factures', 'couverturesAssurance', 'facturesMere', 'souscripteurs']),
      builder: (context, _) {
        final assures = assAssures(actives(c, 'patients'));
        final fa = assFacturesAssurance(actives(c, 'factures'));
        final auj = c.aujourdhui;
        num creance(Fiche a) => assCreance(fa, '${a['code']}');
        int nbAssures(Fiche a) =>
            assures.where((p) => p['assureur'] == a['code']).length;
        // PILOTAGE (spécification du 08/12/2026) : l'encours réel (lignes ouvertes), le plafond, l'échu, le délai réel constaté (DSO).
        final lo = lignesOuvertes(c);
        final delais = {for (final x in assRecouvrement(meres: actives(c, 'facturesMere'), factures: actives(c, 'factures')).delais) x.code: x.joursMoyens};
        double encours(Fiche a) => assEncoursCompagnie(a, lo).encours;
        bool depasse(Fiche a) => assEncoursCompagnie(a, lo).depasse;
        double echu(Fiche a) => lo.fold(0.0, (s, l) => s + ('${l['compagnieCode']}' == '${a['code']}' && l['tranche'] != assTrancheNonEchu ? n(l['montant']) : 0));
        TonSigh tonStatut(String s) => switch (s) { 'actif' => TonSigh.succes, 'surveillance' => TonSigh.attention, 'suspendu' => TonSigh.danger, _ => TonSigh.neutre };

        bool filtre(String nom, Fiche a, String v) => assFiltreCompagnie(
            nom, v, a,
            assures: assures,
            facturesAssurance: fa,
            carteValide: (p) => carteValideLe(c, p),
            auj: auj,
            bornes: bornesBalanceAgeeAssureur(c.magasin, auj));

        return CrudFormulaireSigh(
          collection: c.magasin.collection('assureurs'),
          entite: 'compagnie',
          entiteP: 'compagnies',
          prefixeId: 'ASS',
          triInitial: 'n',
          taillePage: 15,
          provenance:
              'Liste et contacts des assurances partenaires de la ${IdentiteClinique.nomCourt}.',
          champs: champsCompagnie,
          valeursCreation: const {'convention': 'Signée'},
          // La liste affiche « Signée » pour une compagnie sans convention renseignée (`assConvention`) : la modification affiche la même valeur, pas une case vide.
          champsEdition: champsCompagnieEdition,
          defautsEdition: const {'convention': 'Signée'},
          versFiche: _versFiche,
          // Règle « sigle unique » : le code de la compagnie est comparé à toutes les compagnies, archivées comprises.
          sigle: const SigleUnique(champ: 'code', champLibelle: 'nom', entite: 'compagnie'),
          colonnes: [
            const ColonneTableau(
                cle: 'n', libelle: 'N°', droite: true, sansCoupure: true),
            ColonneTableau(
                cle: 'code',
                libelle: 'Code',
                sansCoupure: true,
                texte: (a) => '${a['code'] ?? ''}',
                rendu: (_, a) => Text('${a['code'] ?? ''}',
                    style: mono.copyWith(
                        color: JetonsShell.navy800,
                        fontWeight: FontWeight.w600))),
            const ColonneTableau(cle: 'nom', libelle: 'Compagnie'),
            ColonneTableau(cle: 'categorie', libelle: 'Catégorie', texte: (a) => assLibelleCategorieCompagnie(a['categorie'])),
            ColonneTableau(
                cle: 'statutContrat',
                libelle: 'Statut',
                valeur: (a) => assStatutContrat(a),
                texte: (a) => '${assLibelleStatutContrat(assStatutContrat(a))}${assDemandeStatut(a) == null ? '' : ' (demande en cours)'}',
                rendu: (_, a) => BadgeSigh('${assLibelleStatutContrat(assStatutContrat(a))}${assDemandeStatut(a) == null ? '' : ' — demande en cours'}', ton: tonStatut(assStatutContrat(a)))),
            ColonneTableau(
                cle: 'encours',
                libelle: 'Encours / plafond',
                droite: true,
                valeur: encours,
                texte: (a) => '${money(encours(a), avecDevise: false)}${'${a['plafondGlobal'] ?? ''}'.isEmpty ? '' : ' / ${money(a['plafondGlobal'], avecDevise: false)}'}',
                rendu: (_, a) {
                  final p = assPlafondEncours(a, encours(a));
                  return Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                    Text('${money(encours(a), avecDevise: false)}${p.ratio == null ? '' : ' / ${money(a['plafondGlobal'], avecDevise: false)}'}',
                        style: TextStyle(color: depasse(a) ? JetonsShell.danger600 : JetonsShell.slate700, fontSize: 12, fontWeight: depasse(a) ? FontWeight.w600 : FontWeight.w400)),
                    if (p.ratio != null)
                      SizedBox(
                          width: 96,
                          child: LinearProgressIndicator(
                              value: p.ratio!.clamp(0, 1).toDouble(), minHeight: 4, backgroundColor: JetonsShell.slate100, color: depasse(a) ? JetonsShell.danger600 : JetonsShell.warning500)),
                  ]);
                }),
            ColonneTableau(
                cle: 'delai',
                libelle: 'Délai contractuel / réel',
                texte: (a) => '${assDelaiPaiement(a) > 0 ? '${assDelaiPaiement(a)} j' : '—'} / ${delais['${a['code']}'] == null ? 'non calculable' : '${delais['${a['code']}']!.round()} j'}'),
            ColonneTableau(
                cle: 'tel',
                libelle: 'Téléphones',
                texte: (a) => ((a['tel'] as List?) ?? const []).join(' / '),
                rendu: (_, a) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final t in (a['tel'] as List?) ?? const [])
                        Text('$t',
                            style: mono.copyWith(color: JetonsShell.slate600))
                    ])),
            ColonneTableau(
                cle: 'email',
                libelle: 'Adresse électronique',
                texte: (a) => '${a['email'] ?? ''}',
                rendu: (_, a) => Text('${a['email'] ?? ''}',
                    style: const TextStyle(
                        color: JetonsShell.slate600,
                        fontSize: 12,
                        height: 16 / 12))),
            ColonneTableau(
                cle: 'convention',
                libelle: 'Convention',
                texte: (a) => assConvention(a),
                rendu: (_, a) =>
                    BadgeSigh(assConvention(a), ton: TonSigh.succes)),
            ColonneTableau(
                cle: 'nbAssures',
                libelle: 'Assurés',
                droite: true,
                valeur: nbAssures,
                texte: (a) => '${nbAssures(a)}'),
            ColonneTableau(
                cle: 'creance',
                libelle: 'Créances',
                droite: true,
                valeur: creance,
                texte: (a) => money(creance(a), avecDevise: false),
                rendu: (_, a) => creance(a) > 0
                    ? montantFort(creance(a))
                    : tiret()),
          ],
          filtres: [
            FiltreTableau(
                nom: 'statutContrat',
                libelle: 'Statut',
                options: [for (final s in assStatutsContrat) OptionChamp(s.$1, s.$2)],
                correspond: (a, v) => assStatutContrat(a) == v),
            FiltreTableau(
                nom: 'categorie',
                libelle: 'Catégorie',
                options: [for (final e in assCategoriesCompagnie) OptionChamp(e.code, e.libelle)],
                correspond: (a, v) => '${a['categorie'] ?? ''}' == v),
            FiltreTableau(
                nom: 'plafond',
                libelle: 'Plafond d’encours',
                options: const [OptionChamp('depasse', 'Plafond dépassé')],
                correspond: (a, v) => v != 'depasse' || depasse(a)),
            FiltreTableau(
                nom: 'convention',
                libelle: 'Convention',
                options: [for (final x in assConventions) OptionChamp(x)],
                correspond: (a, v) => filtre('convention', a, v)),
            FiltreTableau(
                nom: 'creanceEtat',
                libelle: 'Créances',
                options: [
                  OptionChamp('avec', 'Avec créance ouverte'),
                  OptionChamp('sans', 'Sans créance'),
                  OptionChamp('grosse', 'Créance > 500 000 F'),
                ],
                correspond: (a, v) => filtre('creanceEtat', a, v)),
            FiltreTableau(
                nom: 'anciennete',
                libelle: 'Ancienneté de la dette',
                options: [
                  // Libellés calculés des bornes RÉGLÉES de la balance des assureurs, du plus ancien au plus récent (comme avant).
                  for (final t in assTranchesDef(bornesBalanceAgeeAssureur(c.magasin, c.aujourdhui)).reversed) OptionChamp(t.id, t.libelle),
                ],
                correspond: (a, v) => filtre('anciennete', a, v)),
            FiltreTableau(
                nom: 'portefeuille',
                libelle: 'Portefeuille d’assurés',
                options: [
                  OptionChamp('aucun', 'Aucun assuré rattaché'),
                  OptionChamp('petit', '1 à 9 assurés'),
                  OptionChamp('grand', '10 assurés et plus'),
                ],
                correspond: (a, v) => filtre('portefeuille', a, v)),
            FiltreTableau(
                nom: 'carte',
                libelle: 'Cartes des assurés',
                options: [
                  OptionChamp('expiree', 'Au moins une carte expirée'),
                  OptionChamp('toutes', 'Toutes les cartes valides'),
                ],
                correspond: (a, v) => filtre('carte', a, v)),
          ],
          // Quatre cartes (spécification du 08/12/2026 ; règle des quatre cartes du 07/12/2026).
          kpis: (rows) => [
            KpiSigh(
                libelle: 'Partenaires actifs',
                valeur: nombre(rows.where((a) => assStatutContrat(a) == 'actif' || assStatutContrat(a) == 'surveillance').length),
                indice: '${nombre(rows.where((a) => assStatutContrat(a) == 'suspendu').length)} suspendu(s)',
                icone: LucideIcons.building2,
                ton: TonSigh.succes),
            KpiSigh(
                libelle: 'Assurés référencés',
                valeur: nombre(assures.length),
                icone: LucideIcons.users,
                ton: TonSigh.info),
            KpiSigh(
                libelle: 'Encours global tiers payant',
                valeur: money(rows.fold<num>(0, (s, a) => s + encours(a))),
                indice: 'lignes non lettrées',
                icone: LucideIcons.handCoins,
                ton: TonSigh.attention),
            KpiSigh(
                libelle: 'Créances échues',
                valeur: money(rows.fold<num>(0, (s, a) => s + echu(a))),
                indice: 'délai contractuel dépassé',
                icone: LucideIcons.clockAlert,
                ton: TonSigh.danger),
          ],
          titreDetail: (a) => '${a['code']}',
          sousTitreDetail: (a) => '${a['nom']}',
          detail: (a) => _detail(c, a, assures, fa),
          etat: (ctx, a) {
            final e = ContexteEcran.of(ctx);
            final mes = assures.where((p) => p['assureur'] == a['code']).toList();
            afficherApercu(
                ctx,
                pieceM9(e,
                    titre: 'Fiche compagnie d’assurance',
                    sousTitre: '${a['nom']}',
                    cartouche: [
                      ('Code', '${a['code']}'),
                      ('Raison sociale', '${a['nom']}'),
                      ('Téléphones', ((a['tel'] as List?) ?? const []).join(' / ')),
                      ('Courriel', '${a['email'] ?? ''}'),
                      ('IFU', '${a['ifu'] ?? ''}'.isEmpty ? '—' : '${a['ifu']}'),
                      ('RCCM', '${a['rccm'] ?? ''}'.isEmpty ? '—' : '${a['rccm']}'),
                      ('Adresse', '${a['adresse'] ?? ''}'.isEmpty ? '—' : '${a['adresse']}'),
                      ('Délai de paiement', assDelaiPaiement(a) > 0 ? '${assDelaiPaiement(a)} jours' : 'Non renseigné'),
                      ('Convention', assConvention(a)),
                      ('Statut', assLibelleStatutContrat(assStatutContrat(a))),
                      ('Catégorie', assLibelleCategorieCompagnie(a['categorie'])),
                      ('Pièces exigées', ((a['piecesExigees'] as List?) ?? const []).isEmpty ? 'Aucune' : ((a['piecesExigees'] as List)).map(assLibellePiece).join(', ')),
                      ('Assurés', nombre(mes.length)),
                    ],
                    tableaux: mes.isEmpty
                        ? const []
                        : [
                            TableauEtat(colonnes: [
                              ColonneEtat(
                                  libelle: 'Dossier', valeur: (p) => p['code']),
                              ColonneEtat(
                                  libelle: 'Assuré',
                                  valeur: (p) => '${p['nom']} ${p['prenom']}'),
                              ColonneEtat(
                                  libelle: 'N° police',
                                  valeur: (p) => p['numeroPolice']),
                              ColonneEtat(
                                  libelle: 'Taux',
                                  droite: true,
                                  valeur: (p) => '${p['tauxPriseEnCharge']} %'),
                              ColonneEtat(
                                  libelle: 'Expiration',
                                  valeur: (p) => dateDe(p['carteExpiration'])),
                            ], lignes: mes)
                          ],
                    blocs: mes.isEmpty
                        ? const [BlocTexte('Aucun assuré rattaché.', italique: true)]
                        : const [],
                    signatures: const [signDaf]));
          },
        );
      },
    );
  }

  /// `transform` : les champs saisis ; le téléphone et le numéro d'ordre déjà portés par la fiche ne sont pas touchés (le formulaire ne les porte pas).
  /// CORRIGÉ le 06/12/2026 : l'IFU était saisi mais jamais écrit (il manquait ici).
  static Fiche _versFiche(Map<String, Object?> s) {
    String t(String k) => '${s[k] ?? ''}'.trim();
    num? nb(String k) => t(k).isEmpty ? null : num.tryParse(t(k).replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'));
    return {
        'code': s['code'],
        'nom': s['nom'],
        'email': s['email'] ?? '',
        'ifu': assIfuCompagnie(s['ifu']),
        'rccm': t('rccm'),
        'adresse': t('adresse'),
        for (final k in const ['facturationNom', 'facturationTel', 'facturationEmail', 'modeFacturation']) k: t(k),
        // Un délai ou un plafond laissé vide reste VIDE (non renseigné), jamais zéro.
        'delaiPaiementJours': nb('delaiPaiementJours'),
        'plafondGlobal': nb('plafondGlobal'),
        'convention': s['convention'] ?? '',
        'contact': s['contact'] ?? '',
        'bonExige': s['bonExige'] == true,
        for (final k in const ['categorie', 'conventionFin', 'banque', 'rib', 'modeReglementHabituel']) k: t(k),
        'piecesExigees': [for (final x in (s['piecesExigees'] is List ? s['piecesExigees'] as List : const [])) '$x'],
        'bonPecSeuil': nb('bonPecSeuil'),
        'bonPecHospitalisation': s['bonPecHospitalisation'] == true,
        'tauxRemiseConvention': nb('tauxRemiseConvention'),
        'observations': s['observations'] ?? '',
      };
  }

  /// La fiche en tiroir : deux KPI, puis trois onglets (coordonnées, assurés, factures).
  static Widget _detail(
      ContexteEcran c, Fiche a, List<Fiche> assures, List<Fiche> fa) {
    final mes = assures.where((p) => p['assureur'] == a['code']).toList();
    final mesF = fa.where((f) => f['assureur'] == a['code']).toList();
    final facturesTriees =
        trierPar<Fiche>(mesF, (f) => f['date'], descendant: true);
    // LA FICHE COMPLÈTE (Direction, 06/12/2026) : conventions, relevés, règlements et rejets de la compagnie, son encours réel et son plafond.
    final code = '${a['code']}';
    final meres = actives(c, 'facturesMere');
    final mesMeres = trierPar<Fiche>([for (final x in meres) if ('${x['compagnieCode']}' == code) x], (x) => '${x['dateEmission'] ?? ''}', descendant: true);
    final conventions = [for (final s in actives(c, 'souscripteurs')) if ('${s['assureur']}' == code) s];
    final garanties = actives(c, 'garanties');
    final reglements = assReglementsCompagnie(code, meres);
    final rejets = assRejetsCompagnie(code, meres);
    final e = assEncoursCompagnie(a, lignesOuvertes(c));
    String ou(Object? v) => '${v ?? ''}'.trim().isEmpty ? '—' : '$v';
    String joint(List<Object?> l) => ou(l.where((x) => '${x ?? ''}'.trim().isNotEmpty).join(' — '));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      KpiGrilleSigh(colonnes: 2, kpis: [
        KpiSigh(
            libelle: 'Assurés',
            valeur: nombre(mes.length),
            icone: LucideIcons.users),
        KpiSigh(
            libelle: 'Créances',
            valeur: money(assCreance(fa, '${a['code']}')),
            icone: LucideIcons.handCoins,
            ton: TonSigh.attention),
        KpiSigh(
            libelle: 'Encours réel',
            valeur: money(e.encours),
            indice: 'lignes non lettrées, hors pertes et reports patient',
            icone: LucideIcons.scale,
            ton: e.depasse ? TonSigh.danger : TonSigh.info),
        KpiSigh(
            libelle: 'Plafond global',
            valeur: e.plafond == null ? 'Non renseigné' : money(e.plafond!),
            icone: LucideIcons.gauge,
            ton: TonSigh.neutre),
      ]),
      const SizedBox(height: 12),
      carteStatutCompagnie(c, a),
      if (e.depasse) ...[
        const SizedBox(height: 12),
        NoteSigh('L’encours de ${a['nom']} (${money(e.encours)}) dépasse le plafond global de sa fiche (${money(e.plafond!)}).', key: const Key('compagnie:plafond-depasse'), ton: TonSigh.danger, icone: LucideIcons.triangleAlert),
      ],
      const SizedBox(height: 16),
      OngletsSigh(onglets: [
        OngletDef(
            id: 'infos',
            libelle: 'Coordonnées',
            construire: (_) => DescListeSigh([
                  ('Code', a['code']),
                  ('Raison sociale', a['nom']),
                  ('Téléphones', ((a['tel'] as List?) ?? const []).join(' / ')),
                  ('Adresse électronique', a['email']),
                  ('Convention',
                      BadgeSigh(assConvention(a), ton: TonSigh.succes)),
                  ('Personne de contact', a['contact'] ?? '—'),
                  ('IFU', ou(a['ifu'])),
                  ('RCCM', ou(a['rccm'])),
                  ('Adresse', ou(a['adresse'])),
                  ('Facturation / recouvrement', joint([a['facturationNom'], a['facturationTel'], a['facturationEmail']])),
                  ('Mode de facturation', assLibelleModeFacturation(a['modeFacturation'])),
                  ('Délai de paiement contractuel', assDelaiPaiement(a) > 0 ? '${assDelaiPaiement(a)} jours' : 'Non renseigné'),
                  ('Plafond global d’encours', e.plafond == null ? 'Non renseigné' : money(e.plafond!)),
                  ('Bon de prise en charge', a['bonExige'] == true ? 'Exigé à la validation de la facture' : 'Non exigé'),
                  ('Catégorie', assLibelleCategorieCompagnie(a['categorie'])),
                  ('Fin de la convention', '${a['conventionFin'] ?? ''}'.isEmpty ? 'Non renseignée' : dateDe(a['conventionFin'])),
                  ('Courriel des relances', assRefusCourrielRelance(a)?.motif ?? assCourrielRelance(a)),
                  ('Banque / RIB', joint([a['banque'], a['rib']])),
                  ('Mode de règlement habituel', '${a['modeReglementHabituel'] ?? ''}'.isEmpty ? 'Non renseigné' : ListesReference.libelleDe(assCleModesReglement, a['modeReglementHabituel'])),
                  ('Pièces exigées', ((a['piecesExigees'] as List?) ?? const []).isEmpty ? 'Aucune' : ((a['piecesExigees'] as List)).map(assLibellePiece).join(', ')),
                  ('Bon exigé au-delà de', '${a['bonPecSeuil'] ?? ''}'.isEmpty ? 'Aucun seuil' : money(a['bonPecSeuil'])),
                  ('Bon exigé pour une hospitalisation', a['bonPecHospitalisation'] == true ? 'Oui' : 'Non'),
                  ('Remise globale conventionnelle', tauxRemiseConventionnelleDe([a], a['code'] ?? a['nom']) <= 0 ? 'Aucune' : '${libelleRemiseConventionnelle(tauxRemiseConventionnelleDe([a], a['code'] ?? a['nom']))}, appliquée d’office à la caisse sur la part de la compagnie'),
                ])),
        OngletDef(
            id: 'conventions',
            libelle: 'Conventions',
            compte: conventions.length,
            construire: (_) => conventions.isEmpty
                ? const VideSigh('Aucune convention (souscripteur) saisie pour cette compagnie.', icone: LucideIcons.fileSignature)
                : MiniTableauSigh(colonnes: [
                    ColonneMini('Souscripteur', (s) => '${s['nom'] ?? ''}'),
                    ColonneMini('Police', (s) => '${s['police'] ?? ''}', rendu: (s) => monoTexte(s['police'])),
                    ColonneMini('Garanties', (s) => '${garanties.where((g) => g['souscripteurId'] == s['id']).length}', droite: true),
                    ColonneMini('Assurés', (s) => '${mes.where((p) => p['souscripteurId'] == s['id']).length}', droite: true),
                  ], lignes: conventions)),
        OngletDef(
            id: 'assures',
            libelle: 'Assurés',
            compte: mes.length,
            construire: (_) => mes.isEmpty
                ? const VideSigh('Aucun assuré rattaché à cette compagnie.',
                    icone: LucideIcons.users)
                : MiniTableauSigh(colonnes: [
                    ColonneMini('Dossier', (p) => '${p['code']}',
                        rendu: (p) => monoTexte(p['code'])),
                    ColonneMini('Assuré', (p) => '${p['nom']} ${p['prenom']}'),
                    ColonneMini('Police', (p) => '${p['numeroPolice'] ?? ''}'),
                    ColonneMini('Taux', (p) => '${p['tauxPriseEnCharge']} %',
                        droite: true),
                    ColonneMini('Carte', (p) => '',
                        rendu: (p) => carteValideLe(c, p)
                            ? const BadgeSigh('Valide', ton: TonSigh.succes)
                            : const BadgeSigh('Expirée', ton: TonSigh.danger)),
                  ], lignes: mes.take(25).toList())),
        OngletDef(
            id: 'factures',
            libelle: 'Factures & bordereaux',
            compte: mesF.length + mesMeres.length,
            construire: (_) => mesF.isEmpty && mesMeres.isEmpty
                ? const VideSigh('Aucune facture avec prise en charge.',
                    icone: LucideIcons.receipt)
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (mesMeres.isNotEmpty) ...[
                    MiniTableauSigh(colonnes: [
                      ColonneMini('Bordereau', (x) => '${x['numero'] ?? 'Brouillon'}', rendu: (x) => monoTexte(x['numero'] ?? 'Brouillon')),
                      ColonneMini('Émis le', (x) => '${x['dateEmission'] ?? ''}'.isEmpty ? '—' : dateDe(x['dateEmission'])),
                      ColonneMini('Réclamé', (x) => m(x['montantReclame']), droite: true),
                      ColonneMini('Reste dû', (x) => m(assResteDuMere(x)), droite: true),
                      ColonneMini('Statut', (x) => assLibelleStatutRecouvrement(assStatutRecouvrement(x, meres: meres)), rendu: (x) => badgeRecouvrement(assStatutRecouvrement(x, meres: meres))),
                    ], lignes: mesMeres.take(25).toList()),
                    const SizedBox(height: 16),
                  ],
                  MiniTableauSigh(colonnes: [
                    ColonneMini('N°', (f) => '${f['numero']}',
                        rendu: (f) => monoTexte(f['numero'])),
                    ColonneMini('Date', (f) => dateDe(f['date'])),
                    ColonneMini('Patient', (f) => '${f['patient'] ?? ''}'),
                    ColonneMini('Total', (f) => m(f['montantTTC']),
                        droite: true),
                    ColonneMini('Part assureur', (f) => m(f['partAssurance']),
                        droite: true),
                  ], lignes: facturesTriees.take(25).toList()),
                ])),
        OngletDef(
            id: 'reglements',
            libelle: 'Règlements & rejets',
            compte: reglements.length + rejets.length,
            construire: (_) => reglements.isEmpty && rejets.isEmpty
                ? const VideSigh('Aucun règlement ni rejet enregistré pour cette compagnie.', icone: LucideIcons.landmark)
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    MiniTableauSigh(vide: 'Aucun règlement reçu.', colonnes: [
                      ColonneMini('Date', (x) => dateDe(x['date'])),
                      ColonneMini('Bordereau', (x) => '${x['mereNumero']}', rendu: (x) => monoTexte(x['mereNumero'])),
                      ColonneMini('Mode', (x) => '${x['modeLibelle'] ?? '—'}'),
                      ColonneMini('Référence', (x) => '${x['reference'] ?? ''}'),
                      ColonneMini('Montant', (x) => m(x['montant']), droite: true),
                    ], lignes: reglements.take(25).toList()),
                    const SizedBox(height: 16),
                    MiniTableauSigh(vide: 'Aucune ligne rejetée.', colonnes: [
                      ColonneMini('Bordereau', (x) => '${x['mereNumero']}', rendu: (x) => monoTexte(x['mereNumero'])),
                      ColonneMini('Facture', (x) => '${x['factureNumero'] ?? x['cle']}'),
                      ColonneMini('Patient', (x) => '${x['patientNom'] ?? ''}'),
                      ColonneMini('Rejeté', (x) => m(x['rejete']), droite: true),
                      ColonneMini('Motif', (x) => '${x['motifLibelle'] ?? ''}'),
                      ColonneMini('Issue', (x) => '${x['issueLibelle']}'),
                    ], lignes: rejets.take(25).toList()),
                  ])),
      ]),
    ]);
  }
}
