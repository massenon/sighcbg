import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/plages_codes.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../kit/suppression_definitive.dart' show peutSuppressionDefinitive;
import '../m2/cs_modale.dart' show modaleFormulaire;
import '../../shell/contexte_ecran.dart';
import 'commun_m1.dart';
import 'elements_medicaux.dart' show enrichirElementsMedicaux;
import 'fiche.dart';
import '../fiches/blocs_fiche.dart' show journalFiche;
import 'fiche_impression.dart';

/// Les champs du dossier patient (`champs(record)` de `m1-patients.js`) : UNE déclaration pour la modale de modification ET la page d'ouverture.
/// Le code (RG-01, numéro matricule) : en ÉDITION, un champ en lecture seule (figé après enregistrement) ; à la CRÉATION, la page d'ouverture le remplace par `champCodeCreation`
/// (proposé, modifiable avant l'enregistrement).
List<ChampDef> champsPatient(ContexteEcran c, Fiche? r) {
  bool futur(Object? v) {
    final d = dateM1(v);
    return d != null && d.isAfter(c.aujourdhui);
  }

  final tous = <ChampDef>[
    const ChampDef.section('Identification'),
    if (r != null)
      const ChampDef(
          nom: 'code',
          // Le kit rend un champ en lecture seule comme un champ ouvert (même fond) : le libellé dit donc lui-même qu'il est verrouillé.
          libelle: 'Numéro matricule (code dossier) — verrouillé, non modifiable',
          lectureSeule: true,
          aide: 'Figé après enregistrement : le code d’un dossier ne change jamais.'),
    const ChampDef(nom: 'nom', libelle: 'Nom', requis: true),
    const ChampDef(nom: 'prenom', libelle: 'Prénom(s)', requis: true),
    const ChampDef(
        nom: 'sexe',
        libelle: 'Sexe',
        type: TypeChamp.select,
        requis: true,
        options: [OptionChamp('M', 'Masculin'), OptionChamp('F', 'Féminin')]),
    const ChampDef(
        nom: 'naissanceConnue',
        libelle: 'Date de naissance connue ?',
        type: TypeChamp.select,
        requis: true,
        recherche: false,
        options: [OptionChamp('date', 'Connue — la saisir'), OptionChamp('age', 'Inconnue — indiquer l’âge déclaré')]),
    ChampDef(
        nom: 'dateNaissance',
        libelle: 'Date de naissance',
        type: TypeChamp.date,
        requis: true,
        condition: (controle: 'naissanceConnue', quand: const ['date']),
        valider: (v, _) => futur(v) ? 'La date ne peut pas être dans le futur.' : null),
    ChampDef(
        nom: 'age',
        libelle: 'Âge déclaré (ans)',
        type: TypeChamp.nombre,
        requis: true,
        condition: (controle: 'naissanceConnue', quand: const ['age']),
        valider: (v, _) {
          final n = num.tryParse('$v');
          return n == null || n < 0 || n > 120 ? 'Âge compris entre 0 et 120 ans.' : null;
        }),
    ChampDef(
        nom: 'groupeSanguin',
        libelle: 'Groupe sanguin',
        type: TypeChamp.select,
        options: [for (final g in patGroupesSanguins) OptionChamp(g)]),
    const ChampDef(nom: 'profession', libelle: 'Profession'),
    const ChampDef.section('Coordonnées'),
    const ChampDef(nom: 'telephone', libelle: 'Téléphone', type: TypeChamp.tel, requis: true),
    // Le quartier est une SAISIE LIBRE : un patient peut venir d'ailleurs, aucune liste n'est imposée et rien ne bloque l'ouverture du dossier. Plus de pastilles de quartiers
    // proposées sous le champ (Direction, 01/12/2026).
    const ChampDef(nom: 'quartier', libelle: 'Quartier', indicatif: 'Quartier ou localité (saisie libre)'),
    // Adresse, personne à prévenir, son téléphone et le consentement aux SMS : DEUX lignes de deux champs (Direction, 08/12/2026).
    const ChampDef(nom: 'adresse', libelle: 'Adresse'),
    const ChampDef(nom: 'personneAPrevenir', libelle: 'Personne à prévenir'),
    const ChampDef(nom: 'telephonePersonneAPrevenir', libelle: 'Téléphone de la personne à prévenir', type: TypeChamp.tel),
    // E5201 : trois états (vide = non renseigné, jamais présumé consentant : sans réponse, aucun SMS n'est envoyé ; le changement est daté, signé et journalisé). Une modification qui
    // n'y touche pas le laisse intact. Le texte d'aide sous le champ est retiré (Direction, 08/12/2026) : la règle reste.
    ChampDef(
        nom: 'consentementSms',
        libelle: 'Consentement aux SMS',
        type: TypeChamp.select,
        recherche: false,
        options: [for (final e in smsLibellesChoixConsentement.entries) OptionChamp(e.key, e.value)]),
    const ChampDef.section('Éléments médicaux'),
    // Antécédents, autres antécédents, maladies chroniques et allergies : DEUX lignes de deux champs, aides raccourcies (Direction, 08/12/2026).
    ChampDef(
        nom: 'antecedents',
        libelle: 'Antécédents',
        type: TypeChamp.multiselect,
        options: [for (final a in patAntecedents) if (a != patAucunAntecedent) OptionChamp(a)],
        saisieLibre: true,
        aide: 'Repris sur toute prescription et à la dispensation. Un antécédent saisi entre à la liste. Vide si aucun.'),
    const ChampDef(nom: 'antecedentsAutres', libelle: 'Autres antécédents (texte libre)'),
    // Le bandeau rouge de la fiche (Direction, 06/12/2026) les montre en permanence, avec les allergies et le groupe sanguin.
    const ChampDef(
        nom: 'maladiesChroniques',
        libelle: 'Maladies chroniques',
        aide: 'Séparées par « ; ». Affichées dans le bandeau d’alerte de la fiche.'),
    ChampDef(
        nom: 'allergies',
        libelle: 'Allergies connues',
        type: TypeChamp.multiselect,
        options: [for (final a in patAllergies) if (a != patAucuneAllergie) OptionChamp(a)],
        saisieLibre: true,
        aide: 'Une allergie saisie entre à la liste. Vide si aucune allergie connue.'),
    // Un DOCUMENT MIS EN FORME (Direction, 08/12/2026) : l'éditeur riche rétro-compatible — le texte brut reste sous `traitementEnCours` (fiche, impressions, consultation),
    // la mise en forme sous `traitementEnCoursRiche` ; un ancien texte s'ouvre sans perte.
    const ChampDef(nom: 'traitementEnCours', libelle: 'Traitement en cours', type: TypeChamp.texteRiche, stockageTexte: true, col: ColChamp.plein),
    // LA COUVERTURE QUITTE LE DOSSIER PATIENT (Direction, 08/12/2026) : ni la page d'ouverture ni la modification du dossier ne la portent ; elle se gère à « Assurés et cartes »
    // (M9 : Ajouter, Modifier, Archiver, Changer d'assurance), avec les MÊMES champs et les MÊMES règles (`champsCouverturePrincipale`, `champsCouvertureComplementaire`,
    // `ouvrirCouvertures`). Un dossier ouvert sans couverture est payant intégral jusqu'à l'ajout.
  ];
  // On ne saisit ni ne modifie ce qu'on n'a pas le droit de lire : un champ dont la catégorie est refusée au profil ne figure pas au formulaire (le papier de la
  // modale ne doit pas montrer ce que la fiche masque). Une section dont tous les champs ont disparu disparaît aussi.
  final a = AccesSensible.de(c);
  final garde = [
    for (final d in tous)
      if (d.type == TypeChamp.section || a.peutLireChamp(d.nom)) d
  ];
  return [
    for (var i = 0; i < garde.length; i++)
      if (garde[i].type != TypeChamp.section || (i + 1 < garde.length && garde[i + 1].type != TypeChamp.section)) garde[i]
  ];
}

