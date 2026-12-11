import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m2/praticiens_commun.dart' show praticienEstMedecin;
import 'hos_commun.dart' show champsCim10, completerCim10;
import 'hos_erratum.dart';
import 'surv_commun.dart';

/// `m3-rapport` — « Rapport médical » : le compte rendu complet d'un séjour, quatorze rubriques reprises du document officiel. Les HYPOTHÈSES
/// diagnostiques, le diagnostic RETENU et le diagnostic de SORTIE sont trois champs distincts : les fondre ferait perdre le cheminement.
/// E380 : la référence `RAP-` est lue sur le registre (la maquette la tirait d'un compteur de page : doublon à la première création de chaque session).
/// Écart signalé, porté fidèlement (E381) : la modification n'a pas de `transform` — changer le patient laisse son nom, son âge et son adresse d'avant.
class EcranRapport extends StatelessWidget with EcranMaquette {
  const EcranRapport({super.key});

  @override
  String get titre => 'Rapport médical';

  @override
  String get description =>
      'Compte rendu complet d’un séjour : anamnèse, examen physique, diagnostics et traitements.';

  @override
  String get regle =>
      'Les hypothèses diagnostiques, le diagnostic retenu et le diagnostic de sortie sont trois champs distincts, comme sur le formulaire officiel. Les fondre ferait perdre le cheminement, qui est précisément ce qui rend un rapport médical utile. Le rapport s’imprime sous la variante C de l’en-tête, celle du document réel.';

  /// Les rubriques rédigées, dans l'ordre du formulaire officiel (clé, intitulé).
  static const rubriques = [
    ('motif', 'Motif de consultation'),
    ('anamnese', 'Anamnèse'),
    ('examenPhysique', 'Examen physique'),
    ('hypotheses', 'Hypothèses diagnostiques'),
    ('traitementEntree', 'Traitement d’entrée'),
    ('examensParacliniques', 'Examens paracliniques'),
    ('diagnosticRetenu', 'Diagnostic retenu'),
    ('traitementReajuste', 'Traitement réajusté'),
    ('evolution', 'Évolution et traitement des complications'),
    ('traitementSortie', 'Traitement de sortie'),
    ('diagnosticSortie', 'Diagnostic de sortie'),
  ];

  /// [riche] : une rubrique RÉDIGÉE du rapport (anamnèse, examen physique, évolution ; hypothèses, traitements et examens paracliniques depuis la décision de la Direction du 25/11/2026) passe à
  /// l'éditeur riche, texte brut gardé sous son nom, Delta sous `<nom>Riche`. Le motif et les deux diagnostics restent des champs courts.
  static ChampDef _zone(String nom, String libelle, int lignes, {bool requis = false, String? aide, bool riche = false}) => ChampDef(
      nom: nom,
      libelle: libelle,
      type: riche ? TypeChamp.texteRiche : TypeChamp.textarea,
      stockageTexte: riche,
      lignes: lignes,
      requis: requis,
      aide: aide,
      col: ColChamp.plein);

  static List<ChampDef> champs(Magasin m) => [
        ChampDef(
            nom: 'patientCode',
            libelle: 'Patient',
            type: TypeChamp.select,
            requis: true,
            options: optionsPatientsM3(m)),
        const ChampDef(nom: 'dateEntree', libelle: 'Date d’entrée', type: TypeChamp.date, requis: true),
        const ChampDef(nom: 'dateSortie', libelle: 'Date de sortie', type: TypeChamp.date),
        _zone('motif', 'Motif de consultation', 2, requis: true),
        _zone('anamnese', 'Anamnèse', 4, requis: true, riche: true),
        _zone('examenPhysique', 'Examen physique', 5, requis: true, riche: true),
        _zone('hypotheses', 'Hypothèses diagnostiques', 2,
            requis: true, aide: 'Ce que l’on suspecte à l’entrée — à distinguer du diagnostic retenu.', riche: true),
        _zone('traitementEntree', 'Traitement d’entrée', 3, requis: true, riche: true),
        _zone('examensParacliniques', 'Examens paracliniques', 3, riche: true),
        _zone('diagnosticRetenu', 'Diagnostic retenu', 2, requis: true, aide: 'Ce que les examens ont confirmé.'),
        _zone('traitementReajuste', 'Traitement réajusté', 4, riche: true),
        _zone('evolution', 'Évolution et traitement des complications', 4, riche: true),
        _zone('traitementSortie', 'Traitement de sortie', 3, riche: true),
        _zone('diagnosticSortie', 'Diagnostic de sortie', 2,
            requis: true, aide: 'Tient compte de l’évolution et des complications.'),
        ChampDef(
            nom: 'medecinId',
            libelle: 'Médecin traitant',
            type: TypeChamp.select,
            requis: true,
            options: optionsSoignants(m, praticienEstMedecin)),
        // Le séjour (Direction, 07/12/2026) : ses données s'importent (motif, constantes, actes, traitement) ; le diagnostic principal se code en CIM-10.
        ChampDef(
            nom: 'admissionId',
            libelle: 'Séjour (import des constantes, actes et diagnostics)',
            type: TypeChamp.select,
            col: ColChamp.plein,
            aide: 'Les rubriques laissées vides reprennent les données du séjour : motif d’admission, dernières constantes, actes réalisés, traitement prescrit.',
            options: [
              const OptionChamp('', '— aucun séjour —'),
              for (final a in m.collection('admissions').actives) OptionChamp('${a['id']}', '${a['reference'] ?? a['id']} — ${a['patient'] ?? ''} (${a['statut'] == 'en_cours' ? 'en cours' : 'sorti'})'),
            ]),
        ...champsCim10(m, titre: 'Diagnostic principal (CIM-10)'),
      ];

