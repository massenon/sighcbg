import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/lecture_factures_poste.dart' show avecServiceDesLignes;
import '../../donnees/magasin.dart';
import '../../impression/piece.dart' show Signature;
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m2/cs_modale.dart' show modaleFormulaire;
import '../m2/img_commun.dart' show catalogueExamens, prixDepuisMagasin, nouvelIdImagerie;
import '../m3/hos_etat_lits_vue.dart' show marquerLitANettoyer, refusLitNonDisponible, etatDuLit;
import 'mat_commun.dart';
import 'mat_crud.dart';
import '../../donnees/registres_poste.dart';
import 'mat_registre_entete.dart' show enteteRegistre;

/// LES ÉCRANS DE LA SPÉCIFICATION MATERNITÉ (Direction, 08/12/2026) : hospitalisation maternité (grossesses pathologiques), suites de couches, registre des avortements, soins
/// après avortement (SAA), demande d'imagerie. Ils s'appuient sur l'EXISTANT : lits et admissions de l'Hospitalisation, circuit de l'imagerie (demande, facture, tâche de caisse,
/// notification, compte rendu), planification familiale, rendez-vous, registre SONU. Les règles sont dans `packages/domaine/lib/src/maternite/mat_specification.dart`.

const colSuitesCouches = 'suitesCouches';
const colAvortements = 'avortements';
const colSaa = 'soinsApresAvortement';
const colDemandesImagerieMaternite = 'demandesImagerieMaternite';

List<OptionChamp> _opts(List<({String code, String libelle})> l) => [for (final x in l) OptionChamp(x.code, x.libelle)];
String _lib(List<({String code, String libelle})> l, Object? code) => l.where((x) => x.code == '$code').map((x) => x.libelle).firstOrNull ?? '${code ?? ''}';
String _jour(DateTime d) => iso(d);
Object? _reglage(Magasin m, String cle, DateTime d) => reglageTexteA(m.collection(parCollectionParametres).toutes, cle, iso(d));

ColonneTableau _colPatient([String libelle = 'Patiente']) => ColonneTableau(
    cle: 'patient',
    libelle: libelle,
    texte: (r) => '${r['patient'] ?? ''} ${r['patientCode'] ?? ''}',
    rendu: (_, r) => matCelPatient('${r['patient'] ?? ''}', '${r['patientCode'] ?? ''}'));

KpiSigh _kpi(String l, String v, IconData i, TonSigh t, [String? indice]) => KpiSigh(libelle: l, valeur: v, icone: i, ton: t, indice: indice);

/// L'annulation des rendez-vous [ids] (statut « annule », motif) ; rend l'annulation globale.
VoidCallback _annulerRdv(Magasin m, List<String> ids, String motif) {
  final col = m.collection('rendezvous');
  final a = [for (final id in ids) col.mettreAJour(id, {'statut': 'annule', 'motifAnnulation': motif})];
  return () {
    for (final x in a.reversed) {
      x();
    }
  };
}

/// Un rendez-vous de suivi (CPN, CPoN) posé à la sortie.
Fiche _rdv(Fiche patiente, String date, String motif) => {
      'statut': 'planifiee',
      'patientId': patiente['patientId'] ?? patiente['id'],
      'patientCode': patiente['patientCode'] ?? patiente['code'],
      'patient': patiente['patient'] ?? '${patiente['nom'] ?? ''} ${patiente['prenom'] ?? ''}'.trim(),
      'date': date,
      'motif': motif,
      'service': matServiceMaternite,
    };

// =============================================================================================================================================
// 1. HOSPITALISATION MATERNITÉ (grossesses pathologiques)
// =============================================================================================================================================

/// Une admission de la maternité en hospitalisation PRÉNATALE (grossesse pathologique).
bool matEstHospitalisationPrenatale(Fiche a) => a['categorieMaternite'] == 'prenatal';

/// Le refus d'admettre (ou de déplacer) une patiente sur [lit] : lit occupé (refus nommé `LIT_OCCUPE`), lit non disponible (à nettoyer, hors service), patiente déjà hospitalisée.
String? matRefusLitMaternite(Magasin m, String lit, {Fiche? existante, Object? patientId}) {
  final actives = m.collection('admissions').actives;
  if (lit.trim().isEmpty) return 'LIT_REQUIS : aucun lit choisi. Choisir un lit libre.';
  final occupe = hosRefusAdmission(lit, existante, actives);
  if (occupe != null) return 'LIT_OCCUPE : $occupe Choisir un lit libre.';
  final dispo = refusLitNonDisponible(m, lit);
  if (dispo != null) return 'LIT_NON_DISPONIBLE : $dispo';
  if (existante == null && patientId != null && hosEnCours(actives).any((a) => '${a['patientId']}' == '$patientId')) {
    return 'PARTURIENTE_DEJA_HOSPITALISEE : la patiente a déjà un séjour en cours. Changer son lit depuis ce séjour.';
  }
  return null;
}

/// TRANSFÉRER EN SALLE DE TRAVAIL (critère de recette) : le séjour prénatal se clôt (`modeSortie` « transfert_salle_travail »), le lit est LIBÉRÉ (à désinfecter, tâche de
/// bionettoyage) et le PARTOGRAMME naît pré-rempli (patiente, heure, séjour d'origine ; l'accoucheur se complète). Rend l'annulation, le message et le partogramme.
({VoidCallback annuler, String message, Fiche partogramme}) matTransfererSalleTravail(ContexteEcran c, Fiche a) {
  final m = c.magasin;
  final parto = m.collection('partogrammes');
  final p = matPartogrammeDepuisHospitalisation(a, maintenant: c.aujourdhui);
  final ins = parto.inserer({
    'statut': 'actif',
    'patientId': p['patientId'],
    'patientCode': p['patientCode'],
    'patient': p['patient'],
    'debut': c.aujourdhui.toUtc().toIso8601String(),
    'reference': numeroSuivant('maternite.partogrammes', date: c.aujourdhui.toIso8601String(), existants: parto.toutes),
    'mesures': <Object?>[],
    'clos': false,
    'aCompleter': true,
    'admissionOrigineId': a['id'],
    'origine': p['origine'],
  }, prefixe: 'PAR');
  final annulerAdm = m.collection('admissions').mettreAJour(a['id'], {'statut': 'sortie', 'dateSortie': _jour(c.aujourdhui), 'modeSortie': 'transfert_salle_travail', 'partogrammeId': ins.fiche['id']});
  final annulerLit = marquerLitANettoyer(c, a['lit'], admissionId: a['id'], cause: 'transfert');
  m.journaliser('Transfert en salle de travail', 'M4', 'Admission', '${a['reference']}', {'statut': 'en_cours'}, {'partogramme': ins.fiche['reference']});
  return (
    annuler: () {
      annulerLit?.call();
      annulerAdm();
      ins.annuler();
    },
    message: 'Transférée en salle de travail : lit ${a['lit']} libéré (à désinfecter), partogramme ${ins.fiche['reference']} ouvert.',
    partogramme: ins.fiche,
  );
}

class EcranHospitalisationMaternite extends StatelessWidget with EcranMaquette {
  const EcranHospitalisationMaternite({super.key});
  @override
  String get titre => 'Hospitalisation maternité (grossesses pathologiques)';
  @override
  String get description =>
      'Plan et occupation des lits de la maternité, pancarte quotidienne, plan de soins, transfert en salle de travail et sortie avec rendez-vous de CPN — sur les lits et les admissions de l’Hospitalisation.';
  @override
  String get regle =>
      'Un lit occupé ne s’attribue pas à une deuxième patiente (refus LIT_OCCUPE). Le transfert en salle de travail libère le lit prénatal (à désinfecter) et ouvre le partogramme pré-rempli. Le plan de soins passe par les prescriptions et la pharmacie existantes : aucune dose n’est proposée d’avance. La facture du séjour s’établit à « Sorties d’hospitalisation ».';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final admissions = m.collection('admissions');
    String statut(Fiche a) => a['statut'] == 'en_cours' ? 'en_cours' : (a['modeSortie'] == 'transfert_salle_travail' ? 'transferee' : 'sortie');
    const libStatut = {'en_cours': 'Hospitalisée', 'transferee': 'En salle de travail', 'sortie': 'Sortie'};