/// Les valeurs du formulaire pour un dossier : la branche « âge déclaré » se lit SUR LA FICHE (rouvrir un dossier sans date doit proposer « Inconnue »).
Map<String, Object?> valeursPatient(Fiche? r) {
  if (r == null) return {'naissanceConnue': 'date'};
  final v = valeursFormulaire(r);
  v['naissanceConnue'] = (!patVrai(r['dateNaissance']) && r['age'] != null && r['age'] != '') ? 'age' : 'date';
  v['antecedents'] = patListe(r['antecedents']);
  v['allergies'] = patListe(r['allergies']);
  v['consentementSms'] = smsChoixDeFiche(r);
  return v;
}

/// Le taux par défaut de la convention du patient (la règle « taux par défaut du contrat » en vigueur aujourd'hui de son souscripteur), ou '' : le champ dit alors « selon la convention ».
String tauxConventionDe(ContexteEcran c, Fiche p) {
  final m = c.magasin;
  final jour = c.aujourdhui.toIso8601String();
  final sous = souscripteurDe(p, m.collection('couverturesAssurance').actives, m.collection('souscripteurs').actives, jour);
  final regle = garantiesDe(sous, m.collection('garanties').actives, jour: iso(c.aujourdhui)).where((g) => g['categorie'] == porteeCascadeDefaut).firstOrNull;
  return regle == null ? '' : '${regle['taux']}';
}

/// Le dossier modifié SANS sa couverture (Direction, 08/12/2026) : le formulaire du dossier ne porte plus la compagnie ; le nom de la compagnie rangé sur la fiche n'est donc
/// jamais réécrit (la transformation commune le déduit de la compagnie saisie, absente ici). La couverture se change à « Assurés et cartes ».
Map<String, Object?> sansNomCompagnie(Map<String, Object?> v, Map<String, Object?> saisie) => saisie.containsKey('assureur') ? v : ({...v}..remove('assureurNom'));

/// La saisie SANS les champs qui ne décrivent que les couvertures (matricule, début, assurance complémentaire) : ils s'écrivent à l'historique, pas sur la fiche du patient.
Map<String, Object?> sansChampsCouverture(Map<String, Object?> v) => {...v}..removeWhere((k, _) => assChampsCouvertureOuverture.contains(k));

/// Écrit à l'historique les couvertures d'un dossier qui reçoit sa PREMIÈRE assurance (rang 1, rang 2 facultatif) ; rend le refus nommé, ou `null`. [controleSeul] : rien n'est écrit.
String? ouvrirCouvertures(ContexteEcran c, Fiche patient, Map<String, Object?> saisie, {bool controleSeul = false}) {
  final r = assCouverturesOuverture(patient, saisie, c.aujourdhui, assureurs: c.magasin.collection('assureurs').actives, auteur: acteur(c).nom);
  if (r.code != null) return '${r.code} : ${r.motif} ${r.geste}';
  if (controleSeul) return null;
  for (final x in r.couvertures) {
    c.magasin.collection('couverturesAssurance').inserer(x, prefixe: 'COU');
  }
  return null;
}

/// RG-01 : le champ « Numéro matricule / code patient » de la CRÉATION, proposé d'office et modifiable avant l'enregistrement (le refus nommé est rendu à l'enregistrement).
const champCodeCreation = ChampDef(
    nom: 'code',
    libelle: 'Numéro matricule (code dossier)');

/// Les valeurs sans le code, pour une mise à jour : le code attribué ne se réécrit jamais (RG-01).
Map<String, Object?> sansCodePatient(Map<String, Object?> v) => {...v}..remove('code');

