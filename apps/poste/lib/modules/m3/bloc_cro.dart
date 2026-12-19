import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../donnees/tarifs_poste.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m1/commun_m1.dart' show bandeauLectureSeule, imprimerM1;
import '../m2/praticiens_commun.dart' show praticienEstMedecin;
import 'bloc_commun.dart';
import 'bloc_registre.dart';
import 'hos_commun.dart' show champsCim10, completerCim10;
import 'hos_erratum.dart';

/// `m3-bloc-cro` — « Comptes rendus opératoires » : la rédaction et l'impression du compte rendu du secteur Bloc.
///
/// Le compte rendu opératoire est une PIÈCE DE PREUVE : il porte ses TROIS intervenants NOMMÉS — opérateur, aide-opérateur, anesthésiste. Le NIP y est
/// recopié du dossier. Les noms portés par la fiche suivent les identifiants, à la création comme à la modification (écart E411 : la maquette
/// laissait l'ancien nom sur une pièce corrigée).
class EcranCro extends StatelessWidget with EcranMaquette {
  const EcranCro({super.key});

  @override
  String get titre => 'Comptes rendus opératoires';

  @override
  String get description => 'Rédaction et impression du compte rendu opératoire du secteur Bloc.';

  @override
  String get regle =>
      'Le compte rendu opératoire est une pièce de preuve : il porte ses trois intervenants nommés — opérateur, aide-opérateur et anesthésiste. Le NIP y est recopié du dossier. Un compte rendu sans opérateur ne vaut rien le jour où une suite opératoire est contestée.';

  /// La collection des MODÈLES d'intervention (Direction, 07/12/2026) : un texte type (intervention, anesthésie, compte rendu) enregistré depuis un compte rendu, rechargé à
  /// la rédaction du suivant. Aucun modèle n'est livré : la clinique les écrit.
  static const colModeles = 'modelesIntervention';

  static bool _sansModele(Map<String, Object?> v) => '${v['modeleId'] ?? ''}'.isEmpty;

  static List<ChampDef> champs(Magasin m) => [
        if (m.collection(colModeles).actives.isNotEmpty)
          ChampDef(
              nom: 'modeleId',
              libelle: 'Charger un modèle d’intervention',
              type: TypeChamp.select,
              col: ColChamp.plein,
              aide: 'Les rubriques laissées vides reprennent le texte du modèle ; celles saisies l’emportent.',
              options: [
                const OptionChamp('', '— aucun modèle —'),
                for (final x in m.collection(colModeles).actives) OptionChamp('${x['id']}', '${x['libelle']}'),
              ]),
        ChampDef(
            nom: 'patientCode',
            libelle: 'Patient',
            type: TypeChamp.select,
            requis: true,
            options: optionsPatientsBloc(m)),
        const ChampDef(
            nom: 'nip',
            libelle: 'NIP',
            requis: true,
            aide: 'Recopié du dossier — c’est le numéro que porte la fiche d’observation.'),
        const ChampDef(nom: 'dateOperation', libelle: 'Date de l’intervention', type: TypeChamp.date, requis: true),
        const ChampDef(
            nom: 'diagnosticPeroperatoire',
            libelle: 'Diagnostic peropératoire',
            type: TypeChamp.textarea,
            lignes: 2,
            requis: true),
        const ChampDef(
            nom: 'intervention', libelle: 'Intervention chirurgicale', type: TypeChamp.textarea, lignes: 2, requisSi: _sansModele),
        const ChampDef(nom: 'anesthesie', libelle: 'Anesthésie', type: TypeChamp.textarea, lignes: 2, requisSi: _sansModele),
        const ChampDef(
            nom: 'cro',
            libelle: 'Compte rendu opératoire proprement dit',
            // Un document rédigé : éditeur riche (audit du 25/11/2026), texte brut gardé sous `cro` (impression, export), Delta sous `croRiche`.
            type: TypeChamp.texteRiche,
            stockageTexte: true,
            lignes: 10,
            requisSi: _sansModele),
        // CIM-10 du diagnostic (Direction, 07/12/2026) : au référentiel importé, ou saisi.
        ...champsCim10(m, titre: 'Diagnostic (CIM-10)'),
        ChampDef(
            nom: 'operateurId',
            libelle: 'Opérateur',
            type: TypeChamp.select,
            requis: true,
            options: optionsSoignantsBloc(m, praticienEstMedecin)),
        ChampDef(nom: 'aideOperateurId', libelle: 'Aide-opérateur', type: TypeChamp.select, options: [
          const OptionChamp('', '— aucun —'),
          ...optionsSoignantsBloc(m),
        ]),
        ChampDef(
            nom: 'anesthesisteId',
            libelle: 'Anesthésiste',
            type: TypeChamp.select,
            requis: true,
            options: optionsSoignantsBloc(m)),
      ];

