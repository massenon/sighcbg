import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../kit/suppression_definitive.dart';
import '../../shell/contexte_ecran.dart';
import '../m2/cs_commun.dart' show CsNav;
import '../m2/cs_modale.dart' show modaleFormulaire;
import '../m5/dem_commun.dart' show praticiensPrescripteurs;
import '../m8/facture_sortie_vue.dart' show champPrestationTarifee;
import 'surv_commun.dart';

/// `m3-visites-patients` — « Visites aux patients hospitalisés » : le registre des visites du personnel traitant et des visites familiales, avec date et
/// heure (`K.registre` de la maquette). La visite se rattache à une ADMISSION EN COURS ; le patient, son code et son lit sont recopiés de l'admission.
///
/// Limite dite : la maquette amorce ce registre par ses écrans (`visitesHospi`, graine 401) quand il est vide ; le jeu du poste ne l'embarque pas encore
/// (collection absente de `gen-poste-jeu.js`) — l'écran s'ouvre donc vide tant que le jeu ne la fournit pas.
class EcranVisitesPatients extends StatelessWidget with EcranMaquette {
  const EcranVisitesPatients({super.key});

  @override
  String get titre => 'Visites aux patients hospitalisés';

  @override
  String get description =>
      'Enregistrement des visites du personnel traitant et des visites familiales, avec dates et heures.';

  static const types = ['Famille', 'Personnel traitant'];

  static List<Fiche> enCours(Magasin m) =>
      m.collection('admissions').actives.where((a) => a['statut'] == 'en_cours').toList();

  static String libelleAdmission(Fiche a) =>
      '${a['patient']} — lit ${a['lit']} (${a['patientCode']})';

  static List<ChampDef> champs(Magasin m) => [
        ChampDef(
            nom: 'admissionId',
            libelle: 'Patient hospitalisé',
            type: TypeChamp.select,
            requis: true,
            col: ColChamp.plein,
            options: [
              for (final a in enCours(m)) OptionChamp('${a['id']}', libelleAdmission(a))
            ]),
        const ChampDef(nom: 'date', libelle: 'Date', type: TypeChamp.date, requis: true),
        ChampDef(
            nom: 'heure',
            libelle: 'Heure',
            requis: true,
            indicatif: 'HH:mm',
            valider: (v, _) => RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch('$v')
                ? null
                : 'Heure attendue au format HH:mm.'),
        ChampDef(
            nom: 'type',
            libelle: 'Type de visite',
            type: TypeChamp.select,
            requis: true,
            options: [for (final t in types) OptionChamp(t)]),
        const ChampDef(nom: 'visiteur', libelle: 'Visiteur', requis: true),
        champPrestationTarifee(m, libelle: 'Prestation tarifée de la visite (visite du personnel traitant)'),
        const ChampDef(nom: 'observation', libelle: 'Observation', col: ColChamp.plein),
        // LA VISITE DU PERSONNEL TRAITANT (Direction, 06/12/2026) : constantes relevées au lit (elles entrent au registre des constantes du patient) et proposition de sortie.
        const ChampDef.section('Visite du personnel traitant'),
        const ChampDef(nom: 'tension', libelle: 'Tension artérielle', indicatif: '120/80'),
        const ChampDef(nom: 'pouls', libelle: 'Pouls (bpm)', type: TypeChamp.nombre),
        const ChampDef(nom: 'temperature', libelle: 'Température (°C)', type: TypeChamp.nombre),
        const ChampDef(nom: 'spo2', libelle: 'SpO₂ (%)', type: TypeChamp.nombre),
        const ChampDef(nom: 'proposerSortie', libelle: 'Proposer la sortie du patient', type: TypeChamp.case_, col: ColChamp.plein),
      ];

  static const _constantes = ['tension', 'pouls', 'temperature', 'spo2'];