    Widget plan(BuildContext ctx) {
      final adm = admissions.actives;
      final lits = [for (final l in hosTousLits()) if (matLitDeMaternite(aile: l.chambre.aile)) l];
      if (lits.isEmpty) return matNote('La carte des chambres ne nomme aucun lit de maternité : tous les lits libres de la clinique sont proposés à l’admission.');
      return CarteSigh(
          titre: 'Plan des lits de la maternité',
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final l in lits)
              Builder(builder: (_) {
                final o = hosLitOccupePar(l.label, adm);
                final e = etatDuLit(m, l.label);
                final (txt, ton) = o != null
                    ? ('Occupé — ${o['patient'] ?? ''}${matVrai(o['termeSA']) ? ' · ${o['termeSA']} SA' : ''}', TonSigh.danger)
                    : (e.code == hosLitANettoyer ? ('À désinfecter', TonSigh.attention) : (e.code == hosLitHorsService ? ('Hors service', TonSigh.neutre) : ('Libre', TonSigh.succes)));
                return BadgeSigh('${l.chambre.aile} · ${l.label} : $txt', ton: ton, key: Key('matlit:${l.label}'));
              }),
          ]));
    }

    Future<void> changerLit(BuildContext ctx, Fiche a) => modaleFormulaire(ctx,
        titre: 'Attribuer / changer de lit',
        sousTitre: '${a['patient']} — lit actuel ${a['lit']}',
        champs: [ChampDef(nom: 'lit', libelle: 'Nouveau lit', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: matOptionsLitsMaternite(m))],
        libelleOk: 'Changer de lit',
        valider: (v) {
          final lit = '${v['lit']}';
          final refus = matRefusLitMaternite(m, lit, existante: a);
          if (refus != null) return refus;
          final ancien = '${a['lit']}';
          final chambre = hosTousLits().where((l) => l.label == lit).firstOrNull;
          admissions.mettreAJour(a['id'], {'lit': lit, if (chambre != null) 'chambre': chambre.chambre.code, if (chambre != null) 'typeChambre': chambre.chambre.type});
          marquerLitANettoyer(c, ancien, admissionId: a['id'], cause: 'transfert');
          m.journaliser('Changement de lit (maternité)', 'M4', 'Admission', '${a['reference']}', {'lit': ancien}, {'lit': lit});
          return null;
        });

    Future<void> pancarte(BuildContext ctx, Fiche a) => modaleFormulaire(ctx,
        titre: 'Ajouter une constante à la pancarte',
        sousTitre: '${a['patient']} — lit ${a['lit']}',
        champs: const [
          ChampDef(nom: 'tas', libelle: 'TA systolique (mmHg)', type: TypeChamp.nombre),
          ChampDef(nom: 'tad', libelle: 'TA diastolique (mmHg)', type: TypeChamp.nombre),
          ChampDef(nom: 'temperature', libelle: 'Température (°C)', type: TypeChamp.nombre),
          ChampDef(nom: 'pouls', libelle: 'Pouls (/min)', type: TypeChamp.nombre),
          ChampDef(nom: 'proteinurie', libelle: 'Protéinurie (bandelette)', indicatif: 'négative, +, ++…'),
          ChampDef(nom: 'maf', libelle: 'Mouvements actifs fœtaux (MAF)', indicatif: 'perçus / diminués / absents'),
          ChampDef(nom: 'bdcf', libelle: 'BDCF (/min)', type: TypeChamp.nombre),
          ChampDef(nom: 'soin', libelle: 'Soin réalisé', col: ColChamp.plein),
        ],
        libelleOk: 'Ajouter',
        valider: (v) {
          final l = [...((a['pancarte'] as List?) ?? const []), {...v, 'dateHeure': c.aujourdhui.toIso8601String(), 'par': acteur(c).nom}];
          admissions.mettreAJour(a['id'], {'pancarte': l});
          return null;
        });

    void transferer(BuildContext ctx, Fiche a) {
      final r = matTransfererSalleTravail(c, a);
      ToastsSigh.afficher(ctx, r.message, type: TypeToast.succes, annuler: r.annuler);
    }

    Future<void> sortie(BuildContext ctx, Fiche a) => modaleFormulaire(ctx,
        titre: 'Autoriser la sortie',
        sousTitre: '${a['patient']} — le rendez-vous de CPN est posé à l’agenda ; la facture du séjour s’établit à « Sorties d’hospitalisation ».',
        champs: const [
          ChampDef(nom: 'rdvCpn', libelle: 'Rendez-vous de CPN', type: TypeChamp.date, requis: true),
          ChampDef(nom: 'consignes', libelle: 'Consignes de sortie', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
        ],
        libelleOk: 'Autoriser la sortie',
        valider: (v) {
          final r = m.collection('rendezvous').inserer(_rdv(a, '${v['rdvCpn']}', 'CPN — suivi après hospitalisation'), prefixe: 'RDV');
          admissions.mettreAJour(a['id'], {'sortieAutorisee': true, 'sortieAutoriseeLe': c.aujourdhui.toIso8601String(), 'sortieAutoriseePar': acteur(c).nom, 'rdvCpnId': r.fiche['id'], 'consignesSortie': v['consignes'], 'consignesSortieRiche': '${v['consignesRiche'] ?? ''}'});
          return null;
        });

    return CrudMat(
      collection: admissions,
      entite: 'hospitalisation',
      entiteP: 'hospitalisations',
      prefixeId: 'ADM',
      triInitial: 'dateEntree',
      sensInitial: 'desc',
      plageChamp: 'dateEntree',
      filtreBase: matEstHospitalisationPrenatale,
      colonnes: [
        ColonneTableau(cle: 'reference', libelle: 'N°', texte: (r) => '${r['reference'] ?? ''}', rendu: (_, r) => matRef(r['reference'])),
        _colPatient(),
        ColonneTableau(cle: 'lit', libelle: 'Lit', texte: (r) => '${r['lit'] ?? ''}'),
        ColonneTableau(cle: 'motifHospitalisation', libelle: 'Motif', texte: (r) => _lib(matMotifsHospitalisation, r['motifHospitalisation'])),
        ColonneTableau(
            cle: 'gravite',
            libelle: 'Gravité',
            texte: (r) => _lib(matGravites, r['gravite']),
            rendu: (_, r) => r['gravite'] == 'severe' ? const BadgeSigh('Sévère', ton: TonSigh.danger) : BadgeSigh(_lib(matGravites, r['gravite']), ton: TonSigh.attention)),
        ColonneTableau(cle: 'termeSA', libelle: 'SA', texte: (r) => matTexteNombre(r['termeSA'])),
        ColonneTableau(cle: 'medecinResponsable', libelle: 'Responsable', texte: (r) => '${r['medecinResponsable'] ?? ''}'),
        ColonneTableau(cle: 'etat', libelle: 'Statut', valeur: statut, texte: (r) => libStatut[statut(r)]!, rendu: (_, r) => BadgeSigh(libStatut[statut(r)]!, ton: statut(r) == 'en_cours' ? TonSigh.info : TonSigh.neutre)),
      ],
      champs: (mm) => [
        ChampDef(nom: 'patientCode', libelle: 'Patiente', type: TypeChamp.select, requis: true, options: matOptionsFemmes(mm), col: ColChamp.plein, creation: matCreationPatiente),
        ChampDef(nom: 'lit', libelle: 'Lit (plan des lits de l’Hospitalisation)', type: TypeChamp.select, requis: true, options: matOptionsLitsMaternite(mm)),
        const ChampDef(nom: 'dateEntree', libelle: 'Date d’entrée', type: TypeChamp.date, requis: true),
        ChampDef(nom: 'motifHospitalisation', libelle: 'Motif', type: TypeChamp.select, requis: true, sansPreselection: true, options: _opts(matMotifsHospitalisation)),
        ChampDef(nom: 'gravite', libelle: 'Gravité', type: TypeChamp.select, requis: true, sansPreselection: true, options: _opts(matGravites)),
        const ChampDef(nom: 'termeSA', libelle: 'Terme (SA)', type: TypeChamp.nombre),
        ChampDef(nom: 'medecinResponsable', libelle: 'Responsable (RH)', type: TypeChamp.select, requis: true, options: matSagesFemmes(mm)),
        const ChampDef(nom: 'diagnosticEntree', libelle: 'Diagnostic d’entrée', col: ColChamp.plein),
      ],
      valeursInitiales: () => {'dateEntree': _jour(c.aujourdhui)},
      refuserFiche: (v, e) {
        final p = matPatientDe(m, v['patientCode']);
        return matRefusLitMaternite(m, '${v['lit'] ?? ''}', existante: e, patientId: p?['id']);
      },
      transformer: (ctx, v) => matSansNuls(hosConstruireAdmission({
            ...v,
            'termeSA': matNombreSaisi(v['termeSA']),
            'service': matServiceMaternite,
            'origine': 'maternite',
            'categorieMaternite': 'prenatal',
            'priseEnCharge': 'plus_8h',
            '_creePar': acteur(c).nom,
          }, null, m.collection('patients').actives, admissions.toutes)),
      transformerExistante: (ctx, v, e) => matSansNuls(hosConstruireAdmission({...v, 'termeSA': matNombreSaisi(v['termeSA'])}, e, m.collection('patients').actives, admissions.toutes)),
      filtres: [
        FiltreTableau(nom: 'statut', libelle: 'Statut lit / séjour', options: [for (final e in libStatut.entries) OptionChamp(e.key, e.value)], correspond: (r, v) => statut(r) == v),
        FiltreTableau(nom: 'motifHospitalisation', libelle: 'Motif', options: _opts(matMotifsHospitalisation)),
        FiltreTableau(nom: 'gravite', libelle: 'Gravité', options: _opts(matGravites)),
        FiltreTableau(nom: 'medecinResponsable', libelle: 'Responsable', options: matSagesFemmes(m)),
        FiltreTableau(nom: 'chambre', libelle: 'Salle', options: [for (final ch in {for (final l in hosTousLits()) if (matLitDeMaternite(aile: l.chambre.aile)) l.chambre.code}) OptionChamp(ch)]),
      ],
      kpis: (ctx, rows) {
        final lits = [for (final l in hosTousLits()) if (matLitDeMaternite(aile: l.chambre.aile)) l.label];
        final adm = admissions.actives;
        final occ = lits.where((l) => hosLitOccupePar(l, adm) != null).length;
        final aNettoyer = lits.where((l) => hosLitOccupePar(l, adm) == null && etatDuLit(m, l).code == hosLitANettoyer).length;
        return [
          _kpi('Hospitalisées', matNombre(rows.where((r) => r['statut'] == 'en_cours').length), LucideIcons.bedDouble, TonSigh.navy),
          _kpi('Lits libres', matNombre(lits.length - occ - aNettoyer), LucideIcons.circleCheck, TonSigh.succes),
          _kpi('Lits occupés', matNombre(occ), LucideIcons.bed, TonSigh.attention),
          _kpi('À désinfecter', matNombre(aNettoyer), LucideIcons.sprayCan, TonSigh.info),
        ];
      },
      intro: plan,
      actionsSup: (ctx, r) => [
        if (c.droit.editer && r['statut'] == 'en_cours') ...[
          BoutonIcone(key: Key('hospmat:lit:${r['id']}'), icone: LucideIcons.arrowLeftRight, libelle: 'Attribuer / changer de lit', onPressed: () => changerLit(ctx, r)),
          BoutonIcone(key: Key('hospmat:pancarte:${r['id']}'), icone: LucideIcons.activity, libelle: 'Ajouter constante / soin', onPressed: () => pancarte(ctx, r)),
          BoutonIcone(key: Key('hospmat:soins:${r['id']}'), icone: LucideIcons.pill, libelle: 'Plan de soins (prescriptions et pharmacie)', onPressed: () => c.aller('m3-soins')),
          BoutonIcone(key: Key('hospmat:transfert:${r['id']}'), icone: LucideIcons.baby, libelle: 'Transférer en salle de travail', onPressed: () => transferer(ctx, r)),
          if (r['sortieAutorisee'] != true)
            BoutonIcone(key: Key('hospmat:sortie:${r['id']}'), icone: LucideIcons.logOut, libelle: 'Autoriser la sortie (avec RDV CPN)', onPressed: () => sortie(ctx, r)),
        ],
      ],
      detail: (ctx, r) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DescListeSigh([
          ('Patiente', '${r['patient']} — ${r['patientCode']}'),
          ('Lit', '${r['lit'] ?? '—'}'),
          ('Motif', _lib(matMotifsHospitalisation, r['motifHospitalisation'])),
          ('Gravité', _lib(matGravites, r['gravite'])),
          ('Terme', matVrai(r['termeSA']) ? '${matTexteNombre(r['termeSA'])} SA' : '—'),
          ('Responsable', '${r['medecinResponsable'] ?? '—'}'),
          ('Sortie', r['sortieAutorisee'] == true ? 'Autorisée — facture à « Sorties d’hospitalisation »' : '—'),
        ]),
        const SizedBox(height: 12),
        CarteSigh(
            titre: 'Pancarte de surveillance',
            child: ((r['pancarte'] as List?) ?? const []).isEmpty
                ? const VideSigh('Aucune constante saisie.', icone: LucideIcons.activity)
                : MiniTableauSigh(colonnes: [
                    ColonneMini('Date', (x) => matDateHeure(x['dateHeure'])),
                    ColonneMini('TA', (x) => '${matOuTiret(x['tas'])}/${matOuTiret(x['tad'])}'),
                    ColonneMini('T°', (x) => matOuTiret(x['temperature'])),
                    ColonneMini('Pouls', (x) => matOuTiret(x['pouls'])),
                    ColonneMini('Protéinurie', (x) => matOuTiret(x['proteinurie'])),
                    ColonneMini('MAF', (x) => matOuTiret(x['maf'])),
                    ColonneMini('BDCF', (x) => matOuTiret(x['bdcf'])),
                    ColonneMini('Soin', (x) => matOuTiret(x['soin'])),
                  ], lignes: [for (final x in (r['pancarte'] as List)) (x as Map).cast<String, Object?>()])),
      ]),
    );
  }
}