/// OUVRIR UN DOSSIER PATIENT : la seule écriture d'un dossier neuf, partagée par la page « Ouvrir un dossier patient » et la création à la volée (« Créer son dossier »,
/// Direction 08/12/2026). Code proposé ou saisi contrôlé (RG-01, `patRefusCodeSaisi`), même transformation, mêmes éléments médicaux. DOUBLON PROBABLE (mêmes nom, prénom et
/// date de naissance, `patDoublonsProbables`) : un simple AVERTISSEMENT, jamais un refus (Direction, 09/12/2026 : jumeaux et naissances multiples) ; le dossier s'ouvre, le
/// choix est TRACÉ sur la fiche (`doublonProbableDe`, `doublonConfirmePar`) et au journal (RG-12) ; la fusion reste possible plus tard. [doublons] : faux pour ne pas chercher.
({Fiche? fiche, ({String code, String motif, String geste})? refus, String? avertissement}) ouvrirDossierPatient(ContexteEcran c, List<ChampDef> champs, Map<String, Object?> brut,
    {required String propose, bool doublons = true}) {
  final col = c.magasin.collection('patients');
  final refus = patRefusCodeSaisi(col.toutes, brut['code'], propose: propose);
  if (refus != null) return (fiche: null, refus: refus, avertissement: null);
  final code = patNormaliserCodeSaisi(brut['code']);
  // La couverture ne se saisit plus à l'ouverture (Direction, 08/12/2026) : elle s'ajoute ensuite à « Assurés et cartes » (M9), qui écrit l'historique par `ouvrirCouvertures`.
  final v = patTransformerPatient(sansChampsCouverture(sansCodePatient(convertirSaisie(champs, brut))), null, c.aujourdhui,
      assureurs: c.magasin.collection('assureurs').actives, auteur: c.utilisateur);
  final probables = doublons ? patDoublonsProbables({...v, 'id': ''}, col.actives) : const <Fiche>[];
  // Une allergie ou un antécédent saisi hors liste n'empêche rien : il entre au référentiel pour les saisies suivantes.
  enrichirElementsMedicaux(c.magasin, allergies: patListe(v['allergies']), antecedents: patListe(v['antecedents']));
  final r = col.inserer({
    'statut': 'actif',
    'code': code,
    'dateCreation': iso(c.aujourdhui),
    ...v,
    if (probables.isNotEmpty) 'doublonProbableDe': [for (final p in probables) '${p['code']}'],
    if (probables.isNotEmpty) 'doublonConfirmePar': acteur(c).nom,
  }, prefixe: 'PAT');
  if (probables.isEmpty) return (fiche: r.fiche, refus: null, avertissement: null);
  c.magasin.journaliser('Dossier ouvert malgré un doublon probable', 'M1', 'Patient', code, null,
      {'doublonsProbables': [for (final p in probables) '${p['code']}'], 'confirmePar': acteur(c).nom, 'depuis': c.ecranId});
  final p = probables.first;
  return (
    fiche: r.fiche,
    refus: null,
    avertissement: 'Doublon probable : un dossier existe déjà sous ce nom (${p['code']} — ${p['nom']} ${p['prenom']}'
        '${probables.length > 1 ? ', et ${probables.length - 1} autre(s)' : ''}). Le dossier a été ouvert (naissance multiple ou homonyme) ; le choix est tracé. '
        'Si c’est la même personne, fusionner les doublons depuis le registre des patients.'
  );
}

