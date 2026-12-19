import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'mat_commun.dart';
import 'mat_crud.dart';
import 'mat_registre_entete.dart' show enteteRegistre;
import '../../kit/export_tableau.dart' show choisirFichierTelechargement;
import '../m8/facture_sortie_vue.dart' show blocFacturePrestations, champPrestationTarifee;

/// Les registres de suivi de la maternité (M4) : CPN & carte maternelle, CPoN, planification familiale, SONUB / SONUC, PTME, soins curatifs.
/// Référentiels de `mat_donnees.dart` (engendré depuis la maquette).

ColonneTableau _ref(String lib) => ColonneTableau(
    cle: 'reference', libelle: lib, sansCoupure: true, texte: (r) => '${r['reference'] ?? ''}', rendu: (_, r) => matRef(r['reference']));

ColonneTableau _date(String cle, String lib) =>
    ColonneTableau(cle: cle, libelle: lib, sansCoupure: true, texte: (r) => matDateFR(r[cle]), rendu: (_, r) => Text(matDateFR(r[cle])));

ColonneTableau _patientLigne(String lib) =>
    ColonneTableau(cle: 'patient', libelle: lib, texte: (r) => '${r['patient'] ?? ''} — ${r['patientCode'] ?? ''}');

ColonneTableau _oui(String cle, String lib, String ouiT, TonSigh ton, String nonT, {TonSigh? tonNon}) => ColonneTableau(
    cle: cle,
    libelle: lib,
    texte: (r) => matVrai(r[cle]) ? ouiT : nonT,
    rendu: (_, r) => matVrai(r[cle]) ? BadgeSigh(ouiT, ton: ton) : (tonNon != null ? BadgeSigh(nonT, ton: tonNon) : matMuet(nonT)));

List<OptionChamp> _opts(Iterable<String> l) => [for (final x in l) OptionChamp(x)];

KpiSigh _kpi(String lib, String val, IconData ic, TonSigh ton, [String? indice]) =>
    KpiSigh(libelle: lib, valeur: val, icone: ic, ton: ton, indice: indice);

FiltreTableau _oneNon(String nom, String lib, String oui, String non, bool Function(Fiche) test) => FiltreTableau(
    nom: nom,
    libelle: lib,
    options: [OptionChamp('oui', oui), OptionChamp('non', non)],
    correspond: (r, v) => v == 'oui' ? test(r) : !test(r));

Fiche _nombres(Fiche v, Iterable<String> cles) {
  for (final k in cles) {
    if (v.containsKey(k)) v[k] = matNombreSaisi(v[k]);
  }
  return v;
}