  /// Après l'enregistrement d'une visite : les constantes relevées entrent au registre des constantes (origine « visite ») ; la sortie proposée AVISE les éditeurs de
  /// l'écran des sorties (notification de poste). Rien d'autre n'est écrit : la sortie elle-même reste le geste de l'écran des sorties.
  static void apresVisite(ContexteEcran c, Fiche v) {
    final m = c.magasin;
    final a = m.collection('admissions').parId(v['admissionId']);
    final valeurs = {for (final k in _constantes) if (vrai(v[k])) k: k == 'tension' ? '${v[k]}' : (num.tryParse('${v[k]}'.replaceAll(',', '.')) ?? v[k])};
    final dateHeure = '${v['date'] ?? iso(c.aujourdhui)}T${v['heure'] ?? '00:00'}';
    if (valeurs.isNotEmpty && a != null) {
      m.collection('constantes').inserer({
        'reference': numeroSuivant('patients.constantes', date: dateHeure, existants: m.collection('constantes').toutes),
        'patientId': a['patientId'],
        'patientCode': a['patientCode'],
        'patient': a['patient'],
        'dateHeure': dateHeure,
        ...valeurs,
        'releveePar': '${v['visiteur'] ?? ''}',
        'origine': 'visite_hospitalisation',
        'admissionId': a['id'],
        'statut': 'actif',
      });
    }
    if (v['proposerSortie'] == true && a != null) {
      m.collection('notifications').inserer({
        'type': 'sortie_proposee',
        'poste': posteEditeursEcran('m3-sorties'),
        'destinataire': null,
        // F5 (Direction, 09/12/2026) : le nombre seul, ni patient ni visiteur ; « Voir » ouvre les sorties.
        'libelle': notifCompte(1, 'sortie proposée', 'sorties proposées'),
        'detail': 'Lit ${a['lit'] ?? '—'} : sortie proposée à la visite du ${dateTexte(v['date'])}. « Voir » ouvre les sorties.',
        'priorite': 'normale',
        'reference': '${a['reference'] ?? a['id']}',
        'ecran': 'm3-sorties',
        'lue': false,
        'creeLe': c.aujourdhui.toIso8601String(),
        'statut': 'actif',
      }, prefixe: 'NOT');
    }
  }

  /// PRESCRIRE À LA PHARMACIE INTERNE depuis la visite : une DOTATION au nom du séjour, contrôlée par la règle de la pharmacie (`stkControlerDotation`), « en attente »
  /// jusqu'à ce que la pharmacie la serve (sortie FEFO, imputation au séjour). Rien ne sort du stock ici.
  static void prescrirePharmacieInterne(BuildContext ecran, ContexteEcran c, Fiche visite) {
    final m = c.magasin;
    final a = m.collection('admissions').parId(visite['admissionId']);
    if (a == null || a['statut'] != 'en_cours') {
      ToastsSigh.afficher(ecran, 'Le séjour n’est plus en cours : rien ne s’impute à un dossier sorti. [SEJOUR_CLOS]', type: TypeToast.erreur);
      return;
    }
    final produits = m.collection('produits').actives;
    final services = optionsServices(existants: [a['service']]);
    modaleFormulaire(ecran,
        titre: 'Prescrire à la pharmacie interne',
        sousTitre: '${a['patient']} — lit ${a['lit'] ?? '—'}',
        libelleOk: 'Transmettre la demande',
        initial: {if (vrai(a['service'])) 'service': '${a['service']}'},
        champs: [
          services.isEmpty
              ? const ChampDef(nom: 'service', libelle: 'Service demandeur', requis: true)
              : ChampDef(nom: 'service', libelle: 'Service demandeur', type: TypeChamp.select, requis: true, options: optionsServices(existants: [a['service']])),
          ChampDef(nom: 'prescripteur', libelle: 'Prescripteur', type: TypeChamp.select, requis: true, recherche: true, options: [
            for (final p in praticiensPrescripteurs(m)) OptionChamp(p.nom, p.poste.isEmpty ? p.nom : '${p.nom} — ${p.poste}')
          ]),
          ChampDef(nom: 'produitId', libelle: 'Produit', type: TypeChamp.select, requis: true, recherche: true, col: ColChamp.plein, options: [
            for (final p in produits) OptionChamp('${p['id']}', '${p['designation'] ?? p['id']}')
          ]),
          const ChampDef(nom: 'quantite', libelle: 'Quantité', type: TypeChamp.nombre, requis: true),
          const ChampDef(nom: 'observation', libelle: 'Posologie / observation', col: ColChamp.plein),
        ],
        valider: (v) {
          final p = produits.where((x) => '${x['id']}' == '${v['produitId']}').firstOrNull;
          final fiche = <String, Object?>{
            'date': c.aujourdhui.toIso8601String(),
            'service': '${v['service'] ?? ''}'.trim(),
            'prescripteur': '${v['prescripteur'] ?? ''}'.trim(),
            'observation': '${v['observation'] ?? ''}'.trim(),
            'admissionId': a['id'],
            'admissionReference': a['reference'] ?? a['id'],
            'patientId': a['patientId'],
            'patient': a['patient'],
            'patientCode': a['patientCode'],
            'visiteId': visite['id'],
            'lignes': [
              {'produitId': v['produitId'], 'produit': p?['designation'], 'quantite': num.tryParse('${v['quantite'] ?? ''}'.replaceAll(',', '.')) ?? 0}
            ],
            'statutDotation': 'en_attente',
            'demandePar': acteur(c).nom,
            'statut': 'actif',
          };
          try {
            stkControlerDotation(fiche, produits: produits, admissions: m.collection('admissions').actives);
          } on StkRefus catch (e) {
            return '${e.motif} ${e.geste} [${e.code}]';
          }
          m.collection('dotations').inserer(fiche, prefixe: 'DOT');
          ToastsSigh.afficher(ecran, 'Demande transmise à la pharmacie interne — en attente d’être servie.', type: TypeToast.succes);
          return null;
        });
  }