/// CRÉER SON DOSSIER À LA VOLÉE (Direction, 08/12/2026) : la modale d'ouverture d'un dossier patient posée PAR-DESSUS un formulaire en cours (dossier obstétrical, CPN,
/// accouchement…). Mêmes champs et mêmes règles que la page « Ouvrir un dossier patient » (code proposé RG-01, refus nommés, doublon probable AVERTI et tracé, jamais
/// refusé) ; [sexe] est prérempli (« F » pour une patiente de la maternité). Rend le dossier créé, `null` si l'agent abandonne.
Future<Fiche?> creerDossierPatientVolee(BuildContext ecran, {String? sexe}) async {
  final c = ContexteEcran.of(ecran);
  final base = champsPatient(c, null);
  final champs = [base.first, champCodeCreation, ...base.skip(1)];
  final propose = PlagesCodes.de(c.magasin).prochainCode(c.magasin.collection('patients').toutes, c.aujourdhui);
  Fiche? cree;
  String? avertissement;
  await modaleFormulaire(ecran,
      titre: 'Créer son dossier patient',
      sousTitre: 'Le dossier est ouvert puis choisi dans le formulaire en cours ; votre saisie est conservée.',
      champs: champs,
      initial: {...valeursPatient(null), 'code': propose, if (sexe != null) 'sexe': sexe},
      libelleOk: 'Ouvrir le dossier',
      valider: (brut) {
        final r = ouvrirDossierPatient(c, champs, brut, propose: propose);
        if (r.refus != null) return '${r.refus!.motif} ${r.refus!.geste} (${r.refus!.code})';
        cree = r.fiche;
        avertissement = r.avertissement;
        c.magasin.journaliser('Dossier patient ouvert à la volée', 'M1', 'Patient', '${r.fiche!['code']}', null, {'depuis': c.ecranId});
        return null;
      });
  if (cree != null && ecran.mounted) {
    ToastsSigh.afficher(ecran, 'Dossier patient créé et choisi.', type: TypeToast.succes, detail: '${cree!['code']}', duree: const Duration(seconds: 7));
    if (avertissement != null) ToastsSigh.afficher(ecran, avertissement!, type: TypeToast.attention, duree: const Duration(seconds: 9));
  }
  return cree;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m1-patients
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranPatients extends StatelessWidget with EcranMaquette {
  const EcranPatients({super.key});

  @override
  String get description =>
      'Dossier patient unique et centralisé : identification, coordonnées, couverture assurance, historique médical et financier.';

  @override
  String get regle =>
      'Chaque patient est identifié par un code unique au format ${IdentiteClinique.sigle}/[n° d’ordre]/[année], généré automatiquement et non modifiable après création.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      ...actionsImporter(context, 'patients'),
      BoutonSigh(
          libelle: 'Plan de numérisation',
          icone: LucideIcons.scanLine,
          variante: VarianteBouton.secondaire,
          onPressed: () => c.aller('m1-numerisation')),
    ];
  }

  static Widget _celluleAssurance(BuildContext ctx, Fiche r, bool ok) {
    if (!patVrai(r['assureur'])) return const BadgeSigh('Non assuré');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        BadgeSigh('${r['assureur']}', ton: TonSigh.navy),
        ok
            ? const BadgeSigh('Carte valide', ton: TonSigh.succes)
            : Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: JetonsShell.danger50, borderRadius: BorderRadius.circular(4)),
                child: const Text('CARTE NON VALIDE',
                    style: TextStyle(color: JetonsShell.danger700, fontSize: 10, height: 15 / 10, fontWeight: FontWeight.w600))),
      ]),
      Text('${r['souscripteur'] ?? ''}', style: styleM1(t: 12, c: JetonsShell.slate400)),
    ]);
  }

  @override
  Widget build(BuildContext context) => EcouteDroitsSensibles(builder: _construire);

  Widget _construire(BuildContext context, AccesSensible a) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('patients');
    final couvertures = c.magasin.collection('couverturesAssurance').actives;
    bool valide(Fiche r) => patCarteValide(r, couvertures, c.aujourdhui);
    // LE DÉBITEUR (Direction, 06/12/2026) : la règle EXISTANTE du recouvrement (`assDettePatient` : une facture de régularisation d'assurance reportée sur le patient, non
    // soldée), la même que le bandeau de la fiche patient. Aucune autre définition n'est écrite ici.
    final factures = c.magasin.collection('factures').actives;
    final debiteurs = {
      for (final f in factures)
        if (f['patientId'] != null && assDettePatient(f['patientId'], [f]).factures.isNotEmpty) '${f['patientId']}'
    };
    bool debiteur(Fiche r) => debiteurs.contains('${r['id']}');
    // La tranche d'âge : les tranches RÉGLÉES de la clinique (`tranchesAge`, le réglage des statistiques), l'âge par la fabrique unique (date de naissance ou âge déclaré).
    String? tranche(Fiche r) {
      final age = patAge(r, c.aujourdhui);
      if (age == null) return null;
      for (final t in tranchesAge) {
        if (age >= t.min && age <= t.max) return t.label;
      }
      return null;
    }

    final colonnes = <ColonneTableau>[
      ColonneTableau(
          cle: 'code',
          libelle: 'Code dossier',
          sansCoupure: true,
          rendu: (_, r) => Text('${r['code']}',
              style: monoM1.copyWith(color: JetonsShell.navy800, fontWeight: FontWeight.w600)),
          texte: (r) => '${r['code']}'),
      ColonneTableau(
          cle: 'nom',
          libelle: 'Patient',
          valeur: (r) => '${r['nom']} ${r['prenom']}',
          texte: (r) => '${r['nom']} ${r['prenom']}',
          rendu: (_, r) {
            final age = patAge(r, c.aujourdhui);
            return Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: JetonsShell.slate100, shape: BoxShape.circle),
                  child: Text(initiales('${r['nom']} ${r['prenom']}'),
                      style: const TextStyle(color: JetonsShell.slate600, fontSize: 10, fontWeight: FontWeight.w600))),
              const SizedBox(width: 8),
              Flexible(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                      child: Text('${r['nom']} ${r['prenom']}',
                          overflow: TextOverflow.ellipsis, style: styleM1(c: JetonsShell.slate800, p: FontWeight.w500))),
                  // La pastille « Débiteur » : visible dès la liste, pour qui voit la couverture et les finances du patient.
                  if (a.peut('couverture_assurance') && debiteur(r)) ...[
                    const SizedBox(width: 6),
                    BadgeSigh('Débiteur', key: Key('repertoire:debiteur:${r['id']}'), ton: TonSigh.danger),
                  ],
                ]),
                Text('${r['sexe'] == 'F' ? 'Femme' : 'Homme'}${a.peut('identite_detaillee') ? ' — ${age != null ? '$age ans' : '—'}' : ''}',
                    style: styleM1(t: 12, c: JetonsShell.slate400)),
              ])),
            ]);
          }),
      // Une colonne dont la catégorie est refusée porte la mention, ne se trie pas et ne s'exporte pas : le texte de colonne est aussi ce que la recherche lit.
      ColonneTableau(
          cle: 'telephone',
          libelle: 'Téléphone',
          sansCoupure: true,
          triable: a.peut('coordonnees'),
          texte: (r) => a.texteSi('coordonnees', '${r['telephone'] ?? ''}'),
          rendu: (ctx, r) => a.peut('coordonnees') ? Text('${r['telephone'] ?? ''}') : const MentionReservee('coordonnees')),
      ColonneTableau(
          cle: 'quartier',
          libelle: 'Quartier',
          triable: a.peut('coordonnees'),
          texte: (r) => a.texteSi('coordonnees', '${r['quartier'] ?? ''}'),
          rendu: (ctx, r) => a.peut('coordonnees') ? Text('${r['quartier'] ?? ''}') : const MentionReservee('coordonnees')),
      ColonneTableau(
          cle: 'groupeSanguin',
          libelle: 'Groupe',
          droite: true,
          triable: a.peut('groupe_serologies'),
          texte: (r) => a.texteSi('groupe_serologies', '${r['groupeSanguin'] ?? ''}'),
          rendu: (ctx, r) => a.peut('groupe_serologies') ? Text('${r['groupeSanguin'] ?? ''}') : const MentionReservee('groupe_serologies')),
      ColonneTableau(
          cle: 'assureur',
          libelle: 'Assurance',
          triable: a.peut('couverture_assurance'),
          texte: (r) => !a.peut('couverture_assurance')
              ? a.mention('couverture_assurance')
              : !patVrai(r['assureur'])
                  ? 'Non assuré'
                  : '${r['assureurNom'] ?? r['assureur']} — ${valide(r) ? 'carte valide' : 'carte non valide'}',
          rendu: (ctx, r) => a.peut('couverture_assurance') ? _celluleAssurance(ctx, r, valide(r)) : const MentionReservee('couverture_assurance')),
      ColonneTableau(
          cle: 'dateCreation',
          libelle: 'Créé le',
          sansCoupure: true,
          texte: (r) => dateFrM1(r['dateCreation']),
          valeur: (r) => r['dateCreation']),
    ];
    final quartiers = {
      for (final p in col.actives)
        if (patVrai(p['quartier'])) '${p['quartier']}'
    }.toList()
      ..sort();
    final filtres = [
      const FiltreTableau(
          nom: 'sexe', libelle: 'Sexe', options: [OptionChamp('M', 'Masculin'), OptionChamp('F', 'Féminin')]),
      if (a.peut('couverture_assurance')) FiltreTableau(
          nom: 'couverture',
          libelle: 'Couverture',
          options: const [OptionChamp('assure', 'Assurés'), OptionChamp('non', 'Non assurés'), OptionChamp('expiree', 'Carte expirée')],
          correspond: (r, v) => patFiltreCouverture(r, v, couvertures, c.aujourdhui)),
      // Qui paie (06/12/2026) : une compagnie (M9), la clinique pour son personnel (M10), ou le patient lui-même.
      if (a.peut('couverture_assurance')) FiltreTableau(
          nom: 'priseEnCharge',
          libelle: 'Prise en charge',
          options: const [OptionChamp('m9', 'Assurance (M9)'), OptionChamp('m10', 'Personnel (M10)'), OptionChamp('particulier', 'Particulier')],
          correspond: (r, v) => switch (v) {
                'm10' => patVrai(r['personnelId']),
                'm9' => !patVrai(r['personnelId']) && patVrai(r['assureur']),
                _ => !patVrai(r['personnelId']) && !patVrai(r['assureur']),
              }),
      if (a.peut('couverture_assurance')) FiltreTableau(
          nom: 'situation',
          libelle: 'Situation',
          options: const [OptionChamp('a_jour', 'À jour'), OptionChamp('debiteur', 'Débiteur')],
          correspond: (r, v) => debiteur(r) == (v == 'debiteur')),
      if (a.peut('identite_detaillee')) FiltreTableau(
          nom: 'trancheAge',
          libelle: 'Tranche d’âge',
          options: [for (final t in tranchesAge) OptionChamp(t.label), const OptionChamp('inconnu', 'Âge non renseigné')],
          correspond: (r, v) => (tranche(r) ?? 'inconnu') == v),
      if (a.peut('groupe_serologies')) FiltreTableau(
          nom: 'groupeSanguin',
          libelle: 'Groupe sanguin',
          options: [for (final g in {for (final p in col.actives) if (patVrai(p['groupeSanguin'])) '${p['groupeSanguin']}'}.toList()..sort()) OptionChamp(g)],
          correspond: (r, v) => r['groupeSanguin'] == v),
      if (a.peut('coordonnees')) FiltreTableau(
          nom: 'quartier',
          libelle: 'Quartier',
          options: [for (final q in quartiers) OptionChamp(q)],
          correspond: (r, v) => r['quartier'] == v),
    ];
    return ListenableBuilder(
        listenable: col,
        builder: (context, _) {
          final k = patKpisRepertoire(col.actives, couvertures, c.aujourdhui);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            bandeauLectureSeule(c),
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'Dossiers actifs', valeur: nombre(k.actifs), icone: LucideIcons.users),
              KpiSigh(libelle: 'Créés en ${k.annee}', valeur: nombre(k.creesAnnee), icone: LucideIcons.userPlus, ton: TonSigh.succes),
              // Les KPI agrégés de couverture révèlent la couverture de chacun : refusée la catégorie, ils disparaissent (jamais un 0 qui se lirait comme une donnée).
              if (a.peut('couverture_assurance')) ...[
                KpiSigh(
                    libelle: 'Patients assurés',
                    valeur: nombre(k.assures),
                    icone: LucideIcons.shieldCheck,
                    ton: TonSigh.info,
                    indice: '${k.partAssures} du répertoire'),
                KpiSigh(
                    libelle: 'Cartes expirées',
                    valeur: nombre(k.expirees),
                    icone: LucideIcons.shieldAlert,
                    ton: k.expirees > 0 ? TonSigh.danger : TonSigh.neutre,
                    indice: 'Facturation intégrale'),
              ],
            ]),
            const SizedBox(height: 16),
            OngletsSigh(onglets: [
              OngletDef(
                  id: 'liste',
                  libelle: 'Tous les patients',
                  compte: col.actives.length,
                  construire: (ctx) => RegistreM1(
                      collection: col,
                      colonnes: colonnes,
                      filtres: filtres,
                      entite: 'Patient',
                      libelleNouveau: 'Nouveau',
                      creerVers: 'm1-patient-nouveau',
                      champs: champsPatient,
                      valeursInitiales: (_) => valeursPatient(null),
                      libelleRecherche: 'Rechercher un patient…',
                      messageVide: 'Aucun patient enregistré.',
                      triInitial: 'code',
                      // UN CONTRAT NE S'ÉCRASE JAMAIS (Direction, 06/12/2026) : la couverture d'un dossier déjà assuré ne change que par « Changer d'assurance ».
                      refuser: (cc, s, e) {
                        final r = assRefusEcrasementCouverture(e, s);
                        return r == null ? null : '${r.code} : ${r.motif} ${r.geste}';
                      },
                      transformer: (cc, s, e) {
                        // Un dossier non assuré qui reçoit sa première assurance : elle s'écrit aussi à l'historique.
                        if (e != null && !patVrai(e['assureur']) && patVrai(s['assureur'])) ouvrirCouvertures(cc, {...e, ...s}, s);
                        final v = sansNomCompagnie(patTransformerPatient(sansChampsCouverture(sansCodePatient(s)), e, cc.aujourdhui, assureurs: cc.magasin.collection('assureurs').actives, auteur: cc.utilisateur), s);
                        enrichirElementsMedicaux(cc.magasin, allergies: patListe(v['allergies']), antecedents: patListe(v['antecedents']));
                        return v;
                      },
                      detail: (cc, f) => FichePatient(f),
                      titreDetail: (f) => '${f['nom']} ${f['prenom']}',
                      sousTitreDetail: (f) => a.peut('coordonnees') ? '${f['code']} — ${f['quartier'] ?? ''}' : '${f['code']}',
                      etat: (cc, f) => imprimerFichePatient(cc, f),
                      // FUSION DES DOUBLONS (Direction, 06/12/2026) : réservée à l'administrateur (même geste que la suppression définitive), tracée au journal.
                      actionsSup: (cc, f) => [
                        if (peutSuppressionDefinitive(c))
                          BoutonIcone(icone: LucideIcons.merge, libelle: 'Fusionner un doublon dans ce dossier', onPressed: () => fusionnerDoublon(cc, c, f)),
                      ],
                      titreModification: 'Modifier l’enregistrement')),
              OngletDef(
                  id: 'archives',
                  libelle: 'Archivés',
                  compte: col.archivees.length,
                  construire: (ctx) => RegistreM1(
                      collection: col,
                      archive: true,
                      colonnes: colonnes,
                      entite: 'Patient',
                      libelleRecherche: 'Rechercher un patient…',
                      messageVide: 'Aucun enregistrement archivé.')),
            ]),
          ]);
        });
  }
}