List<String> _liste(Object? v) => [for (final x in (v as List? ?? const [])) '$x'];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m4-cpn — CPN & carte maternelle
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranCpn extends StatelessWidget with EcranMaquette {
  const EcranCpn({super.key});
  @override
  String get titre => 'CPN & carte maternelle';
  @override
  String get description => 'Consultations prénatales structurées : SP1-SP5, MILDA, grossesse à risque, Mébendazole, visites CPN.';
  // Direction, 01/12/2026 : le bandeau « La carte maternelle porte les quatre variables nouvelles du rapport… » est supprimé.

  /// « Ajouter une visite CPN » : la grille du formulaire national s'allonge d'une colonne.
  static void ajouterVisite(BuildContext ctx, Fiche g) {
    final c = ContexteEcran.of(ctx);
    final n = ((g['visites'] as List?) ?? const []).length + 1;
    final ctl = ControleurFormulaire([
      const ChampDef(nom: 'date', libelle: 'Date de la visite', type: TypeChamp.date, requis: true),
      // CONSTANTES STRUCTURÉES (Direction, 07/12/2026) : la tension se saisit en deux nombres (plus de texte libre) ; plages de SAISIE contrôlées (`matRefusConstantesCpn`).
      const ChampDef(nom: 'taSystolique', libelle: 'TA systolique (mmHg)', type: TypeChamp.nombre, requis: true),
      const ChampDef(nom: 'taDiastolique', libelle: 'TA diastolique (mmHg)', type: TypeChamp.nombre, requis: true),
      const ChampDef(nom: 'poids', libelle: 'Poids (kg)', type: TypeChamp.nombre, requis: true),
      const ChampDef(nom: 'hu', libelle: 'Hauteur utérine (cm)', type: TypeChamp.nombre),
      const ChampDef(nom: 'bdcf', libelle: 'BDCF (bpm)', type: TypeChamp.nombre),
      ChampDef(nom: 'albumine', libelle: 'Albumine urinaire', type: TypeChamp.select, options: _opts(const ['—', '+', '++'])),
      ChampDef(nom: 'sucre', libelle: 'Sucre urinaire', type: TypeChamp.select, options: _opts(const ['—', '+', '++'])),
      // « Envoyer en caisse » : la visite porte sa prestation tarifée ; la caisse applique la couverture (M9) au règlement.
      champPrestationTarifee(c.magasin, libelle: 'Prestation tarifée de la visite (envoi en caisse)'),
    ]);
    afficherModale<void>(ctx,
        titre: 'Visite CPN $n — ${g['patient']}',
        taille: TailleModale.lg,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Enregistrer la visite',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final vv = ctl.valider();
                    if (vv == null) return;
                    final refus = matRefusConstantesCpn({...vv, 'hauteurUterine': vv['hu'], 'bcf': vv['bdcf']});
                    if (refus != null) {
                      ToastsSigh.afficher(ctx, refus.motif, type: TypeToast.erreur, detail: '${refus.geste} (${refus.code})');
                      return;
                    }
                    // L'ALERTE DE PRÉ-ÉCLAMPSIE (règle du domaine, branchée le 10/12/2026) : tension au-delà des bornes vitales EN VIGUEUR de la patiente, ou albumine urinaire positive.
                    final alerte = alertePreEclampsieVisite(c, g, vv);
                    final visites = <Object?>[
                      ...((g['visites'] as List?) ?? const []),
                      matSansNuls({
                        'n': n,
                        ..._nombres({...vv}, const ['poids', 'hu', 'bdcf', 'taSystolique', 'taDiastolique']),
                        'ta': matTensionCpn(vv),
                        if (alerte.motif != null) 'alertePreEclampsie': alerte.motif,
                      }),
                    ];
                    c.magasin.collection('grossesses').mettreAJour(g['id'], {'visites': visites});
                    fermer();
                    if (alerte.motif != null) {
                      ToastsSigh.afficher(ctx, 'Visite CPN enregistrée — ${alerte.motif}',
                          type: TypeToast.attention, detail: 'Avis médical à demander. Seuils : bornes vitales réglées (à valider par le médecin chef).', duree: const Duration(seconds: 12));
                    } else {
                      ToastsSigh.afficher(ctx, 'Visite CPN enregistrée.',
                          type: TypeToast.succes, detail: alerte.bornesReglees ? null : 'Bornes de tension non réglées : seule la protéinurie est jugée pour la pré-éclampsie.');
                    }
                  }),
            ]);
  }

  /// L'alerte de pré-éclampsie d'une visite saisie [vv] de la grossesse [g] : bornes vitales en vigueur au jour, patiente lue au dossier (sexe, âge).
  static ({String? motif, bool bornesReglees}) alertePreEclampsieVisite(ContexteEcran c, Fiche g, Map<String, Object?> vv) {
    final p = matPatientDe(c.magasin, g['patientCode']) ?? c.magasin.collection('patients').parId(g['patientId']);
    return matAlertePreEclampsieCpn(
        tas: vv['taSystolique'],
        tad: vv['taDiastolique'],
        proteinurie: vv['albumine'],
        reglageBornes: reglageTexteA(c.magasin.collection(parCollectionParametres).toutes, cleBornesVitales, iso(c.aujourdhui)),
        patient: p,
        jour: c.aujourdhui);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('grossesses');
    Fiche fiche(BuildContext ctx, Fiche v, Fiche? e) {
      matRattacher(v, matFemmes(c.magasin));
      v['reference'] = e?['reference'] ?? numeroSuivant('maternite.cpn', date: v['date'], existants: col.toutes);
      _nombres(v, const ['termeSA']);
      v['sp'] = _liste(v['sp']);
      // Facteur de risque CPN : on SIGNALE, on ne coche pas GAR à la place de la sage-femme.
      final p = matFemmes(c.magasin).where((x) => x['code'] == v['patientCode']).firstOrNull;
      if (p != null && p['dateNaissance'] != null && matAgeHorsFenetreCpn(p['dateNaissance'], matVrai(v['gar']), c.aujourdhui)) {
        matAlerteDiffere(ctx, matMessageAgeCpn());
      }
      return matSansNuls(v);
    }

    return CrudMat(
      collection: col,
      entite: 'grossesse suivie',
      entiteP: 'grossesses suivies',
      prefixeId: 'GRO',
      triInitial: 'dpa',
      largeurTiroir: 672,
      colonnes: [
        _ref('N°'),
        ColonneTableau(
            cle: 'patient',
            libelle: 'Patiente',
            texte: (r) => '${r['patient'] ?? ''} ${r['patientCode'] ?? ''}',
            rendu: (_, r) => matCelPatient('${r['patient'] ?? ''}', '${r['patientCode'] ?? ''}')),
        ColonneTableau(cle: 'termeSA', libelle: 'Terme', droite: true, valeur: (r) => matNum(r['termeSA']), texte: (r) => '${r['termeSA'] == null ? '—' : matTexteNombre(r['termeSA'])} SA'),
        _date('dpa', 'DPA'),
        ColonneTableau(
            cle: 'gar',
            libelle: 'GAR',
            texte: (r) => matVrai(r['gar']) ? 'GROSSESSE À RISQUE' : '—',
            rendu: (_, r) => matVrai(r['gar']) ? const BadgeSigh('GROSSESSE À RISQUE', ton: TonSigh.danger) : matMuet('—')),
        ColonneTableau(
            cle: 'sp',
            libelle: 'SP (TPI)',
            texte: (r) => _liste(r['sp']).join(' '),
            rendu: (_, r) => _liste(r['sp']).isEmpty ? matMuet('Aucune dose') : matBadges([for (final s in _liste(r['sp'])) (s, TonSigh.info)])),
        _oui('milda', 'MILDA', 'Remise', TonSigh.succes, 'Non remise', tonNon: TonSigh.attention),
        _oui('mebendazole', 'Mébendazole', 'Fait', TonSigh.succes, '—'),
        ColonneTableau(cle: 'visites', libelle: 'CPN', droite: true, valeur: (r) => ((r['visites'] as List?) ?? const []).length, texte: (r) => '${((r['visites'] as List?) ?? const []).length}'),
        const ColonneTableau(cle: 'sageFemme', libelle: 'Sage-femme'),
      ],
      champs: (m) => [
        ChampDef(nom: 'patientCode', libelle: 'Patiente', type: TypeChamp.select, requis: true, options: matOptionsFemmes(m), col: ColChamp.plein, creation: matCreationPatiente),
        const ChampDef(nom: 'ddr', libelle: 'Date des dernières règles (DDR)', type: TypeChamp.date, requis: true),
        const ChampDef(
            nom: 'dpa',
            libelle: 'Date prévue d’accouchement (DPA)',
            type: TypeChamp.date,
            requis: true,
            aide: 'Calculée depuis la DDR (≈ 40 SA) — corrigée par l’échographie de datation le cas échéant.'),
        const ChampDef(nom: 'termeSA', libelle: 'Terme actuel (SA)', type: TypeChamp.nombre, requis: true),
        ChampDef(nom: 'groupeSanguin', libelle: 'Groupe sanguin / Rhésus', type: TypeChamp.select, options: _opts(matGroupesSanguins)),
        ChampDef(nom: 'sageFemme', libelle: 'Sage-femme référente', type: TypeChamp.select, requis: true, options: matSagesFemmes(m)),
        const ChampDef.section('Variables de la carte maternelle'),
        ChampDef(nom: 'sp', libelle: 'Doses SP administrées (TPI paludisme)', type: TypeChamp.multiselect, options: _opts(matDosesSp)),
        const ChampDef(nom: 'milda', libelle: 'MILDA remise', type: TypeChamp.case_),
        const ChampDef(
            nom: 'gar',
            libelle: 'Grossesse à risque (GAR)',
            type: TypeChamp.case_,
            aide: 'Déclenche le badge d’alerte rouge sur la fiche et compte à l’indicateur DHIS2.'),
        const ChampDef(nom: 'mebendazole', libelle: 'Mébendazole (déparasitage, dès le 2ᵉ trimestre)', type: TypeChamp.case_),
        const ChampDef.section('Prévention'),
        ChampDef(nom: 'vat', libelle: 'Vaccination antitétanique', type: TypeChamp.select, options: _opts(const ['VAT1', 'VAT2', 'VAT3', 'VAT4', 'VAT5'])),
        const ChampDef(nom: 'fer', libelle: 'Fer prescrit', type: TypeChamp.case_),
        const ChampDef(nom: 'folates', libelle: 'Acide folique prescrit', type: TypeChamp.case_),
      ],
      valeursInitiales: () => {},
      transformer: (ctx, v) => fiche(ctx, v, null),
      transformerExistante: fiche,
      referenceToast: (f) => '${f['reference'] ?? ''}',
      filtres: [
        _oneNon('gar', 'Risque', 'Grossesses à risque', 'Sans risque identifié', (r) => matVrai(r['gar'])),
        _oneNon('milda', 'MILDA', 'Remise', 'Non remise', (r) => matVrai(r['milda'])),
      ],
      kpis: (ctx, rows) => [
        _kpi('Grossesses suivies', matNombre(rows.length), LucideIcons.baby, TonSigh.navy),
        _kpi('À risque (GAR)', matNombre(rows.where((r) => matVrai(r['gar'])).length), LucideIcons.triangleAlert, TonSigh.danger),
        _kpi('Couverture SP3', matPct(rows.where((r) => _liste(r['sp']).contains('SP3')).length, rows.length), LucideIcons.shieldCheck, TonSigh.info, 'Indicateur DHIS2'),
        _kpi('MILDA remises', matPct(rows.where((r) => matVrai(r['milda'])).length, rows.length), LucideIcons.tent, TonSigh.succes),
      ],
      detail: (ctx, r0) => AnimatedBuilder(
          animation: col,
          builder: (ctx, _) {
            final r = col.parId(r0['id']) ?? r0;
            final visites = [for (final v in ((r['visites'] as List?) ?? const [])) (v as Map).cast<String, Object?>()];
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (matVrai(r['gar'])) ...[
                matNote('GROSSESSE À RISQUE — le rapport demande un badge visuel d’alerte sur le dossier. Surveillance rapprochée.',
                    ton: TonSigh.danger, icone: LucideIcons.triangleAlert),
                const SizedBox(height: 16),
              ],
              // Pré-éclampsie (10/12/2026) : l'alerte de la DERNIÈRE visite, au ton danger du kit.
              if (visites.isNotEmpty && '${visites.last['alertePreEclampsie'] ?? ''}'.isNotEmpty) ...[
                matNote('${visites.last['alertePreEclampsie']} Avis médical à demander (seuils : bornes vitales réglées, à valider par le médecin chef).',
                    ton: TonSigh.danger, icone: LucideIcons.heartPulse),
                const SizedBox(height: 16),
              ],
              DescListeSigh([
                ('Référence', '${r['reference']}'),
                ('Patiente', '${r['patient']} — ${r['patientCode']}'),
                ('DDR', matDateFR(r['ddr'])),
                ('DPA', matDateFR(r['dpa'])),
                ('Terme', '${r['termeSA'] == null ? '—' : matTexteNombre(r['termeSA'])} SA'),
                ('Groupe sanguin', matOuTiret(r['groupeSanguin'])),
                ('Doses SP', _liste(r['sp']).isEmpty ? 'Aucune' : _liste(r['sp']).join(', ')),
                ('MILDA', matVrai(r['milda']) ? 'Remise' : 'Non remise'),
                ('Mébendazole', matVrai(r['mebendazole']) ? 'Administré' : 'Non'),
                ('VAT', matOuTiret(r['vat'])),
                ('Fer / folates', '${matVrai(r['fer']) ? 'Fer' : '—'} / ${matVrai(r['folates']) ? 'folates' : '—'}'),
                ('Sage-femme', '${r['sageFemme'] ?? ''}'),
              ]),
              const SizedBox(height: 16),
              const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text('Visites CPN — la grille du formulaire national',
                      style: TextStyle(color: JetonsShell.slate900, fontSize: 14, fontWeight: FontWeight.w600))),
              if (visites.isEmpty)
                const VideSigh('Aucune visite CPN enregistrée.', icone: LucideIcons.clipboard)
              else
                MiniTableauSigh(colonnes: [
                  ColonneMini('CPN', (v) => 'CPN ${matTexteNombre(v['n'])}'),
                  ColonneMini('Date', (v) => matDateFR(v['date'])),
                  ColonneMini('TA', (v) => '${v['ta'] ?? ''}'),
                  ColonneMini('Poids (kg)', (v) => matTexteNombre(v['poids'])),
                  ColonneMini('HU (cm)', (v) => matTexteNombre(v['hu'])),
                  ColonneMini('BDCF', (v) => matTexteNombre(v['bdcf'])),
                  ColonneMini('Albumine', (v) => '${v['albumine'] ?? ''}'),
                  ColonneMini('Sucre', (v) => '${v['sucre'] ?? ''}'),
                  ColonneMini('Pré-éclampsie', (v) => '${v['alertePreEclampsie'] ?? ''}'.isEmpty ? '—' : 'ALERTE'),
                ], lignes: visites),
              if (c.droit.editer) ...[
                const SizedBox(height: 16),
                BoutonSigh(libelle: 'Ajouter une visite CPN', icone: LucideIcons.plus, onPressed: () => ajouterVisite(context, r)),
              ],
              // ENVOYER EN CAISSE (M8 / M9) : les visites tarifées non facturées, par le circuit unique des prestations (prix du référentiel à la date).
              const SizedBox(height: 16),
              blocFacturePrestations(ctx, c, patientId: r['patientId'], services: const {'maternite'}, libelle: 'Envoyer en caisse', cle: const Key('cpn:caisse')),
            ]);
          }),
      etat: (ctx, r) {
        final visites = [for (final v in ((r['visites'] as List?) ?? const [])) (v as Map).cast<String, Object?>()];
        matImprimer(ctx,
            titre: 'Carte maternelle — suivi CPN',
            sousTitre: '${r['reference']}',
            cartouche: [
              ('Patiente', '${r['patient']}'),
              ('Dossier', '${r['patientCode']}'),
              ('DDR', matDateFR(r['ddr'])),
              ('DPA', matDateFR(r['dpa'])),
              ('Groupe sanguin', matOuTiret(r['groupeSanguin'])),
              ('Sage-femme', '${r['sageFemme'] ?? ''}'),
            ],
            blocs: [
              matBlocRubriques([
                ('Doses SP (TPI paludisme)', _liste(r['sp']).isEmpty ? 'Aucune' : _liste(r['sp']).join(', ')),
                ('MILDA remise', matVrai(r['milda']) ? 'Oui' : 'Non'),
                ('Grossesse à risque (GAR)', matVrai(r['gar']) ? 'OUI' : 'Non'),
                ('Mébendazole', matVrai(r['mebendazole']) ? 'Oui' : 'Non'),
                ('VAT', matOuTiret(r['vat'])),
              ], libelleValeur: 'Valeur'),
              BlocTableau(TableauEtat(colonnes: [
                ColonneEtat(libelle: 'CPN', valeur: (v) => 'CPN ${matTexteNombre(v['n'])}'),
                ColonneEtat(libelle: 'Date', valeur: (v) => matDateFR(v['date'])),
                ColonneEtat(libelle: 'TA', valeur: (v) => '${v['ta'] ?? ''}'),
                ColonneEtat(libelle: 'Poids (kg)', valeur: (v) => matTexteNombre(v['poids']), droite: true),
                ColonneEtat(libelle: 'HU (cm)', valeur: (v) => matTexteNombre(v['hu']), droite: true),
                ColonneEtat(libelle: 'BDCF', valeur: (v) => matTexteNombre(v['bdcf']), droite: true),
              ], lignes: visites)),
            ],
            signatures: [Signature('La Sage-femme', nom: '${r['sageFemme'] ?? ''}')]);
      },
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m4-cpon — consultations post-natales (Module D)
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranCpon extends StatelessWidget with EcranMaquette {
  const EcranCpon({super.key});
  @override
  String get titre => 'Consultations post-natales (CPoN)';
  @override
  String get description => 'CPoN 1 à 3, hémorragie ANTE-partum, HPP, examen puerpéral et état du nouveau-né.';
  @override
  String get regle =>
      'Trois séances — CPoN 1 (6 h–24 h), CPoN 2 (J6–J14), CPoN 3 (6ᵉ semaine). L’hémorragie ANTE-PARTUM est LA variable nouvelle du rapport : elle corrèle les complications puerpérales aux hémorragies du 3ᵉ trimestre (placenta praevia, HRP, rupture utérine) — sans elle, le suivi post-natal ignore l’antécédent qui le commande.';

  static String _seance(Object? code) => matTypeCpon(code)?['label'] as String? ?? '$code';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    Fiche fiche(BuildContext ctx, Fiche v, Fiche? e) {
      matRattacher(v, matFemmes(c.magasin));
      v['reference'] = e?['reference'] ?? numeroSuivant('maternite.cpon', date: v['date'], existants: c.magasin.collection('cpon').toutes);
      final effacer = !matVrai(v['hemorragieAntePartum']);
      if (effacer) v['etiologieAnte'] = null;
      final r = matSansNuls(v);
      // À l'édition, le patch est FUSIONNÉ : sans la clé nulle, l'ancienne étiologie resterait au magasin.
      if (effacer && e != null) r['etiologieAnte'] = null;
      return r;
    }

    return CrudMat(
      collection: c.magasin.collection('cpon'),
      entite: 'consultation post-natale',
      entiteP: 'consultations post-natales',
      prefixeId: 'CPO',
      triInitial: 'date',
      sensInitial: 'desc',
      colonnes: [
        _ref('N°'),
        _date('date', 'Date'),
        _patientLigne('Accouchée'),
        ColonneTableau(cle: 'type', libelle: 'Séance', texte: (r) => _seance(r['type']), rendu: (_, r) => BadgeSigh(_seance(r['type']), ton: TonSigh.navy)),
        ColonneTableau(
            cle: 'hemorragieAntePartum',
            libelle: 'Hémorragie ANTE-partum',
            texte: (r) => matVrai(r['hemorragieAntePartum']) ? 'OUI — ${r['etiologieAnte'] ?? 'étiologie à préciser'}' : 'Non',
            rendu: (_, r) => matVrai(r['hemorragieAntePartum'])
                ? BadgeSigh('OUI — ${r['etiologieAnte'] ?? 'étiologie à préciser'}', ton: TonSigh.danger)
                : matMuet('Non')),
        _oui('hpp', 'HPP', 'HPP', TonSigh.danger, 'Non'),
        _oui('conseilPF', 'Conseil PF', 'Fait', TonSigh.succes, '—'),
        const ColonneTableau(cle: 'sageFemme', libelle: 'Sage-femme'),
      ],
      champs: (m) => [
        ChampDef(nom: 'patientCode', libelle: 'Accouchée', type: TypeChamp.select, requis: true, options: matOptionsFemmes(m), col: ColChamp.plein, creation: matCreationPatiente),
        const ChampDef(nom: 'date', libelle: 'Date de la consultation', type: TypeChamp.date, requis: true),
        ChampDef(
            nom: 'type',
            libelle: 'Séance',
            type: TypeChamp.select,
            requis: true,
            options: [for (final t in matTypesCpon) OptionChamp('${t['code']}', '${t['label']} — ${t['fenetre']}')]),
        const ChampDef.section('Hémorragies — la variable nouvelle du rapport'),
        const ChampDef(nom: 'hemorragieAntePartum', libelle: 'Hémorragie ANTE-partum (3ᵉ trimestre)', type: TypeChamp.case_),
        ChampDef(
            nom: 'etiologieAnte',
            libelle: 'Étiologie (si hémorragie ante-partum)',
            type: TypeChamp.select,
            options: _opts(ListesReference.valeurs('listes.m4.etiologiesHemorragieAntePartum'))),
        const ChampDef(nom: 'hpp', libelle: 'Hémorragie du post-partum (HPP)', type: TypeChamp.case_),
        const ChampDef.section('Examen et suites'),
        const ChampDef(
            nom: 'examen', libelle: 'Examen clinique (TA, T°, utérus, lochies, seins)', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
        const ChampDef(nom: 'supplementation', libelle: 'Supplémentation (Vit A, fer, folates)'),
        const ChampDef(nom: 'conseilPF', libelle: 'Conseil et adoption PF post-partum', type: TypeChamp.case_),
        const ChampDef(
            nom: 'etatNouveauNe', libelle: 'État du nouveau-né (poids, ictère, cordon, allaitement)', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
        ChampDef(nom: 'sageFemme', libelle: 'Sage-femme', type: TypeChamp.select, requis: true, options: matSagesFemmes(m)),
      ],
      valeursInitiales: () => {},
      refuser: (v) => matRefusCpon(hemorragieAntePartum: v['hemorragieAntePartum'] == true, etiologie: v['etiologieAnte']),
      transformer: (ctx, v) => fiche(ctx, v, null),
      transformerExistante: fiche,
      referenceToast: (f) => '${f['reference'] ?? ''}',
      filtres: [
        FiltreTableau(nom: 'type', libelle: 'Séance', options: [for (final t in matTypesCpon) OptionChamp('${t['code']}', '${t['label']}')]),
        _oneNon('hemorragieAntePartum', 'Hémorragie ante-partum', 'Oui', 'Non', (r) => matVrai(r['hemorragieAntePartum'])),
      ],
      kpis: (ctx, rows) => [
        _kpi('CPoN enregistrées', matNombre(rows.length), LucideIcons.stethoscope, TonSigh.navy),
        _kpi('Hémorragies ante-partum', matNombre(rows.where((r) => matVrai(r['hemorragieAntePartum'])).length), LucideIcons.droplets, TonSigh.danger,
            '★ variable nouvelle du rapport'),
        _kpi('HPP', matNombre(rows.where((r) => matVrai(r['hpp'])).length), LucideIcons.droplet, TonSigh.attention),
        _kpi('Conseils PF donnés', matPct(rows.where((r) => matVrai(r['conseilPF'])).length, rows.length), LucideIcons.heartHandshake, TonSigh.succes),
      ],
      etat: (ctx, r) {
        final t = matTypeCpon(r['type']);
        matImprimer(ctx,
            titre: 'Consultation post-natale',
            sousTitre: '${_seance(r['type'])} — ${r['reference']}',
            cartouche: [
              ('Accouchée', '${r['patient']}'),
              ('Dossier', '${r['patientCode']}'),
              ('Date', matDateFR(r['date'])),
              ('Séance', t != null ? '${t['label']} (${t['fenetre']})' : '${r['type']}'),
              ('Sage-femme', '${r['sageFemme'] ?? ''}'),
              ('Accouchement', matOuTiret(r['accouchementRef'])),
            ],
            blocs: [
              matBlocRubriques([
                ('Hémorragie ANTE-partum', matVrai(r['hemorragieAntePartum']) ? 'OUI — ${r['etiologieAnte'] ?? ''}' : 'Non'),
                ('Hémorragie du post-partum (HPP)', matVrai(r['hpp']) ? 'OUI' : 'Non'),
                ('Examen clinique', matOuTiret(r['examen'])),
                ('Supplémentation', matOuTiret(r['supplementation'])),
                ('Conseil PF post-partum', matVrai(r['conseilPF']) ? 'Donné' : 'Non'),
                ('État du nouveau-né', matOuTiret(r['etatNouveauNe'])),
              ], libelleValeur: 'Valeur')
            ],
            signatures: [Signature('La Sage-femme', nom: '${r['sageFemme'] ?? ''}')]);
      },
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m4-planification — 15 méthodes, codification A/N (Module H)
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranPlanification extends StatelessWidget with EcranMaquette {
  const EcranPlanification({super.key});
  @override
  String get titre => 'Planification familiale';
  @override
  String get description => 'Registre PF : 15 méthodes contraceptives, codification A/N, rendez-vous de renouvellement.';
  @override
  String get regle =>
      'Choix exclusif parmi les 15 méthodes du rapport ; la colonne A/N suit la codification nationale — A = nouvelle acceptante, N = ancienne (renouvellement ou changement). Les actes de PF sont non couverts par les assurances : la grille tarifaire le porte en toutes lettres.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    Fiche fiche(BuildContext ctx, Fiche v, Fiche? e) {
      matRattacher(v, matFemmes(c.magasin));
      v['reference'] = e?['reference'] ?? numeroSuivant('maternite.planification', date: v['date'], existants: c.magasin.collection('planificationFamiliale').toutes);
      v['methodeLabel'] = matMethodePf(v['methode'])?['label'] ?? v['methode'];
      // Le produit remis (10/12/2026) ne s'écrit que choisi.
      if ('${v['produitId'] ?? ''}'.isEmpty) {
        v.remove('produitId');
        v.remove('quantite');
      } else if ('${v['quantite'] ?? ''}'.isEmpty) {
        v['quantite'] = 1;
      }
      // Prochain rendez-vous VIDE : calculé d'après la méthode (durées de renouvellement réglables, Direction 09/12/2026, à valider par la sage-femme).
      if ('${v['rdv'] ?? ''}'.isEmpty) {
        final durees = matParametreTexte(reglageTexteA(c.magasin.collection(parCollectionParametres).toutes, cleMatPfDurees, iso(c.aujourdhui)), cleMatPfDurees);
        v['rdv'] = matDateRenouvellementPf(v['date'], v['methode'], durees);
        if (v['rdv'] != null) v['rdvCalcule'] = true;
      }
      return matSansNuls(v);
    }

    return CrudMat(
      collection: c.magasin.collection('planificationFamiliale'),
      entite: 'consultation PF',
      entiteP: 'consultations PF',
      prefixeId: 'PLF',
      triInitial: 'date',
      sensInitial: 'desc',
      plageChamp: 'date',
      colonnes: [
        _ref('N°'),
        _date('date', 'Date'),
        _patientLigne('Cliente'),
        ColonneTableau(
            cle: 'acceptante',
            libelle: 'A/N',
            texte: (r) => r['acceptante'] == 'A' ? 'A — nouvelle' : 'N — ancienne',
            rendu: (_, r) => BadgeSigh(r['acceptante'] == 'A' ? 'A — nouvelle' : 'N — ancienne', ton: r['acceptante'] == 'A' ? TonSigh.succes : TonSigh.info)),
        ColonneTableau(
            cle: 'methode',
            libelle: 'Méthode adoptée',
            texte: (r) => '${r['methodeLabel'] ?? r['methode'] ?? ''}${matMethodePf(r['methode']) != null ? ' ${matMethodePf(r['methode'])!['categorie']}' : ''}',
            rendu: (_, r) {
              final m = matMethodePf(r['methode']);
              return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('${r['methodeLabel'] ?? r['methode'] ?? ''}', style: const TextStyle(color: JetonsShell.slate800, fontSize: 14)),
                if (m != null) matMuet('${m['categorie']}'),
              ]);
            }),
        ColonneTableau(cle: 'rdv', libelle: 'Prochain RDV', sansCoupure: true, texte: (r) => matVrai(r['rdv']) ? matDateFR(r['rdv']) : '—'),
        const ColonneTableau(cle: 'sageFemme', libelle: 'Sage-femme'),
      ],
      champs: (m) => [
        ChampDef(nom: 'patientCode', libelle: 'Cliente', type: TypeChamp.select, requis: true, options: matOptionsFemmes(m), col: ColChamp.plein, creation: matCreationPatiente),
        const ChampDef(nom: 'date', libelle: 'Date', type: TypeChamp.date, requis: true),
        ChampDef(
            nom: 'acceptante',
            libelle: 'Statut d’acceptante (A/N)',
            type: TypeChamp.select,
            requis: true,
            options: [for (final s in matStatutsAcceptante) OptionChamp('${s['code']}', '${s['label']}')]),
        ChampDef(
            nom: 'methode',
            libelle: 'Méthode contraceptive adoptée',
            type: TypeChamp.select,
            requis: true,
            col: ColChamp.plein,
            options: [for (final x in matMethodesPf) OptionChamp('${x['code']}', '${x['label']}')],
            aide: 'Les 15 méthodes du rapport, en choix exclusif.'),
        const ChampDef(nom: 'methodeAnterieure', libelle: 'Méthode antérieure utilisée'),
        const ChampDef(nom: 'ddr', libelle: 'Date des dernières règles (DDR)', type: TypeChamp.date),
        const ChampDef(nom: 'constantes', libelle: 'Constantes (poids, TA, IMC)'),
        const ChampDef(
            nom: 'rdv',
            libelle: 'Prochain rendez-vous',
            type: TypeChamp.date,
            aide: 'Vide : calculé d’après la méthode (durées réglables, à valider par la sage-femme).'),
        ChampDef(nom: 'sageFemme', libelle: 'Sage-femme', type: TypeChamp.select, requis: true, options: matSagesFemmes(m)),
        // LE DÉSTOCKAGE PAR LOT FEFO (décision de l'utilisateur du 10/12/2026) : l'article de la méthode sort du stock (premier lot à périmer, RG-05 ; RG-03 : jamais négatif) à
        // l'enregistrement de la consultation ; le lot servi est repris sur la fiche. Facultatif (méthode sans produit, produit hors stock).
        const ChampDef.section('Produit remis (déstockage par lot FEFO)'),
        ChampDef(
            nom: 'produitId',
            libelle: 'Article du stock',
            type: TypeChamp.select,
            col: ColChamp.plein,
            options: matOptionsArticlesSoin(m, RegExp(r'contracep|pilule|implan|jadelle|st[ée]rilet|\bdiu\b|injectable|depo|noristerat|pr[ée]servatif|condom', caseSensitive: false)),
            aide: 'Choisi : la quantité sort du lot qui périme le premier ; stock insuffisant, rien n’est enregistré et le refus le dit.'),
        const ChampDef(nom: 'quantite', libelle: 'Quantité remise', type: TypeChamp.nombre, indicatif: '1'),
      ],
      valeursInitiales: () => {},
      transformer: (ctx, v) => fiche(ctx, v, null),
      transformerExistante: fiche,
      // RG-03 contrôlé AVANT l'écriture : la sortie FEFO est essayée à blanc (rien n'est écrit), son refus se nomme.
      refuserFiche: (v, e) {
        final p = '${v['produitId'] ?? ''}';
        if (e != null || p.isEmpty) return null;
        try {
          stkSortieSoinFefo(
              produitId: p,
              quantite: num.tryParse('${v['quantite'] ?? ''}'.replaceAll(',', '.')) ?? 1,
              produits: c.magasin.collection('produits').actives,
              lots: c.magasin.collection('lots').actives,
              mouvementsExistants: const [],
              destination: '-',
              justificatif: '-',
              circuit: 'soins_maternite',
              libelle: '-',
              instant: c.aujourdhui.toUtc().toIso8601String(),
              utilisateur: '-');
          return null;
        } on StkRefus catch (x) {
          return '${x.code} : ${x.motif} ${x.geste}';
        }
      },
      apresCreation: (ctx, f) {
        final p = '${f['produitId'] ?? ''}';
        if (p.isEmpty) return (annuler: null, message: null);
        final s = matSortieStockSoin(c,
            produitId: p,
            quantite: num.tryParse('${f['quantite'] ?? ''}'.replaceAll(',', '.')) ?? 1,
            destination: '${f['patient'] ?? ''}',
            justificatif: 'Planification familiale ${f['reference'] ?? f['id']}',
            circuit: 'soins_maternite',
            libelle: 'Planification familiale');
        if (s.refus != null) return (annuler: null, message: 'déstockage refusé : ${s.refus}');
        final annulerFiche = c.magasin.collection('planificationFamiliale').mettreAJour(f['id'], {if (s.lots != null) 'lot': s.lots, 'mouvementsStock': s.mouvements});
        return (
          annuler: () {
            annulerFiche();
            s.annuler?.call();
          },
          message: 'sortie du stock${s.lots == null ? ' (sans lot suivi)' : ', lot ${s.lots}'}'
        );
      },
      referenceToast: (f) => '${f['reference'] ?? ''}',
      filtres: [
        FiltreTableau(nom: 'acceptante', libelle: 'A/N', options: const [OptionChamp('A', 'Nouvelles acceptantes (A)'), OptionChamp('N', 'Anciennes (N)')]),
        FiltreTableau(nom: 'methode', libelle: 'Méthode', options: [for (final x in matMethodesPf) OptionChamp('${x['code']}', '${x['label']}')]),
      ],
      kpis: (ctx, rows) => [
        _kpi('Consultations PF', matNombre(rows.length), LucideIcons.heartHandshake, TonSigh.navy),
        _kpi('Nouvelles acceptantes (A)', matNombre(rows.where((r) => r['acceptante'] == 'A').length), LucideIcons.userPlus, TonSigh.succes,
            'Indicateur DHIS2 — taux d’acceptation'),
        _kpi('Méthodes longue durée',
            matNombre(rows.where((r) => RegExp('Longue').hasMatch('${matMethodePf(r['methode'])?['categorie'] ?? ''}')).length), LucideIcons.calendarRange, TonSigh.info),
        _kpi('Méthodes distinctes', '${matNombre({for (final r in rows) '${r['methode']}'}.length)} / 15', LucideIcons.listChecks, TonSigh.neutre),
      ],
      etat: (ctx, r) {
        final m = matMethodePf(r['methode']);
        matImprimer(ctx,
            titre: 'Fiche de planification familiale',
            sousTitre: '${r['reference']}',
            cartouche: [
              ('Cliente', '${r['patient']}'),
              ('Dossier', '${r['patientCode']}'),
              ('Date', matDateFR(r['date'])),
              ('Statut', r['acceptante'] == 'A' ? 'A — nouvelle acceptante' : 'N — ancienne acceptante'),
              ('Sage-femme', '${r['sageFemme'] ?? ''}'),
              ('Prochain RDV', matVrai(r['rdv']) ? matDateFR(r['rdv']) : '—'),
            ],
            blocs: [
              matBlocRubriques([
                ('Méthode adoptée', '${r['methodeLabel'] ?? r['methode']}'),
                ('Catégorie', m == null ? '—' : '${m['categorie']}'),
                ('Spécification', m == null ? '—' : '${m['specification']}'),
                ('Méthode antérieure', matOuTiret(r['methodeAnterieure'])),
                ('DDR', matVrai(r['ddr']) ? matDateFR(r['ddr']) : '—'),
                ('Constantes', matOuTiret(r['constantes'])),
              ], libelleValeur: 'Valeur')
            ],
            signatures: [Signature('La Sage-femme', nom: '${r['sageFemme'] ?? ''}')]);
      },
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m4-sonu — registre SONUB / SONUC (Module F)
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranSonu extends StatelessWidget with EcranMaquette {
  const EcranSonu({super.key});
  @override
  String get titre => 'Registre SONUB / SONUC';
  @override
  String get description => 'Urgences obstétricales et néonatales : les 10 fonctions officielles, gestes horodatés, évolution.';
  @override
  String get regle =>
      'Les 7 fonctions SONUB (base) et les 3 SONUC (transfusion, chirurgie obstétricale, césarienne) du rapport, en liste fermée, plus une case « autre geste » en texte libre horodaté. C’est la cotation exacte des gestes d’urgence vitale posés — elle classe la structure SONUB ou SONUC dans les rapports nationaux.';

  static List<int> _fonctions(Object? v) => [for (final x in (v as List? ?? const [])) matNum(x)?.toInt() ?? 0];

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    Fiche fiche(BuildContext ctx, Fiche v, Fiche? e) {
      matRattacher(v, matFemmes(c.magasin));
      v['reference'] = e?['reference'] ?? numeroSuivant('maternite.sonu', date: v['date'], existants: c.magasin.collection('registreSONU').toutes);
      v['fonctions'] = (_fonctions(v['fonctions'])..sort());
      _nombres(v, const ['gestite', 'parite']);
      matRecomposerDateHeure(v, 'dateHeure');
      return matSansNuls(v);
    }

    bool sonuc(Fiche r) => _fonctions(r['fonctions']).any((n) => n >= 8);
    return CrudMat(
      // EXPORT DU RAPPORT MENSUEL SONU (Direction, 07/12/2026) : les actes du mois en cours, sans donnée nominative, totalisés par fonction signalétique.
      apresTableau: (ctx) => Align(
          alignment: Alignment.centerLeft,
          child: BoutonSigh(
              key: const Key('sonu:exporter'),
              libelle: 'Exporter le rapport mensuel SONU (CSV)',
              icone: LucideIcons.fileDown,
              variante: VarianteBouton.secondaire,
              onPressed: () => exporterSonu(ctx, c))),
      // CANEVAS PROVISOIRE DHIS2 / SNIGS (Direction, 09/12/2026) : les indicateurs mensuels de la maternité, sans donnée nominative, « provisoire, à valider » dit à l'écran.
      // + les trous justifiés en tête du registre et « Clore les plages de l'année » sur la mère (`enteteRegistre`, décision du 10/12/2026).
      intro: (ctx) => enteteRegistre(ctx, c, 'registreSONU',
          suite: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
            BoutonSigh(
                key: const Key('maternite:indicateurs'),
                libelle: 'Indicateurs du mois (DHIS2 / SNIGS, CSV)',
                icone: LucideIcons.fileDown,
                variante: VarianteBouton.secondaire,
                taille: TailleBouton.sm,
                onPressed: () => exporterIndicateursMaternite(ctx, c)),
            matMuet(matMentionCanevasIndicateurs),
          ])),
      collection: c.magasin.collection('registreSONU'),
      entite: 'urgence obstétricale',
      entiteP: 'urgences obstétricales',
      prefixeId: 'SON',
      triInitial: 'dateHeure',
      sensInitial: 'desc',
      colonnes: [
        _ref('N°'),
        ColonneTableau(
            cle: 'dateHeure', libelle: 'Arrivée', sansCoupure: true, valeur: (r) => matMs(r['dateHeure']), texte: (r) => matDateHeure(r['dateHeure'])),
        _patientLigne('Patiente'),
        ColonneTableau(
            cle: 'evacuation',
            libelle: 'Provenance',
            texte: (r) => matVrai(r['evacuation']) ? 'Évacuée — ${r['provenance'] ?? ''}' : 'Venue d’elle-même',
            rendu: (_, r) => matVrai(r['evacuation'])
                ? BadgeSigh('Évacuée — ${r['provenance'] ?? ''}', ton: TonSigh.attention)
                : const Text('Venue d’elle-même', style: TextStyle(color: JetonsShell.slate500, fontSize: 12))),
        ColonneTableau(
            cle: 'fonctions',
            libelle: 'Fonctions SONU posées',
            texte: (r) => [for (final n in _fonctions(r['fonctions'])) '$n — ${matFonctionSonu(n)?['label'] ?? ''}'].join(' '),
            rendu: (_, r) => matBadges([
                  for (final n in _fonctions(r['fonctions']))
                    ('$n — ${matFonctionSonu(n)?['label'] ?? ''}', matFonctionSonu(n)?['type'] == 'SONUC' ? TonSigh.danger : TonSigh.info)
                ])),
        ColonneTableau(
            cle: 'evolution',
            libelle: 'Évolution',
            texte: (r) => matOuTiret(r['evolution']),
            rendu: (_, r) => BadgeSigh(matOuTiret(r['evolution']),
                ton: r['evolution'] == 'Favorable' ? TonSigh.succes : (r['evolution'] == 'Décédée' ? TonSigh.danger : TonSigh.attention))),
        const ColonneTableau(cle: 'agent', libelle: 'Agent'),
      ],
      champs: (m) => [
        ChampDef(nom: 'patientCode', libelle: 'Patiente', type: TypeChamp.select, requis: true, options: matOptionsFemmes(m), col: ColChamp.plein, creation: matCreationPatiente),
        ...matChampsDateHeure('dateHeure', 'Date et heure d’arrivée'),
        const ChampDef(nom: 'gestite', libelle: 'Gestité', type: TypeChamp.nombre),
        const ChampDef(nom: 'parite', libelle: 'Parité', type: TypeChamp.nombre),
        const ChampDef(nom: 'evacuation', libelle: 'Évacuée d’une autre structure', type: TypeChamp.case_),
        const ChampDef(nom: 'provenance', libelle: 'Provenance (CS / localité)'),
        const ChampDef(nom: 'diagnosticEvacuation', libelle: 'Diagnostic d’évacuation'),
        const ChampDef(nom: 'heureAbordVeineux', libelle: 'Heure de l’abord veineux', indicatif: '08h15'),
        const ChampDef.section('Les 10 fonctions SONU — diagnostic après examen'),
        ChampDef(
            nom: 'fonctions',
            libelle: 'Fonctions posées',
            type: TypeChamp.multiselect,
            requis: true,
            col: ColChamp.plein,
            options: [for (final f in matFonctionsSonu) OptionChamp('${f['num']}', '${f['num']} — ${f['label']} (${f['type']})')]),
        const ChampDef(nom: 'autreGeste', libelle: 'Autre geste SONU (texte libre)', col: ColChamp.plein),
        const ChampDef(nom: 'heureFinGestes', libelle: 'Heure de fin des gestes', indicatif: '10h40'),
        const ChampDef.section('Issue'),
        ChampDef(nom: 'evolution', libelle: 'Évolution', type: TypeChamp.select, requis: true, options: _opts(const ['Favorable', 'Référée', 'Décédée'])),
        ChampDef(nom: 'agent', libelle: 'Agent (nom et qualification)', type: TypeChamp.select, requis: true, options: matSagesFemmes(m)),
      ],
      valeursInitiales: () => {},
      valeursEdition: (f) => {...matValeursEdition(f, const ['dateHeure']), 'fonctions': [for (final n in _fonctions(f['fonctions'])) '$n']},
      transformer: (ctx, v) => fiche(ctx, v, null),
      transformerExistante: fiche,
      referenceToast: (f) => '${f['reference'] ?? ''}',
      filtres: [
        FiltreTableau(
            nom: 'niveau',
            libelle: 'Niveau',
            options: const [OptionChamp('sonub', 'SONUB seulement (1-7)'), OptionChamp('sonuc', 'Avec fonction SONUC (8-10)')],
            correspond: (r, v) => v == 'sonuc' ? sonuc(r) : !sonuc(r)),
        FiltreTableau(nom: 'evolution', libelle: 'Évolution', options: _opts(const ['Favorable', 'Référée', 'Décédée'])),
      ],
      kpis: (ctx, rows) => [
        _kpi('Urgences enregistrées', matNombre(rows.length), LucideIcons.siren, TonSigh.danger),
        _kpi('Avec fonction SONUC', matNombre(rows.where(sonuc).length), LucideIcons.building2, TonSigh.attention, 'transfusion, chirurgie, césarienne'),
        _kpi('Réanimations nouveau-né (f7)', matNombre(rows.where((r) => _fonctions(r['fonctions']).contains(7)).length), LucideIcons.baby, TonSigh.info),
        _kpi('Évolutions favorables', matPct(rows.where((r) => r['evolution'] == 'Favorable').length, rows.length), LucideIcons.heart, TonSigh.succes),
      ],
      etat: (ctx, r) => matImprimer(ctx,
          titre: 'Registre SONUB / SONUC — fiche d’urgence',
          sousTitre: '${r['reference']}',
          cartouche: [
            ('Patiente', '${r['patient']}'),
            ('Dossier', '${r['patientCode']}'),
            ('Arrivée', matDateHeure(r['dateHeure'])),
            ('Gestité / parité', '${r['gestite'] != null ? matTexteNombre(r['gestite']) : '—'} / ${r['parite'] != null ? matTexteNombre(r['parite']) : '—'}'),
            ('Provenance', matVrai(r['evacuation']) ? 'Évacuée — ${r['provenance'] ?? ''}' : 'Venue d’elle-même'),
            ('Évolution', '${r['evolution'] ?? ''}'),
          ],
          blocs: [
            BlocTableau(TableauEtat(colonnes: [
              ColonneEtat(libelle: 'N°', valeur: (l) => '${l['n']}', droite: true),
              ColonneEtat(libelle: 'Fonction SONU posée', valeur: (l) => matFonctionSonu(l['n'])?['label'] ?? '${l['n']}'),
              ColonneEtat(libelle: 'Type', valeur: (l) => matFonctionSonu(l['n'])?['type'] ?? '—'),
            ], lignes: [
              for (final n in _fonctions(r['fonctions'])) {'n': n}
            ])),
            matBlocRubriques([
              ('Diagnostic d’évacuation', matOuTiret(r['diagnosticEvacuation'])),
              ('Heure de l’abord veineux', matOuTiret(r['heureAbordVeineux'])),
              ('Autre geste SONU', matOuTiret(r['autreGeste'])),
              ('Heure de fin des gestes', matOuTiret(r['heureFinGestes'])),
            ], libelleValeur: 'Valeur'),
          ],
          signatures: [Signature('L’Agent', nom: '${r['agent'] ?? ''}', mention: 'Nom, prénom et qualification')]),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m4-ptme — registre quadripartite (Module I)
// ---------------------------------------------------------------------------------------------------------------------------------------------

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m4-ptme — listes du registre papier national « Registre suivi des activités prénatales PTME »
// Aucune de ces listes n'a de source dans le référentiel : elles reprennent les codes imprimés sur le registre papier national que la sage-femme remplit.
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Catégorie : N = nouvelle, A = ancienne.
const ptmeCategories = [OptionChamp('N', 'N — nouvelle'), OptionChamp('A', 'A — ancienne')];

/// Niveau d'étude : NS = non scolarisée, P = primaire, S = secondaire, Sup = supérieur.
const ptmeNiveauxEtude = [
  OptionChamp('NS', 'NS — non scolarisée'),
  OptionChamp('P', 'P — primaire'),
  OptionChamp('S', 'S — secondaire'),
  OptionChamp('Sup', 'Sup — supérieur'),
];

/// État matrimonial : C célibataire, UL union libre, M mariée, D divorcée, S séparée, V veuve.
const ptmeEtatsMatrimoniaux = [
  OptionChamp('C', 'C — célibataire'),
  OptionChamp('UL', 'UL — union libre'),
  OptionChamp('M', 'M — mariée'),
  OptionChamp('D', 'D — divorcée'),
  OptionChamp('S', 'S — séparée'),
  OptionChamp('V', 'V — veuve'),
];

const ptmeDepistages = [OptionChamp('Non fait'), OptionChamp('Fait')];
const ptmeOuiNon = [OptionChamp('Oui'), OptionChamp('Non')];
const ptmeResultatsVih = [OptionChamp('P', 'P — positif'), OptionChamp('N', 'N — négatif'), OptionChamp('I', 'I — indéterminé')];
const ptmeResultatsPN = [OptionChamp('P', 'P — positif'), OptionChamp('N', 'N — négatif')];
const ptmeStatutsConjoint = [OptionChamp('P', 'P — positif'), OptionChamp('N', 'N — négatif'), OptionChamp('I', 'I — indéterminé ou inconnu')];

/// Tranche d'âge du registre papier (`-15`, `15-24`, `25-49`, `50+`), CALCULÉE depuis la date de naissance du dossier patient à la date de la fiche ; jamais saisie.
String ptmeTrancheAge(Object? naissance, DateTime auj) {
  final a = matAge(naissance, auj);
  if (a == null) return 'Âge inconnu';
  if (a < 15) return '-15';
  if (a < 25) return '15-24';
  if (a < 50) return '25-49';
  return '50+';
}

/// N° d'ordre mensuel du registre papier : rang de la fiche parmi celles de son mois (selon la date, puis l'ordre de saisie) ; `null` si la fiche n'a pas de date.
int? ptmeOrdreMensuel(Iterable<Fiche> toutes, Fiche r) {
  String mois(Object? d) => '${d ?? ''}'.length >= 7 ? '$d'.substring(0, 7) : '';
  final m = mois(r['date']);
  if (m.isEmpty) return null;
  String cle(Fiche x) => '${x['date']}|${x['_creeLe'] ?? ''}|${x['reference'] ?? ''}';
  var rang = 1;
  for (final x in toutes) {
    if (x['id'] == r['id'] || mois(x['date']) != m) continue;
    if (cle(x).compareTo(cle(r)) < 0) rang++;
  }
  return rang;
}

/// Les champs ajoutés pour le registre papier (les fiches d'avant ne les portent pas).
const ptmeChampsRegistre = {
  'categorie', 'nationalite', 'niveauEtude', 'etatMatrimonial', 'profession', 'carre', 'maison', 'depT1', 'depT2', 'depT3', 'depHepB', 'vihResultat',
  'traitementSyphilis', 'chargeViraleFaite', 'chargeViraleValeur', 'signesTb', 'pecVihDate', 'pecVihCode', 'statutVihConjoint', 'cessionArv',
};

String _ptmeDepistage(Fiche r) {
  String t(String k) => matPresent(r[k]) ? '${r[k]}' : '—';
  return 'T1 ${t('depT1')} · T2 ${t('depT2')} · T3 ${t('depT3')}';
}

String _ptmeResultats(Fiche r) =>
    'Syph. ${matOuTiret(r['syphilis'])} · VIH ${matOuTiret(r['vihResultat'])} · Ag HBs ${matOuTiret(r['agHbs'])}';

class EcranPtme extends StatelessWidget with EcranMaquette {
  const EcranPtme({super.key});
  @override
  String get titre => 'Registre PTME';
  @override
  String get description => 'Prévention de la transmission mère-enfant : dépistage, protocole, enfants exposés, dispensation ARV.';
  @override
  String get regle =>
      'Aligné sur le registre papier national des activités prénatales PTME (date, n° d’ordre mensuel et tranche d’âge calculés, jamais saisis). Quatre volets : 1 dépistage triple (VIH, Ag HBs, syphilis), 2 protocole et allaitement, 3 enfants exposés (PCR-1 à 6 semaines, PCR-2 à 9 mois, sérologie à 18 mois), 4 dispensation mensuelle des ARV. Données parmi les plus sensibles du dossier — le cloisonnement RBAC de M4 s’applique pleinement.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final p = matPtme;
    // LA CONFIDENTIALITÉ PTME (décision de l'utilisateur du 10/12/2026) : la catégorie de données sensibles « Statut VIH et suivi PTME » (`ptme_vih`), décidée par rôle comme
    // les autres (« Rôles & permissions », onglet « Données sensibles ») ; un agent NON habilité voit la fiche sous son CODE CONFIDENTIEL, sans le nom ni les données, et l'écran
    // le dit. Le moteur de la file OCR et les exports suivent la même catégorie.
    final acces = AccesSensible.de(c);
    final habilite = acces.peut('ptme_vih');
    String cache(String texte) => habilite ? texte : acces.mention('ptme_vih');
    Fiche fiche(BuildContext ctx, Fiche v, Fiche? e) {
      matRattacher(v, matFemmes(c.magasin));
      v['reference'] = e?['reference'] ?? numeroSuivant('maternite.ptme', date: v['date'], existants: c.magasin.collection('ptme').toutes);
      // Le CODE CONFIDENTIEL : attribué une fois (rang annuel, format réglé « à valider »), jamais modifié ; une fiche d'avant le reçoit à sa première correction.
      if ('${e?['codeConfidentiel'] ?? ''}'.isNotEmpty) {
        for (final k in const ['codeConfidentiel', 'rangCodeConfidentiel', 'anneeCodeConfidentiel']) {
          v[k] = e![k];
        }
      } else {
        final cc = matCodeConfidentielPtme(c.magasin.collection('ptme').toutes, DateTime.tryParse('${v['date'] ?? ''}') ?? c.aujourdhui,
            format: matParametreTexte(reglageTexteA(c.magasin.collection(parCollectionParametres).toutes, cleMatFormatCodePtme, iso(c.aujourdhui)), cleMatFormatCodePtme));
        v.addAll({'codeConfidentiel': cc.code, 'rangCodeConfidentiel': cc.rang, 'anneeCodeConfidentiel': cc.annee});
      }
      // À la création, un champ du registre papier resté vide n'est pas écrit ; à l'édition, il traverse pour effacer l'ancienne valeur.
      if (e == null) v.removeWhere((k, x) => x == '' && ptmeChampsRegistre.contains(k));
      return matSansNuls(v);
    }

    List<String> liste(String k) => _liste(p[k]);
    Iterable<Fiche> toutes() => c.magasin.collection('ptme').actives;
    DateTime dateFiche(Fiche r) => DateTime.tryParse('${r['date'] ?? ''}') ?? c.aujourdhui;
    return CrudMat(
      // EXPORT DES INDICATEURS PTME ANONYMISÉS (Direction, 07/12/2026) : aucun nom, aucun code patient, aucun téléphone ; un code d'anonymat par ligne.
      apresTableau: (ctx) => Align(
          alignment: Alignment.centerLeft,
          child: BoutonSigh(
              key: const Key('ptme:exporter'),
              libelle: 'Exporter les indicateurs PTME anonymisés (CSV)',
              icone: LucideIcons.fileDown,
              variante: VarianteBouton.secondaire,
              onPressed: () => exporterPtme(ctx, c))),
      collection: c.magasin.collection('ptme'),
      entite: 'fiche PTME',
      entiteP: 'fiches PTME',
      prefixeId: 'PTM',
      triInitial: 'reference',
      // L'écran DIT la restriction (10/12/2026) : ni nom ni donnée VIH pour un profil non habilité, la fiche se lit sous son code confidentiel.
      intro: habilite
          ? null
          : (ctx) => matNote(
              'Données PTME restreintes : votre profil n’a pas le droit « Statut VIH et suivi PTME ». Les fiches se lisent sous leur code confidentiel, sans nom ni résultat. Droit à demander à l’administrateur (« Rôles & permissions », onglet « Données sensibles »).',
              ton: TonSigh.attention,
              icone: LucideIcons.lock),
      // Un profil non habilité ne modifie pas une fiche qu'il ne peut pas lire (« Modifier » absent).
      verrouillee: habilite ? null : (_) => true,
      colonnes: [
        _ref('N°'),
        ColonneTableau(cle: 'codeConfidentiel', libelle: 'Code confidentiel', sansCoupure: true, texte: (r) => '${r['codeConfidentiel'] ?? '—'}', rendu: (_, r) => matRef(r['codeConfidentiel'] ?? '—')),
        _date('date', 'Date'),
        ColonneTableau(
            cle: 'ordreMensuel',
            libelle: 'N° d’ordre mensuel',
            droite: true,
            valeur: (r) => ptmeOrdreMensuel(toutes(), r) ?? 0,
            texte: (r) => '${ptmeOrdreMensuel(toutes(), r) ?? '—'}'),
        ColonneTableau(cle: 'patient', libelle: 'Mère suivie', texte: (r) => habilite ? '${r['patient'] ?? ''} — ${r['patientCode'] ?? ''}' : acces.mention('ptme_vih')),
        ColonneTableau(cle: 'categorie', libelle: 'Catégorie', texte: (r) => matOuTiret(r['categorie'])),
        ColonneTableau(
            cle: 'trancheAge',
            libelle: 'Tranche d’âge',
            texte: (r) => ptmeTrancheAge(matPatientDe(c.magasin, r['patientCode'])?['dateNaissance'], dateFiche(r))),
        ColonneTableau(cle: 'depistage', libelle: 'Dépistage', texte: _ptmeDepistage),
        ColonneTableau(cle: 'resultats', libelle: 'Résultats', triable: habilite, texte: (r) => cache(_ptmeResultats(r))),
        ColonneTableau(
            cle: 'chargeVirale',
            libelle: 'Charge virale',
            triable: habilite,
            texte: (r) => cache(matOuTiret(r['chargeVirale'])),
            rendu: (_, r) => habilite
                ? BadgeSigh(matOuTiret(r['chargeVirale']), ton: r['chargeVirale'] == 'Indétectable' ? TonSigh.succes : TonSigh.attention)
                : MentionReservee('ptme_vih')),
        const ColonneTableau(cle: 'allaitement', libelle: 'Allaitement'),
        ColonneTableau(
            cle: 'pcr1',
            libelle: 'Suivi enfant',
            triable: habilite,
            texte: (r) => cache(
                'PCR naissance : ${matVrai(r['pcrNaissance']) ? r['pcrNaissance'] : 'en attente'} PCR-1 (6 sem) : ${matVrai(r['pcr1']) ? r['pcr1'] : 'à faire'} · PCR-2 (9 mois) : ${matVrai(r['pcr2']) ? r['pcr2'] : 'à faire'}')),
        ColonneTableau(
            cle: 'dispensations',
            libelle: 'Dispensations ARV',
            droite: true,
            triable: habilite,
            valeur: (r) => habilite ? ((r['dispensations'] as List?) ?? const []).length : 0,
            texte: (r) {
              if (!habilite) return acces.mention('ptme_vih');
              final l = ((r['dispensations'] as List?) ?? const []);
              return '${l.where((d) => (d as Map)['servie'] == true).length} / ${l.length}';
            }),
      ],
      champs: (m) => [
        ChampDef(nom: 'patientCode', libelle: 'Mère suivie', type: TypeChamp.select, requis: true, options: matOptionsFemmes(m), col: ColChamp.plein, creation: matCreationPatiente),
        const ChampDef(nom: 'date', libelle: 'Date', type: TypeChamp.date, requis: true),
        const ChampDef(
            nom: 'categorie', libelle: 'Catégorie (N = nouvelle, A = ancienne)', type: TypeChamp.select, options: ptmeCategories, sansPreselection: true),
        const ChampDef.section('Identification (registre papier) — le n° d’ordre mensuel et la tranche d’âge se calculent'),
        const ChampDef(nom: 'nationalite', libelle: 'Nationalité'),
        const ChampDef(nom: 'niveauEtude', libelle: 'Niveau d’étude', type: TypeChamp.select, options: ptmeNiveauxEtude, sansPreselection: true),
        const ChampDef(nom: 'etatMatrimonial', libelle: 'État matrimonial', type: TypeChamp.select, options: ptmeEtatsMatrimoniaux, sansPreselection: true),
        const ChampDef(nom: 'profession', libelle: 'Profession de la gestante'),
        const ChampDef(nom: 'carre', libelle: 'Carré / collectivité'),
        const ChampDef(nom: 'maison', libelle: 'Maison'),
        const ChampDef.section('Volet 1 — dépistage VIH-syphilis (CPN)'),
        const ChampDef(nom: 'depT1', libelle: '1er trimestre — syphilis et VIH', type: TypeChamp.select, options: ptmeDepistages, sansPreselection: true),
        const ChampDef(nom: 'depT2', libelle: '2e trimestre — VIH', type: TypeChamp.select, options: ptmeDepistages, sansPreselection: true),
        const ChampDef(nom: 'depT3', libelle: '3e trimestre — VIH', type: TypeChamp.select, options: ptmeDepistages, sansPreselection: true),
        const ChampDef(nom: 'depHepB', libelle: 'Dépistage hépatite B', type: TypeChamp.select, options: ptmeOuiNon, sansPreselection: true),
        const ChampDef(nom: 'vihResultat', libelle: 'Résultat VIH', type: TypeChamp.select, options: ptmeResultatsVih, sansPreselection: true),
        ChampDef(nom: 'vihTrimestre', libelle: 'Trimestre du dépistage VIH', type: TypeChamp.select, options: _opts(const ['1', '2', '3'])),
        ChampDef(nom: 'vihType', libelle: 'Type', type: TypeChamp.select, options: _opts(const ['VIH-1', 'VIH-2', 'VIH-1+2'])),
        ChampDef(nom: 'agHbs', libelle: 'Ag HBs (hépatite B)', type: TypeChamp.select, options: _opts(const ['Négatif', 'Positif'])),
        ChampDef(nom: 'syphilis', libelle: 'Syphilis (TPHA/VDRL)', type: TypeChamp.select, options: _opts(const ['Négatif', 'Positif'])),
        const ChampDef(nom: 'traitementSyphilis', libelle: 'Traitement de la syphilis', type: TypeChamp.select, options: ptmeOuiNon, sansPreselection: true),
        const ChampDef(nom: 'chargeVirale', libelle: 'Charge virale'),
        const ChampDef(nom: 'chargeViraleFaite', libelle: 'Charge virale VIH réalisée', type: TypeChamp.select, options: ptmeOuiNon, sansPreselection: true),
        const ChampDef(nom: 'chargeViraleValeur', libelle: 'Valeur de la charge virale'),
        const ChampDef(
            nom: 'signesTb',
            libelle: 'Signes de la TB recherchés chez les cas positifs (les 5 questions posées)',
            type: TypeChamp.select,
            options: ptmeOuiNon,
            sansPreselection: true),
        const ChampDef(nom: 'pecVihDate', libelle: 'Inscrite en prise en charge VIH — date', type: TypeChamp.date),
        const ChampDef(nom: 'pecVihCode', libelle: 'Inscrite en prise en charge VIH — code'),
        const ChampDef(nom: 'statutVihConjoint', libelle: 'Statut sérologique VIH du conjoint', type: TypeChamp.select, options: ptmeStatutsConjoint, sansPreselection: true),
        const ChampDef.section('Volet 2 — protocole mère et nouveau-né'),
        const ChampDef(nom: 'cessionArv', libelle: 'Cession d’ARV', type: TypeChamp.select, options: ptmeOuiNon, sansPreselection: true),
        const ChampDef(nom: 'protocoleARV', libelle: 'Protocole ARV'),
        ChampDef(nom: 'dureeARV', libelle: 'Durée du traitement', type: TypeChamp.select, options: _opts(liste('dureesARV'))),
        ChampDef(nom: 'allaitement', libelle: 'Mode d’allaitement', type: TypeChamp.select, requis: true, options: _opts(liste('allaitements'))),
        ChampDef(
            nom: 'prophylaxieNN',
            libelle: 'Prophylaxie ARV du nouveau-né',
            type: TypeChamp.select,
            options: [for (final x in (p['prophylaxiesNN'] as List)) OptionChamp('${(x as Map)['code']}', '${x['code']} = ${x['label']}')]),
        const ChampDef.section('Volet 3 — enfant exposé'),
        ChampDef(nom: 'pcrNaissance', libelle: 'PCR à la naissance', type: TypeChamp.select, options: _opts(ListesReference.valeurs('listes.m4.resultatsPcrNaissance'))),
        ChampDef(nom: 'pcr1', libelle: 'PCR-1 (6 semaines)', type: TypeChamp.select, options: _opts(const ['', 'Négatif', 'Positif'])),
        ChampDef(nom: 'pcr2', libelle: 'PCR-2 (9 mois)', type: TypeChamp.select, options: _opts(const ['', 'Négatif', 'Positif'])),
        ChampDef(nom: 'serologie18m', libelle: 'Sérologie VIH (18 mois)', type: TypeChamp.select, options: _opts(const ['', 'Négatif', 'Positif'])),
        const ChampDef(nom: 'ctm', libelle: 'Prophylaxie Cotrimoxazole (CTM)', type: TypeChamp.case_),
        const ChampDef(nom: 'hepBJ0', libelle: 'Vaccination hépatite B à J0', type: TypeChamp.case_),
      ],
      valeursInitiales: () => {'date': iso(c.aujourdhui)},
      transformer: (ctx, v) => fiche(ctx, v, null),
      transformerExistante: fiche,
      referenceToast: (f) => '${f['reference'] ?? ''}',
      kpis: (ctx, rows) => [
        _kpi('Mères suivies', matNombre(rows.length), LucideIcons.shieldCheck, TonSigh.navy),
        _kpi('Charges virales indétectables', matNombre(rows.where((r) => r['chargeVirale'] == 'Indétectable').length), LucideIcons.circleCheck, TonSigh.succes),
        _kpi('PCR-1 rendues', matNombre(rows.where((r) => matVrai(r['pcr1'])).length), LucideIcons.flaskConical, TonSigh.info),
        _kpi('Sous CTM', matNombre(rows.where((r) => matVrai(r['ctm'])).length), LucideIcons.pill, TonSigh.neutre),
      ],
      titreDetail: habilite ? null : (r) => 'Fiche PTME ${r['codeConfidentiel'] ?? ''}',
      sousTitreDetail: habilite ? null : (r) => 'Données restreintes',
      detail: (ctx, r) {
        final disp = [for (final d in ((r['dispensations'] as List?) ?? const [])) (d as Map).cast<String, Object?>()];
        // Profil NON habilité (10/12/2026) : le code confidentiel, la date et la catégorie ; le reste est restreint et l'écran le dit.
        if (!habilite) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            DescListeSigh([
              ('Code confidentiel', '${r['codeConfidentiel'] ?? '—'}'),
              ('Date', matDateFR(r['date'])),
              ('Catégorie', matOuTiret(r['categorie'])),
            ]),
            const SizedBox(height: 16),
            const MentionReservee('ptme_vih'),
          ]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          matNote('Fiche sensible — le détail reste derrière les permissions de M4 ; il ne figure ni dans les notifications, ni dans les alertes sonores.',
              ton: TonSigh.attention, icone: LucideIcons.lock),
          const SizedBox(height: 16),
          DescListeSigh([
            ('Référence', '${r['reference']}'),
            ('Code confidentiel', '${r['codeConfidentiel'] ?? '— (attribué à la prochaine correction)'}'),
            ('Mère', '${r['patient']} — ${r['patientCode']}'),
            ('Date / n° d’ordre mensuel', '${matDateFR(r['date'])} / ${ptmeOrdreMensuel(toutes(), r) ?? '—'}'),
            ('Catégorie', matOuTiret(r['categorie'])),
            ('Tranche d’âge', ptmeTrancheAge(matPatientDe(c.magasin, r['patientCode'])?['dateNaissance'], dateFiche(r))),
            ('Identité', 'Nationalité ${matOuTiret(r['nationalite'])} · étude ${matOuTiret(r['niveauEtude'])} · état matrimonial ${matOuTiret(r['etatMatrimonial'])} · profession ${matOuTiret(r['profession'])}'),
            ('Adresse', 'Quartier ${matOuTiret(matPatientDe(c.magasin, r['patientCode'])?['quartier'])} · carré ${matOuTiret(r['carre'])} · maison ${matOuTiret(r['maison'])}'),
            ('Dépistage par trimestre', _ptmeDepistage(r)),
            ('Hépatite B', 'Dépistage ${matOuTiret(r['depHepB'])} · Ag HBs ${matOuTiret(r['agHbs'])}'),
            ('Résultats', _ptmeResultats(r)),
            ('Traitement syphilis', matOuTiret(r['traitementSyphilis'])),
            ('Charge virale (registre)', 'réalisée ${matOuTiret(r['chargeViraleFaite'])} · valeur ${matOuTiret(r['chargeViraleValeur'])}'),
            ('Signes de la TB (5 questions)', matOuTiret(r['signesTb'])),
            ('Prise en charge VIH', '${matPresent(r['pecVihDate']) ? matDateFR(r['pecVihDate']) : '—'} · code ${matOuTiret(r['pecVihCode'])}'),
            ('VIH du conjoint', matOuTiret(r['statutVihConjoint'])),
            ('Cession d’ARV', matOuTiret(r['cessionArv'])),
            ('Dépistage', 'VIH ${matOuTiret(r['vihType'])} (T${matOuTiret(r['vihTrimestre'])}) · Ag HBs ${matOuTiret(r['agHbs'])} · Syphilis ${matOuTiret(r['syphilis'])}'),
            ('Charge virale', matOuTiret(r['chargeVirale'])),
            ('Protocole', '${matOuTiret(r['protocoleARV'])} — ${matOuTiret(r['dureeARV'])}'),
            ('Allaitement', matOuTiret(r['allaitement'])),
            ('Prophylaxie NN', matOuTiret(r['prophylaxieNN'])),
            ('Enfant exposé',
                'PCR naissance ${matOuTiret(r['pcrNaissance'])} · PCR-1 ${matOuTiret(r['pcr1'])} · PCR-2 ${matOuTiret(r['pcr2'])} · Séro 18 m ${matOuTiret(r['serologie18m'])}'),
            ('CTM / Hép. B J0', '${matVrai(r['ctm']) ? 'CTM' : '—'} / ${matVrai(r['hepBJ0']) ? 'fait' : '—'}'),
          ]),
          const SizedBox(height: 16),
          const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('Volet 4 — dispensation mensuelle des ARV',
                  style: TextStyle(color: JetonsShell.slate900, fontSize: 14, fontWeight: FontWeight.w600))),
          if (disp.isEmpty)
            const VideSigh('Aucune dispensation tracée.', icone: LucideIcons.pill)
          else
            MiniTableauSigh(
                colonnes: [ColonneMini('Mois', (d) => '${d['mois']}'), ColonneMini('Servie', (d) => d['servie'] == true ? 'Oui' : 'MANQUÉE')],
                lignes: disp),
        ]);
      },
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m4-soins-curatifs — Case 27 restructurée (Module E)
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranSoinsCuratifs extends StatelessWidget with EcranMaquette {
  const EcranSoinsCuratifs({super.key});

  /// ADMETTRE EN MATERNITÉ (INT-MAT-01) : un lit libre de la maternité, et le séjour s'ouvre (registre des admissions).
  static void admettre(BuildContext ctx, ContexteEcran c, Fiche r) {
    final ctl = ControleurFormulaire([
      ChampDef(nom: 'lit', libelle: 'Lit', type: TypeChamp.select, requis: true, options: matOptionsLitsMaternite(c.magasin)),
    ]);
    afficherModale<void>(ctx,
        titre: 'Admettre en maternité',
        sousTitre: '${r['patient'] ?? ''}',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('curatif:admettre:valider'),
                  libelle: 'Admettre',
                  icone: LucideIcons.bedDouble,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final a = matAdmettre(c, matPatientDe(c.magasin, r['patientCode']), '${v['lit']}', motif: '${r['diagnostic'] ?? 'Urgence de maternité'}');
                    if (a.refus != null) {
                      ToastsSigh.afficher(ctx, a.refus!, type: TypeToast.erreur, duree: const Duration(seconds: 10));
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Patiente admise au lit ${v['lit']}.', type: TypeToast.succes, detail: '${a.admission!['reference'] ?? ''}', annuler: a.annuler);
                  }),
            ]);
  }
  @override
  String get titre => 'Soins curatifs & urgences maternité';
  @override
  String get description => 'Registre des consultations curatives : MILDA, femmes référées d’urgence, devenir (Case 27).';
  @override
  String get regle =>
      'La Case 27 du registre national est restructurée comme le rapport le demande : « femme observée » (oui/non), « femme hospitalisée » (oui/non) et « nombre de jours » — ce dernier n’a de sens que si l’hospitalisation est cochée, et le formulaire le tient. Les trois variables de femmes en travail référées d’urgence alimentent l’audit des transferts.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    Fiche fiche(BuildContext ctx, Fiche v, Fiche? e) {
      matRattacher(v, matFemmes(c.magasin));
      v['reference'] = e?['reference'] ?? numeroSuivant('maternite.soins-curatifs', date: v['date'], existants: c.magasin.collection('soinsCuratifsMaternite').toutes);
      _nombres(v, const ['joursHospitalisation']);
      final effacer = !matVrai(v['femmeHospitalisee']);
      if (effacer) v['joursHospitalisation'] = null;
      final r = matSansNuls(v);
      // À l'édition, le patch est FUSIONNÉ : la clé nulle doit traverser pour effacer l'ancien nombre de jours.
      if (effacer && e != null) r['joursHospitalisation'] = null;
      return r;
    }

    String urgence(Fiche r) => matUrgenceMaternite(r['urgenceMaternite'])?['label'] as String? ?? '—';
    return CrudMat(
      collection: c.magasin.collection('soinsCuratifsMaternite'),
      entite: 'soin curatif',
      entiteP: 'soins curatifs',
      prefixeId: 'SCM',
      triInitial: 'date',
      sensInitial: 'desc',
      plageChamp: 'date',
      colonnes: [
        _ref('N°'),
        _date('date', 'Date'),
        _patientLigne('Consultante'),
        const ColonneTableau(cle: 'diagnostic', libelle: 'Diagnostic'),
        _oui('mildaDelivree', 'MILDA', 'Délivrée', TonSigh.succes, '—'),
        ColonneTableau(
            cle: 'urgenceMaternite',
            libelle: 'Urgence maternité',
            texte: urgence,
            rendu: (_, r) => matPresent(r['urgenceMaternite']) ? BadgeSigh(urgence(r), ton: TonSigh.danger) : matMuet('—')),
        ColonneTableau(
            cle: 'femmeHospitalisee',
            libelle: 'Devenir (Case 27)',
            texte: (r) {
              final o = [
                if (matVrai(r['femmeObservee'])) 'Observée',
                if (matVrai(r['femmeHospitalisee'])) 'Hospitalisée — ${r['joursHospitalisation'] != null ? matTexteNombre(r['joursHospitalisation']) : '?'} j',
              ];
              return o.isEmpty ? 'Retour à domicile' : o.join(' ');
            },
            rendu: (_, r) {
              final out = <(String, TonSigh)>[
                if (matVrai(r['femmeObservee'])) ('Observée', TonSigh.info),
                if (matVrai(r['femmeHospitalisee']))
                  ('Hospitalisée — ${r['joursHospitalisation'] != null ? matTexteNombre(r['joursHospitalisation']) : '?'} j', TonSigh.attention),
              ];
              return out.isEmpty ? matMuet('Retour à domicile') : matBadges(out);
            }),
        const ColonneTableau(cle: 'agent', libelle: 'Agent'),
      ],
      champs: (m) => [
        ChampDef(nom: 'patientCode', libelle: 'Consultante', type: TypeChamp.select, requis: true, options: matOptionsFemmes(m), col: ColChamp.plein, creation: matCreationPatiente),
        const ChampDef(nom: 'date', libelle: 'Date', type: TypeChamp.date, requis: true),
        ChampDef(nom: 'trancheAge', libelle: 'Tranche d’âge', type: TypeChamp.select, options: _opts(matTranchesAgeCuratif)),
        const ChampDef(
            nom: 'symptomes', libelle: 'Symptômes et signes (si toux, préciser la durée)', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
        const ChampDef(nom: 'diagnostic', libelle: 'Diagnostic', requis: true),
        const ChampDef(nom: 'traitement', libelle: 'Traitement / posologie'),
        const ChampDef(nom: 'mildaDelivree', libelle: 'MILDA délivrée', type: TypeChamp.case_),
        ChampDef(
            nom: 'urgenceMaternite',
            libelle: 'Femme en travail référée d’urgence',
            type: TypeChamp.select,
            options: [const OptionChamp('', '— Sans objet —'), for (final u in matUrgencesMaternite) OptionChamp('${u['code']}', '${u['label']}')]),
        const ChampDef.section('Case 27 — devenir de la patiente'),
        const ChampDef(nom: 'femmeObservee', libelle: 'Femme observée', type: TypeChamp.case_),
        const ChampDef(nom: 'femmeHospitalisee', libelle: 'Femme hospitalisée', type: TypeChamp.case_),
        const ChampDef(
            nom: 'joursHospitalisation',
            libelle: 'Nombre de jours d’hospitalisation',
            type: TypeChamp.nombre,
            aide: 'Ne se renseigne que si l’hospitalisation est cochée — le formulaire le contrôle.'),
        ChampDef(nom: 'agent', libelle: 'Agent', type: TypeChamp.select, requis: true, options: matSagesFemmes(m)),
        // « Facturer actes & soins » (Direction, 07/12/2026) : la prestation tarifée de la consultation, reprise par la caisse au prix du référentiel.
        champPrestationTarifee(m, libelle: 'Prestation tarifée (facturation en caisse)'),
      ],
      valeursInitiales: () => {},
      refuser: (v) => matRefusCase27(hospitalisee: v['femmeHospitalisee'] == true, jours: v['joursHospitalisation']),
      transformer: (ctx, v) => fiche(ctx, v, null),
      transformerExistante: fiche,
      referenceToast: (f) => '${f['reference'] ?? ''}',
      // « Admettre en maternité » et « Facturer » (Direction, 07/12/2026) : absents sans le droit d'écrire, ou sans objet.
      actionsSup: (ctx, r) {
        final c = ContexteEcran.of(ctx);
        final hospitalisee = hosEnCours(c.magasin.collection('admissions').actives).any((a) => '${a['patientId']}' == '${r['patientId']}');
        return [
          if (c.droit.editer && !hospitalisee)
            BoutonIcone(key: Key('curatif:admettre:${r['id']}'), icone: LucideIcons.bedDouble, libelle: 'Admettre en maternité', onPressed: () => admettre(ctx, c, r)),
          if (c.droit.editer && '${r['codePrestation'] ?? ''}'.isNotEmpty && '${r['factureId'] ?? ''}'.isEmpty)
            BoutonIcone(
                key: Key('curatif:facturer:${r['id']}'),
                icone: LucideIcons.receipt,
                libelle: 'Facturer actes et soins (caisse)',
                onPressed: () => afficherTiroir<void>(ctx,
                    titre: 'Facturer — ${r['patient'] ?? ''}',
                    largeurMax: 672,
                    corps: blocFacturePrestations(ctx, c, patientId: r['patientId'], services: const {'maternite'}, libelle: 'Envoyer en caisse', cle: const Key('curatif:caisse')))),
        ];
      },
      filtres: [
        FiltreTableau(nom: 'urgenceMaternite', libelle: 'Urgences', options: [for (final u in matUrgencesMaternite) OptionChamp('${u['code']}', '${u['label']}')]),
        FiltreTableau(
            nom: 'devenir',
            libelle: 'Devenir',
            options: const [OptionChamp('obs', 'Observées'), OptionChamp('hosp', 'Hospitalisées')],
            correspond: (r, v) => v == 'obs' ? matVrai(r['femmeObservee']) : matVrai(r['femmeHospitalisee'])),
      ],
      kpis: (ctx, rows) => [
        _kpi('Consultations curatives', matNombre(rows.length), LucideIcons.stethoscope, TonSigh.navy),
        _kpi('MILDA délivrées', matNombre(rows.where((r) => matVrai(r['mildaDelivree'])).length), LucideIcons.tent, TonSigh.succes),
        _kpi('Femmes référées d’urgence', matNombre(rows.where((r) => matVrai(r['urgenceMaternite'])).length), LucideIcons.siren, TonSigh.danger,
            'les trois variables normalisées'),
        _kpi('Hospitalisées (Case 27)', matNombre(rows.where((r) => matVrai(r['femmeHospitalisee'])).length), LucideIcons.bedDouble, TonSigh.attention),
      ],
    );
  }
}