  static Map<String, Object?> initiales(Fiche? r, DateTime auj) => r != null
      ? {
          for (final k in ['admissionId', 'date', 'heure', 'type', 'visiteur', 'observation', 'codePrestation', 'tension', 'pouls', 'temperature', 'spo2']) k: r[k] ?? '',
          'proposerSortie': r['proposerSortie'] == true,
        }
      : {
          'date': '${auj.year.toString().padLeft(4, '0')}-${auj.month.toString().padLeft(2, '0')}-${auj.day.toString().padLeft(2, '0')}',
          'heure': '10:00',
          'type': 'Famille',
        };

  /// `transform` : le patient, son code et son lit viennent de l'admission choisie.
  static Fiche construire(Magasin m, Map<String, Object?> v, Fiche? r) {
    final a = m.collection('admissions').parId(v['admissionId']);
    return {
      if (r == null) 'statut': 'actif',
      ...v,
      if (a != null) ...{'patient': a['patient'], 'patientCode': a['patientCode'], 'lit': a['lit']},
    };
  }

  // Tout l'écran porte des données d'hospitalisation d'un patient : refusée la catégorie, il le dit au lieu de s'ouvrir (point unique `GardeSensible`).
  @override
  Widget build(BuildContext context) => GardeSensible(categorie: 'hospitalisation_soins', enfant: Builder(builder: _corps));