  static Fiche construire(ContexteEcran c, Map<String, Object?> v, Fiche? existante) {
    // Le modèle choisi remplit les rubriques laissées vides (jamais celles saisies).
    final mod = '${v['modeleId'] ?? ''}'.isEmpty ? null : c.magasin.collection(colModeles).parId(v['modeleId']);
    if (mod != null) {
      for (final k in const ['intervention', 'anesthesie', 'cro', 'croRiche']) {
        if ('${v[k] ?? ''}'.trim().isEmpty && '${mod[k] ?? ''}'.isNotEmpty) v[k] = mod[k];
      }
    }
    v.remove('modeleId');
    completerCim10(c.magasin, v);
    return blocConstruireCro(v,
        patient: patientParCodeBloc(c.magasin, v['patientCode']),
        nomSoignant: (id) => nomSoignantBloc(c.magasin, id),
        existante: existante,
        toutes: c.magasin.collection('crOperatoires').toutes);
  }

  /// VALIDER ET VERROUILLER : par un médecin (l'opérateur signe), le compte rendu ne se modifie plus.
  static void valider(BuildContext ctx, ContexteEcran c, Fiche r) {
    // L'opérateur est un médecin (la liste ne propose qu'eux) : la validation trace qui verrouille.
    final medecin = optionsSoignantsBloc(c.magasin, praticienEstMedecin).any((o) => o.valeur == '${r['operateurId']}');
    final v = hosValiderDocument(r,
        libelle: 'compte rendu opératoire',
        agent: acteur(c).nom,
        maintenant: c.aujourdhui,
        champsRequis: const {'intervention': 'Intervention chirurgicale', 'cro': 'Compte rendu opératoire', 'operateurId': 'Opérateur'},
        estMedecin: medecin);
    if (v.refus != null) {
      ToastsSigh.afficher(ctx, v.refus!.motif, type: TypeToast.erreur, detail: '${v.refus!.geste} (${v.refus!.code})');
      return;
    }
    final annuler = c.magasin.collection('crOperatoires').mettreAJour(r['id'], v.patch!);
    c.magasin.journaliser('Validation d’un compte rendu opératoire', 'M3', 'CRO', '${r['reference']}', null, {'validePar': acteur(c).nom});
    ToastsSigh.afficher(ctx, 'Compte rendu opératoire validé et verrouillé.', type: TypeToast.succes, detail: '${r['reference']}', annuler: annuler);
  }

  /// ENREGISTRER COMME MODÈLE : l'intervention, l'anesthésie et le compte rendu deviennent un modèle réutilisable (le patient n'y figure pas).
  static void enregistrerModele(BuildContext ctx, ContexteEcran c, Fiche r) {
    final col = c.magasin.collection(colModeles);
    final libelle = '${r['intervention'] ?? ''}'.split('\n').first.trim();
    if (libelle.isEmpty) {
      ToastsSigh.afficher(ctx, 'MODELE_SANS_INTITULE : le compte rendu ne nomme pas l’intervention.', type: TypeToast.erreur, detail: 'Renseigner l’intervention chirurgicale.');
      return;
    }
    final ins = col.inserer({
      'statut': 'actif',
      'libelle': libelle.length > 80 ? libelle.substring(0, 80) : libelle,
      for (final k in const ['intervention', 'anesthesie', 'cro', 'croRiche']) if (r[k] != null) k: r[k],
      'source': r['reference'],
      '_creePar': acteur(c).nom,
      '_creeLe': c.aujourdhui.toIso8601String(),
    }, prefixe: 'MOD');
    ToastsSigh.afficher(ctx, 'Modèle d’intervention enregistré.', type: TypeToast.succes, detail: '${ins.fiche['libelle']}', annuler: ins.annuler);
  }