bool matPresent(Object? v) => v != null && v != '';


// ---- Exports réglementaires (Direction, 07/12/2026) -----------------------------------------------------------------------------------------

String _csv(List<String> entetes, List<List<Object?>> lignes) {
  String cel(Object? v) {
    final t = '${v ?? ''}'.replaceAll('"', '""');
    return t.contains(';') || t.contains('\n') || t.contains('"') ? '"$t"' : t;
  }

  return [entetes.map(cel).join(';'), for (final l in lignes) l.map(cel).join(';')].join('\r\n');
}

Future<void> _ecrireCsv(BuildContext ctx, ContexteEcran c, String nom, String contenu, String action) async {
  final f = await choisirFichierTelechargement(nom, extension: 'csv', libelle: 'Fichier CSV');
  if (f == null) return;
  await f.writeAsString('\uFEFF$contenu');
  c.magasin.journaliser(action, 'M4', 'Export', nom, null, {'fichier': f.path});
  if (ctx.mounted) ToastsSigh.afficher(ctx, 'Export enregistré.', type: TypeToast.succes, detail: f.path);
}

/// L'export du RAPPORT MENSUEL SONU : le mois de l'horloge du poste, une ligne par acte et le total par fonction (`matExportSonu`).
Future<void> exporterSonu(BuildContext ctx, ContexteEcran c) {
  final a = c.aujourdhui;
  final du = '${a.year}-${a.month.toString().padLeft(2, '0')}-01';
  // Une ligne par FONCTION signalétique pratiquée (le registre en porte plusieurs par patiente), au libellé du rapport officiel.
  final actes = [
    for (final r in c.magasin.collection('registreSONU').actives)
      for (final n in [for (final x in (r['fonctions'] as List? ?? const [])) matNum(x)?.toInt() ?? 0])
        {'date': r['dateHeure'], 'niveau': n >= 8 ? 'SONUC' : 'SONUB', 'fonction': '${matFonctionSonu(n)?['label'] ?? matFonctionSonu(n)?['libelle'] ?? 'Fonction $n'}', 'issue': r['evolution']}
  ];
  final e = matExportSonu(actes, du: du, au: iso(a));
  final lignes = [
    for (final l in e.lignes) [l['date'], l['niveau'], l['fonction'], l['issueMaternelle'], l['issueNeonatale']],
    const <Object?>[],
    for (final f in e.parFonction.entries) ['Total', '', f.key, f.value, ''],
  ];
  return _ecrireCsv(ctx, c, 'rapport-SONU-${du.substring(0, 7)}', _csv(const ['Date', 'Niveau', 'Fonction', 'Issue maternelle', 'Issue néonatale'], lignes), 'Export du rapport SONU');
}

