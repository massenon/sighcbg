import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m8/facture_sortie_vue.dart' show blocFacturePrestations, champPrestationTarifee;
import '../m3/bloc_avis_medical.dart' show EcranSortieAvisMedical;
import '../m3/hos_commun.dart' show champsCim10, completerCim10;
import '../m3/hos_etat_lits_vue.dart' show marquerLitANettoyer;
import 'mat_commun.dart';
import 'mat_crud.dart';
import 'mat_specification_ecrans.dart' show matOuvrirSuitesCouches, matNumeroOrdreNaissancePoste, matSonuPrerempli, matSeuilFaiblePoids;
import '../../donnees/registres_poste.dart';
import 'mat_registre_entete.dart' show introRegistre;

/// Les registres de la maternité (M4) — `K.crud` de la maquette : suivi de grossesse, accouchements, naissances, dossier bébé, décès, CPN, CPoN,
/// planification familiale, SONUB/SONUC, PTME, soins curatifs. Les RÈGLES sont dans `packages/domaine/lib/src/maternite/mat_regles.dart`
/// et rejouées sur les vecteurs de la maquette ; ici, les écrans.

// ---- Colonnes ------------------------------------------------------------------------------------------------------------------------------

ColonneTableau _colRef(String lib, {String cle = 'reference'}) => ColonneTableau(
    cle: cle, libelle: lib, sansCoupure: true, texte: (r) => '${r[cle] ?? ''}', rendu: (_, r) => matRef(r[cle]));

ColonneTableau _colDate(String cle, String lib) =>
    ColonneTableau(cle: cle, libelle: lib, sansCoupure: true, texte: (r) => matDateFR(r[cle]), rendu: (_, r) => Text(matDateFR(r[cle])));

ColonneTableau _colDateHeure(String cle, String lib) => ColonneTableau(
    cle: cle,
    libelle: lib,
    sansCoupure: true,
    valeur: (r) => matMs(r[cle]),
    texte: (r) => matDateHeure(r[cle]),
    rendu: (_, r) => Text(matDateHeure(r[cle])));

/// Nom au-dessus, code en police fixe en dessous.
ColonneTableau _colPatient(String lib, {String nom = 'patient', String code = 'patientCode'}) => ColonneTableau(
    cle: nom,
    libelle: lib,
    texte: (r) => '${r[nom] ?? ''} ${r[code] ?? ''}',
    rendu: (_, r) => matCelPatient('${r[nom] ?? ''}', '${r[code] ?? ''}'));

/// « Nom — CODE » sur une ligne.
ColonneTableau _colPatientLigne(String lib, {String nom = 'patient', String code = 'patientCode'}) =>
    ColonneTableau(cle: nom, libelle: lib, texte: (r) => '${r[nom] ?? ''} — ${r[code] ?? ''}');

ColonneTableau _colBadge(String cle, String lib, String Function(Fiche) texte, TonSigh Function(Fiche) ton) => ColonneTableau(
    cle: cle, libelle: lib, texte: texte, rendu: (_, r) => BadgeSigh(texte(r), ton: ton(r)));

/// Badge ou, sinon, mention discrète (« — », « Non », « Aucune »).
ColonneTableau _colOuiBadge(String cle, String lib, bool Function(Fiche) oui, String texteOui, TonSigh tonOui, String texteNon,
        {TonSigh? tonNon}) =>
    ColonneTableau(
        cle: cle,
        libelle: lib,
        texte: (r) => oui(r) ? texteOui : texteNon,
        rendu: (_, r) => oui(r)
            ? BadgeSigh(texteOui, ton: tonOui)
            : (tonNon != null ? BadgeSigh(texteNon, ton: tonNon) : matMuet(texteNon)));

FiltreTableau _filtreOuiNon(String nom, String lib, String oui, String non, bool Function(Fiche) test) => FiltreTableau(
    nom: nom,
    libelle: lib,
    options: [OptionChamp('oui', oui), OptionChamp('non', non)],
    correspond: (r, v) => v == 'oui' ? test(r) : !test(r));

List<OptionChamp> _opts(Iterable<String> l) => [for (final x in l) OptionChamp(x)];

KpiSigh _kpi(String lib, String val, IconData ic, TonSigh ton, [String? indice]) =>
    KpiSigh(libelle: lib, valeur: val, icone: ic, ton: ton, indice: indice);

num _n(Object? v) => matNum(v) ?? 0;