  /// IMPORTER LES DONNÉES DU SÉJOUR dans les rubriques laissées vides (jamais sur un rapport validé) : `hosImportSejourCrh`.
  static void importerSejour(Magasin m, Map<String, Object?> v) {
    final a = '${v['admissionId'] ?? ''}'.isEmpty ? null : m.collection('admissions').parId(v['admissionId']);
    if (a == null) return;
    final i = hosImportSejourCrh(
      admission: a,
      constantes: m.collection('constantes').actives,
      soins: m.collection('soins').actives,
      interventions: m.collection(colInterventionsBloc).actives,
      prescriptions: m.collection('prescriptions').actives,
    );
    void poser(String cle, String? texte) {
      if (texte == null || texte.isEmpty || '${v[cle] ?? ''}'.trim().isNotEmpty) return;
      v[cle] = texte;
    }

    poser('motif', i['motif']);
    poser('examensParacliniques', [i['constantes'], i['actes']].where((x) => x != null && x.isNotEmpty).join('\n'));
    poser('traitementSortie', i['traitementSortie']);
    if ('${v['dateEntree'] ?? ''}'.isEmpty) v['dateEntree'] = a['dateEntree'];
    if ('${v['dateSortie'] ?? ''}'.isEmpty && '${a['dateSortie'] ?? ''}'.isNotEmpty) v['dateSortie'] = a['dateSortie'];
  }

  static Map<String, Object?> initiales(Fiche? r) => r == null
      ? {}
      : {
          for (final k in [
            'patientCode', 'dateEntree', 'dateSortie', 'medecinId',
            for (final x in rubriques) x.$1,
          ])
            k: r[k] ?? ''
        };

  /// Création : la fiche complète (identité recopiée du patient) ; modification : les dérivés (patient, âge, sexe, adresse, téléphone, médecin) sont
  /// RECALCULÉS depuis les valeurs saisies, sinon un changement de patient ou de médecin laissait l'ancien nom au registre et sur la pièce imprimée (E381 soldé ici ;
  /// la maquette porte encore le défaut).
  static Fiche construire(Magasin m, CollectionMagasin col, Map<String, Object?> v, Fiche? r, DateTime maintenant) {
    importerSejour(m, v);
    completerCim10(m, v);
    final pt = patientParCode(m, v['patientCode']);
    final derives = {
      'patientId': pt?['id'],
      'patient': pt != null ? '${pt['nom']} ${pt['prenom']}' : v['patientCode'],
      'age': pt != null ? ageAnnees(pt['dateNaissance'], maintenant) : null,
      'sexe': pt?['sexe'],
      'adresse': pt?['quartier'],
      'telephone': pt?['telephone'],
      'medecin': nomSoignant(m, v['medecinId']),
    };
    if (r != null) return {...v, ...derives};
    return {
      'statut': 'actif',
      ...v,
      'reference': numeroSuivant('hospitalisation.rapports', existants: col.toutes),
      ...derives,
    };
  }