/// L'export des INDICATEURS MENSUELS de la maternité au CANEVAS PROVISOIRE (Direction, 09/12/2026, en attendant le canevas officiel DHIS2 / SNIGS) : le mois de l'horloge
/// du poste, un indicateur par ligne, sans aucune donnée nominative (`matIndicateursMaternite`). La mention « provisoire, à valider » est la première ligne du fichier.
Future<void> exporterIndicateursMaternite(BuildContext ctx, ContexteEcran c) {
  final m = c.magasin;
  final a = c.aujourdhui;
  final du = '${a.year}-${a.month.toString().padLeft(2, '0')}-01';
  final fin = DateTime(a.year, a.month + 1, 0);
  final au = '${fin.year}-${fin.month.toString().padLeft(2, '0')}-${fin.day.toString().padLeft(2, '0')}';
  final ind = matIndicateursMaternite(
      du: du,
      au: au,
      accouchements: m.collection('accouchements').toutes,
      naissances: m.collection('naissances').toutes,
      cpn: m.collection('grossesses').toutes,
      deces: m.collection('deces').toutes,
      avortements: m.collection('avortements').toutes,
      planification: m.collection('planificationFamiliale').toutes,
      sonu: m.collection('registreSONU').toutes,
      faiblePoidsG: matParametreSpecification(reglageTexteA(m.collection(parCollectionParametres).toutes, cleMatFaiblePoidsG, iso(a)), cleMatFaiblePoidsG));
  final lignes = <List<Object?>>[
    [matMentionCanevasIndicateurs, '', '', ''],
    for (final x in ind) [x.code, x.libelle, '$du / $au', x.valeur],
  ];
  return _ecrireCsv(ctx, c, 'indicateurs-maternite-${du.substring(0, 7)}', _csv(const ['Code', 'Indicateur', 'Période', 'Valeur'], lignes), 'Export des indicateurs de la maternité (canevas provisoire)');
}