/// FUSIONNER UN DOUBLON dans [principale] : le doublon choisi (les probables en tête) est ARCHIVÉ avec un renvoi vers le dossier gardé ; la fusion est
/// journalisée. Rien n'est supprimé ; les pièces du dossier absorbé restent à son nom (RG-01, RG-14).
void fusionnerDoublon(BuildContext ecran, ContexteEcran c, Fiche principale) {
  final col = c.magasin.collection('patients');
  final probables = patDoublonsProbables(principale, col.actives);
  final autres = [for (final p in col.actives) if (p['id'] != principale['id'] && !probables.contains(p)) p];
  modaleFormulaire(ecran,
      titre: 'Fusionner un doublon dans ${principale['code']}',
      sousTitre: '${principale['nom']} ${principale['prenom']} — ce dossier est GARDÉ, l’autre est archivé avec un renvoi.',
      libelleOk: 'Fusionner',
      avant: NoteSigh(
          probables.isEmpty ? 'Aucun doublon probable (mêmes nom, prénom et date de naissance).' : '${probables.length} doublon(s) probable(s), proposé(s) en tête de liste.',
          icone: LucideIcons.merge),
      champs: [
        ChampDef(nom: 'absorbeeId', libelle: 'Dossier à absorber', type: TypeChamp.select, requis: true, recherche: true, col: ColChamp.plein, options: [
          for (final p in [...probables, ...autres]) OptionChamp('${p['id']}', '${p['code']} — ${p['nom']} ${p['prenom']}${probables.contains(p) ? ' (doublon probable)' : ''}')
        ]),
        const ChampDef(nom: 'motif', libelle: 'Motif de la fusion', requis: true, col: ColChamp.plein),
      ],
      valider: (v) {
        final absorbee = col.parId(v['absorbeeId']);
        if (absorbee == null) return 'Dossier à absorber introuvable.';
        final r = patFusionnerDoublons(principale, absorbee, motif: '${v['motif'] ?? ''}', auteur: acteur(c).nom, maintenant: c.aujourdhui);
        if (r.refus != null) return r.refus;
        col.mettreAJour(absorbee['id'], r.patchAbsorbee!);
        col.archiver(absorbee['id']);
        col.mettreAJour(principale['id'], r.patchPrincipale!);
        c.magasin.journaliser('Fusion de dossiers', 'M1', 'Patient', '${principale['code']}', {'absorbe': absorbee['code']}, {'garde': principale['code'], 'motif': v['motif']});
        ToastsSigh.afficher(ecran, 'Dossier ${absorbee['code']} fusionné dans ${principale['code']}.', type: TypeToast.succes, detail: 'Le dossier absorbé est archivé avec un renvoi.');
        return null;
      });
}