// =============================================================================================================================================
// 2. SUITES DE COUCHES
// =============================================================================================================================================

/// L'ENTRÉE AUTOMATIQUE en suites de couches à l'enregistrement d'un accouchement (spécification du 08/12/2026) : mode, heure, pertes, groupe de la mère, sortie prévue par
/// la durée paramétrée (voie basse en heures, césarienne en jours ; propositions à valider). Rend l'annulation.
VoidCallback? matOuvrirSuitesCouches(ContexteEcran c, Fiche acc) {
  final m = c.magasin;
  final col = m.collection(colSuitesCouches);
  if (col.actives.any((s) => s['accouchementId'] == acc['id'])) return null;
  final entree = DateTime.tryParse('${acc['dateHeure'] ?? ''}') ?? c.aujourdhui;
  final ces = acc['voie'] == 'Césarienne';
  final p = matPatientDe(m, acc['patientCode']) ?? m.collection('patients').parId(acc['patientId']);
  final duree = ces
      ? Duration(days: matParametreSpecification(_reglage(m, cleMatSuitesCesarienneJours, c.aujourdhui), cleMatSuitesCesarienneJours) ?? 0)
      : Duration(hours: matParametreSpecification(_reglage(m, cleMatSuitesVoieBasseHeures, c.aujourdhui), cleMatSuitesVoieBasseHeures) ?? 0);
  final ins = col.inserer({
    'statut': 'actif',
    'etat': 'en_cours',
    'accouchementId': acc['id'],
    'accouchementRef': acc['reference'],
    'patientId': acc['patientId'],
    'patientCode': acc['patientCode'],
    'patient': acc['patient'],
    'entree': entree.toIso8601String(),
    'voie': acc['voie'] ?? acc['type'],
    'type': acc['type'],
    if (matVrai(acc['quantiteSang'])) 'pertes': acc['quantiteSang'],
    if (p?['groupeSanguin'] != null) 'groupeSanguin': p!['groupeSanguin'],
    'sortiePrevue': iso(entree.add(duree)),
    'surveillances': <Object?>[],
  }, prefixe: 'SDC');
  return ins.annuler;
}

/// Les nouveau-nés VIVANTS de l'accouchement sans aucun vaccin de naissance tracé (VPO0, BCG, hépatite B J0).
List<Fiche> matBebesSansVaccins(Magasin m, Object? accouchementId) => [
      for (final n in m.collection('naissances').actives)
        if (n['accouchementId'] == accouchementId && n['vivant'] != false && !matVrai(n['vpo0']) && !matVrai(n['bcg']) && !matVrai(n['hepB0'])) n
    ];

List<Map<String, Object?>> _surveillances(Fiche r) => [for (final x in ((r['surveillances'] as List?) ?? const [])) (x as Map).cast<String, Object?>()];

/// Les constantes CRITIQUES (niveau « critique » des bornes vitales EN VIGUEUR, jamais un seuil écrit ici) des surveillances sans avis médical tracé.
List<String> matCritiquesSansAvis(Magasin m, Fiche r, DateTime auj) {
  final bornes = _reglage(m, cleBornesVitales, auj);
  return [
    for (final s in _surveillances(r))
      if (!matVrai(s['avisMedical']))
        for (final a in patAnomaliesVitales(s, bornes, patient: matPatientDe(m, r['patientCode']), jour: DateTime.tryParse('${s['dateHeure'] ?? ''}')))
          // La FIÈVRE (borne de température des bornes vitales, 38 °C par défaut, Direction 09/12/2026) bloque dès l'alerte ; les autres constantes au niveau critique.
          if (a.niveau == patNiveauCritique || a.cle == 'temperature') a.cle == 'temperature' && a.niveau != patNiveauCritique ? 'fièvre' : a.libelle
  ];
}

/// La FIÈVRE d'une surveillance lue sur la borne de température EN VIGUEUR (jamais un seuil écrit ici).
bool matFievre(Magasin m, Map<String, Object?> surveillance, DateTime auj) =>
    patAnomaliesVitales(surveillance, _reglage(m, cleBornesVitales, auj), jour: auj).any((a) => a.cle == 'temperature');

/// Le seuil de faible poids EN VIGUEUR (grammes, 2 500 par défaut, Direction 09/12/2026).
int? matSeuilFaiblePoids(Magasin m, DateTime auj) => matParametreSpecification(_reglage(m, cleMatFaiblePoidsG, auj), cleMatFaiblePoidsG);

/// Le N° d'ordre annuel d'une naissance (Direction, 09/12/2026) : format réglé, rang de l'année de la naissance, archivés compris.
/// Poste RATTACHÉ (10/12/2026) : numéro PROVISOIRE, la mère attribue le rang définitif (deux postes hors ligne ne produisent jamais le même N° d'ordre ; `RegistresPoste`).
Map<String, Object?> matNumeroOrdreNaissancePoste(Magasin m, Object? dateHeure, DateTime auj) {
  final d = DateTime.tryParse('${dateHeure ?? ''}') ?? auj;
  final format = matParametreTexte(_reglage(m, cleMatFormatNumeroNaissance, auj), cleMatFormatNumeroNaissance);
  return RegistresPoste.ordreNaissance(m, format: format, date: d, historique: () {
    final n = matNumeroNaissance(m.collection('naissances').toutes, d, format: format);
    return {'numeroOrdre': n.numero, 'rangOrdre': n.rang, 'anneeOrdre': n.annee};
  });
}