/// Remplace les valeurs de formulaire (textes) par les valeurs enregistrables : nombres lus, listes vides conservées.
Fiche _nombres(Fiche v, Iterable<String> cles) {
  for (final k in cles) {
    if (v.containsKey(k)) v[k] = matNombreSaisi(v[k]);
  }
  return v;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m4-maternite — Suivi maternité
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranSuiviMaternite extends StatelessWidget with EcranMaquette {
  const EcranSuiviMaternite({super.key});
  @override
  String get titre => 'Suivi maternité';
  @override
  String get description => 'Consultations prénatales, terme, date prévue d’accouchement et niveau de risque obstétrical.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final auj = c.aujourdhui;
    return CrudMat(
      collection: c.magasin.collection('suiviMaternite'),
      entite: 'suivi de grossesse',
      entiteP: 'suivis de grossesse',
      prefixeId: 'SUI',
      triInitial: 'dpa',
      taillePage: 12,
      colonnes: [
        _colPatient('Patiente'),
        ColonneTableau(
            cle: 'termeSA', libelle: 'Terme (SA)', droite: true, valeur: (r) => matNum(r['termeSA']), texte: (r) => '${matTexteNombre(r['termeSA'])} SA'),
        _colDate('dpa', 'Date prévue'),
        ColonneTableau(
            cle: 'restant',
            libelle: 'Échéance',
            droite: true,
            valeur: (r) => _jours(r, auj),
            texte: (r) => '${_jours(r, auj)} j',
            rendu: (_, r) {
              final j = _jours(r, auj);
              if (j < 0) return const BadgeSigh('Terme dépassé', ton: TonSigh.danger);
              if (j <= 14) return BadgeSigh('Dans $j j', ton: TonSigh.attention);
              return Text('$j j', style: const TextStyle(color: JetonsShell.slate600, fontSize: 14));
            }),
        ColonneTableau(cle: 'cpn', libelle: 'CPN réalisées', droite: true, texte: (r) => matTexteNombre(r['cpn'])),
        const ColonneTableau(cle: 'groupeSanguin', libelle: 'Groupe'),
        _colBadge('risque', 'Risque', (r) => '${r['risque'] ?? ''}', (r) => r['risque'] == 'Élevé' ? TonSigh.danger : TonSigh.succes),
        const ColonneTableau(cle: 'sageFemme', libelle: 'Sage-femme'),
        const ColonneTableau(cle: 'observations', libelle: 'Observations'),
      ],
      champs: (m) => [
        ChampDef(nom: 'patientCode', libelle: 'Patiente', type: TypeChamp.select, requis: true, options: matOptionsFemmes(m), col: ColChamp.plein, creation: matCreationPatiente),
        const ChampDef(nom: 'termeSA', libelle: 'Terme (semaines d’aménorrhée)', type: TypeChamp.nombre, requis: true),
        const ChampDef(
            nom: 'poids',
            libelle: 'Poids de la patiente (kg)',
            type: TypeChamp.nombre,
            requis: true,
            aide: 'Obligatoire : l’admission se bloque sans le poids.'),
        const ChampDef(nom: 'dpa', libelle: 'Date prévue d’accouchement', type: TypeChamp.date, requis: true),
        const ChampDef(nom: 'cpn', libelle: 'Consultations prénatales réalisées', type: TypeChamp.nombre),
        ChampDef(nom: 'groupeSanguin', libelle: 'Groupe sanguin', type: TypeChamp.select, options: _opts(matGroupesSanguins)),
        ChampDef(nom: 'risque', libelle: 'Niveau de risque', type: TypeChamp.select, requis: true, options: _opts(const ['Standard', 'Élevé'])),
        ChampDef(nom: 'sageFemme', libelle: 'Sage-femme référente', type: TypeChamp.select, options: matSagesFemmes(m)),
        const ChampDef(nom: 'observations', libelle: 'Observations', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
      ],
      valeursInitiales: () => {},
      refuser: (v) {
        // Le verrou du rapport (Module A) : l'âge vient du dossier patient — s'il y manque, l'admission se refuse en disant OÙ corriger.
        final p = matFemmes(c.magasin).where((x) => x['code'] == v['patientCode']).firstOrNull;
        return matRefusAdmission(
            patientCode: '${v['patientCode']}',
            dateNaissanceConnue: p == null || (p['dateNaissance'] != null && p['dateNaissance'] != ''),
            poids: v['poids']);
      },
      transformer: (ctx, v) => matSansNuls(_nombres(matRattacher(v, matFemmes(c.magasin)), const ['termeSA', 'poids', 'cpn'])),
      transformerExistante: (ctx, v, e) => matSansNuls(_nombres(matRattacher(v, matFemmes(c.magasin)), const ['termeSA', 'poids', 'cpn'])),
      filtres: [
        FiltreTableau(nom: 'risque', libelle: 'Niveau de risque', options: _opts(const ['Standard', 'Élevé'])),
        // PERDUE DE VUE (Direction, 07/12/2026) : délai sans visite en paramètre daté (proposition à valider).
        FiltreTableau(
            nom: 'perdueDeVue',
            libelle: 'Statut de suivi',
            options: const [OptionChamp('oui', 'Perdue de vue')],
            correspond: (r, v) => v != 'oui' || perdues(c).contains('${r['id']}')),
      ],
      actionsSup: (ctx, r) => [
        if (c.droit.editer && perdues(c).contains('${r['id']}'))
          BoutonIcone(key: Key('suivi:relancer:${r['id']}'), icone: LucideIcons.phoneCall, libelle: 'Relancer la patiente (rappel de rendez-vous)', onPressed: () => relancer(ctx, c, r)),
      ],
      kpis: (ctx, rows) => [
        _kpi('Grossesses suivies', matNombre(rows.length), LucideIcons.baby, TonSigh.navy),
        _kpi('Perdues de vue', matNombre(rows.where((r) => perdues(c).contains('${r['id']}')).length), LucideIcons.userX, TonSigh.danger,
            'sans visite depuis ${delaiPerdueDeVue(c)} j (adopté par la Direction, à contresigner par la sage-femme)'),
        _kpi('Accouchements sous 15 jours', matNombre(rows.where((r) { final j = _jours(r, auj); return j >= 0 && j <= 15; }).length),
            LucideIcons.calendarClock, TonSigh.attention),
        _kpi('Grossesses à risque', matNombre(rows.where((r) => r['risque'] == 'Élevé').length), LucideIcons.heartPulse, TonSigh.danger),
      ],
      // Quatre cartes au plus (Direction, 07/12/2026) : la moyenne des CPN se lit dans la ligne de synthèse.
      synthese: (ctx, rows) => [('CPN moyennes', rows.isEmpty ? '0' : (rows.fold<num>(0, (a, r) => a + _n(r['cpn'])) / rows.length).toStringAsFixed(1))],
      etat: (ctx, r) => matImprimer(ctx,
          titre: 'Fiche de suivi de grossesse',
          cartouche: [
            ('Patiente', '${r['patient']}'),
            ('Dossier', '${r['patientCode']}'),
            ('Terme', '${matTexteNombre(r['termeSA'])} SA'),
            ('Date prévue', matDateFR(r['dpa'])),
            ('Groupe sanguin', '${r['groupeSanguin'] ?? ''}'),
            ('Risque', '${r['risque'] ?? ''}'),
          ],
          blocs: [
            matBlocRubriques([
              ('Consultations prénatales réalisées', matTexteNombre(r['cpn'])),
              ('Sage-femme référente', '${r['sageFemme'] ?? ''}'),
              ('Observations cliniques', '${r['observations'] ?? ''}'),
              ('Niveau de risque obstétrical', '${r['risque'] ?? ''}'),
            ])
          ],
          signatures: [Signature('La Sage-femme', nom: '${r['sageFemme'] ?? ''}'), const Signature('Le Médecin')]),
    );
  }

  static int _jours(Fiche r, DateTime auj) {
    final d = DateTime.tryParse('${r['dpa'] ?? ''}');
    return d == null ? 0 : matJoursEntre(auj, d);
  }

  /// Le délai « perdue de vue » EN VIGUEUR (paramètre daté ; valeur d'attente : proposition à valider).
  static int delaiPerdueDeVue(ContexteEcran c) =>
      matDelaiPerdueDeVue(reglageTexteA(c.magasin.collection(parCollectionParametres).toutes, cleMatDelaiPerdueDeVue, iso(c.aujourdhui)));

  /// Les suivis « perdus de vue » (identifiants) : la dernière visite est la dernière CPN de la patiente (chaque visite de sa carte), sinon l'ouverture du suivi.
  static Set<String> perdues(ContexteEcran c) {
    final m = c.magasin;
    final visites = <Fiche>[
      for (final g in m.collection('grossesses').actives) ...[
        {'patientId': g['patientId'], 'date': g['date']},
        for (final v in (g['visites'] as List? ?? const []))
          if (v is Map) {'patientId': g['patientId'], 'date': v['date']},
      ]
    ];
    final suivis = [for (final s in m.collection('suiviMaternite').actives) {...s, 'dateOuverture': s['dateOuverture'] ?? s['_creeLe'] ?? s['date']}];
    return {for (final x in matPerduesDeVue(suivis, visites, aujourdhui: c.aujourdhui, delaiJours: delaiPerdueDeVue(c))) '${x.grossesse['id']}'};
  }

  /// RELANCER : moyen choisi (appel, SMS, visite), tracé sur le suivi (`matRelancer`) ; la patiente sort des perdues de vue jusqu'au prochain délai.
  static void relancer(BuildContext ctx, ContexteEcran c, Fiche r) {
    final ctl = ControleurFormulaire(const [
      ChampDef(nom: 'moyen', libelle: 'Moyen de la relance', requis: true, indicatif: 'appel, SMS, visite…'),
    ]);
    afficherModale<void>(ctx,
        titre: 'Relancer la patiente',
        sousTitre: '${r['patient'] ?? ''}',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('suivi:relance:valider'),
                  libelle: 'Tracer la relance',
                  icone: LucideIcons.phoneCall,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final x = matRelancer(r, moyen: '${v['moyen'] ?? ''}', agent: acteur(c).nom, maintenant: c.aujourdhui);
                    if (x.refus != null) {
                      ToastsSigh.afficher(ctx, x.refus!.motif, type: TypeToast.erreur, detail: '${x.refus!.geste} (${x.refus!.code})');
                      return;
                    }
                    final annuler = c.magasin.collection('suiviMaternite').mettreAJour(r['id'], x.patch!);
                    fermer();
                    ToastsSigh.afficher(ctx, 'Relance tracée (${v['moyen']}).', type: TypeToast.succes, annuler: annuler);
                  }),
            ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m4-accouchements
// ---------------------------------------------------------------------------------------------------------------------------------------------

void _certificatRepos(BuildContext ctx, Fiche r) {
  final t = '${r['type'] ?? r['voie'] ?? ''}';
  matImprimer(ctx,
      titre: 'CERTIFICAT DE REPOS',
      sousTitre: 'Post-partum — ${r['reference']}',
      filigrane: 'Document officiel',
      cartouche: [
        ('Patiente', '${r['patient']}'),
        ('Dossier', '${r['patientCode']}'),
        ('Accouchement du', matDateHeure(r['dateHeure'])),
        ('Type', t),
        ('Praticien', '${r['sageFemme'] ?? ''}'),
        ('Référence', '${r['reference']}'),
      ],
      blocs: [
        const BlocTexte('Le praticien soussigné certifie avoir assisté l’accouchement de la patiente désignée ci-dessus et prescrit un repos post-partum conforme aux suites de couches.'),
        BlocTexte('Un repos est prescrit à compter du ${matDateFR(r['dateHeure'])}, sauf complication nécessitant une réévaluation.'),
        const BlocTexte('Délivré pour servir et valoir ce que de droit.', italique: true),
      ],
      signatures: [Signature('La Sage-femme', nom: '${r['sageFemme'] ?? ''}', mention: 'Signature et cachet'), const Signature('Le Médecin')]);
}

/// CE QUE L'ACCOUCHEMENT ENREGISTRÉ ENCLENCHE (Direction, 07/12/2026) : la césarienne liée à son intervention du bloc (INT-MAT-02), l'entrée au registre des naissances et le
/// dossier patient de chaque nouveau-né vivant (INT-MAT-03). Rend l'annulation de ces écritures et le message.
({VoidCallback? annuler, String? message}) apresAccouchement(ContexteEcran c, Fiche a) {
  final m = c.magasin;
  final annulers = <VoidCallback>[];
  final messages = <String>[];
  if (a['voie'] == 'Césarienne') {
    final i = hosInterventionDeCesarienne(a, m.collection(colInterventionsBloc).actives);
    if (i != null) {
      // Le lien s'écrit sur l'intervention (`accouchementId`) : la règle du forfait le lit des deux côtés.
      annulers.add(m.collection(colInterventionsBloc).mettreAJour(i['id'], {'accouchementId': a['id']}));
      messages.add('césarienne liée à l’intervention ${i['reference'] ?? i['id']}');
    } else {
      messages.add('aucune intervention du bloc liée : la lier à la fiche pour le compte rendu opératoire');
    }
  }
  final naissances = m.collection('naissances');
  var rang = 0;
  // AUTANT D'ENTRÉES QUE D'ENFANTS (10/12/2026 : plus de deux), chacun avec son issue (né vivant, mort-né frais ou macéré).
  for (final e in matEnfantsDeAccouchement(a)) {
    final (sexe, poids) = (e.sexe, e.poids);
    rang++;
    // Poste rattaché : référence provisoire, la mère attribue le rang définitif (10/12/2026, `RegistresPoste`).
    final ref = RegistresPoste.reference(c.magasin, 'maternite.naissances', date: a['dateHeure'], historique: () => numeroSuivant('maternite.naissances', date: a['dateHeure'], existants: naissances.toutes));
    final n = naissances.inserer({
      'statut': 'actif',
      ...matSansNuls(matNaissanceDepuisAccouchement(a, sexe: sexe, reference: ref, rang: rang, poids: poids, vivant: e.vivant)),
      if (e.mortNeType != null) 'mortNeType': e.mortNeType,
      // N° d'ordre annuel du registre (Direction, 09/12/2026 : « N/numéro/année », réglable, repart à 1 chaque année, sans trou).
      ...matNumeroOrdreNaissancePoste(c.magasin, a['dateHeure'], c.aujourdhui),
      '_creePar': acteur(c).nom,
      '_creeLe': c.aujourdhui.toIso8601String(),
    }, prefixe: 'NAI');
    annulers.add(n.annuler);
    final d = matCreerDossierNouveauNe(c, n.fiche, rang: rang);
    if (d.annuler != null) annulers.add(d.annuler!);
    messages.add('naissance ${n.fiche['numeroOrdre'] ?? ref} au registre${d.patient == null ? '' : ', dossier ${d.patient!['code']}'}'
        '${matFaiblePoids(poids, matSeuilFaiblePoids(c.magasin, c.aujourdhui)) ? ' — FAIBLE POIDS' : ''}');
  }
  // SUITES DE COUCHES (spécification du 08/12/2026) : l'entrée est AUTOMATIQUE dès l'enregistrement de l'accouchement.
  final suites = matOuvrirSuitesCouches(c, a);
  if (suites != null) {
    annulers.add(suites);
    messages.add('entrée en suites de couches');
  }
  // SONU PRÉREMPLI (spécification du 08/12/2026, seuil du 09/12/2026) : césarienne ou pertes au-delà du seuil réglé → fiche SONU « à compléter ».
  final sonu = matSonuPrerempli(c, a);
  if (sonu.annuler != null) {
    annulers.add(sonu.annuler!);
    messages.add(sonu.message!);
  }
  if (annulers.isEmpty && messages.isEmpty) return (annuler: null, message: null);
  return (
    annuler: () {
      for (final x in annulers.reversed) {
        x();
      }
    },
    message: messages.join(' ; ')
  );
}

class EcranAccouchements extends StatelessWidget with EcranMaquette {
  const EcranAccouchements({super.key});
  @override
  String get titre => 'Accouchements';
  @override
  String get description => 'Enregistrement des accouchements : voie, durée du travail, complications et issue.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    String type(Fiche r) => '${r['type'] ?? r['voie'] ?? ''}';
    Fiche fiche(Fiche v, Fiche? e) {
      matRattacher(v, matFemmes(c.magasin));
      // LA FACTURE DE SORTIE (02/12/2026) : l'accouchement se lie à l'ADMISSION de la patiente (le séjour en maternité est une admission avec son type de chambre) : celle qu'elle a en cours,
      // sinon aucune (la facture est alors celle d'une patiente ambulatoire).
      if ('${v['admissionId'] ?? ''}'.isEmpty) {
        final ec = hosEnCours(c.magasin.collection('admissions').actives).where((a) => '${a['patientId']}' == '${v['patientId']}').toList();
        v['admissionId'] = ec.length == 1 ? ec.first['id'] : null;
      }
      final col = c.magasin.collection('accouchements').toutes;
      v['reference'] = e?['reference'] ?? RegistresPoste.reference(c.magasin, 'maternite.accouchements', date: v['dateHeure'], historique: () => numeroSuivant('maternite.accouchements', date: v['dateHeure'], existants: col));
      v['voie'] = v['type'] == 'Césarienne' ? 'Césarienne' : 'Voie basse';
      // Les champs du nouveau-né et la liaison au bloc ne s'écrivent sur la fiche que s'ils sont renseignés.
      if (matEnfantsDeAccouchement(v).isEmpty) {
        for (final k in [...v.keys]) {
          if (k.startsWith('nouveauNe') || k == 'nombreEnfants') v.remove(k);
        }
      }
      if ('${v['quantiteSang'] ?? ''}'.trim().isNotEmpty) {
        v['quantiteSang'] = matNombreSaisi(v['quantiteSang']);
      } else {
        v.remove('quantiteSang');
      }
      // Les champs AJOUTÉS le 10/12/2026 (mort-né, 2ᵉ enfant et suivants) ne s'écrivent que renseignés.
      v.removeWhere((k, x) => (k == 'nombreEnfants' || k == 'nouveauNeMortNe' || RegExp(r'^nouveauNe[2-8](Poids|Issue)$').hasMatch(k) || RegExp(r'^nouveauNe[3-8]Sexe$').hasMatch(k)) && '${x ?? ''}'.isEmpty);
      if ('${v['interventionId'] ?? ''}'.isEmpty) v.remove('interventionId');
      matRecomposerDateHeure(v, 'dateHeure');
      return matSansNuls(v);
    }

    return CrudMat(
      // Les trous justifiés en tête du registre ; « Clore les plages de l'année » sur la mère (décision du 10/12/2026).
      intro: introRegistre(c, 'accouchements'),
      collection: c.magasin.collection('accouchements'),
      entite: 'accouchement',
      entiteP: 'accouchements',
      prefixeId: 'ACC',
      triInitial: 'dateHeure',
      sensInitial: 'desc',
      colonnes: [
        _colRef('N°'),
        _colDateHeure('dateHeure', 'Date et heure'),
        _colPatient('Parturiente'),
        ColonneTableau(
            cle: 'type',
            libelle: 'Type',
            texte: type,
            rendu: (_, r) => BadgeSigh(type(r), ton: type(r) == 'Césarienne' || type(r) == 'Dystocique' ? TonSigh.attention : TonSigh.succes)),
        ColonneTableau(
            cle: 'actes',
            libelle: 'Actes associés',
            texte: (r) => ((r['actes'] as List?) ?? const []).isEmpty ? '—' : ((r['actes'] as List).join(', ')),
            rendu: (_, r) {
              final a = ((r['actes'] as List?) ?? const []).cast<Object?>();
              return a.isEmpty ? matMuet('—') : matBadges([for (final x in a) ('$x', TonSigh.info)]);
            }),
        const ColonneTableau(cle: 'duree', libelle: 'Durée du travail', droite: true),
        ColonneTableau(
            cle: 'complications',
            libelle: 'Complications',
            texte: (r) => '${r['complications'] ?? ''}',
            rendu: (_, r) => r['complications'] == 'Aucune' ? matMuet('Aucune') : BadgeSigh('${r['complications'] ?? ''}', ton: TonSigh.danger)),
        const ColonneTableau(cle: 'sageFemme', libelle: 'Praticien'),
        _colBadge('issue', 'Issue', (r) => '${r['issue'] ?? ''}', (r) => r['issue'] == 'Favorable' ? TonSigh.succes : TonSigh.danger),
      ],
      champs: (m) => [
        ChampDef(nom: 'patientCode', libelle: 'Parturiente', type: TypeChamp.select, requis: true, options: matOptionsFemmes(m), col: ColChamp.plein, creation: matCreationPatiente),
        ...matChampsDateHeure('dateHeure', 'Date et heure'),
        ChampDef(
            nom: 'type',
            libelle: 'Type d’accouchement',
            type: TypeChamp.select,
            requis: true,
            options: _opts(matTypesAccouchement),
            aide: 'Nomenclature de la cible : eutocique, dystocique, dirigé, gemellaire, trimellaire, césarienne.'),
        ChampDef(
            nom: 'actes',
            libelle: 'Actes associés',
            type: TypeChamp.multiselect,
            options: _opts(matActesAccouchement),
            aide: 'Épisiotomie, délivrance artificielle, révision utérine, AMIU, ventouse, GATPA.'),
        ChampDef(
            nom: 'admissionId',
            libelle: 'Séjour en maternité (admission)',
            type: TypeChamp.select,
            col: ColChamp.plein,
            aide: 'Lie l’accouchement à l’hospitalisation de la patiente : sa journée, l’acte d’accouchement et les soins du séjour se facturent ensemble à la sortie. Vide : l’admission en cours de la patiente.',
            options: [
              const OptionChamp('', '— admission en cours de la patiente —'),
              for (final a in hosEnCours(m.collection('admissions').actives)) OptionChamp('${a['id']}', '${a['patient']} — lit ${a['lit']}'),
            ]),
        champPrestationTarifee(m, libelle: 'Acte tarifé de l’accouchement (vide : lu au référentiel d’après le type)'),
        // INT-MAT-02 (Direction, 07/12/2026) : la césarienne se LIE à son intervention du bloc (CRO, feuille d'anesthésie) ; le forfait césarienne est seul facturé.
        ChampDef(
            nom: 'interventionId',
            libelle: 'Intervention du bloc (césarienne)',
            type: TypeChamp.select,
            col: ColChamp.plein,
            aide: 'Vide : l’intervention de césarienne de la patiente au même jour, si elle est unique. L’acte de l’intervention n’est pas facturé en plus du forfait césarienne.',
            options: [
              const OptionChamp('', '— aucune / retrouvée d’office —'),
              for (final i in m.collection(colInterventionsBloc).actives) OptionChamp('${i['id']}', '${i['reference'] ?? i['id']} — ${i['patient'] ?? ''} — ${i['acte'] ?? ''}'),
            ]),
        const ChampDef(nom: 'duree', libelle: 'Durée du travail', indicatif: 'ex. 6 h'),
        ChampDef(nom: 'sageFemme', libelle: 'Praticien', type: TypeChamp.select, requis: true, options: matSagesFemmes(m)),
        ChampDef(
            nom: 'complications',
            libelle: 'Complications',
            type: TypeChamp.select,
            options: _opts(ListesReference.valeurs('listes.m4.complicationsAccouchement'))),
        ChampDef(nom: 'issue', libelle: 'Issue', type: TypeChamp.select, requis: true, options: _opts(const ['Favorable', 'Défavorable'])),
        // Les PERTES SANGUINES (10/12/2026) : au-delà du seuil réglé (`maternite.seuilHemorragieMl`), ou en cas de césarienne, la fiche SONU naît préremplie « à compléter ».
        const ChampDef(
            nom: 'quantiteSang',
            libelle: 'Pertes sanguines estimées (ml)',
            type: TypeChamp.nombre,
            aide: 'Au-delà du seuil d’hémorragie réglé, ou pour une césarienne, une fiche SONU est préremplie « à compléter ».'),
        const ChampDef(nom: 'observations', libelle: 'Observations', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
        // INT-MAT-03 : l'accouchement CRÉE le dossier patient du nouveau-né et l'entrée au registre des naissances (à compléter au dossier bébé).
        const ChampDef.section('Nouveau-né(s) — dossier et registre des naissances créés à l’enregistrement'),
        const ChampDef(nom: 'nouveauNeSexe', libelle: 'Sexe du nouveau-né', type: TypeChamp.select, options: [OptionChamp('', '—'), OptionChamp('M', 'Masculin'), OptionChamp('F', 'Féminin')]),
        const ChampDef(nom: 'nouveauNePoids', libelle: 'Poids de naissance (kg)', type: TypeChamp.nombre),
        const ChampDef(nom: 'nouveauNeVivant', libelle: 'Né vivant', type: TypeChamp.case_),
        // Le registre COMPLET (10/12/2026) : un mort-né se dit frais ou macéré ; plus de deux enfants se déclarent d'un seul geste.
        const ChampDef(
            nom: 'nouveauNeMortNe',
            libelle: 'Si mort-né : frais ou macéré',
            type: TypeChamp.select,
            options: [OptionChamp('', '—'), OptionChamp('frais', 'Mort-né frais'), OptionChamp('macere', 'Mort-né macéré')]),
        const ChampDef(
            nom: 'nouveauNe2Sexe',
            libelle: 'Sexe du 2ᵉ nouveau-né (naissance gémellaire)',
            type: TypeChamp.select,
            options: [OptionChamp('', '—'), OptionChamp('M', 'Masculin'), OptionChamp('F', 'Féminin')]),
        const ChampDef(nom: 'nouveauNe2Poids', libelle: 'Poids du 2ᵉ (kg)', type: TypeChamp.nombre),
        const ChampDef(nom: 'nouveauNe2Issue', libelle: 'Issue du 2ᵉ', type: TypeChamp.select, options: [OptionChamp('', '— comme le 1ᵉʳ —'), OptionChamp('vivant', 'Né vivant'), OptionChamp('mort_ne_frais', 'Mort-né frais'), OptionChamp('mort_ne_macere', 'Mort-né macéré')]),
        ChampDef(
            nom: 'nombreEnfants',
            libelle: 'Naissance multiple : nombre d’enfants (au-delà de deux)',
            type: TypeChamp.select,
            aide: 'Trois enfants ou plus : leurs champs s’ouvrent ci-dessous (jusqu’à ${matEnfantsMaxParSaisie} d’un seul geste ; au-delà, au registre des naissances).',
            options: [const OptionChamp('', '1 ou 2'), for (var k = 3; k <= matEnfantsMaxParSaisie; k++) OptionChamp('$k', '$k enfants')]),
        const ChampDef(nom: 'nouveauNe3Sexe', libelle: 'Sexe du 3ᵉ nouveau-né', type: TypeChamp.select, condition: (controle: 'nombreEnfants', quand: ['3', '4', '5', '6', '7', '8']), options: [OptionChamp('', '—'), OptionChamp('M', 'Masculin'), OptionChamp('F', 'Féminin')]),
        const ChampDef(nom: 'nouveauNe3Poids', libelle: 'Poids du 3ᵉ (kg)', type: TypeChamp.nombre, condition: (controle: 'nombreEnfants', quand: ['3', '4', '5', '6', '7', '8'])),
        const ChampDef(nom: 'nouveauNe3Issue', libelle: 'Issue du 3ᵉ', type: TypeChamp.select, condition: (controle: 'nombreEnfants', quand: ['3', '4', '5', '6', '7', '8']), options: [OptionChamp('', '— comme le 1ᵉʳ —'), OptionChamp('vivant', 'Né vivant'), OptionChamp('mort_ne_frais', 'Mort-né frais'), OptionChamp('mort_ne_macere', 'Mort-né macéré')]),
        const ChampDef(nom: 'nouveauNe4Sexe', libelle: 'Sexe du 4ᵉ nouveau-né', type: TypeChamp.select, condition: (controle: 'nombreEnfants', quand: ['4', '5', '6', '7', '8']), options: [OptionChamp('', '—'), OptionChamp('M', 'Masculin'), OptionChamp('F', 'Féminin')]),
        const ChampDef(nom: 'nouveauNe4Poids', libelle: 'Poids du 4ᵉ (kg)', type: TypeChamp.nombre, condition: (controle: 'nombreEnfants', quand: ['4', '5', '6', '7', '8'])),
        const ChampDef(nom: 'nouveauNe4Issue', libelle: 'Issue du 4ᵉ', type: TypeChamp.select, condition: (controle: 'nombreEnfants', quand: ['4', '5', '6', '7', '8']), options: [OptionChamp('', '— comme le 1ᵉʳ —'), OptionChamp('vivant', 'Né vivant'), OptionChamp('mort_ne_frais', 'Mort-né frais'), OptionChamp('mort_ne_macere', 'Mort-né macéré')]),
        const ChampDef(nom: 'nouveauNe5Sexe', libelle: 'Sexe du 5ᵉ nouveau-né', type: TypeChamp.select, condition: (controle: 'nombreEnfants', quand: ['5', '6', '7', '8']), options: [OptionChamp('', '—'), OptionChamp('M', 'Masculin'), OptionChamp('F', 'Féminin')]),
        const ChampDef(nom: 'nouveauNe5Poids', libelle: 'Poids du 5ᵉ (kg)', type: TypeChamp.nombre, condition: (controle: 'nombreEnfants', quand: ['5', '6', '7', '8'])),
        const ChampDef(nom: 'nouveauNe5Issue', libelle: 'Issue du 5ᵉ', type: TypeChamp.select, condition: (controle: 'nombreEnfants', quand: ['5', '6', '7', '8']), options: [OptionChamp('', '— comme le 1ᵉʳ —'), OptionChamp('vivant', 'Né vivant'), OptionChamp('mort_ne_frais', 'Mort-né frais'), OptionChamp('mort_ne_macere', 'Mort-né macéré')]),
        const ChampDef(nom: 'nouveauNe6Sexe', libelle: 'Sexe du 6ᵉ nouveau-né', type: TypeChamp.select, condition: (controle: 'nombreEnfants', quand: ['6', '7', '8']), options: [OptionChamp('', '—'), OptionChamp('M', 'Masculin'), OptionChamp('F', 'Féminin')]),
        const ChampDef(nom: 'nouveauNe6Poids', libelle: 'Poids du 6ᵉ (kg)', type: TypeChamp.nombre, condition: (controle: 'nombreEnfants', quand: ['6', '7', '8'])),
        const ChampDef(nom: 'nouveauNe6Issue', libelle: 'Issue du 6ᵉ', type: TypeChamp.select, condition: (controle: 'nombreEnfants', quand: ['6', '7', '8']), options: [OptionChamp('', '— comme le 1ᵉʳ —'), OptionChamp('vivant', 'Né vivant'), OptionChamp('mort_ne_frais', 'Mort-né frais'), OptionChamp('mort_ne_macere', 'Mort-né macéré')]),
        const ChampDef(nom: 'nouveauNe7Sexe', libelle: 'Sexe du 7ᵉ nouveau-né', type: TypeChamp.select, condition: (controle: 'nombreEnfants', quand: ['7', '8']), options: [OptionChamp('', '—'), OptionChamp('M', 'Masculin'), OptionChamp('F', 'Féminin')]),
        const ChampDef(nom: 'nouveauNe7Poids', libelle: 'Poids du 7ᵉ (kg)', type: TypeChamp.nombre, condition: (controle: 'nombreEnfants', quand: ['7', '8'])),
        const ChampDef(nom: 'nouveauNe7Issue', libelle: 'Issue du 7ᵉ', type: TypeChamp.select, condition: (controle: 'nombreEnfants', quand: ['7', '8']), options: [OptionChamp('', '— comme le 1ᵉʳ —'), OptionChamp('vivant', 'Né vivant'), OptionChamp('mort_ne_frais', 'Mort-né frais'), OptionChamp('mort_ne_macere', 'Mort-né macéré')]),
        const ChampDef(nom: 'nouveauNe8Sexe', libelle: 'Sexe du 8ᵉ nouveau-né', type: TypeChamp.select, condition: (controle: 'nombreEnfants', quand: ['8']), options: [OptionChamp('', '—'), OptionChamp('M', 'Masculin'), OptionChamp('F', 'Féminin')]),
        const ChampDef(nom: 'nouveauNe8Poids', libelle: 'Poids du 8ᵉ (kg)', type: TypeChamp.nombre, condition: (controle: 'nombreEnfants', quand: ['8'])),
        const ChampDef(nom: 'nouveauNe8Issue', libelle: 'Issue du 8ᵉ', type: TypeChamp.select, condition: (controle: 'nombreEnfants', quand: ['8']), options: [OptionChamp('', '— comme le 1ᵉʳ —'), OptionChamp('vivant', 'Né vivant'), OptionChamp('mort_ne_frais', 'Mort-né frais'), OptionChamp('mort_ne_macere', 'Mort-né macéré')]),
      ],
      apresCreation: (ctx, a) => apresAccouchement(c, a),
      valeursInitiales: () => {'type': 'Eutocique', 'voie': 'Voie basse', 'issue': 'Favorable', 'complications': 'Aucune', 'nouveauNeVivant': true},
      valeursEdition: (f) => matValeursEdition(f, const ['dateHeure']),
      transformer: (ctx, v) => fiche(v, null),
      transformerExistante: (ctx, v, e) => fiche(v, e),
      filtres: [
        FiltreTableau(nom: 'type', libelle: 'Type', options: _opts(matTypesAccouchement), correspond: (r, v) => type(r) == v),
        FiltreTableau(nom: 'issue', libelle: 'Issue', options: _opts(const ['Favorable', 'Défavorable'])),
      ],
      referenceToast: (f) => '${f['reference'] ?? ''}',
      detail: (ctx, r) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        DescListeSigh([
          ('Référence', '${r['reference']}'),
          ('Parturiente', '${r['patient']} — ${r['patientCode']}'),
          ('Date et heure', matDateHeure(r['dateHeure'])),
          ('Type', type(r)),
          ('Actes associés', ((r['actes'] as List?) ?? const []).isEmpty ? '—' : (r['actes'] as List).join(', ')),
          ('Durée du travail', matOuTiret(r['duree'])),
          ('Complications', '${r['complications'] ?? ''}'),
          ('Praticien', '${r['sageFemme'] ?? ''}'),
          ('Issue', '${r['issue'] ?? ''}'),
        ]),
        const SizedBox(height: 16),
        BoutonSigh(
            libelle: 'Certificat de repos post-partum',
            icone: LucideIcons.fileBadge,
            variante: VarianteBouton.secondaire,
            onPressed: () => _certificatRepos(ctx, r)),
        const SizedBox(height: 16),
        // Facture de sortie après accouchement : hospitalisée, elle s'établit à « Sorties d'hospitalisation » (une facture par séjour) ; ambulatoire, ici.
        if ('${r['admissionId'] ?? ''}'.isNotEmpty)
          NoteSigh('La patiente est hospitalisée : la facture de sortie du séjour (journées, acte d’accouchement, soins) s’établit à « Sorties d’hospitalisation ».',
              key: const Key('maternite:sejour'), icone: LucideIcons.receipt)
        else
          blocFacturePrestations(ctx, c, patientId: r['patientId'], cle: const Key('maternite:facture')),
      ]),
      kpis: (ctx, rows) {
        final cesar = rows.where((r) => r['voie'] == 'Césarienne').length;
        return [
          _kpi('Accouchements', matNombre(rows.length), LucideIcons.baby, TonSigh.navy),
          _kpi('Césariennes', matNombre(cesar), LucideIcons.scissors, TonSigh.attention, '${matPct(cesar, rows.length)} des accouchements'),
          _kpi('Avec complications', matNombre(rows.where((r) => r['complications'] != 'Aucune').length), LucideIcons.triangleAlert, TonSigh.danger),
          _kpi('Issues favorables', matPct(rows.where((r) => r['issue'] == 'Favorable').length, rows.length), LucideIcons.heart, TonSigh.succes),
        ];
      },
      etat: (ctx, r) => matImprimer(ctx,
          titre: 'Fiche d’accouchement',
          sousTitre: '${r['reference']}',
          cartouche: [
            ('Parturiente', '${r['patient']}'),
            ('Dossier', '${r['patientCode']}'),
            ('Date et heure', matDateHeure(r['dateHeure'])),
            ('Voie', '${r['voie'] ?? ''}'),
            ('Praticien', '${r['sageFemme'] ?? ''}'),
            ('Issue', '${r['issue'] ?? ''}'),
          ],
          blocs: [
            matBlocRubriques([
              ('Durée du travail', matOuTiret(r['duree'])),
              ('Complications constatées', '${r['complications'] ?? ''}'),
              ('Observations', matOuTiret(r['observations'])),
            ])
          ],
          signatures: [Signature('La Sage-femme', nom: '${r['sageFemme'] ?? ''}'), const Signature('Le Médecin')]),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m4-naissances et m4-dossier-bebe — UN formulaire pour deux écrans
// ---------------------------------------------------------------------------------------------------------------------------------------------

List<ChampDef> _champsNaissance(Magasin m) {
  final b = matBornesNouveauNe;
  return [
    ChampDef(nom: 'mereCode', libelle: 'Dossier de la mère', type: TypeChamp.select, requis: true, options: matOptionsFemmes(m), col: ColChamp.plein, creation: matCreationPatiente),
    ...matChampsDateHeure('dateHeure', 'Date et heure de naissance'),
    const ChampDef(
        nom: 'sexe',
        libelle: 'Sexe du nouveau-né',
        type: TypeChamp.select,
        requis: true,
        options: [OptionChamp('M', 'Masculin'), OptionChamp('F', 'Féminin')]),
    const ChampDef(nom: 'vivant', libelle: 'Né vivant', type: TypeChamp.case_),
    // Mort-né frais ou macéré (10/12/2026) : dit au registre ; sans objet pour un enfant né vivant.
    const ChampDef(
        nom: 'mortNeType',
        libelle: 'Si mort-né : frais ou macéré',
        type: TypeChamp.select,
        options: [OptionChamp('', '—'), OptionChamp('frais', 'Mort-né frais'), OptionChamp('macere', 'Mort-né macéré')]),
    const ChampDef.section('Biométrie — PC et PT obligatoires'),
    const ChampDef(nom: 'poids', libelle: 'Poids (kg)', type: TypeChamp.nombre, requis: true),
    const ChampDef(nom: 'taille', libelle: 'Taille (cm)', type: TypeChamp.nombre),
    ChampDef(
        nom: 'pc',
        libelle: 'Périmètre crânien — PC (cm)',
        type: TypeChamp.nombre,
        requis: true,
        aide: 'Bornes physiologiques ${matTexteNombre(b.pcMin)}–${matTexteNombre(b.pcMax)} cm : hors bornes, le dossier est signalé (micro/macrocéphalie).'),
    ChampDef(
        nom: 'pt',
        libelle: 'Périmètre thoracique — PT (cm)',
        type: TypeChamp.nombre,
        requis: true,
        aide: 'Bornes physiologiques ${matTexteNombre(b.ptMin)}–${matTexteNombre(b.ptMax)} cm.'),
    const ChampDef.section('Apgar et réanimation'),
    const ChampDef(nom: 'apgar1', libelle: 'Apgar à 1 min (/10)', type: TypeChamp.nombre, requis: true),
    const ChampDef(
        nom: 'apgar5',
        libelle: 'Apgar à 5 min (/10)',
        type: TypeChamp.nombre,
        requis: true,
        aide: 'Un Apgar à 5 min inférieur à 7 déclenche l’alerte de sécurité clinique.'),
    const ChampDef(nom: 'apgar10', libelle: 'Apgar à 10 min (/10)', type: TypeChamp.nombre),
    const ChampDef(
        nom: 'reanimation',
        libelle: 'Réanimation néonatale effectuée',
        type: TypeChamp.case_,
        aide: 'Se rattache à la fonction 7 SONU (réanimation du nouveau-né).'),
    const ChampDef.section('Soins essentiels et vaccins de naissance'),
    const ChampDef(nom: 'vitK1', libelle: 'Vitamine K1 administrée', type: TypeChamp.case_),
    const ChampDef(nom: 'collyre', libelle: 'Collyre tétracycline', type: TypeChamp.case_),
    const ChampDef(nom: 'vpo0', libelle: 'Polio oral (VPO0)', type: TypeChamp.case_),
    const ChampDef(nom: 'bcg', libelle: 'BCG', type: TypeChamp.case_),
    const ChampDef(nom: 'hepB0', libelle: 'Hépatite B (J0)', type: TypeChamp.case_),
    const ChampDef(nom: 'declare', libelle: 'Déclaré à l’état civil', type: TypeChamp.case_),
    // Direction, 08/12/2026 : ce que les cases ne disent pas (autre vaccin, test de dépistage…), facultatif ; enregistré sur la fiche, dit au détail et imprimé.
    const ChampDef(nom: 'autresSoins', libelle: 'Autres soins / tests effectués', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
  ];
}

/// `transformNaissance` : la mère est rattachée, la référence suit le registre, l'alerte néonatale reste GÉNÉRIQUE (aucune donnée médicale).
Fiche _fiche_naissance(BuildContext ctx, Fiche v, Fiche? existante) {
  final c = ContexteEcran.of(ctx);
  final m = matFemmes(c.magasin).where((x) => x['code'] == v['mereCode']).firstOrNull;
  if (m != null) {
    v['mere'] = '${m['nom']} ${m['prenom']}';
    v['mereId'] = m['id'];
  }
  v['reference'] = existante?['reference'] ??
      RegistresPoste.reference(c.magasin, 'maternite.naissances', date: v['dateHeure'], historique: () => numeroSuivant('maternite.naissances', date: v['dateHeure'], existants: c.magasin.collection('naissances').toutes));
  // N° d'ordre annuel (Direction, 09/12/2026) : attribué une fois, jamais modifié (le formulaire ne le porte pas) ; une fiche d'avant le reçoit à sa première correction.
  if (existante != null && '${existante['numeroOrdre'] ?? ''}'.isNotEmpty) {
    for (final k in const ['numeroOrdre', 'rangOrdre', 'anneeOrdre']) {
      v[k] = existante[k];
    }
  } else {
    v.addAll(matNumeroOrdreNaissancePoste(c.magasin, '${v['dateHeureDate'] ?? v['dateHeure'] ?? ''}', c.aujourdhui));
  }
  // Le type de mort-né (10/12/2026) ne s'écrit que renseigné, et jamais pour un enfant né vivant.
  if ('${v['mortNeType'] ?? ''}'.isEmpty || matVrai(v['vivant'])) {
    if (existante?['mortNeType'] != null) {
      v['mortNeType'] = null;
    } else {
      v.remove('mortNeType');
    }
  }
  // Une entrée née de l'accouchement « à compléter » est complétée par la saisie du dossier bébé (biométrie et Apgar requis par le formulaire).
  if (existante?['aCompleter'] == true) v['aCompleter'] = false;
  _nombres(v, const ['poids', 'taille', 'pc', 'pt', 'apgar1', 'apgar5', 'apgar10']);
  matRecomposerDateHeure(v, 'dateHeure');
  if (matAlertesNouveauNe(v).isNotEmpty) {
    matAlerteDiffere(ctx, matMessageAlerteNouveauNe);
  }
  return matSansNuls(v);
}

/// Les commandes du nouveau-né d'une naissance (Direction, 07/12/2026) : créer son dossier s'il manque, le rattacher à l'assurance de la mère (M9) ou au foyer de
/// l'assurance du personnel (M10). ABSENTES sans le droit d'écrire, ou sans objet.
List<Widget> actionsNouveauNe(BuildContext ctx, ContexteEcran c, Fiche r) {
  if (!c.droit.editer || !matVrai(r['vivant'])) return const [];
  final m = c.magasin;
  final bebe = '${r['patientId'] ?? ''}'.isEmpty ? null : m.collection('patients').parId(r['patientId']);
  final mere = matPatientDe(m, r['mereCode']) ?? m.collection('patients').parId(r['mereId']);
  void dire(String? refus, String ok) =>
      refus == null ? ToastsSigh.afficher(ctx, ok, type: TypeToast.succes) : ToastsSigh.afficher(ctx, refus, type: TypeToast.erreur, duree: const Duration(seconds: 10));
  if (bebe == null) {
    return [
      BoutonIcone(
          key: Key('naissance:dossier:${r['id']}'),
          icone: LucideIcons.userPlus,
          libelle: 'Créer le dossier du nouveau-né',
          onPressed: () {
            final d = matCreerDossierNouveauNe(c, r);
            dire(d.patient == null ? (d.message ?? 'Dossier non créé.') : null, d.message ?? '');
          }),
    ];
  }
  if (mere == null) return const [];
  final prop = matRattachementPropose(
      couvertureMere: couvertureALaDate(mere, m.collection('couverturesAssurance').actives.toList(), iso(c.aujourdhui)), agentIdMere: matAgentDeLaMere(m, mere['id']));
  return [
    if (prop.m9)
      BoutonIcone(
          key: Key('naissance:m9:${r['id']}'),
          icone: LucideIcons.shieldCheck,
          libelle: 'Rattacher à l’assurance de la mère (M9)',
          onPressed: () => dire(matRattacherM9(c, bebe, mere), 'Nouveau-né rattaché à l’assurance de la mère.')),
    if (prop.m10)
      BoutonIcone(
          key: Key('naissance:m10:${r['id']}'),
          icone: LucideIcons.users,
          libelle: 'Rattacher au foyer de l’assurance du personnel (M10)',
          onPressed: () => dire(matRattacherM10(c, bebe, mere), 'Nouveau-né ajouté au foyer de l’assurance du personnel.')),
  ];
}

class EcranNaissances extends StatelessWidget with EcranMaquette {
  const EcranNaissances({super.key});
  @override
  String get titre => 'Registre des naissances';
  @override
  String get description =>
      'Déclaration des naissances : sexe, poids, taille, score d’Apgar et suivi de la déclaration à l’état civil.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final seuil = matBornesNouveauNe.apgarSeuil5min;
    return CrudMat(
      // Les trous justifiés en tête du registre (comme celui des avortements) ; « Clore les plages de l'année » sur la mère (décision du 10/12/2026).
      intro: introRegistre(c, 'naissances'),
      collection: c.magasin.collection('naissances'),
      entite: 'naissance',
      entiteP: 'naissances',
      prefixeId: 'NAI',
      triInitial: 'dateHeure',
      sensInitial: 'desc',
      colonnes: [
        _colRef('N°'),
        _colDateHeure('dateHeure', 'Date et heure'),
        const ColonneTableau(cle: 'mere', libelle: 'Mère'),
        _colRef('Dossier mère', cle: 'mereCode'),
        _colBadge('sexe', 'Sexe', (r) => r['sexe'] == 'M' ? 'Masculin' : 'Féminin', (r) => r['sexe'] == 'M' ? TonSigh.info : TonSigh.navy),
        ColonneTableau(cle: 'numeroOrdre', libelle: 'N° d’ordre', sansCoupure: true, texte: (r) => '${r['numeroOrdre'] ?? ''}'),
        // Faible poids (Direction, 09/12/2026 : sous le seuil réglé, 2 500 g par défaut) : dit au ton danger du kit, sans bandeau.
        ColonneTableau(
            cle: 'poids',
            libelle: 'Poids (kg)',
            droite: true,
            valeur: (r) => matNum(r['poids']),
            texte: (r) => matTexteNombre(r['poids']),
            rendu: (_, r) => matFaiblePoids(r['poids'], matSeuilFaiblePoids(c.magasin, c.aujourdhui))
                ? BadgeSigh('${matTexteNombre(r['poids'])} — faible poids', ton: TonSigh.danger)
                : Text(matTexteNombre(r['poids']))),
        ColonneTableau(
            cle: 'apgar5',
            libelle: 'Apgar 1/5/10',
            droite: true,
            valeur: (r) => matNum(r['apgar5']),
            texte: matApgarTexte,
            rendu: (_, r) => Text(matApgarTexte(r),
                style: TextStyle(
                    fontWeight: matApgarAlerte(r) ? FontWeight.w600 : FontWeight.w400,
                    color: matApgarAlerte(r) ? JetonsShell.danger600 : JetonsShell.slate700))),
        ColonneTableau(
            cle: 'pc',
            libelle: 'PC / PT (cm)',
            droite: true,
            valeur: (r) => matNum(r['pc']),
            texte: (r) => '${matOuTiret(matTexteNombre(r['pc']))} / ${matOuTiret(matTexteNombre(r['pt']))}',
            rendu: (_, r) => Text('${matOuTiret(matTexteNombre(r['pc']))} / ${matOuTiret(matTexteNombre(r['pt']))}',
                style: TextStyle(
                    fontWeight: matAlertesNouveauNe(r).isNotEmpty ? FontWeight.w600 : FontWeight.w400,
                    color: matAlertesNouveauNe(r).isNotEmpty ? JetonsShell.warning700 : JetonsShell.slate700))),
        // L'issue (10/12/2026) : né vivant, mort-né frais, mort-né macéré (une fiche d'avant : « non précisé »).
        ColonneTableau(
            cle: 'vivant',
            libelle: 'État',
            texte: (r) => matLibelleIssueNaissance(r),
            rendu: (_, r) => BadgeSigh(matLibelleIssueNaissance(r), ton: matLibelleIssueNaissance(r) == 'Né vivant' ? TonSigh.succes : TonSigh.danger)),
        _colOuiBadge('declare', 'État civil', (r) => matVrai(r['declare']), 'Déclarée', TonSigh.succes, 'À déclarer', tonNon: TonSigh.attention),
      ],
      champs: _champsNaissance,
      valeursInitiales: () => {'vivant': true, 'declare': false, 'apgar1': '8', 'apgar5': '9', 'apgar10': '10', 'vitK1': true, 'collyre': true},
      valeursEdition: (f) => matValeursEdition(f, const ['dateHeure']),
      transformer: (ctx, v) => _fiche_naissance(ctx, v, null),
      transformerExistante: _fiche_naissance,
      // INT-MAT-03 : la naissance enregistrée ici crée aussi le dossier patient du nouveau-né vivant ; le rattachement M9 / M10 se propose en un clic.
      apresCreation: (ctx, f) {
        final d = matCreerDossierNouveauNe(c, f);
        return (annuler: d.annuler, message: d.message);
      },
      actionsSup: (ctx, r) => actionsNouveauNe(ctx, c, r),
      filtres: [
        const FiltreTableau(nom: 'sexe', libelle: 'Sexe', options: [OptionChamp('M', 'Masculin'), OptionChamp('F', 'Féminin')]),
        FiltreTableau(
            nom: 'declare',
            libelle: 'État civil',
            options: const [OptionChamp('true', 'Déclarées'), OptionChamp('false', 'À déclarer')],
            correspond: (r, v) => '${matVrai(r['declare'])}' == v),
        // L'issue (10/12/2026), en DERNIER : les filtres de la maquette gardent leur rang.
        FiltreTableau(
            nom: 'issue',
            libelle: 'Issue',
            options: [for (final x in matIssuesNaissance) OptionChamp(x.code, x.libelle)],
            correspond: (r, v) => matLibelleIssueNaissance(r) == (matIssuesNaissance.where((x) => x.code == v).firstOrNull?.libelle ?? v)),
      ],
      referenceToast: (f) => '${f['reference'] ?? ''}',
      kpis: (ctx, rows) {
        final g = rows.where((r) => r['sexe'] == 'M').length;
        return [
          _kpi('Naissances enregistrées', matNombre(rows.length), LucideIcons.baby, TonSigh.navy),
          _kpi('Garçons / Filles', '${matNombre(g)} / ${matNombre(rows.length - g)}', LucideIcons.users, TonSigh.info),
          _kpi('Poids moyen', rows.isEmpty ? '—' : '${(rows.fold<num>(0, (a, r) => a + _n(r['poids'])) / rows.length).toStringAsFixed(2)} kg',
              LucideIcons.scale, TonSigh.succes),
          _kpi('À déclarer à l’état civil', matNombre(rows.where((r) => !matVrai(r['declare'])).length), LucideIcons.fileClock, TonSigh.attention),
        ];
      },
      etat: (ctx, r) {
        String ou(Object? v, String u) => '${matOuTiret(matTexteNombre(v))} $u';
        final vaccins = [if (matVrai(r['vpo0'])) 'VPO0', if (matVrai(r['bcg'])) 'BCG', if (matVrai(r['hepB0'])) 'Hép. B J0'].join(', ');
        matImprimer(ctx,
            titre: 'Attestation de naissance',
            sousTitre: 'Établie par la maternité — ${r['reference']}',
            filigrane: 'Document officiel',
            cartouche: [
              ('Référence', '${r['reference']}'),
              ('Date et heure', matDateHeure(r['dateHeure'])),
              ('Mère', '${r['mere']}'),
              ('Dossier mère', '${r['mereCode']}'),
              ('Sexe', r['sexe'] == 'M' ? 'Masculin' : 'Féminin'),
              ('État', matLibelleIssueNaissance(r)),
            ],
            blocs: [
              BlocTexte('La direction de la ${IdentiteClinique.nom} atteste que l’enfant désigné ci-après est né dans ses services :'),
              matBlocRubriques([
                ('Date et heure de naissance', matDateHeure(r['dateHeure'])),
                ('Sexe', r['sexe'] == 'M' ? 'Masculin' : 'Féminin'),
                ('Poids à la naissance', '${matTexteNombre(r['poids'])} kg'),
                ('Taille', ou(r['taille'], 'cm')),
                ('Périmètre crânien (PC)', ou(r['pc'], 'cm')),
                ('Périmètre thoracique (PT)', ou(r['pt'], 'cm')),
                ('Score d’Apgar (1 / 5 / 10 min)', matApgarTexte(r)),
                ('Vitamine K1 / collyre',
                    '${matVrai(r['vitK1']) ? 'K1 administrée' : 'K1 non tracée'} · ${matVrai(r['collyre']) ? 'collyre fait' : 'collyre non tracé'}'),
                ('Vaccins de naissance', vaccins.isEmpty ? 'Aucun tracé' : vaccins),
                // 08/12/2026 : les autres soins ou tests effectués, s'ils sont saisis.
                if ('${r['autresSoins'] ?? ''}'.trim().isNotEmpty) ('Autres soins / tests effectués', '${r['autresSoins']}'.trim()),
                ('Nom de la mère', '${r['mere']}'),
              ]),
              const BlocTexte('La présente attestation est délivrée pour servir et valoir ce que de droit, en vue de la déclaration à l’état civil.',
                  italique: true),
            ],
            signatures: const [Signature('La Sage-femme'), Signature('Le Directeur Médical', qualite: PaiQualite.directeurMedical)]);
      },
    );
  }
}

class EcranDossierBebe extends StatelessWidget with EcranMaquette {
  const EcranDossierBebe({super.key});
  @override
  String get titre => 'Dossier bébé & soins du nouveau-né';
  @override
  String get description => 'PC et PT obligatoires, Apgar aux trois temps, vitamine K1, réanimation et vaccins de naissance.';
  @override
  String get regle =>
      'MÊME collection et MÊME formulaire que le registre des naissances : deux saisies auraient divergé au premier correctif. Ici, la lecture est celle des soins — bornes PC 32–38 cm, PT 30–36 cm, alerte si l’Apgar à 5 min est < 7.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final b = matBornesNouveauNe;
    Widget mesure(Object? v, bool hors) => Text(v == null ? '—' : matTexteNombre(v),
        style: TextStyle(fontWeight: hors ? FontWeight.w600 : FontWeight.w400, color: hors ? JetonsShell.danger600 : JetonsShell.slate700));
    String soins(Fiche r, {bool court = false}) => [
          if (matVrai(r['vitK1'])) court ? 'K1' : 'Vit K1',
          if (matVrai(r['vpo0'])) 'VPO0',
          if (matVrai(r['bcg'])) 'BCG',
          if (matVrai(r['hepB0'])) court ? 'HépB' : 'Hép. B',
        ].join(' ');
    return CrudMat(
      collection: c.magasin.collection('naissances'),
      entite: 'dossier bébé',
      entiteP: 'dossiers bébé',
      prefixeId: 'NAI',
      triInitial: 'dateHeure',
      sensInitial: 'desc',
      colonnes: [
        _colRef('N°'),
        ColonneTableau(
            cle: 'mere',
            libelle: 'Nouveau-né de',
            texte: (r) => 'Nouveau-né de ${r['mere']} ${r['mereCode']} — ${matDateHeure(r['dateHeure'])}',
            rendu: (_, r) => matCelPatient('Nouveau-né de ${r['mere']}', '${r['mereCode']} — ${matDateHeure(r['dateHeure'])}')),
        ColonneTableau(cle: 'poids', libelle: 'Poids (kg)', droite: true, valeur: (r) => matNum(r['poids']), texte: (r) => matTexteNombre(r['poids'])),
        ColonneTableau(
            cle: 'pc',
            libelle: 'PC (cm)',
            droite: true,
            valeur: (r) => matNum(r['pc']),
            texte: (r) => r['pc'] == null ? '—' : matTexteNombre(r['pc']),
            rendu: (_, r) => mesure(r['pc'], matPcHorsBornes(r))),
        ColonneTableau(
            cle: 'pt',
            libelle: 'PT (cm)',
            droite: true,
            valeur: (r) => matNum(r['pt']),
            texte: (r) => r['pt'] == null ? '—' : matTexteNombre(r['pt']),
            rendu: (_, r) => mesure(r['pt'], matPtHorsBornes(r))),
        ColonneTableau(cle: 'apgar5', libelle: 'Apgar 1/5/10', droite: true, valeur: (r) => matNum(r['apgar5']), texte: matApgarTexte),
        _colOuiBadge('reanimation', 'Réanimation', (r) => matVrai(r['reanimation']), 'Réanimé — fonction 7 SONU', TonSigh.danger, '—'),
        ColonneTableau(
            cle: 'vitK1',
            libelle: 'Soins J0',
            texte: (r) => soins(r).isEmpty ? 'Aucun soin tracé' : soins(r),
            rendu: (_, r) {
              final l = soins(r).isEmpty ? <String>[] : [if (matVrai(r['vitK1'])) 'Vit K1', if (matVrai(r['vpo0'])) 'VPO0', if (matVrai(r['bcg'])) 'BCG', if (matVrai(r['hepB0'])) 'Hép. B'];
              return l.isEmpty
                  ? const BadgeSigh('Aucun soin tracé', ton: TonSigh.attention)
                  : matBadges([for (final x in l) (x, TonSigh.succes)]);
            }),
      ],
      champs: _champsNaissance,
      valeursInitiales: () => {'vivant': true, 'declare': false, 'vitK1': true, 'collyre': true},
      valeursEdition: (f) => matValeursEdition(f, const ['dateHeure']),
      transformer: (ctx, v) => _fiche_naissance(ctx, v, null),
      transformerExistante: _fiche_naissance,
      // INT-MAT-03 : même collection que le registre : le dossier du nouveau-né naît à l'enregistrement ; rattachement M9 / M10 en un clic.
      apresCreation: (ctx, f) {
        final d = matCreerDossierNouveauNe(c, f);
        return (annuler: d.annuler, message: d.message);
      },
      actionsSup: (ctx, r) => actionsNouveauNe(ctx, c, r),
      filtres: [_filtreOuiNon('reanimation', 'Réanimation', 'Réanimés', 'Sans réanimation', (r) => matVrai(r['reanimation']))],
      referenceToast: (f) => '${f['reference'] ?? ''}',
      kpis: (ctx, rows) {
        final hors = rows.where((r) => matAlertesNouveauNe(r).isNotEmpty).length;
        return [
          _kpi('Dossiers bébé', matNombre(rows.length), LucideIcons.baby, TonSigh.navy),
          _kpi('Mesures hors bornes', matNombre(hors), LucideIcons.triangleAlert, hors > 0 ? TonSigh.danger : TonSigh.succes,
              'PC ${matTexteNombre(b.pcMin)}–${matTexteNombre(b.pcMax)} · PT ${matTexteNombre(b.ptMin)}–${matTexteNombre(b.ptMax)} · Apgar 5 min ≥ ${matTexteNombre(b.apgarSeuil5min)}'),
          _kpi('Réanimations', matNombre(rows.where((r) => matVrai(r['reanimation'])).length), LucideIcons.heartPulse, TonSigh.attention, 'Fonction 7 SONU'),
          _kpi('Vitamine K1', matPct(rows.where((r) => matVrai(r['vitK1'])).length, rows.length), LucideIcons.syringe, TonSigh.info),
        ];
      },
      etat: (ctx, r) => matImprimer(ctx,
          titre: 'Volet nouveau-né',
          sousTitre: 'Nouveau-né de ${r['mere']} — ${r['reference']}',
          cartouche: [
            ('Mère', '${r['mere']}'),
            ('Dossier mère', '${r['mereCode']}'),
            ('Naissance', matDateHeure(r['dateHeure'])),
            ('Sexe', r['sexe'] == 'M' ? 'Masculin' : 'Féminin'),
            ('Statut', matVrai(r['vivant']) ? 'Né vivant' : 'Mort-né'),
            ('Référence', '${r['reference']}'),
          ],
          blocs: [
            matBlocRubriques([
              ('Poids / taille', '${matTexteNombre(r['poids'])} kg · ${matOuTiret(matTexteNombre(r['taille']))} cm'),
              ('Périmètre crânien (PC)', '${matOuTiret(matTexteNombre(r['pc']))} cm'),
              ('Périmètre thoracique (PT)', '${matOuTiret(matTexteNombre(r['pt']))} cm'),
              ('Apgar 1 / 5 / 10 min', matApgarTexte(r)),
              ('Réanimation néonatale', matVrai(r['reanimation']) ? 'OUI — fonction 7 SONU' : 'Non'),
              ('Soins essentiels', [if (matVrai(r['vitK1'])) 'Vitamine K1', if (matVrai(r['collyre'])) 'Collyre'].join(', ').isEmpty ? '—' : [if (matVrai(r['vitK1'])) 'Vitamine K1', if (matVrai(r['collyre'])) 'Collyre'].join(', ')),
              ('Vaccins J0', [if (matVrai(r['vpo0'])) 'VPO0', if (matVrai(r['bcg'])) 'BCG', if (matVrai(r['hepB0'])) 'Hépatite B'].join(', ').isEmpty ? '—' : [if (matVrai(r['vpo0'])) 'VPO0', if (matVrai(r['bcg'])) 'BCG', if (matVrai(r['hepB0'])) 'Hépatite B'].join(', ')),
              // 08/12/2026 : les autres soins ou tests effectués, s'ils sont saisis.
              if ('${r['autresSoins'] ?? ''}'.trim().isNotEmpty) ('Autres soins / tests effectués', '${r['autresSoins']}'.trim()),
            ], libelleValeur: 'Valeur')
          ],
          signatures: const [Signature('La Sage-femme')]),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m4-deces
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranDeces extends StatelessWidget with EcranMaquette {
  const EcranDeces({super.key});
  @override
  String get titre => 'Registre des décès';
  @override
  String get description => 'Enregistrement des décès survenus dans l’établissement : date, heure, cause et déclaration.';

  static List<String> get lieux => ListesReference.valeurs('listes.m4.lieuxDeSurvenue');

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    Fiche fiche(Fiche v, Fiche? e) {
      matRattacher(v, matPatients(c.magasin));
      v['reference'] = e?['reference'] ?? RegistresPoste.reference(c.magasin, 'maternite.deces', date: v['dateHeure'], historique: () => numeroSuivant('maternite.deces', date: v['dateHeure'], existants: c.magasin.collection('deces').toutes));
      matRecomposerDateHeure(v, 'dateHeure');
      completerCim10(c.magasin, v, prefixe: 'causeImmediate');
      completerCim10(c.magasin, v, prefixe: 'causeInitiale');
      // Les champs ajoutés le 07/12/2026 (catégorie, CIM-10) ne s'écrivent que renseignés.
      for (final k in const ['categorie', 'causeImmediateCode', 'causeImmediateLibelle', 'causeInitialeCode', 'causeInitialeLibelle']) {
        if ('${v[k] ?? ''}'.trim().isEmpty) v.remove(k);
      }
      return matSansNuls(v);
    }

    // LE LIT LIBÉRÉ PAR UN DÉCÈS (INT-HOS-02, Direction, 07/12/2026) : le séjour en cours du défunt se clôt (sortie « décès »), le lit passe « à nettoyer » et la tâche de
    // bionettoyage naît. La facture du séjour reste à établir (commande « Facture du séjour » de la fiche). L'annulation du constat rétablit tout.
    ({VoidCallback? annuler, String? message})? apresCreation(BuildContext ctx, Fiche d) {
      final m = c.magasin;
      final jour = '${d['dateHeure'] ?? ''}'.length >= 10 ? '${d['dateHeure']}'.substring(0, 10) : iso(c.aujourdhui);
      // SPÉCIFICATION DU 08/12/2026 : un décès CLÔT les rendez-vous futurs et les dossiers obstétricaux actifs du défunt ; une catégorie auditée (maternel, néonatal,
      // mort-né) naît « À auditer » (audit SDMR).
      final suites = matSuitesDeces(d['patientId'], jour: jour, rendezVous: m.collection('rendezvous').actives, dossiers: m.collection('dossiersObstetricaux').actives);
      final annulersSuites = <VoidCallback>[
        for (final id in suites.rendezVous) m.collection('rendezvous').mettreAJour(id, {'statut': 'annule', 'motifAnnulation': 'Décès du patient'}),
        for (final id in suites.dossiers) m.collection('dossiersObstetricaux').mettreAJour(id, {'statutDossier': 'clos', 'motifCloture': 'Décès', 'clotureLe': c.aujourdhui.toIso8601String()}),
        if (matCategoriesAuditSdmr.contains('${d['categorie'] ?? ''}')) m.collection('deces').mettreAJour(d['id'], {'auditSdmr': 'a_auditer'}),
      ];
      final messageSuites = suites.rendezVous.isEmpty && suites.dossiers.isEmpty ? '' : ' ${suites.rendezVous.length} rendez-vous annulé(s), ${suites.dossiers.length} dossier(s) obstétrical(aux) clos.';
      void annulerSuites() {
        for (final x in annulersSuites.reversed) {
          x();
        }
      }

      final adm = hosEnCours(m.collection('admissions').actives).where((a) => '${a['patientId']}' == '${d['patientId']}' && '${d['patientId'] ?? ''}'.isNotEmpty).firstOrNull;
      if (adm == null) return annulersSuites.isEmpty ? null : (annuler: annulerSuites, message: messageSuites.trim().isEmpty ? null : messageSuites.trim());
      final annulerAdm = m.collection('admissions').mettreAJour(adm['id'], {'statut': 'sortie', 'dateSortie': jour, 'etatSortie': 'Décédé', 'modeSortie': 'deces', 'decesId': d['id']});
      final annulerLit = marquerLitANettoyer(c, adm['lit'], admissionId: adm['id'], cause: 'décès');
      m.collection('deces').mettreAJour(d['id'], {'admissionId': adm['id'], 'lit': adm['lit']});
      m.journaliser('Séjour clos par un décès', 'M4', 'Admission', '${adm['reference'] ?? adm['id']}', {'statut': 'en_cours'}, {'statut': 'sortie', 'deces': d['reference']});
      return (
        annuler: () {
          annulerLit?.call();
          annulerAdm();
          annulerSuites();
        },
        message: 'Séjour ${adm['reference'] ?? ''} clos, lit ${adm['lit']} à nettoyer ; la facture du séjour reste à établir.$messageSuites'
      );
    }

    return CrudMat(
      // Les trous justifiés en tête du registre ; « Clore les plages de l'année » sur la mère (décision du 10/12/2026).
      intro: introRegistre(c, 'deces'),
      collection: c.magasin.collection('deces'),
      entite: 'décès',
      entiteP: 'décès',
      prefixeId: 'DEC',
      triInitial: 'dateHeure',
      sensInitial: 'desc',
      colonnes: [
        _colRef('N°'),
        _colDateHeure('dateHeure', 'Date et heure'),
        _colPatient('Patient'),
        const ColonneTableau(cle: 'cause', libelle: 'Cause du décès'),
        const ColonneTableau(cle: 'lieu', libelle: 'Lieu'),
        const ColonneTableau(cle: 'medecin', libelle: 'Médecin constatant'),
        _colOuiBadge('declare', 'Déclaration', (r) => matVrai(r['declare']), 'Déclaré', TonSigh.succes, 'À déclarer', tonNon: TonSigh.attention),
        // Audit SDMR (spécification du 08/12/2026) : « À auditer » pour un décès maternel, néonatal ou un mort-né ; « Audité » une fois l'audit tracé.
        ColonneTableau(
            cle: 'auditSdmr',
            libelle: 'Audit SDMR',
            texte: (r) => r['auditSdmr'] == 'audite' ? 'Audité' : (r['auditSdmr'] == 'a_auditer' ? 'À auditer' : '—'),
            rendu: (_, r) => r['auditSdmr'] == 'audite'
                ? const BadgeSigh('Audité', ton: TonSigh.succes)
                : (r['auditSdmr'] == 'a_auditer' ? const BadgeSigh('À auditer', ton: TonSigh.attention) : matMuet('—'))),
      ],
      champs: (m) => [
        ChampDef(nom: 'patientCode', libelle: 'Patient', type: TypeChamp.select, requis: true, options: matOptionsPatients(m), col: ColChamp.plein),
        ...matChampsDateHeure('dateHeure', 'Date et heure du décès'),
        // Catégories de la spécification du 08/12/2026 (maternel < 42 j post-partum, néonatal précoce 0-7 j, tardif 8-28 j, mort-né) ; une ancienne saisie libre se relit.
        ChampDef(nom: 'categorie', libelle: 'Catégorie', type: TypeChamp.select, options: [for (final x in matCategoriesDeces) OptionChamp(x.code, x.libelle)]),
        // TROIS LIGNES (Direction, 08/12/2026) : Catégorie + Cause du décès ; cause immédiate (code + libellé) ; cause initiale (code + libellé). Chaque champ en demi-largeur.
        const ChampDef(nom: 'cause', libelle: 'Cause du décès', requis: true),
        // CIM-10 (Direction, 07/12/2026) : cause immédiate et cause initiale, au référentiel importé ou saisies.
        ...champsCim10(m, prefixe: 'causeImmediate', titre: 'Cause immédiate (CIM-10)', colLibelle: ColChamp.demi),
        ...champsCim10(m, prefixe: 'causeInitiale', titre: 'Cause initiale (CIM-10)', colLibelle: ColChamp.demi),
        ChampDef(nom: 'lieu', libelle: 'Lieu', type: TypeChamp.select, options: _opts(lieux)),
        // Le médecin constatant est un MÉDECIN (jamais une sage-femme ni un infirmier), agent actif du personnel.
        ChampDef(nom: 'medecin', libelle: 'Médecin constatant', type: TypeChamp.select, requis: true, options: matMedecins(m)),
        const ChampDef(nom: 'declare', libelle: 'Déclaré à l’état civil', type: TypeChamp.case_),
        const ChampDef(nom: 'observations', libelle: 'Observations', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
      ],
      valeursInitiales: () => {},
      valeursEdition: (f) => matValeursEdition(f, const ['dateHeure']),
      refuserFiche: (v, e) {
        final verrou = hosRefusModifierVerrouille(e, 'constat de décès');
        if (verrou != null) return '${verrou.motif} ${verrou.geste}';
        if (e != null && '${v['medecin'] ?? ''}' == '${e['medecin'] ?? ''}') return null;
        final r = matRefusMedecinConstatant(nom: '${v['medecin'] ?? ''}', estMedecin: matEstMedecinNomme(c.magasin, v['medecin']));
        return r == null ? null : '${r.motif} ${r.geste} (${r.code})';
      },
      verrouillee: hosDocumentVerrouille,
      apresCreation: apresCreation,
      actionsSup: (ctx, r) => [
        if (c.droit.editer && r['auditSdmr'] == 'a_auditer')
          BoutonIcone(
              key: Key('deces:audit:${r['id']}'),
              icone: LucideIcons.clipboardCheck,
              libelle: 'Marquer audité (SDMR)',
              onPressed: () {
                final annuler = c.magasin.collection('deces').mettreAJour(r['id'], {'auditSdmr': 'audite', 'auditeLe': c.aujourdhui.toIso8601String(), 'auditePar': acteur(c).nom});
                ToastsSigh.afficher(ctx, 'Décès marqué audité (SDMR).', type: TypeToast.succes, annuler: annuler);
              }),
        if (c.droit.editer && !hosDocumentVerrouille(r))
          BoutonIcone(
              key: Key('deces:valider:${r['id']}'),
              icone: LucideIcons.lock,
              libelle: 'Valider et verrouiller le certificat',
              onPressed: () {
                final v = hosValiderDocument(r,
                    libelle: 'certificat de décès',
                    agent: acteur(c).nom,
                    maintenant: c.aujourdhui,
                    champsRequis: const {'cause': 'Cause du décès', 'medecin': 'Médecin constatant'},
                    estMedecin: matEstMedecinNomme(c.magasin, r['medecin']));
                if (v.refus != null) {
                  ToastsSigh.afficher(ctx, v.refus!.motif, type: TypeToast.erreur, detail: '${v.refus!.geste} (${v.refus!.code})');
                  return;
                }
                final annuler = c.magasin.collection('deces').mettreAJour(r['id'], v.patch!);
                ToastsSigh.afficher(ctx, 'Certificat de décès validé et verrouillé.', type: TypeToast.succes, detail: '${r['reference']}', annuler: annuler);
              }),
        if ('${r['admissionId'] ?? ''}'.isNotEmpty && c.droit.editer)
          BoutonIcone(
              key: Key('deces:facture:${r['id']}'),
              icone: LucideIcons.receipt,
              libelle: 'Facture du séjour',
              onPressed: () => EcranSortieAvisMedical.facturerSoinsRealises(ctx, c, {'admissionId': r['admissionId'], 'dateSortie': '${r['dateHeure'] ?? ''}'.length >= 10 ? '${r['dateHeure']}'.substring(0, 10) : null})),
      ],
      transformer: (ctx, v) => fiche(v, null),
      transformerExistante: (ctx, v, e) => fiche(v, e),
      filtres: [FiltreTableau(nom: 'lieu', libelle: 'Lieu', options: _opts(lieux))],
      referenceToast: (f) => '${f['reference'] ?? ''}',
      kpis: (ctx, rows) {
        // « Sur l'année <année> » : l'année EN COURS de l'horloge du poste (la maquette écrivait 2026, écart E406 ; corrigé au lot 0, E3836).
        final an = ContexteEcran.of(ctx).aujourdhui.year;
        final annee = rows.where((r) => (DateTime.tryParse('${r['dateHeure'] ?? ''}')?.toLocal().year) == an).length;
        return [
          _kpi('Décès enregistrés', matNombre(rows.length), LucideIcons.fileText, TonSigh.neutre),
          _kpi('Sur l’année $an', matNombre(annee), LucideIcons.calendar, TonSigh.navy),
          _kpi('À déclarer', matNombre(rows.where((r) => !matVrai(r['declare'])).length), LucideIcons.fileClock, TonSigh.attention),
          _kpi('Causes distinctes', matNombre({for (final r in rows) '${r['cause']}'}.length), LucideIcons.list, TonSigh.info),
        ];
      },
      etat: (ctx, r) => matImprimer(ctx,
          titre: 'Déclaration de décès',
          sousTitre: '${r['reference']}',
          filigrane: 'Document officiel',
          cartouche: [
            ('Patient', '${r['patient']}'),
            ('Dossier', '${r['patientCode']}'),
            ('Date et heure', matDateHeure(r['dateHeure'])),
            ('Lieu', matOuTiret(r['lieu'])),
            ('Médecin constatant', '${r['medecin'] ?? ''}'),
            ('Référence', '${r['reference']}'),
          ],
          blocs: [
            const BlocTexte('Le médecin soussigné certifie avoir constaté le décès de la personne désignée ci-dessus.'),
            matBlocRubriques([
              ('Date et heure du décès', matDateHeure(r['dateHeure'])),
              ('Lieu du décès', matOuTiret(r['lieu'])),
              ('Cause du décès', '${r['cause'] ?? ''}'),
              if ('${r['causeImmediateCode'] ?? r['causeImmediateLibelle'] ?? ''}'.isNotEmpty)
                ('Cause immédiate (CIM-10)', '${r['causeImmediateCode'] ?? ''} ${r['causeImmediateLibelle'] ?? ''}'.trim()),
              if ('${r['causeInitialeCode'] ?? r['causeInitialeLibelle'] ?? ''}'.isNotEmpty)
                ('Cause initiale (CIM-10)', '${r['causeInitialeCode'] ?? ''} ${r['causeInitialeLibelle'] ?? ''}'.trim()),
              ('Statut du certificat', hosDocumentVerrouille(r) ? 'Validé et verrouillé par ${r['validePar'] ?? '—'}' : 'Brouillon (non validé)'),
              ('Observations', matOuTiret(r['observations'])),
            ])
          ],
          signatures: [
            Signature('Le Médecin constatant', nom: '${r['medecin'] ?? ''}', mention: 'Signature et cachet'),
            const Signature('Le Directeur Médical', qualite: PaiQualite.directeurMedical)
          ]),
    );
  }
}