/// L'état imprimable de la fiche patient (`etatFiche`) : le dossier ENTIER, voir `fiche_impression.dart`.
void imprimerFichePatient(BuildContext ctx, Fiche p) => imprimerDossierComplet(ctx, p);

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m1-patient-nouveau — la page d'ouverture d'un dossier
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranPatientNouveau extends StatefulWidget with EcranMaquette {
  const EcranPatientNouveau({super.key});

  @override
  String get description =>
      'Identité, coordonnées, âge déclaré à défaut de date de naissance — le premier acte du parcours. La couverture d’assurance s’ajoute ensuite à « Assurés et cartes ».';

  @override
  String get regle =>
      'Le numéro matricule ${IdentiteClinique.sigle}/[n° d’ordre]/[année] est proposé d’office à l’ouverture de l’écran et reste modifiable avant l’enregistrement ; un numéro déjà attribué (archivés compris) ou de forme invalide est refusé. Une fois le dossier ouvert, il ne se modifie plus.';

  @override
  State<EcranPatientNouveau> createState() => _EtatPatientNouveau();
}

class _EtatPatientNouveau extends State<EcranPatientNouveau> {
  ControleurFormulaire? _f;
  List<ChampDef> _champs = const [];
  String _code = '';

  void _preparer(ContexteEcran c) {
    if (_f != null) return;
    final base = champsPatient(c, null);
    _champs = [base.first, champCodeCreation, ...base.skip(1)];
    // Le code est proposé à l'ouverture de l'écran ; l'opérateur peut le modifier avant d'enregistrer.
    _code = PlagesCodes.de(c.magasin).prochainCode(c.magasin.collection('patients').toutes, c.aujourdhui);
    _f = ControleurFormulaire(_champs, {...valeursPatient(null), 'code': _code});
  }