/// LA FICHE SONU PRÉREMPLIE d'un accouchement (césarienne, ou pertes au-delà du seuil réglé) : « à compléter » par la sage-femme. Rend l'annulation et le message.
({VoidCallback? annuler, String? message}) matSonuPrerempli(ContexteEcran c, Fiche acc) {
  final m = c.magasin;
  final p = matSonuDepuisAccouchement(acc, seuilHemorragieMl: matParametreSpecification(_reglage(m, cleMatSeuilHemorragieMl, c.aujourdhui), cleMatSeuilHemorragieMl));
  if (p == null) return (annuler: null, message: null);
  final col = m.collection('registreSONU');
  if (col.actives.any((s) => s['accouchementId'] == acc['id'])) return (annuler: null, message: null);
  final ins = col.inserer({
    'statut': 'actif',
    ...matSansNuls(p),
    // Poste rattaché : référence provisoire, la mère attribue le rang définitif (10/12/2026, `RegistresPoste`).
    'reference': RegistresPoste.reference(m, 'maternite.sonu', date: '${acc['dateHeure'] ?? c.aujourdhui.toIso8601String()}',
        historique: () => numeroSuivant('maternite.sonu', date: '${acc['dateHeure'] ?? c.aujourdhui.toIso8601String()}', existants: col.toutes)),
    '_creePar': acteur(c).nom,
  }, prefixe: 'SON');
  return (annuler: ins.annuler, message: 'fiche SONU ${ins.fiche['reference']} préremplie (${p['origine']}), à compléter');
}

/// Le refus du BON DE SORTIE des suites de couches (critère de recette), ou `null`.
RefusHosMat? matRefusBonSortie(Magasin m, Fiche r, DateTime auj) => matRefusBonSortieSuites(
    bebeSansVaccins: matBebesSansVaccins(m, r['accouchementId']).isNotEmpty,
    critiquesSansAvis: matCritiquesSansAvis(m, r, auj),
    sansBebe: !m.collection('naissances').actives.any((n) => n['accouchementId'] == r['accouchementId']));

class EcranSuitesCouches extends StatelessWidget with EcranMaquette {
  const EcranSuitesCouches({super.key});
  @override
  String get titre => 'Suites de couches';
  @override
  String get description =>
      'Post-partum immédiat jusqu’à la sortie : synthèse de l’accouchement, surveillance maternelle, suivi mère-enfant, bon de sortie avec ordonnance et rendez-vous de CPoN 1.';
  @override
  String get regle =>
      'L’entrée est automatique à l’enregistrement d’un accouchement. Le bon de sortie est bloqué si le nouveau-né n’a pas ses vaccins de naissance, ou si une constante critique (bornes vitales en vigueur) est enregistrée sans avis médical tracé. Durées de séjour : paramètres proposés, à valider.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colSuitesCouches);
    List<Map<String, Object?>> surv(Fiche r) => _surveillances(r);
    List<String> critiquesSansAvis(Fiche r) => matCritiquesSansAvis(m, r, c.aujourdhui);
    List<String> alertes(Fiche r) => {for (final s in surv(r)) ...matAlertesPostPartum(s)}.toList();
    String tranche(Fiche r) => matTrancheSejourSuites(DateTime.tryParse('${r['entree'] ?? ''}') ?? c.aujourdhui, c.aujourdhui);

    Future<void> saisir(BuildContext ctx, Fiche r) => modaleFormulaire(ctx,
        titre: 'Saisir une surveillance',
        sousTitre: '${r['patient']} — accouchement ${r['accouchementRef'] ?? ''}',
        champs: const [
          ChampDef.section('Mère'),
          ChampDef(nom: 'tas', libelle: 'TA systolique (mmHg)', type: TypeChamp.nombre),
          ChampDef(nom: 'tad', libelle: 'TA diastolique (mmHg)', type: TypeChamp.nombre),
          ChampDef(nom: 'pouls', libelle: 'Pouls (/min)', type: TypeChamp.nombre),
          ChampDef(nom: 'temperature', libelle: 'Température (°C)', type: TypeChamp.nombre),
          ChampDef(nom: 'globe', libelle: 'Globe utérin', indicatif: 'formé / mou'),
          ChampDef(nom: 'lochies', libelle: 'Lochies'),
          ChampDef(nom: 'perinee', libelle: 'Périnée / pansement'),
          ChampDef(nom: 'transit', libelle: 'Transit / miction'),
          ChampDef(nom: 'monteeLaiteuse', libelle: 'Montée laiteuse'),
          ChampDef.section('Mère-enfant'),
          ChampDef(nom: 'miseAuSein', libelle: 'Mise au sein', type: TypeChamp.case_),
          ChampDef(nom: 'soinsBebe', libelle: 'Soins du bébé', col: ColChamp.plein),
          ChampDef.section('Alertes post-partum'),
          ChampDef(nom: 'alerteFievre', libelle: 'Fièvre', type: TypeChamp.case_, col: ColChamp.tiers),
          ChampDef(nom: 'alerteSaignement', libelle: 'Saignement', type: TypeChamp.case_, col: ColChamp.tiers),
          ChampDef(nom: 'alerteHta', libelle: 'HTA', type: TypeChamp.case_, col: ColChamp.tiers),
          ChampDef(nom: 'avisMedical', libelle: 'Avis médical tracé (médecin et conduite)', col: ColChamp.plein),
        ],
        libelleOk: 'Enregistrer',
        valider: (v) {
          // L'alerte de FIÈVRE se pose d'elle-même quand la température passe la borne en vigueur (Direction, 09/12/2026).
          final s = {...v, 'dateHeure': c.aujourdhui.toIso8601String(), 'par': acteur(c).nom};
          if (matFievre(m, s, c.aujourdhui)) s['alerteFievre'] = true;
          col.mettreAJour(r['id'], {'surveillances': [...surv(r), s]});
          return null;
        });

    Future<void> bonSortie(BuildContext ctx, Fiche r) async {
      final refus = matRefusBonSortie(m, r, c.aujourdhui);
      if (refus != null) {
        ToastsSigh.afficher(ctx, refus.motif, type: TypeToast.erreur, detail: '${refus.code} — ${refus.geste}', duree: const Duration(seconds: 10));
        return;
      }
      await modaleFormulaire(ctx,
          titre: 'Valider le bon de sortie',
          sousTitre: '${r['patient']} — ordonnance de sortie et rendez-vous de CPoN 1',
          champs: const [
            ChampDef(nom: 'ordonnance', libelle: 'Ordonnance de sortie', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 3, col: ColChamp.plein),
            ChampDef(nom: 'rdvCpon', libelle: 'Rendez-vous de CPoN 1', type: TypeChamp.date, requis: true),
          ],
          libelleOk: 'Valider la sortie',
          valider: (v) {
            final rdv = m.collection('rendezvous').inserer(_rdv(r, '${v['rdvCpon']}', 'CPoN 1'), prefixe: 'RDV');
            col.mettreAJour(r['id'], {'etat': 'sortie', 'sortieLe': c.aujourdhui.toIso8601String(), 'sortiePar': acteur(c).nom, 'ordonnanceSortie': v['ordonnance'], 'ordonnanceSortieRiche': '${v['ordonnanceRiche'] ?? ''}','rdvCponId': rdv.fiche['id']});
            m.journaliser('Bon de sortie des suites de couches', 'M4', 'Suites de couches', '${r['patientCode']}', null, {'rdvCpon': v['rdvCpon']});
            return null;
          });
    }