  static void imprimer(BuildContext context, ContexteEcran c, Fiche r) {
    afficherApercu(
        context,
        PieceA4(
            titre: 'RAPPORT MÉDICAL',
            sousTitre: '${r['reference']} — ${r['patient']}',
            cartouche: [
              ('Nom et prénoms', '${r['patient']}'),
              ('Âge', r['age'] != null ? '${r['age']} ans' : '—'),
              ('Sexe', vrai(r['sexe']) ? '${r['sexe']}' : '—'),
              ('Adresse', vrai(r['adresse']) ? '${r['adresse']}' : '—'),
              ('Téléphone', vrai(r['telephone']) ? '${r['telephone']}' : '—'),
              ('Date d’entrée', dateTexte(r['dateEntree'])),
              ('Date de sortie', vrai(r['dateSortie']) ? dateTexte(r['dateSortie']) : '—'),
            ],
            blocs: [
              if ('${r['cim10Code'] ?? r['cim10Libelle'] ?? ''}'.isNotEmpty) BlocTexte('Diagnostic principal (CIM-10) : ${r['cim10Code'] ?? ''} ${r['cim10Libelle'] ?? ''}'.trim(), gras: true),
              for (final x in rubriques)
                if (vrai(r[x.$1])) ...[
                  BlocTexte('${x.$2} :', gras: true),
                  // Une rubrique rédigée s'imprime avec sa mise en forme (éditeur riche) ; une rubrique simple, ou une fiche d'avant, en texte brut.
                  blocTexteOuRiche(r, x.$1),
                ],
              // Les errata datés s'impriment à la suite : le rapport validé, lui, ne change pas.
              if (errataTexte(r).isNotEmpty) ...[BlocTexte('ERRATA', gras: true), ...errataBlocs(r)],
            ],
            signatures: [Signature('Le Médecin traitant', nom: '${r['medecin']}', mention: 'Signature et cachet')],
            reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
            utilisateur: acteur(c).nom,
            edite: c.aujourdhui));
  }

  // Tout l'écran porte des données d'hospitalisation d'un patient : refusée la catégorie, il le dit au lieu de s'ouvrir (point unique `GardeSensible`).
  @override
  Widget build(BuildContext context) => GardeSensible(categorie: 'hospitalisation_soins', enfant: Builder(builder: _corps));