/// L'export des INDICATEURS PTME ANONYMISÉS (`matExportPtmeAnonyme`) : les champs de suivi du registre, sans aucune donnée nominative.
Future<void> exporterPtme(BuildContext ctx, ContexteEcran c) {
  // LISTE BLANCHE des indicateurs (jamais l'adresse, la profession, le code de prise en charge ni l'identité) ; la tranche d'âge remplace la date de naissance.
  const colonnes = [
    'trancheAge', 'categorie', 'niveauEtude', 'etatMatrimonial', 'depT1', 'depT2', 'depT3', 'depHepB', 'vihResultat', 'vihTrimestre', 'vihType', 'syphilis', 'traitementSyphilis',
    'statutVihConjoint', 'chargeViraleFaite', 'protocoleARV', 'dureeARV', 'cessionArv', 'prophylaxieNN', 'pcrNaissance', 'pcr1', 'pcr2', 'serologie18m', 'allaitement', 'agHbs', 'hepBJ0', 'signesTb', 'ctm',
  ];
  final registre = [
    for (final r in c.magasin.collection('ptme').actives)
      {...r, 'trancheAge': ptmeTrancheAge(matPatientDe(c.magasin, r['patientCode'])?['dateNaissance'], DateTime.tryParse('${r['date'] ?? ''}') ?? c.aujourdhui)}
  ];
  final l = matExportPtmeAnonyme(registre, colonnes: colonnes);
  final cles = l.isEmpty ? const ['anonymat', 'date'] : l.first.keys.toList();
  return _ecrireCsv(ctx, c, 'indicateurs-PTME-${iso(c.aujourdhui)}', _csv(cles, [for (final x in l) [for (final k in cles) x[k] is List ? (x[k] as List).join(', ') : x[k]]]), 'Export des indicateurs PTME anonymisés');
}