    return CrudMat(
      collection: col,
      entite: 'séjour de suites de couches',
      entiteP: 'séjours de suites de couches',
      prefixeId: 'SDC',
      triInitial: 'entree',
      sensInitial: 'desc',
      colonnes: [
        _colPatient('Accouchée'),
        ColonneTableau(cle: 'entree', libelle: 'Accouchement', texte: (r) => '${r['voie'] ?? ''} · ${matDateHeure(r['entree'])}'),
        ColonneTableau(cle: 'pertes', libelle: 'Pertes (ml)', texte: (r) => matOuTiret(r['pertes'])),
        ColonneTableau(cle: 'groupeSanguin', libelle: 'Groupe', texte: (r) => matOuTiret(r['groupeSanguin'])),
        ColonneTableau(cle: 'duree', libelle: 'Séjour', valeur: tranche, texte: tranche),
        ColonneTableau(cle: 'sortiePrevue', libelle: 'Sortie prévue', texte: (r) => matDateFR(r['sortiePrevue'])),
        ColonneTableau(
            cle: 'alertes',
            libelle: 'Alertes',
            texte: (r) => alertes(r).join(', '),
            rendu: (_, r) {
              final a = [...alertes(r), ...critiquesSansAvis(r).map((x) => '$x (critique)')];
              return a.isEmpty ? matMuet('—') : matBadges([for (final x in a) (x, TonSigh.danger)]);
            }),
        ColonneTableau(cle: 'etat', libelle: 'État', texte: (r) => r['etat'] == 'sortie' ? 'Sortie' : 'En cours', rendu: (_, r) => BadgeSigh(r['etat'] == 'sortie' ? 'Sortie' : 'En cours', ton: r['etat'] == 'sortie' ? TonSigh.neutre : TonSigh.info)),
      ],
      champs: (mm) => [
        ChampDef(nom: 'accouchementId', libelle: 'Accouchement', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [
          for (final a in mm.collection('accouchements').actives)
            if (!mm.collection(colSuitesCouches).actives.any((s) => s['accouchementId'] == a['id'])) OptionChamp('${a['id']}', '${a['reference'] ?? ''} — ${a['patient'] ?? ''} — ${matDateHeure(a['dateHeure'])}')
        ]),
      ],
      valeursInitiales: () => {},
      refuserFiche: (v, e) => e == null && col.actives.any((s) => s['accouchementId'] == v['accouchementId']) ? 'SEJOUR_DEJA_OUVERT : ce séjour existe déjà.' : null,
      transformer: (ctx, v) {
        // La saisie manuelle (accouchement d'avant cette version) suit la même construction que l'entrée automatique.
        final a = m.collection('accouchements').parId(v['accouchementId']) ?? const <String, Object?>{};
        final entree = DateTime.tryParse('${a['dateHeure'] ?? ''}') ?? c.aujourdhui;
        final ces = a['voie'] == 'Césarienne';
        final duree = ces
            ? Duration(days: matParametreSpecification(_reglage(m, cleMatSuitesCesarienneJours, c.aujourdhui), cleMatSuitesCesarienneJours) ?? 0)
            : Duration(hours: matParametreSpecification(_reglage(m, cleMatSuitesVoieBasseHeures, c.aujourdhui), cleMatSuitesVoieBasseHeures) ?? 0);
        return matSansNuls({
          'etat': 'en_cours',
          'accouchementId': a['id'],
          'accouchementRef': a['reference'],
          'patientId': a['patientId'],
          'patientCode': a['patientCode'],
          'patient': a['patient'],
          'entree': entree.toIso8601String(),
          'voie': a['voie'] ?? a['type'],
          'type': a['type'],
          'pertes': a['quantiteSang'],
          'groupeSanguin': matPatientDe(m, a['patientCode'])?['groupeSanguin'],
          'sortiePrevue': iso(entree.add(duree)),
          'surveillances': <Object?>[],
        });
      },
      filtres: [
        FiltreTableau(nom: 'voie', libelle: 'Type d’accouchement', options: const [OptionChamp('Voie basse'), OptionChamp('Césarienne')]),
        FiltreTableau(nom: 'duree', libelle: 'Durée de séjour', options: const [OptionChamp('<24h', 'Moins de 24 h'), OptionChamp('24-48h', '24 à 48 h'), OptionChamp('48-72h', '48 à 72 h'), OptionChamp('>72h', 'Plus de 72 h')], correspond: (r, v) => tranche(r) == v),
        FiltreTableau(nom: 'alerte', libelle: 'Alerte post-partum', options: const [OptionChamp('fièvre', 'Fièvre'), OptionChamp('saignement', 'Saignement'), OptionChamp('HTA', 'HTA')], correspond: (r, v) => alertes(r).contains(v)),
        FiltreTableau(nom: 'sortieJour', libelle: 'Sortie prévue', options: const [OptionChamp('oui', 'Aujourd’hui')], correspond: (r, v) => '${r['sortiePrevue'] ?? ''}'.startsWith(iso(c.aujourdhui)) && r['etat'] != 'sortie'),
      ],
      kpis: (ctx, rows) => [
        _kpi('En suites de couches', matNombre(rows.where((r) => r['etat'] != 'sortie').length), LucideIcons.heartHandshake, TonSigh.navy),
        _kpi('Sorties prévues aujourd’hui', matNombre(rows.where((r) => r['etat'] != 'sortie' && '${r['sortiePrevue'] ?? ''}'.startsWith(iso(c.aujourdhui))).length), LucideIcons.logOut, TonSigh.info),
        _kpi('Alertes post-partum', matNombre(rows.where((r) => r['etat'] != 'sortie' && (alertes(r).isNotEmpty || critiquesSansAvis(r).isNotEmpty)).length), LucideIcons.triangleAlert, TonSigh.danger),
        _kpi('Césariennes', matNombre(rows.where((r) => r['voie'] == 'Césarienne').length), LucideIcons.scissors, TonSigh.attention),
      ],
      intro: (ctx) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: matMuet(
              'Durées de séjour proposées, à valider : ${matParametreSpecification(_reglage(m, cleMatSuitesVoieBasseHeures, c.aujourdhui), cleMatSuitesVoieBasseHeures)} h après voie basse, ${matParametreSpecification(_reglage(m, cleMatSuitesCesarienneJours, c.aujourdhui), cleMatSuitesCesarienneJours)} j après césarienne. Fièvre : borne de température des bornes vitales (38 °C par défaut, à valider par le médecin chef) ; elle bloque le bon de sortie sans avis médical tracé.')),
      actionsSup: (ctx, r) => [
        if (c.droit.editer && r['etat'] != 'sortie') ...[
          BoutonIcone(key: Key('suites:surv:${r['id']}'), icone: LucideIcons.activity, libelle: 'Saisir surveillance', onPressed: () => saisir(ctx, r)),
          BoutonIcone(key: Key('suites:sonu:${r['id']}'), icone: LucideIcons.siren, libelle: 'Signaler une complication (SONUB / SONUC)', onPressed: () => c.aller('m4-sonu')),
          BoutonIcone(key: Key('suites:pf:${r['id']}'), icone: LucideIcons.heart, libelle: 'Initier la PF post-partum', onPressed: () => c.aller('m4-planification')),
          BoutonIcone(key: Key('suites:sortie:${r['id']}'), icone: LucideIcons.logOut, libelle: 'Valider le bon de sortie', onPressed: () => bonSortie(ctx, r)),
        ],
      ],
      detail: (ctx, r) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DescListeSigh([
          ('Accouchée', '${r['patient']} — ${r['patientCode']}'),
          ('Accouchement', '${r['accouchementRef'] ?? ''} · ${r['voie'] ?? ''} · ${matDateHeure(r['entree'])}'),
          ('Pertes sanguines', matVrai(r['pertes']) ? '${r['pertes']} ml' : '—'),
          ('Groupe sanguin', matOuTiret(r['groupeSanguin'])),
          ('Statut PTME', 'Masqué : consulter le registre PTME selon vos droits'),
          ('Sortie prévue', matDateFR(r['sortiePrevue'])),
          ('Vaccins de naissance', matBebesSansVaccins(m, r['accouchementId']).isEmpty ? 'Tracés' : 'Manquants'),
        ]),
        const SizedBox(height: 12),
        CarteSigh(
            titre: 'Surveillance maternelle',
            child: surv(r).isEmpty
                ? const VideSigh('Aucune surveillance saisie.', icone: LucideIcons.activity)
                : MiniTableauSigh(colonnes: [
                    ColonneMini('Date', (x) => matDateHeure(x['dateHeure'])),
                    ColonneMini('TA', (x) => '${matOuTiret(x['tas'])}/${matOuTiret(x['tad'])}'),
                    ColonneMini('Pouls', (x) => matOuTiret(x['pouls'])),
                    ColonneMini('T°', (x) => matOuTiret(x['temperature'])),
                    ColonneMini('Globe', (x) => matOuTiret(x['globe'])),
                    ColonneMini('Lochies', (x) => matOuTiret(x['lochies'])),
                    ColonneMini('Avis médical', (x) => matOuTiret(x['avisMedical'])),
                  ], lignes: surv(r))),
      ]),
    );
  }
}

// =============================================================================================================================================
// 3. REGISTRE DES AVORTEMENTS
// =============================================================================================================================================

/// LES SUITES D'UN AVORTEMENT ENREGISTRÉ (critère de recette) : le dossier obstétrical actif se clôt « interrompue », motif « Avortement » ; les rendez-vous de CPN futurs
/// s'annulent. Rend l'annulation et le message.
({VoidCallback? annuler, String? message}) matApresAvortement(ContexteEcran c, Fiche a) {
  final m = c.magasin;
  final s = matSuitesAvortement(a['patientId'], jour: iso(c.aujourdhui), rendezVous: m.collection('rendezvous').actives, dossiers: m.collection('dossiersObstetricaux').actives);
  final annulers = <VoidCallback>[
    for (final id in s.dossiers)
      m.collection('dossiersObstetricaux').mettreAJour(id, {'statutDossier': 'interrompue', 'motifCloture': 'Avortement', 'clotureLe': c.aujourdhui.toIso8601String(), 'avortementId': a['id']}),
    _annulerRdv(m, s.rendezVous, 'Avortement'),
  ];
  if (s.dossiers.isEmpty && s.rendezVous.isEmpty) return (annuler: null, message: null);
  m.journaliser('Suites d’un avortement', 'M4', 'Avortement', '${a['numeroOrdre']}', null, {'dossiersClos': s.dossiers, 'rdvAnnules': s.rendezVous});
  return (
    annuler: () {
      for (final x in annulers.reversed) {
        x();
      }
    },
    message: '${s.dossiers.length} dossier(s) obstétrical(aux) clos (avortement), ${s.rendezVous.length} rendez-vous de CPN annulé(s)'
  );
}