  Widget _corps(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('rapportsMedicaux');
    return ListenableBuilder(
      listenable: col,
      builder: (context, _) {
        final rows = col.actives;
        final clos = rows.where((r) => vrai(r['dateSortie'])).length;
        final tri = trierPar(rows, (r) => r['dateEntree']).reversed.toList();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          KpiGrilleSigh(kpis: [
            KpiSigh(libelle: 'Rapports médicaux', valeur: nombre(rows.length), icone: LucideIcons.fileText, ton: TonSigh.navy),
            KpiSigh(libelle: 'Séjours clos', valeur: nombre(clos), icone: LucideIcons.logOut, ton: TonSigh.succes),
            KpiSigh(
                libelle: 'En cours',
                valeur: nombre(rows.length - clos),
                icone: LucideIcons.clock,
                ton: rows.length - clos > 0 ? TonSigh.attention : TonSigh.neutre),
            KpiSigh(
                libelle: 'Rubriques du formulaire',
                valeur: '14',
                icone: LucideIcons.list,
                ton: TonSigh.neutre,
                indice: 'reprises du document officiel'),
          ]),
          const SizedBox(height: 16),
          RegistreFormulaire(
            collection: col,
            lignes: tri,
            prefixe: 'RAP',
            nomExport: 'rapportsMedicaux',
            messageVide: 'Aucun rapport médical enregistré.',
            libelleNouveau: 'Nouveau rapport',
            titreCreation: 'Rapport médical',
            toastCreation: 'Rapport médical créé.',
            tailleCreation: TailleModale.xl,
            champs: (_) => champs(c.magasin),
            initiales: initiales,
            construire: (v, r) => construire(c.magasin, col, v, r, c.aujourdhui),
            // Un rapport VALIDÉ est verrouillé (Direction, 07/12/2026) : « Modifier » est absent, et une modification est refusée par son nom.
            modifiablePour: (r) => !hosDocumentVerrouille(r),
            // Filtres avancés (Spécification Hospitalisation & Bloc, 08/12/2026) : statut du rapport, séjour clos ou en cours.
            filtres: [
              FiltreTableau(
                  nom: 'statutRedaction',
                  libelle: 'Statut',
                  options: const [OptionChamp('valide', 'Validé / verrouillé'), OptionChamp('brouillon', 'Brouillon')],
                  correspond: (r, v) => hosDocumentVerrouille(r) == (v == 'valide')),
              FiltreTableau(
                  nom: 'sejour',
                  libelle: 'Séjour',
                  options: const [OptionChamp('clos', 'Clos'), OptionChamp('en_cours', 'En cours')],
                  correspond: (r, v) => vrai(r['dateSortie']) == (v == 'clos')),
            ],
            avant: (v, r) {
              final x = hosRefusModifierVerrouille(r, 'rapport médical');
              return x == null ? null : '${x.motif} ${x.geste} (${x.code})';
            },
            titreFiche: (r) => '${r['reference']}',
            actionsLigneSupp: (ctx, r) => [
              BoutonIcone(
                  icone: LucideIcons.printer,
                  libelle: 'Imprimer le rapport',
                  onPressed: () => imprimer(context, c, r)),
              if (c.droit.editer && !hosDocumentVerrouille(r))
                BoutonIcone(
                    key: Key('crh:valider:${r['id']}'),
                    icone: LucideIcons.lock,
                    libelle: 'Valider et verrouiller',
                    onPressed: () {
                      final v = hosValiderDocument(r,
                          libelle: 'rapport médical',
                          agent: acteur(c).nom,
                          maintenant: c.aujourdhui,
                          champsRequis: const {'diagnosticSortie': 'Diagnostic de sortie', 'medecinId': 'Médecin traitant'});
                      if (v.refus != null) {
                        ToastsSigh.afficher(ctx, v.refus!.motif, type: TypeToast.erreur, detail: '${v.refus!.geste} (${v.refus!.code})');
                        return;
                      }
                      final annuler = col.mettreAJour(r['id'], v.patch!);
                      c.magasin.journaliser('Validation d’un rapport médical', 'M3', 'Rapport médical', '${r['reference']}', null, {'validePar': acteur(c).nom});
                      ToastsSigh.afficher(ctx, 'Rapport médical validé et verrouillé.', type: TypeToast.succes, detail: '${r['reference']}', annuler: annuler);
                    }),
              // Erratum daté d'un rapport validé (Spécification Hospitalisation & Bloc, 08/12/2026).
              if (boutonErratum(ctx, c, 'rapportsMedicaux', r, 'rapport médical') case final b?) b,
            ],
            colonnes: [
              const ColonneTableau(cle: 'reference', libelle: 'Référence'),
              ColonneTableau(
                  cle: 'patient',
                  libelle: 'Patient',
                  texte: (r) => '${r['patient']} — ${r['patientCode']}'),
              ColonneTableau(cle: 'dateEntree', libelle: 'Entrée', texte: (r) => dateTexte(r['dateEntree'])),
              ColonneTableau(
                  cle: 'dateSortie',
                  libelle: 'Sortie',
                  texte: (r) => vrai(r['dateSortie']) ? dateTexte(r['dateSortie']) : 'en cours',
                  rendu: (_, r) => vrai(r['dateSortie'])
                      ? Text(dateTexte(r['dateSortie']))
                      : const BadgeSigh('en cours', ton: TonSigh.attention)),
              const ColonneTableau(cle: 'diagnosticSortie', libelle: 'Diagnostic de sortie'),
              const ColonneTableau(cle: 'medecin', libelle: 'Médecin traitant'),
            ],
            detail: (ctx, x) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              DescListeSigh([
                ('Référence', x['reference']),
                ('Patient', x['patient']),
                ('Âge', x['age'] != null ? '${x['age']} ans' : '—'),
                ('Sexe', vrai(x['sexe']) ? x['sexe'] : '—'),
                ('Adresse', vrai(x['adresse']) ? x['adresse'] : '—'),
                ('Téléphone', vrai(x['telephone']) ? x['telephone'] : '—'),
                ('Date d’entrée', dateTexte(x['dateEntree'])),
                ('Date de sortie', vrai(x['dateSortie']) ? dateTexte(x['dateSortie']) : 'séjour en cours'),
                ('Médecin traitant', x['medecin']),
                if ('${x['cim10Code'] ?? x['cim10Libelle'] ?? ''}'.isNotEmpty) ('CIM-10', '${x['cim10Code'] ?? ''} ${x['cim10Libelle'] ?? ''}'.trim()),
                ('Statut', hosDocumentVerrouille(x) ? 'Validé / verrouillé (${x['validePar'] ?? '—'})' : 'Brouillon'),
              ]),
              for (final r in rubriques)
                if (vrai(x[r.$1])) sectionDetail(r.$2, paragrapheDetail('${x[r.$1]}')),
              errataDetail(x),
            ]),
          ),
        ]);
      },
    );
  }
}