  static String _ou(Object? v) => '${v ?? ''}'.isEmpty ? '—' : '$v';

  static Widget detail(BuildContext ctx, Fiche r) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DescListeSigh([
          ('Référence', r['reference']),
          ('Date', dateBloc(r['dateOperation'])),
          ('Patient', r['patient']),
          ('NIP', _ou(r['nip'])),
          ('Opérateur', r['operateur']),
          ('Aide-opérateur', _ou(r['aideOperateur'])),
          ('Anesthésiste', r['anesthesiste']),
          if ('${r['cim10Code'] ?? r['cim10Libelle'] ?? ''}'.isNotEmpty) ('CIM-10', '${r['cim10Code'] ?? ''} ${r['cim10Libelle'] ?? ''}'.trim()),
          ('Statut', hosDocumentVerrouille(r) ? 'Validé / verrouillé (${r['validePar'] ?? '—'})' : 'Brouillon'),
        ]),
        sectionBloc('Diagnostic peropératoire', texteBloc(_ou(r['diagnosticPeroperatoire']))),
        sectionBloc('Intervention chirurgicale', texteBloc(_ou(r['intervention']))),
        sectionBloc('Anesthésie', texteBloc(_ou(r['anesthesie']))),
        sectionBloc('Compte rendu opératoire', texteBloc(_ou(r['cro']))),
        errataDetail(r),
      ]);

  /// Une rubrique : un intitulé, puis le texte tel qu'il a été rédigé — les retours à la ligne du praticien sont conservés.
  static List<BlocPiece> _rubrique(String titre, Object? texte) =>
      [BlocTexte(titre.toUpperCase(), gras: true), BlocTexte(_ou(texte))];

  /// TROIS signatures, parce que trois responsabilités distinctes sont engagées : les fondre ferait porter à l'opérateur ce qui relève de
  /// l'anesthésiste.
  static void imprimer(BuildContext ctx, Fiche r) => imprimerM1(ctx,
      titre: 'COMPTE RENDU OPÉRATOIRE',
      sousTitre: '${r['reference']} — ${r['patient']}',
      cartouche: [
        ('Patient', '${r['patient']}'),
        ('NIP', _ou(r['nip'])),
        ('Dossier', _ou(r['patientCode'])),
        ('Date de l’intervention', dateBloc(r['dateOperation'])),
        ('Opérateur', '${r['operateur']}'),
        ('Aide-opérateur', _ou(r['aideOperateur'])),
        ('Anesthésiste', '${r['anesthesiste']}'),
      ],
      blocs: [
        ..._rubrique('Diagnostic peropératoire', r['diagnosticPeroperatoire']),
        ..._rubrique('Intervention chirurgicale', r['intervention']),
        ..._rubrique('Anesthésie', r['anesthesie']),
        // Le compte rendu proprement dit est rédigé à l'éditeur riche : il s'imprime avec sa mise en forme (titres, listes, gras), ou tel qu'il était saisi avant.
        BlocTexte('Compte rendu opératoire'.toUpperCase(), gras: true),
        blocTexteOuRiche(r, 'cro'),
        // Les errata datés s'impriment à la suite : le document validé, lui, ne change pas.
        if (errataTexte(r).isNotEmpty) ...[BlocTexte('ERRATA', gras: true), ...errataBlocs(r)],
      ],
      signatures: [
        Signature('L’opérateur', nom: '${r['operateur']}'),
        Signature('L’aide-opérateur', nom: _ou(r['aideOperateur'])),
        Signature('L’anesthésiste', nom: '${r['anesthesiste']}'),
      ]);

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('crOperatoires');
    return ListenableBuilder(
      listenable: col,
      builder: (context, _) {
        final k = blocKpisCro(col.actives, c.aujourdhui);
        final actesGyneco = TarifsPoste.grille(c.magasin, aujourdhui: c.aujourdhui, famille: 'GYNECO').length;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          bandeauLectureSeule(c),
          kpisBloc([
            KpiSigh(libelle: 'Comptes rendus', valeur: nombre(k.total), icone: LucideIcons.scissors),
            KpiSigh(libelle: 'Ce mois-ci', valeur: nombre(k.mois), icone: LucideIcons.calendar, ton: TonSigh.info),
            KpiSigh(
                libelle: 'Sans aide-opérateur',
                valeur: nombre(k.sansAide),
                icone: LucideIcons.userMinus,
                ton: TonSigh.neutre,
                indice: 'l’aide-opérateur n’est pas obligatoire'),
            KpiSigh(
                libelle: 'Interventions au catalogue',
                valeur: nombre(actesGyneco),
                icone: LucideIcons.list,
                ton: TonSigh.neutre,
                indice: 'actes gynéco-obstétricaux'),
          ]),
          RegistreBloc(
            collection: col,
            entite: 'Compte rendu opératoire',
            prefixeId: 'CRO',
            libelleNouveau: 'Nouveau compte rendu',
            titreNouveau: 'Compte rendu opératoire',
            messageVide: 'Aucun compte rendu opératoire enregistré.',
            lignes: (a) => trierPar([...a], (r) => r['dateOperation']).reversed.toList(),
            champs: (c, _) => champs(c.magasin),
            transformer: construire,
            // Un compte rendu VALIDÉ est verrouillé : « Modifier » est absent, et une modification est refusée par son nom.
            modifiablePour: (r) => !hosDocumentVerrouille(r),
            // Filtres avancés (Spécification Hospitalisation & Bloc, 08/12/2026) : statut, chirurgien.
            filtres: [
              FiltreTableau(
                  nom: 'statutRedaction',
                  libelle: 'Statut',
                  options: const [OptionChamp('valide', 'Validé / verrouillé'), OptionChamp('brouillon', 'Brouillon')],
                  correspond: (r, v) => hosDocumentVerrouille(r) == (v == 'valide')),
              FiltreTableau(nom: 'operateur', libelle: 'Chirurgien', options: [for (final x in {for (final r in col.actives) '${r['operateur'] ?? ''}'}.where((x) => x.isNotEmpty)) OptionChamp(x)]),
            ],
            avant: (c, v, e) {
              final x = hosRefusModifierVerrouille(e, 'compte rendu opératoire');
              return x == null ? null : BlocRefus(x.motif, '${x.geste} (${x.code})');
            },
            detail: detail,
            actionsSup: (ctx, r) => [
              BoutonIcone(
                  icone: LucideIcons.printer,
                  libelle: 'Imprimer le compte rendu',
                  onPressed: () => imprimer(ctx, r)),
              if (c.droit.editer && !hosDocumentVerrouille(r))
                BoutonIcone(key: Key('cro:valider:${r['id']}'), icone: LucideIcons.lock, libelle: 'Valider et verrouiller', onPressed: () => valider(ctx, c, r)),
              // Erratum daté d'un compte rendu validé (Spécification Hospitalisation & Bloc, 08/12/2026).
              if (boutonErratum(ctx, c, 'crOperatoires', r, 'compte rendu opératoire') case final b?) b,
              if (c.droit.editer)
                BoutonIcone(icone: LucideIcons.bookmarkPlus, libelle: 'Enregistrer comme modèle d’intervention', onPressed: () => enregistrerModele(ctx, c, r)),
            ],
            colonnes: [
              const ColonneTableau(cle: 'reference', libelle: 'Référence'),
              ColonneTableau(
                  cle: 'dateOperation',
                  libelle: 'Date',
                  texte: (r) => dateBloc(r['dateOperation']),
                  valeur: (r) => '${r['dateOperation'] ?? ''}'),
              ColonneTableau(
                  cle: 'patient',
                  libelle: 'Patient',
                  texte: (r) => '${r['patient']} — NIP ${_ou(r['nip'])}'),
              const ColonneTableau(cle: 'intervention', libelle: 'Intervention'),
              const ColonneTableau(cle: 'operateur', libelle: 'Opérateur'),
              const ColonneTableau(cle: 'anesthesiste', libelle: 'Anesthésiste'),
            ],
          ),
        ]);
      },
    );
  }
}