class EcranAvortements extends StatelessWidget with EcranMaquette {
  const EcranAvortements({super.key});
  @override
  String get titre => 'Registre des avortements';
  @override
  String get description => 'Cas d’avortement et de grossesse interrompue : type, état à l’admission, traitement, complication, issue ; prise en charge SAA et déclaration SONU.';
  @override
  String get regle =>
      'Le N° d’ordre est annuel, séquentiel et non modifiable. L’enregistrement clôt le dossier obstétrical actif (motif « Avortement ») et annule les rendez-vous de CPN à venir. Le seuil de viabilité est un paramètre, à valider (protocole national : 22 à 28 SA).';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colAvortements);
    // RD-N78 (09/12/2026) : les bornes des tranches d'âge se lisent du réglage daté, jamais du code.
    final bornesAge = matBornesTranchesAge(_reglage(m, cleMatAvortementTranchesAge, c.aujourdhui));
    String tranche(Fiche r) => matTrancheAgeAvortement((r['age'] as num?)?.toInt(), bornes: bornesAge);
    final seuil = matParametreSpecification(_reglage(m, cleMatSeuilViabiliteSA, c.aujourdhui), cleMatSeuilViabiliteSA);
    return CrudMat(
      collection: col,
      entite: 'cas',
      entiteP: 'cas',
      prefixeId: 'AVT',
      triInitial: 'dateAdmission',
      sensInitial: 'desc',
      plageChamp: 'dateAdmission',
      colonnes: [
        ColonneTableau(cle: 'numeroOrdre', libelle: 'N° d’ordre', texte: (r) => '${r['numeroOrdre'] ?? ''}', rendu: (_, r) => matRef(r['numeroOrdre'])),
        _colPatient(),
        ColonneTableau(cle: 'age', libelle: 'Âge', texte: (r) => matOuTiret(r['age'])),
        ColonneTableau(cle: 'gp', libelle: 'G / P', texte: (r) => 'G${matTexteNombre(r['gestite'])} P${matTexteNombre(r['parite'])}'),
        ColonneTableau(cle: 'termeSA', libelle: 'SA', texte: (r) => matTexteNombre(r['termeSA'])),
        ColonneTableau(cle: 'type', libelle: 'Type', texte: (r) => _lib(matTypesAvortement, r['type'])),
        ColonneTableau(cle: 'etatAdmission', libelle: 'État', texte: (r) => _lib(matEtatsAdmissionAvortement, r['etatAdmission'])),
        ColonneTableau(cle: 'issue', libelle: 'Issue', texte: (r) => _lib(matIssuesAvortement, r['issue']), rendu: (_, r) => BadgeSigh(_lib(matIssuesAvortement, r['issue']), ton: r['issue'] == 'decedee' ? TonSigh.danger : (r['issue'] == 'referee' ? TonSigh.attention : TonSigh.succes))),
      ],
      champs: (mm) => [
        ChampDef(nom: 'patientCode', libelle: 'Patiente', type: TypeChamp.select, requis: true, options: matOptionsFemmes(mm), col: ColChamp.plein, creation: matCreationPatiente),
        const ChampDef(nom: 'dateAdmission', libelle: 'Date d’admission', type: TypeChamp.date, requis: true),
        const ChampDef(nom: 'termeSA', libelle: 'Âge gestationnel (SA)', type: TypeChamp.nombre),
        const ChampDef(nom: 'gestite', libelle: 'Gestité', type: TypeChamp.nombre),
        const ChampDef(nom: 'parite', libelle: 'Parité', type: TypeChamp.nombre),
        ChampDef(nom: 'type', libelle: 'Type', type: TypeChamp.select, requis: true, sansPreselection: true, options: _opts(matTypesAvortement)),
        ChampDef(nom: 'etatAdmission', libelle: 'État à l’admission', type: TypeChamp.select, requis: true, sansPreselection: true, options: _opts(matEtatsAdmissionAvortement)),
        const ChampDef(nom: 'traitement', libelle: 'Traitement', col: ColChamp.plein),
        const ChampDef(nom: 'complication', libelle: 'Complication'),
        ChampDef(nom: 'issue', libelle: 'Issue', type: TypeChamp.select, requis: true, options: _opts(matIssuesAvortement)),
        const ChampDef(nom: 'pfProposee', libelle: 'PF post-avortement proposée', type: TypeChamp.case_),
        const ChampDef(nom: 'pfAcceptee', libelle: 'PF post-avortement acceptée', type: TypeChamp.case_),
      ],
      valeursInitiales: () => {'dateAdmission': _jour(c.aujourdhui)},
      refuserFiche: (v, e) {
        final r = matRefusAvortement({...v, 'ageGestationnel': v['termeSA']});
        return r == null ? null : '${r.motif} ${r.geste} (${r.code})';
      },
      transformer: (ctx, v) {
        final p = matPatientDe(m, v['patientCode']);
        final d = DateTime.tryParse('${v['dateAdmission'] ?? ''}') ?? c.aujourdhui;
        return matSansNuls({
          ...matRattacher(v, matFemmes(m)),
          // Poste rattaché : N° d'ordre provisoire, la mère attribue le rang définitif (10/12/2026, `RegistresPoste`).
          'numeroOrdre': RegistresPoste.ordre(m, date: d, historique: () => matNumeroOrdreAnnuel(col.toutes, d)),
          'age': matAge(p?['dateNaissance'], d) ?? (p?['age'] is num ? p!['age'] : null),
          for (final k in const ['termeSA', 'gestite', 'parite']) k: matNombreSaisi(v[k]),
        });
      },
      // Le N° d'ordre ne se réécrit jamais (il n'est pas au formulaire, la fiche le garde).
      transformerExistante: (ctx, v, e) => matSansNuls({...matRattacher(v, matFemmes(m)), 'numeroOrdre': e?['numeroOrdre'], 'age': e?['age'], for (final k in const ['termeSA', 'gestite', 'parite']) k: matNombreSaisi(v[k])}),
      apresCreation: (ctx, a) => matApresAvortement(c, a),
      referenceToast: (f) => '${f['numeroOrdre'] ?? ''}',
      filtres: [
        FiltreTableau(nom: 'type', libelle: 'Type', options: _opts(matTypesAvortement)),
        FiltreTableau(nom: 'tranche', libelle: 'Tranche d’âge', options: [for (final t in matTranchesAgeAvortement(bornesAge)) OptionChamp(t.$1, t.$2)], correspond: (r, v) => tranche(r) == v),
        FiltreTableau(nom: 'etatAdmission', libelle: 'État', options: _opts(matEtatsAdmissionAvortement)),
      ],
      kpis: (ctx, rows) => [
        _kpi('Cas enregistrés', matNombre(rows.length), LucideIcons.clipboardList, TonSigh.navy),
        _kpi('Septiques ou hémorragiques', matNombre(rows.where((r) => r['etatAdmission'] == 'septique' || r['etatAdmission'] == 'hemorragique').length), LucideIcons.triangleAlert, TonSigh.danger),
        _kpi('PF acceptée', matPct(rows.where((r) => r['pfAcceptee'] == true).length, rows.length), LucideIcons.heart, TonSigh.succes),
        _kpi('Décès', matNombre(rows.where((r) => r['issue'] == 'decedee').length), LucideIcons.heartCrack, TonSigh.danger),
      ],
      // Les trous justifiés (rangs non utilisés des plages de secours) et les pièces à rééditer sont DITS ici (10/12/2026, `RegistresPoste.note`).
      // + « Clore les plages de l'année », sur la mère seulement (`enteteRegistre`, décision du 10/12/2026).
      intro: (ctx) => enteteRegistre(ctx, c, 'avortements',
          suite: matMuet(seuil == null
              ? 'Seuil de viabilité : non réglé (paramètre à valider par le médecin chef ; protocole national 22 à 28 SA). Indicateurs DHIS2 / SNIGS : canevas provisoire, à valider (registre SONU).'
              : 'Seuil de viabilité : $seuil SA (adopté par la Direction, à valider par le médecin chef). Indicateurs DHIS2 / SNIGS : canevas provisoire, à valider (registre SONU).')),
      actionsSup: (ctx, r) => [
        if (c.droit.editer) ...[
          BoutonIcone(key: Key('avt:saa:${r['id']}'), icone: LucideIcons.stethoscope, libelle: 'Ouvrir la prise en charge SAA', onPressed: () => c.aller(DonneesNavigationMaternite.saa)),
          BoutonIcone(key: Key('avt:sonu:${r['id']}'), icone: LucideIcons.siren, libelle: 'Déclarer une complication SONU', onPressed: () => c.aller('m4-sonu')),
        ],
      ],
    );
  }
}

/// Les identifiants des écrans ajoutés (une seule source : `DonneesNavigation`), relus ici sans importer la coque.
abstract final class DonneesNavigationMaternite {
  static const saa = 'm4-saa';
}

// =============================================================================================================================================
// 4. SOINS APRÈS AVORTEMENT (SAA)
// =============================================================================================================================================

/// « Enregistrer méthode PFPA » : l'entrée de PLANIFICATION FAMILIALE naît de la fiche SAA, sans double saisie. Rend l'annulation.
VoidCallback? matCreerPfDepuisSaa(ContexteEcran c, Fiche s) {
  final methode = '${s['methodePf'] ?? ''}';
  if (methode.isEmpty || '${s['planificationId'] ?? ''}'.isNotEmpty) return null;
  final m = c.magasin;
  final pf = m.collection('planificationFamiliale');
  final ins = pf.inserer({
    'statut': 'actif',
    'patientId': s['patientId'],
    'patientCode': s['patientCode'],
    'patient': s['patient'],
    'date': iso(c.aujourdhui),
    'acceptante': 'A',
    'methode': methode,
    'methodeLabel': matMethodePf(methode)?['label'] ?? methode,
    // Prochain rendez-vous calculé d'après la méthode (durées réglables, Direction 09/12/2026).
    if (matDateRenouvellementPf(iso(c.aujourdhui), methode, matParametreTexte(_reglage(m, cleMatPfDurees, c.aujourdhui), cleMatPfDurees)) case final rdv?) 'rdv': rdv,
    'sageFemme': acteur(c).nom,
    'origine': 'PF post-avortement (SAA)',
    'saaId': s['id'],
    'reference': numeroSuivant('maternite.planification', date: iso(c.aujourdhui), existants: pf.toutes),
  }, prefixe: 'PLF');
  final lien = m.collection(colSaa).mettreAJour(s['id'], {'planificationId': ins.fiche['id']});
  return () {
    lien();
    ins.annuler();
  };
}