  Widget _corps(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('visitesHospi');
    return ListenableBuilder(
      listenable: col,
      builder: (context, _) {
        final rows = col.actives;
        final famille = rows.where((r) => r['type'] == 'Famille').length;
        final patients = {for (final r in rows) r['patientCode']}.length;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (!c.droit.editer && c.droit.voir)
            Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: NoteSigh(
                    'Lecture seule : le profil « ${c.role} » consulte cet écran sans pouvoir y écrire. Les droits se règlent dans la matrice des rôles.',
                    ton: TonSigh.attention)),
          KpiGrilleSigh(kpis: [
            KpiSigh(libelle: 'Visites enregistrées', valeur: nombre(rows.length), icone: LucideIcons.users, ton: TonSigh.navy),
            KpiSigh(libelle: 'Visites familiales', valeur: nombre(famille), icone: LucideIcons.heart, ton: TonSigh.succes),
            KpiSigh(
                libelle: 'Visites du personnel',
                valeur: nombre(rows.length - famille),
                icone: LucideIcons.stethoscope,
                ton: TonSigh.info),
            KpiSigh(libelle: 'Patients visités', valeur: nombre(patients), icone: LucideIcons.bedDouble, ton: TonSigh.neutre),
          ]),
          const SizedBox(height: 16),
          OngletsSigh(onglets: [
            OngletDef(
                id: 'liste',
                libelle: 'Toutes les visites',
                compte: rows.length,
                construire: (ctx) => RegistreFormulaire(
                      collection: col,
                      lignes: trierPar(rows, (r) => r['date'], descendant: true),
                      prefixe: 'VIS',
                      nomExport: 'visitesHospi',
                      messageVide: 'Aucune visite enregistrée.',
                      libelleRecherche: 'Rechercher une visite…',
                      taillePage: 15,
                      triInitial: 'date',
                      sensInitial: 'desc',
                      groupe: true,
                      piedFiche: true,
                      libelleNouveau: 'Nouveau',
                      titreCreation: 'Nouvelle visite',
                      toastCreation: 'Nouvelle visite créée.',
                      messageArchivage:
                          'L’enregistrement ne sera pas supprimé : il est archivé et reste consultable dans l’onglet « Archivés ». L’opération est journalisée et peut être annulée.',
                      filtres: [
                        FiltreTableau(
                            nom: 'type',
                            libelle: 'Type de visite',
                            options: [for (final t in types) OptionChamp(t)]),
                      ],
                      champs: (_) => champs(c.magasin),
                      initiales: (r) => initiales(r, c.aujourdhui),
                      construire: (v, r) => construire(c.magasin, v, r),
                      apresCreation: (r) => apresVisite(c, r),
                      actionsLigneSupp: (ctx, r) => [
                        if (c.droit.editer && c.magasin.collection('admissions').parId(r['admissionId'])?['statut'] == 'en_cours') ...[
                          BoutonIcone(icone: LucideIcons.pill, libelle: 'Prescrire à la pharmacie interne', onPressed: () => prescrirePharmacieInterne(ctx, c, r)),
                          BoutonIcone(
                              icone: LucideIcons.filePlus,
                              libelle: 'Ordonnance',
                              onPressed: () {
                                CsNav.retour = 'm3-visites-patients';
                                CsNav.patientCode = r['patientCode'] == null ? null : '${r['patientCode']}';
                                c.aller('m2-ordonnance-nouvelle');
                              }),
                        ],
                      ],
                      titreFiche: (r) => '${r['patient']}',
                      titreModification: (r) => '${r['id']}',
                      colonnes: _colonnes,
                      detail: (ctx, r) {
                        final a = c.magasin.collection('admissions').parId(r['admissionId']);
                        return DescListeSigh([
                          ('Date', dateTexte(r['date'])),
                          ('Heure', r['heure']),
                          ('Lit', r['lit']),
                          ('Patient', r['patient']),
                          ('Type', r['type']),
                          ('Visiteur', r['visiteur']),
                          ('Observation', r['observation']),
                          if ([for (final k in _constantes) if (vrai(r[k])) k].isNotEmpty)
                            ('Constantes', [
                              if (vrai(r['tension'])) 'TA ${r['tension']}',
                              if (vrai(r['pouls'])) 'pouls ${r['pouls']} bpm',
                              if (vrai(r['temperature'])) '${r['temperature']} °C',
                              if (vrai(r['spo2'])) 'SpO₂ ${r['spo2']} %',
                            ].join(' · ')),
                          if (r['proposerSortie'] == true) ('Sortie', 'Proposée à cette visite'),
                          ('Patient hospitalisé', a != null ? libelleAdmission(a) : null),
                        ]);
                      },
                    )),
            OngletDef(
                id: 'archives',
                libelle: 'Archivés',
                compte: col.archivees.length,
                construire: (ctx) => TableauSigh(
                      colonnes: _colonnes,
                      lignes: col.archivees,
                      taillePage: 15,
                      nomExport: 'visitesHospi',
                      triInitial: 'date',
                      sensInitial: 'desc',
                      libelleRecherche: 'Rechercher une visite…',
                      messageVide: 'Aucun enregistrement archivé.',
                      selectionnable: peutSuppressionDefinitive(c),
                      actionsGroupe: actionsGroupeSuppressionDefinitive(ctx, c, col),
                      actionsLigne: (_, f) => [
                        if (c.droit.annuler)
                          BoutonIcone(
                              icone: LucideIcons.archiveRestore,
                              libelle: 'Restaurer',
                              onPressed: () {
                                col.restaurer(f['id']);
                                ToastsSigh.afficher(context, 'Enregistrement restauré.', type: TypeToast.succes);
                              }),
                          if (peutSuppressionDefinitive(c)) boutonLigneSuppressionDefinitive(ctx, col, f),
                      ],
                    )),
          ]),
        ]);
      },
    );
  }

  static final List<ColonneTableau> _colonnes = [
    ColonneTableau(
        cle: 'date',
        libelle: 'Date',
        sansCoupure: true,
        texte: (r) => dateTexte(r['date']),
        rendu: (_, r) => Text(dateTexte(r['date']))),
    const ColonneTableau(cle: 'heure', libelle: 'Heure', sansCoupure: true),
    const ColonneTableau(cle: 'lit', libelle: 'Lit', sansCoupure: true),
    const ColonneTableau(cle: 'patient', libelle: 'Patient'),
    ColonneTableau(
        cle: 'type',
        libelle: 'Type',
        texte: (r) => '${r['type']}',
        rendu: (_, r) => BadgeSigh('${r['type']}', ton: r['type'] == 'Famille' ? TonSigh.succes : TonSigh.info)),
    const ColonneTableau(cle: 'visiteur', libelle: 'Visiteur'),
    ColonneTableau(
        cle: 'observation',
        libelle: 'Observation',
        texte: (r) => vrai(r['observation']) ? '${r['observation']}' : '—',
        rendu: (_, r) => Text(vrai(r['observation']) ? '${r['observation']}' : '—')),
  ];
}