  Widget _etape(String titre, String detail, String date, Color couleur) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Container(width: 10, height: 10, decoration: BoxDecoration(color: couleur, shape: BoxShape.circle))),
        const SizedBox(width: 10),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titre, style: styleM1(p: FontWeight.w500, c: JetonsShell.slate800)),
          Text(detail, style: styleM1(t: 12, c: JetonsShell.slate500)),
          Text(date, style: const TextStyle(color: JetonsShell.slate400, fontSize: 11, height: 15 / 11)),
        ])),
      ]));

  void _enregistrer(ContexteEcran c) {
    final brut = _f!.valider();
    if (brut == null) {
      ToastsSigh.afficher(context, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
      return;
    }
    final r = ouvrirDossierPatient(c, _champs, brut, propose: _code);
    if (r.refus != null) {
      ToastsSigh.afficher(context, r.refus!.motif, type: TypeToast.erreur, detail: '${r.refus!.code} — ${r.refus!.geste}');
      return;
    }
    ToastsSigh.afficher(context, 'Dossier patient créé.',
        type: TypeToast.succes, detail: '${r.fiche!['code']}', duree: const Duration(seconds: 7));
    // Doublon probable (Direction, 09/12/2026) : un avertissement, jamais un refus ; le choix est tracé par `ouvrirDossierPatient`.
    if (r.avertissement != null) ToastsSigh.afficher(context, r.avertissement!, type: TypeToast.attention, duree: const Duration(seconds: 9));
    c.aller('m1-patients');
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    if (!c.droit.editer) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const NoteSigh(
            'Votre profil consulte le répertoire sans y ouvrir de dossier. L’ouverture appartient à l’accueil.',
            ton: TonSigh.attention,
            icone: LucideIcons.lock),
        const SizedBox(height: 12),
        BoutonSigh(
            libelle: 'Revenir au registre',
            icone: LucideIcons.arrowLeft,
            variante: VarianteBouton.secondaire,
            onPressed: () => c.aller('m1-patients')),
      ]);
    }
    _preparer(c);
    final principal = CarteSigh(
        titre: 'Identité et coordonnées',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FormulaireSigh(controleur: _f!),
        ]));
    final aside = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CarteSigh(
          titre: 'Enchaînement du parcours',
          child: Column(children: [
            _etape('Ouverture du dossier', 'Identité, coordonnées — vous y êtes ; la couverture s’ajoute à « Assurés et cartes » (M9)', 'Étape 1', JetonsShell.navy700),
            _etape('Constantes à l’accueil', 'Température, tension, poids, pouls — reprises ensuite en consultation (M1)', 'Étape 2', JetonsShell.info600),
            _etape('File d’attente', 'Le patient est appelé au cabinet ou au poste concerné (M2)', 'Étape 3', JetonsShell.info600),
            _etape('Dossier puis fiche de consultation', 'Le geste clinique, et la prescription (M2)', 'Étape 4', JetonsShell.slate600),
            _etape('Caisse', 'Facture globale ; la couverture en vigueur décide de la part patient, sinon il paie l’intégralité (M8)', 'Étape 5', JetonsShell.warning600),
          ])),
    ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LayoutBuilder(builder: (_, w) => w.maxWidth >= 1024
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 2, child: principal),
              const SizedBox(width: 16),
              Expanded(child: aside),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [principal, const SizedBox(height: 16), aside])),
      const SizedBox(height: 16),
      Container(
          padding: const EdgeInsets.only(top: 16),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: JetonsShell.slate200))),
          child: Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
            BoutonSigh(
                libelle: 'Annuler',
                icone: LucideIcons.x,
                variante: VarianteBouton.secondaire,
                onPressed: () => c.aller('m1-patients')),
            BoutonSigh(
                libelle: 'Ouvrir le dossier',
                icone: LucideIcons.plus,
                onPressed: () => _enregistrer(c)),
          ])),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m1-patient-profil
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranPatientProfil extends StatefulWidget with EcranMaquette {
  const EcranPatientProfil({super.key});

  @override
  String get description =>
      'Vue consolidée d’un dossier : administratif, médical, hospitalisations, financier et assurance.';

  @override
  State<EcranPatientProfil> createState() => _EtatProfil();
}

class _EtatProfil extends State<EcranPatientProfil> {
  ControleurFormulaire? _sel;
  VoidCallback? _desabonner;

  /// Le dossier demandé par la RECHERCHE GLOBALE (par identifiant, 23/11/2026) : pris à l'ouverture, ou reçu quand l'écran est déjà ouvert.
  String? _demande;