class EcranSoinsApresAvortement extends StatelessWidget with EcranMaquette {
  const EcranSoinsApresAvortement({super.key});
  @override
  String get titre => 'Soins après avortement (SAA)';
  @override
  String get description => 'Urgence et évacuation utérine, prévention (anti-D, dépistage IST/VIH), counseling et PF post-avortement — chaque fiche est liée à une ligne du registre.';
  @override
  String get regle =>
      'Le protocole se prescrit par la prescription existante : aucune dose n’est proposée d’avance. La méthode PF adoptée crée l’entrée de planification familiale. La sortie exige le counseling PF. Rhésus négatif : « Injection anti-D requise ».';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colSaa);
    bool antiD(Fiche r) => r['antiDRequis'] == true && r['antiDFait'] != true;
    return CrudMat(
      collection: col,
      entite: 'fiche de soin SAA',
      entiteP: 'fiches de soin SAA',
      prefixeId: 'SAA',
      triInitial: '_creeLe',
      sensInitial: 'desc',
      colonnes: [
        ColonneTableau(cle: 'numeroOrdre', libelle: 'Cas', texte: (r) => '${r['numeroOrdre'] ?? ''}', rendu: (_, r) => matRef(r['numeroOrdre'])),
        _colPatient(),
        ColonneTableau(cle: 'methode', libelle: 'Évacuation', texte: (r) => _lib([for (final x in matMethodesEvacuation) (code: x.code, libelle: x.libelle)], r['methode'])),
        ColonneTableau(
            cle: 'antiD',
            libelle: 'Anti-D',
            valeur: (r) => antiD(r) ? 'requis' : 'non',
            texte: (r) => antiD(r) ? 'Injection anti-D requise' : (r['antiDFait'] == true ? 'Fait' : '—'),
            rendu: (_, r) => antiD(r) ? const BadgeSigh('Injection anti-D requise', ton: TonSigh.danger) : matMuet(r['antiDFait'] == true ? 'Fait' : '—')),
        ColonneTableau(cle: 'pf', libelle: 'PF', valeur: (r) => matVrai(r['methodePf']) ? 'oui' : 'non', texte: (r) => matVrai(r['methodePf']) ? '${matMethodePf(r['methodePf'])?['label'] ?? r['methodePf']}' : '—'),
        ColonneTableau(cle: 'statutSortie', libelle: 'Sortie', texte: (r) => r['statutSortie'] == 'sortie' ? 'Sortie' : 'En soins'),
      ],
      champs: (mm) => [
        ChampDef(nom: 'avortementId', libelle: 'Cas du registre des avortements', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [
          for (final a in mm.collection(colAvortements).actives) OptionChamp('${a['id']}', '${a['numeroOrdre'] ?? ''} — ${a['patient'] ?? ''}')
        ]),
        const ChampDef.section('Urgence et évacuation utérine'),
        const ChampDef(nom: 'stabilisation', libelle: 'Stabilisation', type: TypeChamp.case_, col: ColChamp.tiers),
        const ChampDef(nom: 'antibiotiques', libelle: 'Antibiotiques', type: TypeChamp.case_, col: ColChamp.tiers),
        const ChampDef(nom: 'antalgiques', libelle: 'Antalgiques', type: TypeChamp.case_, col: ColChamp.tiers),
        ChampDef(nom: 'methode', libelle: 'Méthode d’évacuation', type: TypeChamp.select, requis: true, sansPreselection: true, options: [for (final x in matMethodesEvacuation) OptionChamp(x.code, x.libelle)]),
        const ChampDef.section('Prévention'),
        const ChampDef(nom: 'antiDFait', libelle: 'Anti-D injecté', type: TypeChamp.case_),
        const ChampDef(nom: 'depistageIstVih', libelle: 'Dépistage IST / VIH proposé', type: TypeChamp.case_),
        const ChampDef.section('PF post-avortement'),
        const ChampDef(nom: 'counselingPf', libelle: 'Counseling PF fait (obligatoire avant la sortie)', type: TypeChamp.case_, col: ColChamp.plein),
        ChampDef(nom: 'methodePf', libelle: 'Méthode adoptée', type: TypeChamp.select, options: [for (final x in matMethodesPf) OptionChamp('${x['code']}', '${x['label']}')]),
        const ChampDef(nom: 'statutSortie', libelle: 'Statut de sortie', type: TypeChamp.select, requis: true, options: [OptionChamp('en_soins', 'En soins'), OptionChamp('sortie', 'Sortie')]),
      ],
      valeursInitiales: () => {'statutSortie': 'en_soins'},
      refuserFiche: (v, e) {
        final r = matRefusSaa(v) ?? (v['statutSortie'] == 'sortie' ? matRefusSortieSaa(v) : null);
        return r == null ? null : '${r.motif} ${r.geste} (${r.code})';
      },
      transformer: (ctx, v) {
        final a = m.collection(colAvortements).parId(v['avortementId']) ?? const <String, Object?>{};
        final p = matPatientDe(m, a['patientCode']);
        return matSansNuls({
          ...v,
          'numeroOrdre': a['numeroOrdre'],
          'patientId': a['patientId'],
          'patientCode': a['patientCode'],
          'patient': a['patient'],
          'groupeSanguin': p?['groupeSanguin'],
          'antiDRequis': matAntiDRequis(p?['groupeSanguin']),
          '_creeLe': c.aujourdhui.toIso8601String(),
        });
      },
      transformerExistante: (ctx, v, e) => matSansNuls({...?e, ...v}),
      apresCreation: (ctx, s) {
        final a = matCreerPfDepuisSaa(c, s);
        return a == null ? null : (annuler: a, message: 'entrée de planification familiale créée');
      },
      filtres: [
        FiltreTableau(nom: 'methode', libelle: 'Méthode d’évacuation', options: [for (final x in matMethodesEvacuation) OptionChamp(x.code, x.libelle)]),
        FiltreTableau(nom: 'pf', libelle: 'PF acceptée', options: const [OptionChamp('oui', 'Oui'), OptionChamp('non', 'Non')], correspond: (r, v) => (matVrai(r['methodePf']) ? 'oui' : 'non') == v),
        FiltreTableau(nom: 'antiD', libelle: 'Besoin anti-D', options: const [OptionChamp('requis', 'Injection requise')], correspond: (r, v) => antiD(r)),
        const FiltreTableau(nom: 'statutSortie', libelle: 'Statut de sortie', options: [OptionChamp('en_soins', 'En soins'), OptionChamp('sortie', 'Sortie')]),
      ],
      kpis: (ctx, rows) => [
        _kpi('Fiches SAA', matNombre(rows.length), LucideIcons.stethoscope, TonSigh.navy),
        _kpi('Anti-D à injecter', matNombre(rows.where(antiD).length), LucideIcons.syringe, TonSigh.danger),
        _kpi('PF adoptée', matPct(rows.where((r) => matVrai(r['methodePf'])).length, rows.length), LucideIcons.heart, TonSigh.succes),
        _kpi('Counseling fait', matPct(rows.where((r) => r['counselingPf'] == true).length, rows.length), LucideIcons.messageCircle, TonSigh.info),
      ],
      actionsSup: (ctx, r) => [
        if (c.droit.editer) ...[
          BoutonIcone(key: Key('saa:prescrire:${r['id']}'), icone: LucideIcons.pill, libelle: 'Prescrire le protocole (prescription existante)', onPressed: () => c.aller('m2-ordonnances')),
          if (!matVrai(r['planificationId']))
            BoutonIcone(
                key: Key('saa:pf:${r['id']}'),
                icone: LucideIcons.heart,
                libelle: 'Enregistrer la méthode PFPA',
                onPressed: () => modaleFormulaire(ctx,
                    titre: 'Enregistrer la méthode PF post-avortement',
                    sousTitre: '${r['patient']} — l’entrée de planification familiale est créée',
                    champs: [ChampDef(nom: 'methodePf', libelle: 'Méthode adoptée', type: TypeChamp.select, requis: true, options: [for (final x in matMethodesPf) OptionChamp('${x['code']}', '${x['label']}')])],
                    libelleOk: 'Enregistrer',
                    valider: (v) {
                      col.mettreAJour(r['id'], {'methodePf': v['methodePf'], 'counselingPf': true});
                      matCreerPfDepuisSaa(c, col.parId(r['id'])!);
                      return null;
                    })),
        ],
      ],
      etat: (ctx, r) => matImprimer(ctx,
          titre: 'Fiche de sortie et counseling — soins après avortement',
          sousTitre: '${r['numeroOrdre'] ?? ''}',
          cartouche: [('Patiente', '${r['patient']}'), ('Dossier', '${r['patientCode']}')],
          blocs: [
            matBlocRubriques([
              ('Méthode d’évacuation', _lib([for (final x in matMethodesEvacuation) (code: x.code, libelle: x.libelle)], r['methode'])),
              ('Anti-D', r['antiDRequis'] == true ? (r['antiDFait'] == true ? 'Injecté' : 'REQUIS — non injecté') : 'Non requis'),
              ('Dépistage IST / VIH', matOuiNon(r['depistageIstVih'])),
              ('Counseling PF', matOuiNon(r['counselingPf'])),
              ('Méthode PF adoptée', matVrai(r['methodePf']) ? '${matMethodePf(r['methodePf'])?['label'] ?? r['methodePf']}' : '—'),
            ])
          ],
          signatures: [Signature('Le praticien', nom: '${r['_creePar'] ?? ''}')]),
    );
  }
}