  @override
  void initState() {
    super.initState();
    _demande = CiblesFiches.prendre(TypeFiche.patient);
    _desabonner = CiblesFiches.abonner(TypeFiche.patient, (id) {
      if (!mounted) return;
      if (_sel != null) {
        _sel!.poser('dossier', id);
      } else {
        setState(() => _demande = id);
      }
    });
  }

  @override
  void dispose() {
    _desabonner?.call();
    _sel?.dispose();
    super.dispose();
  }

  void _modifier(BuildContext ctx, ContexteEcran c, Fiche p) {
    final defs = champsPatient(c, p);
    final ctl = ControleurFormulaire(defs, {...valeursPatient(p), 'tauxConvention': tauxConventionDe(c, p)});
    afficherModale<void>(ctx,
        titre: 'Modifier l’enregistrement',
        sousTitre: '${p['code']}',
        taille: TailleModale.lg,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FormulaireSigh(controleur: ctl),
        ]),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Enregistrer',
                  icone: LucideIcons.save,
                  onPressed: () {
                    final brut = ctl.valider();
                    if (brut == null) {
                      ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                      return;
                    }
                    // La couverture d'un dossier déjà assuré ne s'écrase pas : refus nommé, rien n'est écrit (même garde qu'au répertoire).
                    final ecrase = assRefusEcrasementCouverture(p, convertirSaisie(defs, brut));
                    if (ecrase != null) {
                      ToastsSigh.afficher(ctx, '${ecrase.code} : ${ecrase.motif}', type: TypeToast.erreur, detail: ecrase.geste, duree: const Duration(seconds: 12));
                      return;
                    }
                    final saisie = convertirSaisie(defs, brut);
                    if (!patVrai(p['assureur']) && patVrai(saisie['assureur'])) ouvrirCouvertures(c, {...p, ...saisie}, saisie);
                    // La MÊME transformation que le répertoire (écart E315).
                    final v = sansNomCompagnie(patTransformerPatient(sansChampsCouverture(sansCodePatient(saisie)), p, c.aujourdhui, assureurs: c.magasin.collection('assureurs').actives, auteur: c.utilisateur), saisie);
                    enrichirElementsMedicaux(c.magasin, allergies: patListe(v['allergies']), antecedents: patListe(v['antecedents']));
                    fermer();
                    final annuler = c.magasin.collection('patients').mettreAJour(p['id'], v);
                    ToastsSigh.afficher(ctx, 'Modifications enregistrées.', type: TypeToast.succes, annuler: annuler);
                  }),
            ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('patients');
    return ListenableBuilder(
        listenable: col,
        builder: (context, _) {
          final tries = trierPar([...col.actives], (p) => p['code']);
          final acces = AccesSensible.de(c);
          _sel ??= ControleurFormulaire([
            ChampDef(
                nom: 'dossier',
                libelle: 'Sélectionner un dossier patient',
                type: TypeChamp.select,
                col: ColChamp.plein,
                options: [for (final p in tries) OptionChamp('${p['id']}', acces.peut('coordonnees') ? '${p['nom']} ${p['prenom']} — ${p['code']} — ${p['quartier'] ?? ''}' : '${p['nom']} ${p['prenom']} — ${p['code']}')])
          ], {
            'dossier': tries.isEmpty ? '' : (tries.any((p) => '${p['id']}' == _demande) ? _demande! : '${tries.first['id']}')
          });
          return ListenableBuilder(
              listenable: _sel!,
              builder: (context, _) {
                final courant = tries.where((p) => '${p['id']}' == '${_sel!['dossier']}').firstOrNull ?? tries.firstOrNull;
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  CarteSigh(
                      child: Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.end, children: [
                    ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 448, minWidth: 280),
                        child: FormulaireSigh(controleur: _sel!)),
                    if (!c.droit.editer)
                      const NoteSigh(
                          'Lecture seule — votre profil consulte le dossier sans le modifier. Ce périmètre est fixé par la matrice des droits (écran Rôles & permissions), non par cet écran.',
                          ton: TonSigh.neutre,
                          icone: LucideIcons.lock),
                    if (c.droit.editer)
                      BoutonSigh(
                          libelle: 'Modifier le dossier',
                          icone: LucideIcons.pencil,
                          onPressed: courant == null ? null : () => _modifier(context, c, courant)),
                    BoutonSigh(
                        libelle: 'Fiche de consultation',
                        icone: LucideIcons.clipboardList,
                        variante: VarianteBouton.secondaire,
                        onPressed: () => c.aller('m2-consultation-fiche')),
                    BoutonSigh(
                        libelle: 'Documents numérisés',
                        icone: LucideIcons.paperclip,
                        variante: VarianteBouton.secondaire,
                        onPressed: () => c.aller('m1-documents')),
                    BoutonSigh(
                        libelle: 'Imprimer la fiche',
                        icone: LucideIcons.printer,
                        variante: VarianteBouton.secondaire,
                        onPressed: courant == null ? null : () => imprimerFichePatient(context, courant)),
                    BoutonSigh(
                        libelle: 'Retour au répertoire',
                        icone: LucideIcons.arrowLeft,
                        variante: VarianteBouton.fantome,
                        onPressed: () => c.aller('m1-patients')),
                  ])),
                  const SizedBox(height: 16),
                  courant == null
                      ? const CorpsVideSigh('Aucun patient enregistré.', icone: LucideIcons.users, indice: 'Les dossiers créés depuis le répertoire apparaissent ici, à choisir pour ouvrir la fiche.')
                      : FichePatient(courant, key: ValueKey('${courant['id']}:${courant['_modifieLe']}')),
                  // Le JOURNAL D'AUDIT filtré sur ce dossier (23/11/2026) : seulement pour le profil qui voit le journal.
                  if (courant != null) ...[const SizedBox(height: 16), journalFiche(c, [courant['code'], courant['id']])],
                ]);
              });
        });
  }
}