// =============================================================================================================================================
// 5. DEMANDE D'IMAGERIE (maternité)
// =============================================================================================================================================

/// Le statut d'une demande de la maternité, LU sur le circuit de l'imagerie : demandes nées, facture, compte rendu.
String matStatutDemandeImagerie(Magasin m, Fiche r) {
  final ids = [for (final x in ((r['demandeIds'] as List?) ?? const [])) '$x'];
  final dems = [for (final id in ids) m.collection('demandesImagerie').parId(id)].whereType<Fiche>().toList();
  final crValide = dems.isNotEmpty && dems.every((d) => d['statut'] == 'validee');
  final realisee = dems.isNotEmpty && dems.every((d) => d['statut'] == 'executee' || d['statut'] == 'validee');
  final facturee = dems.isNotEmpty && dems.every((d) => d['bloqueParPaiement'] == false || const {'payee', 'executee', 'validee'}.contains(d['statut']));
  return matStatutEcho(facturee: facturee, realisee: realisee, crValide: crValide);
}

class EcranDemandeImagerieMaternite extends StatelessWidget with EcranMaquette {
  const EcranDemandeImagerieMaternite({super.key});
  @override
  String get titre => 'Demande d’imagerie';
  @override
  String get description =>
      'La sage-femme ou le gynécologue demande un examen du catalogue d’imagerie (l’échographie obstétricale en fait partie) : la demande entre dans le circuit de l’imagerie, la caisse reçoit la ligne à facturer, le compte rendu validé revient au dossier obstétrical.';
  @override
  String get regle =>
      'Aucun circuit parallèle : la demande, la facture (couverture M9 / M10 par la cascade), la tâche de caisse et la notification sont celles de l’imagerie. Un examen sans tarif est refusé en le nommant : jamais facturé zéro.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colDemandesImagerieMaternite);
    final catalogue = catalogueExamens(m);
    String statut(Fiche r) => matStatutDemandeImagerie(m, r);

    OuvertureImagerie ouvrir(Map<String, Object?> v) {
      final p = matPatientDe(m, v['patientCode']);
      final maintenant = c.aujourdhui.toIso8601String();
      return ouvrirDemandeImagerie(
        examens: ['${v['examenCode']}'],
        catalogue: catalogue,
        patients: m.collection('patients').toutes,
        couvertures: m.collection('couverturesAssurance').actives,
        demandesExistantes: m.collection('demandesImagerie').toutes,
        facturesExistantes: m.collection('factures').toutes,
        prixDe: prixDepuisMagasin(m, c.aujourdhui),
        nouvelId: nouvelIdImagerie,
        date: maintenant,
        maintenant: maintenant,
        patientId: p == null ? null : '${p['id']}',
        prescripteur: '${v['prescripteur'] ?? ''}',
        indication: '${v['indication'] ?? ''}',
        urgent: v['urgent'] == true,
        secteurDemandeur: matServiceMaternite,
        origine: 'consultation',
      );
    }

    return CrudMat(
      collection: col,
      entite: 'demande d’imagerie',
      entiteP: 'demandes d’imagerie',
      prefixeId: 'DIM',
      triInitial: 'date',
      sensInitial: 'desc',
      plageChamp: 'date',
      colonnes: [
        ColonneTableau(cle: 'date', libelle: 'Date', texte: (r) => matDateFR(r['date'])),
        _colPatient(),
        ColonneTableau(cle: 'examen', libelle: 'Examen', texte: (r) => '${r['examen'] ?? ''}'),
        ColonneTableau(cle: 'prescripteur', libelle: 'Prescripteur', texte: (r) => '${r['prescripteur'] ?? ''}'),
        ColonneTableau(cle: 'facture', libelle: 'Facture', texte: (r) => '${r['factureNumero'] ?? ''}'),
        ColonneTableau(
            cle: 'statutCircuit',
            libelle: 'Statut',
            valeur: statut,
            texte: (r) => matLibellesStatutEcho[statut(r)]!,
            rendu: (_, r) => BadgeSigh(matLibellesStatutEcho[statut(r)]!, ton: statut(r) == 'cr_valide' ? TonSigh.succes : TonSigh.info)),
      ],
      champs: (mm) => [
        ChampDef(nom: 'patientCode', libelle: 'Patiente', type: TypeChamp.select, requis: true, options: matOptionsFemmes(mm), col: ColChamp.plein, creation: matCreationPatiente),
        ChampDef(
            nom: 'examenCode',
            libelle: 'Examen (catalogue d’imagerie)',
            type: TypeChamp.select,
            requis: true,
            sansPreselection: true,
            col: ColChamp.plein,
            aide: catalogue.any((x) => normaliser('${x['label']}').contains('obstetric'))
                ? null
                : 'Aucune échographie obstétricale au catalogue d’imagerie : l’ajouter dans Configuration > Imagerie.',
            options: [for (final x in catalogue) OptionChamp('${x['code']}', '${x['label']}')]),
        ChampDef(nom: 'prescripteur', libelle: 'Prescripteur (RH)', type: TypeChamp.select, requis: true, options: matSagesFemmes(mm)),
        const ChampDef(nom: 'urgent', libelle: 'Urgent', type: TypeChamp.case_),
        const ChampDef(nom: 'indication', libelle: 'Indication', col: ColChamp.plein),
      ],
      valeursInitiales: () => {},
      refuserFiche: (v, e) {
        if (e != null) return null;
        try {
          ouvrir(v);
          return null;
        } on RefusImagerie catch (x) {
          return x.message;
        }
      },
      transformer: (ctx, v) {
        final ex = catalogue.where((x) => x['code'] == v['examenCode']).firstOrNull;
        return matSansNuls({...matRattacher(v, matFemmes(m)), 'date': iso(c.aujourdhui), 'examen': ex?['label']});
      },
      transformerExistante: (ctx, v, e) => matSansNuls({...?e, 'indication': v['indication'], 'urgent': v['urgent']}),
      apresCreation: (ctx, f) {
        // Le circuit EXISTANT de l'imagerie : demandes, facture (cascade de couverture), tâches de caisse et d'examen, notification.
        final r = ouvrir(f);
        final dem = m.collection('demandesImagerie');
        final ins = [for (final d in r.demandes) dem.inserer({...d, 'origineMaternite': f['id']}, prefixe: 'IME')];
        final fac = m.collection('factures').inserer(avecServiceDesLignes(m, r.facture), prefixe: 'FAC');
        final t1 = m.collection('taches').inserer(r.tacheEncaissement, prefixe: 'TCH');
        final t2 = m.collection('taches').inserer(r.tacheExamen, prefixe: 'TCH');
        final n = m.collection('notifications').inserer(r.notification, prefixe: 'NOT');
        final lien = col.mettreAJour(f['id'], {'demandeIds': [for (final d in ins) d.fiche['id']], 'factureNumero': r.facture['numero'], 'factureId': fac.fiche['id']});
        return (
          annuler: () {
            lien();
            n.annuler();
            t2.annuler();
            t1.annuler();
            fac.annuler();
            for (final d in ins.reversed) {
              d.annuler();
            }
          },
          message: 'demande transmise à l’imagerie, facture ${r.facture['numero']} à la caisse'
        );
      },
      filtres: [
        FiltreTableau(nom: 'examenCode', libelle: 'Type d’examen', options: [for (final x in catalogue) OptionChamp('${x['code']}', '${x['label']}')]),
        FiltreTableau(nom: 'statutCircuit', libelle: 'Statut', options: [for (final e in matLibellesStatutEcho.entries) OptionChamp(e.key, e.value)], correspond: (r, v) => statut(r) == v),
        FiltreTableau(nom: 'prescripteur', libelle: 'Prescripteur', options: matSagesFemmes(m)),
      ],
      kpis: (ctx, rows) => [
        _kpi('Demandes', matNombre(rows.length), LucideIcons.scanLine, TonSigh.navy),
        _kpi('À facturer', matNombre(rows.where((r) => statut(r) == 'demandee').length), LucideIcons.receipt, TonSigh.attention),
        _kpi('Réalisées', matNombre(rows.where((r) => statut(r) == 'realisee').length), LucideIcons.circleCheck, TonSigh.info),
        _kpi('CR validés', matNombre(rows.where((r) => statut(r) == 'cr_valide').length), LucideIcons.fileCheck, TonSigh.succes),
      ],
    );
  }
}

/// Les comptes rendus d'imagerie VALIDÉS de la patiente demandés par la maternité, pour le dossier obstétrical : (examen, date, conclusion).
List<({String examen, String date, String conclusion})> matImagerieDuDossier(Magasin m, Object? patientId) {
  final r = <({String examen, String date, String conclusion})>[];
  for (final f in m.collection(colDemandesImagerieMaternite).actives) {
    if ('${f['patientId']}' != '$patientId') continue;
    for (final id in ((f['demandeIds'] as List?) ?? const [])) {
      final d = m.collection('demandesImagerie').parId(id);
      if (d == null) continue;
      final cr = compteRenduDeDemande(d, m.collection('resultatsImagerie').actives);
      r.add((examen: '${f['examen'] ?? ''}', date: matDateFR(f['date']), conclusion: d['statut'] == 'validee' && cr != null ? '${cr['conclusion'] ?? ''}' : 'Compte rendu non encore validé'));
    }
  }
  return r;
}
